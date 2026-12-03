import unittest

from helpers import HERE  # noqa: F401
import swiftscan as ss


def strings(src):
    toks = ss.lex(src)
    return [(t, ss.context(toks, i)) for i, t in enumerate(toks) if t.kind == "str"]


class LexTests(unittest.TestCase):
    def test_escapes_and_unicode(self):
        (t, _), = strings(r'Text("Delete \u{201C}\(doc.title)\u{201D}?\n")')
        self.assertEqual(t.parts, [("t", "Delete “"), ("i", "doc.title"), ("t", "”?\n")])

    def test_comments_are_ignored(self):
        got = strings('// Text("no")\n/* Text("nope") */ Text("yes") // "x"')
        self.assertEqual([t.parts for t, _ in got], [[("t", "yes")]])

    def test_nested_interpolation_string(self):
        (t, _), = strings('Text("a \\(f("q)")) b")')
        self.assertEqual(t.parts, [("t", "a "), ("i", 'f("q)")'), ("t", " b")])

    def test_multiline(self):
        src = 'Text("""\n    Line one\n    Line two\n    """)'
        (t, _), = strings(src)
        self.assertEqual(t.parts, [("t", "Line one\nLine two")])


class ContextTests(unittest.TestCase):
    def test_callee_label_and_position(self):
        got = strings('Label("Selected", systemImage: "checkmark")')
        self.assertEqual(got[0][1]["callee"], "Label")
        self.assertTrue(got[0][1]["first_in_arg"])
        self.assertEqual(got[1][1]["label"], "systemImage")
        self.assertEqual(got[1][1]["arg_index"], 1)

    def test_modifier_and_ternary(self):
        got = strings('x.accessibilityLabel(on ? "A" : "B")')
        self.assertTrue(all(c["ternary"] and c["is_method"] for _, c in got))

    def test_trailing_closure_is_not_a_call(self):
        got = strings('Button("Cancel") { foo("x") }')
        self.assertEqual(got[1][1]["callee"], "foo")


if __name__ == "__main__":
    unittest.main()
