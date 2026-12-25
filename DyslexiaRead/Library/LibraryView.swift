import SwiftUI
import UIKit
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
    /// The text VoiceOver's "Remove" action was used on: it opens in edit mode with the question already asked.
    @State private var askedToRemove: UUID?
    @State private var scan = PageScan()

    var body: some View {
        ScreenScroll(maxWidth: 900) {
            header
            LibraryMessages(takePhotos: takePhotos)
            PageScanStatus(scan: scan)
            if model.showsWhatsNew { whatsNew }
            if library.documents.isEmpty {
                firstDay
            } else {
                texts
            }
            links
            freeBooks
            tryCard
            if !purchases.isPlus { plusCard }
            SmallPrint(Text("Your texts stay on this device. There are no accounts and no tracking."))
        }
        .environment(\.drArea, .library)
        .pageScanner(scan, finished: addScan)
        // A fetch has started, or a fetch failed: say so, because the row changes without anything moving.
        .onChange(of: library.fetchingLinkIDs) { old, new in
            if !new.subtracting(old).isEmpty {
                UIAccessibility.post(notification: .announcement, argument: String(localized: "Fetching the text."))
            }
        }
        .onChange(of: library.linkFailures) { old, new in
            for (id, failure) in new where old[id] != failure {
                UIAccessibility.post(notification: .announcement, argument: failure.message)
            }
        }
        .task { await purchases.loadProducts() }
    }

    private var header: some View {
        RowStack {
            ScreenTitle(Text("Library"))
            AreaButton(Text("Add a text"), symbol: "plus", area: .library, fillsWidth: false) { model.go(.addText) }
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
            WrapRow(spacing: 10, lineSpacing: 8) {
                AreaButton(Text("Show me"), fillsWidth: false) {
                    model.dismissWhatsNew()
                    model.go(.gallery)
                }
                AreaButton(Text("Got it"), kind: .line, fillsWidth: false) { model.dismissWhatsNew() }
            }
        }
    }

    private func newLine(_ symbol: String, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .frame(minWidth: 24)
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
        let current = LibraryWords.current(library.documents)
        if let current {
            CurrentTextCard(document: current) { listening in open(current, listening: listening) }
        }
        SectionTitle(LocalizedStringKey("Your texts"), link: editing ? Text("Done") : Text("Edit")) {
            editing.toggle()
            askedToRemove = nil
        }
        // The current text is on the card already. While editing it is in the list too, so it can be renamed or removed.
        rows(editing ? library.documents : library.documents.filter { $0.id != current?.id })
    }

    private func rows(_ documents: [Document]) -> some View {
        let count = sizeClass == .regular && !typeSize.isAccessibilitySize ? 2 : 1
        let columns = Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: count)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
            ForEach(documents) { document in
                if editing {
                    EditTextRow(document: document, startsRemoving: document.id == askedToRemove)
                } else {
                    TextRow(document: document,
                            isWaiting: library.isWaitingForPlus(document.id),
                            open: { open(document) },
                            remove: {
                                askedToRemove = document.id
                                editing = true
                            })
                }
            }
        }
    }

    private func open(_ document: Document, listening: Bool = false) {
        if library.isWaitingForPlus(document.id) {
            model.showPlus(.shareSaves) { model.go(.reader(document.id)) }
        } else {
            model.open(document.id, listening: listening)
        }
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
            SectionTitle(LocalizedStringKey("Free picture books"), link: Text("See all \(Int(books.count))")) { model.go(.gallery) }
            let wide = sizeClass == .regular
            let columns = LibraryWords.coverColumns(wide: wide, largeText: typeSize.isAccessibilitySize,
                                                    largestText: typeSize >= .accessibility3)
            CoverGrid(items: Array(books.prefix(wide ? 10 : 6)), columns: columns) { book, width in
                BookCell(book: book, width: width)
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
            SmallPrint(Text("One payment. No subscription. Reading stays free."))
            PlusStoreLine(purchases: purchases)
            AreaButton(Text("What Plus includes"), kind: .plain) { model.go(.plus) }
        }
    }

    // MARK: Scanning

    private func takePhotos() {
        model.showPlus(.scan) { scan.start() }
    }

    private func addScan(_ pages: [String]) {
        guard let document = library.addScan(pages, title: "") else { return }
        // Somebody who went elsewhere while the pages were read is not pulled away.
        if model.route == .library { model.open(document.id) }
    }
}
