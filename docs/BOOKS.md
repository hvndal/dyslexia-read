# Free picture books

The books inside the app: `DyslexiaRead/Resources/Books`. They are made from one Markdown file per book and need no network.

    tools/books/src/<id>.md        the text, with the pictures in place. Edit this.
    DyslexiaRead/Resources/Books/<id>/      pictures (WebP), cover.webp, text.txt (made)
    DyslexiaRead/Resources/Books/catalog.json   (made)

    python3 tools/books/picture.py IN OUT.webp [--long 1400] [--crop x,y,w,h] [--cover]
    python3 tools/books/build.py           makes text.txt and catalog.json, then runs every check
    python3 tools/books/build.py --check   checks only (this runs in CI)

## A book file

    ---
    id: a-home-in-sweden
    title: A Home in Sweden
    short: A Home in Sweden
    byline: Pictures by Carl Larsson
    kind: places
    blurb: A red house, a big family and a painter who drew every room.
    credit: Pictures: Carl Larsson (1853-1919), Nationalmuseum, Stockholm. Public domain. Words: Lagom.
    language: en
    order: 30
    sources: https://... https://...
    ---
    ## The red house

    First paragraph.

    ![A red wooden house behind a green garden.](house.webp "The house in Sundborn")

    Next paragraph.

- `short` is the title under a cover: at most 20 letters. `kind`: story, poem, nature, space, places or art. `blurb`: one or two
  sentences, at most 150 letters. `credit` names everyone the licence asks for. `sources` is for us and is not shown.
- `## ` starts a chapter. A picture stands alone between blank lines. The text in [brackets] is read aloud by VoiceOver: it says what
  can be seen, in one sentence of at most 200 letters. The text in "quotes" is the short caption, at most 60 letters.
- Straight quotes and apostrophes in the file are fine. No tables, no footnotes, no links in the text.

## What a book must be

- **Free to use in a paid app in every country**: everyone who made the words or the pictures died in 1943 or earlier and it was
  published before 1931, or it is work of the US government, or a museum marks it CC0, or it is CC BY (then credit and link).
  Never "non-commercial". The proof is in `sources`.
- Project Gutenberg's name and licence text are taken out (their rules ask for that when a book is changed or sold in an app).
- Kind to the eyes: no harsh stripes, no flashes of pure white where it can be helped.
- Kind to people: old books are read first. A sentence that insults a group of people is cut, and `credit` says "shortened".
- Pictures: at most 1400 px on the long side, 8 to 14 per book, a book at most 1.8 MB. Covers are 600 x 790.

## Words we write ourselves

Plain American English that a tired adult and a ten year old both enjoy. Sentences of 6 to 16 words. One idea in each. Concrete
words. No lists of dates. A quiet smile is welcome. Every fact has a source that was opened and read. Nothing is invented: what a
person felt or said is only there when a source says so. 550 to 900 words, 5 to 9 chapters, a picture every 60 to 100 words.
