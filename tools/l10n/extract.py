#!/usr/bin/env python3
"""Extract the app's English UI strings into tools/l10n/source.json.

  python3 tools/l10n/extract.py            write source.json (fails if an interpolation type is unresolved)
  python3 tools/l10n/extract.py --check    compare code with source.json, exit 1 on any difference
  python3 tools/l10n/extract.py --violations   print the report-only list of code violations

What counts as a localised literal: Text, Button, Label, Toggle, Section, Picker, TextField, ... (first argument),
.accessibilityLabel / Hint / Value / Action(named:), .help, .navigationTitle, String(localized:),
LocalizedStringKey(...), parameters declared as LocalizedStringKey, with a label or without, also of an init. Text(verbatim:) is skipped.
Explicit keys (theme.<id>.name ...) come from App/Localized.swift and Packages/DRCore.
Interpolations follow SwiftUI: Int -> %lld, Double -> %lf, String and others -> %@, a literal % -> %%.
Types are resolved from declarations; anything unresolved must be listed in tools/l10n/overrides.json.
"""
import argparse
import json
import pathlib
import re
import sys
from collections import defaultdict

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import locales as L  # noqa: E402
import swiftscan as ss  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
APP_DIR = ROOT / "DyslexiaRead"
CORE_DIR = ROOT / "Packages/DRCore/Sources/DRCore"
SOURCE_JSON = ROOT / "tools/l10n/source.json"
OVERRIDES_JSON = ROOT / "tools/l10n/overrides.json"

TITLE_CALLEES = {"Text", "Button", "Label", "Toggle", "Section", "Picker", "Stepper", "Slider", "Menu",
                 "NavigationLink", "Link", "TextField", "SecureField", "LabeledContent", "DisclosureGroup",
                 "GroupBox", "ProgressView", "ShareLink", "Gauge"}
MODIFIERS = {"accessibilityLabel", "accessibilityHint", "accessibilityValue", "accessibilityAction", "help",
             "navigationTitle", "navigationSubtitle", "confirmationDialog", "alert", "badge", "searchable"}
MODIFIER_LABELS = {None, "named", "prompt", "title", "titleKey"}
ROLE_TEXT = {
    "Text": "Text", "Button": "Button title", "Label": "Label", "Toggle": "Toggle title", "Section": "Section title",
    "Picker": "Picker title", "Stepper": "Stepper title", "Slider": "Slider title", "Menu": "Menu title",
    "TextField": "Text field placeholder", "accessibilityLabel": "VoiceOver label",
    "accessibilityHint": "VoiceOver hint", "accessibilityValue": "VoiceOver value",
    "accessibilityAction": "VoiceOver custom action name", "help": "Tooltip", "navigationTitle": "Title",
    "String(localized:)": "Message built in code and shown in the UI",
}
EXPLICIT_KEY_RE = re.compile(r"^[a-z]+(\.[A-Za-z0-9]+)+$")

INT_TYPES = {"Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64"}
DOUBLE_TYPES = {"Double", "CGFloat", "TimeInterval"}
COUNT_NOUNS = {"words": "word", "word": "word", "minutes": "minute", "passages": "passage",
               "characters": "character", "lines": "line", "pages": "page", "percent": "percent",
               "items": "item", "texts": "text", "rounds": "round", "times": "time", "hours": "hour",
               "books": "book", "points": "point", "pictures": "picture"}
ADJECTIVES = {"short", "more", "new", "total", "different"}


def count_noun_span(key):
    """Span of the counted noun after the first %lld, or (-1, -1) for a bare percent, or None if not plural."""
    i = key.find("%lld")
    if i < 0:
        return None
    rest = key[i + 4:]
    if rest.startswith("%%"):
        return (-1, -1)
    m = re.match(r" ([A-Za-z]+)(?: ([A-Za-z]+))?", rest)
    if not m:
        return None
    w1, w2 = m.group(1).lower(), (m.group(2) or "").lower()
    if w1 in COUNT_NOUNS:
        return (i + 4 + m.start(1), i + 4 + m.end(1))
    if w1 in ADJECTIVES and w2 in COUNT_NOUNS:
        return (i + 4 + m.start(2), i + 4 + m.end(2))
    return None


def load_overrides(path=OVERRIDES_JSON):
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return {}


# --------------------------------------------------------------------------------------------- type index
class TypeIndex:
    """Declared types by name, gathered from tokens of every Swift file we can see."""

    def __init__(self):
        self.types = defaultdict(set)
        self.alias = {}
        self.loc_labels = set()
        self.loc_positional = defaultdict(set)

    @staticmethod
    def _type_name(toks):
        """`A.B?` -> 'B'. Stops at the first token that does not continue a dotted name."""
        name, want_id = "", True
        for t in toks:
            if want_id and t.kind == "id":
                name = t.val
                want_id = False
            elif not want_id and t.kind == "p" and t.val == ".":
                want_id = True
            else:
                break
        return name

    @staticmethod
    def _scopes(toks):
        scope, stack, depth, pending = [], [], 0, None
        for i, t in enumerate(toks):
            if t.kind == "id" and t.val in ("enum", "struct", "class", "extension", "actor") \
                    and i + 1 < len(toks) and toks[i + 1].kind == "id":
                pending = toks[i + 1].val
            if t.kind == "p" and t.val == "{":
                depth += 1
                if pending:
                    stack.append((pending, depth))
                    pending = None
            elif t.kind == "p" and t.val == "}":
                if stack and stack[-1][1] == depth:
                    stack.pop()
                depth -= 1
            scope.append(stack[-1][0] if stack else None)
        return scope

    def add_tokens(self, toks):
        n = len(toks)
        scope = self._scopes(toks)
        for i, t in enumerate(toks):
            if t.kind != "id":
                continue
            if t.val in ("let", "var") and i + 2 < n and toks[i + 1].kind == "id":
                name = toks[i + 1].val
                qual = f"{scope[i]}.{name}" if scope[i] else None
                if toks[i + 2].val == ":":
                    ty = self._type_name(toks[i + 3:i + 8])
                    if ty:
                        self.types[name].add(ty)
                        if qual:
                            self.types[qual].add(ty)
                    if ty == "LocalizedStringKey":
                        j = i + 3
                        while j < n and toks[j].val in ("LocalizedStringKey", "?"):
                            j += 1
                        if j < n and toks[j].val not in ("=", "{"):
                            self.loc_labels.add(name)
                elif toks[i + 2].val == "=" and i + 3 < n:
                    f = toks[i + 3]
                    inferred = None
                    if f.kind == "num":
                        inferred = "Double" if "." in f.val else "Int"
                    elif f.kind == "str":
                        inferred = "String"
                    elif f.kind == "id" and i + 4 < n and toks[i + 4].val == "(":
                        inferred = f.val
                    if inferred:
                        self.types[name].add(inferred)
                        if qual:
                            self.types[qual].add(inferred)
                    elif f.kind == "id":
                        self.alias[name] = f.val
            elif t.val in ("func", "init") and i + 1 < n:
                self._add_func(toks, i, scope[i])

    def _add_func(self, toks, i, owner=None):
        n = len(toks)
        name = toks[i + 1].val if toks[i].val == "func" else "init"
        j = i + 2 if toks[i].val == "func" else i + 1
        while j < n and toks[j].val != "(":
            if toks[j].val in "{};":
                return
            j += 1
        depth, k, params, cur = 1, j + 1, [], []
        while k < n and depth:
            v = toks[k]
            if v.kind == "p" and v.val in "([":
                depth += 1
            elif v.kind == "p" and v.val in ")]":
                depth -= 1
                if depth == 0:
                    break
            if depth == 1 and v.kind == "p" and v.val == ",":
                params.append(cur)
                cur = []
            else:
                cur.append(v)
            k += 1
        if cur:
            params.append(cur)
        for pos, p in enumerate(params):
            vals = [x.val for x in p]
            if ":" not in vals:
                continue
            c = vals.index(":")
            names = [x for x in p[:c] if x.kind == "id"]
            if not names:
                continue
            ty = self._type_name(p[c + 1:c + 6])
            label = None if names[0].val == "_" else names[0].val
            internal = names[-1].val
            if ty:
                self.types[internal].add(ty)
            if ty == "LocalizedStringKey":
                if label:
                    self.loc_labels.add(label)
                elif name != "init":
                    self.loc_positional[name].add(pos)
                elif owner:
                    self.loc_positional[owner].add(pos)     # `init(_ title: LocalizedStringKey)`: Owner("literal")
        if toks[i].val == "func":
            m = k + 1
            if m + 2 < n and toks[m].val == "-" and toks[m + 1].val == ">":
                ty = self._type_name(toks[m + 2:m + 6])
                if ty:
                    self.types[name].add(ty)

    def resolve(self, expr, overrides=None):
        """Return a format specifier or None when the type cannot be determined."""
        e = expr.strip()
        if overrides and e in overrides:
            return overrides[e]
        if "," in self._top_level(e):
            m = re.search(r",\s*specifier:\s*\"([^\"]+)\"", e)
            if m:
                return m.group(1)
            if re.search(r",\s*format:", e):
                # SwiftUI appendInterpolation(_:format:) formats to a String: the catalog key gets %@
                return "%@"
            e = e.split(",")[0].strip()
            if overrides and e in overrides:
                return overrides[e]
        m = re.match(r"^(Int|Int64|Int32|UInt|Double|CGFloat|Float|String)\(", e)
        if m:
            return self._spec(m.group(1))
        if e.endswith(".count") or re.search(r"\.(count|rounded\(\))$", e) and e.endswith(".count"):
            return "%lld"
        if re.fullmatch(r"\d+", e):
            return "%lld"
        if re.fullmatch(r"\d+\.\d+", e):
            return "%lf"
        last = self._last_ident(e)
        if not last:
            return None
        m = re.fullmatch(r"([A-Z][A-Za-z0-9_]*)\.([a-z][A-Za-z0-9_]*)", e)
        if m:
            specs = {self._spec(t) for t in self.types.get(e, ())}
            if len(specs) == 1:
                return next(iter(specs))
        # receiver.member where the receiver's declared type is known: look for Type.member
        m = re.fullmatch(r"(?:.*\.)?([A-Za-z_][A-Za-z0-9_]*)[!?]?\.([A-Za-z_][A-Za-z0-9_]*)", e)
        if m:
            specs = set()
            for rt in self.types.get(m.group(1), ()):
                specs |= {self._spec(t) for t in self.types.get(f"{rt}.{m.group(2)}", ())}
            if len(specs) == 1:
                return next(iter(specs))
        return self._by_name(last, set())

    @staticmethod
    def _top_level(e):
        depth, out = 0, []
        for ch in e:
            if ch in "([":
                depth += 1
            elif ch in ")]":
                depth -= 1
            elif depth == 0:
                out.append(ch)
        return "".join(out)

    @staticmethod
    def _last_ident(e):
        e = re.sub(r"\([^()]*\)$", "", e.strip())
        e = e.rstrip("!?")
        m = re.search(r"([A-Za-z_][A-Za-z0-9_]*)$", e)
        return m.group(1) if m else None

    def _by_name(self, name, seen):
        if name in seen:
            return None
        seen.add(name)
        specs = {self._spec(t) for t in self.types.get(name, ())}
        if len(specs) == 1:
            return next(iter(specs))
        if not specs and name in self.alias:
            return self._by_name(self.alias[name], seen)
        return None

    @staticmethod
    def _spec(t):
        if t in INT_TYPES:
            return "%lld"
        if t in DOUBLE_TYPES:
            return "%lf"
        if t == "Float":
            return "%f"
        return "%@"


# --------------------------------------------------------------------------------------------- classify
def classify(toks, i, ctx, idx):
    """Return (role, flags) if string token i is a localised literal, else None."""
    callee, label, first = ctx["callee"], ctx["label"], ctx["first_in_arg"]
    ternary = ctx["ternary"]
    if callee == "Text" and not ctx["is_method"] and ctx["arg_index"] == 0:
        if label == "verbatim":
            return None
        if first or ternary:
            return "Text", {"ternary": ternary}
        return None
    if callee in TITLE_CALLEES and not ctx["is_method"] and ctx["arg_index"] == 0 and first and label is None:
        return callee, {}
    if ctx["is_method"] and callee in MODIFIERS and ctx["arg_index"] == 0 and (first or ternary) \
            and (label in MODIFIER_LABELS):
        return callee, {"ternary": ternary}
    if callee == "String" and label == "localized":
        return "String(localized:)", {}
    if callee in ("LocalizedStringKey", "LocalizedStringResource") and ctx["arg_index"] == 0:
        return "LocalizedStringKey", {}
    if label and label in idx.loc_labels and (first or ternary):
        return "LocalizedStringKey", {"ternary": ternary}
    if callee and ctx["arg_index"] in idx.loc_positional.get(callee, ()) and (first or ternary) and label is None:
        return "LocalizedStringKey", {"ternary": ternary}
    if _in_localized_array_literal(toks, ctx) and (first or ternary) and label is None:
        return "LocalizedStringKey", {"ternary": ternary}
    if ctx["call_open"] is None or ctx["brace_open"] is not None:
        if _is_comparison_operand(toks, i):
            return None
        head = ss.statement_head(toks, i)
        if "LocalizedStringKey" in head and "=" in head and head.index("LocalizedStringKey") < head.index("="):
            return "LocalizedStringKey", {"ternary": ternary}
        if ctx["brace_open"] is not None and "LocalizedStringKey" in ss.decl_header(toks, ctx["brace_open"]):
            return "LocalizedStringKey", {"ternary": ternary}
    return None


def _in_localized_array_literal(toks, ctx):
    """True when the literal is a top-level element of `let x: [LocalizedStringKey] = [ ... ]`.

    Xcode extracts these (the element type makes each literal a LocalizedStringKey); without this rule
    a list such as PlusView's feature lists would stay English in every locale.
    """
    open_idx = ctx["call_open"]
    if open_idx is None or toks[open_idx].val != "[" or open_idx == 0 or toks[open_idx - 1].val != "=":
        return False
    vals = ss.decl_header(toks, open_idx - 1, span=12)
    for a in range(len(vals) - 2):
        if vals[a] == "[" and vals[a + 1] == "LocalizedStringKey" and vals[a + 2] == "]":
            return True
    return False


def _is_comparison_operand(toks, i):
    """True for `x == "lit"` / `"lit" != x`: a literal being compared, not displayed."""
    prev = toks[i - 2:i]
    nxt = toks[i + 1:i + 3]
    if len(prev) == 2 and prev[1].val == "=" and prev[0].val in ("=", "!"):
        return True
    return len(nxt) == 2 and nxt[1].val == "=" and nxt[0].val in ("=", "!")


def build_key(parts, idx, overrides, where):
    """Return (key, placeholders, unresolved) for a parsed literal."""
    key, phs, unresolved = [], [], []
    interp = overrides.get("interpolations", {})
    for kind, v in parts:
        if kind == "t":
            key.append(v.replace("%", "%%"))
        else:
            spec = idx.resolve(v, interp)
            if spec is None:
                unresolved.append((v, where))
                spec = "%@"
            key.append(spec)
            phs.append({"spec": spec, "expr": v.strip()})
    return "".join(key), phs, unresolved


def swift_files(root):
    return sorted(p for p in root.rglob("*.swift") if ".build" not in p.parts)


def lex_all(app_dir=APP_DIR, core_dir=CORE_DIR):
    out = {}
    for base in (app_dir, core_dir):
        if base.exists():
            for p in swift_files(base):
                out[p] = ss.lex(p.read_text(encoding="utf-8"))
    return out


def scan(app_dir=APP_DIR, core_dir=CORE_DIR, root=ROOT, overrides=None):
    """Scan every Swift file under app_dir. Returns (entries, explicit_refs, patterns, unresolved, idx, warnings)."""
    overrides = overrides if overrides is not None else load_overrides()
    all_toks = lex_all(app_dir, core_dir)
    idx = TypeIndex()
    for toks in all_toks.values():
        idx.add_tokens(toks)
    entries, refs, patterns, unresolved, fallbacks = [], [], [], [], {}
    for path, toks in all_toks.items():
        if app_dir not in path.parents:
            continue
        rel = str(path.relative_to(root))
        for i, t in enumerate(toks):
            if t.kind == "str" and len(t.parts) == 1 and t.parts[0][0] == "t" \
                    and EXPLICIT_KEY_RE.match(t.parts[0][1]):
                nxt = toks[i + 1:i + 5]
                if len(nxt) == 4 and nxt[1].val == "fallback" and nxt[3].kind == "str":
                    fallbacks[t.parts[0][1]] = "".join(v for _, v in nxt[3].parts)
                    refs.append(t.parts[0][1])
            if t.kind != "str":
                continue
            ctx = ss.context(toks, i)
            cls = classify(toks, i, ctx, idx)
            if not cls:
                continue
            role, flags = cls
            if role == "Text" and ctx["call_open"] is not None:
                parent = ss.context(toks, ctx["call_open"] - 1)
                if parent["is_method"] and parent["callee"] in MODIFIERS:
                    role = parent["callee"]
            parts = t.parts
            texts = [v for k, v in parts if k == "t"]
            static = all(k == "t" for k, _ in parts)
            if static and len(texts) == 1 and EXPLICIT_KEY_RE.match(texts[0]):
                refs.append(texts[0])
                nxt = toks[i + 1:i + 5]
                if len(nxt) == 4 and nxt[1].val == "fallback" and nxt[3].kind == "str":
                    fallbacks[texts[0]] = "".join(v for _, v in nxt[3].parts)
                continue
            if not static and parts and parts[0][0] == "t" and EXPLICIT_KEY_RE.match(parts[0][1].rstrip(".") + ".x") \
                    and re.fullmatch(r"[a-z]+\.", parts[0][1]):
                patterns.append((parts[0][1][:-1], "".join(v for k, v in parts[1:] if k == "t").lstrip(".")))
                continue
            key, phs, un = build_key(parts, idx, overrides, f"{rel}:{t.line}")
            unresolved += un
            if not any(c.isalpha() for c in re.sub(r"%(?:%|[@a-z]+)", "", key)):
                continue
            entries.append(dict(key=key, placeholders=phs, role=role, file=rel, line=t.line,
                                ternary=flags.get("ternary", False), has_interp=not static))
    return entries, refs, patterns, unresolved, idx, fallbacks


# --------------------------------------------------------------------------------------------- DRCore
def drcore_strings(core_dir=CORE_DIR):
    """English text DRCore provides: themes, presets, ruler modes, calibration caveat."""
    out = {}
    files = {}

    def add(key, text, rel):
        out[key] = text
        files[key] = rel

    for fname, prefix in (("Theme.swift", "theme"), ("ReaderSettings.swift", "preset")):
        p = core_dir / fname
        if not p.exists():
            continue
        toks = ss.lex(p.read_text(encoding="utf-8"))
        for i, t in enumerate(toks):
            if t.kind == "id" and t.val == "id" and toks[i + 1].val == ":" and toks[i + 2].kind == "str":
                j = i + 3
                seq = []
                while j < len(toks) and len(seq) < 2 and j < i + 30:
                    if toks[j].kind == "id" and toks[j].val in ("name", "blurb") and toks[j + 1].val == ":" \
                            and toks[j + 2].kind == "str":
                        seq.append((toks[j].val, "".join(v for _, v in toks[j + 2].parts)))
                    j += 1
                d = dict(seq)
                if "name" in d and "blurb" in d:
                    ident = "".join(v for _, v in toks[i + 2].parts)
                    add(f"{prefix}.{ident}.name", d["name"], f"Packages/DRCore/Sources/DRCore/{fname}")
                    add(f"{prefix}.{ident}.blurb", d["blurb"], f"Packages/DRCore/Sources/DRCore/{fname}")
    p = core_dir / "RulerMode.swift"
    if p.exists():
        toks = ss.lex(p.read_text(encoding="utf-8"))
        cur = None
        for i, t in enumerate(toks):
            if t.kind == "id" and t.val == "var" and toks[i + 1].val in ("label", "blurb"):
                cur = toks[i + 1].val
            elif cur and t.val == "case" and toks[i + 1].val == "." and toks[i + 3].val == ":" \
                    and toks[i + 4].val == "return" and toks[i + 5].kind == "str":
                add(f"ruler.{toks[i + 2].val}.{cur}", "".join(v for _, v in toks[i + 5].parts),
                    "Packages/DRCore/Sources/DRCore/RulerMode.swift")
    p = core_dir / "Calibration.swift"
    if p.exists():
        toks = ss.lex(p.read_text(encoding="utf-8"))
        for i, t in enumerate(toks):
            if t.kind == "id" and t.val == "caveat" and toks[i + 1].val == "=" and toks[i + 2].kind == "str":
                add("calibration.caveat", "".join(v for _, v in toks[i + 2].parts),
                    "Packages/DRCore/Sources/DRCore/Calibration.swift")
    return out, files


PATTERN_SUFFIXES = {"theme": {"name", "blurb"}, "preset": {"name", "blurb"}, "ruler": {"label", "blurb"}}


# --------------------------------------------------------------------------------------------- plural
def plural_en(key, overrides):
    """Return (is_plural, en_forms_or_None). en forms are {'one','other'}."""
    if key in overrides.get("not_plural", []):
        return False, None
    forced = key in overrides.get("plural", [])
    span = count_noun_span(key)
    if span is None and not forced:
        return False, None
    forms = overrides.get("plural_en", {}).get(key)
    if forms:
        return True, forms
    one = key
    if span and span[0] >= 0:
        s, e = span
        one = key[:s] + COUNT_NOUNS[key[s:e].lower()] + key[e:]
    if len(L.PH.findall(key.replace("%%", ""))) > 1:
        # several arguments: every plural form uses positional specifiers so each language can reorder
        return True, {"one": L.positionalize(one), "other": L.positionalize(key)}
    return True, {"one": one, "other": key}


# --------------------------------------------------------------------------------------------- build
def build_source(app_dir=APP_DIR, core_dir=CORE_DIR, root=ROOT, overrides=None):
    overrides = overrides if overrides is not None else load_overrides()
    entries, refs, patterns, unresolved, idx, fallbacks = scan(app_dir, core_dir, root, overrides)
    core, core_files = drcore_strings(core_dir)
    problems = []
    source = {}

    by_key = defaultdict(list)
    for e in entries:
        by_key[e["key"]].append(e)
    for key, es in by_key.items():
        files = sorted({e["file"] for e in es})
        roles = sorted({ROLE_TEXT.get(e["role"], e["role"]) for e in es})
        phs = []
        for e in es:
            for k, ph in enumerate(e["placeholders"]):
                if k >= len(phs):
                    phs.append({"spec": ph["spec"], "exprs": []})
                if ph["expr"] not in phs[k]["exprs"]:
                    phs[k]["exprs"].append(ph["expr"])
        is_plural, forms = plural_en(key, overrides)
        comment = "; ".join(roles)
        screens = sorted({pathlib.Path(f).stem for f in files})
        comment += " (" + ", ".join(screens) + ")"
        if phs:
            comment += ". Placeholders in order: " + ", ".join(f"{p['spec']} = {'/'.join(p['exprs'])}" for p in phs)
        if is_plural:
            comment += ". Plural variations follow the first %lld"
        if any(e["ternary"] for e in es):
            comment += ". Chosen by a conditional in code"
        comment = overrides.get("comments", {}).get(key, comment)
        source[key] = {"en": forms if is_plural else key, "comment": comment,
                       "placeholders": [p["spec"] for p in phs], "plural": is_plural, "files": files,
                       "explicit": False}

    explicit_en = dict(core)
    explicit_en.update(fallbacks)
    explicit_en.update(overrides.get("explicit_en", {}))
    explicit_keys = set(core)
    for r in refs:
        explicit_keys.add(r)
    for prefix, suffix in patterns:
        if prefix not in PATTERN_SUFFIXES or suffix not in PATTERN_SUFFIXES[prefix]:
            problems.append(f"dynamic key pattern '{prefix}.<id>.{suffix}' in code has no extractor")
    for k in sorted(explicit_keys):
        if k not in explicit_en:
            problems.append(f"explicit key '{k}' has no English source (DRCore or fallback literal or overrides.explicit_en)")
            continue
        text = explicit_en[k]
        src_files = [core_files[k]] if k in core_files else []
        src_files.append("DyslexiaRead/App/Localized.swift")
        is_plural, forms = plural_en(k, overrides)
        comment = overrides.get("comments", {}).get(k) or default_explicit_comment(k)
        source[k] = {"en": forms if is_plural else text, "comment": comment, "placeholders": [],
                     "plural": is_plural, "files": sorted(set(src_files)), "explicit": True}
    for expr, where in unresolved:
        problems.append(f"{where}: cannot resolve type of interpolation \\({expr}); add it to overrides.json "
                        f"\"interpolations\" (e.g. \"{expr}\": \"%lld\")")
    # Placeholders with positional ambiguity are fine; lone literal % check
    return dict(sorted(source.items())), problems


def default_explicit_comment(k):
    parts = k.split(".")
    if parts[0] == "theme":
        return "Name of a page color theme" if parts[-1] == "name" else "One-line description of a page color theme (shown under its name)"
    if parts[0] == "preset":
        return "Name of a one-tap starting preset" if parts[-1] == "name" else "One-line description of a starting preset"
    if parts[0] == "ruler":
        return "Short name of a reading guide mode" if parts[-1] == "label" else "One-line description of a reading guide mode"
    if k == "calibration.caveat":
        return "Honest caveat under the font test results. Keep it plain and do not promise accuracy"
    if k == "calibration.englishNote":
        return "Shown when the device language has no calibration passages, so the passages stay in English"
    return "Text looked up by explicit key"


def dumps(source):
    return json.dumps(source, ensure_ascii=False, indent=2, sort_keys=False) + "\n"


def check(source_path=SOURCE_JSON, **kw):
    """Return list of error strings. Empty list = in sync."""
    fresh, problems = build_source(**kw)
    errors = list(problems)
    if not source_path.exists():
        return errors + [f"{source_path} does not exist; run extract.py"]
    saved = json.loads(source_path.read_text(encoding="utf-8"))
    for k in sorted(set(fresh) - set(saved)):
        errors.append(f"in code but missing from source.json: {k!r}  ({', '.join(fresh[k]['files'])})")
    for k in sorted(set(saved) - set(fresh)):
        errors.append(f"in source.json but not in code: {k!r}")
    for k in sorted(set(fresh) & set(saved)):
        a, b = fresh[k], saved[k]
        for field in ("en", "placeholders", "plural"):
            if a[field] != b.get(field):
                errors.append(f"{k!r}: {field} differs between code ({a[field]!r}) and source.json ({b.get(field)!r})")
    return errors


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true", help="compare code with source.json; exit 1 on differences")
    ap.add_argument("--violations", action="store_true", help="print report-only list of code violations")
    ap.add_argument("--stats", action="store_true", help="print key counts")
    a = ap.parse_args(argv)
    if a.violations:
        import violations
        return violations.main([])
    if a.check:
        errors = check()
        for e in errors:
            print("ERROR:", e)
        fresh, _ = build_source()
        print(f"{len(fresh)} keys in code, {len(errors)} problems")
        return 1 if errors else 0
    source, problems = build_source()
    for p in problems:
        print("ERROR:", p)
    if problems:
        return 1
    SOURCE_JSON.write_text(dumps(source), encoding="utf-8")
    plural = sum(1 for v in source.values() if v["plural"])
    explicit = sum(1 for v in source.values() if v["explicit"])
    print(f"wrote {SOURCE_JSON.relative_to(ROOT)}: {len(source)} keys, {plural} plural, {explicit} explicit")
    return 0


if __name__ == "__main__":
    sys.exit(main())
