"""Tests for the ASO tools. Run from the repository root:

    python3 -B -m unittest discover -s tools/aso/tests -v

(-B keeps Python from writing __pycache__ folders.) No network, standard library only.
"""
import sys

sys.dont_write_bytecode = True

import contextlib
import csv
import io
import json
import shutil
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import aso_common as C  # noqa: E402
import check_limits  # noqa: E402
import render  # noqa: E402
import to_fastlane  # noqa: E402


def quiet(fn, *args, **kwargs):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
        rc = fn(*args, **kwargs)
    return rc, buf.getvalue()


class Tokens(unittest.TestCase):
    def test_fold_removes_diacritics_except_vietnamese(self):
        self.assertEqual(C.tokens("Für Legasthenie & müde Augen", "de"), ["fur", "legasthenie", "mude", "augen"])
        self.assertEqual(C.tokens("øjne æble", "da"), ["ojne", "aeble"])
        self.assertEqual(C.tokens("Yardımcısı", "tr"), ["yardimcisi"])
        self.assertEqual(C.tokens("mắt mỏi", "vi"), ["mắt", "mỏi"])

    def test_brand_token_is_not_a_word(self):
        self.assertEqual(C.tokens("{{BRAND}}: Reading Aid"), ["reading", "aid"])

    def test_one_letter_tokens_dropped_and_apostrophes_split(self):
        self.assertEqual(C.tokens("l’école a b", "fr"), ["ecole"])


class Repeats(unittest.TestCase):
    def test_exact_repeat_is_a_violation_and_stem_is_a_warning(self):
        v, w = C.repeat_report({"the subtitle": "For dyslexia & tired eyes", "name option B": "Reading Aid"},
                               "text,aid,eye,dyslexic,text", "en")
        self.assertTrue(any("'aid'" in m for m in v))
        self.assertTrue(any("twice" in m for m in v))
        self.assertTrue(any("'eye'" in m for m in w))
        self.assertTrue(any("'dyslexic'" in m for m in w))

    def test_exempt_stem(self):
        v, w = C.repeat_report({"the subtitle": "For dyslexia"}, "dyslexic", "en", frozenset({"dyslexic"}))
        self.assertEqual((v, w), ([], []))

    def test_diacritics_are_folded_but_vietnamese_tones_are_kept(self):
        v, _ = C.repeat_report({"s": "Legasthenie müde"}, "mude", "de")
        self.assertTrue(v)
        v, w = C.repeat_report({"s": "mắt mỏi"}, "mat", "vi")
        self.assertEqual(v, [])
        self.assertTrue(w)


class Names(unittest.TestCase):
    def test_budget_counts_the_real_separator(self):
        self.assertEqual(C.brand_budget("{{BRAND}}: Reading Aid"), 17)
        self.assertEqual(C.brand_budget("{{BRAND}} : Aide à la lecture"), 10)
        self.assertEqual(C.split_name("{{BRAND}} : Aide à la lecture")[1], True)
        self.assertEqual(C.split_name("{{BRAND}}-Reading Aid")[1], False)
        self.assertEqual(C.split_name("Reading {{BRAND}}")[1], False)


class Claims(unittest.TestCase):
    def test_flags_treatment_wording(self):
        self.assertTrue(C.claim_hits("Treats dyslexia and relieves symptoms", "en"))
        self.assertTrue(C.claim_hits("Therapie bei Legasthenie", "de"))
        self.assertTrue(C.claim_hits("Alivia la fatiga visual", "es"))
        self.assertTrue(C.claim_hits("Soulage la fatigue", "fr"))

    def test_disclaimer_and_normal_copy_are_clean(self):
        self.assertEqual(C.claim_hits("A reading-comfort app. Not a medical device.", "en"), [])
        self.assertEqual(C.claim_hits("A calm, paged reader with soft pages and a gray bar.", "en"), [])

    def test_third_party_and_marketing(self):
        self.assertTrue(C.third_party_hits("works like Speechify"))
        self.assertTrue(C.marketing_hits("The best free reader", "en"))
        self.assertEqual(C.marketing_hits("Reading Aid", "en"), [])


class Shape(unittest.TestCase):
    def test_description_shape(self):
        self.assertEqual(C.description_shape("Intro.\n\nRead\n• a\n• b\n\nEnd."), ["P", "S2", "P"])


class Templates(unittest.TestCase):
    """The checked-in templates must satisfy their own rules."""

    def test_all_locales_pass_the_checker(self):
        en, _ = C.load_template("en")
        en_shape = C.description_shape(en["description"])
        for loc in C.LOCALES:
            errors, warnings, info, _data = check_limits.check_locale(loc, C.METADATA, None if loc == "en" else en_shape, 10)
            self.assertEqual(errors, [], f"{loc}: {errors}")
            self.assertEqual(warnings, [], f"{loc}: {warnings}")

    def test_b_fits_a_ten_character_brand_everywhere(self):
        for loc in C.LOCALES:
            data, _ = C.load_template(loc)
            b = data["name_options"]["B"]
            self.assertLessEqual(len(C.substitute(b, "W" * 10)), 30, loc)

    def test_every_locale_has_all_files(self):
        for loc in C.LOCALES:
            for f in C.TEMPLATE_FILES:
                self.assertTrue((C.METADATA / loc / f).is_file(), f"{loc}/{f}")


class Broken(unittest.TestCase):
    """Copy English into a scratch folder, break one thing at a time, and expect an error."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="aso-test-"))
        shutil.copytree(C.METADATA / "en", self.tmp / "en")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def errors(self):
        errs, _w, _i, _d = check_limits.check_locale("en", self.tmp, None, 10)
        return errs

    def test_baseline_clean(self):
        self.assertEqual(self.errors(), [])

    def test_long_keywords(self):
        (self.tmp / "en" / "keywords.txt").write_text("a" * 60 + "," + "b" * 60 + "\n", encoding="utf-8")
        self.assertTrue(any("keywords.txt" in e and "limit 100" in e for e in self.errors()))

    def test_space_after_comma_and_repeat(self):
        (self.tmp / "en" / "keywords.txt").write_text("text, aid,reading\n", encoding="utf-8")
        errs = " | ".join(self.errors())
        self.assertIn("no spaces around commas", errs)
        self.assertIn("repeats a word", errs)

    def test_b_too_long_for_a_ten_character_brand(self):
        p = self.tmp / "en" / "name_options.json"
        d = json.loads(p.read_text(encoding="utf-8"))
        d["B"] = "{{BRAND}}: A very long descriptor"
        p.write_text(json.dumps(d), encoding="utf-8")
        self.assertTrue(any("B fits brands of only" in e for e in self.errors()))

    def test_c_null_needs_reason(self):
        p = self.tmp / "en" / "name_options.json"
        d = json.loads(p.read_text(encoding="utf-8"))
        d.pop("C_reason")
        p.write_text(json.dumps(d), encoding="utf-8")
        self.assertTrue(any("C_reason" in e for e in self.errors()))

    def test_subtitle_too_long_and_claim(self):
        (self.tmp / "en" / "subtitle.txt").write_text("Treats dyslexia and relieves eye strain\n", encoding="utf-8")
        errs = " | ".join(self.errors())
        self.assertIn("subtitle.txt", errs)
        self.assertIn("claim wording", errs)

    def test_missing_disclaimer(self):
        p = self.tmp / "en" / "description.txt"
        p.write_text(p.read_text(encoding="utf-8").replace("Not a medical device.", "Be well."), encoding="utf-8")
        self.assertTrue(any("last paragraph" in e for e in self.errors()))

    def test_unknown_audience_keyword(self):
        (self.tmp / "en" / "keywords.txt").write_text("text,speech,zebra\n", encoding="utf-8")
        self.assertTrue(any("not explained" in e for e in self.errors()))


class RenderAndFastlane(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="aso-test-"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_render_lagom_b_writes_all_locales_exactly(self):
        rc, _ = quiet(render.main, ["--brand", "Lagom", "--pattern", "B", "--out", str(self.tmp / "final")])
        self.assertEqual(rc, 0)
        self.assertEqual((self.tmp / "final" / "en" / "name.txt").read_text(encoding="utf-8"), "Lagom: Reading Aid")
        self.assertEqual((self.tmp / "final" / "fr" / "name.txt").read_text(encoding="utf-8"), "Lagom : Aide à la lecture")
        for loc in C.LOCALES:
            for f in C.FINAL_FIELDS:
                self.assertTrue((self.tmp / "final" / loc / f"{f}.txt").is_file(), f"{loc}/{f}")
            self.assertNotIn("{{", (self.tmp / "final" / loc / "description.txt").read_text(encoding="utf-8"))

    def test_ten_character_brand_fits_pattern_b_in_every_locale(self):
        rc, out = quiet(render.main, ["--brand", "Oat Fields", "--pattern", "B", "--dry-run", "--quiet"])
        self.assertEqual(rc, 0, out)

    def test_pattern_a_is_brand_only(self):
        rc, _ = quiet(render.main, ["--brand", "Lagom", "--pattern", "A", "--locale", "en", "--out", str(self.tmp / "f")])
        self.assertEqual(rc, 0)
        self.assertEqual((self.tmp / "f" / "en" / "name.txt").read_text(encoding="utf-8"), "Lagom")

    def test_brand_too_long_fails_and_writes_nothing(self):
        rc, out = quiet(render.main, ["--brand", "A Very Long Brand Name Indeed", "--pattern", "B", "--locale", "de,fr",
                                      "--out", str(self.tmp / "f")])
        self.assertEqual(rc, 1)
        self.assertIn("VIOLATION", out)
        self.assertFalse((self.tmp / "f" / "de").exists())

    def test_pattern_c_off_for_locales_where_it_does_not_fit(self):
        rc, out = quiet(render.main, ["--brand", "Lagom", "--pattern", "C", "--locale", "en,nl", "--out", str(self.tmp / "f")])
        self.assertEqual(rc, 1)
        self.assertIn("pattern C is switched off for en", out)
        self.assertTrue((self.tmp / "f" / "nl" / "name.txt").is_file())
        self.assertEqual((self.tmp / "f" / "nl" / "name.txt").read_text(encoding="utf-8"), "Lagom: Dyslexie-leeshulp")

    def test_invalid_brand_is_a_usage_error(self):
        rc, _ = quiet(render.main, ["--brand", "Bad,Brand", "--pattern", "B", "--dry-run"])
        self.assertEqual(rc, 2)

    def test_fastlane_and_csv(self):
        quiet(render.main, ["--brand", "Lagom", "--pattern", "B", "--out", str(self.tmp / "final")])
        rc, _ = quiet(to_fastlane.main, ["--final", str(self.tmp / "final"), "--out", str(self.tmp / "fl" / "metadata"),
                                         "--csv", str(self.tmp / "listing.csv")])
        self.assertEqual(rc, 0)
        meta = self.tmp / "fl" / "metadata"
        codes = sorted(p.name for p in meta.iterdir())
        self.assertEqual(len(codes), 28)
        for code in ("en-US", "es-ES", "es-MX", "no", "pt-PT", "nl-NL", "fr-CA"):
            self.assertIn(code, codes)
        for gone in ("et", "lv", "lt", "nb", "en", "es"):
            self.assertNotIn(gone, codes)
        self.assertEqual((meta / "es-ES" / "description.txt").read_text(encoding="utf-8"),
                         (meta / "es-MX" / "description.txt").read_text(encoding="utf-8"))
        for code in codes:
            self.assertEqual((meta / code / "support_url.txt").read_bytes(), b"")
            self.assertEqual((meta / code / "marketing_url.txt").read_bytes(), b"")
        with (self.tmp / "listing.csv").open(encoding="utf-8", newline="") as f:
            rows = list(csv.reader(f))
        self.assertEqual(rows[0], ["locale", "field", "value", "length", "limit", "status"])
        body = rows[1:]
        self.assertEqual(len(body), 28 * 8 + 3 * 6)
        for loc, field, value, length, limit, status in body:
            self.assertEqual(int(length), len(value))
            if limit:
                self.assertLessEqual(int(length), int(limit))
        skipped = [r for r in body if r[0] in ("et", "lv", "lt")]
        self.assertTrue(all(r[5].startswith("skipped") for r in skipped))

    def test_fastlane_needs_render_first(self):
        rc, _ = quiet(to_fastlane.main, ["--final", str(self.tmp / "nothing"), "--out", str(self.tmp / "m"), "--csv", str(self.tmp / "c.csv")])
        self.assertEqual(rc, 1)


class KeywordVariantTests(unittest.TestCase):
    def test_variants_fit_and_no_two_markets_of_a_language_match(self):
        meta = C.ROOT / "appstore" / "fastlane" / "metadata"
        for group in (["en-US", "en-GB", "en-CA", "en-AU"], ["es-ES", "es-MX"], ["fr-FR", "fr-CA"], ["pt-BR", "pt-PT"]):
            texts = [(meta / code / "keywords.txt").read_text(encoding="utf-8") for code in group]
            self.assertEqual(len(set(texts)), len(group), group)
            for text in texts:
                self.assertLessEqual(len(text), C.LIMITS["keywords"])

    def test_english_variants_are_clean(self):
        page = {"lagom", "reading", "aid", "for", "dyslexia", "tired", "eyes", "books", "productivity"}
        for code in ("en-GB", "en-CA", "en-AU"):
            words = (C.ROOT / "appstore/keyword_variants" / f"{code}.txt").read_text(encoding="utf-8").split(",")
            self.assertEqual(len(words), len(set(words)), code)
            self.assertEqual([w for w in words if w != w.strip() or w in page], [], code)

    def test_every_store_folder_has_its_addresses(self):
        meta = C.ROOT / "appstore" / "fastlane" / "metadata"
        for folder in meta.iterdir():
            for name in ("support_url", "marketing_url", "privacy_url"):
                self.assertTrue((folder / f"{name}.txt").read_text(encoding="utf-8").startswith("https://"), f"{folder.name}/{name}")


if __name__ == "__main__":
    unittest.main()
