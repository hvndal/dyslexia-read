import unittest

from helpers import make_project
import extract as ex
import violations as vi


class ViolationTests(unittest.TestCase):
    def run_on(self, src, source=None):
        root, app, core = make_project({"V.swift": src})
        built, _ = ex.build_source(app, core, root, {})
        sp = root / "source.json"
        sp.write_text(ex.dumps(built), encoding="utf-8")
        return vi.scan_violations(app, core, root, sp)

    def cats(self, found):
        return {d["category"] for d in found}

    def test_concatenation(self):
        f = self.run_on('struct V { var b: some View { Text("Hello " + name) } }')
        self.assertIn("concatenation", self.cats(f))

    def test_english_bypass_and_verbatim(self):
        f = self.run_on('struct V { let a = "This text is not localised"\n var b: some View { Text(verbatim: "Plain English words") } }')
        self.assertEqual(len([d for d in f if d["category"] == "english-bypass"]), 2)

    def test_identifiers_and_symbols_are_not_flagged(self):
        f = self.run_on('struct V { var b: some View { Image(systemImage: "chevron.left"); Text("Fine") } }')
        self.assertEqual(f, [])

    def test_spelling_and_medical(self):
        f = self.run_on('struct V { var b: some View { Text("Pick a colour"); Text("This will cure dyslexia"); '
                        'Text("Treat it as an experiment"); Text("A reading-comfort app. Not a medical device.") } }')
        self.assertIn("spelling-gb", self.cats(f))
        med = [d for d in f if d["category"] == "medical"]
        self.assertEqual(len(med), 1)
        self.assertIn("cure", med[0]["message"])

    def test_manual_plural(self):
        f = self.run_on('struct V { let n: Int\n var s: String { n == 1 ? "word" : "words" } }')
        self.assertIn("manual-plural", self.cats(f))

    def test_string_passed_to_accessibility_label(self):
        f = self.run_on('struct V { let title: String\n var b: some View { Color.red.accessibilityLabel(title) } }')
        self.assertIn("string-overload", self.cats(f))

    def test_real_project_has_no_gb_spelling_or_concatenation(self):
        found = vi.scan_violations()
        bad = [d for d in found if d["category"] in ("spelling-gb", "concatenation", "manual-plural")]
        self.assertEqual(bad, [], bad)


if __name__ == "__main__":
    unittest.main()
