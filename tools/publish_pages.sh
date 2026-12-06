#!/bin/bash
# Publish the static site/ folder (Privacy Policy & Support) to a separate public GitHub Pages repo.
# Because the main dyslexia-read repository is private, hosting site/ on a dedicated public repo
# lets GitHub Pages serve public URLs for App Store Connect without exposing app source code.
#
# Usage:
#   tools/publish_pages.sh --email you@example.com [--repo hvndal/lagom-pages] [--dry-run]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="hvndal/lagom-pages"
EMAIL=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --email) EMAIL="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp -R "$ROOT/site/." "$TMP/"

if [[ -n "$EMAIL" ]]; then
  python3 - "$TMP" "$EMAIL" <<'PY'
import sys
from pathlib import Path
root, email = Path(sys.argv[1]), sys.argv[2]
for p in root.glob("*.html"):
    p.write_text(p.read_text(encoding="utf-8").replace("{{SUPPORT_EMAIL}}", email), encoding="utf-8")
PY
elif grep -q "{{SUPPORT_EMAIL}}" "$TMP/support.html"; then
  echo "Warning: {{SUPPORT_EMAIL}} placeholder is still in support.html; pass --email you@example.com" >&2
fi

OWNER="${REPO%%/*}"
NAME="${REPO##*/}"
BASE_URL="https://${OWNER}.github.io/${NAME}"
echo "Target GitHub repo: https://github.com/${REPO}"
echo "Expected live URLs:"
echo "  Marketing: ${BASE_URL}/"
echo "  Privacy:   ${BASE_URL}/privacy.html"
echo "  Support:   ${BASE_URL}/support.html"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Dry run complete (staged files in $TMP; no repo created or pushed)."
  exit 0
fi

if ! gh repo view "$REPO" >/dev/null 2>&1; then
  gh repo create "$REPO" --public --description "Public privacy policy and support pages for Lagom: Reading Aid"
fi

git -C "$TMP" init -q -b main
git -C "$TMP" add .
git -C "$TMP" commit -q -m "Publish Lagom privacy and support pages"
git -C "$TMP" remote add origin "https://github.com/${REPO}.git"
git -C "$TMP" push -f origin main

gh api --method POST "/repos/${REPO}/pages" -f "build_type=legacy" -F "source[branch]=main" -F "source[path]=/" >/dev/null 2>&1 || true

echo "Published! Verify in ~60s:"
echo "  Privacy: ${BASE_URL}/privacy.html"
echo "  Support: ${BASE_URL}/support.html"
echo "Next: update Fastlane URLs with:"
echo "  python3 tools/aso/set_urls.py --privacy-url ${BASE_URL}/privacy.html --support-url ${BASE_URL}/support.html --marketing-url ${BASE_URL}/"
