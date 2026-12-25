# App Store pictures

Ten connected pictures for each language and device. They are cut from one long picture: a line runs through all ten, from a tangle on a crowded page to a check mark, and phones, papers and covers cross the cuts.

```
assets/store/<language>/iphone/NN-name.png   1320 x 2868 (iPhone 6.9 in)
assets/store/<language>/ipad/NN-name.png     2064 x 2752 (iPad 13 in)
```

24 languages: `en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi`. App Store Connect has no Estonian, Latvian or Lithuanian.

## How to make them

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
