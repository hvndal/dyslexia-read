import SwiftUI
import DRCore

/// Home. The text read last, the person's own texts, links that wait, the free books, and what else the app can do.
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.drTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var editing = false
    /// The name that is being typed, or the question before removing. VoiceOver's "Remove" action asks it outside of editing.
    @State private var edit: TextEdit?
    /// Where texts stood before "Mark as not started", as long as the list is edited.
    @State private var startedOver: [UUID: TextPlace] = [:]

    var body: some View {
        ScreenScroll(maxWidth: 900) {
            header
            LibraryMessages(takePhotos: takePhotos)
            PageScanStatus()
            if model.showsWhatsNew { whatsNew }
            texts
            links
            freeBooks
            tryCard
            if !purchases.isPlus { plusCard }
            SmallPrint(Text("Your texts stay on this device. There are no accounts and no tracking."))
        }
        .environment(\.drArea, .library)
        .saysLibraryMessages()
        .pageScanner(on: .library)
        // A fetch has started, or a fetch failed: say so, because the row changes without anything moving.
        .onChange(of: library.fetchingLinkIDs) { old, new in
            if !new.subtracting(old).isEmpty { LibraryVoice.say(String(localized: "Fetching the text.")) }
        }
        .onChange(of: library.linkFailures) { old, new in
            for (id, failure) in new where old[id] != failure { LibraryVoice.say(failure.message) }
        }
        .onChange(of: library.documents.isEmpty) { _, empty in
            if empty { stopEditing() }
        }
        // A name that was typed is kept, whichever way the screen is left. Only "Cancel" drops it.
        .onDisappear { saveName() }
        .task { if !purchases.isPlus { await purchases.loadProducts() } }
    }

    private var header: some View {
        // "Bibliothek" and "Text hinzufügen" do not fit beside each other on a small phone.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                ScreenTitle(Text("Library"))
                addButton
            }
            VStack(alignment: .leading, spacing: 10) {
                ScreenTitle(Text("Library"))
                addButton
            }
        }
    }

    private var addButton: some View {
        AreaButton(Text("Add a text"), symbol: "plus", area: .library, fillsWidth: false) {
            // "Added ..." is old news on the next screen, which shows messages too.
            library.infoMessage = nil
            model.go(.addText)
        }
    }

    // MARK: After an update

    private var whatsNew: some View {
        AreaCard(area: .library) {
            Text("New in Lagom")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            Text("Your texts, places and settings are just as you left them.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
            newLine("photo", Text("Free books with pictures"))
            newLine("arrow.up.and.down", Text("Scroll, if you like that better than pages"))
            newLine("timer", Text("A study timer with quiet sounds"))
            newLine("doc", Text("PDFs open without the clutter"))
            RowStack(spacing: 10) {
                AreaButton(Text("Show me")) {
                    model.dismissWhatsNew()
                    model.go(.gallery)
                }
                AreaButton(Text("Got it"), kind: .line) { model.dismissWhatsNew() }
            }
        }
    }

    private func newLine(_ symbol: String, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Painted { paint in
                Image(systemName: symbol)
                    .foregroundStyle(paint.ink)
                    .frame(minWidth: 24)
            }
            .accessibilityHidden(true)
            text.fixedSize(horizontal: false, vertical: true)
        }
        .font(ChromeFont.label(.body))
        .foregroundStyle(theme.textColor)
        .accessibilityElement(children: .combine)
    }

    // MARK: Texts

    private var firstDay: some View {
        AreaCard(area: .library) {
            Text("Your own texts will be here")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Copied a letter, homework or a web page? Paste it here and it turns into a calm page.")
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
            PasteTextButton()
        }
    }

    @ViewBuilder
    private var texts: some View {
        let documents = library.documents
        let current = LibraryWords.current(documents)
        // The current text is on the card already. While editing it is in the list too, so it can be renamed or removed.
        let listed = editing ? documents : documents.filter { $0.id != current?.id }
        if documents.count == 1, let current {
            // With one text, the title goes above its card. Under it, it would stand over an empty list.
            textsTitle
            card(current)
            if !listed.isEmpty { rows(listed) }
            if !LibraryWords.hasOwnTexts(documents) { firstDay }
        } else {
            if let current { card(current) }
            if !LibraryWords.hasOwnTexts(documents) { firstDay }
            if !documents.isEmpty { textsTitle }
            if !listed.isEmpty { rows(listed) }
        }
    }

    private func card(_ document: Document) -> some View {
        CurrentTextCard(document: document) { listening in open(document, listening: listening) }
    }

    private var textsTitle: some View {
        LinkedTitle(title: LocalizedStringKey("Your texts"), link: editing ? Text("Done") : Text("Edit")) {
            if editing { stopEditing() } else { editing = true }
        }
    }

    private func rows(_ documents: [Document]) -> some View {
        let count = sizeClass == .regular && !typeSize.isAccessibilitySize ? 2 : 1
        let columns = Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: count)
        // Asked once, not for each of 300 rows.
        let waiting = library.waitingForPlusIDs
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
            ForEach(documents) { document in
                if editing || edit?.id == document.id {
                    EditTextRow(document: document, edit: $edit, isStartedOver: startedOver[document.id] != nil,
                                begin: { begin($0, document) }, saveName: saveName,
                                startOver: { startOver(document) }, putBack: { putBack(document.id) })
                } else {
                    TextRow(document: document,
                            isWaiting: waiting.contains(document.id),
                            open: { open(document) },
                            // The question stands in this row and the others stay as they are, so nothing is out of reach.
                            remove: { begin(.removing, document) })
                }
            }
        }
    }

    private func open(_ document: Document, listening: Bool = false) {
        if library.isWaitingForPlus(document.id) {
            model.showPlus(.shareSaves) { [model] in model.open(document.id, listening: listening) }
        } else {
            model.open(document.id, listening: listening)
        }
    }

    // MARK: Editing

    private func begin(_ step: TextEdit.Step, _ document: Document) {
        saveName()
        edit = TextEdit(id: document.id, step: step, name: document.title)
    }

    private func saveName() {
        guard let done = edit, done.step == .renaming else { return }
        library.rename(done.id, to: done.name)
        edit = nil
    }

    private func stopEditing() {
        saveName()
        edit = nil
        startedOver = [:]
        editing = false
    }

    private func startOver(_ document: Document) {
        startedOver[document.id] = TextPlace(position: document.position, finished: document.finished)
        library.startOver(document.id)
    }

    /// "Put it back": the place from before, without moving the text to the top of the list.
    private func putBack(_ id: UUID) {
        guard let place = startedOver.removeValue(forKey: id), var document = library.document(id) else { return }
        document.position = place.position
        document.finished = place.finished
        library.save(document)
    }

    // MARK: Links, books, cards

    @ViewBuilder
    private var links: some View {
        if !library.pendingLinks.isEmpty {
            SectionTitle(LocalizedStringKey("Links waiting"))
            SmallPrint(Text("Uses the internet only when you tap Fetch text (online)."))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(library.pendingLinks) { link in
                    PendingLinkRow(link: link)
                }
            }
        }
    }

    @ViewBuilder
    private var freeBooks: some View {
        let books = library.books
        if !books.isEmpty {
            LinkedTitle(title: LocalizedStringKey("Free picture books"), link: Text("See all \(Int(books.count))")) { model.go(.gallery) }
            let wide = sizeClass == .regular
            let columns = LibraryWords.coverColumns(wide: wide, letters: typeSize.forCovers)
            // Ten on an iPad, and eight where four stand side by side, so the last row is full.
            CoverGrid(items: Array(books.prefix(wide ? (columns == 5 ? 10 : 8) : 6)), columns: columns) { book in
                BookCell(book: book, showsTime: false)
            }
        }
    }

    private var tryCard: some View {
        AreaLink(title: Text("What feels easier to read?"), detail: Text("Compare two pages side by side. Free."),
                 symbol: "eyeglasses", area: .tryout) {
            model.go(.tryHub)
        }
    }

    private var plusCard: some View {
        AreaCard(area: .library) {
            Text("Lagom Plus")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(PlusBenefit.main.prefix(1))) { PlusBenefitRow(benefit: $0) }
            ForEach(Array(PlusBenefit.others.filter { $0.symbol == "camera" })) { PlusBenefitRow(benefit: $0) }
            ForEach(PlusBenefit.main.filter { $0.symbol == "moon" }) { PlusBenefitRow(benefit: $0) }
            PlusBuyButton(purchases: purchases)
            CardPrint(Text("One payment. No subscription. Reading stays free."))
            PlusStoreLine(purchases: purchases)
            AreaButton(Text("What Plus includes"), kind: .plain) { model.showPlus() }
        }
    }

    // MARK: Scanning

    private func takePhotos() {
        model.showPlus(.scan) { PageScan.shared.start() }
    }
}

/// A section title with its word button. At the accessibility text sizes the button stands under the title, because side by
/// side there is no room for the words of either.
private struct LinkedTitle: View {
    let title: LocalizedStringKey
    let link: Text
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title)
                AreaButton(link, kind: .plain, fillsWidth: false, compact: true, action: action)
            }
        } else {
            SectionTitle(title, link: link, action: action)
        }
    }
}
