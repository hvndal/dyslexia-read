"""Tests for asc_upload.py and set_urls.py (no network)."""
import sys

sys.dont_write_bytecode = True

import shutil
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import asc_upload as U  # noqa: E402
import aso_common as C  # noqa: E402
import set_urls  # noqa: E402


class UploadToolsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="asc-test-"))
        shutil.copytree(C.FASTLANE, self.tmp / "meta")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_set_urls_populates_all_28_locales(self):
        rc = set_urls.main([
            "--out", str(self.tmp / "meta"),
            "--support-url", "https://example.com/support",
            "--privacy-url", "https://example.com/privacy",
            "--marketing-url", "https://example.com/",
            "--copyright", "© 2026 Lagom",
        ])
        self.assertEqual(rc, 0)
        for code in U.ASSET_LOCALE_MAP:
            d = self.tmp / "meta" / code
            self.assertEqual((d / "support_url.txt").read_text(encoding="utf-8"), "https://example.com/support")
            self.assertEqual((d / "privacy_url.txt").read_text(encoding="utf-8"), "https://example.com/privacy")
            self.assertEqual((d / "marketing_url.txt").read_text(encoding="utf-8"), "https://example.com/")
            self.assertEqual((d / "copyright.txt").read_text(encoding="utf-8"), "© 2026 Lagom")

    def test_collect_payloads_and_dry_run(self):
        payloads = U.collect_locale_payloads(
            self.tmp / "meta",
            privacy_url="https://example.com/privacy",
            support_url="https://example.com/support",
            include_whats_new=False,
        )
        self.assertEqual(len(payloads), 28)
        self.assertEqual(payloads["en-US"]["appInfo"]["name"], "Lagom: Reading Aid")
        self.assertEqual(payloads["en-US"]["appInfo"]["privacyPolicyUrl"], "https://example.com/privacy")
        self.assertEqual(payloads["no"]["appInfo"]["subtitle"], payloads["no"]["appInfo"]["subtitle"])
        self.assertNotIn("whatsNew", payloads["en-US"]["version"])
        self.assertEqual(U.ASSET_LOCALE_MAP["es-MX"], "es")
        self.assertEqual(U.ASSET_LOCALE_MAP["no"], "nb")
        rc = U.main(["--metadata", str(self.tmp / "meta"), "--dry-run"])
        self.assertEqual(rc, 0)


    def test_whats_new_is_sent_for_every_version_but_the_first(self):
        import contextlib
        import io

        def plan(*args):
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(U.main(["--metadata", str(self.tmp / "meta"), "--locale", "en-US", "--dry-run", *args]), 0)
            return "whatsNew" in out.getvalue()

        self.assertFalse(plan())  # --version is 1.0 unless given
        self.assertFalse(plan("--version", "1.0"))
        self.assertTrue(plan("--version", "1.1"))
        self.assertTrue(plan("--version", "1.2"))
        self.assertTrue(plan("--version", "1.0", "--include-whats-new"))
        self.assertTrue(plan("--version", "1.2", "--include-whats-new"))
        self.assertFalse(plan("--version", "1.2", "--no-include-whats-new"))


class FakeClient:
    """Answers like App Store Connect and remembers every change that was asked for."""
    def __init__(self, _token):
        FakeClient.changes = []
        FakeClient.still_there = 3

    def get_all(self, path):
        locales = [{"id": "loc-" + x, "attributes": {"locale": x}} for x in ("en-US", "de-DE")]
        if "/apps?" in path:
            return [{"id": "app"}]
        if path.endswith("/appInfos"):
            return [{"id": "info", "attributes": {"appStoreState": "PREPARE_FOR_SUBMISSION"}}]
        if "appStoreVersions?" in path:
            return [{"id": "version"}]
        if path.endswith("Localizations"):
            return locales
        if path.endswith("/appScreenshotSets"):
            return [{"id": "set", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"}}]
        # Like Apple: a removed screenshot is still counted for a moment.
        if any(method == "DELETE" for method, _ in FakeClient.changes):
            FakeClient.still_there -= 1
            if FakeClient.still_there <= 0:
                return []
        return [{"id": "old", "attributes": {}}]

    def request(self, method, path, body=None):
        if (method, path) == ("POST", "/v1/appScreenshots") and FakeClient.still_there > 0:
            raise RuntimeError("409 SCREENSHOT_TOO_MANY")
        FakeClient.changes.append((method, path))
        return {"data": {"id": "new", "attributes": {"uploadOperations": []}}}


class PicturesOnlyTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="asc-pictures-"))
        for locale in ("en", "fr"):
            d = self.tmp / locale / "iphone"
            d.mkdir(parents=True)
            for n in range(1, 11):
                (d / f"{n:02d}-x.png").write_bytes(b"png")
        self.kept = U.ASCClient, U.load_p8_pem, dict(U.os.environ)
        self.sleep, U.time.sleep = U.time.sleep, lambda _seconds: None
        U.ASCClient, U.load_p8_pem = FakeClient, lambda: b""
        U.os.environ.update(ASC_KEY_ID="k", ASC_ISSUER_ID="i")

    def tearDown(self):
        U.ASCClient, U.load_p8_pem, env = self.kept
        U.time.sleep = self.sleep
        U.os.environ.clear()
        U.os.environ.update(env)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_texts_stay_and_only_languages_with_pictures_change(self):
        rc = U.main(["--version", "1.2", "--screenshots", str(self.tmp), "--pictures-only", "--replace-screenshots",
                     "--locale", "en-US,de-DE"])
        self.assertEqual(rc, 0)
        self.assertEqual([c for c in FakeClient.changes if "creenshot" not in c[1]], [])
        self.assertEqual(sum(c == ("POST", "/v1/appScreenshots") for c in FakeClient.changes), 10)

    def test_a_language_without_texts_is_reported(self):
        rc = U.main(["--version", "1.2", "--screenshots", str(self.tmp), "--pictures-only", "--locale", "fr-FR"])
        self.assertEqual(rc, 1)
        self.assertEqual(FakeClient.changes, [])


if __name__ == "__main__":
    unittest.main()
