import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers
import DRCore

/// Every way a text comes in: paste, a file, a photographed page, a web link, and the free books.
struct AddTextView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    @State private var pickingFile = false
    private let scan = PageScan.shared
    private let form = LinkForm.shared

    private enum Place { case top }

    /// EPUB and PDF, plain text, and Markdown under either of its type names.
    private static let importTypes: [UTType] = {
        var types: [UTType] = [.plainText, .epub, .pdf]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let md2 = UTType("net.daringfireball.markdown") { types.append(md2) }
        return types
    }()

    var body: some View {
        ScrollViewReader { page in
            ScreenScroll(spacing: 12) {
                BackButton()
                ScreenTitle(Text("Add a text"))
                    .id(Place.top)
                LibraryMessages(takePhotos: scanPage)
                PageScanStatus()
                paste
                file
                scanRows
                webLink
                books
                SmallPrint(Text("You can also press Share in Safari, Mail or Files and choose Send to reader."))
                SmallPrint(Text("Your texts stay on this device. There are no accounts and no tracking."))
            }
            // The answer to a tap stands at the top. With large letters the button may be far below it.
            .onChange(of: news) { _, news in
                if news.contains(where: { $0 != nil }) { page.scrollTo(Place.top, anchor: .top) }
            }
        }
        .environment(\.drArea, .library)
        .saysLibraryMessages()
        .pageScanner(on: .addText)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: Self.importTypes) { result in
            handlePicked(result)
        }
        // Leaving the screen while a link loads stops it, and nothing is saved.
        .onDisappear { if model.route != .addText { form.cancel() } }
    }

    /// Changes when there is something new to see at the top of the screen.
    private var news: [String?] {
        [library.errorMessage, library.infoMessage, scan.problem,
         library.isImporting ? "file" : nil, scan.reading != nil ? "photos" : nil]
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
            library.importFile(at: url) { [model, library] result in
                let waits = result == .failure(.needsPlus)
                // Somebody who went on to read is not pulled away: the library says what was added, or why not.
                guard waits || model.route == .addText || model.route == .library else { return }
                FileOpener.finish(result, model: model, library: library)
                // The text itself is on the screen now.
                if case .success = result { library.infoMessage = nil }
            }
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
            model.showPlus(.scan) { [scan] in scan.choose() }
        }
        .accessibilityValue(library.isPlus && PageScan.hasCamera ? choices(shown: scan.isChoosing) : Text(verbatim: ""))
        // A second scan would drop the first one.
        .disabled(scan.reading != nil)
        if scan.isChoosing {
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Take a photo"), symbol: "camera", area: .study, fillsWidth: false) { scan.takePhoto() }
                AreaButton(Text("Choose a photo"), symbol: "photo", kind: .tint, area: .study, fillsWidth: false) { scan.choosePhoto() }
            }
            SmallPrint(Text("The photos are read on this device and are not kept."))
        }
    }

    private func choices(shown: Bool) -> Text {
        shown ? Text("Choices shown") : Text("Choices hidden")
    }

    /// "Take photos of the pages" under a message about a PDF of pictures.
    private func scanPage() {
        model.showPlus(.scan) { [scan] in scan.start() }
    }

    // MARK: Web link

    @ViewBuilder
    private var webLink: some View {
        AreaLink(title: Text("From a web link"), detail: Text("Lagom gets the article, without the ads"),
                 symbol: "link", area: .listen, needsPlus: !library.isPlus) {
            form.isOpen.toggle()
        }
        .accessibilityValue(choices(shown: form.isOpen))
        if form.isOpen { linkForm }
    }

    /// A field for the address, one button, and the plain note that it goes online.
    private var linkForm: some View {
        @Bindable var form = form
        return VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $form.link, prompt: Text("Web link").foregroundColor(theme.mutedColor))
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
                .disabled(form.isFetching)
                .accessibilityHint(Text("Uses the internet to get the text of this link and adds it to your library"))
            SmallPrint(Text("Uses the internet only when you tap this."))
            if !library.isPlus { SmallPrint(Text("Fetching from a link is part of Lagom Plus.")) }
            if form.isFetching { SmallPrint(Text("Fetching the text.")) }
            if let problem = form.problem { ProblemWords(message: problem) }
        }
        // The reason may no longer be true once the address is changed.
        .onChange(of: form.link) { _, _ in form.forgetProblem() }
    }

    /// The only thing on this screen that reaches the network, and only because the person asked. A link that cannot be read
    /// never leads to an offer.
    private func startFetch() {
        guard form.checkLink() else { return }
        model.showPlus(.fetchLink) { [form, model, library] in form.fetch(model: model, library: library) }
    }

    // MARK: Free books

    private var books: some View {
        AreaLink(title: Text("Free picture books"), detail: Text("\(Int(library.books.count)) books that are already here"),
                 symbol: "book", area: .comfort) {
            model.go(.gallery)
        }
    }
}

/// "From a web link". What was typed stays when the screen is left, also for the screen where Lagom Plus is bought.
@MainActor
@Observable
final class LinkForm {
    static let shared = LinkForm()

    var isOpen = false
    var link = ""
    private(set) var problem: String?
    private(set) var isFetching = false
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Looks at the address without going online, and says what is wrong with it.
    func checkLink() -> Bool {
        switch LinkPolicy.prepare(link) {
        case .failure(let failure):
            tell(failure)
            return false
        case .success(let url):
            guard let failure = LinkPolicy.metaFailure(for: url) else { return true }
            tell(failure)
            return false
        }
    }

    func fetch(model: AppModel, library: LibraryModel) {
        guard !isFetching else { return }
        problem = nil
        isFetching = true
        LibraryVoice.say(String(localized: "Fetching the text."))
        let raw = link
        task = Task { [weak self] in
            let result = await library.fetchLink(raw)
            // The screen was closed while it loaded: nothing was saved, and there is nothing to update.
            guard let self, !Task.isCancelled else { return }
            self.isFetching = false
            switch result {
            case .success:
                self.isOpen = false
                self.link = ""
                model.go(.library)
            case .failure(let failure):
                self.tell(failure)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isFetching = false
    }

    func forgetProblem() {
        problem = nil
    }

    private func tell(_ failure: LinkFetchFailure) {
        problem = failure.message
        LibraryVoice.say(failure.message)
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
