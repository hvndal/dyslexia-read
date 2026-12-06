#!/usr/bin/env python3
"""Write tools/l10n/delta.json: the keys translators must (re)do since a saved copy of source.json.

  python3 tools/l10n/make_delta.py BEFORE.json                 write delta.json, print counts
  python3 tools/l10n/make_delta.py BEFORE.json --prune-work    also drop stale entries from tools/l10n/work/*.json

delta.json: {key: {en, comment, placeholders, plural, files, status}} with status "new" or "changed".
- new: key not in BEFORE. Keys are the English text (Apple default), so a reworded string shows up here as a new
  key; `replaces` names the removed key it most likely rewords (a hint only, the old translation is not reused).
- changed: an explicit key (theme.<id>.name ...) or plural key whose English, placeholders or plural flag changed.
  --prune-work removes its stale translation from every work file so it is redone.
- removed keys (in BEFORE, gone from code) are listed under "_removed" in the printout and pruned from work files.
- Share extension strings found in ShareExtension/*.swift but missing from extension_strings.json are added as
  "extension:<English text>" entries.
"""
import argparse
import difflib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
L10N = ROOT / "tools/l10n"
SOURCE_JSON = L10N / "source.json"
DELTA_JSON = L10N / "delta.json"
WORK_DIR = L10N / "work"
EXT_JSON = L10N / "extension_strings.json"
EXT_DIR = ROOT / "ShareExtension"
FIELDS = ("en", "placeholders", "plural")
LOCALIZED_RE = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')


def extension_delta():
    known = json.loads(EXT_JSON.read_text(encoding="utf-8")).get("strings", {})
    found = {}
    for p in sorted(EXT_DIR.glob("*.swift")):
        for m in LOCALIZED_RE.finditer(p.read_text(encoding="utf-8")):
            if "\\(" in m.group(1):
                raise SystemExit(f"{p}: interpolated extension string needs manual handling: {m.group(1)!r}")
            found.setdefault(m.group(1), set()).add(str(p.relative_to(ROOT)))
    new = {k: v for k, v in found.items() if k not in known}
    unused = [k for k in known if k not in found]
    return new, unused


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("before", type=pathlib.Path)
    ap.add_argument("--prune-work", action="store_true")
    a = ap.parse_args(argv)
    before = json.loads(a.before.read_text(encoding="utf-8"))
    after = json.loads(SOURCE_JSON.read_text(encoding="utf-8"))

    new = [k for k in after if k not in before]
    removed = [k for k in before if k not in after]
    changed = [k for k in after if k in before and any(after[k][f] != before[k].get(f) for f in FIELDS)]

    delta = {}
    for k in sorted(new + changed):
        s = after[k]
        e = {"en": s["en"], "comment": s["comment"], "placeholders": s["placeholders"], "plural": s["plural"],
             "files": s["files"], "status": "changed" if k in changed else "new"}
        if k in changed:
            e["previous_en"] = before[k]["en"]
        else:
            close = difflib.get_close_matches(k, removed, n=1, cutoff=0.6)
            if not close:
                close = [r for r in removed if len(r) > 3 and k.startswith(r)][:1]
            if close:
                e["replaces"] = close[0]
        delta[k] = e

    ext_new, ext_unused = extension_delta()
    for text in sorted(ext_new):
        delta[f"extension:{text}"] = {
            "en": text,
            "comment": "Share extension message (ShareExtension/Localizable.xcstrings, not the app catalog). "
                       "Add to tools/l10n/extension_strings.json with all 27 locales.",
            "placeholders": [], "plural": False, "files": sorted(ext_new[text]), "status": "new"}

    DELTA_JSON.write_text(json.dumps(delta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if a.prune_work:
        stale = set(removed) | set(changed)
        for p in sorted(WORK_DIR.glob("*.json")):
            w = json.loads(p.read_text(encoding="utf-8"))
            kept = {k: v for k, v in w.items() if k not in stale}
            if len(kept) != len(w):
                p.write_text(json.dumps(kept, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
                print(f"pruned {len(w) - len(kept)} stale entries from {p.relative_to(ROOT)}")

    print(f"new {len(new)}, changed {len(changed)}, removed {len(removed)}, "
          f"extension new {len(ext_new)}, extension unused {len(ext_unused)}; wrote {DELTA_JSON.relative_to(ROOT)} "
          f"({len(delta)} entries)")
    for k in removed:
        print("  removed:", repr(k))
    for k in ext_unused:
        print("  extension string no longer in code:", repr(k))
    return 0


if __name__ == "__main__":
    sys.exit(main())
