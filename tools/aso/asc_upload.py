#!/usr/bin/env python3
"""Upload all 25 App Store Connect localisations (metadata + screenshots) in one shot.

Uses the official App Store Connect REST API v1 and the same API key secrets as TestFlight:
  ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8_PATH (or ASC_KEY_P8_BASE64).

Reads:
  appstore/fastlane/metadata/<asc_locale>/   (created by tools/aso/to_fastlane.py)
  assets/store/<repo_locale>/{iphone,ipad}/  (created by tools/screenshots/carousel.js)

Safety:
  Never triggers App Review submission. Supports --dry-run (no network calls required).

Usage:
  python3 tools/aso/asc_upload.py --dry-run \\
    --privacy-url https://www.mander.tech/apps/lagom/privacy \\
    --support-url https://www.mander.tech/apps/lagom/support

  python3 tools/aso/asc_upload.py \\
    --privacy-url https://www.mander.tech/apps/lagom/privacy \\
    --support-url https://www.mander.tech/apps/lagom/support \\
    --copyright "© 2026 Owner Name" \\
    --set-categories --upload-screenshots

  An update (every version except 1.0) also sends "What's New" from release_notes.txt:
  python3 tools/aso/asc_upload.py --version 1.2
"""
from __future__ import annotations

import sys

sys.dont_write_bytecode = True

import argparse
import base64
import hashlib
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FASTLANE_META = ROOT / "appstore" / "fastlane" / "metadata"
STORE_ASSETS = ROOT / "assets" / "store"
API_BASE = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.lagomreader.app"

# Fastlane/ASC locale -> repo assets/store/<locale> folder
ASSET_LOCALE_MAP = {
    "en-US": "en",
    "en-GB": "en",
    "en-CA": "en",
    "en-AU": "en",
    "es-ES": "es",
    "es-MX": "es",
    "fr-FR": "fr",
    "fr-CA": "fr-CA",
    "de-DE": "de",
    "it": "it",
    "pt-BR": "pt-BR",
    "pt-PT": "pt-PT",
    "nl-NL": "nl",
    "sv": "sv",
    "da": "da",
    "no": "nb",
    "fi": "fi",
    "pl": "pl",
    "cs": "cs",
    "sk": "sk",
    "hu": "hu",
    "ro": "ro",
    "hr": "hr",
    "ca": "ca",
    "tr": "tr",
    "id": "id",
    "ms": "ms",
    "vi": "vi",
}

DISPLAY_TYPES = {
    "iphone-medium": "APP_IPHONE_61",
    "iphone": "APP_IPHONE_67",
    "ipad": "APP_IPAD_PRO_3GEN_129",
}

EDITABLE_STATES = {
    "PREPARE_FOR_SUBMISSION",
    "DEVELOPER_REJECTED",
    "REJECTED",
    "METADATA_REJECTED",
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
}


def load_p8_pem() -> bytes:
    path = os.environ.get("ASC_KEY_P8_PATH", "").strip()
    if path:
        return Path(path).read_bytes()
    b64 = os.environ.get("ASC_KEY_P8_BASE64", "").strip()
    if b64:
        return base64.b64decode(b64)
    raise RuntimeError("Missing ASC_KEY_P8_PATH or ASC_KEY_P8_BASE64")


def make_jwt(key_id: str, issuer_id: str, pem_bytes: bytes) -> str:
    try:
        import jwt  # type: ignore
    except ImportError as exc:
        raise RuntimeError("PyJWT and cryptography are required: pip install PyJWT cryptography") from exc
    now = int(time.time())
    payload = {
        "iss": issuer_id,
        "iat": now,
        "exp": now + 15 * 60,
        "aud": "appstoreconnect-v1",
    }
    return jwt.encode(payload, pem_bytes, algorithm="ES256", headers={"kid": key_id})


class ASCClient:
    def __init__(self, token_factory):
        self._factory = token_factory
        self._token = ""
        self._made = 0.0

    @property
    def token(self) -> str:
        # Tokens last 15 minutes; a full screenshot upload takes longer.
        if not self._token or time.time() - self._made > 10 * 60:
            self._token, self._made = self._factory(), time.time()
        return self._token

    def request(self, method: str, path_or_url: str, body: dict | None = None) -> dict:
        url = path_or_url if path_or_url.startswith("http") else f"{API_BASE}{path_or_url}"
        data = None if body is None else json.dumps(body).encode("utf-8")
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
        }
        if data is not None:
            headers["Content-Type"] = "application/json"
        for attempt in range(5):
            headers["Authorization"] = f"Bearer {self.token}"
            req = urllib.request.Request(url, data=data, headers=headers, method=method)
            try:
                with urllib.request.urlopen(req, timeout=60) as resp:
                    raw = resp.read()
                    return json.loads(raw.decode("utf-8")) if raw else {}
            except urllib.error.HTTPError as e:
                detail = e.read().decode("utf-8", errors="replace")
                # Apple returns passing 5xx and 429 errors. POST is only retried on 429, so nothing is created twice.
                # A set that still counts deleted screenshots created nothing either.
                if attempt < 4 and (e.code == 429 or (e.code >= 500 and method != "POST")
                                    or (e.code == 409 and "SCREENSHOT_TOO_MANY" in detail)):
                    time.sleep(5 * (attempt + 1))
                    continue
                raise RuntimeError(f"{method} {url} -> HTTP {e.code}: {detail}") from e

    def get_all(self, path: str) -> list[dict]:
        items: list[dict] = []
        next_url: str | None = path
        while next_url:
            page = self.request("GET", next_url)
            items.extend(page.get("data", []))
            next_url = page.get("links", {}).get("next")
        return items

    def put_chunk(self, op: dict, data: bytes) -> None:
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        req = urllib.request.Request(op["url"], data=data, headers=headers, method=op["method"])
        with urllib.request.urlopen(req, timeout=120) as resp:
            if resp.status not in (200, 201, 204):
                raise RuntimeError(f"Chunk upload failed with HTTP {resp.status}")


def read_field(loc_dir: Path, filename: str, override: str = "") -> str | None:
    if override.strip():
        return override.strip()
    p = loc_dir / filename
    if not p.is_file():
        return None
    val = p.read_text(encoding="utf-8").strip()
    return val or None


def collect_locale_payloads(
    meta_root: Path,
    privacy_url: str = "",
    support_url: str = "",
    marketing_url: str = "",
    include_whats_new: bool = False,
) -> dict[str, dict]:
    """Read Fastlane metadata folders into structured App Info & Version payloads per locale."""
    out: dict[str, dict] = {}
    for loc_dir in sorted(p for p in meta_root.iterdir() if p.is_dir()):
        loc = loc_dir.name
        info_attrs: dict[str, str] = {}
        for key, fname, ov in (
            ("name", "name.txt", ""),
            ("subtitle", "subtitle.txt", ""),
            ("privacyPolicyUrl", "privacy_url.txt", privacy_url),
        ):
            v = read_field(loc_dir, fname, ov)
            if v is not None:
                info_attrs[key] = v

        ver_attrs: dict[str, str] = {}
        fields = [
            ("description", "description.txt", ""),
            ("keywords", "keywords.txt", ""),
            ("promotionalText", "promotional_text.txt", ""),
            ("supportUrl", "support_url.txt", support_url),
            ("marketingUrl", "marketing_url.txt", marketing_url),
        ]
        if include_whats_new:
            fields.append(("whatsNew", "release_notes.txt", ""))
        for key, fname, ov in fields:
            v = read_field(loc_dir, fname, ov)
            if v is not None:
                ver_attrs[key] = v

        out[loc] = {"appInfo": info_attrs, "version": ver_attrs}
    return out


def collect_screenshots(store_root: Path, asc_locale: str) -> dict[str, list[Path]]:
    repo_loc = ASSET_LOCALE_MAP.get(asc_locale, asc_locale)
    shots: dict[str, list[Path]] = {}
    for device, display_type in DISPLAY_TYPES.items():
        d = store_root / repo_loc / device
        if d.is_dir():
            pngs = sorted(p for p in d.iterdir() if p.is_file() and p.suffix.lower() in (".png", ".jpg", ".jpeg"))
            if pngs:
                shots[display_type] = pngs
    return shots


def pick_app_info(app_infos: list[dict]) -> dict:
    for item in app_infos:
        if item.get("attributes", {}).get("appStoreState") in EDITABLE_STATES:
            return item
    if not app_infos:
        raise RuntimeError("No appInfos found for this app in App Store Connect")
    return app_infos[0]


def upload_screenshot_set(
    client: ASCClient,
    ver_loc_id: str,
    display_type: str,
    files: list[Path],
    replace: bool,
) -> str:
    sets = client.get_all(f"/v1/appStoreVersionLocalizations/{ver_loc_id}/appScreenshotSets")
    target_set = next(
        (s for s in sets if s.get("attributes", {}).get("screenshotDisplayType") == display_type),
        None,
    )
    if target_set is None:
        created = client.request(
            "POST",
            "/v1/appScreenshotSets",
            {
                "data": {
                    "type": "appScreenshotSets",
                    "attributes": {"screenshotDisplayType": display_type},
                    "relationships": {
                        "appStoreVersionLocalization": {
                            "data": {"type": "appStoreVersionLocalizations", "id": ver_loc_id}
                        }
                    },
                }
            },
        )
        target_set = created["data"]
    set_id = target_set["id"]

    existing = client.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots")
    complete = len(existing) == len(files) and all(
        (x.get("attributes", {}).get("assetDeliveryState") or {}).get("state") in ("COMPLETE", "UPLOAD_COMPLETE")
        for x in existing
    )
    if complete and not replace:
        return f"kept {len(existing)} existing"
    for item in existing:
        client.request("DELETE", f"/v1/appScreenshots/{item['id']}")
    # Apple may need a moment to remove the old ones. Until then a full set refuses new ones ("Too many screenshots").
    for _ in range(24):
        if not existing or not client.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots"):
            break
        time.sleep(5)

    for path in files:
        raw = path.read_bytes()
        md5_hex = hashlib.md5(raw).hexdigest()
        reserve = client.request(
            "POST",
            "/v1/appScreenshots",
            {
                "data": {
                    "type": "appScreenshots",
                    "attributes": {"fileSize": len(raw), "fileName": path.name},
                    "relationships": {
                        "appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}
                    },
                }
            },
        )
        shot_id = reserve["data"]["id"]
        ops = reserve["data"]["attributes"]["uploadOperations"]
        for op in ops:
            offset = int(op["offset"])
            length = int(op["length"])
            client.put_chunk(op, raw[offset : offset + length])
        client.request(
            "PATCH",
            f"/v1/appScreenshots/{shot_id}",
            {
                "data": {
                    "type": "appScreenshots",
                    "id": shot_id,
                    "attributes": {"sourceFileChecksum": md5_hex, "uploaded": True},
                }
            },
        )
    return f"uploaded {len(files)}"


def put_texts(client: ASCClient, loc: str, data: dict, app_info_id: str, version_id: str,
              existing_info_locs: dict, existing_ver_locs: dict) -> tuple[str, str, str]:
    """Writes the texts of one language. Returns the id of its version texts and what happened to both parts."""
    # App Info Localization (name, subtitle, privacyPolicyUrl)
    if loc in existing_info_locs:
        loc_id = existing_info_locs[loc]["id"]
        client.request(
            "PATCH",
            f"/v1/appInfoLocalizations/{loc_id}",
            {"data": {"type": "appInfoLocalizations", "id": loc_id, "attributes": data["appInfo"]}},
        )
        info_status = "updated"
    else:
        attrs = dict(data["appInfo"])
        attrs["locale"] = loc
        client.request(
            "POST",
            "/v1/appInfoLocalizations",
            {
                "data": {
                    "type": "appInfoLocalizations",
                    "attributes": attrs,
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": app_info_id}}},
                }
            },
        )
        info_status = "created"

    # Version Localization (description, keywords, promotionalText, supportUrl, marketingUrl)
    # Apple creates it on its own when a new app-info localisation is added, so look again first.
    if loc not in existing_ver_locs:
        existing_ver_locs.update({
            x["attributes"]["locale"]: x
            for x in client.get_all(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
        })
    if loc in existing_ver_locs:
        vloc_id = existing_ver_locs[loc]["id"]
        client.request(
            "PATCH",
            f"/v1/appStoreVersionLocalizations/{vloc_id}",
            {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": vloc_id,
                    "attributes": data["version"],
                }
            },
        )
        ver_status = "updated"
    else:
        attrs = dict(data["version"])
        attrs["locale"] = loc
        created_vl = client.request(
            "POST",
            "/v1/appStoreVersionLocalizations",
            {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": attrs,
                    "relationships": {
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}
                    },
                }
            },
        )
        vloc_id = created_vl["data"]["id"]
        ver_status = "created"
    return vloc_id, info_status, ver_status


def run(args: argparse.Namespace) -> int:
    meta_root = Path(args.metadata)
    store_root = Path(args.screenshots)
    if args.pictures_only:
        args.upload_screenshots = True
    payloads = collect_locale_payloads(
        meta_root,
        privacy_url=args.privacy_url,
        support_url=args.support_url,
        marketing_url=args.marketing_url,
        # Apple has no "What's New" for the first version, and wants it for every one after it.
        include_whats_new=args.version != "1.0" if args.include_whats_new is None else args.include_whats_new,
    )
    if args.locale:
        wanted = {x.strip() for x in args.locale.split(",") if x.strip()}
        payloads = {k: v for k, v in payloads.items() if k in wanted}
    if args.pictures_only:
        payloads = {k: v for k, v in payloads.items() if collect_screenshots(store_root, k)}
    if not payloads:
        print("No matching locales found.", file=sys.stderr)
        return 1

    if args.dry_run:
        print(f"DRY RUN: {len(payloads)} locale(s) for {args.bundle_id} v{args.version}")
        if args.set_categories:
            print("  Would set categories: primary=BOOKS, secondary=PRODUCTIVITY")
        if args.copyright:
            print(f"  Would set copyright: {args.copyright!r}")
        for loc, data in payloads.items():
            shots = collect_screenshots(store_root, loc) if args.upload_screenshots else {}
            shot_summary = ", ".join(f"{dt}:{len(files)}" for dt, files in shots.items()) or "none"
            print(
                f"  {loc:6s} info={sorted(data['appInfo'])} "
                f"ver={sorted(data['version'])} shots=[{shot_summary}]"
            )
        return 0

    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer_id = os.environ.get("ASC_ISSUER_ID", "").strip()
    if not key_id or not issuer_id:
        raise RuntimeError("Missing ASC_KEY_ID or ASC_ISSUER_ID environment variables")
    pem = load_p8_pem()
    client = ASCClient(lambda: make_jwt(key_id, issuer_id, pem))

    apps = client.get_all(f"/v1/apps?filter[bundleId]={urllib.parse.quote(args.bundle_id)}")
    if not apps:
        raise RuntimeError(f"App with bundleId {args.bundle_id!r} not found in App Store Connect")
    app_id = apps[0]["id"]

    app_info = pick_app_info(client.get_all(f"/v1/apps/{app_id}/appInfos"))
    app_info_id = app_info["id"]

    if args.set_categories:
        client.request(
            "PATCH",
            f"/v1/appInfos/{app_info_id}",
            {
                "data": {
                    "type": "appInfos",
                    "id": app_info_id,
                    "relationships": {
                        "primaryCategory": {"data": {"type": "appCategories", "id": "BOOKS"}},
                        "secondaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}},
                    },
                }
            },
        )
        print("Categories updated: BOOKS + PRODUCTIVITY")

    versions = client.get_all(
        f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={urllib.parse.quote(args.version)}"
    )
    if versions:
        version_obj = versions[0]
    else:
        created_v = client.request(
            "POST",
            "/v1/appStoreVersions",
            {
                "data": {
                    "type": "appStoreVersions",
                    "attributes": {
                        "platform": "IOS",
                        "versionString": args.version,
                        "releaseType": "MANUAL",
                    },
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
        )
        version_obj = created_v["data"]
        print(f"Created App Store Version {args.version} (MANUAL release)")
    version_id = version_obj["id"]

    if args.copyright:
        client.request(
            "PATCH",
            f"/v1/appStoreVersions/{version_id}",
            {
                "data": {
                    "type": "appStoreVersions",
                    "id": version_id,
                    "attributes": {"copyright": args.copyright.strip()},
                }
            },
        )
        print("Updated version copyright")

    existing_info_locs = {
        x["attributes"]["locale"]: x
        for x in client.get_all(f"/v1/appInfos/{app_info_id}/appInfoLocalizations")
    }
    existing_ver_locs = {
        x["attributes"]["locale"]: x
        for x in client.get_all(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
    }

    failures = 0
    for loc, data in payloads.items():
        try:
            if args.pictures_only:
                if loc not in existing_ver_locs:
                    raise RuntimeError("this version has no texts in this language yet, so pictures cannot be added")
                vloc_id, info_status, ver_status = existing_ver_locs[loc]["id"], "kept", "kept"
            else:
                vloc_id, info_status, ver_status = put_texts(
                    client, loc, data, app_info_id, version_id, existing_info_locs, existing_ver_locs)

            shot_statuses = []
            if args.upload_screenshots:
                for dt, files in collect_screenshots(store_root, loc).items():
                    s = upload_screenshot_set(client, vloc_id, dt, files, replace=args.replace_screenshots)
                    shot_statuses.append(f"{dt}:{s}")

            print(f"OK   {loc:6s} info={info_status} version={ver_status} shots={shot_statuses or ['skipped']}")
        except Exception as exc:
            failures += 1
            print(f"ERR  {loc:6s} {exc}", file=sys.stderr)

    return 1 if failures else 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bundle-id", default=BUNDLE_ID)
    ap.add_argument("--version", default="1.0")
    ap.add_argument("--metadata", default=str(FASTLANE_META))
    ap.add_argument("--screenshots", default=str(STORE_ASSETS))
    ap.add_argument("--privacy-url", default="")
    ap.add_argument("--support-url", default="")
    ap.add_argument("--marketing-url", default="")
    ap.add_argument("--copyright", default="")
    ap.add_argument("--locale", default="", help="Comma-separated ASC locales (default all 28)")
    ap.add_argument("--set-categories", action="store_true", help="Set Books + Productivity categories")
    ap.add_argument("--upload-screenshots", action="store_true", help="Upload iPhone 6.9\" and iPad 13\" screenshots")
    ap.add_argument("--replace-screenshots", action="store_true", help="Delete and re-upload existing screenshot sets")
    ap.add_argument("--pictures-only", action="store_true",
                    help="Only screenshots, only for the languages that have some. All texts stay as they are.")
    ap.add_argument("--include-whats-new", action=argparse.BooleanOptionalAction, default=None,
                    help="Send release_notes.txt as \"What's New\" (default: on for every --version except 1.0)")
    ap.add_argument("--dry-run", action="store_true", help="Validate and print plan without calling Apple")
    return run(ap.parse_args(argv))


if __name__ == "__main__":
    sys.exit(main())
