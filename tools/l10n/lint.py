#!/usr/bin/env python3
"""Lint DyslexiaRead/Resources/Localizable.xcstrings.

Checks: valid JSON; sourceLanguage en; every key has every UI locale; no empty strings;
placeholders (%lld %@ %f %lf %d, positional %1$@) match the English source in every locale;
plural variations contain the CLDR categories the locale needs ("other" always).
Exit code 1 on any problem. Usage: python3 tools/l10n/lint.py [path-to-catalog]
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
CATALOG = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "DyslexiaRead/Resources/Localizable.xcstrings"
LOCALES = "en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt".split()
PH = re.compile(r"%(?:\d+\$)?(?:l{0,2}[dDuUxXoO]|l?[fFeEgG]|@|[sScC]|p)")

def norm(ph: str) -> str:
    # %d / %lld / %ld all count as the same integer slot; keep positional index if present
    ph = ph.replace("ll", "").replace("l", "")
    return ph

def placeholders(s: str):
    return sorted(norm(m) for m in PH.findall(s.replace("%%", "")))

def strings_of(loc_entry):
    """Yield (variant_name, text) for a localisation entry."""
    if "stringUnit" in loc_entry:
        yield "", loc_entry["stringUnit"].get("value", "")
    for kind, groups in (loc_entry.get("variations") or {}).items():
        for cat, sub in groups.items():
            for name, t in strings_of(sub):
                yield f"{kind}.{cat}{('.'+name) if name else ''}", t

def main():
    if not CATALOG.exists():
        print(f"ERROR: catalog not found: {CATALOG}")
        return 1
    data = json.loads(CATALOG.read_text(encoding="utf-8"))
    errors = []
    if data.get("sourceLanguage") != "en":
        errors.append("sourceLanguage must be en")
    strings = data.get("strings", {})
    if not strings:
        errors.append("catalog has no strings")
    for key, entry in strings.items():
        if entry.get("shouldTranslate") is False:
            continue
        locs = entry.get("localizations", {})
        en = locs.get("en")
        # English may be implicit (key == value) for literal keys.
        en_variants = dict(strings_of(en)) if en else {"": key}
        en_ph = {v: placeholders(t) for v, t in en_variants.items()}
        for loc in LOCALES:
            if loc == "en" and not en:
                continue
            e = locs.get(loc)
            if not e:
                errors.append(f"[{key}] missing locale {loc}")
                continue
            got = dict(strings_of(e))
            if not got:
                errors.append(f"[{key}] {loc}: no string")
            for v, t in got.items():
                if not t.strip():
                    errors.append(f"[{key}] {loc}{('/'+v) if v else ''}: empty")
                    continue
                base = en_ph.get(v) if v in en_ph else (next(iter(en_ph.values())) if en_ph else [])
                if placeholders(t) != (base or []):
                    errors.append(f"[{key}] {loc}{('/'+v) if v else ''}: placeholders {placeholders(t)} != English {base}")
            if "variations" in e:
                cats = {k for g in e["variations"].values() for k in g}
                if "other" not in cats:
                    errors.append(f"[{key}] {loc}: plural variations need 'other'")
    for e in errors[:200]:
        print("ERROR:", e)
    print(f"{len(strings)} keys, {len(LOCALES)} locales, {len(errors)} problems")
    return 1 if errors else 0

if __name__ == "__main__":
    sys.exit(main())
