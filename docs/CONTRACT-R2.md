# Contract revision 2 (overrides docs/CONTRACT.md where they differ)

New direction from the owner (2026-12-03): latest iOS SDK, optional Liquid Glass, a whiter and creamier
page, a Scandinavian-minimal "reader" look, major assets from Figma, and all Latin-script languages.
Everything in docs/CONTRACT.md still applies (file ownership, hard UI rules, zero motion, privacy,
medical wording) unless stated here. Read it first, then this file.

## 1. Platform and build
- Build with the **iOS 26 SDK (Xcode 26, Swift 6.2 compiler)**. Deployment target stays **iOS 17.0**.
  Swift language mode stays 5.9 (no strict-concurrency migration work).
- Anything iOS 26 only is wrapped as `#if compiler(>=6.2)` ... `if #available(iOS 26.0, *) { ... } else { fallback }`
  so the code still compiles with older toolchains and runs on iOS 17+.
- CI runner: macOS with Xcode 26 (lead owns `.github/`).

## 2. Liquid Glass (static chrome only, user can turn it off)
- One helper owns it: `DyslexiaRead/App/Glass.swift` (agent "shell"):
  `extension View { func chromeGlass<S: Shape>(_ theme: Theme, enabled: Bool, in shape: S) -> some View }`
  and `ChromeGlassButtonStyle`. On iOS 26 with `enabled == true` it applies `.glassEffect(.regular, in: shape)`;
  otherwise it draws the solid fallback: `theme.surface` fill plus a 1 pt hairline (`theme.borderColor`).
- Allowed only on **controls and bars** (reader top bar, reader bottom control bar, library add button,
  settings Done button). Never behind reading text, never on the page, never tinted with a saturated colour.
- Forbidden: `.interactive()`, `GlassEffectContainer` morphing, `glassEffectID`, `glassEffectUnion`,
  `.buttonStyle(.glass)` variants that animate, any `.animation`/transition. Glass must stay a static material.
- New setting `ReaderSettings.glassChrome: Bool` (default **true**). Settings screen has a toggle
  "Liquid Glass bars" with the hint "Static, never animated. Turn off for a flat page." The system's
  Reduce Transparency setting is honoured automatically; also fall back to solid when
  `UIAccessibility.isReduceTransparencyEnabled`.

## 3. Palette: whiter, creamier, still never pure white
`Theme.all` becomes `[cream, oat, softDark, warmDark]`. `cream` is the new default.
```
cream   "Soft cream"  bg 0xF8F4EA text 0x1F1F1F muted 0x4F4A41 surface 0xF0EADD bar 0xE6DCC2 speak 0xEBD9A8 accent 0x6B4423 accentText 0xF8F4EA
oat     "Oat"         bg 0xEFE8D8 text 0x1F1F1F muted 0x4A453D surface 0xE6DECB bar 0xDACDAE speak 0xE1CD98 accent 0x5B3A1E accentText 0xEFE8D8   (lower glare)
softDark, warmDark unchanged
```
Light themes: text:bg >= 7, every labelled pair >= 4.5, never 0xFFFFFF. The icon, launch colour and accent colour
should follow the new cream (launch light = 0xF8F4EA, accent light = 0x6B4423).

## 4. Design language: "Nordic reader"
Calm, airy, typographic. Think a well-set paperback, Scandinavian stationery, not an app dashboard.
- **Type-led.** Titles (screen titles, document titles, onboarding headline) in **Literata** (bundled serif);
  all labels, buttons and controls in **Atkinson Hyperlegible**. Sentence case. Left aligned. Generous leading.
  Use `ChromeFont` (extend it with a `serifTitle(...)` and `label(...)` helpers that scale with Dynamic Type).
- **Hairlines, not boxes.** Separate content with 0.5-1 pt rules in `theme.borderColor`. No drop shadows, no
  gradients, no cards with heavy fills. At most one quiet panel style (surface fill, 10 pt radius) for grouped controls.
- **Space.** 8 pt grid. Screen margins 24 pt (iPhone), 56 pt (iPad); reading column centred. Large vertical rhythm
  between sections (32 pt).
- **Colour.** Oat/birch neutrals, ink text, ONE accent (oak brown on light, sand on dark). Selected state is shown
  by a labelled check or underline plus weight, never by colour alone.
- **Library** is a typographic list: serif title, muted one-line meta (words, percent), a hairline thin progress
  tick under the title (a 2 pt line, no animation). No thumbnails.
- **Illustrations**: three minimal 1.5 pt line drawings exported from Figma (see section 6), template-rendered
  (tinted by `theme.mutedColor`).
- **Icons**: SF Symbols only where a text label sits next to them; never icon-only buttons.

## 5. Localisation: all Latin-script languages we can do well
Source language `en`. UI locales (Latin script): `en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt`.
- One String Catalog: `DyslexiaRead/Resources/Localizable.xcstrings` (agent "i18n", later). Keys are the English source text
  (Apple default) except for the core-provided labels below, which use explicit keys.
- Code rules for every UI file (reader, settingsui, shell now; i18n will verify):
  * user-visible text is a string literal passed to SwiftUI (`Text("Next page")`, `Button("Done")`, `Label`, `Toggle`,
    `.accessibilityLabel("...")`) or `String(localized: "...")`. Never build sentences by concatenation; use
    interpolation (`Text("\(count) words")`) which becomes `%lld words` in the catalog.
  * no user-visible English inside DRCore except the English fallbacks that exist today.
  * Core-provided labels are looked up by explicit key in the app: `theme.<id>.name`, `theme.<id>.blurb`,
    `preset.<id>.name`, `preset.<id>.blurb`, `ruler.<rawValue>.label`, `ruler.<rawValue>.blurb`, `calibration.caveat`.
    Add small helpers in `DyslexiaRead/App/Localized.swift` (agent "shell"), for example
    `extension Theme { var localizedName: LocalizedStringKey }`, so views never show the raw English from DRCore.
  * Numbers and dates use `Text(value, format: ...)`, never string concatenation.
- Content languages (samples and calibration passages): `es fr de it pt nl sv pl tr`. API (lead wrote it, do not change):
  `LocalizedContent.samples(for:)`, `LocalizedContent.passages(for:)`, falling back to English. Library seeds samples from
  `Locale.current.language.languageCode`. Calibration shows an honest note when passages are in English because the
  device language has none ("Passages are in English" key `calibration.englishNote`).
- Right-to-left is out of scope (no RTL locales in this set).
- Fonts must cover each language's alphabet (Vietnamese, Turkish, Polish, Hungarian, Czech, Romanian etc.).
  Agent "fonts" reports gaps; the reader falls back per glyph through the system.

## 6. Assets from Figma and Adobe
Figma file key **be00zdrpIVzzQCDzI8Ebr0** ("Dyslexia Read", already created by an earlier run; inspect it with get_metadata and
rebuild or restyle it to the Nordic direction). Deliverables land in `assets/figma/`, `assets/icon/` and `DyslexiaRead/Resources/Assets.xcassets/`:
- App icon on a creamy ground (see 7), 1024 px opaque, dark and tinted variants.
- Three template-rendered line illustrations as SVG imagesets: `IllustrationOnboarding`, `IllustrationEmptyLibrary`,
  `IllustrationFinish`.
- PNG exports of the key screens and a store-screenshot starter (6.9 in iPhone 1320x2868, 6.5 in 1284x2778 and iPad 13 in 2064x2752)
  in `assets/store/`, composed in Figma and/or Adobe Express. Use Adobe tools where they work; say plainly where they do not.
  Adobe Fonts are for marketing assets only, never embedded in the app.

## 7. Icon refresh
Creamy ground 0xF8F4EA, an open book drawn with two ink-brown (0x3A2A1A) hairline pages and ONE soft band (0xE6DCC2 darker 0xDACDAE) behind a
single text line. Minimal, lots of air. Dark variant: espresso ground 0x2A2622 with cream lines. Tinted variant: neutral greys.
No pure white, no pure black, no alpha, no letters.
