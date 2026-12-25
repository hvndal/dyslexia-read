import SwiftUI
import UIKit
import DRCore

/// "Try": the comparisons, each on a card of its own colour, with what was picked last.
struct TryView: View {
    @Environment(AppModel.self) private var model
    @State private var results: [CompareResult] = []
    /// What "Clear my answers" took away. It can be put back until this screen is left.
    @State private var cleared: [CompareResult] = []

    var body: some View {
        ScreenScroll {
            BackButton()
            ScreenTitle("Try")
            ScreenNote("Compare two pages and keep the one you like. No score.")
            VStack(spacing: -TryCard.overlap) {
                ForEach(CompareTopic.allCases, id: \.self) { topic in
                    card(topic)
                }
                fastestCard
            }
            if !results.isEmpty || !cleared.isEmpty {
                clearing
            }
        }
        .environment(\.drArea, .tryout)
        .onAppear { results = CompareResult.load() }
    }

    private func card(_ topic: CompareTopic) -> some View {
        let last = results.last { $0.topic == topic }
        return TryCard(
            title: CompareNames.title(topic),
            detail: detail(last),
            symbol: CompareNames.symbol(topic),
            area: CompareNames.area(topic),
            tried: last != nil
        ) {
            model.go(.compare(topic))
        }
    }

    private func detail(_ last: CompareResult?) -> Text {
        guard let last else { return Text("Not tried yet") }
        guard let winner = last.winner else { return Text("They felt the same") }
        return CompareNames.picked(winner == "a" ? last.a : last.b, topic: last.topic)
    }

    private var fastestCard: some View {
        let passageCount: Int = ReaderFont.speedTestIds(current: model.settings.fontId, language: AppLanguage.code).count
        return TryCard(
            title: Text("My fastest font"),
            detail: Text("Timed. \(passageCount) short passages"),
            symbol: "timer",
            area: .tryout,
            tried: false,
            isLast: true
        ) {
            model.go(.calibration)
        }
    }

    // MARK: Clearing

    @ViewBuilder
    private var clearing: some View {
        let isCleared = results.isEmpty
        if isCleared {
            ScreenNote("Your answers are cleared.")
        }
        // One button for both, so VoiceOver stays on it and says the new word.
        AreaButton(isCleared ? Text("Put back") : Text("Clear my answers"),
                   symbol: isCleared ? "arrow.uturn.backward" : "trash", kind: .plain) {
            if isCleared {
                keep(cleared)
                cleared = []
            } else {
                cleared = results
                keep([])
                UIAccessibility.post(notification: .announcement, argument: String(localized: "Your answers are cleared."))
            }
        }
    }

    private func keep(_ list: [CompareResult]) {
        results = list
        CompareResult.save(list)
    }
}

/// A card of the stack. Each one lies over the lower edge of the one before, and is as tall as its words need, so nothing is
/// ever covered but the empty edge.
private struct TryCard: View {
    let title: Text
    let detail: Text
    let symbol: String
    let area: AppArea
    let tried: Bool
    var isLast = false
    let action: () -> Void

    @Environment(\.drTheme) private var theme

    /// How far the next card reaches up over this one: twice the corner, so no page shows beside the round corners.
    static let overlap: CGFloat = 44
    private static let corner: CGFloat = 22

    var body: some View {
        Painted(area: area) { paint in
            // The button stands beside the words where the title fits on one line there, and under them where it does not.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    IconTile(symbol: symbol, area: area)
                    VStack(alignment: .leading, spacing: 2) {
                        titleWords.fixedSize()
                        detailWords(paint).frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    button.fixedSize()
                }
                VStack(alignment: .leading, spacing: 10) {
                    RowStack(spacing: 12) {
                        IconTile(symbol: symbol, area: area)
                        VStack(alignment: .leading, spacing: 2) {
                            titleWords.fixedSize(horizontal: false, vertical: true)
                            detailWords(paint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    button
                }
            }
            .padding(16)
            .padding(.bottom, isLast ? 0 : Self.overlap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Self.corner, style: .continuous).fill(paint.tint))
            // A thin line of page between two cards.
            .background(RoundedRectangle(cornerRadius: Self.corner + 3, style: .continuous).fill(theme.bgColor).padding(-3))
        }
    }

    private var titleWords: some View {
        title
            .font(ChromeFont.serifTitle(.title3))
            .foregroundStyle(theme.textColor)
            .accessibilityAddTraits(.isHeader)
    }

    private func detailWords(_ paint: AreaPaint) -> some View {
        detail
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(paint.small)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var button: some View {
        AreaButton(tried ? Text("Try again") : Text("Start"), area: area, fillsWidth: false, compact: true, action: action)
            // Several cards have a button with the same word; the hint says which one this is.
            .accessibilityHint(title)
    }
}
