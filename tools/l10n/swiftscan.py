"""A small Swift lexer plus context finder, enough to locate SwiftUI localised string literals.

Not a Swift parser. It tokenises (comments dropped, string literals parsed with interpolation), and for a
string literal walks backwards over brackets to find the call it is an argument of.
"""
import re
from dataclasses import dataclass, field

ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", "\\": "\\", '"': '"', "'": "'"}


@dataclass
class Tok:
    kind: str          # 'id' 'num' 'p' (punctuation) 'str'
    val: str
    line: int
    parts: list = field(default_factory=list)   # for 'str': [('t', text) | ('i', expr_source)]
    multiline: bool = False


class LexError(Exception):
    pass


def _parse_string(src, i, hashes=0):
    """src[i] is the opening quote. Returns (parts, end_index_after_closing, multiline)."""
    delim = '"""' if src.startswith('"""', i) else '"'
    close = delim + "#" * hashes
    esc = "\\" + "#" * hashes
    i += len(delim)
    parts, buf = [], []
    multiline = delim == '"""'
    while True:
        if i >= len(src):
            raise LexError("unterminated string")
        if src.startswith(close, i):
            i += len(close)
            break
        if src.startswith(esc, i):
            j = i + len(esc)
            c = src[j] if j < len(src) else ""
            if c == "(":
                depth, k = 1, j + 1
                while depth:
                    if k >= len(src):
                        raise LexError("unterminated interpolation")
                    ch = src[k]
                    if ch == '"':
                        _, k, _ = _parse_string(src, k, 0)
                        continue
                    if ch == "(":
                        depth += 1
                    elif ch == ")":
                        depth -= 1
                    k += 1
                if buf:
                    parts.append(("t", "".join(buf)))
                    buf = []
                parts.append(("i", src[j + 1:k - 1]))
                i = k
                continue
            if c == "u" and src.startswith("{", j + 1):
                end = src.index("}", j)
                buf.append(chr(int(src[j + 2:end], 16)))
                i = end + 1
                continue
            if c == "\n":            # line continuation in multi-line strings
                i = j + 1
                continue
            buf.append(ESCAPES.get(c, c))
            i = j + 1
            continue
        if delim == '"' and src[i] == "\n":
            raise LexError("newline in single-line string")
        buf.append(src[i])
        i += 1
    if buf:
        parts.append(("t", "".join(buf)))
    if multiline:
        parts = _dedent_multiline(parts)
    return parts, i, multiline


def _dedent_multiline(parts):
    """Drop the first newline, the last newline plus its indent, and the common indent (approximate)."""
    if parts and parts[0][0] == "t":
        parts[0] = ("t", parts[0][1].lstrip("\n"))
    if parts and parts[-1][0] == "t":
        txt = parts[-1][1]
        m = re.search(r"\n([ \t]*)$", txt)
        indent = m.group(1) if m else ""
        if m:
            parts[-1] = ("t", txt[:m.start()])
        out = []
        for kind, v in parts:
            out.append((kind, v.replace("\n" + indent, "\n")) if kind == "t" else (kind, v))
        if out and out[0][0] == "t":
            out[0] = ("t", out[0][1][len(indent):] if out[0][1].startswith(indent) else out[0][1])
        return [p for p in out if p[1] != ""]
    return parts


ID_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
NUM_RE = re.compile(r"\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?|0x[0-9A-Fa-f_]+")


def lex(src):
    toks, i, n, line = [], 0, len(src), 1
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
        elif c.isspace():
            i += 1
        elif src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
        elif src.startswith("/*", i):
            depth, j = 1, i + 2
            while depth and j < n:
                if src.startswith("/*", j):
                    depth += 1
                    j += 2
                elif src.startswith("*/", j):
                    depth -= 1
                    j += 2
                else:
                    j += 1
            line += src.count("\n", i, j)
            i = j
        elif c == '"' or (c == "#" and re.match(r"#+\"", src[i:i + 10])):
            hashes = 0
            while src[i] == "#":
                hashes += 1
                i += 1
            parts, j, multi = _parse_string(src, i, hashes)
            toks.append(Tok("str", "", line, parts, multi))
            line += src.count("\n", i, j)
            i = j
        elif c.isalpha() or c == "_":
            m = ID_RE.match(src, i)
            toks.append(Tok("id", m.group(), line))
            i = m.end()
        elif c.isdigit():
            m = NUM_RE.match(src, i)
            toks.append(Tok("num", m.group(), line))
            i = m.end()
        elif c == "`":
            j = src.index("`", i + 1)
            toks.append(Tok("id", src[i + 1:j], line))
            i = j + 1
        else:
            toks.append(Tok("p", c, line))
            i += 1
    return toks


OPEN, CLOSE = "([{", ")]}"


def context(toks, i):
    """Describe where string token i sits.

    Returns dict: callee, is_method, arg_index, label, first_in_arg, ternary, call_open (token index or None),
    decl_header (tokens before an enclosing '{' when the literal is not inside parentheses).
    """
    stack = []
    commas = 0
    ternary = False
    j = i - 1
    open_idx = None
    while j >= 0:
        t = toks[j]
        if t.kind == "p":
            v = t.val
            if v in CLOSE:
                stack.append(v)
            elif v in OPEN:
                if not stack:
                    open_idx = j
                    break
                stack.pop()
            elif not stack:
                if v == ",":
                    commas += 1
                elif v == ";":
                    break
                elif v == "?" and commas == 0:
                    ternary = True
        j -= 1
    ctx = dict(callee=None, is_method=False, arg_index=None, label=None, first_in_arg=False,
               ternary=ternary, call_open=None, brace_open=None, line=toks[i].line)
    if open_idx is None:
        return ctx
    opener = toks[open_idx]
    if opener.val == "{":
        ctx["brace_open"] = open_idx
        return ctx
    ctx["call_open"] = open_idx
    if opener.val == "(" and open_idx > 0 and toks[open_idx - 1].kind == "id":
        ctx["callee"] = toks[open_idx - 1].val
        ctx["is_method"] = open_idx > 1 and toks[open_idx - 2].val == "."
    ctx["arg_index"] = commas
    # segment of this argument = tokens after the open paren / last comma at this level
    k, st = i - 1, []
    seg = []
    while k > open_idx:
        t = toks[k]
        if t.kind == "p" and t.val in CLOSE:
            st.append(t.val)
        elif t.kind == "p" and t.val in OPEN:
            st.pop()
        elif not st and t.kind == "p" and t.val == ",":
            break
        seg.append(t)
        k -= 1
    seg.reverse()
    if not ternary:
        if not seg:
            ctx["first_in_arg"] = True
        elif len(seg) == 2 and seg[0].kind == "id" and seg[1].val == ":":
            ctx["first_in_arg"] = True
            ctx["label"] = seg[0].val
    return ctx


def decl_header(toks, brace_idx, span=14):
    """Token values just before an opening brace (for `var x: LocalizedStringKey {` / `-> LocalizedStringKey {`)."""
    out = []
    k = brace_idx - 1
    while k >= 0 and len(out) < span:
        t = toks[k]
        if t.kind == "p" and t.val in "{};":
            break
        out.append(t.val if t.kind != "str" else '"')
        k -= 1
    out.reverse()
    return out


def statement_head(toks, i, span=40):
    """Tokens from the start of the statement (previous ; { } or declaration keyword) up to token i."""
    out = []
    k = i - 1
    depth = 0
    while k >= 0 and len(out) < span:
        t = toks[k]
        if t.kind == "p" and t.val in ")]":
            depth += 1
        elif t.kind == "p" and t.val in "([":
            if depth == 0:
                break
            depth -= 1
        elif depth == 0 and t.kind == "p" and t.val in "{};":
            break
        out.append(t.val if t.kind != "str" else '"')
        if depth == 0 and t.kind == "id" and t.val in ("let", "var", "return", "case"):
            break
        k -= 1
    out.reverse()
    return out
