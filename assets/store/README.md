# App Store pictures

Ten connected pictures for each language and device. They are cut from one long picture: a line runs through all ten, from a tangle on a crowded page to a check mark, and phones, papers and covers cross the cuts.

```
assets/store/<language>/iphone/NN-name.jpg          1320 x 2868 (large iPhone: Pro Max, Plus, Air)
assets/store/<language>/iphone-medium/NN-name.jpg   1206 x 2622 (medium iPhone: the same pictures, smaller)
assets/store/<language>/ipad/NN-name.jpg            2064 x 2752 (iPad 13 in)
```

The App Store's creative assets, shown from iOS 27 (all optional):

```
assets/header/<language>.png      3840 x 1646   header of the product page
assets/search/<language>.jpg      3840 x 2560   search result; without it the first three screenshots show
assets/universal/<language>.png   5244 x 2950   one picture for both, and where Apple features apps
```

Upload the screenshots with the GitHub workflow `appstore-upload` (dry run off, upload and replace screenshots on). Upload the creative assets by
hand: App Store Connect > the app > Asset Library > + > Upload Creative Assets.

24 languages: `en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi`. App Store Connect has no Estonian, Latvian or Lithuanian.

## How to make them

**GitHub Actions, workflow `screenshots`** (free while the repository is public): leave the languages empty for all 24, unpack all `shots-...` artifacts into one
folder, then

```bash
node tools/screenshots/carousel.js --shots FOLDER --jpeg --medium
node tools/screenshots/views.js --shots FOLDER
```

**Codemagic, workflow `store-pictures`** (start it by hand):

1. Languages: `en` for a first look, `all` for the real thing.
2. It builds the app, opens every screen in the iPhone and iPad simulator, takes the screenshots and makes the pictures. They are under Artifacts, in `store-pictures.zip`.
3. Look at them. If they are right, start it again with **upload** on. It then replaces the pictures of this version in App Store Connect. It changes no text and submits nothing.

By hand, with screenshots you already have:

```bash
node tools/screenshots/carousel.js --shots build/shots --locale en,de
node tools/screenshots/carousel.js --check        # do the words fit in every language?
```

## What is where

| | |
|---|---|
| Words on the pictures | `appstore/final/<language>/screenshot_captions.txt`: 20 lines, always a title and then the line under it |
| Layout, colors, line, covers | `tools/screenshots/carousel.js` |
| Which screens are opened, and how | `DyslexiaRead/App/ShotMode.swift` (only in Debug builds, it can never ship) |
| Taking the screenshots | `tools/screenshots/shoot.sh` |

| Picture | Screen (`-LagomShot`) |
|---|---|
| 1 Crowded page | no screen: a drawn page with small letters |
| 2 Now it's calm | `reading` |
| 3 Or just listen | `listening` |
| 4 Open a PDF | `report`, the page after opening a PDF |
| 5 Pages or scroll | `reading` and `scroll` |
| 6 Picture books | `gallery` |
| 7 Study | `study` |
| 8 Which page is easier? | `compare` |
| 9 Soft at night | `dark` |
| 10 Yours alone | `library` |

## Apple's rules we keep

- The screens are real screenshots of the app (2.3.3). Words and drawings around them are allowed.
- No price on a picture (2.3.7). A picture of something that belongs to Lagom Plus says so (2.3.2): picture 4.
