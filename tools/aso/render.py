#!/usr/bin/env python3
"""Render the store text templates for one brand and one name pattern, and validate every App Store limit.

  python3 tools/aso/render.py --brand "Lagom" --pattern B

Reads  appstore/metadata/<locale>/  (templates with the {{BRAND}} token, 24 store languages)
Writes appstore/final/<locale>/{name,subtitle,keywords,promotional_text,description,release_notes,screenshot_captions}.txt
       appstore/final/render_info.json   (brand, pattern, locales; read by to_fastlane.py)

Name patterns (docs/NAMING.md): A = brand only, B = "<Brand>: <Reading Aid>", C = "<Brand>: <Dyslexia Reading Aid>".
C is switched off (null in name_options.json) wherever the local descriptor is too long; asking for C then fails.

Checked for every locale (exit code 1 on any violation, nothing is written for a locale that fails):
  name <= 30, subtitle <= 30, keywords <= 100 (comma separated, no spaces around commas), promotional text <= 170,
  description <= 4000, release notes <= 4000, 20 screenshot captions (title <= 40, text <= 100), no {{BRAND}} left over, NFC text,
  no emoji, no treatment or outcome wording, no third-party marks, no marketing words in name, subtitle or keywords.
Reported (violations only when a keyword repeats a word from the name or subtitle, or a word twice; the rest are warnings):
  words repeated across name, subtitle and keywords, with case and diacritics folded.
Rendered files are written exactly (no trailing newline) so a file is the field value.
"""
import sys

sys.dont_write_bytecode = True

import argparse
import json
from pathlib import Path

import aso_common as C


def check_brand(brand: str) -> list[str]:
    errs = []
    if not brand or brand != brand.strip():
        errs.append("brand must not be empty or have outer spaces")
    if len(brand) > C.LIMITS["name"]:
        errs.append(f"brand is {len(brand)} characters; the name limit is {C.LIMITS['name']}")
    if "\n" in brand or "{" in brand or "}" in brand or "," in brand:
        errs.append("brand must be one line without braces or commas")
    if brand != C.nfc(brand):
        errs.append("brand is not NFC-normalised")
    if C.third_party_hits(brand):
        errs.append(f"brand contains a third-party mark {C.third_party_hits(brand)}")
    if C.marketing_hits(brand, "en"):
        errs.append(f"brand contains a marketing word {C.marketing_hits(brand, 'en')}")
    return errs


def render_locale(locale: str, brand: str, pattern: str, root: Path):
    """Return (rendered dict or None, violations, warnings, info)."""
    violations: list[str] = []
    warnings: list[str] = []
    info: dict = {}
    data, problems = C.load_template(locale, root)
    if problems:
        return None, problems, warnings, info

    no = data["name_options"]
    # ---- name
    if pattern == "A":
        name_t = no.get("A")
    else:
        name_t = no.get(pattern)
    if not isinstance(name_t, str):
        reason = no.get("C_reason", "") if pattern == "C" else ""
        return None, [f"pattern {pattern} is switched off for {locale}: {reason or 'name_options.json has no usable value'}"], warnings, info
    name = C.substitute(name_t, brand)

    sub = C.substitute(data["subtitle"], brand)
    kw = C.substitute(data["keywords"], brand)
    promo = C.substitute(data["promotional_text"], brand)
    desc = C.substitute(data["description"], brand)
    notes = C.substitute(data["release_notes"], brand)
    caps = [C.substitute(c, brand) for c in data["captions"]]

    rendered = {
        "name": name, "subtitle": sub, "keywords": kw, "promotional_text": promo,
        "description": desc, "release_notes": notes, "screenshot_captions": "\n".join(caps),
    }

    # ---- limits
    limits = [("name", name), ("subtitle", sub), ("keywords", kw), ("promotional_text", promo),
              ("description", desc), ("release_notes", notes)]
    for field, value in limits:
        if len(value) > C.LIMITS[field]:
            violations.append(f"{field}: {len(value)} characters (limit {C.LIMITS[field]})")
        if not value:
            violations.append(f"{field}: empty")
        if C.BRAND_TOKEN in value:
            violations.append(f"{field}: an unreplaced {C.BRAND_TOKEN} is left")
        violations += C.hygiene_problems(field, value, multiline=field in ("description", "release_notes"))
    if len(caps) != C.CAPTION_COUNT:
        violations.append(f"screenshot_captions: {len(caps)} lines, need {C.CAPTION_COUNT}")
    for i, cap in enumerate(caps, 1):
        if not cap.strip() or len(cap) > C.caption_limit(i):
            violations.append(f"screenshot_captions line {i}: {len(cap)} characters (limit {C.caption_limit(i)}, not empty)")
        violations += C.hygiene_problems(f"screenshot_captions line {i}", cap)
    if ", " in kw or " ," in kw or kw.startswith(",") or kw.endswith(",") or ",," in kw:
        violations.append("keywords: no spaces around commas, no empty entries")

    # ---- wording
    disclaimer = C.app_disclaimer(locale)
    blocks = desc.split("\n\n")
    body_wo_disclaimer = "\n\n".join(blocks[:-1])
    if disclaimer is not None and (not blocks or blocks[-1] != disclaimer):
        violations.append("description: last paragraph is not the in-app 'reading-comfort app, not a medical device' line")
    for field, value in (("name", name), ("subtitle", sub), ("keywords", kw), ("promotional_text", promo),
                         ("description", body_wo_disclaimer), ("release_notes", notes), ("screenshot_captions", rendered["screenshot_captions"])):
        hits = C.claim_hits(value, locale)
        if hits:
            violations.append(f"{field}: claim wording {hits}")
        if C.third_party_hits(value):
            violations.append(f"{field}: third-party mark {C.third_party_hits(value)}")
    for field, value in (("subtitle", sub), ("keywords", kw)):
        if C.marketing_hits(value, locale):
            violations.append(f"{field}: marketing word {C.marketing_hits(value, locale)}")

    # ---- repeated words across name, subtitle and keywords
    exempt = set()
    at = data.get("audience_terms")
    if isinstance(at, dict):
        for w in (at.get("dyslexia") or {}).get("keyword_alternates", []) or []:
            exempt.update(C.tokens(w, locale))
        for t in at.get("terms", []) or []:
            if isinstance(t, dict) and t.get("overlap_ok") is True:
                for w in t.get("words", []) or []:
                    exempt.update(C.tokens(w, locale))
    reserved = {"the name": name, "the subtitle": sub}
    v, w = C.repeat_report(reserved, kw, locale, frozenset(exempt))
    violations += [f"keywords repeat words: {m}" for m in v]
    warnings += [f"keywords: {m}" for m in w]
    shared = C.field_overlap("name", name, "subtitle", sub, locale)
    if shared and locale != "vi":
        # Vietnamese is split into syllables; 'reading' and 'dyslexia' both contain 'đọc', so it is listed but not a warning
        warnings.append(f"name and subtitle share {shared}")
    info.update({"name": len(name), "subtitle": len(sub), "keywords": len(kw), "promo": len(promo),
                 "desc": len(desc), "notes": len(notes), "cap": max((len(c) for c in caps), default=0),
                 "shared": shared, "repeats": v, "stems": w})
    if pattern == "A":
        warnings.append("pattern A: the name has no search words; the keywords were written for B and C and do not "
                        "contain the descriptor words ('reading', 'aid', 'dyslexia'). Add them to keywords.txt.")
    return rendered, violations, warnings, info


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--brand", required=True, help='the app name, for example "Lagom"')
    ap.add_argument("--pattern", required=True, choices=list(C.NAME_PATTERNS), help="A brand only, B brand + reading aid, C brand + dyslexia reading aid")
    ap.add_argument("--metadata", default=str(C.METADATA), help="templates folder (default appstore/metadata)")
    ap.add_argument("--out", default=str(C.FINAL), help="output folder (default appstore/final)")
    ap.add_argument("--locale", default="", help="comma separated locales (default: all 27)")
    ap.add_argument("--strict", action="store_true", help="treat warnings as violations")
    ap.add_argument("--dry-run", action="store_true", help="validate and report, write nothing")
    ap.add_argument("--quiet", action="store_true", help="only print problems and the summary")
    a = ap.parse_args(argv)

    bad = check_brand(a.brand)
    if bad:
        for m in bad:
            print(f"ERROR brand: {m}", file=sys.stderr)
        return 2
    root, out = Path(a.metadata), Path(a.out)
    wanted = [x.strip() for x in a.locale.split(",") if x.strip()] or list(C.STORE_LOCALES)
    unknown = [x for x in wanted if x not in C.LOCALES]
    if unknown:
        print(f"unknown locale(s): {unknown}", file=sys.stderr)
        return 2

    rows, written, failed = [], [], []
    n_viol = n_warn = 0
    for loc in wanted:
        rendered, violations, warnings, info = render_locale(loc, a.brand, a.pattern, root)
        if a.strict:
            violations, warnings = violations + warnings, []
        n_viol += len(violations)
        n_warn += len(warnings)
        for m in violations:
            print(f"VIOLATION {loc}: {m}")
        for m in warnings:
            print(f"warning   {loc}: {m}")
        if violations or rendered is None:
            failed.append(loc)
            rows.append((loc, rendered["name"] if rendered else "-", info))
            continue
        rows.append((loc, rendered["name"], info))
        if not a.dry_run:
            for field in C.FINAL_FIELDS:
                C.write_exact(out / loc / f"{field}.txt", rendered[field])
            written.append(loc)

    if not a.quiet:
        print()
        print(f"Brand {a.brand!r}, pattern {a.pattern}. Limits: name 30, subtitle 30, keywords 100, promo 170, "
              f"description 4000, release notes 4000, caption title 40, caption text 100.")
        print(f"{'locale':7} {'name':>4} {'sub':>4} {'kw':>4} {'promo':>5} {'desc':>5} {'notes':>5} {'cap':>4}  name")
        for loc, name, info in rows:
            if info:
                print(f"{loc:7} {info['name']:>4} {info['subtitle']:>4} {info['keywords']:>4} {info['promo']:>5} "
                      f"{info['desc']:>5} {info['notes']:>5} {info['cap']:>4}  {name}")
            else:
                print(f"{loc:7} {'-':>4} {'-':>4} {'-':>4} {'-':>5} {'-':>5} {'-':>5} {'-':>4}  {name}")
        repeats = [(loc, i["repeats"], i["stems"], i["shared"]) for loc, _n, i in rows if i]
        any_rep = [r for r in repeats if r[1] or r[2] or r[3]]
        print()
        if any_rep:
            print("Words repeated across name, subtitle and keywords:")
            for loc, rep, stems, shared in any_rep:
                for m in rep:
                    print(f"  {loc}: {m}")
                for m in stems:
                    print(f"  {loc}: (stem) {m}")
                if shared:
                    print(f"  {loc}: name and subtitle share {shared}")
        else:
            print("Words repeated across name, subtitle and keywords: none (exact words, diacritics folded; loose stem overlaps: none).")

    if written and not a.dry_run:
        info_path = out / "render_info.json"
        C.write_exact(info_path, json.dumps({"brand": a.brand, "pattern": a.pattern, "locales": written,
                                             "tool": "tools/aso/render.py"}, ensure_ascii=False, indent=2) + "\n")
    print(f"{len(wanted)} locale(s): {len(written)} written, {len(failed)} failed, "
          f"{n_viol} violation(s), {n_warn} warning(s)" + (" (dry run, nothing written)" if a.dry_run else ""))
    return 1 if n_viol else 0


if __name__ == "__main__":
    sys.exit(main())
