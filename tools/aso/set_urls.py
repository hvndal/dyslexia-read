#!/usr/bin/env python3
"""Fill owner URLs and copyright across all 25 Fastlane metadata folders at once.

Usage:
  python3 tools/aso/set_urls.py \\
    --support-url https://hvndal.github.io/lagom-pages/support.html \\
    --privacy-url https://hvndal.github.io/lagom-pages/privacy.html \\
    --marketing-url https://hvndal.github.io/lagom-pages/ \\
    --copyright "© 2026 Owner Name"
"""
import sys

sys.dont_write_bytecode = True

import argparse
from pathlib import Path

import aso_common as C
import to_fastlane as F


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", default=str(C.FASTLANE), help="Fastlane metadata root (default appstore/fastlane/metadata)")
    ap.add_argument("--support-url", default="", help="Public support URL")
    ap.add_argument("--privacy-url", default="", help="Public privacy policy URL")
    ap.add_argument("--marketing-url", default="", help="Optional public marketing URL")
    ap.add_argument("--copyright", default="", help='Copyright line, e.g. "© 2026 Your Name"')
    a = ap.parse_args(argv)

    root = Path(a.out)
    codes = [c for lst in F.STORE_MAP.values() for c in lst]
    updated = 0
    for code in codes:
        d = root / code
        if not d.is_dir():
            print(f"Missing folder {d}: run tools/aso/to_fastlane.py first", file=sys.stderr)
            return 1
        if a.support_url:
            C.write_exact(d / "support_url.txt", a.support_url.strip())
        if a.privacy_url:
            C.write_exact(d / "privacy_url.txt", a.privacy_url.strip())
        if a.marketing_url:
            C.write_exact(d / "marketing_url.txt", a.marketing_url.strip())
        if a.copyright:
            C.write_exact(d / "copyright.txt", a.copyright.strip())
        updated += 1
    print(f"Updated URLs/copyright across {updated} Fastlane locale folders.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
