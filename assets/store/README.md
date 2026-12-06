# Store screenshots: how they are made and how to swap the brand and store URL

Source of truth: the Figma file `be00zdrpIVzzQCDzI8Ebr0`, page **Store art** (`35:70`). Each PNG below is one frame
exported at 1x from that page. The frames are opaque (no alpha), Cream white ground, captions in Literata.

## Files

| Path | Size | Notes |
|---|---|---|
| `<locale>/NN-name.png`, locales `en es fr de it pt-BR` | 1320 x 2868 (6.9 in iPhone) | 5 screens: `01-reading-page`, `02-gray-bar`, `03-comfort-filter`, `04-listen`, `05-share` |
| `en/ipad/NN-name.png` | 2064 x 2752 (13 in iPad) | same five screens, English only |

Captions come from `appstore/metadata/<locale>/screenshot_captions.txt` (line N is screen N), so they match the store listing.
Figma sections are named `Export 6.9in <locale> (01-03)`, `(04-05)` and `Export row: 13in en (...)`; frame names are
`Store 6.9in <locale> NN: <name>`.

## The two small text layers

Every store frame carries the same two editable layers in its bottom corners, so the app name stays subtle:

| Layer name | Where | Content | Style |
|---|---|---|---|
| `brand` | bottom left | `Lagom` (the store name is "Lagom: Reading Aid") | Literata, 85% opacity |
| `store-url` | bottom right | `{{STORE_URL}}` placeholder | Atkinson Hyperlegible, 32 px, 35% opacity |

## Swap the brand name or the store URL

1. Open the Figma file, page **Store art**.
2. Select all frames, then Edit > Select all matching layers (or search the layers panel for `brand` / `store-url`).
   With the Figma plugin API: `figma.currentPage.findAll(n => n.name === 'store-url')`, then load the font
   (`Atkinson Hyperlegible Regular`) and set `characters`. Do the same for `brand` with Literata.
3. Replace `{{STORE_URL}}` with the published link (for example `apps.apple.com/app/id...`), or clear the text and hide
   the layer if the store link should not appear. Keep it at 35% opacity and 32 px so it stays quiet; a long URL still
   fits at 32 px on the 6.9 in frames, but check the iPad frames too.
4. Re-export: select a frame in the Export panel (PNG, 1x) or ask the agent to run `download_assets` per frame node.
   Save as `assets/store/<locale>/NN-name.png`. Check the result is opaque RGB with Pillow (`Image.open(f).mode == 'RGB'`).
5. App Store Connect needs 1320 x 2868 for 6.9 in iPhone and 2064 x 2752 for 13 in iPad. Do not scale the files.

Until the app is published, leave `{{STORE_URL}}` in place. It is a placeholder, not a real address.

## Rules these screenshots follow

No pure white or black (checked: zero `#FFFFFF` or `#000000` pixels in every PNG). No medical claims in captions. All
screen content is English sample text (the Alice excerpt); only the captions are translated. Screens come from the same
Figma frames as `assets/figma/screens/` (see `docs/DESIGN.md` for node IDs).
