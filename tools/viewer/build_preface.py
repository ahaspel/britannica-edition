"""Build the static Editorial Preface page from raw Wikisource wikitext.

Run manually when the Editorial Preface ever needs regeneration:

    uv run python tools/viewer/build_preface.py

Reads `data/raw/wikisource/vol_01/vol01-page{0010..0023}.json` and emits a
fully static `tools/viewer/preface.html` — same shell as the ancillary
pages, with the body, TOC, and footnotes pre-rendered.

The wikitext → HTML step is `wikikit.render.ancillary.render_pages` — the SAME
preprocess → walker → renderer the corpus goes through.  This file owns
only what is page-specific: which leaves, the per-page corrections, the
masthead-title drop (the page header already says "Editorial Preface"),
and the shell/TOC/Notes assembly.  (It used to own a parallel regex
mini-pipeline — noinclude strip, template unwrappers, a catch-all
`{{…}}` strip, its own paired-regex marker decoder — sweeper-campaign
item K1; all of it is dissolved into the one pipeline, which also
recognizes what the regexes never did: the author links, the article
links, and the outline structures now render instead of flattening.)

Editorial Preface content is frozen (1910).  Build once, commit.
"""
from __future__ import annotations

import io
import sys
from pathlib import Path

# IDEMPOTENT.  Both this module and build_ancillary_pages force UTF-8 here,
# and build_ancillary_pages imports build_toc_html from this one — so the
# second rewrap wrapped an already-wrapped stdout and closed the first,
# turning every later print into "I/O operation on closed file".  Wrap only
# if the stream is not already UTF-8.
if (sys.stdout.encoding or "").lower().replace("-", "") != "utf8":
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8",
                                  errors="replace")

from wikikit.render.ancillary import footnotes_html, render_pages  # noqa: E402
from wikikit.source_pages import load_pages

VOL = 1
# Editorial Preface only; pp.6-9 are the Prefatory Note.  Per-page (`vol:page`)
# corrections.json patches apply at the SAME granularity as the article
# pipeline, i.e. per source page before the stream join.
PAGES = range(10, 24)
OUTPUT = Path("tools/viewer/preface.html")


def preface_pages() -> list[tuple[int, str]]:
    """The preface leaves, through the one raw reader — which applies the
    per-page corrections and RAISES if a leaf of this named range is missing,
    rather than silently emitting a preface with a hole in it."""
    return [(p.page, p.text) for p in load_pages(VOL, pages=PAGES)[0]]


PAGE_TEMPLATE = """<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Editorial Preface &mdash; Encyclop&aelig;dia Britannica, 11th Edition</title>
  <style>
    :root {{
      --bg: #f5f1eb; --panel: #fdfcf9; --text: #2c2416;
      --muted: #6b5e4f; --border: #d4cab8; --link: #7b3f00;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: Georgia, "Times New Roman", "Cambria Math", "Segoe UI Symbol", "Noto Sans Symbols 2", serif;
      background: var(--bg); color: var(--text); line-height: 1.7;
    }}
    .page {{ max-width: 960px; margin: 0 auto; padding: 24px; }}
    .card {{ background: var(--panel); border: 1px solid var(--border);
      border-radius: 2px; padding: 20px 24px; margin-bottom: 20px; }}
    h1 {{ margin-top: 0; font-size: 1.8rem; font-variant: small-caps;
      letter-spacing: 0.06em; color: #2c2416; }}
    a {{ color: var(--link); text-decoration: none; }}
    a:hover {{ text-decoration: underline; background: rgba(139, 115, 85, 0.08); border-radius: 2px; }}
    .meta {{ color: var(--muted); font-size: 0.95rem; font-style: italic; margin-bottom: 16px; }}
    .preface-body {{ margin-right: 160px; position: relative; font-size: 1.08rem; }}
    .preface-body p {{ text-indent: 1.5em; margin: 0 0 0.5em 0; position: relative; }}
    .preface-body p:first-of-type {{ text-indent: 0; }}
    /* The print's drop initial ({{{{dropinitial|I}}}}): the pipeline carries the
       LETTER as content and treats the sizing as droppable print furniture, so
       the drop-cap look is page presentation — ::first-letter, no markup. */
    .preface-body p:first-of-type::first-letter {{
      font-size: 3.2em; float: left; line-height: 0.8;
      margin: 0.05em 2px 0 0; color: #5c4a32;
    }}
    .preface-body .centered {{ text-align: center; font-style: italic;
      margin: 1.2em 0 0.5em; text-indent: 0; }}
    .shoulder-heading {{
      position: absolute; right: -170px; width: 150px;
      font-family: Georgia, "Times New Roman", "Cambria Math", "Segoe UI Symbol", "Noto Sans Symbols 2", serif;
      font-size: 0.65rem; font-style: italic; color: #8b7355;
      padding-right: 0.6em; text-align: left; text-indent: 0;
    }}
    @media (max-width: 900px) {{
      .preface-body {{ margin-right: 0; }}
      .shoulder-heading {{
        position: static; display: block; width: auto;
        margin: 0.5em 0 0.2em; font-weight: 600; color: var(--text);
      }}
    }}
    .small-caps {{ font-variant: small-caps; }}
    .footnote-ref a {{ color: #7b3f00; text-decoration: none;
      font-size: 1em; font-weight: 700; padding: 0 2px; cursor: pointer; }}
    .footnotes {{ border-top: 1px solid #8b7355; margin-top: 32px;
      padding-top: 16px; font-size: 0.88rem; color: var(--muted); line-height: 1.5; }}
    .footnotes h3 {{ font-size: 0.85rem; font-variant: small-caps;
      letter-spacing: 0.05em; color: #8b7355; margin-bottom: 10px; }}
    .footnotes ol {{ padding-left: 24px; list-style: none; }}
    .footnotes li {{ margin-bottom: 6px; text-indent: -1.5em; padding-left: 1.5em; }}
    .footnotes li a {{ color: #8b7355; text-decoration: none;
      font-weight: 600; margin-right: 2px; }}
    .toc {{ background: var(--bg); border: 1px solid var(--border);
      border-radius: 8px; padding: 12px 16px; margin-bottom: 20px; font-size: 0.9rem; }}
    .toc h3 {{ margin: 0 0 8px 0; font-size: 0.95rem; color: var(--muted); }}
    .toc ol {{ margin: 0; padding-left: 20px; columns: 2; column-gap: 24px; }}
    .toc li {{ margin-bottom: 3px; }}
    .toc a {{ color: var(--text); font-size: 0.88rem; }}
    .header-divider {{ text-align: center; color: #8b7355; font-size: 1.6rem;
      margin: -6px 0 14px; letter-spacing: 0.3em; user-select: none; }}
  </style>
  <link rel="icon" type="image/svg+xml" href="/favicon.svg">
</head>
<body>
  <div class="page">
    <div class="card">
      <div style="display: flex; align-items: center; justify-content: space-between; margin-bottom: 12px;">
        <h1 style="margin: 0; font-variant: normal; letter-spacing: 0.02em; font-size: 1.3rem; font-style: italic; color: #5c4a32;"><a href="/home.html" style="color: inherit; text-decoration: none; font-style: normal;"><svg viewBox="0 0 32 32" width="32" height="32" style="vertical-align: middle; margin-right: 10px;" aria-hidden="true"><rect x="1" y="1" width="30" height="30" fill="none" stroke="currentColor" stroke-width="1"/><rect x="3.5" y="3.5" width="25" height="25" fill="none" stroke="currentColor" stroke-width="0.6"/><text x="16" y="22" text-anchor="middle" font-family="Georgia, serif" font-size="16" fill="currentColor" style="letter-spacing:-0.3px">EB</text></svg><span style="font-style: italic;">Encyclop&aelig;dia Britannica, 11th Edition</span></a></h1>
        <div style="font-size: 0.9rem;">
          <a href="/index.html">Articles</a>
          &nbsp;&middot;&nbsp;
          <a href="/contributors.html">Contributors</a>
          &nbsp;&middot;&nbsp;
          <a href="/topics.html">Topics</a>
          &nbsp;&middot;&nbsp;
          <a href="/ancillary.html">Ancillary</a>
          &nbsp;&middot;&nbsp;
          <a href="/download.html">Download</a>
        </div>
      </div>
      <h2 style="margin: 0 0 14px; font-size: 1.25rem; font-weight: normal; font-variant: small-caps; letter-spacing: 0.06em; color: #5c4a32;">Editorial Preface</h2>
      <div class="meta">By <a href="/contributors.html?q=Hugh+Chisholm" style="color: var(--muted);">Hugh Chisholm</a> &middot; London, December 10, 1910 &middot; <a href="scans.html?vol=1&start=17&end=30&label=Editorial+Preface&back=ancillary.html" style="color: var(--muted);">View source scans &rarr;</a></div>
    </div>
    <div class="header-divider">&#x223C;&#x25C6;&#x223C;</div>
    <div class="card">
      <div class="preface-body">{TOC}{BODY}{FOOTNOTES}</div>
    </div>
  </div>
<script src="/gc-gate.js"></script>
<script data-goatcounter="https://britannica11.goatcounter.com/count" async src="//gc.zgo.at/count.js" onload="if(window.__gcReady)__gcReady()"></script>
</body>
</html>
"""


def build_toc_html(toc: list[tuple[str, str]]) -> str:
    if not toc:
        return ""
    items = "".join(
        f'<li><a href="#{sid}">{label}.</a></li>' for sid, label in toc)
    return f'<div class="toc"><h3>Contents</h3><ol>{items}</ol></div>'


def main() -> int:
    doc = render_pages(preface_pages(), VOL, drop_leading_title=True)
    page = PAGE_TEMPLATE.format(
        TOC=build_toc_html(doc.toc),
        BODY=doc.body_html,
        FOOTNOTES=footnotes_html(doc.footnotes),
    )
    OUTPUT.write_text(page, encoding="utf-8")
    print(f"Wrote {OUTPUT}: {len(page):,} chars; "
          f"{len(doc.toc)} shoulder headings; {len(doc.footnotes)} footnotes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
