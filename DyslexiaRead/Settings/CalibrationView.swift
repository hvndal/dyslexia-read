import SwiftUI
import UIKit
import DRCore

/// "Find my fastest font". You read a short passage in each font, answer one question about it, and the
/// fonts are ranked by reading speed from the answers you got right. See `CalibrationModel` for the steps.
///
/// Honest testing, in the open:
///  - no timer and no countdown is ever shown, and nothing animates
///  - the passage is hidden once you tap "I finished", so the question checks what you really read
///  - a wrong answer is listed but not timed
///  - the result says plainly that one passage per font is noisy and to run it again
///
/// The passages are set with your current page colour, text size, line length, spacing and line height. Only
/// the font changes, so the comparison is about the font. The page is the one the reader draws
/// (`settings.effectiveTheme`, so the Comfort filter's tint and dimming show here too) and the line height is
/// raised for the passages' language when its accents need more room (`SettingsAccent`).
///
/// Passages come from `LocalizedContent` for the device language. When the language has none, the English ones
/// are used and the screen says so. Passage text and questions are content, shown as they are; every other
/// word on screen is a string literal or an explicit-key helper from Localized.swift.
///
/// Written without a compiler on this machine: unverified until macOS CI.
@MainActor
struct CalibrationView: View {
    let model: AppModel

    @State private var run: CalibrationModel
    /// True when the device language has no passages of its own.
    private let passagesInEnglish: Bool

    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Leaving the app mid-passage would add the time away to the read, so that read is dropped.
    @Environment(\.scenePhase) private var scenePhase

    init(model: AppModel) {
        self.model = model
        let code = AppLanguage.code
        self.passagesInEnglish = !LocalizedContent.hasPassages(for: code)
        _run = State(initialValue: CalibrationModel(
            fontIds: ReaderFont.all.map { $0.id },
            passages: LocalizedContent.passages(for: code)
        ))
    }

    /// The page as the reader draws it: the chosen theme, tinted and dimmed while the Comfort filter is on.
    private var theme: Theme { model.settings.effectiveTheme }

    /// The language the passages are written in: the device language, or English when it has none of its own.
    private var passageLanguage: String {
        passagesInEnglish ? "en" : AppLanguage.code
    }

    private var margin: CGFloat {
        sizeClass == .regular ? Metrics.marginPad : Metrics.marginPhone
    }

    var body: some View {
        GeometryReader { proxy in
            let contentWidth = max(120, min(proxy.size.width - margin * 2, Metrics.readingColumn))
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        phaseContent(width: contentWidth)
                    }
                    .screenMargins()
                    .padding(.top, 24)
                    .padding(.bottom, 32)
                }
                bottomBar
            }
        }
        .background(theme.bgColor.ignoresSafeArea())
        .onChange(of: run.phase) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active { run.interrupt() }
        }
    }

    // MARK: Bars

    private var topBar: some View {
        HStack(alignment: .center, spacing: 16) {
            Text("Find my fastest font")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                model.closeSubscreen()
            } label: {
                if run.phase == .results {
                    Text("Done")
                } else {
                    Text("Stop")
                }
            }
            .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
        }
        .screenMargins()
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Hairline(theme: theme)
        }
    }

    /// The main action of each step, pinned under the passage so it is always in reach.
    @ViewBuilder
    private var bottomBar: some View {
        switch run.phase {
        case .intro:
            if run.canRun {
                pinned {
                    primaryButton(Text("Start")) { run.begin() }
                }
            }
        case .ready:
            pinned {
                primaryButton(Text("Start")) { run.start() }
            }
        case .reading:
            pinned {
                primaryButton(Text("I finished")) { run.finishReading() }
            }
        case .question:
            EmptyView()
        case .next:
            pinned {
                primaryButton(Text("Next passage")) { run.advance() }
            }
        case .results:
            pinned {
                resultButtons
            }
        }
    }

    private func pinned<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Hairline(theme: theme)
            HStack(spacing: 12) {
                content()
                Spacer(minLength: 0)
            }
            .screenMargins()
            .padding(.vertical, 12)
        }
        .background(theme.bgColor)
    }

    private func primaryButton(_ title: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .primary))
    }

    // MARK: Steps

    @ViewBuilder
    private func phaseContent(width: CGFloat) -> some View {
        switch run.phase {
        case .intro:
            introContent
        case .ready:
            readyContent
        case .reading:
            readingContent(width: width)
        case .question:
            questionContent
        case .next:
            nextContent
        case .results:
            resultsContent
        }
    }

    private var introContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if run.canRun {
                paragraph(Text("You will read \(run.fontIds.count) short passages. Each one is set in a different font. After each one, you answer a question."))
                paragraph(Text("Read at your own pace and tap the button when you are done. We note how long it took and ask one question, so we know you understood."))
                paragraph(Text("Your page color, text size, line length and spacing from Settings are used. Only the font changes."))
                paragraph(Text("There is no timer on screen. You can stop at any time."))
                if passagesInEnglish {
                    Text(Calibration.localizedEnglishNote)
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                paragraph(Text("There are no passages to read."))
            }
        }
    }

    private var readyContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(Text("Passage \(run.trialNumber) of \(run.trialCount)"))
            if run.lastReadWasInterrupted {
                paragraph(Text("You left the app while reading, so that read was not counted. Start again to read this passage."))
            } else if run.lastFinishWasTooQuick {
                paragraph(Text("That was too quick to be a real read, so it was not counted. Start again to read this passage."))
            } else {
                paragraph(Text("Take your time. When you start, the passage appears and we start timing."))
            }
            paragraph(Text("Tap the button as soon as you are done reading."))
        }
    }

    @ViewBuilder
    private func readingContent(width: CGFloat) -> some View {
        if let passage = run.currentPassage, let trial = run.currentTrial {
            VStack(alignment: .leading, spacing: 16) {
                Text("Passage \(run.trialNumber) of \(run.trialCount)")
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                SettingsSampleText(
                    text: passage.text,
                    settings: model.settings,
                    fontId: trial.fontId,
                    language: passageLanguage,
                    availableWidth: width,
                    maxLines: 0,
                    label: passage.text
                )
            }
        }
    }

    @ViewBuilder
    private var questionContent: some View {
        if let passage = run.currentPassage {
            VStack(alignment: .leading, spacing: 16) {
                heading(Text("Question"))
                Text(verbatim: passage.question)
                    .font(ChromeFont.label(.title3))
                    .foregroundStyle(theme.textColor)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Hairline(theme: theme)
                    SettingsList(theme: theme, data: Array(passage.options.enumerated())) { option in
                        SettingsChoiceRow(
                            theme: theme,
                            title: Text(verbatim: option.element),
                            selected: false
                        ) {
                            run.answer(option.offset)
                        }
                    }
                    Hairline(theme: theme)
                }
            }
        }
    }

    private var nextContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(Text("Answer saved"))
            paragraph(Text("\(run.trialNumber) of \(run.trialCount) passages done."))
        }
    }

    // MARK: Results

    private var resultsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(Text("Your results"))
            if run.fastest == nil {
                paragraph(Text("None of your answers were right, so no font could be timed. You can run it again when you are ready."))
            }
            VStack(alignment: .leading, spacing: 0) {
                Hairline(theme: theme)
                SettingsList(theme: theme, data: Array(run.scores.enumerated())) { entry in
                    resultRow(rank: entry.offset + 1, score: entry.element)
                }
                Hairline(theme: theme)
            }
            Text(Calibration.localizedCaveat)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
            if passagesInEnglish {
                Text(Calibration.localizedEnglishNote)
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func resultRow(rank: Int, score: FontScore) -> some View {
        let face = ReaderFont.byId(score.fontId)
        let isFastest = rank == 1 && score.wpm != nil
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(rank, format: .number)
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .frame(minWidth: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(face.localizedName)
                    .font(SettingsFont.specimen(fontId: face.id, size: 20, relativeTo: .title3))
                    .fontWeight(isFastest ? .bold : .regular)
                    .foregroundStyle(theme.textColor)
                resultDetail(score)
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isFastest {
                SettingsBadge(theme: theme, text: Text("Fastest"))
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func resultDetail(_ score: FontScore) -> Text {
        if let wpm = score.wpm {
            return Text("\(Int(wpm.rounded())) words per minute")
        }
        return Text("Answer was wrong, not counted")
    }

    @ViewBuilder
    private var resultButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                useButton
                runAgainButton
            }
            VStack(alignment: .leading, spacing: 12) {
                useButton
                runAgainButton
            }
        }
    }

    @ViewBuilder
    private var useButton: some View {
        if let fastest = run.fastest {
            let name = displayName(ReaderFont.byId(fastest.fontId))
            primaryButton(Text("Use \(name)")) {
                model.settings.fontId = fastest.fontId
                model.closeSubscreen()
            }
        }
    }

    private var runAgainButton: some View {
        Button {
            run.runAgain()
        } label: {
            Text("Run again")
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
    }

    /// A font's name as a plain string, for use inside a sentence. Proper names stay as they are; "Device
    /// default" is translated through the catalog.
    private func displayName(_ face: ReaderFont) -> String {
        if face.id == "system" {
            return String(localized: "Device default")
        }
        return face.name
    }

    // MARK: Text styles

    private func heading(_ text: Text) -> some View {
        text
            .font(ChromeFont.serifTitle(.title2))
            .foregroundStyle(theme.textColor)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func paragraph(_ text: Text) -> some View {
        text
            .font(ChromeFont.label(.body))
            .foregroundStyle(theme.textColor)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
