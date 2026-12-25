#!/usr/bin/env python3
"""Turn the rendered store texts into a fastlane `deliver` metadata folder and a flat CSV.

  python3 tools/aso/render.py --brand "Lagom" --pattern B     # first: writes appstore/final/<locale>/
  python3 tools/aso/to_fastlane.py

Reads  appstore/final/<locale>/{name,subtitle,keywords,promotional_text,description,release_notes}.txt
Writes appstore/fastlane/metadata/<code>/{name,subtitle,keywords,promotional_text,description,release_notes,
                                         support_url,marketing_url,privacy_url}.txt
       appstore/fastlane/README.md
       appstore/listing.csv   columns: locale, field, value, length, limit, status

Locale map (ours to App Store Connect / fastlane):
  en en-US, en-GB, en-CA, en-AU | es es-ES and es-MX | fr fr-FR | fr-CA fr-CA | de de-DE | it it | pt-BR pt-BR | pt-PT pt-PT |
  nl nl-NL | sv sv | da da | nb no | fi fi | pl pl | cs cs | sk sk | hu hu | ro ro | hr hr | ca ca | tr tr | id id |
  ms ms | vi vi.
appstore/keyword_variants/<code>.txt gives one of these its own keywords.   et, lv and lt have no App Store localisation, as far as we know (verify): they are skipped here and
  appear in listing.csv only, with the status 'skipped'.

Status values in listing.csv: ready (English source text) | needs native review (every translation) |
  skipped (no store localisation) | blocked (over its limit).
Files are written exactly as the field value, with no trailing newline, because deliver uploads file contents as they are.
Exit code 1 when a limit is exceeded or the rendered files are missing.
"""
import sys

sys.dont_write_bytecode = True

import argparse
import csv
import json
import shutil
from pathlib import Path

import aso_common as C

STORE_MAP = {
    "en": ["en-US", "en-GB", "en-CA", "en-AU"], "es": ["es-ES", "es-MX"], "fr": ["fr-FR"], "fr-CA": ["fr-CA"], "de": ["de-DE"], "it": ["it"],
    "pt-BR": ["pt-BR"], "pt-PT": ["pt-PT"], "nl": ["nl-NL"], "sv": ["sv"], "da": ["da"], "nb": ["no"], "fi": ["fi"],
    "pl": ["pl"], "cs": ["cs"], "sk": ["sk"], "hu": ["hu"], "ro": ["ro"], "hr": ["hr"], "ca": ["ca"], "tr": ["tr"],
    "id": ["id"], "ms": ["ms"], "vi": ["vi"],
}
SKIPPED = ["et", "lv", "lt"]
TEXT_FIELDS = ["name", "subtitle", "keywords", "promotional_text", "description", "release_notes"]
# The pages the owner has online. App Store Connect needs the support page for every localisation, also the English variants.
URLS = {"support_url": "https://www.mander.tech/apps/lagom/support", "marketing_url": "https://www.mander.tech/apps/lagom",
        "privacy_url": "https://www.mander.tech/apps/lagom/privacy"}
# Store localisations that share a language but search differently: <code>.txt replaces the keywords for that code.
VARIANTS = C.ROOT / "appstore" / "keyword_variants"

README = """# fastlane metadata (generated)

Made by `python3 tools/aso/to_fastlane.py` from `appstore/final/` (which `tools/aso/render.py` writes). Do not edit these
files by hand; change `appstore/metadata/<locale>/` and render again.

Brand: {brand}, name pattern {pattern}. {n_codes} store localisations. Every file is the exact field value (no trailing newline).

## Before you run `fastlane deliver`
1. The support, marketing and privacy addresses come from `URLS` in `tools/aso/to_fastlane.py`. The copyright line is in
   `copyright.txt` where one was set.
2. TODO (owner): native-speaker review of every translated folder (all translations are machine-written).
3. App Store Connect may not accept "What's New" (`release_notes.txt`) for a first version 1.0. Check; if it is rejected,
   delete the `release_notes.txt` files for the first submission and keep them for 1.1.
4. Check the field limits in App Store Connect once; Apple changes them. `tools/aso/check_limits.py` and `render.py` use
   name 30, subtitle 30, keywords 100, promotional text 170, description 4000, what's new 4000.
5. Screenshots, the build and the review information are not part of this folder (see docs/APP_STORE_LISTING.md).

## Example (verify the flags against the fastlane version you use)
```
fastlane deliver --metadata_path appstore/fastlane/metadata --skip_binary_upload --skip_screenshots --skip_app_version_update
```
Do not use `--submit_for_review` until the owner has reviewed everything.

## Locales without a store localisation
{skipped}
"""


def read_final(loc: str, final: Path):
    d = final / loc
    values = {}
    missing = []
    for field in TEXT_FIELDS:
        p = d / f"{field}.txt"
        if not p.is_file():
            missing.append(str(p))
            continue
        values[field] = p.read_text(encoding="utf-8")
    return values, missing


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--final", default=str(C.FINAL), help="rendered texts (default appstore/final)")
    ap.add_argument("--out", default=str(C.FASTLANE), help="fastlane metadata folder (default appstore/fastlane/metadata)")
    ap.add_argument("--csv", default=str(C.LISTING_CSV), help="CSV path (default appstore/listing.csv)")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args(argv)

    final, out, csv_path = Path(a.final), Path(a.out), Path(a.csv)
    info_path = final / "render_info.json"
    if not info_path.is_file():
        print(f"{info_path} not found: run tools/aso/render.py first", file=sys.stderr)
        return 1
    render_info = json.loads(info_path.read_text(encoding="utf-8"))
    problems: list[str] = []
    rows = []   # csv rows
    written = []

    # Files this script does not write (the copyright line) survive a rebuild. A new localisation starts with the English ones.
    kept = {}
    for loc_codes in STORE_MAP.values():
        for code in loc_codes:
            folder = out / code if (out / code).is_dir() else out / "en-US"
            if loc_codes[0] != "en-US" and not (out / code).is_dir():
                continue
            for p in sorted(folder.glob("*.txt")):
                if p.stem not in TEXT_FIELDS and p.stem not in URLS:
                    kept.setdefault(code, {})[p.name] = p.read_text(encoding="utf-8")

    # clean only the folders this script owns
    for codes in STORE_MAP.values():
        for code in codes:
            shutil.rmtree(out / code, ignore_errors=True)

    for loc in C.LOCALES:
        values, missing = read_final(loc, final)
        if missing:
            problems += [f"{loc}: missing {m}" for m in missing]
            continue
        before = len(problems)
        is_source = loc == "en"
        codes = STORE_MAP.get(loc, [])
        targets = codes if codes else [loc]
        for code in targets:
            variant = VARIANTS / f"{code}.txt"
            own = dict(values, keywords=variant.read_text(encoding="utf-8").strip()) if variant.is_file() else values
            for field in TEXT_FIELDS:
                v = own[field]
                limit = C.LIMITS[field]
                if len(v) > limit:
                    status = "blocked: over limit"
                    problems.append(f"{code}: {field} has {len(v)} characters (limit {limit})")
                elif not codes:
                    status = "skipped: no store localisation (kept for later)"
                elif is_source and code == "en-US":
                    status = "ready"
                else:
                    status = "needs native review"
                rows.append([code, field, v, len(v), limit, status])
            if codes:
                for field, url in URLS.items():
                    rows.append([code, field, url, len(url), "", "ready"])
        if codes and len(problems) == before:
            for code in codes:
                variant = VARIANTS / f"{code}.txt"
                for field in TEXT_FIELDS:
                    v = variant.read_text(encoding="utf-8").strip() if field == "keywords" and variant.is_file() else values[field]
                    C.write_exact(out / code / f"{field}.txt", v)
                for field, url in URLS.items():
                    C.write_exact(out / code / f"{field}.txt", url)
                for name, text in kept.get(code, {}).items():
                    (out / code / name).write_text(text, encoding="utf-8")
                written.append(code)

    csv_path.parent.mkdir(parents=True, exist_ok=True)
    with csv_path.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["locale", "field", "value", "length", "limit", "status"])
        w.writerows(rows)

    skipped_text = "\n".join(f"- `{loc}`: skipped, no App Store Connect localisation known (verify). The files stay in "
                             f"`appstore/final/{loc}/` and in `appstore/listing.csv`." for loc in SKIPPED)
    readme = README.format(brand=render_info.get("brand", "?"), pattern=render_info.get("pattern", "?"),
                           n_codes=len(written), skipped=skipped_text)
    C.write_exact(out.parent / "README.md", readme)

    if not a.quiet:
        print(f"Brand {render_info.get('brand')!r}, pattern {render_info.get('pattern')}.")
        print(f"fastlane folders written: {len(written)}  ({', '.join(written)})")
        print(f"skipped (no store localisation): {', '.join(SKIPPED)}  (rows kept in {csv_path.name} with status 'skipped')")
        print(f"{csv_path}: {len(rows)} rows. support_url.txt and marketing_url.txt are empty files: TODO for the owner.")
    for m in problems:
        print(f"PROBLEM {m}")
    print(f"{len(written)} store localisation(s) written, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
