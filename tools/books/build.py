#!/usr/bin/env python3
"""Makes the free books from tools/books/src/*.md and checks them. Rules: docs/BOOKS.md. No packages needed.

    build.py           write text.txt files and catalog.json, then check
    build.py --check   check only: fails when the made files are out of date or a rule is broken"""
import json, re, struct, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC, OUT = ROOT / "tools/books/src", ROOT / "DyslexiaRead/Resources/Books"
KINDS = {"story", "poem", "nature", "space", "places", "art"}
PICTURE = re.compile(r'^!\[(?P<alt>[^\]]+)\]\((?P<file>[a-z0-9_-]+\.webp)(?: "(?P<caption>[^"]*)")?\)$')
MARK = "\ufffc"
problems = []


def say(book, text):
    problems.append(f"{book}: {text}")


def webp_size(path):
    """Width and height from the file header, so the check needs no image library."""
    b = path.read_bytes()[:40]
    if b[:4] != b"RIFF" or b[8:12] != b"WEBP":
        return None
    kind = b[12:16]
    if kind == b"VP8 ":
        w, h = struct.unpack("<HH", b[26:30])
        return w & 0x3FFF, h & 0x3FFF
    if kind == b"VP8L":
        n = struct.unpack("<I", b[21:25])[0]
        return (n & 0x3FFF) + 1, ((n >> 14) & 0x3FFF) + 1
    if kind == b"VP8X":
        return int.from_bytes(b[24:27], "little") + 1, int.from_bytes(b[27:30], "little") + 1
    return None


def smart(text):
    """Straight quotes become the curly ones a book has."""
    text = re.sub(r'(^|[\s(\[\u2014-])"', "\\1\u201c", text).replace('"', "\u201d")
    text = re.sub(r"(^|[\s(\[\u2014\u201c-])'", "\\1\u2018", text).replace("'", "\u2019")
    return text


def read(path):
    raw = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    m = re.match(r"^---\n(.*?)\n---\n(.*)$", raw, re.S)
    if not m:
        say(path.stem, "no front matter")
        return None
    head = {}
    for line in m.group(1).split("\n"):
        if line.strip():
            key, _, value = line.partition(":")
            head[key.strip()] = value.strip()
    book = path.stem
    for key in ("id", "title", "short", "byline", "kind", "blurb", "credit", "language", "order", "sources"):
        if not head.get(key):
            say(book, f"front matter: {key} is missing")
    if head.get("id") != book:
        say(book, "id is not the file name")
    if head.get("kind") not in KINDS:
        say(book, f"unknown kind {head.get('kind')}")
    if len(head.get("short", "")) > 20:
        say(book, f"short title has {len(head['short'])} letters, at most 20")
    if len(head.get("blurb", "")) > 150:
        say(book, f"blurb has {len(head['blurb'])} letters, at most 150")
    folder, paragraphs, pictures = OUT / book, [], []
    for part in re.split(r"\n\s*\n", m.group(2).strip()):
        part = part.strip()
        if not part:
            continue
        hit = PICTURE.match(part)
        if hit:
            size = webp_size(folder / hit["file"]) if (folder / hit["file"]).exists() else None
            if not size:
                say(book, f"picture {hit['file']} is missing or not WebP")
                size = (1, 1)
            if max(size) > 1400:
                say(book, f"picture {hit['file']} is {size[0]}x{size[1]}, at most 1400")
            if max(size) < 700:
                say(book, f"picture {hit['file']} is only {size[0]}x{size[1]}")
            if len(hit["alt"]) > 200:
                say(book, f"description of {hit['file']} has {len(hit['alt'])} letters, at most 200")
            if hit["caption"] and len(hit["caption"]) > 60:
                say(book, f"caption of {hit['file']} has {len(hit['caption'])} letters, at most 60")
            picture = {"file": hit["file"], "width": size[0], "height": size[1], "alt": smart(hit["alt"])}
            if hit["caption"]:
                picture["caption"] = smart(hit["caption"])
            pictures.append(picture)
            paragraphs.append(MARK)
        else:
            if "![" in part or MARK in part:
                say(book, f"a picture that is not alone or not written right: {part[:60]}")
            if re.search(r"https?://|\]\(|\[\d+\]|^\s*\|", part):
                say(book, f"link, footnote or table in the text: {part[:60]}")
            keep_lines = head.get("kind") == "poem" and not part.startswith("#")
            joined = "  \n".join(x.strip() for x in part.split("\n")) if keep_lines else " ".join(part.split())
            paragraphs.append(smart(joined))
    text = "\n\n".join(paragraphs) + "\n"
    if re.search(r"gutenberg", text + json.dumps(head), re.I) and not re.search("gutenberg", head.get("sources", ""), re.I):
        say(book, "names Project Gutenberg")
    if re.search(r"gutenberg", text + head.get("credit", ""), re.I):
        say(book, "names Project Gutenberg in the app")
    words = len([w for w in text.replace(MARK, " ").split() if w not in ("#", "##", "###")])
    used = {p["file"] for p in pictures}
    if len(used) != len(pictures):
        say(book, "a picture is used twice")
    if folder.exists():
        for f in sorted(folder.iterdir()):
            if f.name not in used | {"cover.webp", "text.txt"}:
                say(book, f"file is not used: {f.name}")
        total = sum(f.stat().st_size for f in folder.iterdir())
        if total > 1_800_000:
            say(book, f"{total / 1e6:.1f} MB, at most 1.8")
    if webp_size(folder / "cover.webp") != (600, 790) if (folder / "cover.webp").exists() else True:
        say(book, "cover.webp must be 600x790")
    if not pictures:
        say(book, "no pictures")
    entry = {"id": book, "title": smart(head.get("title", "")), "shortTitle": smart(head.get("short", "")),
             "byline": smart(head.get("byline", "")), "kind": head.get("kind", "story"), "blurb": smart(head.get("blurb", "")),
             "credit": smart(head.get("credit", "")), "language": head.get("language", "en"), "cover": "cover.webp",
             "text": "text.txt", "words": words, "pictures": pictures, "order": int(head.get("order", "0") or 0)}
    return entry, text


def main():
    check = "--check" in sys.argv
    books = [r for r in (read(p) for p in sorted(SRC.glob("*.md"))) if r]
    books.sort(key=lambda b: (b[0]["order"], b[0]["id"]))
    catalog = json.dumps({"version": 1, "books": [b[0] for b in books]}, ensure_ascii=False, indent=1) + "\n"
    made = {OUT / "catalog.json": catalog, **{OUT / e["id"] / "text.txt": t for e, t in books}}
    for path, content in made.items():
        if check:
            if not path.exists() or path.read_text(encoding="utf-8") != content:
                problems.append(f"{path.relative_to(ROOT)} is out of date: run tools/books/build.py")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
    known = {b[0]["id"] for b in books}
    for d in OUT.iterdir() if OUT.exists() else []:
        if d.is_dir() and d.name not in known:
            problems.append(f"folder without a book: {d.name}")
    size = sum(f.stat().st_size for f in OUT.rglob("*") if f.is_file())
    print(f"{len(books)} books, {sum(len(b[0]['pictures']) for b in books)} pictures, "
          f"{sum(b[0]['words'] for b in books)} words, {size / 1e6:.1f} MB")
    for p in problems:
        print("PROBLEM", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
