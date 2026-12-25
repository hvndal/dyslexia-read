#!/usr/bin/env python3
"""Lint DyslexiaRead/Resources/Localizable.xcstrings (and InfoPlist.xcstrings).

Checks: valid JSON; sourceLanguage en; every key has every UI locale; no empty strings;
placeholders (%lld %@ %f %lf %d, positional %1$@) match the English source in every locale;
plural variations contain the CLDR categories the locale needs ("other" always, none that the locale lacks);
plural-sensitive keys (per source.json) carry plural variations everywhere and others carry none;
several placeholders inside a plural entry are positional; no string unit in state "new";
keys match source.json both ways; CFBundleDisplayName is identical in every locale and equals Brand.appName.
Exit code 1 on any problem.

Usage: python3 tools/l10n/lint.py [path-to-catalog] [--locales en,de | --english-only] [--source source.json]
       python3 tools/l10n/lint.py --extension   lint the Share extension catalogs (ShareExtension/*.xcstrings)

--extension checks ShareExtension/Localizable.xcstrings: all 27 locales, no empties, placeholders equal to English,
every String(localized:) literal in ShareExtension/*.swift present and no unused key; and InfoPlist.xcstrings:
CFBundleDisplayName in all 27 locales, no empties, at most 24 characters, English equal to project.yml.
"""
import argparse
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import locales as L  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
CATALOG = ROOT / "DyslexiaRead/Resources/Localizable.xcstrings"
INFOPLIST = ROOT / "DyslexiaRead/Resources/InfoPlist.xcstrings"
SOURCE_JSON = ROOT / "tools/l10n/source.json"
LOCALES = L.LOCALES
OMITTABLE = {"zero", "one", "two"}
placeholders = L.placeholders


def strings_of(loc_entry):
    """Yield (variant_name, text, state) for a localisation entry."""
    if "stringUnit" in loc_entry:
        u = loc_entry["stringUnit"]
        yield "", u.get("value", ""), u.get("state", "translated")
    for kind, groups in (loc_entry.get("variations") or {}).items():
        for cat, sub in groups.items():
            for name, t, st in strings_of(sub):
                yield f"{kind}.{cat}{('.' + name) if name else ''}", t, st


def lint_catalog(data, locales=LOCALES, source=None):
    errors = []
    if data.get("sourceLanguage") != "en":
        errors.append("sourceLanguage must be en")
    strings = data.get("strings", {})
    if not strings:
        errors.append("catalog has no strings")
    if source is not None:
        for k in sorted(set(source) - set(strings)):
            errors.append(f"[{k}] in source.json but not in the catalog")
        for k in sorted(set(strings) - set(source)):
            errors.append(f"[{k}] in the catalog but not in source.json")
    for key, entry in strings.items():
        if entry.get("shouldTranslate") is False:
            continue
        locs = entry.get("localizations", {})
        en = locs.get("en")
        # English may be implicit (key == value) for literal keys.
        en_variants = {v: t for v, t, _ in strings_of(en)} if en else {"": key}
        en_ph = {v: placeholders(t) for v, t in en_variants.items()}
        en_plural = bool(en and "variations" in en)
        src_plural = source[key]["plural"] if source and key in source else None
        if src_plural and not en:
            errors.append(f"[{key}] no English localization: a plural-sensitive key needs explicit English plural "
                          f"variations (merge.py always writes English; was this catalog built another way?)")
        elif src_plural is not None and src_plural != en_plural:
            errors.append(f"[{key}] source.json says plural={src_plural} but English "
                          f"{'has' if en_plural else 'lacks'} plural variations")
        base_all = next(iter(en_ph.values())) if en_ph else []
        for loc in locales:
            if loc == "en" and not en:
                continue
            e = locs.get(loc)
            if not e:
                errors.append(f"[{key}] missing locale {loc}")
                continue
            got = list(strings_of(e))
            if not got:
                errors.append(f"[{key}] {loc}: no string")
            for v, t, state in got:
                tag = f"{loc}{('/' + v) if v else ''}"
                if state == "new":
                    errors.append(f"[{key}] {tag}: state is 'new'")
                if not t.strip():
                    errors.append(f"[{key}] {tag}: empty")
                    continue
                base = en_ph.get(v) if v in en_ph else base_all
                ph = placeholders(t)
                if ph != (base or []):
                    cat = v.rsplit(".", 1)[-1] if v.startswith("plural.") else ""
                    trimmed = list(base or [])
                    if cat in OMITTABLE and "%int" in trimmed:
                        trimmed.remove("%int")
                    if ph != trimmed:
                        errors.append(f"[{key}] {tag}: placeholders {ph} != English {base}")
                if v.startswith("plural.") and len(base_all) > 1 and not L.all_positional(t):
                    errors.append(f"[{key}] {tag}: several placeholders in a plural entry must be positional (%1$lld)")
            if "variations" in e:
                cats = {k for g in e["variations"].values() for k in g}
                if "other" not in cats:
                    errors.append(f"[{key}] {loc}: plural variations need 'other'")
                if loc in L.PLURALS:
                    missing = set(L.required_categories(loc)) - cats
                    extra = cats - L.allowed_categories(loc)
                    if missing:
                        errors.append(f"[{key}] {loc}: plural variations miss {sorted(missing)}")
                    if extra:
                        errors.append(f"[{key}] {loc}: plural categories {sorted(extra)} do not exist in {loc}")
                if src_plural is False:
                    errors.append(f"[{key}] {loc}: has plural variations but the key is not plural-sensitive")
            elif src_plural and L.allowed_categories(loc) != {"other"}:
                errors.append(f"[{key}] {loc}: plural-sensitive key needs plural variations")
    return errors


def lint_infoplist(path=INFOPLIST, brand=None, project_yml=ROOT / "project.yml"):
    errors = []
    if not path.exists():
        return [f"{path} not found"]
    data = json.loads(path.read_text(encoding="utf-8"))
    entry = data.get("strings", {}).get("CFBundleDisplayName")
    if not entry:
        return ["InfoPlist.xcstrings has no CFBundleDisplayName"]
    values = {}
    for loc in LOCALES:
        e = entry.get("localizations", {}).get(loc)
        if not e:
            errors.append(f"[CFBundleDisplayName] missing locale {loc}")
        else:
            values[loc] = e["stringUnit"]["value"]
    if len(set(values.values())) > 1:
        errors.append(f"[CFBundleDisplayName] differs between locales: {sorted(set(values.values()))}")
    if brand and values and set(values.values()) != {brand}:
        errors.append(f"[CFBundleDisplayName] {sorted(set(values.values()))} != Brand.appName {brand!r}")
    # The reasons iOS shows when the app asks for something (camera ...): one for each in project.yml, in every language.
    import re
    wanted = dict(re.findall(r"^\s*(NS\w+UsageDescription):\s*(.+?)\s*$", project_yml.read_text(encoding="utf-8"), re.M))
    for key in sorted(set(wanted) | (set(data.get("strings", {})) - {"CFBundleDisplayName"})):
        texts = data.get("strings", {}).get(key, {}).get("localizations", {})
        if key not in wanted:
            errors.append(f"[{key}] is in InfoPlist.xcstrings but not in project.yml")
        for loc in LOCALES:
            text = texts.get(loc, {}).get("stringUnit", {}).get("value", "").strip()
            if not text:
                errors.append(f"[{key}] missing locale {loc}")
            elif brand and brand not in text:
                errors.append(f"[{key}] {loc}: does not name the app {brand!r}")
        english = texts.get("en", {}).get("stringUnit", {}).get("value")
        if key in wanted and english and english != wanted[key].strip("\"'"):
            errors.append(f"[{key}] English differs from project.yml")
    return errors


EXT_DIR = ROOT / "ShareExtension"
EXT_MAX_NAME = 24   # a share action label under its icon is truncated beyond about this


def lint_extension(ext_dir=EXT_DIR, project_yml=ROOT / "project.yml"):
    """Validate the Share extension's own catalogs. Returns a list of problems."""
    import re
    errors = []
    cat_path, info_path = ext_dir / "Localizable.xcstrings", ext_dir / "InfoPlist.xcstrings"
    if not cat_path.exists():
        return [f"{cat_path} not found"]
    data = json.loads(cat_path.read_text(encoding="utf-8"))
    errors += lint_catalog(data, LOCALES)
    keys = set(data.get("strings", {}))
    used = set()
    for swift in sorted(ext_dir.glob("*.swift")):
        used |= set(re.findall(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"', swift.read_text(encoding="utf-8")))
    for k in sorted(used - keys):
        errors.append(f"[{k}] used in ShareExtension code but not in the catalog")
    for k in sorted(keys - used):
        errors.append(f"[{k}] in the catalog but not used by ShareExtension code")
    for key, entry in data.get("strings", {}).items():
        en = entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
        if en != key:
            errors.append(f"[{key}] English text differs from the key")
    if not info_path.exists():
        return errors + [f"{info_path} not found"]
    info = json.loads(info_path.read_text(encoding="utf-8"))
    entry = info.get("strings", {}).get("CFBundleDisplayName")
    if not entry:
        return errors + ["ShareExtension/InfoPlist.xcstrings has no CFBundleDisplayName"]
    locs = entry.get("localizations", {})
    for loc in LOCALES:
        v = locs.get(loc, {}).get("stringUnit", {}).get("value")
        if not v or not v.strip():
            errors.append(f"[CFBundleDisplayName] {loc}: missing or empty")
        elif len(v) > EXT_MAX_NAME:
            errors.append(f"[CFBundleDisplayName] {loc}: {len(v)} characters, keep it to {EXT_MAX_NAME} or fewer")
        elif placeholders(v):
            errors.append(f"[CFBundleDisplayName] {loc}: must not contain placeholders")
    en = locs.get("en", {}).get("stringUnit", {}).get("value")
    if project_yml.exists():
        names = [x.strip("\"'") for x in re.findall(r"^\s*CFBundleDisplayName:\s*(.+?)\s*$", project_yml.read_text(encoding="utf-8"), re.M)]
        if en and names and en not in names:
            errors.append(f"[CFBundleDisplayName] English {en!r} is not a CFBundleDisplayName in project.yml {names}")
    return errors


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("catalog", nargs="?", type=pathlib.Path, default=CATALOG)
    ap.add_argument("--locales")
    ap.add_argument("--english-only", action="store_true")
    ap.add_argument("--source", type=pathlib.Path, default=SOURCE_JSON)
    ap.add_argument("--no-source", action="store_true", help="skip the source.json comparison")
    ap.add_argument("--infoplist", type=pathlib.Path, default=INFOPLIST)
    ap.add_argument("--extension", action="store_true", help="lint the Share extension catalogs instead")
    a = ap.parse_args(argv)
    if a.extension:
        errors = lint_extension()
        for e in errors[:200]:
            print("ERROR:", e)
        cat = EXT_DIR / "Localizable.xcstrings"
        n = len(json.loads(cat.read_text(encoding="utf-8")).get("strings", {})) if cat.exists() else 0
        print(f"extension: {n} keys, {len(LOCALES)} locales, {len(errors)} problems")
        return 1 if errors else 0
    if not a.catalog.exists():
        print(f"ERROR: catalog not found: {a.catalog}")
        return 1
    locales = ["en"] if a.english_only else (a.locales.split(",") if a.locales else LOCALES)
    data = json.loads(a.catalog.read_text(encoding="utf-8"))
    source = None
    if not a.no_source and a.source.exists():
        source = json.loads(a.source.read_text(encoding="utf-8"))
    errors = lint_catalog(data, locales, source)
    if a.infoplist.exists() or a.catalog == CATALOG:
        import re
        m = re.search(r'appName\s*=\s*"([^"]+)"', (ROOT / "Packages/DRCore/Sources/DRCore/Brand.swift").read_text())
        errors += lint_infoplist(a.infoplist, m.group(1) if m else None)
    for e in errors[:200]:
        print("ERROR:", e)
    print(f"{len(data.get('strings', {}))} keys, {len(locales)} locales, {len(errors)} problems")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
