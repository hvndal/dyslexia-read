# Version 1.2: what to do, and the App Review notes

Version 1.1 is live in the App Store. Version 1.2 (this branch) is written and checked on Linux; it has **not** been built for iOS yet.

## In order
1. Codemagic, workflow `check`: core tests, words, books, simulator build. Fix what the compiler still finds.
2. Codemagic, workflow `testflight`. Install it **over** the version from the App Store, not on an empty phone. Check that every text, its
   place, the settings and Lagom Plus are still there (docs/CONTRACT-R5.md section 0).
3. On the phone, look at: scrolling a long book, Liquid Glass bars, the 14 fonts, all sounds with headphones, "Scan a page", a study
   session with the phone locked, a PDF with "Put back", and buying Plus from a PDF, a sound and the Lock Screen page.
4. **Change the live privacy page before 1.2 is released** (docs/PRIVACY.md; the page is not made from this repository). It says today that the
   app does not use the camera and does not ask for photos. 1.2 does, for "Scan a page".
5. Codemagic, workflow `store-pictures`: real screens in the connected frames. Look at them, then upload.
6. App Store Connect: version 1.2 and its texts, "What's New" included: `python3 tools/aso/asc_upload.py --version 1.2`
   (add `--dry-run` to see the plan first; keys as in docs/WHERE_IS_WHAT.md). Then the review notes below and a new review video
   if asked for. The owner presses Submit.

## App Review notes (paste into the Notes field)
```
Lagom is a reading-comfort app. It is not a medical or regulated product and makes no treatment claims.

PURPOSE AND AUDIENCE
Long or dense text is tiring for many readers, including people with dyslexia, with tired or light-sensitive eyes, or who often lose their place. Lagom shows their text as calm pages with roomy spacing, soft colors and a line guide, and can read it aloud with the spoken word highlighted. Pages can be turned or scrolled.

SETUP AND MAIN FEATURES (no account, login or sample files needed)
1. On first launch answer a few optional questions ("Skip" works on every step), then open a free picture book.
2. "Line up" / "Line down" move the reading guide; "Previous" / "Next" turn the page. In the reader, Settings > Scroll changes to scrolling.
3. Press and hold a word to hear it and see it large.
4. Tap "Listen" to hear the page.
5. Study (from the library) starts a reading timer with breaks and an optional quiet sound. Notifications are asked for only when a session with a break starts.
6. Try shows two pages, and the reader keeps the easier one. It is a comfort choice, not a test of the person. No result leaves the device.
7. Add your own text by pasting it, importing a file, scanning a page, or Share > "Send to reader" from another app.

PAID FEATURES
Lagom Plus is a one-time non-consumable purchase (com.lagomreader.app.plus). Tapping a Plus feature (for example a PDF under "Add a text") shows an offer on the same screen with the price, "Unlock", "Restore purchase" and "Not now". Features that need Plus carry a small "Plus" tag before the tap. The full list is at the top of Settings.
Free: reading by pages or scrolling, 14 fonts, reading guides, page colors, comfort filter, spacing, all picture books, the study timer with four kinds of noise, Try, search and saved places, paste and .txt/.md import, read-aloud up to 1.25x.
Plus: EPUB/PDF import, scanning a page, eight more sounds, shared texts beyond the first 3, fetch from link, background and Lock Screen listening, sleep timer, faster speech, Personal Voice, Labs.
Text already in the library is never locked.

BACKGROUND AUDIO (why the audio background mode is declared)
Read-aloud continues in the background with Lagom Plus. Buy Plus, open a text, tap "Listen", then go to the Home Screen: the voice keeps reading, with Now Playing controls. Without Plus the voice pauses. A study sound the user started keeps playing until the session ends.

CAMERA AND NOTIFICATIONS
"Scan a page" (Lagom Plus) uses the camera, or one photo the user picks in Apple's photo picker. The words are read on the device with Vision; the picture is not kept and not sent. Local notifications only say that a break or the reading time is over.

EXTERNAL SERVICES
Apple In-App Purchase, and Apple's on-device frameworks (speech synthesis including Personal Voice, Vision text recognition for shared screenshots, the system dictionary). Optional "Fetch from link (online)" runs only when the user taps it: it downloads the text of that one public page over HTTPS, or a public X post through X's oEmbed. It is not a browser. No analytics, ads, AI services, accounts or servers of our own.

REGIONAL DIFFERENCES
None. The app works the same in every region. The interface is translated into 27 languages.

THIRD-PARTY MATERIAL
The free picture books use public domain and CC0 works, US government photos, and a few pictures under CC BY 4.0; every book shows its credits. The bundled fonts are under the SIL Open Font License, and Luciole under CC BY 4.0; the licenses are under Settings > Help and research. Files a user imports stay on their device and are not shared with others.
```
