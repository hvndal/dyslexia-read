import copy
import json
import unittest

from helpers import HERE  # noqa: F401
import locales as L
import merge as mg

SOURCE = {
    "Save": {"en": "Save", "comment": "Button", "placeholders": [], "plural": False, "files": ["a"], "explicit": False},
    "Open %@": {"en": "Open %@", "comment": "x", "placeholders": ["%@"], "plural": False, "files": ["a"], "explicit": False},
    "%lld words": {"en": {"one": "%lld word", "other": "%lld words"}, "comment": "x", "placeholders": ["%lld"],
                   "plural": True, "files": ["a"], "explicit": False},
    "%lld words, %lld%% read": {"en": {"one": "%1$lld word, %2$lld%% read", "other": "%1$lld words, %2$lld%% read"},
                                "comment": "x", "placeholders": ["%lld", "%lld"], "plural": True, "files": ["a"],
                                "explicit": False},
}


def pl_work():
    return {
        "Save": "Zapisz",
        "Open %@": "Otwórz %@",
        "%lld words": {"one": "%lld słowo", "few": "%lld słowa", "many": "%lld słów", "other": "%lld słowa"},
        "%lld words, %lld%% read": {c: "%1$lld słów, %2$lld%% przeczytano" for c in ("one", "few", "many", "other")},
    }


class MergeTests(unittest.TestCase):
    def test_english_only(self):
        cat = mg.build_catalog(SOURCE, {}, ["en"])
        self.assertEqual(cat["sourceLanguage"], "en")
        en = cat["strings"]["%lld words"]["localizations"]["en"]["variations"]["plural"]
        self.assertEqual(en["one"]["stringUnit"]["value"], "%lld word")
        self.assertEqual(cat["strings"]["Save"]["localizations"]["en"]["stringUnit"]["value"], "Save")

    def test_polish_complete(self):
        cat = mg.build_catalog(SOURCE, {"pl": pl_work()}, ["en", "pl"])
        pl = cat["strings"]["%lld words"]["localizations"]["pl"]["variations"]["plural"]
        self.assertEqual(set(pl), {"one", "few", "many", "other"})

    def test_missing_work_file_fails_loudly(self):
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"de": None}, ["en", "de"])
        self.assertIn("no work file", cm.exception.errors[0])

    def test_missing_key_empty_and_stale(self):
        w = pl_work()
        del w["Save"]
        w["Open %@"] = "  "
        w["Old"] = "x"
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        text = "\n".join(cm.exception.errors)
        self.assertIn("missing translation: 'Save'", text)
        self.assertIn("'Open %@': empty", text)
        self.assertIn("stale key", text)

    def test_placeholder_mismatch(self):
        w = pl_work()
        w["Open %@"] = "Otwórz"
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        self.assertIn("placeholders", cm.exception.errors[0])

    def test_plural_categories_required_and_allowed(self):
        w = pl_work()
        del w["%lld words"]["many"]
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        self.assertIn("missing plural categories ['many']", cm.exception.errors[0])
        w = pl_work()
        w["%lld words"]["zero"] = "%lld"
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        self.assertIn("not used by pl", cm.exception.errors[0])

    def test_plain_string_for_plural_key(self):
        w = pl_work()
        w["%lld words"] = "%lld słów"
        with self.assertRaises(mg.MergeError):
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        # languages with a single form may use a plain string
        vi = {"Save": "Lưu", "Open %@": "Mở %@", "%lld words": "%lld từ",
              "%lld words, %lld%% read": "%1$lld từ, đã đọc %2$lld%%"}
        cat = mg.build_catalog(SOURCE, {"vi": vi}, ["vi"])
        self.assertEqual(list(cat["strings"]["%lld words"]["localizations"]["vi"]["variations"]["plural"]), ["other"])

    def test_one_form_may_drop_the_number(self):
        de = {"Save": "Sichern", "Open %@": "%@ öffnen",
              "%lld words": {"one": "Ein Wort", "other": "%lld Wörter"},
              "%lld words, %lld%% read": {"one": "Ein Wort, %2$lld%% gelesen", "other": "%1$lld Wörter, %2$lld%% gelesen"}}
        mg.build_catalog(SOURCE, {"de": de}, ["de"])
        de["%lld words"]["other"] = "Wörter"
        with self.assertRaises(mg.MergeError):
            mg.build_catalog(SOURCE, {"de": de}, ["de"])

    def test_multi_placeholder_plural_must_be_positional(self):
        w = pl_work()
        w["%lld words, %lld%% read"]["other"] = "%lld słów, %lld%% przeczytano"
        with self.assertRaises(mg.MergeError) as cm:
            mg.build_catalog(SOURCE, {"pl": w}, ["pl"])
        self.assertIn("positional", cm.exception.errors[0])

    def test_infoplist_display_name_identical(self):
        d = mg.build_infoplist("Dyslexia Read")
        vals = {v["stringUnit"]["value"] for v in d["strings"]["CFBundleDisplayName"]["localizations"].values()}
        self.assertEqual(vals, {"Dyslexia Read"})
        self.assertEqual(set(d["strings"]["CFBundleDisplayName"]["localizations"]), set(L.LOCALES))

    def test_template_creates_plural_skeleton(self):
        import tempfile, pathlib
        d = pathlib.Path(tempfile.mkdtemp())
        p, n = mg.template("pl", SOURCE, d)
        data = json.loads(p.read_text())
        self.assertEqual(n, 4)
        self.assertEqual(set(data["%lld words"]), {"one", "few", "many", "other"})
        self.assertEqual(data["Save"], "")

    def test_every_locale_has_plural_rules(self):
        for loc in L.LOCALES:
            self.assertIn("other", L.allowed_categories(loc))


class RealCatalogTests(unittest.TestCase):
    def test_english_only_catalog_is_current(self):
        source = json.loads(mg.SOURCE_JSON.read_text(encoding="utf-8"))
        want = mg.build_catalog(source, {}, ["en"])
        have = json.loads(mg.CATALOG.read_text(encoding="utf-8"))
        # the checked-in catalog may carry more locales once translations land; en must always agree
        for k, v in want["strings"].items():
            self.assertEqual(have["strings"][k]["localizations"]["en"], v["localizations"]["en"], k)
        self.assertEqual(set(have["strings"]), set(want["strings"]))


if __name__ == "__main__":
    unittest.main()
