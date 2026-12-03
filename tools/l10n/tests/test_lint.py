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

    def test_partial_merge_keeps_english_and_lints_clean(self):
        import json, pathlib, tempfile
        d = pathlib.Path(tempfile.mkdtemp(prefix="l10n-partial-"))
        (d / "source.json").write_text(json.dumps(SOURCE), encoding="utf-8")
        (d / "work").mkdir()
        (d / "work" / "pl.json").write_text(json.dumps(pl_work()), encoding="utf-8")
        out = d / "out.xcstrings"
        rc = mg.main(["--locales", "pl", "--source", str(d / "source.json"), "--work-dir", str(d / "work"),
                      "--out", str(out), "--infoplist-out", str(d / "ip.xcstrings")])
        self.assertEqual(rc, 0)
        data = json.loads(out.read_text(encoding="utf-8"))
        self.assertIn("variations", data["strings"]["%lld words"]["localizations"]["en"])
        self.assertEqual(lint.lint_catalog(data, ["en", "pl"], SOURCE), [])

    def test_catalog_without_english_is_reported_plainly(self):
        cat = self.catalog(["en", "pl"], {"pl": pl_work()})
        for v in cat["strings"].values():
            del v["localizations"]["en"]
        errs = lint.lint_catalog(cat, ["pl"], SOURCE)
        self.assertTrue(any("no English localization" in e for e in errs))

    def test_real_extension_catalog(self):
        import extension_catalog as ec
        self.assertEqual(lint.lint_extension(), [])
        self.assertEqual(ec.main(["--check"]), 0)

    def test_extension_catalog_detects_gaps(self):
        import json, pathlib, shutil, tempfile
        d = pathlib.Path(tempfile.mkdtemp(prefix="l10n-ext-"))
        for f in lint.EXT_DIR.iterdir():
            shutil.copy(f, d / f.name)
        cat = json.loads((d / "Localizable.xcstrings").read_text(encoding="utf-8"))
        cat["strings"]["Done"]["localizations"]["de"]["stringUnit"]["value"] = " "
        del cat["strings"]["Reading the text."]["localizations"]["fr"]
        (d / "Localizable.xcstrings").write_text(json.dumps(cat), encoding="utf-8")
        info = json.loads((d / "InfoPlist.xcstrings").read_text(encoding="utf-8"))
        info["strings"]["CFBundleDisplayName"]["localizations"]["es"]["stringUnit"]["value"] = "x" * 40
        (d / "InfoPlist.xcstrings").write_text(json.dumps(info), encoding="utf-8")
        errs = lint.lint_extension(d)
        self.assertTrue(any("empty" in e and "de" in e for e in errs))
        self.assertTrue(any("missing locale fr" in e for e in errs))
        self.assertTrue(any("40 characters" in e for e in errs))

    def test_real_infoplist(self):
        self.assertEqual(lint.lint_infoplist(lint.INFOPLIST, mg.brand_name()), [])


if __name__ == "__main__":
    unittest.main()
