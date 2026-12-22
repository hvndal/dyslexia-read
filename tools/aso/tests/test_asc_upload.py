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


if __name__ == "__main__":
    unittest.main()
