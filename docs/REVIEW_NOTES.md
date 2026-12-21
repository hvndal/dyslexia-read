# Where we stopped (2026-12-06) and the App Review notes

## Next time, in order
1. Get build 2 onto TestFlight. GitHub Actions is blocked by billing. Either:
   - Codemagic (free minutes): `codemagic.yaml` is ready; add the variable group `appstore` (see the top of that file), run `testflight`; or
   - after the GitHub billing is fixed: `gh workflow run testflight.yml -f build_number=2`.
2. App Store Connect > Version 1.0: select build 2 (build 1 has the blank-screen bug).
3. Install build 2, record the review video on the iPhone (start at app launch; sample text; press and hold a word; Listen; tap Comfort (free); open Settings > More settings > Labs and buy Plus; Listen, then Home Screen for 15 s).
4. Attach the video under App Review Information, add contact details, paste the notes below if the field is empty, Save.
5. Add for Review on Version 1.0 and on the Lagom Plus purchase, then the owner presses Submit.

Already saved in App Store Connect: listing and screenshots in 25 languages, English keywords/description, manual release, TestFlight group "Owner". Not submitted.

## App Review notes (paste into the Notes field)
```
Lagom is a reading-comfort app. It is not a medical or regulated product and makes no treatment claims.

PURPOSE AND AUDIENCE
Long or dense text is tiring for many readers, including people with dyslexia, with tired or light-sensitive eyes, or who often lose their place. Lagom shows their text as still, calm pages with roomy spacing, soft colors and a line guide, and can read it aloud with the spoken word highlighted.

SETUP AND MAIN FEATURES (no account, login or sample files needed)
1. On first launch choose a starting look, then open a sample text in the library.
2. "Line up" / "Line down" move the reading bar; "Previous" / "Next" turn the page.
3. Press and hold a word to hear it and see it large.
4. Tap "Listen" to hear the page.
5. Add your own text by pasting it, importing a file, or Share > "Send to reader" from another app.

PAID FEATURES
Lagom Plus is a one-time non-consumable purchase (com.lagomreader.app.plus). Tapping a Plus feature (for example "Comfort off" at the top of the reader) shows an offer on the same screen with the price, "Unlock", "Restore purchase" and "Not now". The full list is also under Settings and in the library.
Free: reading, rulers, page colors, spacing, paste and .txt/.md import, read-aloud up to 1.25x.
Plus: EPUB/PDF import, shared texts beyond the first 3, fetch from link, background and Lock Screen listening, sleep timer, faster speech, Personal Voice, Labs.
Text already in the library is never locked.

BACKGROUND AUDIO (why the audio background mode is declared)
Read-aloud continues in the background with Lagom Plus. Buy Plus, open a text, tap "Listen", then go to the Home Screen: the voice keeps reading, with Now Playing controls. Without Plus the voice pauses.

EXTERNAL SERVICES
Apple In-App Purchase, and Apple's on-device frameworks (speech synthesis including Personal Voice, Vision text recognition for shared screenshots, the system dictionary). Optional "Fetch from link (online)" runs only when the user taps it: it downloads the text of that one public page over HTTPS, or a public X post through X's oEmbed. It is not a browser. No analytics, ads, AI services, accounts or servers of our own.

REGIONAL DIFFERENCES
None. The app works the same in every region. The interface is translated into 27 languages.

THIRD-PARTY MATERIAL
One sample is an excerpt from Alice's Adventures in Wonderland (public domain). The bundled fonts Atkinson Hyperlegible, Lexend and Literata are under the SIL Open Font License. Files a user imports stay on their device and are not shared with others.
```
