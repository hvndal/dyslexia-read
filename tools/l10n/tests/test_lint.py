import unittest

from helpers import HERE  # noqa: F401
import lint
import merge as mg
from test_merge import SOURCE, pl_work


class LintTests(unittest.TestCase):
    def catalog(self, locales, work):
        return mg.build_catalog(SOURCE, work, locales)

    def test_clean_catalog(self):
        cat = self.catalog(["en", "pl"], {"pl": pl_work()})
        self.assertEqual(lint.lint_catalog(cat, ["en", "pl"], SOURCE), [])

    def test_missing_locale_and_plural_category(self):
        cat = self.catalog(["en", "pl"], {"pl": pl_work()})
        errs = lint.lint_catalog(cat, ["en", "pl", "de"], SOURCE)
        self.assertTrue(any("missing locale de" in e for e in errs))
        del cat["strings"]["%lld words"]["localizations"]["pl"]["variations"]["plural"]["few"]
        errs = lint.lint_catalog(cat, ["en", "pl"], SOURCE)
        self.assertTrue(any("miss ['few']" in e for e in errs))

    def test_placeholder_and_empty(self):
        cat = self.catalog(["en", "pl"], {"pl": pl_work()})
        cat["strings"]["Open %@"]["localizations"]["pl"]["stringUnit"]["value"] = "Otwórz"
        cat["strings"]["Save"]["localizations"]["pl"]["stringUnit"]["value"] = " "
        errs = lint.lint_catalog(cat, ["en", "pl"], SOURCE)
        self.assertTrue(any("placeholders" in e for e in errs))
        self.assertTrue(any("empty" in e for e in errs))

    def test_source_parity(self):
        cat = self.catalog(["en"], {})
        del cat["strings"]["Save"]
        errs = lint.lint_catalog(cat, ["en"], SOURCE)
        self.assertTrue(any("in source.json but not in the catalog" in e for e in errs))

    def test_plural_flag_mismatch(self):
        cat = self.catalog(["en", "vi"], {"vi": {"Save": "Lưu", "Open %@": "Mở %@", "%lld words": "%lld từ",
                                                 "%lld words, %lld%% read": "%1$lld từ, %2$lld%%"}})
        self.assertEqual(lint.lint_catalog(cat, ["en", "vi"], SOURCE), [])

    def test_real_english_catalog(self):
        import json
        data = json.loads(lint.CATALOG.read_text(encoding="utf-8"))
        src = json.loads(lint.SOURCE_JSON.read_text(encoding="utf-8"))
        locs = [l for l in lint.LOCALES if all(l in v["localizations"] for v in data["strings"].values())]
        self.assertIn("en", locs)
        self.assertEqual(lint.lint_catalog(data, locs, src), [])

    def test_real_infoplist(self):
        self.assertEqual(lint.lint_infoplist(lint.INFOPLIST, mg.brand_name()), [])


if __name__ == "__main__":
    unittest.main()
