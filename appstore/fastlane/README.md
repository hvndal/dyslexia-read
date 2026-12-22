# fastlane metadata (generated)

Made by `python3 tools/aso/to_fastlane.py` from `appstore/final/` (which `tools/aso/render.py` writes). Do not edit these
files by hand; change `appstore/metadata/<locale>/` and render again.

Brand: Lagom, name pattern B. 28 store localisations. Every file is the exact field value (no trailing newline).

## Before you run `fastlane deliver`
1. TODO (owner): fill `support_url.txt` (required by App Store Connect) and, if you want one, `marketing_url.txt` in every folder.
   They are empty on purpose. An empty file is uploaded as an empty value, so write the URL or delete the empty file.
   Also decide the copyright line and the privacy policy URL (not part of these files).
2. TODO (owner): native-speaker review of every translated folder (all translations are machine-written).
3. App Store Connect may not accept "What's New" (`release_notes.txt`) for a first version 1.0. Check; if it is rejected,
   delete the `release_notes.txt` files for the first submission and keep them for 1.1.
4. Check the field limits in App Store Connect once; Apple changes them. `tools/aso/check_limits.py` and `render.py` use
   name 30, subtitle 30, keywords 100, promotional text 170, description 4000, what's new 4000.
5. Screenshots, the build and the review information are not part of this folder (see docs/APP_STORE_LISTING.md).

## Example (verify the flags against the fastlane version you use)
```
fastlane deliver --metadata_path appstore/fastlane/metadata --skip_binary_upload --skip_screenshots --skip_app_version_update
```
Do not use `--submit_for_review` until the owner has reviewed everything.

## Locales without a store localisation
- `et`: skipped, no App Store Connect localisation known (verify). The files stay in `appstore/final/et/` and in `appstore/listing.csv`.
- `lv`: skipped, no App Store Connect localisation known (verify). The files stay in `appstore/final/lv/` and in `appstore/listing.csv`.
- `lt`: skipped, no App Store Connect localisation known (verify). The files stay in `appstore/final/lt/` and in `appstore/listing.csv`.
