#!/usr/bin/env python3
"""Prove which bundled reader fonts cover the alphabets of every UI locale.

For each UI locale (en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id
ms vi et lv lt) this builds the set of characters the language needs, checks it against the cmap
of every bundled TrueType file (Regular and Bold separately), and writes:

  docs/font-coverage.json      locale -> font (PostScript name) -> missing characters
  docs/FONTS.md               the GENERATED locale-coverage / content-coverage tables

Run it in isolated mode, like build_fonts.py:

    python3 -I tools/fonts/coverage.py                    # report to stdout
    python3 -I tools/fonts/coverage.py --write            # also write docs/font-coverage.json
    python3 -I tools/fonts/coverage.py --write --update-doc docs/FONTS.md
    python3 -I tools/fonts/coverage.py --check            # fail if the JSON on disk is stale
    python3 -I tools/fonts/coverage.py --cldr-check       # cross-check the tables against CLDR (network)
    python3 -I tools/fonts/coverage.py --with-previous    # also compare the previous Atkinson v1.006

Only the standard library and fontTools are used. Nothing here touches the font files.

How the character sets are built (tiers, in decreasing severity)
  letters    every letter of the language's alphabet in upper and lower case (CLDR "main" exemplar
             set, plus the orthographic extras listed in the table), the ASCII range, and in-word
             punctuation that is part of the spelling (Catalan l.l middle dot).
  optional   letters that are legacy, discouraged or loan-word only (Romanian cedilla forms, German
             capital sharp s, Latvian pre-1946 letters, the Croatian digraph code points ...).
  punct      punctuation and spaces the language uses: no-break space, curly and low-9 quotes,
             guillemets, en/em dash, ellipsis, inverted ? and !, and the narrow no-break space.
  numbers    number-format symbols that Text(value, format:) emits for the locale (CLDR 49).
  combining  Vietnamese tone marks as combining characters, for pasted text that is not NFC.

Status per (locale, font): full (nothing missing), ok (only optional/combining missing), fallback
(punctuation or number symbols missing: a system glyph is drawn per character, acceptable), hide
(a required letter is missing: the same word would be drawn in two typefaces, so the font should not
be offered, for reading or calibration, in that locale).
"""
from __future__ import annotations

import argparse
import json
import sys
import unicodedata
import urllib.request
from pathlib import Path

# -I removes the script directory from sys.path; this is our own folder, not the download cache.
sys.dont_write_bytecode = True      # keep __pycache__ out of the repository
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_fonts as bf  # noqa: E402
from fontTools.ttLib import TTFont  # noqa: E402

REPO_ROOT = bf.REPO_ROOT
DEFAULT_JSON = REPO_ROOT / "docs" / "font-coverage.json"
CLDR_TAG = "49.0.0"
CLDR_URL = ("https://raw.githubusercontent.com/unicode-org/cldr-json/" + CLDR_TAG +
            "/cldr-json/{pkg}/main/{loc}/{name}.json")
CLDR_CACHE = Path("/mnt/storage/Downloads/dyslexia-read-fonts/cldr")

NBSP, NNBSP, MINUS, MIDDOT = " ", " ", "−", "·"
ASCII_PRINTABLE = "".join(chr(c) for c in range(0x20, 0x7F))
# Needed for every language: no-break space, curly single/double quotes, en dash, em dash, ellipsis.
COMMON_PUNCT = NBSP + "‘’“”–—…"
VI_TONES = ("̀", "̉", "̃", "́", "̣")   # grave, hook above, tilde, acute, dot below
TR_UPPER = {"i": "İ", "ı": "I"}                          # Turkish i -> dotted capital, dotless -> I

TIERS = ("letters", "optional", "punct", "numbers", "combining")
RANK = {"full": 0, "ok": 1, "fallback": 2, "hide": 3}


# --------------------------------------------------------------------------- locale tables
# Letters are lowercase here; upper case is derived (Turkish and digraphs handled explicitly).
# Non-ASCII letters whose look-alikes matter (Romanian comma-below, Turkish dotted/dotless i) are
# written as \u escapes so a copy/paste slip cannot swap a cedilla for a comma.

class Locale:
    def __init__(self, code, name, letters, optional="", punct="", numbers="", combining="",
                 cldr=None, turkish=False, note=""):
        self.code, self.name, self.letters, self.optional = code, name, letters, optional
        self.punct, self.numbers, self.combining = punct, numbers, combining
        self.cldr = cldr or code
        self.turkish, self.note = turkish, note


AZ = "abcdefghijklmnopqrstuvwxyz"
LOCALES: tuple[Locale, ...] = (
    Locale("en", "English", AZ, optional="áàâäçéèêëíîïñóôöúùûüÿ",
           note="loan-word diacritics (cafe, naive, jalapeno) are optional"),
    Locale("es", "Spanish", AZ + "ñáéíóúü", punct="«»¿¡"),
    Locale("fr", "French", AZ + "àâæçéèêëîïôœùûüÿ", punct="«»‹›" + NNBSP, numbers=NNBSP,
           note="U+202F is the number group separator and the typographic space before ; : ! ? »"),
    Locale("fr-CA", "French (Canada)", AZ + "àâæçéèêëîïôœùûüÿ", punct="«»‹›",
           note="CLDR groups digits with U+00A0 in fr-CA; pasted text may still carry U+202F"),
    Locale("de", "German", AZ + "äöüß", optional="ẞ", punct="„‚»«›‹",
           note="U+1E9E capital sharp s is optional (modern orthography permits SS or ẞ)"),
    Locale("it", "Italian", AZ + "àèéìòù", optional="íîïóúû", punct="«»"),
    Locale("pt-BR", "Portuguese (Brazil)", AZ + "áàâãçéêíóôõú", optional="ü", cldr="pt",
           note="u-diaeresis was dropped in 1990 but survives in proper names"),
    Locale("pt-PT", "Portuguese (Portugal)", AZ + "áàâãçéêíóôõú", punct="«»"),
    Locale("nl", "Dutch", AZ + "áäéëíïóöúü", optional="ĳ", punct="„‚",
           note="the ij ligature U+0133 is optional (ij is normally typed as two letters)"),
    Locale("sv", "Swedish", AZ + "åäöéà", punct="»«", numbers=MINUS),
    Locale("da", "Danish", AZ + "æøå", optional="éèêëüäöóô", punct="„‚»«›‹"),
    Locale("nb", "Norwegian Bokmal", AZ + "æøåàéóòô", optional="èêáçüäö", punct="«»‹›„‚", numbers=MINUS),
    Locale("fi", "Finnish", AZ + "åäöšž", punct="»«", numbers=MINUS,
           note="CLDR lists s-caron and z-caron as main letters (loan words and names)"),
    Locale("pl", "Polish", AZ + "ąćęłńóśźż", punct="„‚«»"),
    Locale("cs", "Czech", AZ + "áčďéěíňóřšťúůýž", punct="„‚»«›‹"),
    Locale("sk", "Slovak", AZ + "áäčďéíĺľňóôŕšťúýž", punct="„‚»«",
           note="l-acute (U+013A) and r-acute are ordinary Slovak letters"),
    Locale("hu", "Hungarian", AZ + "áéíóöőúüű", punct="„‚»«",
           note="o and u with DOUBLE acute (U+0151, U+0171), not the Latin-1 umlaut look-alikes"),
    Locale("ro", "Romanian", AZ + "ăâîșț", optional="şţ",
           punct="„‚«»",
           note="required forms are COMMA-below U+0219/U+021B; cedilla U+015F/U+0163 is legacy, optional"),
    Locale("hr", "Croatian", AZ + "čćđšž", optional="ǆǉǌ", punct="„‚»«", numbers=MINUS,
           note="dz-caron, lj and nj digraph code points are optional (normally typed as two letters)"),
    Locale("ca", "Catalan", AZ + "àçéèíïóòúü" + MIDDOT, optional="ŀ", punct="«»",
           note="l.l is l + U+00B7 + l; the single code point U+0140 is optional"),
    Locale("tr", "Turkish", "abcçdefgğhıijklmnoöprsştuüvyz", optional="âîû",
           punct="«»", turkish=True,
           note="dotted capital I (U+0130) and dotless i (U+0131) are both ordinary letters"),
    Locale("id", "Indonesian", AZ),
    Locale("ms", "Malay", AZ),
    Locale("vi", "Vietnamese", AZ + "ăâđêôơư", combining="".join(VI_TONES),
           note="full tonal set: 12 vowels x 6 forms, plus d-stroke, as precomposed NFC code points"),
    Locale("et", "Estonian", AZ + "šžõäöü", punct="„‚«»", numbers=MINUS),
    Locale("lv", "Latvian", AZ + "āčēģīķļņšūž", optional="ōŗ", punct="„‚«»",
           note="o-macron and r-cedilla are pre-1946 spelling, optional"),
    Locale("lt", "Lithuanian", AZ + "ąčęėįšųūž", punct="„‚", numbers=MINUS),
)
LOCALE_BY_CODE = {l.code: l for l in LOCALES}


def vi_letters() -> str:
    out = set("bcdđghklmnpqrstvx")
    for base in "aăâeêioôơuưy":
        out.add(base)
        for tone in VI_TONES:
            composed = unicodedata.normalize("NFC", base + tone)
            assert len(composed) == 1, (base, tone)
            out.add(composed)
    return "".join(sorted(out))


def both_cases(letters: str, turkish: bool = False) -> set[str]:
    out: set[str] = set()
    for ch in letters:
        out.add(ch)
        up = TR_UPPER.get(ch, ch.upper()) if turkish else ch.upper()
        if len(up) == 1:                     # German sharp s upper-cases to "SS": skipped, not a letter pair
            out.add(up)
        title = ch.title()
        if len(title) == 1:                  # dz-caron / lj / nj have a title-case form too
            out.add(title)
    return out


def tiers_for(loc: Locale) -> dict[str, set[str]]:
    letters = loc.letters + vi_letters() if loc.code == "vi" else loc.letters
    return {
        "letters": both_cases(letters, loc.turkish) | set(ASCII_PRINTABLE),
        "optional": both_cases(loc.optional, loc.turkish) - both_cases(letters, loc.turkish),
        "punct": set(COMMON_PUNCT) | set(loc.punct),
        "numbers": set(loc.numbers),
        "combining": set(loc.combining),
    }


def selftest() -> None:
    ro = tiers_for(LOCALE_BY_CODE["ro"])
    assert {"Ș", "ș", "Ț", "ț"} <= ro["letters"], "Romanian needs comma-below"
    assert not ({"Ş", "ş", "Ţ", "ţ"} & ro["letters"]), "cedilla belongs in optional"
    assert {"Ş", "ş", "Ţ", "ţ"} <= ro["optional"]
    tr = tiers_for(LOCALE_BY_CODE["tr"])
    assert {"İ", "ı", "Ğ", "ğ", "Ş", "ş", "Ç", "Ö", "Ü"} <= tr["letters"]
    vi = tiers_for(LOCALE_BY_CODE["vi"])
    assert {"Ơ", "ơ", "Ư", "ư", "Đ", "đ", "Ạ", "ỹ", "Ă"} <= vi["letters"]
    assert len([c for c in vi["letters"] if ord(c) >= 0x80]) == 2 * (72 - 6 + 1), \
        "Vietnamese: 12 vowels x 6 forms (6 plain ASCII bases excluded) + d-stroke, both cases"
    assert MIDDOT in tiers_for(LOCALE_BY_CODE["ca"])["letters"]
    hu = tiers_for(LOCALE_BY_CODE["hu"])["letters"]
    assert {"Ő", "ő", "Ű", "ű"} <= hu
    sk = tiers_for(LOCALE_BY_CODE["sk"])["letters"]
    assert {"Ĺ", "ĺ", "Ľ", "ľ", "Ŕ", "ŕ"} <= sk
    de = tiers_for(LOCALE_BY_CODE["de"])
    assert "ß" in de["letters"] and "ẞ" in de["optional"] and "ẞ" not in de["letters"]
    fr = tiers_for(LOCALE_BY_CODE["fr"])
    assert {"Œ", "œ", "Ÿ", "ÿ"} <= fr["letters"]
    assert len(LOCALES) == 27 and len({l.code for l in LOCALES}) == 27


# --------------------------------------------------------------------------- fonts
FAMILY_ID = {"AtkinsonHyperlegible": "atkinson", "Lexend": "lexend", "Literata": "literata"}
FAMILY_ORDER = ("atkinson", "lexend", "literata")
FAMILY_TITLE = {"atkinson": "Atkinson Hyperlegible", "lexend": "Lexend", "literata": "Literata"}


def load_font(path: Path, family: str) -> dict:
    font = TTFont(str(path), lazy=True)
    ps = next(r.toUnicode() for r in font["name"].names if r.nameID == 6)
    hhea, os2, upm = font["hhea"], font["OS/2"], font["head"].unitsPerEm
    hmtx, cmap = font["hmtx"], font.getBestCmap()
    metrics = {
        "ascent": hhea.ascent / upm, "descent": -hhea.descent / upm, "line_gap": hhea.lineGap / upm,
        "x_height": getattr(os2, "sxHeight", 0) / upm, "cap_height": getattr(os2, "sCapHeight", 0) / upm,
        "avg_lower_advance": sum(hmtx[cmap[ord(c)]][0] for c in AZ) / len(AZ) / upm}
    return {"ps": ps, "family": family, "file": path.name, "sha256": bf.sha256_file(path), "metrics": metrics,
            "version": next((r.toUnicode() for r in font["name"].names if r.nameID == 5), "?"),
            "glyphs": len(font.getGlyphOrder()), "cmap": set(font.getBestCmap()), "path": path}


def load_bundle(dest: Path) -> list[dict]:
    out = []
    for fam in bf.FAMILIES:
        for ff in fam.files:
            p = dest / ff.filename
            if not p.exists():
                raise SystemExit(f"missing font {p}")
            out.append(load_font(p, FAMILY_ID[fam.stem]))
    return out


def load_previous_atkinson(cache: Path) -> list[dict]:
    """The v1.006 files the bundle used before the switch to Atkinson Hyperlegible Next, from the cache."""
    out = []
    for style, sha in bf.PREVIOUS_ATKINSON_SHA256.items():
        p = cache / "atkinson" / f"AtkinsonHyperlegible-{style}.ttf"
        if not p.exists() or bf.sha256_file(p) != sha:
            url = bf.RAW.format(repo="atkinson-hyperlegible", commit=bf.PREVIOUS_ATKINSON_COMMIT,
                                path=f"fonts/ttf/AtkinsonHyperlegible-{style}.ttf")
            bf.fetch(url, p, sha, offline=False)
        out.append(load_font(p, "atkinson-v1.006"))
    return out


# --------------------------------------------------------------------------- evaluation
def rel(path: Path) -> str:
    try:
        return str(path.relative_to(REPO_ROOT))
    except ValueError:
        return str(path)


def cp(c: str) -> str:
    return f"U+{ord(c):04X}"


def visible(c: str) -> bool:
    return unicodedata.category(c) not in ("Zs", "Cf", "Cc", "Mn", "Me")


def show(c: str) -> str:
    """The character itself, or its code point when it would print as nothing (spaces, marks)."""
    return c if visible(c) else cp(c)


def label(c: str) -> str:
    return f"{cp(c)} {c}" if visible(c) else f"{cp(c)} ({unicodedata.name(c, 'unnamed')})"


def join_chars(cs) -> str:
    return "".join(sorted(cs, key=ord))


def status_of(miss: dict[str, str]) -> str:
    if miss["letters"]:
        return "hide"
    if miss["punct"] or miss["numbers"]:
        return "fallback"
    if miss["optional"] or miss["combining"]:
        return "ok"
    return "full"


def evaluate(fonts: list[dict]) -> dict:
    result: dict = {}
    for loc in LOCALES:
        t = tiers_for(loc)
        per_font, fam_status = {}, {}
        for f in fonts:
            miss = {k: join_chars(c for c in t[k] if ord(c) not in f["cmap"]) for k in TIERS}
            entry = {"status": status_of(miss), "missing": join_chars(set("".join(miss.values())))}
            entry.update({k: miss[k] for k in TIERS})
            per_font[f["ps"]] = entry
            worst = fam_status.get(f["family"], "full")
            fam_status[f["family"]] = max(worst, entry["status"], key=RANK.get)
        result[loc.code] = {
            "name": loc.name, "cldr": loc.cldr, "note": loc.note,
            "required": {k: join_chars(t[k]) for k in TIERS},
            "fonts": per_font, "family_status": fam_status,
        }
    return result


# --------------------------------------------------------------------------- content / app scans
def scan_text_sources(root: Path, pattern: str, fonts: list[dict]) -> dict:
    files = sorted(root.rglob(pattern)) if root.exists() else []
    per_file, total = {}, {}
    for path in files:
        chars: dict[str, int] = {}
        for ch in bf.swift_string_chars(path.read_text(encoding="utf-8")):
            if ch not in "\n\r\t\0":
                chars[ch] = chars.get(ch, 0) + 1
        decomposed = join_chars(c for c in chars if unicodedata.category(c).startswith("M"))
        miss = {f["ps"]: join_chars(c for c in chars if ord(c) not in f["cmap"]) for f in fonts}
        per_file[rel(path)] = {
            "chars": sum(chars.values()), "distinct": len(chars),
            "non_ascii": join_chars(c for c in chars if ord(c) > 0x7E),
            "combining_marks": decomposed, "missing": miss}
        for c, n in chars.items():
            total[c] = total.get(c, 0) + n
    all_missing = {f["ps"]: join_chars(c for c in total if ord(c) not in f["cmap"]) for f in fonts}
    return {"files": per_file, "distinct": len(total), "non_ascii": join_chars(c for c in total if ord(c) > 0x7E),
            "missing": all_missing}


def scan_xcstrings(path: Path, fonts: list[dict]) -> dict | None:
    """Check every translated string of the String Catalog against the fonts, per locale."""
    if not path.exists():
        return None
    data = json.loads(path.read_text(encoding="utf-8"))
    chars_by_loc: dict[str, set[str]] = {}

    def walk(node, loc):
        if isinstance(node, dict):
            if isinstance(node.get("value"), str):
                chars_by_loc.setdefault(loc, set()).update(unicodedata.normalize("NFC", node["value"]))
            for v in node.values():
                walk(v, loc)
        elif isinstance(node, list):
            for v in node:
                walk(v, loc)

    for entry in data.get("strings", {}).values():
        for loc, body in entry.get("localizations", {}).items():
            walk(body, loc)
    out = {}
    for loc, chars in sorted(chars_by_loc.items()):
        chars = {c for c in chars if ord(c) > 0x7E}      # ASCII is already proven by build_fonts.py
        out[loc] = {f["ps"]: join_chars(c for c in chars if ord(c) not in f["cmap"]) for f in fonts}
    return {"path": rel(path), "locales": out}


# --------------------------------------------------------------------------- CLDR cross-check
def cldr_json(pkg: str, loc: str, name: str) -> dict:
    cache = CLDR_CACHE / CLDR_TAG / f"{loc}.{name}.json"
    if not cache.exists():
        bf._prefer_ipv4()
        cache.parent.mkdir(parents=True, exist_ok=True)
        req = urllib.request.Request(CLDR_URL.format(pkg=pkg, loc=loc, name=name),
                                     headers={"User-Agent": "dyslexia-read-font-coverage"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            cache.write_bytes(resp.read())
    return json.loads(cache.read_text(encoding="utf-8"))["main"]


def parse_unicode_set(s: str) -> set[str]:
    """Single code points of a CLDR exemplar set such as '[a á {ch} ñ]' (multi-char {..} items skipped)."""
    chars: set[str] = set()
    depth = 0
    for c in s.strip()[1:-1]:
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        elif not depth and not c.isspace() and c != "\\":
            chars.add(c)
    return {n for n in (unicodedata.normalize("NFC", c) for c in chars) if len(n) == 1}


def cldr_check() -> int:
    bad = 0
    print(f"CLDR {CLDR_TAG} cross-check (main exemplar letters, quotation delimiters, number symbols)")
    from concurrent.futures import ThreadPoolExecutor
    wanted = [(pkg, l.cldr, name) for l in LOCALES for pkg, name in
              (("cldr-misc-full", "characters"), ("cldr-misc-full", "delimiters"), ("cldr-numbers-full", "numbers"))]
    with ThreadPoolExecutor(max_workers=8) as pool:      # prefetch into the cache; a failure shows up below
        list(pool.map(lambda a: cldr_json(*a), wanted))
    for loc in LOCALES:
        t = tiers_for(loc)
        mine_all = set().union(*t.values())
        main_json = cldr_json("cldr-misc-full", loc.cldr, "characters")
        key = next(iter(main_json))
        ch = main_json[key]["characters"]
        main = {c for c in parse_unicode_set(ch["exemplarCharacters"]) if c.isalpha() or c == MIDDOT}
        aux = {c for c in parse_unicode_set(ch.get("auxiliary", "[]")) if c.isalpha() or c == MIDDOT}
        omitted = sorted(c for c in main if c not in t["letters"])
        own = loc.letters + (vi_letters() if loc.code == "vi" else "")
        extra = sorted(c for c in own if c not in main and c not in aux and c not in AZ)
        delim = cldr_json("cldr-misc-full", loc.cldr, "delimiters")[key]["delimiters"]
        quotes = set("".join(delim.values()))
        quote_gap = sorted(q for q in quotes if q not in mine_all)
        num = cldr_json("cldr-numbers-full", loc.cldr, "numbers")[key]["numbers"]
        sym = num["symbols-numberSystem-latn"]
        pct = num["percentFormats-numberSystem-latn"]["standard"]
        needed = set(sym["decimal"] + sym["group"] + sym["minusSign"] + pct) - set("#,.0%-\\")
        needed = {c for c in needed if ord(c) > 0x7E}
        num_gap = sorted(c for c in needed if c not in mine_all)
        problems = []
        if omitted:
            problems.append("CLDR main letters missing from table: " + " ".join(omitted))
        if quote_gap:
            problems.append("CLDR quotation marks missing from table: " + " ".join(quote_gap))
        if num_gap:
            problems.append("number symbols missing from table: " + " ".join(cp(c) for c in num_gap))
        info = ("; beyond CLDR main (kept deliberately): " + " ".join(extra)) if extra else ""
        print(f"  {loc.code:6} {'OK' if not problems else 'DIFF'}{info}")
        for p in problems:
            print(f"         {p}")
        bad += bool(problems)
    return 1 if bad else 0


def fc_check(fonts: list[dict]) -> int:
    """Independent check: fontconfig's own orthography tables (fc-lang) against this script's verdicts."""
    import shutil
    import subprocess
    if not shutil.which("fc-scan"):
        print("fc-scan not installed; skipping")
        return 0
    result = evaluate(fonts)
    bad = 0
    print("fontconfig (fc-scan %{lang}) versus this script, Regular files, base language of each locale")
    for f in fonts:
        if not f["ps"].endswith("-Regular"):
            continue
        langs = set(subprocess.run(["fc-scan", "--format", "%{lang}", str(f["path"])], capture_output=True,
                                   text=True, check=True).stdout.split("|"))
        notes = []
        for loc in LOCALES:
            st = result[loc.code]["fonts"][f["ps"]]
            fc_ok = loc.code.split("-")[0] in langs
            if st["status"] == "hide" and fc_ok:
                notes.append(f"{loc.code}: fontconfig says covered but a required letter is missing  <-- DISAGREE")
                bad += 1
            elif st["status"] != "hide" and not fc_ok:
                miss = st["optional"] or st["punct"] or st["numbers"]
                if st["status"] == "full" or not miss:
                    notes.append(f"{loc.code}: fontconfig says NOT covered but nothing is missing here  <-- DISAGREE")
                    bad += 1
                else:
                    notes.append(f"{loc.code}: fontconfig stricter, because of optional/punctuation: "
                                 + ", ".join(label(c) for c in miss))
        print(f"  {f['ps']}: " + ("agrees everywhere" if not notes else ""))
        for n in notes:
            print("     " + n)
    return 1 if bad else 0


# --------------------------------------------------------------------------- reports
def cell(fam_of: dict, fam: str, result_loc: dict) -> str:
    """Matrix cell for one (locale, family): worst status over Regular and Bold, with the characters."""
    ps_entries = [e for ps, e in result_loc["fonts"].items() if fam_of[ps] == fam]
    status = result_loc["family_status"][fam]
    union = lambda k: join_chars(set("".join(e[k] for e in ps_entries)))   # noqa: E731
    if status == "full":
        return "full"
    if status == "ok":
        return "ok (optional: " + " ".join(show(c) for c in join_chars(set(union("optional")) | set(union("combining")))) + ")"
    if status == "fallback":
        return "fallback: " + " ".join(show(c) for c in join_chars(set(union("punct")) | set(union("numbers"))))
    letters = union("letters")
    return "**hide**: " + (" ".join(letters) if len(letters) <= 12 else f"{len(letters)} letters, e.g. " + " ".join(letters[:8]))


def hide_lists(result: dict, families: list[str]) -> dict[str, list[str]]:
    return {fam: [code for code, r in result.items() if r["family_status"][fam] == "hide"] for fam in families}


def regular_equals_bold(fonts: list[dict], result: dict) -> bool:
    by_family: dict[str, list[str]] = {}
    for f in fonts:
        by_family.setdefault(f["family"], []).append(f["ps"])
    return all(len({r["fonts"][ps]["missing"] for ps in pss}) == 1
               for r in result.values() for pss in by_family.values())


def build_report(fonts: list[dict], result: dict, content: dict, app: dict, xc: dict | None) -> dict:
    families = [f for f in dict.fromkeys(x["family"] for x in fonts)]
    return {
        "schema": 1,
        "tool": "tools/fonts/coverage.py",
        "cldr": CLDR_TAG,
        "status_legend": {
            "full": "every required and optional character has a glyph",
            "ok": "only optional/legacy letters or combining marks are missing",
            "fallback": "only punctuation or number symbols are missing; CoreText draws those from a system font",
            "hide": "a required letter is missing; do not offer this font for the locale"},
        "tiers": {
            "letters": "alphabet in both cases, ASCII, in-word punctuation (Catalan middle dot)",
            "optional": "legacy, discouraged or loan-word letters",
            "punct": "no-break space, quotes, guillemets, dashes, ellipsis, inverted ? and !, narrow no-break space",
            "numbers": "symbols Text(value, format:) emits for the locale (CLDR)",
            "combining": "Vietnamese tone marks, for decomposed (non-NFC) input"},
        "fonts": {f["ps"]: {"family": f["family"], "file": f["file"], "version": f["version"],
                            "sha256": f["sha256"], "glyphs": f["glyphs"], "cmap": len(f["cmap"])} for f in fonts},
        "locales": result,
        "hide": hide_lists(result, families),
        "regular_and_bold_have_identical_gaps": regular_equals_bold(fonts, result),
        "content": content,
        "app_sources": app,
        "string_catalog": xc,
    }


def md_matrix(fonts: list[dict], result: dict) -> str:
    fam_of = {f["ps"]: f["family"] for f in fonts}
    families = list(dict.fromkeys(f["family"] for f in fonts))
    titles = [FAMILY_TITLE.get(f, f) for f in families]
    rows = ["| Locale | " + " | ".join(titles) + " |", "|---|" + "---|" * len(families)]
    for code, r in result.items():
        rows.append(f"| `{code}` {r['name']} | " + " | ".join(cell(fam_of, f, r) for f in families) + " |")
    return "\n".join(rows)


def md_gap_details(fonts: list[dict], result: dict) -> str:
    fam_of = {f["ps"]: f["family"] for f in fonts}
    lines = []
    for fam in dict.fromkeys(f["family"] for f in fonts):
        parts = []
        for code, r in result.items():
            es = [e for ps, e in r["fonts"].items() if fam_of[ps] == fam]
            gaps = {k: join_chars(set("".join(e[k] for e in es))) for k in TIERS}
            if not any(gaps.values()):
                continue
            bits = [f"{k} " + ", ".join(label(c) for c in v) for k, v in gaps.items() if v and (k != "letters" or len(v) <= 12)]
            bits += [f"letters: {len(v)} missing (" + ", ".join(label(c) for c in v[:6]) + ", ...)" for k, v in gaps.items()
                     if k == "letters" and len(v) > 12]
            parts.append(f"  - `{code}`: " + "; ".join(bits))
        lines.append(f"- **{FAMILY_TITLE.get(fam, fam)}**" + (": no gaps in any locale" if not parts else ""))
        lines += parts
    return "\n".join(lines)


def md_content(content: dict, app: dict, xc: dict | None, fonts: list[dict]) -> str:
    ps_list = [f["ps"] for f in fonts]
    out = []
    files = content["files"]
    out.append(f"Scanned {len(files)} Swift file(s) under `Packages/DRCore/Sources/DRCore/Content/`: "
               f"{content['distinct']} distinct string-literal characters"
               + (f", non-ASCII: {' '.join(content['non_ascii'])}." if content["non_ascii"] else ", all ASCII."))
    bad = {ps: m for ps, m in content["missing"].items() if m}
    out.append("Characters with no glyph in a bundled font: "
               + ("none, every character is covered by all six files." if not bad else
                  "; ".join(f"`{ps}`: " + ", ".join(label(c) for c in m) for ps, m in bad.items())))
    empty = [n for n, d in files.items() if d["chars"] < 40]
    if empty:
        out.append("Files that are still near-empty stubs when this was generated (their translated text is "
                   "NOT checked yet, rerun this script after they are filled): "
                   + ", ".join(f"`{Path(n).name}`" for n in empty) + ".")
    marks = sorted({Path(n).name for n, d in files.items() if d["combining_marks"]})
    if marks:
        out.append("Combining marks (decomposed accents) found in: " + ", ".join(marks) + ".")
    out.append(f"App sources (`DyslexiaRead/**/*.swift`, {len(app['files'])} files): non-ASCII string characters "
               + (" ".join(app["non_ascii"]) if app["non_ascii"] else "none")
               + "; uncovered by any bundled font: "
               + ("none." if not any(app["missing"].values()) else
                  "; ".join(f"`{ps}`: " + ", ".join(label(c) for c in m) for ps, m in app["missing"].items() if m) + "."))
    if xc is None:
        out.append("String catalog `DyslexiaRead/Resources/Localizable.xcstrings` did not exist when this was generated, "
                   "so the translated UI strings are not checked yet. Rerun with it present: `coverage.py` checks every "
                   "locale's strings against all six files.")
    else:
        gaps = {loc: {ps: m for ps, m in d.items() if m} for loc, d in xc["locales"].items()}
        gaps = {k: v for k, v in gaps.items() if v}
        out.append(f"String catalog `{xc['path']}`, {len(xc['locales'])} locale(s): "
                   + ("every translated character is covered by all six files." if not gaps else
                      "gaps: " + "; ".join(f"`{loc}` " + ", ".join(f"{ps} lacks {', '.join(label(c) for c in m)}"
                                                                  for ps, m in d.items()) for loc, d in gaps.items())))
    return "\n\n".join(out)


def md_metrics(fonts: list[dict], prev: list[dict]) -> str:
    rows = ["| Font | Version | Ascent | Descent | Natural line height | x-height | Cap height | Avg lower-case advance |",
            "|---|---|---|---|---|---|---|---|"]
    for f in fonts + prev:
        m = f["metrics"]
        name = f["ps"] + (" (previous bundle)" if f in prev else "")
        rows.append(f"| `{name}` | {f['version'].split(';')[0].replace('Version ', '')} | {m['ascent']:.3f} | {m['descent']:.3f} "
                    f"| {m['ascent'] + m['descent'] + m['line_gap']:.3f} | {m['x_height']:.3f} | {m['cap_height']:.3f} "
                    f"| {m['avg_lower_advance']:.4f} |")
    return "\n".join(rows) + "\n\nAll values in em (units per em 1000 for all six files)."


def md_previous_compare(prev: list[dict], result_prev: dict) -> str:
    fam_of = {f["ps"]: f["family"] for f in prev}
    rows = ["| Locale | Atkinson v1.006 (previous bundle) |", "|---|---|"]
    for code, r in result_prev.items():
        c = cell(fam_of, "atkinson-v1.006", r)
        if c != "full":
            rows.append(f"| `{code}` {r['name']} | {c} |")
    return "\n".join(rows)


# --------------------------------------------------------------------------- main
def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dest", type=Path, default=bf.DEFAULT_DEST, help="folder with the bundled TTFs")
    ap.add_argument("--content", type=Path, default=bf.DEFAULT_CONTENT, help="DRCore Content folder to scan")
    ap.add_argument("--app", type=Path, default=REPO_ROOT / "DyslexiaRead", help="app sources to scan for non-ASCII")
    ap.add_argument("--catalog", type=Path, default=REPO_ROOT / "DyslexiaRead" / "Resources" / "Localizable.xcstrings")
    ap.add_argument("--json", type=Path, default=DEFAULT_JSON, help="where --write puts the report")
    ap.add_argument("--write", action="store_true", help="write the JSON report")
    ap.add_argument("--check", action="store_true", help="exit 1 if the JSON on disk differs from a fresh run")
    ap.add_argument("--update-doc", type=Path, help="rewrite the GENERATED locale-coverage sections of this file")
    ap.add_argument("--cldr-check", action="store_true", help="compare the tables with CLDR (needs network or cache)")
    ap.add_argument("--fc-check", action="store_true", help="cross-check with fontconfig's fc-scan (needs fc-scan)")
    ap.add_argument("--with-previous", action="store_true", help="also evaluate the previous Atkinson v1.006 files")
    ap.add_argument("--cache", type=Path, default=bf.DEFAULT_CACHE)
    args = ap.parse_args(argv)

    selftest()
    if args.cldr_check:
        return cldr_check()

    fonts = load_bundle(args.dest)
    if args.fc_check:
        return fc_check(fonts)
    result = evaluate(fonts)
    content = scan_text_sources(args.content, "*.swift", fonts)
    app = scan_text_sources(args.app, "*.swift", fonts)
    xc = scan_xcstrings(args.catalog, fonts)
    report = build_report(fonts, result, content, app, xc)
    text = json.dumps(report, ensure_ascii=False, indent=1) + "\n"

    print(f"{len(fonts)} fonts, {len(LOCALES)} locales")
    for f in fonts:
        print(f"  {f['ps']:32} {f['version'][:22]:22} glyphs={f['glyphs']:5} cmap={len(f['cmap'])}")
    print()
    print(md_matrix(fonts, result))
    print()
    for fam, codes in report["hide"].items():
        print(f"hide {FAMILY_TITLE.get(fam, fam)} for: {', '.join(codes) or 'none'}")
    print()
    print(md_content(content, app, xc, fonts))

    prev_result, prev = None, []
    if args.with_previous:
        prev = load_previous_atkinson(args.cache)
        prev_result = evaluate(prev)
        print()
        print("Previous Atkinson v1.006:")
        print(md_previous_compare(prev, prev_result))

    if args.check:
        # Only the font and locale verdicts are compared: the content/app/catalog scans change whenever
        # another file in the repository does, which is not staleness of the coverage result.
        stable = ("schema", "tool", "cldr", "status_legend", "tiers", "fonts", "locales", "hide",
                  "regular_and_bold_have_identical_gaps")
        try:
            on_disk = json.loads(args.json.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            on_disk = {}
        if {k: on_disk.get(k) for k in stable} != {k: report[k] for k in stable}:
            print(f"\nSTALE: {args.json} differs from a fresh run; run with --write", file=sys.stderr)
            return 1
        print(f"\n{args.json} is up to date (fonts and locale verdicts)")
    if args.write:
        args.json.write_text(text, encoding="utf-8")
        print(f"\nwrote {args.json}")
    if args.update_doc:
        sections = {
            "locale-matrix": md_matrix(fonts, result),
            "locale-gaps": md_gap_details(fonts, result),
            "content-locale": md_content(content, app, xc, fonts),
        }
        if prev_result is not None:
            sections["previous-atkinson"] = md_previous_compare(prev, prev_result)
            sections["font-metrics"] = md_metrics(fonts, prev)
        bf.update_doc(args.update_doc, sections)
        print(f"updated generated sections in {args.update_doc}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except bf.FontBuildError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
