#!/usr/bin/env python3
"""Build DyslexiaRead/Resources/Localizable.xcstrings and InfoPlist.xcstrings.

  python3 tools/l10n/merge.py                 all 27 locales, strict: any gap is an error, nothing is written
  python3 tools/l10n/merge.py --english-only  catalog with `en` only (works before any translation exists)
  python3 tools/l10n/merge.py --locales de,fr strict for just those locales (English is always included)
  python3 tools/l10n/merge.py --template pl   create/extend tools/l10n/work/pl.json with empty entries to fill

Inputs: tools/l10n/source.json (from extract.py) and tools/l10n/work/<locale>.json, a flat object
{key: "text"} or, for plural-sensitive keys, {key: {"one": "...", "few": "...", "other": "..."}} with the CLDR
categories the locale needs (see locales.py).
"""
import argparse
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import locales as L  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE_JSON = ROOT / "tools/l10n/source.json"
WORK_DIR = ROOT / "tools/l10n/work"
CATALOG = ROOT / "DyslexiaRead/Resources/Localizable.xcstrings"
INFOPLIST = ROOT / "DyslexiaRead/Resources/InfoPlist.xcstrings"
INFOPLIST_JSON = ROOT / "tools/l10n/infoplist.json"
BRAND = ROOT / "Packages/DRCore/Sources/DRCore/Brand.swift"
PROJECT_YML = ROOT / "project.yml"
OMITTABLE = {"zero", "one", "two"}   # these plural forms may drop the number ("Ein Wort")


class MergeError(Exception):
    def __init__(self, errors):
        super().__init__("\n".join(errors))
        self.errors = errors


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def entry_for(value):
    """value: str or {category: str}"""
    if isinstance(value, dict):
        return {"variations": {"plural": {cat: unit(v) for cat, v in value.items()}}}
    return unit(value)


def english_entry(src):
    return entry_for(src["en"])


def en_other(src):
    return src["en"]["other"] if isinstance(src["en"], dict) else src["en"]


def check_placeholders(text, base, category):
    got = L.placeholders(text)
    if got == base:
        return None
    if category in OMITTABLE and "%int" in base:
        trimmed = list(base)
        trimmed.remove("%int")
        if got == trimmed:
            return None
    return f"placeholders {got} != English {base}"


def validate_locale(locale, source, work):
    """Return (errors, resolved) where resolved is {key: str | {category: str}} for this locale."""
    errors, resolved = [], {}
    allowed, required = L.allowed_categories(locale), L.required_categories(locale)
    for key, src in source.items():
        if key not in work:
            errors.append(f"[{locale}] missing translation: {key!r}")
            continue
        val = work[key]
        base = L.placeholders(en_other(src))
        if src["plural"]:
            if isinstance(val, str):
                if allowed != {"other"}:
                    errors.append(f"[{locale}] {key!r}: plural-sensitive, needs categories {required}, got a plain string")
                    continue
                val = {"other": val}
            if not isinstance(val, dict):
                errors.append(f"[{locale}] {key!r}: expected a string or {{category: string}}")
                continue
            cats = set(val)
            if not set(required) <= cats:
                errors.append(f"[{locale}] {key!r}: missing plural categories {sorted(set(required) - cats)}")
            if not cats <= allowed:
                errors.append(f"[{locale}] {key!r}: categories {sorted(cats - allowed)} are not used by {locale}")
            bad = False
            multi = len(base) > 1
            for cat, text in val.items():
                if not isinstance(text, str) or not text.strip():
                    errors.append(f"[{locale}] {key!r}/{cat}: empty")
                    bad = True
                    continue
                msg = check_placeholders(text, base, cat)
                if not msg and multi and not L.all_positional(text):
                    msg = "several placeholders in a plural entry must be positional (%1$lld, %2$lld)"
                if msg:
                    errors.append(f"[{locale}] {key!r}/{cat}: {msg}")
                    bad = True
            if not bad:
                resolved[key] = {c: val[c] for c in L.ALL_CATEGORIES if c in val}
        else:
            if not isinstance(val, str):
                errors.append(f"[{locale}] {key!r}: not plural-sensitive, expected a plain string")
                continue
            if not val.strip():
                errors.append(f"[{locale}] {key!r}: empty")
                continue
            msg = check_placeholders(val, base, "other")
            if msg:
                errors.append(f"[{locale}] {key!r}: {msg}")
                continue
            resolved[key] = val
    for key in work:
        if key not in source:
            errors.append(f"[{locale}] stale key not in source.json: {key!r}")
    return errors, resolved


def load_work(locale, work_dir=WORK_DIR):
    p = work_dir / f"{locale}.json"
    if not p.exists():
        return None
    return json.loads(p.read_text(encoding="utf-8"))


def build_catalog(source, work_by_locale, locales):
    """Return catalog dict. Raises MergeError listing every problem."""
    errors, resolved_by_locale = [], {}
    for loc in locales:
        if loc == "en":
            continue
        work = work_by_locale.get(loc)
        if work is None:
            errors.append(f"[{loc}] no work file tools/l10n/work/{loc}.json")
            continue
        e, resolved = validate_locale(loc, source, work)
        errors += e
        resolved_by_locale[loc] = resolved
    if errors:
        raise MergeError(errors)
    strings = {}
    for key in sorted(source):
        src = source[key]
        locs = {}
        if "en" in locales:
            locs["en"] = english_entry(src)
        for loc in locales:
            if loc != "en":
                locs[loc] = entry_for(resolved_by_locale[loc][key])
        item = {}
        if src.get("comment"):
            item["comment"] = src["comment"]
        item["extractionState"] = "manual"
        item["localizations"] = dict(sorted(locs.items()))
        strings[key] = item
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def brand_name():
    m = re.search(r'appName\s*=\s*"([^"]+)"', BRAND.read_text(encoding="utf-8"))
    return m.group(1) if m else None


def project_display_name():
    if not PROJECT_YML.exists():
        return None
    m = re.search(r"^\s*CFBundleDisplayName:\s*(.+?)\s*$", PROJECT_YML.read_text(encoding="utf-8"), re.M)
    return m.group(1).strip("\"'") if m else None


def build_infoplist(name, extra=None):
    """CFBundleDisplayName is a brand name: identical in every locale. The permission texts come from infoplist.json."""
    extra = extra if extra is not None else json.loads(INFOPLIST_JSON.read_text(encoding="utf-8"))
    strings = {
        "CFBundleDisplayName": {
            "comment": "App name on the Home Screen. A brand name: keep it identical in every language.",
            "extractionState": "manual",
            "localizations": {loc: unit(name) for loc in sorted(L.LOCALES)},
        }
    }
    for key, entry in extra.items():
        if key.startswith("_"):
            continue
        strings[key] = {
            "comment": entry["comment"],
            "extractionState": "manual",
            "localizations": {loc: unit(entry["values"][loc]) for loc in sorted(entry["values"])},
        }
    return {"sourceLanguage": "en", "strings": dict(sorted(strings.items())), "version": "1.0"}


def dumps(obj):
    return json.dumps(obj, ensure_ascii=False, indent=2, separators=(",", " : ")) + "\n"


def template(locale, source, work_dir=WORK_DIR):
    """Create or extend work/<locale>.json with empty entries for keys it lacks."""
    p = work_dir / f"{locale}.json"
    work = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
    req = L.required_categories(locale)
    added = 0
    for key, src in source.items():
        if key in work:
            continue
        work[key] = {c: "" for c in req} if src["plural"] and req != ["other"] else ""
        added += 1
    work_dir.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(dict(sorted(work.items())), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return p, added


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--english-only", action="store_true")
    ap.add_argument("--locales", help="comma separated subset (default: all 27)")
    ap.add_argument("--template", metavar="LOCALE")
    ap.add_argument("--source", type=pathlib.Path, default=SOURCE_JSON)
    ap.add_argument("--work-dir", type=pathlib.Path, default=WORK_DIR)
    ap.add_argument("--out", type=pathlib.Path, default=CATALOG)
    ap.add_argument("--infoplist-out", type=pathlib.Path, default=INFOPLIST)
    a = ap.parse_args(argv)
    source = json.loads(a.source.read_text(encoding="utf-8"))
    if a.template:
        if a.template not in L.LOCALES or a.template == "en":
            print(f"unknown locale {a.template}")
            return 2
        p, n = template(a.template, source, a.work_dir)
        print(f"{p}: added {n} empty entries")
        return 0
    if a.english_only:
        locales = ["en"]
    elif a.locales:
        locales = a.locales.split(",")
        bad = [x for x in locales if x not in L.LOCALES]
        if bad:
            print(f"unknown locales: {bad}")
            return 2
        if "en" not in locales:
            # English is always written: without it plural-sensitive keys have no source plural forms
            # (Xcode and lint.py then report "English lacks plural variations").
            locales.insert(0, "en")
    else:
        locales = list(L.LOCALES)
    work = {loc: load_work(loc, a.work_dir) for loc in locales if loc != "en"}
    name, yml = brand_name(), project_display_name()
    if not name or (yml and yml != name):
        print(f"ERROR: Brand.appName {name!r} and project.yml CFBundleDisplayName {yml!r} differ")
        return 1
    try:
        catalog = build_catalog(source, work, locales)
    except MergeError as e:
        for line in e.errors[:100]:
            print("ERROR:", line)
        if len(e.errors) > 100:
            print(f"... and {len(e.errors) - 100} more")
        print(f"{len(e.errors)} problems; catalog not written")
        return 1
    a.out.write_text(dumps(catalog), encoding="utf-8")
    a.infoplist_out.write_text(dumps(build_infoplist(name)), encoding="utf-8")
    print(f"wrote {a.out.relative_to(ROOT) if a.out.is_relative_to(ROOT) else a.out}: {len(catalog['strings'])} keys, "
          f"locales {','.join(locales)}")
    print(f"wrote {a.infoplist_out.relative_to(ROOT) if a.infoplist_out.is_relative_to(ROOT) else a.infoplist_out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
