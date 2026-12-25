import SwiftUI
import DRCore

/// The Settings menu: a search field, then one row for each topic with what is set now on its second line.
@MainActor
struct SettingsMenuPage: View {
    @Environment(AppModel.self) private var model
    @Environment(StudyModel.self) private var study
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.settingsJump) private var jump
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var query = ""

    var body: some View {
        ScreenScroll(spacing: 12) {
            if openedFromReader {
                HStack {
                    Spacer(minLength: 0)
                    AreaButton(Text("Done"), symbol: "checkmark", kind: .tint, fillsWidth: false, compact: true) {
                        model.back()
                    }
                    .keyboardShortcut(.escape, modifiers: [])
                }
            } else if !model.history.isEmpty {
                BackButton()
            }
            ScreenTitle(Text("Settings"))
            searchField
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                topics
            } else {
                results
            }
        }
        .accessibilityAction(.escape) {
            if !model.history.isEmpty { model.back() }
        }
    }

    private var openedFromReader: Bool {
        if case .reader = model.history.last { return true }
        return false
    }

    // MARK: Search

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        // A field shows one line. At the largest text sizes its words stand above it, where they can wrap.
        let above = typeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 8) {
            if above {
                ScreenNote(Text("Find a setting"))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 10) {
                if !above {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.mutedColor)
                        .accessibilityHidden(true)
                }
                TextField("", text: $query, prompt: above ? nil : Text("Find a setting").foregroundColor(theme.mutedColor))
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .frame(minHeight: AppMetrics.minTarget)
                    .accessibilityLabel(Text("Find a setting"))
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Text("Clear")
                            .font(ChromeFont.label(.subheadline, bold: true))
                            .foregroundStyle(theme.textColor)
                            .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget)
                    }
                    .buttonStyle(PressTintStyle(radius: 10))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
            .background(shape.fill(theme.surfaceColor))
            .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        }
    }

    @ViewBuilder
    private var results: some View {
        let found = SettingsSearch.results(query, in: SettingsSearchIndex.entries())
        if found.isEmpty {
            ScreenNote(Text("No setting has that word. Try another one."))
        }
        ForEach(found) { entry in
            if let page = SettingsPage(rawValue: entry.page) {
                LinkRow(title: Text(verbatim: entry.title), detail: Text(page.title)) {
                    open(page, at: entry.anchor)
                }
            }
        }
    }

    private func open(_ page: SettingsPage, at anchor: SettingsAnchor) {
        switch page {
        case .plus: model.go(.plus)
        case .tryout: model.go(.tryHub)
        case .menu: break
        default:
            jump.wrappedValue = anchor.onPage(model.settings)
            model.settingsPage = page
        }
    }

    // MARK: Topics

    private var topics: some View {
        VStack(spacing: 10) {
            ForEach(SettingsPage.topics(isPlus: purchases.isPlus)) { page in
                row(page)
                    .accessibilityIdentifier("settings.\(page.rawValue)")
            }
        }
    }

    @ViewBuilder
    private func row(_ page: SettingsPage) -> some View {
        if page == .plus {
            plusRow
        } else {
            AreaLink(title: Text(page.title), detail: detail(page), symbol: page.symbol, area: page.area) {
                if page == .tryout {
                    model.go(.tryHub)
                } else {
                    model.settingsPage = page
                }
            }
        }
    }

    /// Plain, not in an area colour, so it does not look like one of the topics.
    private var plusRow: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            model.go(.plus)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: SettingsPage.plus.symbol)
                    .font(ChromeFont.label(.title3, bold: true))
                    .foregroundStyle(theme.textColor)
                    .frame(width: 40)
                    .accessibilityHidden(true)
                RowWords(title: Text("Lagom Plus"),
                         detail: purchases.isPlus ? Text("Unlocked. Thank you")
                                                  : Text("Your own books and more, one payment"))
                Image(systemName: "chevron.forward")
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(shape.fill(theme.surfaceColor))
            .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        }
        .buttonStyle(PressTintStyle(radius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// What is set now, in a few words.
    private func detail(_ page: SettingsPage) -> Text? {
        let settings = model.settings
        switch page {
        case .comfort:
            let pageName: String = settings.theme.localizedNameString
            return settings.comfortOn ? Text("\(pageName), filter on") : Text("\(pageName), filter off")
        case .text:
            return Text("\(SettingsNames.font(settings.fontId)), \(settings.sizePt) points")
        case .reading:
            return settings.layout == .pages ? pagesDetail(settings.ruler) : scrollDetail(settings.ruler)
        case .listening:
            let speedText: String = settings.ttsRate.formatted(.number.precision(.fractionLength(1...2)))
            return Text("\(SettingsNames.voice(settings.voiceId)), speed \(speedText)")
        case .study:
            let minutes = study.settings.plan.readMinutes
            let toChapterEnd = study.settings.plan.kind == .chapter
            guard let sound = study.chosenSound.map({ SettingsNames.soundString($0) }) else {
                return toChapterEnd ? Text("To the end of the chapter, sound off") : Text("\(minutes) minutes, sound off")
            }
            return toChapterEnd ? Text("To the end of the chapter, \(sound)") : Text("\(minutes) minutes, \(sound)")
        case .tryout:
            return Text("Compare two pages")
        case .help:
            return Text("How it works, privacy")
        default:
            return nil
        }
    }

    // Whole lines, not two pieces with a comma, so every language can write the guide's name as it needs to.

    private func pagesDetail(_ guide: RulerMode) -> Text {
        switch guide {
        case .grey: return Text("Pages, gray bar")
        case .shade: return Text("Pages, shade")
        case .underline: return Text("Pages, underline")
        case .lightbox: return Text("Pages, gentle focus")
        case .off: return Text("Pages, no guide")
        }
    }

    private func scrollDetail(_ guide: RulerMode) -> Text {
        switch guide {
        case .grey: return Text("Scroll, gray bar")
        case .shade: return Text("Scroll, shade")
        case .underline: return Text("Scroll, underline")
        case .lightbox: return Text("Scroll, gentle focus")
        case .off: return Text("Scroll, no guide")
        }
    }
}
