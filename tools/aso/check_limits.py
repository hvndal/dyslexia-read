#!/usr/bin/env python3
"""Check the store text TEMPLATES in appstore/metadata against App Store limits and the house rules.

Run from anywhere:  python3 tools/aso/check_limits.py            (the 24 store languages)
                    python3 tools/aso/check_limits.py --locale de,fr --strict

What is checked, per locale (every item is an error unless marked warning):
  name_options.json   keys A/B/C (+ C_reason when C is null); A is exactly {{BRAND}}; B and C start with the token and
                      ": " (or " : " in French); B fits 30 characters with a 10 character brand (descriptor budget);
                      C is kept only if it fits the same budget, otherwise it is null with a C_reason.
  subtitle.txt        <= 30, one line.
  keywords.txt        <= 100, comma separated, no space after a comma, no empty entry, no word twice, no word repeated
                      from any name option or the subtitle (case and diacritics folded). Loose stem overlaps are warnings.
  promotional_text    <= 170 with a 10 character brand.   description <= 4000, plain text, same paragraph layout as
  English, brand token present, last paragraph equals the in-app translation of "A reading-comfort app. Not a medical device."
  release_notes <= 4000.   screenshot_captions.txt exactly 20 lines: title <= 40, then text <= 100.
  audience_terms.json valid, and every keyword word is explained there; terms say where they were placed.
  everywhere          NFC text, no emoji, no markdown, no treatment or outcome wording, no third-party marks, no
                      marketing words ("free", "best") in name, subtitle or keywords, no condition names outside keywords.
Exit code 1 when any error is found (warnings count too with --strict).
"""
import sys

sys.dont_write_bytecode = True

import argparse
from pathlib import Path

import aso_common as C


def _len(text: str) -> int:
    return len(text)


def check_locale(locale: str, root: Path, en_shape: list[str] | None, brand_len: int):
    errors: list[str] = []
    warnings: list[str] = []
    info: dict = {}
    data, problems = C.load_template(locale, root)
    errors += problems
    if problems and "name_options" not in data:
        return errors, warnings, info, data

    stand_in = C.brand_stand_in(brand_len)

    # ---------------- name options
    no = data.get("name_options")
    names: dict[str, str] = {}
    if not isinstance(no, dict):
        errors.append("name_options.json: must be a JSON object")
        no = {}
    allowed = {"A", "B", "C", "C_reason"}
    for k in no:
        if k not in allowed:
            errors.append(f"name_options.json: unexpected key '{k}' (allowed: A, B, C, C_reason)")
    if no.get("A") != C.BRAND_TOKEN:
        errors.append(f"name_options.json: A must be exactly {C.BRAND_TOKEN}")
    else:
        names["A"] = no["A"]
    for pat in ("B", "C"):
        v = no.get(pat, "<missing>")
        if v == "<missing>":
            errors.append(f"name_options.json: key {pat} is missing")
            continue
        if v is None:
            if pat == "B":
                errors.append("name_options.json: B must not be null")
            else:
                reason = no.get("C_reason")
                if not isinstance(reason, str) or len(reason.strip()) < 20:
                    errors.append("name_options.json: C is null, so C_reason must explain why (at least 20 characters)")
                info["C_budget"] = None
            continue
        if not isinstance(v, str):
            errors.append(f"name_options.json: {pat} must be a string or null")
            continue
        rest, ok = C.split_name(v)
        if not ok:
            errors.append(f"name_options.json: {pat} must be '{C.BRAND_TOKEN}: <descriptor>' (French: '{C.BRAND_TOKEN} : ...')")
            continue
        budget = C.brand_budget(v)
        info[f"{pat}_budget"] = budget
        if budget < C.REF_BRAND_LEN:
            if pat == "B":
                errors.append(f"name_options.json: B fits brands of only {budget} characters; "
                              f"it must fit {C.REF_BRAND_LEN} (descriptor at most {C.LIMITS['name'] - C.REF_BRAND_LEN - 2})")
            else:
                errors.append(f"name_options.json: C fits brands of only {budget} characters; "
                              f"set C to null and explain in C_reason")
        names[pat] = v
        errors += C.hygiene_problems(f"name_options.json {pat}", v)
        if len(C.substitute(v, stand_in)) > C.LIMITS["name"]:
            errors.append(f"name {pat}: {len(C.substitute(v, stand_in))} characters with a {brand_len} character brand (limit 30)")
        for label, text in (("descriptor", rest),):
            hits = C.claim_hits(text, locale)
            if hits:
                errors.append(f"name {pat}: claim wording {hits}")
            if C.marketing_hits(text, locale):
                errors.append(f"name {pat}: marketing word {C.marketing_hits(text, locale)} (Apple rejects these in names)")
            if C.third_party_hits(text):
                errors.append(f"name {pat}: third-party mark {C.third_party_hits(text)}")
    if no.get("C") is not None and "C_reason" in no:
        warnings.append("name_options.json: C_reason is set although C is not null")

    # ---------------- subtitle
    sub = data.get("subtitle", "")
    info["subtitle"] = _len(sub)
    if not sub:
        errors.append("subtitle.txt: empty")
    errors += C.hygiene_problems("subtitle.txt", sub)
    if _len(sub) > C.LIMITS["subtitle"]:
        errors.append(f"subtitle.txt: {_len(sub)} characters (limit {C.LIMITS['subtitle']})")
    if C.BRAND_TOKEN in sub:
        errors.append("subtitle.txt: the brand does not belong in the subtitle (wasted characters)")
    if C.claim_hits(sub, locale):
        errors.append(f"subtitle.txt: claim wording {C.claim_hits(sub, locale)}")
    if C.marketing_hits(sub, locale):
        errors.append(f"subtitle.txt: marketing word {C.marketing_hits(sub, locale)}")
    if C.third_party_hits(sub):
        errors.append(f"subtitle.txt: third-party mark {C.third_party_hits(sub)}")

    # ---------------- keywords
    kw = data.get("keywords", "")
    info["keywords"] = _len(kw)
    errors += C.hygiene_problems("keywords.txt", kw)
    if _len(kw) > C.LIMITS["keywords"]:
        errors.append(f"keywords.txt: {_len(kw)} characters (limit {C.LIMITS['keywords']})")
    if ", " in kw or " ," in kw:
        errors.append("keywords.txt: no spaces around commas")
    if kw.startswith(",") or kw.endswith(",") or ",," in kw:
        errors.append("keywords.txt: empty entry (leading, trailing or double comma)")
    if C.BRAND_TOKEN in kw:
        errors.append("keywords.txt: the brand token does not belong in keywords")
    for entry in C.keyword_entries(kw):
        if entry != entry.strip():
            errors.append(f"keywords.txt: entry '{entry}' has outer spaces")
    if C.third_party_hits(kw):
        errors.append(f"keywords.txt: third-party mark {C.third_party_hits(kw)}")
    if C.marketing_hits(kw, locale):
        errors.append(f"keywords.txt: marketing word {C.marketing_hits(kw, locale)}")
    if C.claim_hits(kw, locale):
        errors.append(f"keywords.txt: claim wording {C.claim_hits(kw, locale)}")
    reserved = {f"name option {p}": t for p, t in names.items() if p != "A"}
    reserved["the subtitle"] = sub
    exempt = set()
    at = data.get("audience_terms")
    if isinstance(at, dict):
        dys = at.get("dyslexia")
        if isinstance(dys, dict):
            for w in dys.get("keyword_alternates", []) or []:
                exempt.update(C.tokens(w, locale))
        for t in at.get("terms", []) or []:
            if isinstance(t, dict) and t.get("overlap_ok") is True:
                for w in t.get("words", []) or []:
                    exempt.update(C.tokens(w, locale))
    v, w = C.repeat_report(reserved, kw, locale, frozenset(exempt))
    errors += [f"keywords.txt: {m}" for m in v]
    warnings += [f"keywords.txt: {m}" for m in w]
    info["kw_count"] = len([e for e in C.keyword_entries(kw)])

    # name versus subtitle overlap (a repeated word wastes the slot)
    if "B" in names:
        shared = C.field_overlap("B", names["B"], "subtitle", sub, locale)
        if shared and locale == "vi":
            info.setdefault("infos", []).append(
                f"name option B and the subtitle share the syllable {shared}: unavoidable, 'reading' and 'dyslexia' both contain it")
        elif shared:
            warnings.append(f"name option B and the subtitle share {shared} (wasted words)")
    if "C" in names:
        shared = C.field_overlap("C", names["C"], "subtitle", sub, locale)
        if shared:
            info.setdefault("infos", []).append(
                f"pattern C and the subtitle share {shared}: rewrite the subtitle if you ever choose pattern C")

    # ---------------- promotional text
    promo = data.get("promotional_text", "")
    promo_len = _len(C.substitute(promo, stand_in))
    info["promo"] = promo_len
    errors += C.hygiene_problems("promotional_text.txt", promo)
    if promo_len > C.LIMITS["promotional_text"]:
        errors.append(f"promotional_text.txt: {promo_len} characters with a {brand_len} character brand "
                      f"(limit {C.LIMITS['promotional_text']})")
    if C.claim_hits(promo, locale):
        errors.append(f"promotional_text.txt: claim wording {C.claim_hits(promo, locale)}")
    if C.third_party_hits(promo):
        errors.append(f"promotional_text.txt: third-party mark {C.third_party_hits(promo)}")
    if C.marketing_hits(promo, locale):
        errors.append(f"promotional_text.txt: marketing word {C.marketing_hits(promo, locale)}")

    # ---------------- description
    desc = data.get("description", "")
    desc_len = _len(C.substitute(desc, stand_in))
    info["desc"] = desc_len
    errors += C.hygiene_problems("description.txt", desc, multiline=True)
    if desc_len > C.LIMITS["description"]:
        errors.append(f"description.txt: {desc_len} characters with a {brand_len} character brand "
                      f"(limit {C.LIMITS['description']})")
    if C.BRAND_TOKEN not in desc:
        errors.append(f"description.txt: must use {C.BRAND_TOKEN} wherever the app name appears")
    blocks = desc.split("\n\n")
    last = blocks[-1] if blocks else ""
    expected = C.app_disclaimer(locale)
    if expected is None:
        warnings.append("description.txt: cannot verify the closing line (no tools/l10n/work file)")
    elif last != expected:
        errors.append(f"description.txt: last paragraph must be the in-app line '{expected}' (found '{last}')")
    body = "\n\n".join(blocks[:-1])
    if C.claim_hits(body, locale):
        errors.append(f"description.txt: claim wording {C.claim_hits(body, locale)}")
    if C.third_party_hits(desc):
        errors.append(f"description.txt: third-party mark {C.third_party_hits(desc)}")
    shape = C.description_shape(desc)
    info["shape"] = shape
    if en_shape is not None and shape != en_shape:
        errors.append(f"description.txt: paragraph layout {shape} differs from English {en_shape} (a feature may be missing)")
    if "•" not in desc:
        errors.append("description.txt: expected bullet lines starting with '• '")

    # ---------------- release notes
    notes = data.get("release_notes", "")
    notes_len = _len(C.substitute(notes, stand_in))
    info["notes"] = notes_len
    if not notes:
        errors.append("release_notes.txt: empty")
    errors += C.hygiene_problems("release_notes.txt", notes, multiline=True)
    if notes_len > C.LIMITS["release_notes"]:
        errors.append(f"release_notes.txt: {notes_len} characters (limit {C.LIMITS['release_notes']})")
    if C.claim_hits(notes, locale):
        errors.append(f"release_notes.txt: claim wording {C.claim_hits(notes, locale)}")
    if C.third_party_hits(notes):
        errors.append(f"release_notes.txt: third-party mark {C.third_party_hits(notes)}")

    # ---------------- screenshot captions
    caps = data.get("captions", [])
    if len(caps) != C.CAPTION_COUNT:
        errors.append(f"screenshot_captions.txt: {len(caps)} lines, need exactly {C.CAPTION_COUNT} "
                      "(ten pictures: a title, then the line under it)")
    info["cap_max"] = max((len(c) for c in caps), default=0)
    for i, cap in enumerate(caps, 1):
        if not cap.strip():
            errors.append(f"screenshot_captions.txt: line {i} is empty")
        errors += C.hygiene_problems(f"screenshot_captions.txt line {i}", cap)
        if len(cap) > C.caption_limit(i):
            errors.append(f"screenshot_captions.txt: line {i} has {len(cap)} characters (limit {C.caption_limit(i)})")
        if C.claim_hits(cap, locale):
            errors.append(f"screenshot_captions.txt: line {i} claim wording {C.claim_hits(cap, locale)}")
        if C.third_party_hits(cap):
            errors.append(f"screenshot_captions.txt: line {i} third-party mark {C.third_party_hits(cap)}")

    # ---------------- audience terms
    errors += check_audience(locale, data, sub, kw, [sub, promo, desc, notes] + caps)
    return errors, warnings, info, data


def check_audience(locale: str, data: dict, subtitle: str, keywords: str, visible: list[str]) -> list[str]:
    errs: list[str] = []
    at = data.get("audience_terms")
    if not isinstance(at, dict):
        return ["audience_terms.json: must be a JSON object"]
    if at.get("locale") != locale:
        errs.append(f"audience_terms.json: 'locale' must be '{locale}'")
    if not isinstance(at.get("language"), str) or not at["language"]:
        errs.append("audience_terms.json: 'language' (English name of the language) is required")
    kw_tokens = set(C.keyword_tokens(keywords, locale))
    sub_tokens = set(C.tokens(subtitle, locale))
    explained: set[str] = set()

    def words_ok(words, where: str, label: str):
        if not isinstance(words, list) or not words or not all(isinstance(w, str) and w for w in words):
            errs.append(f"audience_terms.json: {label}: 'words' must be a non-empty list of strings")
            return
        for w in words:
            toks = C.tokens(w, locale)
            if not toks:
                errs.append(f"audience_terms.json: {label}: '{w}' has no usable word")
                continue
            explained.update(toks)
            pool = kw_tokens if where == "keywords" else sub_tokens
            missing = [t for t in toks if t not in pool]
            if missing:
                errs.append(f"audience_terms.json: {label}: '{w}' is listed as '{where}' but {missing} is not there")

    dys = at.get("dyslexia")
    if not isinstance(dys, dict):
        errs.append("audience_terms.json: 'dyslexia' object is required")
    else:
        if dys.get("main_placement") not in ("subtitle", "keywords"):
            errs.append("audience_terms.json: dyslexia.main_placement must be 'subtitle' or 'keywords'")
        else:
            words_ok([dys.get("main", "")], dys["main_placement"], "dyslexia.main")
        alts = dys.get("keyword_alternates", [])
        if alts:
            words_ok(alts, "keywords", "dyslexia.keyword_alternates")
        if not isinstance(dys.get("why"), str) or len(dys["why"]) < 15:
            errs.append("audience_terms.json: dyslexia.why is required")
    vs = at.get("visual_snow")
    if not isinstance(vs, dict):
        errs.append("audience_terms.json: 'visual_snow' object is required (term may be null with a reason)")
    else:
        if vs.get("term") is None:
            if not isinstance(vs.get("why"), str) or len(vs["why"]) < 15:
                errs.append("audience_terms.json: visual_snow.term is null, so 'why' must say why")
        else:
            words_ok([vs["term"]], "keywords", "visual_snow.term")
            if vs.get("confidence") not in ("high", "medium", "low"):
                errs.append("audience_terms.json: visual_snow.confidence must be high, medium or low")
            phrase = C.fold(vs["term"], locale)
            for text in visible:
                if phrase and phrase in C.fold(text, locale):
                    errs.append(f"the term '{vs['term']}' appears outside the keywords (keep condition names in keywords only)")
                    break
    terms = at.get("terms")
    if not isinstance(terms, list) or not terms:
        errs.append("audience_terms.json: 'terms' must be a non-empty list")
        terms = []
    for i, t in enumerate(terms, 1):
        label = f"terms[{i}]"
        if not isinstance(t, dict):
            errs.append(f"audience_terms.json: {label} must be an object")
            continue
        if not isinstance(t.get("concept"), str) or not t["concept"]:
            errs.append(f"audience_terms.json: {label}.concept is required")
        if t.get("placement") not in ("subtitle", "keywords"):
            errs.append(f"audience_terms.json: {label}.placement must be 'subtitle' or 'keywords'")
        else:
            words_ok(t.get("words"), t["placement"], f"{label} ({t.get('concept')})")
        if t.get("confidence") not in ("high", "medium", "low"):
            errs.append(f"audience_terms.json: {label}.confidence must be high, medium or low")
        if not isinstance(t.get("why"), str) or len(t["why"]) < 10:
            errs.append(f"audience_terms.json: {label}.why is required")
    unexplained = sorted(kw_tokens - explained)
    if unexplained:
        errs.append(f"audience_terms.json: keyword words not explained by any term: {unexplained}")
    if not isinstance(at.get("review"), str) or not at["review"]:
        errs.append("audience_terms.json: 'review' (what a native reviewer should check) is required")
    return errs


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--metadata", default=str(C.METADATA), help="templates folder (default appstore/metadata)")
    ap.add_argument("--locale", default="", help="comma separated locales (default: all 27)")
    ap.add_argument("--brand-len", type=int, default=C.REF_BRAND_LEN,
                    help="brand length used for the fit checks (default 10)")
    ap.add_argument("--strict", action="store_true", help="treat warnings as errors")
    ap.add_argument("--quiet", action="store_true", help="only print problems and the summary")
    a = ap.parse_args()

    root = Path(a.metadata)
    wanted = [x.strip() for x in a.locale.split(",") if x.strip()] or list(C.STORE_LOCALES)
    unknown = [x for x in wanted if x not in C.LOCALES]
    if unknown:
        print(f"unknown locale(s): {unknown}", file=sys.stderr)
        return 2

    # English first: its description layout is the reference for every other locale.
    en_data, _ = C.load_template("en", root)
    en_shape = C.description_shape(en_data["description"]) if en_data.get("description") else None

    total_err = total_warn = 0
    rows = []
    for loc in wanted:
        errors, warnings, info, data = check_locale(loc, root, en_shape if loc != "en" else None, a.brand_len)
        total_err += len(errors)
        total_warn += len(warnings)
        cb = info.get("C_budget", "-")
        rows.append((loc, info.get("B_budget", "-"), "null" if cb is None else cb, info.get("subtitle", "-"),
                     info.get("keywords", "-"), info.get("promo", "-"), info.get("desc", "-"), info.get("notes", "-"),
                     info.get("cap_max", "-"), len(errors), len(warnings)))
        for m in errors:
            print(f"ERROR   {loc}: {m}")
        for m in warnings:
            print(f"warning {loc}: {m}")
        for m in info.get("infos", []):
            print(f"note    {loc}: {m}")

    if not a.quiet:
        print()
        print(f"Limits: name 30, subtitle 30, keywords 100, promo 170, description 4000, release notes 4000, caption title 40, caption text 100. "
              f"Brand stand-in: {a.brand_len} characters.")
        print(f"{'locale':7} {'B max':>5} {'C max':>5} {'sub':>4} {'kw':>4} {'promo':>5} {'desc':>5} {'notes':>5} {'cap':>4} {'err':>4} {'warn':>4}")
        for r in rows:
            print(f"{r[0]:7} {r[1]!s:>5} {r[2]!s:>5} {r[3]!s:>4} {r[4]!s:>4} {r[5]!s:>5} {r[6]!s:>5} {r[7]!s:>5} {r[8]!s:>4} {r[9]:>4} {r[10]:>4}")
        print("(B max / C max = longest brand, in characters, that still fits the 30 character name; 'null' = C switched off)")
    print(f"{len(wanted)} locale(s) checked: {total_err} error(s), {total_warn} warning(s)")
    if total_err or (a.strict and total_warn):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
