import SwiftUI
import DRCore

/// "Try": the comparisons, each on a card of its own colour, with what was picked last.
struct TryView: View {
    @Environment(AppModel.self) private var model
    @State private var results: [CompareResult] = []

    var body: some View {
        ScreenScroll(spacing: 12) {
            BackButton()
            ScreenTitle("Try")
            ScreenNote("Compare two pages and keep the one you like. No score.")
            ForEach(CompareTopic.allCases, id: \.self) { topic in
                card(topic)
            }
            fastestCard
            if !results.isEmpty {
                AreaButton("Clear my answers", symbol: "trash", kind: .plain) {
                    results = []
                    CompareResult.save([])
                }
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
        let name = CompareNames.name(winner == "a" ? last.a : last.b, topic: last.topic)
        return Text("You picked \(name)")
    }

    private var fastestCard: some View {
        let passageCount: Int = ReaderFont.speedTestIds(current: model.settings.fontId, language: AppLanguage.code).count
        return TryCard(
            title: Text("My fastest font"),
            detail: Text("Timed. \(passageCount) short passages"),
            symbol: "timer",
            area: .tryout,
            tried: false
        ) {
            model.go(.calibration)
        }
    }
}

/// As tall as its words need, so nothing is covered at large text sizes.
private struct TryCard: View {
    let title: Text
    let detail: Text
    let symbol: String
    let area: AppArea
    let tried: Bool
    let action: () -> Void

    @Environment(\.drTheme) private var theme

    var body: some View {
        AreaCard(area: area) {
            RowStack {
                IconTile(symbol: symbol, area: area)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(ChromeFont.serifTitle(.title3))
                        .accessibilityAddTraits(.isHeader)
                    detail
                        .font(ChromeFont.label(.subheadline))
                }
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    if tried {
                        AreaButton("Try again", area: area, fillsWidth: false, compact: true, action: action)
                    } else {
                        AreaButton("Start", area: area, fillsWidth: false, compact: true, action: action)
                    }
                }
                // Several cards have a button with the same word; the hint says which one this is.
                .accessibilityHint(title)
            }
        }
    }
}
