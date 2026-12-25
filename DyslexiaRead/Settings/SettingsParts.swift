import SwiftUI
import UIKit
import DRCore

// What every Settings page shares: the frame with "Back", the pinned live sample, the jump from a search result,
// and a few small views the kit does not have.

/// The control a search result asked for. The page that opens scrolls to it once and clears it.
private struct SettingsJumpKey: EnvironmentKey {
    static let defaultValue: Binding<SettingsAnchor?> = .constant(nil)
}

/// Lets the page put the VoiceOver cursor on that control too.
private struct SettingsFocusKey: EnvironmentKey {
    static let defaultValue: AccessibilityFocusState<SettingsAnchor?>.Binding? = nil
}

extension EnvironmentValues {
    var settingsJump: Binding<SettingsAnchor?> {
        get { self[SettingsJumpKey.self] }
        set { self[SettingsJumpKey.self] = newValue }
    }

    fileprivate var settingsFocus: AccessibilityFocusState<SettingsAnchor?>.Binding? {
        get { self[SettingsFocusKey.self] }
        set { self[SettingsFocusKey.self] = newValue }
    }
}

extension View {
    /// Marks the place a search result jumps to.
    func settingsAnchor(_ anchor: SettingsAnchor) -> some View {
        modifier(SettingsAnchorMark(anchor: anchor))
    }
}

private struct SettingsAnchorMark: ViewModifier {
    let anchor: SettingsAnchor
    @Environment(\.settingsFocus) private var focus

    func body(content: Content) -> some View {
        if let focus {
            content.id(anchor).accessibilityFocused(focus, equals: anchor)
        } else {
            content.id(anchor)
        }
    }
}

/// One topic page: "Back" and the title, the live sample where the page changes how text looks, and the controls
/// scrolling under them. The sample sits outside the ScrollView so it stays in sight.
@MainActor
struct SettingsScaffold<Pinned: View, Content: View>: View {
    var preview = false
    /// Something else that stays in sight over the controls.
    @ViewBuilder let pinned: Pinned
    /// `column` is the width the controls use; `screen` is what the reader would have, for its own measurements.
    @ViewBuilder let content: (_ column: CGFloat, _ screen: CGFloat) -> Content

    @Environment(AppModel.self) private var model
    @Environment(\.settingsJump) private var jump
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var focus: SettingsAnchor?

    var body: some View {
        GeometryReader { space in
            let margin = sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone
            let screen = max(120, space.size.width - margin * 2)
            let column = min(screen, AppMetrics.readingColumn)
            // With very large words or a phone on its side, a pinned title would leave no room for the controls.
            let tight = typeSize.isAccessibilitySize || heightClass == .compact
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    back
                    if !tight { ScreenTitle(model.settingsPage.title) }
                    if preview { SettingsLivePreview(width: column, maxLines: sampleLines(tight: tight)) }
                    pinned
                }
                .frame(width: column, alignment: .leading)
                .padding(.top, 8)
                .padding(.bottom, preview ? 8 : 0)
                ScrollViewReader { scroller in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if tight { ScreenTitle(model.settingsPage.title) }
                            content(column, screen)
                        }
                        .frame(width: column, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 32)
                    }
                    .plainScrollEdges()
                    .task { await follow(jump.wrappedValue, with: scroller) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .environment(\.settingsFocus, $focus)
        .accessibilityAction(.escape) { model.settingsBack() }
    }

    /// Goes to the control a search result asked for, with the page and with the VoiceOver cursor.
    private func follow(_ anchor: SettingsAnchor?, with scroller: ScrollViewProxy) async {
        guard let anchor else { return }
        // One turn later, when the page has been laid out.
        await Task.yield()
        scroller.scrollTo(anchor, anchor: .top)
        jump.wrappedValue = nil
        guard UIAccessibility.isVoiceOverRunning else { return }
        // VoiceOver first says that the page changed. Asked at the same moment, it would stay at "Back".
        try? await Task.sleep(nanoseconds: 700_000_000)
        guard !Task.isCancelled else { return }
        focus = anchor
    }

    /// Fewer lines of the sample where the screen is low or the letters are large, so the controls always have room.
    private func sampleLines(tight: Bool) -> Int {
        let large = model.settings.sizePt >= 28
        if large && heightClass == .compact { return 1 }
        return large || tight ? 2 : 3
    }

    /// Up one page. From the page Settings was opened at, the way back leads out and says where to.
    private var back: some View {
        let page = model.settingsPage
        let leaves = page == model.settingsEntry && !model.history.isEmpty
        return BackButton(title: leaves ? model.backTitle : page.parent.title) {
            model.settingsBack()
        }
    }
}

extension SettingsScaffold where Pinned == EmptyView {
    init(preview: Bool = false, @ViewBuilder content: @escaping (_ column: CGFloat, _ screen: CGFloat) -> Content) {
        self.init(preview: preview, pinned: { EmptyView() }, content: content)
    }
}

/// The voice or sound of a page, pinned over its long list, so whatever plays can be stopped without looking for the
/// button. It keeps its height, so the list never jumps.
struct SettingsHearBar: View {
    let name: Text
    let symbol: String
    let isPlaying: Bool
    /// False while there is nothing to hear; the button keeps its room.
    var canHear = true
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest text sizes the button needs the whole line. The list marks what is chosen.
        let wide = typeSize.isAccessibilitySize
        HStack(spacing: 14) {
            if !wide {
                IconTile(symbol: symbol)
                RowWords(title: name)
            }
            AreaButton(isPlaying ? Text("Stop") : Text("Hear it"), symbol: isPlaying ? "stop.fill" : "play.fill",
                       kind: .tint, fillsWidth: wide, compact: true, action: action)
                .opacity(canHear ? 1 : 0)
                .disabled(!canHear)
                .accessibilityHidden(!canHear)
        }
        .frame(minHeight: 60)
        .padding(.bottom, 4)
    }
}

/// A quiet outlined word before a line about how strong the evidence is.
struct SettingsEvidence: View {
    let text: Text
    var level: Text = Text("Experimental")
    @Environment(\.drTheme) private var theme

    var body: some View {
        RowStack(spacing: 10) {
            level
                .font(ChromeFont.label(.footnote, bold: true))
                .foregroundStyle(theme.textColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: 1))
                .fixedSize()
            SmallPrint(text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A small heading over a group of choices, with "Plus" beside it where the group needs it.
struct SettingsGroupTitle: View {
    let title: Text
    var detail: Text?
    var needsPlus = false
    /// The name of one group in a long list: smaller, in the colour of the page.
    var small = false
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            RowStack(spacing: 10) {
                Painted { paint in
                    title
                        .font(ChromeFont.label(small ? .subheadline : .body, bold: true))
                        .foregroundStyle(small ? paint.ink : theme.textColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if needsPlus { PlusTag() }
            }
            if let detail { SmallPrint(detail) }
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Minute choices as pills; 0 is "Off".
struct SettingsMinutePills: View {
    let options: [Int]
    let current: Int
    let choose: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        WrapRow {
            ForEach(options, id: \.self) { minutes in
                // At the largest text sizes a pill has a line of its own, or "60 minutes" would run off the screen.
                ChoicePill(title: SettingsListeningOptions.label(minutes), selected: current == minutes,
                           fillsWidth: typeSize.isAccessibilitySize) {
                    choose(minutes)
                }
            }
        }
    }
}
