import SwiftUI
import DRCore

/// A break, the end of a break and the end of a session, each as a whole screen over whatever was open.
struct StudyOverlayView: View {
    let overlay: StudyModel.Overlay

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// What was answered to "Was that a good length for you?".
    @State private var next = NextLength.same
    /// The plan of the session that ended, kept so the answer is always worked out from it.
    @State private var used: StudyPlan?

    var body: some View {
        ScreenScroll {
            switch overlay {
            case .rest: rest
            case .restOver: restOver
            case .done: done
            }
        }
        // Each screen starts at its top.
        .id(overlay)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.bgColor.ignoresSafeArea())
        // The grain of the page underneath is covered by this screen.
        .overlay { GrainOverlay(settings: model.settings.effective()) }
        .contentShape(Rectangle())
        .environment(\.drArea, .study)
        .accessibilityElement(children: .contain)
        // Hides the screen underneath from VoiceOver.
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { leave() }
        .onAppear { used = study.session?.plan }
    }

    private func leave() {
        switch overlay {
        case .rest, .restOver: readOn()
        case .done: study.closeDone()
        }
    }

    private func readOn() {
        let id = study.session?.documentID
        study.readOn()
        // The page is usually still open under the break, and is left as it is.
        if let id, library.document(id) != nil, model.route != .reader(id) { model.open(id) }
    }

    // MARK: Breaks

    @ViewBuilder
    private var rest: some View {
        ScreenTitle("Time for a break")
        Text("Look at something far away. Stand up if you like.")
            .font(ChromeFont.serifTitle(.title2))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        // The tone can only be heard while the app stays on the screen.
        if study.settings.chime && study.settings.keepAwake {
            ScreenNote("You can turn the phone over. One quiet tone calls you back.")
        }
        if let session = study.session, let minutes = study.minutesLeft {
            AreaCard {
                StudyTime(time: Text(StudyWords.timeLeft(minutes)),
                          lines: [Text(StudyWords.roundDone(session.round, of: session.plan.rounds))])
            }
        }
        breakButtons
    }

    @ViewBuilder
    private var restOver: some View {
        ScreenTitle("The break is over. Continue when you like.")
        breakButtons
    }

    @ViewBuilder
    private var breakButtons: some View {
        AreaButton("Continue reading", symbol: "book") { readOn() }
        AreaButton("End the session", kind: .line) { study.stop() }
    }

    // MARK: Done

    @ViewBuilder
    private var done: some View {
        let document = study.session?.documentID.flatMap { library.document($0) }
        ScreenTitle(Text(StudyWords.wasRead(study.minutesRead)))
        if let document {
            DoneCard(document: document)
            AreaButton("Continue reading", symbol: "book") {
                study.closeDone()
                if model.route != .reader(document.id) { model.open(document.id) }
            }
        }
        AreaButton("Back to the Library", kind: .line) {
            study.closeDone()
            model.openTab(.library)
        }
        if let used {
            SectionTitle("Next time")
            ScreenNote("Was that a good length for you?")
            WrapRow {
                ForEach(NextLength.allCases.filter { $0.plan(after: used) != nil }, id: \.self) { answer in
                    ChoicePill(title: title(answer), selected: next == answer, fillsWidth: typeSize.isAccessibilitySize) {
                        choose(answer, after: used)
                    }
                }
            }
        }
    }

    private func title(_ answer: NextLength) -> Text {
        switch answer {
        case .shorter: return Text("Shorter")
        case .same: return Text("The same")
        case .longer: return Text("Longer")
        }
    }

    private func choose(_ answer: NextLength, after used: StudyPlan) {
        guard let plan = answer.plan(after: used) else { return }
        next = answer
        study.settings.plan = plan
        if plan.kind == .own { study.settings.own = plan }
    }
}

/// What was read, and that the place is kept.
private struct DoneCard: View {
    let document: Document

    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        AreaCard {
            Painted { paint in
                RowStack {
                    BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 74, radius: 8)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: document.title)
                            .font(ChromeFont.serifTitle(.title3))
                            .foregroundStyle(theme.textColor)
                            .lineLimit(3)
                        Group {
                            Text(verbatim: place)
                            Text("Your place is saved.")
                        }
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(paint.small)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: "\(document.id) \(document.wordCount)") { await ChapterShelf.shared.load(document) }
    }

    /// The chapter the person is in, or how far the text is read when it has none.
    private var place: String {
        if let chapters = ChapterShelf.shared.chapters(of: document),
           let chapter = Chapters.current(chapters, at: document.position), !chapter.title.isEmpty {
            return chapter.title
        }
        return LibraryWords.readLine(position: document.position, finished: document.finished == true, progress: document.progress)
    }
}
