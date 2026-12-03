"""Shared locale data for the l10n tools (UI locales, CLDR plural categories, placeholder helpers)."""
import re

LOCALES = "en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt".split()

# CLDR cardinal plural categories used by an integer count, per locale. "other" is always required.
# "required" categories must be supplied; "optional" ones are accepted (Xcode shows them) but fall back to
# "other" at run time when missing. `many` for es/fr/it/pt/ca only applies to 1,000,000 and up; `many` for
# cs/sk/lt only applies to fractions, so a whole-number %lld never reaches it.
PLURALS = {
    "en": (["one", "other"], []),
    "es": (["one", "other"], ["many"]),
    "fr": (["one", "other"], ["many"]),
    "fr-CA": (["one", "other"], ["many"]),
    "de": (["one", "other"], []),
    "it": (["one", "other"], ["many"]),
    "pt-BR": (["one", "other"], ["many"]),
    "pt-PT": (["one", "other"], ["many"]),
    "nl": (["one", "other"], []),
    "sv": (["one", "other"], []),
    "da": (["one", "other"], []),
    "nb": (["one", "other"], []),
    "fi": (["one", "other"], []),
    "pl": (["one", "few", "many", "other"], []),
    "cs": (["one", "few", "other"], ["many"]),
    "sk": (["one", "few", "other"], ["many"]),
    "hu": (["one", "other"], []),
    "ro": (["one", "few", "other"], []),
    "hr": (["one", "few", "other"], []),
    "ca": (["one", "other"], ["many"]),
    "tr": (["one", "other"], []),
    "id": (["other"], []),
    "ms": (["other"], []),
    "vi": (["other"], []),
    "et": (["one", "other"], []),
    "lv": (["zero", "one", "other"], []),
    "lt": (["one", "few", "other"], ["many"]),
}
assert set(PLURALS) == set(LOCALES)
ALL_CATEGORIES = ["zero", "one", "two", "few", "many", "other"]


def required_categories(locale):
    return list(PLURALS[locale][0])


def allowed_categories(locale):
    req, opt = PLURALS[locale]
    return set(req) | set(opt)


# Placeholders: %lld %@ %lf %f %d %ld %u %x %s %c %p, optional positional index (%1$@), optional flags/width/precision.
PH = re.compile(r"%(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?(?:l{0,2}[dDuUxXoO]|l?[fFeEgG]|@|[sScC]|p)")


def norm_placeholder(ph):
    """Compare placeholders by slot type. Positional index is dropped (translators may reorder)."""
    ph = re.sub(r"^%\d+\$", "%", ph)
    body = ph[1:]
    # integer family and double family collapse so %d == %lld, %f == %lf
    if re.fullmatch(r"[-+ 0#]*\d*l{0,2}[dDuU]", body):
        return "%int"
    if re.fullmatch(r"[-+ 0#]*\d*(?:\.\d+)?l?[fFeEgG]", body):
        return "%float"
    return "%" + body


def placeholders(text):
    return sorted(norm_placeholder(m) for m in PH.findall(text.replace("%%", "")))


_ANY_PH = re.compile(r"%%|" + PH.pattern)


def positionalize(text):
    """`%lld of %lld` -> `%1$lld of %2$lld` (existing positional specifiers are left alone)."""
    n = 0

    def sub(m):
        nonlocal n
        tok = m.group(0)
        if tok == "%%":
            return tok
        n += 1
        if re.match(r"%\d+\$", tok):
            return tok
        return f"%{n}$" + tok[1:]
    return _ANY_PH.sub(sub, text)


def all_positional(text):
    """True when every placeholder in text carries a position index."""
    return all(re.match(r"%\d+\$", m) for m in PH.findall(text.replace("%%", "")))
