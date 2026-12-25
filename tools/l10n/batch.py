#!/usr/bin/env python3
"""Hand strings to a translator as a numbered list and read the answer back.

  python3 tools/l10n/batch.py out DIR              every string that at least one language still lacks
  python3 tools/l10n/batch.py out DIR --locale ja  every string that language lacks
  python3 tools/l10n/batch.py in DIR LOCALE FILE   check FILE and add it to tools/l10n/work/LOCALE.json

Run extract.py first. DIR gets:
- strings.txt: one line per string, `number<TAB>English`, under the name of the screen it is on. `number*` counts something.
- have/<locale>.txt: `English<TAB>translation` of the short strings that are translated already, so words stay the same.

FILE has one line per string: `number<TAB>translation`. A string that counts has one line per plural form the language needs
(locales.py): `number.one<TAB>...`, `number.other<TAB>...`. `in` writes nothing while a line is missing or wrong.
"""
import argparse
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import locales as L  # noqa: E402
import merge as M  # noqa: E402

GLOSSARY_LENGTH = 48


def read(path):
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}


def missing(source, work):
    """Keys without a usable translation in `work`."""
    out = []
    for key, src in source.items():
        val = work.get(key)
        texts = list(val.values()) if isinstance(val, dict) else [val]
        if not texts or any(not isinstance(t, str) or not t.strip() for t in texts):
            out.append(key)
    return out


def screen(src):
    return pathlib.PurePath(src["files"][0]).stem if src["files"] else "Other"


def one_line(text):
    return text.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", " ")


def from_line(text):
    return re.sub(r"\\(.)", lambda m: {"n": "\n"}.get(m.group(1), m.group(1)), text)


def listing(source, keys):
    """The numbered list and the keys in its order. Strings of one screen stand together, in the order of the code's files."""
    order = sorted(keys, key=lambda k: (source[k]["files"][:1], list(source).index(k)))
    lines, last = [], None
    for n, key in enumerate(order, 1):
        src = source[key]
        if screen(src) != last:
            last = screen(src)
            lines += ["", f"# {last}"]
        en = M.en_other(src)
        if len(L.placeholders(en)) > 1:
            en = L.positionalize(en)
        lines.append(f"{n}{'*' if src['plural'] else ''}\t{one_line(en)}")
    return "\n".join(lines).strip() + "\n", order


def glossary(source, work, skip):
    lines = []
    for key, src in source.items():
        val = work.get(key)
        if key in skip or not val:
            continue
        en, text = M.en_other(src), val.get("other", "") if isinstance(val, dict) else val
        if len(en) <= GLOSSARY_LENGTH and text:
            lines.append(f"{one_line(en)}\t{one_line(text)}")
    return "\n".join(sorted(lines, key=str.lower)) + "\n"


def parse(text, source, order, locale):
    """Return (translations, problems)."""
    got, problems = {}, []
    needed = L.required_categories(locale)
    for raw in text.splitlines():
        if not raw.strip() or raw.startswith("#"):
            continue
        m = re.match(r"^(\d+)\*?(?:\.(\w+))?\t(.*)$", raw)
        if not m or not 1 <= int(m.group(1)) <= len(order):
            problems.append(f"not a line of the list: {raw[:80]!r}")
            continue
        n, category, value = int(m.group(1)), m.group(2), from_line(m.group(3).strip())
        key = order[n - 1]
        if source[key]["plural"]:
            if category is None and needed != ["other"]:
                problems.append(f"{n}: counts something, needs {', '.join(needed)}")
            else:
                got.setdefault(key, {})[category or "other"] = value
        elif category:
            problems.append(f"{n}: does not count anything, no form .{category}")
        else:
            got[key] = value
    problems += [f"{n}: missing ({M.en_other(source[k])[:50]!r})" for n, k in enumerate(order, 1) if k not in got]
    errors, _ = M.validate_locale(locale, {k: source[k] for k in got}, got)
    number = {k: n for n, k in enumerate(order, 1)}
    for e in errors:
        key = next((k for k in sorted(got, key=len, reverse=True) if repr(k) in e), None)
        problems.append(f"{number[key]}: {e}" if key else e)
    return got, problems


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="command", required=True)
    o = sub.add_parser("out")
    o.add_argument("dir", type=pathlib.Path)
    o.add_argument("--locale")
    i = sub.add_parser("in")
    i.add_argument("dir", type=pathlib.Path)
    i.add_argument("locale", choices=[l for l in L.LOCALES if l != "en"])
    i.add_argument("file", type=pathlib.Path)
    a = ap.parse_args(argv)
    source = read(M.SOURCE_JSON)
    if a.command == "out":
        locs = [a.locale] if a.locale else [l for l in L.LOCALES if l != "en"]
        work = {l: read(M.WORK_DIR / f"{l}.json") for l in locs}
        keys = {k for l in locs for k in missing(source, work[l])}
        text, order = listing(source, keys)
        (a.dir / "have").mkdir(parents=True, exist_ok=True)
        (a.dir / "strings.txt").write_text(text, encoding="utf-8")
        (a.dir / "keys.json").write_text(json.dumps(order, ensure_ascii=False, indent=0), encoding="utf-8")
        for l in locs:
            (a.dir / "have" / f"{l}.txt").write_text(glossary(source, work[l], keys), encoding="utf-8")
        print(f"{len(order)} strings, {sum(source[k]['plural'] for k in order)} of them count something -> {a.dir / 'strings.txt'}")
        return 0
    order = json.loads((a.dir / "keys.json").read_text(encoding="utf-8"))
    got, problems = parse(a.file.read_text(encoding="utf-8"), source, order, a.locale)
    if problems:
        print("\n".join(problems))
        print(f"{len(problems)} problem(s), nothing written")
        return 1
    path = M.WORK_DIR / f"{a.locale}.json"
    work = {k: v for k, v in read(path).items() if k in source}
    work.update(got)
    in_order = {k: work[k] for k in source if k in work}
    path.write_text(json.dumps(in_order, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(got)} strings added to {path.name}, {len(missing(source, work))} still missing")
    return 0


if __name__ == "__main__":
    sys.exit(main())
