# Contract revision 3 (overrides CONTRACT.md and CONTRACT-R2.md where they differ)

Owner direction (2026-12-03, late): general reading-comfort app, NOT a medical device. iOS only
(Safari extension and Android are deferred; Expo/React Native only if the owner later says "go").
Read CONTRACT.md, CONTRACT-R2.md, then this file, then docs/RESEARCH.md and docs/COMFORT.md.

## 1. Whiter, creamier default page
`Theme.all = [creamWhite, cream, oat, softDark, warmDark]`. New default `creamWhite`
(id "creamWhite", name "Cream white"): bg 0xFBF8F0, text 0x1F1F1F, muted 0x4F4A41, surface 0xF3EEE2,
bar 0xE9DFC6, speak 0xEEDDB0, accent 0x6B4423, accentText 0xFBF8F0, light theme (text:bg >= 7, all labelled
pairs >= 4.5, never 0xFFFFFF). `cream` ("Soft cream", 0xF8F4EA) stays as the softer option, `oat` for low glare.
Why not pure white: pure white is about 21:1 against black text, which is the glare the research warns about, and
bright pages are the first thing light-sensitive eyes complain about. Cream white is as close to white as we go.
ReaderSettings default themeId becomes "creamWhite"; preset Balanced uses it. Launch colour light 0xFBF8F0.

## 2. Comfort filter (the "visual snow" aid, neutral wording, one-tap on/off)
Goal: ONE quick toggle that applies a saved bundle of comfort measures and can be switched back, instantly.
Copy never names a condition. Label in the app: "Comfort filter". Hint: "A calmer page: soft tint, a little dimmer,
fine static grain, a gentle focus band. Some people find it easier on tired or light-sensitive eyes. Not a medical
treatment." Evidence label: Experimental (no study of this bundle while reading; tints have small clinical reports
for light sensitivity, no reliable benefit for reading difficulty).
DRCore (agent "core4"):
```swift
public enum ComfortTint: String, Codable, CaseIterable, Sendable { case none, rose, amber
    public var color: UInt32 { get }   // rose 0xE9B8B0 (pale salmon), amber 0xEFD29C, none 0 }
public struct ComfortFilter: Codable, Equatable, Sendable {
    public var tint: ComfortTint            // default .rose
    public var tintStrength: Double         // 0...0.35, default 0.16
    public var dim: Double                  // 0...0.25 page dimming, default 0.06 (light themes only; dark themes ignore dim)
    public var grain: Bool                  // default true
    public var grainOpacity: Double         // 0.02...0.05, default 0.03
    public var gentleFocus: Bool            // default true (ruler becomes .lightbox)
    public var extraLineHeight: Double      // 0...0.15, default 0.05
    public init()   // tolerant Codable
    public mutating func sanitize(for theme: Theme)   // clamps so text:bg stays >= 7 (light) / dark band kept
}
extension Theme { public func applying(_ f: ComfortFilter) -> Theme }  // bg/surface/bar/speak mixed toward tint then dimmed; text/muted/accent unchanged; contrast guaranteed >= 4.5 on every labelled pair
extension ReaderSettings {
    public var comfortOn: Bool            // default false
    public var comfort: ComfortFilter
    public func effective() -> ReaderSettings   // returns settings as the reader should draw them (tinted theme colours are exposed via effectiveTheme)
    public var effectiveTheme: Theme { get }    // theme.applying(comfort) when comfortOn else theme
}
```
`effective()` when `comfortOn`: ruler = .lightbox if gentleFocus (dim re-clamped), grain = comfort.grain, grainOpacity = comfort.grainOpacity,
lineHeight = min(Typo.lineHeight.upperBound, lineHeight + extraLineHeight). It never mutates stored settings, so turning the filter off restores
the user's exact setup. App code draws everything from `settings.effective()` and `settings.effectiveTheme`.

## 3. Text with accents and other scripts (French and friends)
DRCore (core4): `TextModel.blocks` normalises imported text to NFC (decomposed accents become single characters), removes zero-width
space/BOM (U+200B, U+FEFF) and soft hyphens, keeps ZWJ. French punctuation spacing: NBSP and U+202F before ? ! : ; » and after « stay glued
to their neighbouring word (no stray one-character "words" for highlighting). `WordLookup` (public enum): `core(_ token:) -> String` strips
surrounding punctuation and quotes (« » " ' ‘ ’ “ ” ( ) [ ] . , ; : ! ? … ¿ ¡ and NBSP); `parts(_ token:) -> [String]` splits elisions at
apostrophes ("l’école" -> ["l’", "école"], "aujourd’hui" stays whole, "qu’il" -> ["qu’", "il"]) and hyphenated compounds
("c’est-à-dire" -> ["c’", "est", "à", "dire"] for display only). `AccentSupport.minLineHeight(forLanguage:) -> Double` (1.5 default; 1.55 for
fr es pt it ca ro; 1.6 for pl cs sk hu hr tr lv lt et; 1.65 for vi) so stacked diacritics never touch the line above; the reader uses
max(settings.lineHeight, minLineHeight) only when that is allowed by Typo.lineHeight (raise the upper bound to 1.8 and letterEm upper bound to 0.2
per the second research brief: letter spacing +0.12 to +0.20 em is the recommended range for expanded text; keep wordSpacing coupling tests green).
Language of a document: app side uses NaturalLanguage NLLanguageRecognizer on the first 1000 characters (reader already does); expose in
Reader as `DocumentLanguage`.

## 4. Hear a word (the friction fix for b/d and similar mix-ups)
Long-press (0.35 s) on any word in the reader opens the Word card instantly (no animation) in the strip area above the controls:
the word large (reader font, 2x size), syllable-style split using Core Foundation hyphenation for the document language
(`CFStringGetHyphenationLocationBeforeIndex` with a CFLocale; fall back to no split), it is spoken once automatically with the current voice
(stopping page listening first), buttons "Say it again" and "Close". No dictionary lookups, no network. The word card never changes the
page or ruler. Single taps keep their page-turn zones. VoiceOver custom action "Hear word at line". A first-use hint "Press and hold a word to hear it"
shows once in the reader strip.

## 5. Listening upgrades
- Paste screen: "Listen now" saves the text and opens the reader already listening (`AppModel.listenOnOpen: Bool`, set by Library, consumed by the reader).
- Personal Voice: `AVSpeechSynthesizer.requestPersonalVoiceAuthorization` on demand (a Settings row "Use my own voice (Personal Voice)",
  with an explanation that it is recorded on this phone in iOS Settings and stays on it); personal voices (`voiceTraits.contains(.isPersonalVoice)`)
  appear in the voice list when authorised. Reader `VoiceCatalog` (reader agent) owns voice lookup, quality ordering (premium > enhanced > default)
  and personal voices; Settings uses it. No network voices, no cloning of other people.
- Optional online voices (for example ElevenLabs) are deferred. Not in this round.

## 6. Optional fetch from a link (online, only when the user taps)
Shared Facebook or X posts usually arrive as a link only. Facebook blocks apps from reading posts and needs a login; we do not try. Public web
articles and public X posts can be fetched on request.
- DRCore (agent "core5"): `ArticleExtractor.extract(html:url:) -> (title: String, text: String)?` Foundation-only readability-style extractor (drops
  script/style/nav/header/footer/aside/form/comments, prefers article or the densest text block, headings -> "## ", entities decoded, whitespace
  collapsed, boilerplate lines dropped, 5 MB cap), `OEmbedParser.postText(json: Data) -> (author: String?, text: String)?` for X oEmbed responses,
  `LinkKind.classify(_ url: URL) -> .xPost / .facebook / .article / .unsupported` and `LinkKind.oEmbedURL(for:)`. InboxItem gains optional `url: String?`
  and `kind` (text or link) with tolerant decoding. Linux-tested with fixtures.
- App (agent "library3"): the share extension saves a link-only share as a pending link. The library shows a quiet "Links waiting" section with
  host name, buttons "Fetch text (online)" and "Remove". Paste screen has a field/button "Fetch from link (online)". Fetching uses an ephemeral URLSession,
  https only, 15 s timeout, 5 MB cap, no cookies, no custom headers beyond a generic user agent, no background fetching, never automatic. Facebook:
  show 'Facebook does not let apps read posts. Copy the text or share a screenshot instead.' Result becomes a normal Document. Errors inline.
  This is the ONLY network use in the app. Update hard rule 5: "No network calls except a fetch the user explicitly taps; no analytics; no accounts".
  docs/PRIVACY.md documents it, and the App Store privacy answer stays "Data not collected".

## 7. Name, ASO and store art
Agent "aso" researches names and writes docs/ASO.md and appstore/metadata/<locale>/{name,subtitle,keywords,description,promotional_text,release_notes}.txt
for the 27 UI locales (App Store limits: name 30, subtitle 30, keywords 100 characters, promotional text 170, description 4000). Local search terms for
"dyslexia" and sensitive-eyes reading are allowed in keywords and the audience line; no treatment claims. The aso agent picks ONE brand name after
collision checks with the public iTunes Search API (curl https://itunes.apple.com/search?term=...&entity=software&country=us, also ca gb au) and states
the evidence. The lead then renames. App Store screenshots carry the app name subtly (small wordmark in a corner) and a placeholder for the store link
(`{{STORE_URL}}` rendered once the app is published).

## 8. File ownership this round
```
Packages/DRCore/Sources/DRCore/{Theme,ReaderSettings,TextModel,Typo,Comfort*,WordLookup,AccentSupport}.swift + their tests   core4
Packages/DRCore/Sources/DRCore/{ArticleExtractor,OEmbedParser,LinkKind,SharedInbox}.swift + tests                           core5
DyslexiaRead/Reader/*                                                                                                       reader3
DyslexiaRead/Settings/*                                                                                                     settings3
DyslexiaRead/Library/*, DyslexiaRead/App/*, ShareExtension/*, docs/PRIVACY.md                                              library3
docs/ASO.md, appstore/**, tools/aso/**                                                                                      aso
docs/DESIGN.md, assets/figma/**, assets/store/**, Illustration imagesets                                                    figma3
DyslexiaRead/Resources/Assets.xcassets (except Illustration*), assets/icon/**                                               icon3
project.yml, .github, ci/, README.md, docs/BUILD.md                                                                         lead
tools/l10n/**, Localizable.xcstrings                                                                                        l10n (later phase)
```
Every agent: no git commits, own --scratch-path under /mnt/storage/dev/tools/shots/, UI code unverified until a real compile, never claim otherwise.
