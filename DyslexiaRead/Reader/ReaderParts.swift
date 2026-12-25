// The reader's controls as plain views: values in, closures out. No view model, no library.
//
//   ReaderTopRow(theme:margin:backTitle:place:placeSpoken:placeHint:comfortOn:onBack:onPlace:onComfort:)
//   ReaderBar(theme:glass:margin:isListening:hasPage:onPrevious:onNext:onListen:onSettings:)
//   ReaderStrip(theme:margin:content:actions:)        content: ReaderStripContent, actions: ReaderStripActions
//   EndCard(theme:title:onReadAgain:onBackToLibrary:)
//   WordCardView(theme:state:look:onSayAgain:onLookUp:onClose:onListenFromLine:)        (WordCard.swift)
//   QuickSettings(theme:settings:onChange:onFont:onAllSettings:onOneWord:onDone:)       (QuickSettings.swift)
//     an overlay over the whole reader; disable the top row and bar while it is open, so that Escape reaches it
//   PictureView(theme:image:alt:caption:veiled:)                                        (PictureView.swift)
//   FindPlaceView(documentID:)                                                          (FindPlaceView.swift)
//
// ReaderTopRow, ReaderBar and ReaderStrip have fixed heights, `height(for:)`, that depend only on the text size: a
// height that changed with their contents would move the page borders and lay the text out again.
//
// Keys: Back has Escape, Comfort "c", Previous and Next the left and right arrows, Listen "t", Settings Command-comma,
// Back 5 s "b". The line keys and "o" (one word at a time) come from `ReaderKeyAliases` (lineArrows: true, onOneWord:).
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import DRCore

// MARK: - Top row

/// Back (with where it leads), the place in the text, and Comfort.
struct ReaderTopRow: View {
    let theme: Theme
    let margin: CGFloat
    /// Where Back leads: `model.backTitle`.
    let backTitle: LocalizedStringKey
    /// `ReaderWords.place` or `ReaderWords.sessionPlace`; empty until a page is on show.
    let place: String
    /// What VoiceOver says for the place: "24 percent read".
    let placeSpoken: String
    /// What a tap on the place does, for VoiceOver.
    var placeHint: Text = Text("Shows chapters, saved places and search")
    let comfortOn: Bool
    let onBack: () -> Void
    let onPlace: () -> Void
    let onComfort: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    static func height(for size: DynamicTypeSize) -> CGFloat {
        size <= .large ? 60 : 68
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                capsule(symbol: "chevron.backward", title: Text(backTitle), bold: true)
            }
            .buttonStyle(ReaderControlStyle(theme: theme))
            .keyboardShortcut(.escape, modifiers: [])

            Spacer(minLength: 0)

            if !place.isEmpty {
                Button(action: onPlace) {
                    capsule(symbol: "chevron.down", title: Text(verbatim: place), bold: true, symbolLast: true)
                }
                .buttonStyle(ReaderControlStyle(theme: theme))
                .accessibilityLabel(Text(verbatim: placeSpoken))
                .accessibilityHint(placeHint)

                Spacer(minLength: 0)
            }

            Button(action: onComfort) {
                // Laid out both ways, so the capsule keeps its width when it is switched.
                ZStack {
                    capsule(symbol: "checkmark", title: Text("Comfort"), bold: true)
                        .opacity(comfortOn ? 1 : 0)
                    capsule(symbol: "circle", title: Text("Comfort"), bold: false)
                        .opacity(comfortOn ? 0 : 1)
                }
            }
            .buttonStyle(ReaderControlStyle(theme: theme))
            .keyboardShortcut("c", modifiers: [])
            .accessibilityLabel(Text("Comfort filter"))
            .accessibilityValue(comfortOn ? Text("On") : Text("Off"))
            .accessibilityHint(Text("Turns a calmer page on or off"))
            .accessibilityAddTraits(.isToggle)
        }
        .padding(.horizontal, margin)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height(for: typeSize))
        .background(theme.bgColor)
    }

    private func capsule(symbol: String, title: Text, bold: Bool, symbolLast: Bool = false) -> some View {
        HStack(spacing: 6) {
            if !symbolLast { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
            title
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            if symbolLast { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
        }
        .font(ChromeFont.label(.subheadline, bold: bold))
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Capsule().fill(theme.surfaceColor))
        .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
    }
}

// MARK: - Bottom bar

/// Previous page, Next page, Listen or Pause, Settings.
struct ReaderBar: View {
    let theme: Theme
    /// `settings.glassChrome`
    let glass: Bool
    let margin: CGFloat
    let isListening: Bool
    /// False until a page is on show.
    let hasPage: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onListen: () -> Void
    let onSettings: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.drAreaStrength) private var strength

    static func height(for size: DynamicTypeSize) -> CGFloat {
        inner(size) + 28
    }

    /// Room for the symbol and two lines of words.
    private static func inner(_ size: DynamicTypeSize) -> CGFloat {
        size <= .large ? 72 : 84
    }

    var body: some View {
        ChromeDock(theme: theme, floating: glass, margin: margin, backdrop: .page) {
            // Columns as wide as their words first; only words that still do not fit wrap or shrink.
            ViewThatFits(in: .horizontal) {
                FairColumnRow { places(fixed: true) }
                HStack(spacing: 4) { places(fixed: false) }
            }
            .frame(height: Self.inner(typeSize))
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(height: Self.height(for: typeSize), alignment: .bottom)
        .background(theme.bgColor)
    }

    @ViewBuilder
    private func places(fixed: Bool) -> some View {
        place("chevron.backward", String(localized: "Previous"), spoken: Text("Previous page"), fixed: fixed, action: onPrevious)
            .keyboardShortcut(.leftArrow, modifiers: [])
            .disabled(!hasPage)
        place("chevron.forward", String(localized: "Next"), spoken: Text("Next page"), fixed: fixed, action: onNext)
            .keyboardShortcut(.rightArrow, modifiers: [])
            .disabled(!hasPage)
        listen(fixed: fixed)
        place("gearshape", String(localized: "Settings"), spoken: Text("Settings"), fixed: fixed, action: onSettings)
            .keyboardShortcut(",", modifiers: .command)
    }

    private func place(_ symbol: String, _ word: String, spoken: Text, fixed: Bool,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label(symbol, word, bold: false, fixed: fixed)
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .accessibilityLabel(spoken)
    }

    private func listen(fixed: Bool) -> some View {
        let paint = AreaPaint(theme: theme, area: .listen, strength: strength)
        let start = String(localized: "Listen")
        let stop = String(localized: "Pause")
        return Button(action: onListen) {
            // Both states laid out, so the bar does not change shape when it is pressed.
            ZStack {
                label("headphones", start, bold: true, fixed: fixed).opacity(isListening ? 0 : 1)
                label("pause", stop, bold: true, fixed: fixed).opacity(isListening ? 1 : 0)
            }
            .background(RoundedRectangle(cornerRadius: ChromeMetrics.blockRadius, style: .continuous).fill(paint.fill))
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: paint.onFill))
        .keyboardShortcut("t", modifiers: [])
        .disabled(!hasPage)
        .accessibilityLabel(isListening ? Text("Pause reading aloud") : Text("Read aloud"))
    }

    /// A word never breaks inside itself: only words with a space in them may take the second line.
    private func label(_ symbol: String, _ word: String, bold: Bool, fixed: Bool) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .imageScale(.large)
                .frame(height: 26)
                .accessibilityHidden(true)
            Text(verbatim: word)
                .font(ChromeFont.label(.subheadline, bold: bold))
                .multilineTextAlignment(.center)
                .lineLimit(fixed || !word.contains(" ") ? 1 : 2)
                // Never below 13 pt.
                .minimumScaleFactor(typeSize <= .large ? 0.87 : 0.7)
                .fixedSize(horizontal: fixed, vertical: false)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Strip

struct ReaderListeningTools: Equatable {
    /// `settings.ttsRate` as it is spoken.
    var speed: Double
    /// The chosen sleep timer in minutes, 0 = off.
    var sleepMinutes: Int
    /// Whole minutes left while a count runs.
    var sleepMinutesLeft: Int?
    /// The sleep timer is Plus and the person does not have it.
    var sleepNeedsPlus: Bool
}

struct ReaderSessionTools: Equatable {
    /// The name of the session's sound (`SettingsNames.soundString`), nil in silence.
    var soundName: String?
    var paused: Bool
}

/// The notes the strip can show, one at a time.
enum ReaderNoteKind: Equatable {
    /// `message`: `ReaderWords.changedLook`. Button "Put it back".
    case putBack(message: String)
    /// Only the button: the person scrolled away from the voice.
    case backToVoice
    /// A session's reading time is up and the voice is silent.
    case timeForBreak
    case tiredEyes
    case sleepEnded
    /// The one-time hint about press and hold.
    case wordHint
    case rest(RestReminder.Prompt)
}

enum ReaderStripContent: Equatable {
    case empty
    /// "Line up" and "Line down", while a guide is on. `enabled` is false until a page is on show.
    case lines(enabled: Bool)
    case listening(ReaderListeningTools)
    case session(ReaderSessionTools)
    case note(ReaderNoteKind)
    /// "Where was I?" with the last sentences read.
    case recap(String)
    case word(WordCardState, WordCardLook)
}

/// What the strip's buttons do. Set only what the content on show needs.
struct ReaderStripActions {
    var lineUp: () -> Void = {}
    var lineDown: () -> Void = {}
    var backFive: () -> Void = {}
    var speed: () -> Void = {}
    /// Also for the Plus case: the caller opens the Plus screen.
    var sleep: () -> Void = {}
    var sound: () -> Void = {}
    /// "Pause" and "Go on".
    var pauseSession: () -> Void = {}
    var endSession: () -> Void = {}
    /// The note's main button: Put it back, Back to the voice, Take the break, Listen, Listen again, Got it, Done.
    var note: (ReaderNoteKind) -> Void = { _ in }
    /// The second button: "Not now" (tired eyes), "Close" (sleep timer).
    var dismissNote: (ReaderNoteKind) -> Void = { _ in }
    var continueRecap: () -> Void = {}
    var sayAgain: () -> Void = {}
    var lookUp: () -> Void = {}
    var listenFromLine: (() -> Void)?
    var closeCard: () -> Void = {}
}

/// The strip between the page and the bar. It always has the same height and holds one thing at a time. The two cards
/// (word, "Where was I?") are taller: they grow upward over the page from the strip's lower edge, so nothing moves.
struct ReaderStrip: View {
    let theme: Theme
    let margin: CGFloat
    let content: ReaderStripContent
    let actions: ReaderStripActions

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.drAreaStrength) private var strength

    static func height(for size: DynamicTypeSize) -> CGFloat {
        if size.isAccessibilitySize { return 96 }
        return size <= .large ? 68 : 80
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.height(for: typeSize))
            .overlay(alignment: .bottom) { shown }
            .environment(\.drTheme, theme)
    }

    @ViewBuilder
    private var shown: some View {
        switch content {
        case .empty:
            EmptyView()
        case .lines(let enabled):
            row { lines(enabled: enabled) }
        case .listening(let tools):
            row { listening(tools) }
        case .session(let tools):
            row { session(tools) }
        case .note(let kind):
            row { note(kind) }
        case .recap(let text):
            recap(text)
        case .word(let state, let look):
            WordCardView(theme: theme, state: state, look: look, onSayAgain: actions.sayAgain,
                         onLookUp: actions.lookUp, onClose: actions.closeCard, onListenFromLine: actions.listenFromLine)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                // As high as its words need, not as high as the strip.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, margin)
                .padding(.bottom, 4)
        }
    }

    /// One row of controls, exactly as high as the strip.
    private func row<Row: View>(@ViewBuilder _ inside: () -> Row) -> some View {
        HStack(spacing: 8) { inside() }
            .padding(.horizontal, margin)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height(for: typeSize))
            .background(theme.bgColor)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityElement(children: .contain)
    }

    // MARK: Line buttons

    @ViewBuilder
    private func lines(enabled: Bool) -> some View {
        Group {
            pill("arrow.up", Text("Line up"), bold: true, action: actions.lineUp)
                .accessibilityLabel(Text("Previous line"))
            pill("arrow.down", Text("Line down"), bold: true, action: actions.lineDown)
                .accessibilityLabel(Text("Next line"))
        }
        .frame(maxWidth: 192)
        .disabled(!enabled)
    }

    // MARK: Listening tools

    @ViewBuilder
    private func listening(_ tools: ReaderListeningTools) -> some View {
        pill("arrow.uturn.backward", Text("Back 5 s"), area: .listen, action: actions.backFive)
            .keyboardShortcut("b", modifiers: [])
            .accessibilityLabel(Text("Back 5 seconds"))
            .accessibilityHint(Text("Goes back a few words and carries on reading aloud."))

        pill("speedometer", Text(verbatim: ReaderWords.speed(tools.speed)), area: .listen, action: actions.speed)
            .accessibilityHint(Text("Changes the voice speed."))

        pill("moon", sleepTitle(tools), area: .listen, needsPlus: tools.sleepNeedsPlus, action: actions.sleep)
            .accessibilityLabel(sleepSpoken(tools))
            .accessibilityValue(tools.sleepNeedsPlus ? Text("Part of Lagom Plus") : Text(verbatim: ""))
            .accessibilityHint(Text("Changes the sleep timer."))
    }

    private func sleepTitle(_ tools: ReaderListeningTools) -> Text {
        if let sleepLeft: Int = tools.sleepMinutesLeft { return Text("Sleep in \(sleepLeft) min") }
        if tools.sleepMinutes > 0 { return Text("Sleep in \(tools.sleepMinutes) min") }
        return Text("Sleep off")
    }

    private func sleepSpoken(_ tools: ReaderListeningTools) -> Text {
        if let sleepLeft: Int = tools.sleepMinutesLeft { return Text("Sleep timer. \(sleepLeft) minutes left.") }
        if tools.sleepMinutes > 0 { return Text("Sleep timer. \(tools.sleepMinutes) minutes.") }
        return Text("Sleep timer is off.")
    }

    // MARK: Session tools

    @ViewBuilder
    private func session(_ tools: ReaderSessionTools) -> some View {
        pill(tools.soundName == nil ? "speaker.slash" : "speaker.wave.2",
             tools.soundName.map { Text(verbatim: $0) } ?? Text("No sound"), area: .study, action: actions.sound)
            .accessibilityHint(Text("Changes the sound."))
        // A space bar press must not reach these, so they have no key.
        pill(tools.paused ? "play" : "pause", tools.paused ? Text("Go on") : Text("Pause"), area: .study,
             action: actions.pauseSession)
        pill("xmark", Text("End"), area: .study, action: actions.endSession)
            .accessibilityLabel(Text("End the session"))
    }

    private func pill(_ symbol: String, _ title: Text, area: AppArea? = nil, bold: Bool = false,
                      needsPlus: Bool = false, action: @escaping () -> Void) -> some View {
        let paint = area.map { AreaPaint(theme: theme, area: $0, strength: strength) }
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                // Three of these share a phone's width, so "Plus" stands under the words, not beside them.
                VStack(spacing: 1) {
                    title
                        .lineLimit(needsPlus ? 1 : 2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                    if needsPlus { PlusTag() }
                }
            }
            .font(ChromeFont.label(.subheadline, bold: bold || area != nil))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(paint?.tint ?? theme.surfaceColor))
            .overlay(Capsule().strokeBorder(paint == nil ? theme.borderColor : Color.clear, lineWidth: AppMetrics.outline))
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: paint?.ink))
    }

    // MARK: Notes

    @ViewBuilder
    private func note(_ kind: ReaderNoteKind) -> some View {
        switch kind {
        case .putBack(let message):
            words(Text(verbatim: message))
            noteButton(Text("Put it back"), kind)
        case .backToVoice:
            pill("arrow.uturn.backward", Text("Back to the voice"), area: .listen) { actions.note(kind) }
        case .timeForBreak:
            words(Text("Time for a break"))
            noteButton(Text("Take the break"), kind, area: .study)
        case .tiredEyes:
            words(Text("Eyes tired? Listen instead."))
            noteButton(Text("Listen"), kind, area: .listen)
                .accessibilityLabel(Text("Listen instead"))
            secondButton(Text("Not now"), kind)
                .accessibilityLabel(Text("Not now, keep reading"))
        case .sleepEnded:
            words(Text("Sleep timer ended. Listening stopped."))
            noteButton(Text("Listen again"), kind, area: .listen)
            secondButton(Text("Close"), kind)
                .accessibilityLabel(Text("Close this note"))
        case .wordHint:
            words(Text("Press and hold a word to hear it"))
            noteButton(Text("Got it"), kind)
        case .rest(let prompt):
            words(prompt == .longBreak
                  ? Text("You have read for a long time. A longer break may feel good.")
                  : Text("Look up and away for 20 seconds"))
            noteButton(Text("Done"), kind)
                .accessibilityLabel(Text("Done, keep reading"))
        }
    }

    /// Scrolls only when very large text would not fit, so nothing is ever cut off.
    private func words(_ message: Text) -> some View {
        let line = message
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.textColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        return ViewThatFits(in: .vertical) {
            line
            ScrollView(.vertical) { line }
        }
    }

    private func noteButton(_ title: Text, _ kind: ReaderNoteKind, area: AppArea? = .read) -> some View {
        AreaButton(title, kind: .tint, area: area, fillsWidth: false, compact: true) { actions.note(kind) }
    }

    private func secondButton(_ title: Text, _ kind: ReaderNoteKind) -> some View {
        AreaButton(title, kind: .plain, area: .read, fillsWidth: false, compact: true) { actions.dismissNote(kind) }
    }

    // MARK: Where was I?

    private func recap(_ text: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Where was I?")
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: text)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            AreaButton("Continue reading", area: .read, action: actions.continueRecap)
        }
        .padding(18)
        .background(shape.fill(theme.surfaceColor))
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
        .frame(maxWidth: 560)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, margin)
        .padding(.bottom, 4)
    }
}

// MARK: - The end

/// Shown in the page's place when the last word has been read.
struct EndCard: View {
    let theme: Theme
    let title: String
    let onReadAgain: () -> Void
    let onBackToLibrary: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            inside
            ScrollView(.vertical) { inside }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.bgColor)
        .environment(\.drTheme, theme)
    }

    private var inside: some View {
        VStack(spacing: 16) {
            Text(verbatim: ReaderWords.finished(title))
                .font(ChromeFont.serifTitle(.title))
                .foregroundStyle(theme.textColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            AreaButton("Back to the Library", symbol: "books.vertical", area: .read, action: onBackToLibrary)
            AreaButton("Read it again", symbol: "arrow.counterclockwise", kind: .line, area: .read, action: onReadAgain)
        }
        .padding(AppMetrics.marginPhone)
        .frame(maxWidth: 480)
    }
}
