import SwiftUI
import DRCore

/// The Study tab: how long, what to read and which sound. While a session runs, its card stands in place of the choices.
struct StudyView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let document = text
        ScreenScroll {
            ScreenTitle("Study")
            if study.isRunning {
                runningCard
            } else {
                lengthPills
                planCard
            }
            SoundSection()
        }
        .environment(\.drArea, .study)
        .task(id: TextKey(id: document?.id, words: document?.wordCount)) {
            if let document { await ChapterShelf.shared.load(document) }
        }
        .onDisappear { study.endTrying() }
    }

    /// A text whose words have changed has other chapters.
    private struct TextKey: Equatable {
        let id: UUID?
        let words: Int?
    }

    private var text: Document? {
        StudyWords.text(lastID: study.settings.lastDocumentID, newestFirst: library.documents, waiting: library.waitingForPlusIDs)
    }

    /// nil without a text, and for the moment until its chapters are known.
    private var chapters: [Chapter]? {
        text.flatMap { ChapterShelf.shared.chapters(of: $0) }
    }

    private var chapter: Chapter? {
        guard let text, let chapters else { return nil }
        return Chapters.current(chapters, at: text.position)
    }

    // MARK: Choosing

    private var lengthPills: some View {
        WrapRow {
            pill(.short, Text("10 min"))
            pill(.classic, Text("25 min"))
            pill(.long, Text("50 min"))
            pill(.chapter, Text("One chapter"))
            ChoicePill(title: Text("My own"), selected: study.settings.plan.kind == .own, fillsWidth: typeSize.isAccessibilitySize) {
                model.go(.ownSession)
            }
        }
    }

    private func pill(_ plan: StudyPlan, _ title: Text) -> some View {
        ChoicePill(title: title, selected: study.settings.plan.kind == plan.kind, fillsWidth: typeSize.isAccessibilitySize) {
            study.settings.plan = plan
        }
    }

    private var planCard: some View {
        let plan = StudyWords.plan(study.settings)
        return AreaCard {
            StudyTime(time: plan.kind == .chapter ? Text("One chapter") : Text(StudyWords.length(plan.readMinutes)),
                      lines: planLines(plan))
            StudyTextRow(document: text, chapter: chapter) { model.go(.chooseText) }
            if let text {
                if plan.kind == .chapter, let chapters, chapters.isEmpty {
                    CardNote("This text has no chapters. Choose another length, or another text.")
                } else {
                    AreaButton("Start reading", symbol: "play") {
                        study.start(plan, documentID: text.id)
                        model.open(text.id)
                    }
                    .disabled(plan.kind == .chapter && chapters == nil)
                }
            }
            CardNote("Skip or stop any time. No streaks.", centered: true)
        }
    }

    private func planLines(_ plan: StudyPlan) -> [Text] {
        if plan.kind == .chapter { return chapterMinutes.map { [Text(StudyWords.about($0))] } ?? [] }
        guard plan.rounds > 1 else { return [] }
        return [Text(StudyWords.breakAfter(plan.restMinutes)), Text(StudyWords.rounds(plan.rounds))]
    }

    /// Minutes to the end of the chapter at this person's pace.
    private var chapterMinutes: Int? {
        guard let text, let chapter else { return nil }
        let words = max(0, chapter.words.upperBound - max(text.position, chapter.words.lowerBound))
        return max(1, model.pace.minutes(for: words))
    }

    // MARK: A session runs

    private var runningCard: some View {
        AreaCard {
            StudyTime(time: runningTime, lines: study.isPaused ? [Text("Paused")] : [])
            if let document = study.session?.documentID.flatMap({ library.document($0) }) {
                Text(verbatim: document.title)
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            AreaButton("Continue reading", symbol: "book") { readOn() }
            // One button for both, so VoiceOver stays on it and says the new word.
            AreaButton(study.isPaused ? Text("Go on") : Text("Pause"), symbol: study.isPaused ? "play" : "pause", kind: .line) {
                if study.isPaused { study.resume() } else { study.pause() }
            }
            AreaButton("End the session", kind: .plain) { study.stop() }
        }
    }

    private var runningTime: Text {
        // After the last round there is no break.
        if study.isFinishing, let session = study.session, session.round < session.plan.rounds {
            return Text("Time for a break")
        }
        if let minutes = study.minutesLeft { return Text(StudyWords.timeLeft(minutes)) }
        return Text("To the end of the chapter")
    }

    private func readOn() {
        if study.isPaused { study.resume() }
        switch study.session?.phase {
        case .resting, .restOver: study.readOn()
        default: study.soundGoesOn()
        }
        if let id = study.session?.documentID, library.document(id) != nil {
            model.open(id)
        } else {
            model.openTab(.library)
        }
    }
}

/// The time on a card, in the largest words of the Study screens, and one or two plain lines under it.
struct StudyTime: View {
    let time: Text
    var lines: [Text] = []

    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted { paint in
            VStack(spacing: 4) {
                time
                    .font(ChromeFont.label(.largeTitle, bold: true))
                    .foregroundStyle(paint.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(lines.indices, id: \.self) { index in
                    lines[index]
                        .font(ChromeFont.label(.body))
                        .foregroundStyle(theme.textColor)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Small words on a tinted card, in a tone that can still be read there.
struct CardNote: View {
    let text: Text
    var centered = false

    init(_ text: LocalizedStringKey, centered: Bool = false) {
        self.init(Text(text), centered: centered)
    }

    init(_ text: Text, centered: Bool = false) {
        self.text = text
        self.centered = centered
    }

    var body: some View {
        Painted { paint in
            text
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(paint.small)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        }
    }
}

/// The text a session will open, where it will start, and a way to choose another one.
struct StudyTextRow: View {
    let document: Document?
    var chapter: Chapter?
    /// With its cover, on the page instead of on a card.
    var showsCover = false
    let change: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        if let document {
            RowStack(spacing: 12) {
                if showsCover {
                    BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 44, radius: 6)
                }
                words(document)
                AreaButton("Change", kind: .plain, fillsWidth: false, compact: true, action: change)
                    .accessibilityHint(Text("Choose a text"))
            }
        } else {
            AreaButton("Choose something to read", symbol: "books.vertical", kind: .line, action: change)
        }
    }

    private func words(_ document: Document) -> some View {
        Painted { paint in
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: document.title)
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .lineLimit(3)
                Group {
                    if let chapter {
                        if chapter.title.isEmpty {
                            Text("Beginning")
                        } else {
                            Text(verbatim: chapter.title)
                        }
                    }
                    // Read to the last word is finished too: version 1.1 kept no mark for it.
                    if document.finished == true || document.progress >= 1 {
                        Text("Finished")
                    } else if document.position > 0 {
                        Text("From where you stopped")
                    } else {
                        Text("From the start")
                    }
                }
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(showsCover ? theme.mutedColor : paint.small)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Background sound": silence or one of the sounds. A Plus sound can be heard before the offer is answered.
private struct SoundSection: View {
    @Environment(AppModel.self) private var model
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Painted(area: .listen) { paint in
                    Image(systemName: "headphones")
                        .font(ChromeFont.label(.title2))
                        .foregroundStyle(paint.ink)
                }
                .accessibilityHidden(true)
                Text("Background sound")
                    .font(ChromeFont.serifTitle(.title2))
                    .foregroundStyle(theme.textColor)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.top, 8)
            if !study.isRunning || study.isPaused {
                SmallPrint("Tap a sound to hear it. A sample lasts 20 seconds.")
            }
            LazyVGrid(columns: columns, spacing: 10) {
                tile(nil)
                ForEach(StudySound.allCases) { sound in
                    tile(sound)
                }
            }
            if study.chosenSound != nil || study.trying != nil {
                volumeRow
            }
            SmallPrint("Some people like a steady sound. Others read better in silence.")
        }
    }

    /// Fewer columns for larger words, so that no name is broken in the middle.
    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : (typeSize > .large ? 2 : 3)
        return Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: count)
    }

    private func tile(_ sound: StudySound?) -> some View {
        let chosen = study.chosenSound == sound
        let needsPlus = (sound?.isPlus ?? false) && !study.isPlus
        let name = Text(StudyWords.soundName(sound))
        return Painted(area: .listen) { paint in
            Button {
                tap(sound)
            } label: {
                VStack(spacing: 6) {
                    // Where there is no room beside the symbol, the tag stands under it.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) { marks(sound, chosen: chosen, needsPlus: needsPlus, paint: paint) }
                        VStack(spacing: 4) { marks(sound, chosen: chosen, needsPlus: needsPlus, paint: paint) }
                    }
                    name
                        .font(ChromeFont.label(.subheadline, bold: chosen))
                        .foregroundStyle(chosen ? paint.ink : theme.textColor)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(paint.tint))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(chosen ? paint.ink : theme.borderColor, lineWidth: chosen ? 2 : 1)
                )
            }
            .buttonStyle(PressTintStyle(radius: 16))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityValue(needsPlus ? Text("Part of Lagom Plus") : Text(verbatim: ""))
            .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        }
    }

    @ViewBuilder
    private func marks(_ sound: StudySound?, chosen: Bool, needsPlus: Bool, paint: AreaPaint) -> some View {
        Image(systemName: chosen ? "checkmark" : StudyWords.soundSymbol(sound))
            .font(ChromeFont.label(.body))
            .foregroundStyle(paint.ink)
        if needsPlus { PlusTag(area: .listen) }
    }

    /// The same five steps as in Settings.
    private var volumeRow: some View {
        let volume = study.settings.volume
        let quieter = SettingsVolume.next(after: volume, louder: false)
        let louder = SettingsVolume.next(after: volume, louder: true)
        return StepRow(
            title: Text("Volume"),
            value: Text(StudyWords.volume(volume)),
            canLess: quieter != nil,
            canMore: louder != nil,
            divider: false,
            onLess: { if let quieter { study.setVolume(quieter) } },
            onMore: { if let louder { study.setVolume(louder) } }
        )
    }

    private func tap(_ sound: StudySound?) {
        if let sound, sound.isPlus, !study.isPlus {
            study.tryOut(sound)
            model.offerPlus(.sounds, then: { choose(sound) }, declined: { study.endTrying() })
        } else {
            choose(sound)
        }
    }

    private func choose(_ sound: StudySound?) {
        study.choose(sound)
        // A paused session and its breaks are silent. The choice is made by ear there too.
        if sound != nil && study.heard == nil { study.tryOut(sound) }
    }
}
