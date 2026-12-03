#!/usr/bin/env python3
"""Regenerate the Share extension catalogs from tools/l10n/extension_strings.json.

  python3 tools/l10n/extension_catalog.py           write ShareExtension/Localizable.xcstrings and InfoPlist.xcstrings
  python3 tools/l10n/extension_catalog.py --check   write nothing; exit 1 if the files on disk differ from the JSON

extension_strings.json:
  {"displayName": {"key": "CFBundleDisplayName", "comment": "...", "values": {locale: text}},
   "strings": {"<English key>": {"comment": "...", "values": {locale: text}}}}
Every entry must carry all 27 locales (including en). The English text of a string entry is its key.
The strings are the UI text of ShareExtension/*.swift. The extension cannot read the app's catalog, so it has its own.
Validate the result with `python3 tools/l10n/lint.py --extension`.
"""
import argparse
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import locales as L  # noqa: E402
import merge as M  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
STRINGS_JSON = ROOT / "tools/l10n/extension_strings.json"
OUT_DIR = ROOT / "ShareExtension"


def problems(data):
    errs = []
    entries = [("displayName", data.get("displayName"))] + sorted((data.get("strings") or {}).items())
    if not data.get("strings"):
        errs.append("no strings")
    for name, e in entries:
        if not e:
            errs.append(f"[{name}] missing")
            continue
        vals = e.get("values", {})
        for loc in L.LOCALES:
            v = vals.get(loc)
            if not isinstance(v, str) or not v.strip():
                errs.append(f"[{name}] {loc}: missing or empty")
        for loc in set(vals) - set(L.LOCALES):
            errs.append(f"[{name}] unknown locale {loc}")
        if name != "displayName" and vals.get("en") != name:
            errs.append(f"[{name}] en text must equal the key")
    return errs


def build(data):
    strings = {}
    for key in sorted(data["strings"]):
        e = data["strings"][key]
        item = {"comment": e["comment"]} if e.get("comment") else {}
        item["extractionState"] = "manual"
        item["localizations"] = {loc: M.unit(e["values"][loc]) for loc in sorted(L.LOCALES)}
        strings[key] = item
    catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    d = data["displayName"]
    info = {"sourceLanguage": "en", "strings": {d.get("key", "CFBundleDisplayName"): {
        "comment": d.get("comment", ""),
        "extractionState": "manual",
        "localizations": {loc: M.unit(d["values"][loc]) for loc in sorted(L.LOCALES)}}},
        "version": "1.0"}
    return catalog, info


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--strings", type=pathlib.Path, default=STRINGS_JSON)
    ap.add_argument("--out-dir", type=pathlib.Path, default=OUT_DIR)
    a = ap.parse_args(argv)
    data = json.loads(a.strings.read_text(encoding="utf-8"))
    errs = problems(data)
    if errs:
        for e in errs:
            print("ERROR:", e)
        print(f"{len(errs)} problems; nothing written")
        return 1
    catalog, info = build(data)
    targets = [(a.out_dir / "Localizable.xcstrings", catalog), (a.out_dir / "InfoPlist.xcstrings", info)]
    if a.check:
        bad = [p for p, c in targets if not p.exists() or p.read_text(encoding="utf-8") != M.dumps(c)]
        for p in bad:
            print(f"ERROR: {p} is out of date; run tools/l10n/extension_catalog.py")
        return 1 if bad else 0
    a.out_dir.mkdir(parents=True, exist_ok=True)
    for p, c in targets:
        p.write_text(M.dumps(c), encoding="utf-8")
        print(f"wrote {p.relative_to(ROOT) if p.is_relative_to(ROOT) else p}")
    print(f"{len(catalog['strings'])} strings, {len(L.LOCALES)} locales")
    return 0


if __name__ == "__main__":
    sys.exit(main())
