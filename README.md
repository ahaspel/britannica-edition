# Encyclopædia Britannica, Eleventh Edition (1910–1911)

[Read the edition](https://britannica11.org/) · [Downloads](https://britannica11.org/download.html) · [Hugging Face](https://huggingface.co/datasets/britannica11/eb1911) · [TEI on Zenodo](https://doi.org/10.5281/zenodo.22072145)

Explore **36,691 articles and 534 plates** from the Eleventh Edition.
Follow an author’s initials to the contributor index, browse by the original
subject classification or check a passage against its printed page.

The website and research data are free. The download page also offers a
paid EPUB and GoldenDict edition. The TEI collection contains **37,225 documents**,
one for each article and each plate.

## From printed pages to articles

The edition starts with the [Wikisource transcription](https://en.wikisource.org/wiki/EB1911).
The article is the unit a reader consults. The page is the unit a reader
can verify. We keep the connection even when an article spans many pages.

This is the book for which [wikikit](https://github.com/ahaspel/wikikit)
was first built. The [Britannica profile](src/eb1911/__init__.py) supplies
the volume and page conventions. Two good places to follow the editorial work
are [article boundaries](src/eb1911/boundaries.py) and [plate identification](src/eb1911/plates.py).
The latter uses the absence of a printed page number to help distinguish
a plate from an ordinary page and checks separately for title pages.

To report a suspect reading, include the article URL, volume, printed page
and what you see in the scan.

## Run a first test

Use Git, [uv](https://docs.astral.sh/uv/) and Python 3.12 or later.
Clone both repositories into the same parent directory. Skip the first
clone if you already have `wikikit` there.

```sh
git clone https://github.com/ahaspel/wikikit.git
git clone https://github.com/ahaspel/britannica-edition.git
cd britannica-edition
uv sync
uv run pytest -q tests/unit/test_corpora_books.py
```

Run commands from this directory so [book.env](book.env) selects the
correct profile. The [project configuration](pyproject.toml) installs `../wikikit` in editable mode.
The test checks the volume and page conventions. A full rebuild also needs
the source pages and a database configured with `WIKIKIT_DATABASE_URL`
in a private `.env` file.

## License

The code is [MIT licensed](LICENSE). The [Wikisource text](https://en.wikisource.org/wiki/EB1911),
including quotations in the correction data, and the derived website,
datasets, TEI, EPUB and MDX editions are distributed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
Each published bundle includes attribution instructions.
