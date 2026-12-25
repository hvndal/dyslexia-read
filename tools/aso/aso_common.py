"""Shared helpers for the ASO tools: paths, limits, template loading, tokenising, repeat and claim checks.

Plain Python 3, standard library only. Nothing here touches the network.
Import it from a script in this folder; the scripts set sys.dont_write_bytecode first so no __pycache__ appears.
"""
from __future__ import annotations

import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
METADATA = ROOT / "appstore" / "metadata"
FINAL = ROOT / "appstore" / "final"
FASTLANE = ROOT / "appstore" / "fastlane" / "metadata"
LISTING_CSV = ROOT / "appstore" / "listing.csv"
L10N_WORK = ROOT / "tools" / "l10n" / "work"

# The 27 UI locales (docs/CONTRACT-R2.md section 5). English is the source language.
LOCALES = ("en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt").split()
# App Store Connect offers no store page in these app languages. Their old templates stay in appstore/metadata, unused.
NO_STORE = ("et", "lv", "lt")
STORE_LOCALES = [x for x in LOCALES if x not in NO_STORE]

BRAND_TOKEN = "{{BRAND}}"
REF_BRAND_LEN = 10          # templates must still fit when the brand is up to this many characters
NAME_PATTERNS = ("A", "B", "C")

# App Store Connect limits (docs/NAMING.md, docs/APP_STORE_LISTING.md). Verify in App Store Connect before upload.
LIMITS = {
    "name": 30,
    "subtitle": 30,
    "keywords": 100,
    "promotional_text": 170,
    "description": 4000,
    "release_notes": 4000,
    "caption_title": 40,
    "caption_text": 100,
}
# Ten store pictures: for each a title and the line under it. tools/screenshots/carousel.js --check tells whether they fit.
CAPTION_COUNT = 20


def caption_limit(line: int) -> int:
    """Longest caption allowed on this line of screenshot_captions.txt (the first line is 1)."""
    return LIMITS["caption_title" if line % 2 else "caption_text"]

TEMPLATE_FILES = (
    "name_options.json", "subtitle.txt", "keywords.txt", "promotional_text.txt",
    "description.txt", "release_notes.txt", "screenshot_captions.txt", "audience_terms.json",
)
# Rendered files written by render.py (and read by to_fastlane.py).
FINAL_FIELDS = ("name", "subtitle", "keywords", "promotional_text", "description", "release_notes",
                "screenshot_captions")

EN_DISCLAIMER = "A reading-comfort app. Not a medical device."


# --------------------------------------------------------------------------- reading files

def read_text(path: Path) -> str:
    """UTF-8 text with CRLF turned into LF and ONE trailing newline removed (the files end with a newline)."""
    text = Path(path).read_text(encoding="utf-8").replace("\r\n", "\n")
    return text[:-1] if text.endswith("\n") else text


def write_exact(path: Path, value: str) -> None:
    """Write a rendered value with no trailing newline, so the file is exactly the field value."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")


def load_template(locale: str, root: Path = METADATA) -> tuple[dict, list[str]]:
    """Load one locale's template files. Returns (data, problems). Missing or broken files are problems."""
    d = Path(root) / locale
    data: dict = {"locale": locale}
    problems: list[str] = []
    if not d.is_dir():
        return data, [f"{locale}: folder {d} is missing"]
    for fname in TEMPLATE_FILES:
        if not (d / fname).is_file():
            problems.append(f"{locale}/{fname}: file is missing")
    if problems:
        return data, problems
    for fname in ("name_options.json", "audience_terms.json"):
        try:
            data[fname[:-5]] = json.loads((d / fname).read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            problems.append(f"{locale}/{fname}: invalid JSON ({e})")
    data["subtitle"] = read_text(d / "subtitle.txt")
    data["keywords"] = read_text(d / "keywords.txt")
    data["promotional_text"] = read_text(d / "promotional_text.txt")
    data["description"] = read_text(d / "description.txt")
    data["release_notes"] = read_text(d / "release_notes.txt")
    data["captions"] = read_text(d / "screenshot_captions.txt").split("\n")
    return data, problems


def app_disclaimer(locale: str) -> str | None:
    """The in-app translation of 'A reading-comfort app. Not a medical device.' (tools/l10n/work/<locale>.json).

    Read as data only: the l10n scripts are not imported. None when the work file is not there.
    """
    if locale == "en":
        return EN_DISCLAIMER
    p = L10N_WORK / f"{locale}.json"
    if not p.is_file():
        return None
    try:
        return json.loads(p.read_text(encoding="utf-8")).get(EN_DISCLAIMER)
    except (OSError, json.JSONDecodeError):
        return None


# --------------------------------------------------------------------------- rendering helpers

def brand_stand_in(n: int = REF_BRAND_LEN) -> str:
    return "W" * n


def substitute(text: str, brand: str) -> str:
    return text.replace(BRAND_TOKEN, brand)


# --------------------------------------------------------------------------- tokens and repeats

_SPECIAL_FOLD = {"ø": "o", "æ": "ae", "œ": "oe", "ß": "ss", "đ": "d", "ł": "l", "ı": "i", "þ": "th", "ð": "d"}


def nfc(text: str) -> str:
    return unicodedata.normalize("NFC", text)


def fold(text: str, locale: str = "en") -> str:
    """Lower case; for every locale except Vietnamese also strip diacritics (App Store search folds them).

    Vietnamese tone marks separate different words, so they are kept (only case is folded).
    """
    t = nfc(text).casefold()
    if locale == "vi":
        return t
    t = "".join(_SPECIAL_FOLD.get(c, c) for c in t)
    t = unicodedata.normalize("NFKD", t)
    return "".join(c for c in t if not unicodedata.combining(c))


def strip_marks(text: str) -> str:
    """Remove every diacritic (also the tone marks fold() keeps for Vietnamese) and map the special letters."""
    t = "".join(_SPECIAL_FOLD.get(c, c) for c in nfc(text).casefold())
    return "".join(c for c in unicodedata.normalize("NFKD", t) if not unicodedata.combining(c))


_TOKEN = re.compile(r"[^\W_]+", re.UNICODE)


def token_pairs(text: str, locale: str = "en", drop_brand: bool = True) -> list[tuple[str, str]]:
    """(folded, exact) word tokens. Apostrophes, hyphens and punctuation split words; one-letter tokens are ignored.

    'exact' keeps diacritics (case folded only), 'folded' is what the App Store search effectively compares.
    """
    if drop_brand:
        text = text.replace(BRAND_TOKEN, " ")
    out = []
    for w in _TOKEN.findall(nfc(text).casefold()):
        f = fold(w, locale)
        if len(f) > 1:
            out.append((f, w))
    return out


def tokens(text: str, locale: str = "en", drop_brand: bool = True) -> list[str]:
    """Folded word tokens (see token_pairs)."""
    return [f for f, _ in token_pairs(text, locale, drop_brand)]


def exact_tokens(text: str, locale: str = "en", drop_brand: bool = True) -> list[str]:
    return [e for _, e in token_pairs(text, locale, drop_brand)]


def stem_overlap(a: str, b: str) -> bool:
    """Loose stem match on folded tokens (eye/eyes, read/reading/reader). Used for warnings only."""
    if a == b:
        return False
    s, l = (a, b) if len(a) <= len(b) else (b, a)
    if len(s) < 3:
        return False
    if l.startswith(s) and len(l) - len(s) <= 3:
        return True
    p = 0
    for x, y in zip(a, b):
        if x != y:
            break
        p += 1
    return p >= 5 and p >= 0.75 * len(s)


def keyword_entries(keywords: str) -> list[str]:
    return keywords.split(",") if keywords else []


def keyword_tokens(keywords: str, locale: str) -> list[str]:
    out: list[str] = []
    for entry in keyword_entries(keywords):
        out.extend(tokens(entry, locale))
    return out


def repeat_report(reserved: dict[str, str], keywords: str, locale: str,
                  stem_exempt: frozenset = frozenset()) -> tuple[list[str], list[str]]:
    """Compare keyword tokens with the other fields (reserved maps a label to its text).

    stem_exempt: folded keyword tokens that may look like a form of a reserved word on purpose (for example the
    adjective 'dyslexic' next to 'dyslexia'); they still count as violations when the word is repeated exactly.

    Returns (violations, warnings). A violation is the same word (case and diacritics folded) in a reserved field
    or twice inside the keywords. A warning is a loose stem overlap (or, for Vietnamese, a match that only
    exists once tone marks are removed).
    """
    violations: list[str] = []
    warnings: list[str] = []
    seen_kw: dict[str, str] = {}
    kw: list[tuple[str, str, str]] = []   # (entry, folded token, exact token)
    for entry in keyword_entries(keywords):
        for f, e in token_pairs(entry, locale):
            kw.append((entry, f, e))
    for entry, f, _e in kw:
        if f in seen_kw:
            violations.append(f"'{f}' appears twice inside the keywords ('{seen_kw[f]}' and '{entry}')")
        else:
            seen_kw[f] = entry
    for label, text in reserved.items():
        pairs = token_pairs(text, locale)
        res_f = {f for f, _ in pairs}
        res_plain = {strip_marks(f) for f in res_f}
        for entry, f, _e in kw:
            if f in res_f:
                violations.append(f"'{entry}' repeats a word from {label}")
            elif locale == "vi" and strip_marks(f) in res_plain:
                warnings.append(f"'{entry}' matches {label} only without tone marks")
            elif f not in stem_exempt and any(stem_overlap(f, r) for r in res_f):
                warnings.append(f"'{entry}' looks like a form of a word in {label}")
    return violations, warnings


def field_overlap(a_label: str, a_text: str, b_label: str, b_text: str, locale: str) -> list[str]:
    """Words shared by two non-keyword fields (for example the name and the subtitle). Informational."""
    sa, sb = set(tokens(a_text, locale)), set(tokens(b_text, locale))
    return sorted(sa & sb)


# --------------------------------------------------------------------------- hygiene checks

_EMOJI = re.compile("[\U0001F000-\U0001FAFF☀-➿⬀-⯿️‍⃣]")
_MARKDOWN = re.compile(r"(^|\n)\s{0,3}#{1,6}\s|\*\*|__|`|\[[^\]]+\]\([^)]+\)")


def emoji_hits(text: str) -> list[str]:
    return sorted(set(_EMOJI.findall(text)))


def markdown_hits(text: str) -> bool:
    return bool(_MARKDOWN.search(text))


def hygiene_problems(label: str, text: str, multiline: bool = False) -> list[str]:
    out: list[str] = []
    if text != nfc(text):
        out.append(f"{label}: not NFC-normalised (decomposed accents change the character count)")
    if emoji_hits(text):
        out.append(f"{label}: emoji or pictograph {emoji_hits(text)}")
    if "\t" in text or " " in text or "​" in text or "﻿" in text or "­" in text:
        out.append(f"{label}: tab, no-break space, zero-width or soft-hyphen character")
    if "  " in text:
        out.append(f"{label}: double space")
    if multiline:
        for i, line in enumerate(text.split("\n"), 1):
            if line != line.rstrip():
                out.append(f"{label}: trailing space on line {i}")
        if "\n\n\n" in text:
            out.append(f"{label}: more than one blank line in a row")
        if markdown_hits(text):
            out.append(f"{label}: looks like Markdown (the store shows plain text)")
    else:
        if "\n" in text:
            out.append(f"{label}: must be one line")
        if text != text.strip():
            out.append(f"{label}: leading or trailing space")
    return out


# --------------------------------------------------------------------------- claims, marks, marketing words

# Medical or outcome wording that must not appear in visible store text. Stems are matched at the start of a word on
# folded text (Vietnamese keeps its tone marks). The disclaimer line itself is excluded by the callers.
_GLOBAL_CLAIM = ["therap", "terap", "teraap", "diagn", "dijagn", "sympt", "symt", "simpt", "sintom", "simptom",
                 "sumptom", "clinic", "klinis"]
_CLAIM = {
    "en": ["treat", "cure", "curing", "heal", "prevent", "guarantee", "relief", "relieve", "remed", "proven",
           "scientific", "reduce", "improv", "boost", "eliminat", "medicat"],
    "es": ["tratamiento", "tratar", "cura", "sanar", "sanacion", "preven", "aliv", "reduc", "mejora", "garantiz",
           "remedi"],
    "fr": ["traitement", "traiter", "gueri", "soulag", "prevenir", "prevention", "reduit", "reduire", "reduction",
           "ameliore", "garanti", "remede"],
    "de": ["behandl", "heilt", "heilen", "heilung", "heilmittel", "linder", "vorbeug", "verbessert", "verbesserung",
           "reduziert", "verringert", "garantiert"],
    "it": ["trattament", "trattare", "guarig", "allevia", "sollievo", "preven", "riduc", "migliora", "garanz",
           "rimedi"],
    "pt": ["tratament", "tratar", "cura", "sarar", "aliv", "preven", "reduz", "melhora", "garant", "remedi"],
    "nl": ["behandel", "behandeling", "genez", "geneest", "verlicht", "voorkom", "verminder", "verbeter",
           "garandeer", "garantie", "remedie"],
    "sv": ["behandl", "lindr", "forebygg", "minskar", "forbattr", "garanter", "botar"],
    "da": ["behandl", "helbred", "lindr", "forebyg", "reducer", "forbedr", "garanter"],
    "nb": ["behandl", "helbred", "lindr", "forebygg", "redusere", "forbedre", "garanter"],
    "fi": ["hoito", "hoida", "hoitaa", "parant", "parann", "lievit", "ehkais", "vahenta", "takuu"],
    "pl": ["lecz", "uzdrow", "zapobieg", "lagodz", "zmniejsz", "popraw", "gwarant"],
    "cs": ["lecb", "leci", "vylec", "uzdrav", "predchaz", "zmirn", "ulev", "zlepsuj", "zlepsi", "zaruc"],
    "sk": ["liecb", "lieci", "vylie", "uzdrav", "predchad", "zmiern", "ulav", "zlepsuj", "zaruc"],
    "hu": ["kezeles", "gyogy", "megeloz", "enyhit", "enyhul", "csokkent", "javit", "garanc"],
    "ro": ["tratament", "vindec", "prevenire", "amelior", "reduc", "garant"],
    "hr": ["lijec", "tretman", "izlije", "sprjec", "ublaz", "olaks", "smanj", "poboljs", "jamst"],
    "ca": ["tractament", "cura", "preven", "alleuj", "alleuger", "millora", "garant"],
    "tr": ["tedavi", "iyiles", "sifa", "onle", "hafiflet", "azalt", "iyilestir", "garanti"],
    "id": ["obat", "pengobatan", "mengobati", "sembuh", "cegah", "pencegahan", "meredakan", "mengurangi", "menjamin"],
    "ms": ["rawat", "ubat", "sembuh", "cegah", "kurangkan", "jamin"],
    "vi": ["điều trị", "trị liệu", "chữa", "phòng ngừa", "giảm", "đảm bảo", "cải thiện"],
    "et": ["ravi", "leevend", "vahenda", "parand", "garant", "ennetam"],
    "lv": ["arste", "mazin", "uzlabo", "garant", "novers"],
    "lt": ["gydy", "isgyd", "mazint", "gerin", "garantu"],
}


def _claim_regex(locale: str) -> re.Pattern:
    base = locale.split("-")[0]
    stems = _GLOBAL_CLAIM + _CLAIM.get(base, []) + (_CLAIM["en"] if base != "en" else [])
    return re.compile(r"(?<!\w)(?:" + "|".join(re.escape(s) for s in stems) + ")")


def claim_hits(text: str, locale: str) -> list[str]:
    """Words that look like a treatment, cure, prevention, diagnosis or outcome claim."""
    f = fold(text, locale)
    rx = _claim_regex(locale)
    hits = []
    for m in rx.finditer(f):
        end = re.compile(r"[^\W_]*", re.UNICODE).match(f, m.start()).end()
        hits.append(f[m.start():end])
    return sorted(set(hits))


# Other companies' names and marks must not appear anywhere, keywords included (App Review 2.3.7).
THIRD_PARTY = ["speechify", "kindle", "facebook", "instagram", "whatsapp", "twitter", "tiktok", "voice dream",
               "voicedream", "naturalreader", "natural reader", "opendyslexic", "bionic", "audible", "amazon",
               "google", "readwise", "instapaper", "pocket", "libby", "kobo", "goodreads", "lexend", "atkinson"]
# Marketing words Apple rejects in a name or subtitle, and wasted words in keywords.
MARKETING = ["free", "gratis", "gratuit", "gratuito", "gratuita", "gratuite", "grátis", "kostenlos", "ücretsiz",
             "ingyenes", "darmowa", "darmowy", "zdarma", "zadarmo", "besplatno", "besplatna", "bezmaksas",
             "nemokama", "nemokamai", "tasuta", "ilmainen", "gratis", "miễn", "percuma", "best", "beste", "meilleur",
             "mejor", "migliore", "melhor", "najlepszy", "legjobb", "cel mai bun", "en iyi", "terbaik", "tốt nhất",
             "number one", "#1", "no.1", "nr 1", "top"]


def third_party_hits(text: str) -> list[str]:
    f = fold(text, "en")
    return [t for t in THIRD_PARTY if re.search(r"(?<!\w)" + re.escape(fold(t, "en")), f)]


def marketing_hits(text: str, locale: str = "en") -> list[str]:
    f = fold(text, locale)
    hits = []
    for m in MARKETING:
        mf = fold(m, locale)
        if re.search(r"(?<!\w)" + re.escape(mf) + r"(?!\w)", f):
            hits.append(m)
    return hits


# --------------------------------------------------------------------------- description shape

def description_shape(description: str) -> list[str]:
    """Paragraph layout used to compare every locale with English: 'P' plain paragraph, 'S<n>' heading plus n bullets."""
    shape = []
    for block in description.split("\n\n"):
        lines = block.split("\n")
        bullets = sum(1 for ln in lines if ln.startswith("• "))
        shape.append(f"S{bullets}" if bullets else "P")
    return shape


def split_name(template_name: str) -> tuple[str, bool]:
    """Return (text after the brand token, ok) for a name template such as '{{BRAND}}: Reading Aid'."""
    if template_name.count(BRAND_TOKEN) != 1 or not template_name.startswith(BRAND_TOKEN):
        return "", False
    rest = template_name[len(BRAND_TOKEN):]
    return rest, (rest.startswith(": ") or rest.startswith(" : "))


def brand_budget(template_name: str) -> int:
    """Longest brand (in characters) that still fits the 30 character name limit with this template."""
    return LIMITS["name"] - (len(template_name) - len(BRAND_TOKEN))
