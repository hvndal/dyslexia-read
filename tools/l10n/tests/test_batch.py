import unittest

from helpers import HERE  # noqa: F401
import batch as B

SOURCE = {
    "Save": {"en": "Save", "comment": "", "placeholders": [], "plural": False, "files": ["DyslexiaRead/Library/PasteView.swift"]},
    "%lld books": {"en": {"one": "%lld book", "other": "%lld books"}, "comment": "", "placeholders": ["%lld"], "plural": True,
                   "files": ["DyslexiaRead/Library/GalleryView.swift"]},
    "Page %lld of %lld": {"en": "Page %lld of %lld", "comment": "", "placeholders": ["%lld", "%lld"], "plural": False,
                          "files": ["DyslexiaRead/Library/GalleryView.swift"]},
    "Two\nlines": {"en": "Two\nlines", "comment": "", "placeholders": [], "plural": False,
                   "files": ["DyslexiaRead/Library/PasteView.swift"]},
}


class BatchTests(unittest.TestCase):
    def setUp(self):
        self.text, self.order = B.listing(SOURCE, list(SOURCE))

    def test_the_list_is_numbered_by_screen(self):
        self.assertEqual(self.text, "# GalleryView\n1*\t%lld books\n2\tPage %1$lld of %2$lld\n\n# PasteView\n3\tSave\n4\tTwo\\nlines\n")

    def test_a_good_answer_is_taken(self):
        got, problems = B.parse("1.one\t%lld Buch\n1.other\t%lld Bücher\n2\tSeite %1$lld von %2$lld\n3\tSichern\n4\tZwei\\nZeilen\n",
                                SOURCE, self.order, "de")
        self.assertEqual(problems, [])
        self.assertEqual(got["%lld books"], {"one": "%lld Buch", "other": "%lld Bücher"})
        self.assertEqual(got["Two\nlines"], "Zwei\nZeilen")

    def test_every_gap_and_fault_is_named(self):
        _, problems = B.parse("1\t%lld Bücher\n2\tSeite %1$lld\nhello\n", SOURCE, self.order, "de")
        text = "\n".join(problems)
        self.assertIn("1: counts something, needs one, other", text)
        self.assertIn("2: [de]", text)
        self.assertIn("3: missing", text)
        self.assertIn("not a line of the list", text)

    def test_a_language_with_one_form_needs_no_ending(self):
        got, problems = B.parse("1\t%lld buku\n2\tHalaman %1$lld dari %2$lld\n3\tSimpan\n4\tDua\\nbaris\n", SOURCE, self.order, "id")
        self.assertEqual(problems, [])
        self.assertEqual(got["%lld books"], {"other": "%lld buku"})

    def test_missing_and_glossary(self):
        work = {"Save": "Sichern", "%lld books": {"one": "%lld Buch", "other": ""}}
        self.assertEqual(B.missing(SOURCE, work), ["%lld books", "Page %lld of %lld", "Two\nlines"])
        self.assertEqual(B.glossary(SOURCE, {"Save": "Sichern"}, set()), "Save\tSichern\n")


if __name__ == "__main__":
    unittest.main()
