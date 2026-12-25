import Foundation
import DRCore

#if DEBUG
/// Screens for the App Store pictures and for the UI tests (tools/screenshots, UITests). Only compiled into Debug builds, so
/// it can never ship. Launch with `-LagomShot <scene>`: the app opens that screen with fixed settings and a small library.
///
/// Store pictures: reading, listening, report, scroll, gallery, study, compare, dark, library.
/// Tests and the preview video: comfort, word, settings, paste, plus. `-LagomPlus` switches Lagom Plus on for the run.
/// Every scene is a new start of the same installation, so everything here can be done twice without harm.
@MainActor
enum ShotMode {
    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-LagomShot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func apply(_ model: AppModel, _ library: LibraryModel, _ study: StudyModel) {
        guard let scene else { return }
        // Every picture starts from an empty library, without the one-time hint about holding a word.
        library.documents.map(\.id).forEach(library.delete)
        if scene != "word" { WordHint.markShown(.standard) }
        var settings = AppModel.firstRunSettings
        settings.onboarded = true
        settings.themeId = "creamWhite"
        switch scene {
        case "comfort": settings.comfortOn = true
        case "dark": settings.themeId = "softDark"
        case "word": settings.themeId = "oat"
        case "scroll": settings.layout = .scroll
        default: break
        }
        model.settings = settings

        switch scene {
        case "settings": model.openTab(.settings)
        case "paste": model.go(.paste)
        case "plus": model.go(.plus)
        case "gallery": model.go(.gallery)
        case "compare": model.go(.compare(.spacing))
        case "library":
            fillLibrary(library)
            model.openTab(.library)
        case "study":
            let doc = page(for: "reading", library)
            study.settings.lastDocumentID = doc?.id
            study.choose(.brown)
            model.openTab(.study)
        case "report":
            if let id = report(library) { model.go(.importReport(id)) } else { model.openTab(.library) }
        default:
            if let doc = page(for: scene, library) { model.open(doc.id) } else { model.openTab(.library) }
        }
    }

    // MARK: The page

    /// The free books are in English. Every other language shows the short text written in it.
    private static func page(for scene: String, _ library: LibraryModel) -> Document? {
        guard AppLanguage.code == "en" else { return short(library) }
        switch scene {
        case "listening": return open("the-selfish-giant", at: nil, library)
        case "dark": return open("the-night-sky", at: "eclipse.webp", library)
        case "scroll": return open("a-home-in-sweden", at: "dining-room.webp", library)
        // The picture first and words under it: both fit on a phone and on an iPad.
        default: return open("a-home-in-sweden", at: "house.webp", pictureFirst: true, library)
        }
    }

    /// The short text that is not the guide to the app.
    private static func short(_ library: LibraryModel) -> Document? {
        guard let index = library.shortTexts.firstIndex(where: { !$0.isMarkdown }) else { return nil }
        return library.openShortText(index)
    }

    /// Opens a free book where the paragraph (or heading) before a picture starts, or at its first paragraph.
    private static func open(_ id: String, at picture: String?, pictureFirst: Bool = false, _ library: LibraryModel) -> Document? {
        guard let doc = library.openBook(id) else { return nil }
        let text = ReadingText(blocks: doc.blocks, pictures: doc.pictures ?? [])
        var word = 0
        if let picture, let index = doc.pictures?.firstIndex(where: { $0.file == picture }), index < text.pictureWords.count {
            word = pictureFirst ? text.pictureWords[index] : start(of: max(0, text.pictureWords[index] - 1), in: text)
        } else {
            while word < text.total, let block = text.blockIndex(of: word), text.blocks[block].heading || text.isPicture(word) {
                word += 1
            }
        }
        library.setPosition(doc.id, position: word)
        library.flushPendingPosition()
        return library.document(doc.id)
    }

    /// The first word of the paragraph that holds `word`.
    private static func start(of word: Int, in text: ReadingText) -> Int {
        let block = text.blockIndex(of: word)
        var first = word
        while first > 0, text.blockIndex(of: first - 1) == block { first -= 1 }
        return first
    }

    // MARK: The library

    /// A book somebody is in the middle of, and three texts at different places.
    private static func fillLibrary(_ library: LibraryModel) {
        for (index, share) in [1.0, 0.35, 0].enumerated() where index < library.shortTexts.count {
            guard let doc = library.openShortText(index) else { continue }
            library.setPosition(doc.id, position: Int(Double(doc.wordCount) * share))
            library.markFinished(doc.id, share == 1)
        }
        library.flushPendingPosition()
        // Dates count whole seconds: the book comes later, so it is the text read last.
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard let book = library.openBook("the-pied-piper") else { return }
            library.setPosition(book.id, position: book.wordCount * 2 / 5)
            library.flushPendingPosition()
        }
    }

    // MARK: What was left out

    /// A small book with everything that is left out, in the language of the interface. No file is drawn: the pages go straight
    /// to the clean-up, exactly as PDFImport hands them over.
    private static func report(_ library: LibraryModel) -> UUID? {
        let texts = library.shortTexts
        guard let guide = texts.first(where: \.isMarkdown), let story = texts.first(where: { !$0.isMarkdown }) else { return nil }
        let pages = bookPages(title: story.title, guide: guide.text, story: story.text)
        let cleanup = PDFTextCleaner.cleanup(pages: pages, outline: [], language: AppLanguage.code)
        return library.addForShot(ImportedText(
            text: cleanup.text(), fileName: "book.pdf", isMarkdown: false, title: story.title, cleanup: cleanup, pages: pages.count))?.id
    }

    /// Title page, copyright page, contents, an empty page, and each section of `guide` as a chapter of three pages, filled up
    /// from `story`, with running titles and page numbers. Long enough for the clean-up to know it is a book.
    static func bookPages(title: String, guide: String, story: String) -> [PDFPageText] {
        func page(_ lines: [(String, Double)]) -> PDFPageText {
            PDFPageText(text: lines.map(\.0).joined(separator: "\n"), lineSizes: lines.map(\.1))
        }
        let chapters = guide.components(separatedBy: "## ").dropFirst().map { section -> (title: String, text: String) in
            let lines = section.components(separatedBy: "\n").filter { !$0.isEmpty }
            return (lines.first ?? "", lines.dropFirst().joined(separator: " "))
        }
        let words = story.split(whereSeparator: \.isWhitespace).map(String.init)
        // Every chapter begins elsewhere in the story, so no two pages are the same.
        func body(_ index: Int, _ text: String) -> [String] {
            let from = words.count * index / max(1, chapters.count)
            let all: [String] = [text] + Array(words[from...]) + Array(words[..<from])
            return wrapped(all.joined(separator: " "))
        }
        let perPage = 26
        let pagesEach = 3
        var contents: [(String, Double)] = [("Contents", 18)]
        for (index, chapter) in chapters.enumerated() {
            contents.append((chapter.title + " . . . . . . . . . . " + String(index * pagesEach + 5), 11))
        }
        var pages: [PDFPageText] = []
        pages.append(page([(title, 26), ("Lagom", 14)]))
        pages.append(page([("Copyright \u{A9} 2026 Lagom", 9), ("All rights reserved.", 9), ("First published in 2026", 9),
                           ("ISBN 978-3-16-148410-0", 9)]))
        pages.append(page(contents))
        pages.append(page([("", 0)]))
        for (index, chapter) in chapters.enumerated() {
            let lines = body(index, chapter.text)
            for part in 0..<pagesEach {
                var out: [(String, Double)] = part == 0 ? [(chapter.title, 18)] : [(title, 9)]
                for line in lines.dropFirst(part * perPage).prefix(perPage) { out.append((line, 11)) }
                out.append((String(index * pagesEach + part + 5), 9))
                pages.append(page(out))
            }
        }
        return pages
    }

    /// Lines as a PDF has them, about 60 letters long.
    private static func wrapped(_ text: String) -> [String] {
        var lines: [String] = []
        var line = ""
        for word in text.split(separator: " ") {
            if !line.isEmpty, line.count + word.count > 60 {
                lines.append(line)
                line = ""
            }
            line += (line.isEmpty ? "" : " ") + word
        }
        return lines + (line.isEmpty ? [] : [line])
    }
}
#endif
