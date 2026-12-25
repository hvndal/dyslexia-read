import SwiftUI
import DRCore

/// "My own session": how long to read, how long to rest and how often. The three numbers are kept for next time.
struct OwnSessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme

    var body: some View {
        let own = study.settings.own
        let text = StudyWords.text(lastID: study.settings.lastDocumentID, newestFirst: library.documents,
                                   waiting: library.waitingForPlusIDs)
        ScreenScroll {
            BackButton()
            ScreenTitle("My own session")
            VStack(spacing: 0) {
                row(Text("Read for"), Text(StudyWords.length(own.readMinutes)),
                    \.readMinutes, step: 5, range: StudyPlan.ownReadRange)
                row(Text("Then rest for"), Text(StudyWords.length(own.restMinutes)),
                    \.restMinutes, step: 1, range: StudyPlan.ownRestRange)
                row(Text("Do this"), Text("\(own.rounds) times"),
                    \.rounds, step: 1, range: StudyPlan.ownRoundsRange, divider: false)
            }
            AreaCard {
                Text(StudyWords.about(StudyWords.totalMinutes(own)))
                    .font(ChromeFont.serifTitle(.title2))
                    .foregroundStyle(theme.textColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                BlockBar(plan: own)
                CardNote(Text(StudyWords.aboutBlocks(own)))
            }
            SectionTitle("Text")
            StudyTextRow(document: text, showsCover: true) { model.go(.chooseText) }
            if let text {
                AreaButton("Start", symbol: "play") {
                    var plan = study.settings.own
                    plan.kind = .own
                    study.start(plan, documentID: text.id)
                    model.open(text.id)
                }
            }
            Text("Saved as your own session, ready next time.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .environment(\.drArea, .study)
    }

    private func row(_ title: Text, _ value: Text, _ number: WritableKeyPath<StudyPlan, Int>, step: Int,
                     range: ClosedRange<Int>, divider: Bool = true) -> some View {
        let current = study.settings.own[keyPath: number]
        return StepRow(
            title: title,
            value: value,
            canLess: current > range.lowerBound,
            canMore: current < range.upperBound,
            divider: divider,
            onLess: { set(number, max(range.lowerBound, current - step)) },
            onMore: { set(number, min(range.upperBound, current + step)) }
        )
    }

    private func set(_ number: WritableKeyPath<StudyPlan, Int>, _ value: Int) {
        var plan = study.settings.own
        plan.kind = .own
        plan[keyPath: number] = value
        study.settings.own = plan
        // The Study screen shows the same plan when it is the chosen one.
        if study.settings.plan.kind == .own { study.settings.plan = plan }
    }
}

/// The session drawn as blocks: tall ones are reading, low ones are breaks. The words around it say the same.
private struct BlockBar: View {
    let plan: StudyPlan

    private static let gap: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            let count = max(1, plan.rounds)
            let room = max(0, proxy.size.width - Self.gap * CGFloat(2 * count - 2))
            let widths = StudyWords.blockWidths(plan, room: room, least: 3)
            HStack(alignment: .center, spacing: Self.gap) {
                ForEach(0..<count, id: \.self) { index in
                    block(.study, height: 18, width: widths.read)
                    if index < count - 1 {
                        block(.comfort, height: 8, width: widths.rest)
                    }
                }
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }

    private func block(_ area: AppArea, height: CGFloat, width: CGFloat) -> some View {
        Painted(area: area) { paint in
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(paint.fill)
                .frame(width: width, height: height)
        }
    }
}
