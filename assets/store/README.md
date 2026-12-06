# Store screenshots (Lagom, CONTRACT-R4)

Source of truth: the Figma file `be00zdrpIVzzQCDzI8Ebr0`, page **Store art** (`35:70`). Every PNG here is one frame from
that page exported at 1x, then flattened to opaque RGB. Made by agent "figma7" on 2026-12-05. These replace the
five-screen R3 set (deleted).

## Files

```
assets/store/<locale>/iphone/NN-name.png   1320 x 2868 (6.9 in iPhone), locales en es fr de it pt-BR, 6 each
assets/store/en/ipad/NN-name.png           2064 x 2752 (13 in iPad), English, 2
assets/store/en/duo/NN-name.png            2007 x 2853 (iPhone Duo inner display, unfolded), English, 2
```

| File | What it shows | Caption (en) |
|---|---|---|
| `iphone/01-reading-page.png` | Reader on the Peach page, 21 pt Atkinson Hyperlegible, relaxed spacing, gray bar on one line | line 1 of the captions file |
| `iphone/02-comfort-filter.png` | Reader with the Comfort filter on (Comfort: cream white mode): soft tint, gentle focus band, static grain | line 3 |
| `iphone/03-listening.png` | Reader while listening: soft sentence band (speak at 40%) plus the steady word mark; bar with Back 5 s, Pause, Speed | line 4 |
| `iphone/04-hear-a-word.png` | Word card after press and hold: the word large, "sis · ter", Say it again, Look up, Close (Oat page) | provisional, see below |
| `iphone/05-share-import.png` | Library: Paste text, Open a file, Fetch from link (online), note on the Share sheet, three documents | line 5 |
| `iphone/06-lagom-plus.png` | Lagom Plus screen: what stays free, what Plus adds, one-time unlock, Restore, Family Sharing. No price is printed (the App Store shows it) | provisional |
| `ipad/01-reading-page.png` | iPad reader, Peach, 560 pt column, gray bar | line 1 |
| `ipad/02-listening.png` | iPad reader listening, sentence band and word | line 4 |
| `duo/01-two-page-spread.png` | Unfolded two-page spread, Peach, gray bar on the right page | line 1 |
| `duo/02-comfort-filter.png` | Same spread with the Comfort filter and gentle focus | line 3 |

Captions come from `appstore/final/<locale>/screenshot_captions.txt` (owned by the aso agent). That file has 5 lines; this
set uses lines 1, 3, 4 and 5. Line 2 ("A gray bar marks your line") has no screen of its own now (the gray bar is visible in
screen 01). **Captions for screens 04 and 06 are provisional, written by figma7** (40 characters or fewer, no condition or
claim words) until aso adds them to the captions file:

| Locale | 04 hear-a-word | 06 lagom-plus |
|---|---|---|
| en | Press and hold a word to hear it | Free to read. Plus is one purchase |
| es | Mantén pulsada una palabra para oírla | Gratis. Plus es un pago único |
| fr | Appuyez sur un mot pour l’entendre | Gratuit. Plus, c’est un achat unique |
| de | Wort gedrückt halten und anhören | Gratis. Plus ist ein einmaliger Kauf |
| it | Tieni premuta una parola per sentirla | Gratis. Plus è un acquisto unico |
| pt-BR | Toque e segure uma palavra para ouvir | Grátis. O Plus é uma compra única |

If the captions file changes, edit the `Caption` layer of each frame and re-export.

## UI text inside the shots

Only the caption is translated. **The app UI inside every non-English screenshot is the English design mockup** (English
labels, the Alice excerpt), not the localized app. Once the app builds, real-UI screenshots captured from the app in each
language (for example with `fastlane snapshot` on a simulator) should replace these files; keep the same names and sizes.

## The two brand layers

Every frame has two small editable text layers in the bottom corners:

| Layer name | Where | Content | Style |
|---|---|---|---|
| `brand` | bottom left | `Lagom` (store name "Lagom: Reading Aid") | text style `Store/Brand` (Literata), 85% opacity |
| `store-url` | bottom right | `{{STORE_URL}}` placeholder, faint | text style `Store/URL` (Atkinson Hyperlegible 32 px), 35% opacity |

## Swap the brand or the store URL

1. Open the Figma file, page **Store art**. Sections: `R4 Store 6.9in <locale>` (6 frames each), `R4 Store 13in en`,
   `R4 Store Duo inner en`. Frame names: `Store 6.9in <locale> NN-name`, `Store 13in en NN-name`, `Store Duo inner en NN-name`.
2. Find the layers: layers panel search for `store-url` / `brand`, or with the Plugin API
   `figma.currentPage.findAll(n => n.name === 'store-url')`, load `Atkinson Hyperlegible Regular` (Literata Regular for
   `brand`), then set `characters`.
3. Replace `{{STORE_URL}}` with the published short link (for example `apps.apple.com/app/id...`), or hide the layer.
   Keep 35% opacity and 32 px. After changing the text, right-align it again on the frame margin (iPhone x end 1166,
   iPad 1754, Duo 1721).
4. Re-export each frame as PNG at 1x (Export panel, or the agent's `download_assets` on the frame node), flatten to RGB
   (`Image.open(f).convert('RGB').save(f)`), and save at the same path. Do not scale: App Store Connect expects these
   exact sizes.

Leave `{{STORE_URL}}` until the app is live. It is a placeholder, not an address.

## Checks run on this set (2026-12-05)

- Sizes: 36 iPhone files 1320 x 2868, 2 iPad 2064 x 2752, 2 Duo 2007 x 2853; all mode RGB (exports had a fully opaque alpha
  channel, which was dropped).
- Zero `#FFFFFF` and zero `#000000` pixels in all 40 files (Pillow + numpy count). A first export of screen 04 had white
  pixels from an unfilled auto-layout row; fixed in Figma and re-exported.
- Contact sheets of the English set, a mixed-language set and the iPad/Duo set: captions fit on two lines, no overlaps.
- Text audit of the Store art page: no condition names, no treatment claims.
- The Peach frames use the Theme.swift peach values (bar E2C4A0, speak E7C79A, accent 6B3A1C).

The Duo frame is a design guess at an unfolded inner display (2007 x 2853 at 2.3x = a 872 x 1240 pt canvas). Check the
size against Apple's published screenshot specs before upload.

## Open: in-app purchase disclosure (App Review 2.3.2)

Screens 02 (Comfort filter), Duo 02 and parts of 05 (Share sheet saves, EPUB/PDF, fetch from a link) show Lagom Plus
features. As of 2026-12-05 the `appstore/final/*/description.txt` files do not mention Lagom Plus (the French ones match
"plus" only as an ordinary word). The aso agent should add a line saying which features need Lagom Plus. Fallback if
review flags it: add a small "Lagom Plus" tag to those frames and re-export.
