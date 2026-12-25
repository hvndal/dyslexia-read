import SwiftUI
import UIKit
import UniformTypeIdentifiers
import DRCore

/// Every way a text comes in: paste, a file, a photographed page, a web link, and the free books.
struct AddTextView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    @State private var pickingFile = false
    @State private var choosingScan = false
    @State private var scan = PageScan()

    @State private var showsLink = false
    @State private var link = ""
    @State private var linkProblem: String?
    @State private var isFetching = false
    @State private var fetchTask: Task<Void, Never>?

    /// EPUB and PDF, plain text, and Markdown under either of its type names.
    private static let importTypes: [UTType] = {
        var types: [UTType] = [.plainText, .epub, .pdf]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let md2 = UTType("net.daringfireball.markdown") { types.append(md2) }
        return types
    }()

    var body: some View {
        ScreenScroll(spacing: 12) {
            BackButton()
            ScreenTitle(Text("Add a text"))
            LibraryMessages(takePhotos: scanPage)
            PageScanStatus(scan: scan)
            paste
            file
            scanRows
            webLink
            books
            SmallPrint(Text("You can also press Share in Safari, Mail or Files and choose Send to reader."))
            SmallPrint(Text("Your texts stay on this device. There are no accounts and no tracking."))
        }
        .environment(\.drArea, .library)
        .pageScanner(scan, finished: addScan)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: Self.importTypes) { result in
            handlePicked(result)
        }
        .onDisappear { fetchTask?.cancel() }
    }

    // MARK: Paste

    private var paste: some View {
        AreaCard(area: .library, spacing: 8) {
            RowStack {
                IconTile(symbol: "doc.on.clipboard", area: .library)
                RowWords(title: Text("Paste text"), detail: Text("Copy it anywhere, then drop it in here"), onTint: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PasteTextButton()
            AreaButton(Text("Write or paste by hand"), kind: .plain) { model.go(.paste) }
        }
    }

    // MARK: File

    private var file: some View {
        AreaLink(title: Text("Choose a file"), detail: Text("PDF and EPUB books. Text files are free"),
                 symbol: "doc", area: .read, needsPlus: !library.isPlus) {
            library.clearMessages()
            pickingFile = true
        }
        .disabled(library.isImporting)
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            // The file is read first. If it needs Plus, the offer then shows what was chosen.
            library.importFile(at: url) { FileOpener.finish($0, model: model, library: library) }
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            library.errorMessage = String(localized: "Could not open that file. Try another one.")
        }
    }

    // MARK: Scan

    @ViewBuilder
    private var scanRows: some View {
        AreaLink(title: Text("Scan a page"), detail: Text("Take a photo of a book or a letter"),
                 symbol: "camera", area: .study, needsPlus: !library.isPlus) {
            model.showPlus(.scan) {
                if PageScan.hasCamera { choosingScan = true } else { scan.choosePhoto() }
            }
        }
        if choosingScan {
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Take a photo"), symbol: "camera", area: .study, fillsWidth: false) { scan.takePhoto() }
                AreaButton(Text("Choose a photo"), symbol: "photo", kind: .tint, area: .study, fillsWidth: false) { scan.choosePhoto() }
            }
            SmallPrint(Text("The photos are read on your phone and are not kept."))
        }
    }

    /// "Take photos of the pages" under a message about a PDF of pictures.
    private func scanPage() {
        model.showPlus(.scan) { scan.start() }
    }

    private func addScan(_ pages: [String]) {
        library.clearMessages()
        guard let document = library.addScan(pages, title: "") else { return }
        if model.route == .addText { model.open(document.id) }
    }

    // MARK: Web link

    @ViewBuilder
    private var webLink: some View {
        AreaLink(title: Text("From a web link"), detail: Text("Lagom gets the article, without the ads"),
                 symbol: "link", area: .listen, needsPlus: !library.isPlus) {
            showsLink.toggle()
        }
        if showsLink { linkForm }
    }

    /// A field for the address, one button, and the plain note that it goes online.
    private var linkForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $link, prompt: Text("Web link").foregroundColor(theme.mutedColor))
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.surfaceColor))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
                .accessibilityLabel(Text("Web link"))
                .accessibilityHint(Text("Paste the address of a web page or a public post"))
            AreaButton(Text("Fetch from link (online)"), area: .listen) { startFetch() }
                .disabled(isFetching)
                .accessibilityHint(Text("Uses the internet to get the text of this link and adds it to your library"))
            SmallPrint(Text("Uses the internet only when you tap this."))
            if !library.isPlus { SmallPrint(Text("Fetching from a link is part of Lagom Plus.")) }
            if isFetching { SmallPrint(Text("Fetching the text.")) }
            if let linkProblem { ProblemWords(message: linkProblem) }
        }
    }

    /// The only thing on this screen that reaches the network, and only because the person asked.
    private func startFetch() {
        guard !isFetching else { return }
        // An address that cannot be read never leads to an offer.
        if let problem = Self.problem(with: link) {
            linkProblem = problem.message
            UIAccessibility.post(notification: .announcement, argument: problem.message)
            return
        }
        guard library.isPlus else {
            model.showPlus(.fetchLink) {
                library.isPlus = true
                startFetch()
            }
            return
        }
        library.clearMessages()
        linkProblem = nil
        isFetching = true
        let raw = link
        fetchTask = Task {
            let result = await library.fetchLink(raw)
            // The screen was closed while it loaded: nothing was saved, and there is nothing to update.
            if Task.isCancelled { return }
            isFetching = false
            switch result {
            case .success:
                model.go(.library)
            case .failure(let failure):
                linkProblem = failure.message
                UIAccessibility.post(notification: .announcement, argument: failure.message)
            }
        }
    }

    private static func problem(with link: String) -> LinkFetchFailure? {
        switch LinkPolicy.prepare(link) {
        case .failure(let failure): return failure
        case .success(let url): return LinkPolicy.metaFailure(for: url)
        }
    }

    // MARK: Free books

    private var books: some View {
        AreaLink(title: Text("Free picture books"), detail: Text("\(Int(library.books.count)) books that are already here"),
                 symbol: "book", area: .comfort) {
            model.go(.gallery)
        }
    }
}

/// The system's Paste button: one tap adds what was copied and opens it, without asking for permission first.
struct PasteTextButton: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.drAreaStrength) private var strength

    var body: some View {
        PasteButton(payloadType: String.self) { strings in
            Task { @MainActor in add(strings.joined(separator: "\n\n")) }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(AreaPaint(theme: theme, area: .library, strength: strength).fill)
        .frame(minHeight: 48)
    }

    private func add(_ text: String) {
        library.clearMessages()
        if let document = library.addDocument(title: "", text: text) { model.open(document.id) }
    }
}
