#!/usr/bin/env python3
"""Report-only list of localisation rule violations in the Swift sources. Never edits code.

  python3 tools/l10n/violations.py            print the list, exit 0
  python3 tools/l10n/violations.py --strict   exit 1 when any violation is found
  python3 tools/l10n/violations.py --json     machine readable

Categories: concatenation, english-bypass, string-overload (String passed where a key is expected),
manual-plural, format-string, spelling-gb, medical.
"""
import argparse
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import extract as ex  # noqa: E402
import swiftscan as ss  # noqa: E402

ROOT = ex.ROOT

GB_WORDS = re.compile(
    r"\b(colours?|coloured|grey|greys|greyed|favourites?|centres?|behaviours?|organis\w+|recognis\w+|realis\w+|"
    r"customis\w+|personalis\w+|optimis\w+|summaris\w+|analyse[sd]?|catalogues?|programmes?|licences?|"
    r"cancelled|labelled|travell\w+|whilst|learnt|practise[sd]?|enrol|neighbours?|honours?|metres?|litres?|"
    r"defence|ageing|judgement|fulfil|skilful|towards|amongst|spelt|modelling|fibre|theatre)\b", re.I)
# "colour" appears in the raw identifier names of other languages' strings; only English text is scanned.
GB_OK = {"colorado"}
MEDICAL = re.compile(
    r"\b(treat(?! (?:it|them|this|that) as)(?:s|ed|ing|ment|ments)?|therap\w+|cure[sd]?|curing|diagnos\w+|clinical(?:ly)?|medical|medicine|"
    r"medication|patients?|symptoms?|disorders?|heal(?:s|ed|ing)?|relie(?:f|ve|ves|ved)|prevent(?:s|ed|ing)?|"
    r"proven|guarantee[sd]?|eye strain|migraines?|irlen|fix(?:es)? dyslexia)\b", re.I)
MEDICAL_ALLOWED_KEYS = {"A reading-comfort app. Not a medical device."}
SKIP_LABELS = {"systemImage", "forKey", "named", "name", "id", "identifier", "key", "subsystem", "category",
               "format", "pattern", "path", "extension", "label", "symbol", "alternateSymbol", "fallback",
               "withExtension", "resource", "accessibilityIdentifier"}
SKIP_CALLEES = {"print", "debugPrint", "assert", "assertionFailure", "precondition", "preconditionFailure",
                "fatalError", "NSLog", "os_log", "Logger", "Notification", "Name", "URL", "UserDefaults",
                "XCTAssert", "Image", "UIImage", "Color", "Font", "custom", "Data", "NSRegularExpression",
                "Regex", "Locale", "Bundle", "DispatchQueue", "UTType", "CharacterSet", "set", "object",
                "string", "integer", "bool", "double", "removeObject", "register", "contains", "hasPrefix",
                "hasSuffix", "replacingOccurrences", "components", "split", "range", "firstIndex", "append",
                "uppercased", "lowercased", "Text", "NSLocalizedString"}
PROSE = re.compile(r"^[A-Z][A-Za-z’'.,;:!?()\- ]*[A-Za-z.!?)]$")


def english_text(parts):
    return "".join(v if k == "t" else "…" for k, v in parts)


def looks_like_prose(parts):
    s = english_text(parts)
    return len(s) >= 6 and " " in s.strip() and bool(PROSE.match(s.replace("…", "x"))) and len(s.split()) >= 2


def scan_violations(app_dir=ex.APP_DIR, core_dir=ex.CORE_DIR, root=ROOT, source_path=ex.SOURCE_JSON):
    out = []
    all_toks = ex.lex_all(app_dir, core_dir)
    idx = ex.TypeIndex()
    for toks in all_toks.values():
        idx.add_tokens(toks)

    def add(cat, rel, line, msg, text=""):
        out.append({"category": cat, "file": rel, "line": line, "message": msg, "text": text})

    for path, toks in all_toks.items():
        if app_dir not in path.parents:
            continue
        rel = str(path.relative_to(root))
        for i, t in enumerate(toks):
            # String passed where a key is expected: .accessibilityLabel(someString)
            if t.kind == "id" and t.val in ("accessibilityLabel", "accessibilityHint", "accessibilityValue") \
                    and i > 0 and toks[i - 1].val == "." and i + 1 < len(toks) and toks[i + 1].val == "(":
                j, chain = i + 2, []
                while j < len(toks) and (toks[j].kind == "id" or toks[j].val == "."):
                    chain.append(toks[j].val)
                    j += 1
                if chain and j < len(toks) and toks[j].val == ")" and chain[-1] != ".":
                    names = [c for c in chain if c != "."]
                    last = names[-1]
                    local = ex.TypeIndex()
                    local.add_tokens(toks)
                    if local.types.get(last) == {"String"}:
                        add("string-overload", rel, t.line,
                            f".{t.val}({'.'.join(names)}) passes a String: read verbatim, never translated. "
                            "Pass a LocalizedStringKey or Text instead")
            if t.kind != "str":
                continue
            ctx = ss.context(toks, i)
            cls = ex.classify(toks, i, ctx, idx)
            prev_tok = toks[i - 1] if i else None
            next_tok = toks[i + 1] if i + 1 < len(toks) else None
            text = english_text(t.parts)
            has_letters = any(c.isalpha() for c in text)
            # concatenation
            if has_letters and ((prev_tok is not None and prev_tok.val == "+" and i >= 2
                                 and (toks[i - 2].kind in ("str", "id") or toks[i - 2].val == ")"))
                                or (next_tok is not None and next_tok.val == "+")):
                if cls or looks_like_prose(t.parts) or ctx["callee"] in ("Text", "String"):
                    add("concatenation", rel, t.line,
                        "string built by concatenation: use one literal with interpolation", text)
            # manual plural: x == 1 ? "word" : "words"
            # (a symbol name such as "1.circle.fill" is not a word)
            if ctx["ternary"] and has_letters and not cls and not re.fullmatch(r"[a-z0-9]+(\.[a-z0-9]+)+", text):
                k = i - 1
                window = [x.val for x in toks[max(0, i - 8):i]]
                if "?" in window and ("1" in window and ("=" in window or ">" in window)):
                    add("manual-plural", rel, t.line,
                        "plural chosen in code: use an Int interpolation and a plural variation", text)
            # String(format:)
            if ctx["callee"] == "String" and ctx["label"] == "format":
                add("format-string", rel, t.line, "String(format:) with an English literal: use interpolation", text)
            # ternary of literals inside Text(): resolves to String (verbatim) in practice
            if cls and cls[0] == "Text" and ctx["ternary"]:
                add("string-overload", rel, t.line,
                    "Text(cond ? \"a\" : \"b\") may pick the verbatim String overload: use two Text values or "
                    "LocalizedStringKey(...) branches", text)
            # English that bypasses localisation
            verbatim = ctx["callee"] == "Text" and ctx["label"] == "verbatim"
            if (not cls or verbatim) and looks_like_prose(t.parts):
                if ctx["label"] in SKIP_LABELS and not verbatim:
                    continue
                if ctx["callee"] in SKIP_CALLEES and not verbatim:
                    continue
                if ex._is_comparison_operand(toks, i):
                    continue
                add("english-bypass", rel, t.line,
                    "English literal that is not localised"
                    + (" (Text(verbatim:))" if verbatim else f" (inside {ctx['callee'] or 'a statement'})"), text)
    # spelling and medical wording are checked on the extracted English source
    try:
        source = json.loads(source_path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        source, _ = ex.build_source(app_dir, core_dir, root)
    for key, v in source.items():
        texts = v["en"].values() if isinstance(v["en"], dict) else [v["en"]]
        f = v["files"][0] if v["files"] else ""
        for tx in texts:
            for m in GB_WORDS.finditer(tx):
                if m.group(0).lower() not in GB_OK:
                    add("spelling-gb", f, 0, f"en-GB spelling {m.group(0)!r}: this app uses US English", key)
                    break
            if key not in MEDICAL_ALLOWED_KEYS:
                m = MEDICAL.search(tx)
                if m:
                    add("medical", f, 0, f"medical or outcome wording {m.group(0)!r}: keep to reading comfort, "
                        "no treatment, cure, diagnosis or guarantee claims", key)
            break
    out.sort(key=lambda d: (d["category"], d["file"], d["line"], d["text"]))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--strict", action="store_true")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args(argv)
    found = scan_violations()
    if a.json:
        print(json.dumps(found, ensure_ascii=False, indent=2))
    else:
        for d in found:
            loc = f"{d['file']}:{d['line']}" if d["line"] else d["file"]
            print(f"{loc}: [{d['category']}] {d['message']}" + (f"  <{d['text'][:70]}>" if d["text"] else ""))
        cats = {}
        for d in found:
            cats[d["category"]] = cats.get(d["category"], 0) + 1
        print(f"{len(found)} violations (report only): " + ", ".join(f"{k} {v}" for k, v in sorted(cats.items())))
    return 1 if (a.strict and found) else 0


if __name__ == "__main__":
    sys.exit(main())
