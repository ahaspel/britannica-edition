#!/bin/bash
# Deploy the ALREADY-BUILT corpus + viewer to production (britannica11.org).
#
# The SITE only.  It is the corpus's principal derivative; the download bundles,
# TEI, the EPUBs, MDX and the HuggingFace mirror are the others, built and
# published by tools/derivatives.sh — each against the same rebuild stamp this
# script checks, so the site and the downloads describe the same book.
#
# This is Phase 7 + Phase 9 of rebuild_all.sh, extracted so a local `--no-deploy`
# build can be reviewed and THEN shipped with one fast command — without rebuilding.
# It pushes whatever is currently in data/derived/ — the site included, assembled into
# data/derived/site/ from the engine's pages and tools/viewer/ — so run it ONLY
# right after a clean FULL rebuild you have reviewed: a partial or stale tree here is
# exactly the "partial deploy" the project forbids ([[feedback_never_partial_rebuild]]).
# `rebuild_all.sh --deploy` calls this at the end; it is also safe to run standalone.
#
# NOTE: the CloudFront /article/* router function (tools/cloudfront/article-router.js) is
# managed on the distribution separately — update it in the CloudFront console/CLI when it
# changes; it is not part of this asset push.
#
# Usage: ./tools/deploy.sh
set -euo pipefail
export PYTHONIOENCODING=utf-8

# The book's roots and names, asked of the book — never spelled here.  They
# decide both what is read locally and the names things are uploaded under.
DERIVED=$(uv run python -m wikikit.corpora derived)
IMAGES=$(uv run python -m wikikit.corpora images)
MAPS_JSON=$(uv run python -m wikikit.corpora data maps.json)
# Every value ASSERTED non-empty before use: the article sync below runs with
# --delete, and an empty root must stop the deploy, not point it elsewhere.
: "${DERIVED:?no output root}" "${IMAGES:?no image root}" "${MAPS_JSON:?}"
EXPORT_DIR="$DERIVED/articles"
START=$(date +%s)
elapsed() { local s=$(( $(date +%s) - START )); printf "%d:%02d" $((s/60)) $((s%60)); }

echo "============================================"
echo "  Deploy to britannica11.org"
echo "  Started: $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"

# BEFORE ANYTHING ELSE: is this corpus the output of a rebuild that finished its
# gates, and has anything written to it since?  The header above asks a human to
# run this "ONLY right after a clean FULL rebuild you have reviewed" — an
# instruction judged in the moment by whoever wants to ship.  This is that
# instruction as a check.  ~40ms.
echo "  Verifying the corpus against the last completed rebuild..."
uv run python tools/diagnostics/corpus_stamp.py --check

echo "  Uploading articles to S3..."
# Cache policy is load-bearing here: article JSONs are content-addressed ({hash}.json,
# immutable — a hash's bytes never change) so they cache hard; but index.json /
# contributors.json are rewritten every deploy, so they MUST revalidate (no-cache).
# Shipping them cacheable is what broke navigation for returning users on 2026-07-15: browsers held
# the pre-deploy index/contributors and resolved every link to a now-deleted old filename.
aws s3 sync "$EXPORT_DIR" s3://britannica11.org/data/articles/ --delete \
  --cache-control "public, max-age=31536000, immutable" \
  --exclude "index.json" --exclude "contributors.json"
# index.json (~18.6MB) exceeds CloudFront's 10MB on-the-fly gzip cap, so it was
# shipping RAW — an 18.6MB download on the render path of the index page + the
# typeahead everywhere (~3s at 50Mbps).  Pre-compress it: a stored gzip object
# is not subject to the size cap, Content-Encoding: gzip is honoured by every
# HTTP client, and fetch().json() decompresses transparently — no viewer change.
# ~18.6MB -> ~2.6MB.  Keeps no-cache (the object is still rewritten every deploy).
gzip -9 -c "$EXPORT_DIR/index.json" > "$EXPORT_DIR/index.json.gz"
aws s3 cp "$EXPORT_DIR/index.json.gz" s3://britannica11.org/data/articles/index.json \
  --cache-control "no-cache" --content-type "application/json" \
  --content-encoding "gzip"
rm -f "$EXPORT_DIR/index.json.gz"
# contributors.json (1.9MB) is under the cap → CloudFront already brotli's it.
aws s3 cp "$EXPORT_DIR/contributors.json" s3://britannica11.org/data/articles/contributors.json \
  --cache-control "no-cache" --content-type "application/json"

# Images and scans are static assets.  Always upload with a sensible
# Cache-Control so a re-uploaded scan (splice, vol-20 quality swap)
# actually reaches users in their normal browser windows on the next
# page load.  Without this header browsers fall back to heuristic
# freshness and serve the OLD bytes for hours after a CloudFront
# invalidation has already refreshed the CDN.
echo "  Uploading images to S3..."
# Don't pass --content-type for the images dir — files are mixed
# jpg/png/gif and the sync command would force one type for all.
# aws s3 sync auto-detects content-type from extension by default.
aws s3 sync "$IMAGES/" s3://britannica11.org/data/images/ \
  --size-only \
  --cache-control "public, max-age=300, must-revalidate"
echo "  Uploading scans to S3..."
aws s3 sync "$DERIVED/scans/" s3://britannica11.org/data/scans/ \
  --size-only \
  --cache-control "public, max-age=300, must-revalidate" \
  --content-type "image/jpeg"

echo "  Uploading derived JSON (printed pages, scan map, classified TOC) — no-cache..."
# Regenerated every deploy and read client-side to build links/pages, so they MUST
# revalidate (no-cache) — a stale copy of these is how returning users broke on 2026-07-15.
for j in printed_pages printed_pages_leaf scan_map classified_toc fm_first_content volumes; do
  aws s3 cp "$DERIVED/$j.json" "s3://britannica11.org/data/$j.json" \
    --content-type "application/json" --cache-control "no-cache"
done
# maps.json is hand-curated source (lives at data/maps.json, not data/derived/)
aws s3 cp "$MAPS_JSON" s3://britannica11.org/data/maps.json \
  --content-type "application/json" --cache-control "no-cache"

# Regenerate the corpus fingerprint HERE, immediately before shipping it, so the
# stamp provably describes the bytes this deploy uploaded.  Generating it only in
# the rebuild would let a deploy run against a corpus changed since — and because
# this script has no `set -e`, a missing or stale stamp would not stop the
# deploy: S3 would keep the PREVIOUS stamp, pinning every reader to the previous
# build's `?v=` and restoring the exact immutable-cache staleness the stamp
# exists to defeat.  It costs ~5s and is deterministic, so running it twice
# (rebuild + here) yields the same value.
# The site: the engine's pages filled with this book's names, beside the book's
# own pages, in the ONE folder every upload below reads from.
SITE=data/derived/site
echo "  Assembling the site..."
uv run python -m wikikit.site.build || {
  echo "FATAL: could not assemble the site — refusing to deploy." >&2
  exit 1
}

echo "  Stamping corpus fingerprint..."
uv run python -m wikikit.site.stamp || {
  echo "FATAL: could not stamp the corpus fingerprint — refusing to deploy," >&2
  echo "       because shipping the previous stamp silently serves stale articles." >&2
  exit 1
}

echo "  Uploading viewer (HTML + JS = no-cache; content isn't hashed yet, so revalidate)..."
# HTML shell + generated pages: no-cache so a deploy is never served stale. A cached shell/JS
# against a fresh corpus resolves every link to a deleted old filename — the 2026-07-15 regression.
# (The heavy stuff — article JSONs, images, scans — still caches hard; only these small files
# revalidate. Permanent fix is content-hashed asset names → immutable; see the queued item.)
for f in viewer index search scans maps contributors home preface topics \
         ancillary ancillary-prefatory-note ancillary-index-preface ancillary-abbreviations \
         about download; do
  aws s3 cp "$SITE/$f.html" "s3://britannica11.org/$f.html" \
    --content-type "text/html; charset=utf-8" --cache-control "no-cache"
done
# build-stamp.js carries the corpus fingerprint the viewer appends to article
# fetches as `?v=`.  It MUST stay no-cache: a stale stamp would keep pointing at
# the previous build's URL, which is precisely the immutable-cache staleness the
# stamp exists to defeat.
for f in search-api article-urls typeahead gc-gate build-stamp; do
  aws s3 cp "$SITE/$f.js" "s3://britannica11.org/$f.js" \
    --content-type "application/javascript" --cache-control "no-cache"
done
aws s3 cp "$SITE/favicon.svg" s3://britannica11.org/favicon.svg \
  --content-type "image/svg+xml" --cache-control "public, max-age=86400"
# The title page on the home page: the complete edition's EPUB cover.
aws s3 cp "$SITE/cover.jpg" s3://britannica11.org/cover.jpg \
  --content-type "image/jpeg" --cache-control "public, max-age=86400"
# The Greek face (GFS Didot, the engine's pages' @font-face) and its licence.
# A font's bytes do not change under its name; a new version gets a new name.
for f in gfs-didot-regular gfs-didot-italic gfs-didot-bold gfs-didot-bold-italic; do
  aws s3 cp "$SITE/$f.woff2" "s3://britannica11.org/$f.woff2" \
    --content-type "font/woff2" --cache-control "public, max-age=2592000"
done
aws s3 cp "$SITE/gfs-didot-OFL.txt" s3://britannica11.org/gfs-didot-OFL.txt \
  --content-type "text/plain; charset=utf-8" --cache-control "public, max-age=86400"

echo "  Uploading Reader's Guide (72 pages + 1 image)..."
for f in "$SITE"/readers-guide.html \
         "$SITE"/readers-guide-part-*.html \
         "$SITE"/readers-guide-ch*.html; do
  aws s3 cp "$f" "s3://britannica11.org/$(basename "$f")" \
    --content-type "text/html; charset=utf-8" \
    --cache-control "no-cache"
done
aws s3 cp "$SITE/readers-guide-i_008.jpg" s3://britannica11.org/readers-guide-i_008.jpg

echo "  Invalidating CloudFront..."
aws cloudfront create-invalidation --distribution-id E24BJKH0IB4I6 --paths "/*" > /dev/null

echo "  Indexing search (via EC2)..."
EC2_HOST="search.aaronhaspel.com"
EC2_KEY="${EC2_KEY:-D:/work/web/cloudinstall/britannica11.pem}"
# Ship the indexer AND markers.py (pure-stdlib) so the EC2 copies match the
# repo and index_search.py imports the SAME marker->text converter the
# export uses — one definition, no drifting EC2 copy of the strip logic.
# Both are the ENGINE's: ask the installed wikikit where they live.
MARKERS_PY=$(uv run python -c "import wikikit.markers as m; print(m.__file__)")
: "${MARKERS_PY:?cannot locate wikikit.markers}"
INDEXER_PY="$(dirname "$MARKERS_PY")/site/index_search.py"
[ -f "$INDEXER_PY" ] || { echo "no $INDEXER_PY"; exit 1; }
scp -i "$EC2_KEY" \
  "$INDEXER_PY" \
  "$MARKERS_PY" \
  ec2-user@"$EC2_HOST":~/
ssh -i "$EC2_KEY" ec2-user@"$EC2_HOST" \
  "aws s3 sync s3://britannica11.org/data/articles/ ~/articles/ --delete --quiet && MEILI_MASTER_KEY=\"\$(cat ~/.meili_master_key)\" MEILI_INDEX=articles python3 ~/index_search.py"

echo "  Deploy complete. [$(elapsed)]"

# --- Deploy preflight (was Phase 9) ---
# Verify every asset referenced by the viewer HTML is reachable on
# britannica11.org.  Catches the "shipped HTML that references a file we forgot
# to upload" bug class (the article-urls.js near-miss on 2026-04-22).  set -e
# ensures the success banner below is not printed if a reference is missing.
echo
echo "=== Deploy preflight [$(elapsed)] ==="
uv run python tools/diagnostics/check_deploy_refs.py

echo
echo "============================================"
echo "  Deploy finished. Total time: $(elapsed)"
echo "  Finished: $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
