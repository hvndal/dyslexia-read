import Foundation
import DRCore

/// A text file that was read and decoded, ready to become a Document.
struct ImportedText: Sendable, Equatable {
    let text: String
    /// File name with extension, used by `TextModel.title(from:filename:)`.
    let fileName: String
    let isMarkdown: Bool
    /// A title from the file's own metadata (EPUB or PDF). `nil` means: use the file name.
    var title: String? = nil
    /// The book's own cover picture, already made small. `nil` means the library shows the title instead.
    var cover: Data? = nil
    /// The parts of the file and what was left out of them. `nil` when nothing was looked at.
    var cleanup: ImportCleanup? = nil
    /// One for each picture paragraph of `cleanup`, in order, also in parts that are left out.
    var pictures: [ImportedPicture] = []
    /// Pages of a PDF.
    var pages: Int? = nil
}

/// A picture from a book, already made small enough for a page.
struct ImportedPicture: Sendable, Equatable {
    var data: Data
    var width: Int
    var height: Int
    var alt: String
    var caption: String? = nil
}

/// Why a file could not be imported. `message` is plain, friendly, already localised and safe to show inline.
enum ImportFailure: Error, Sendable, Equatable {
    case tooLarge
    case empty
    case unreadable
    case notText
    case tooLargeBook
    case textTooLong
    case scannedPDF
    case lockedPDF
    case unreadablePDF
    /// A problem with an EPUB, already localised (see `ZipReadError.message`).
    case book(String)
    /// An EPUB or PDF while Lagom Plus is not unlocked. Callers show the offer rather than this message.
    case needsPlus
    /// "Cancel" was tapped. Nobody sees this message.
    case cancelled

    var message: String {
        switch self {
        case .tooLarge:
            return String(localized: "That file is bigger than 5 MB. Try a smaller file, or split it into parts.")
        case .empty:
            return String(localized: "That file has no text in it.")
        case .unreadable:
            return String(localized: "Could not open that file. Save it as plain text (.txt) and try again.")
        case .notText:
            return String(localized: "That file does not look like plain text. Choose a .txt, .md, .epub or .pdf file.")
        case .tooLargeBook:
            return String(localized: "That file is bigger than 40 MB. Try a smaller file.")
        case .textTooLong:
            return String(localized: "That file has more text than we can open at once. Try a smaller one.")
        case .scannedPDF:
            return String(localized: "This PDF is made of pictures of pages, so it has no words we can read. Take photos of the pages instead.")
        case .lockedPDF:
            return String(localized: "This PDF is locked with a password, so we cannot read it.")
        case .unreadablePDF:
            return String(localized: "Could not open that PDF.")
        case .book(let text):
            return text
        case .needsPlus:
            return String(localized: "Importing EPUB and PDF books is part of Lagom Plus.")
        case .cancelled:
            return ""
        }
    }
}

/// Reads and decodes imported files. Foundation only: no UI, no network, local files only.
enum LibraryImport {
    /// Largest text file or pasted text the app will take.
    static let maxBytes = 5 * 1024 * 1024
    /// Largest EPUB or PDF file. Books carry images and fonts, so this is higher than for text.
    static let maxBookBytes = 40 * 1024 * 1024

    enum Kind: Equatable {
        case text, epub, pdf

        init(url: URL) {
            switch url.pathExtension.lowercased() {
            case "epub": self = .epub
            case "pdf": self = .pdf
            default: self = .text
            }
        }
    }

    static let markdownExtensions: Set<String> = ["md", "markdown", "mdown"]

    /// Read, size-check and decode one file (.txt, .md, .epub or .pdf). Safe to call off the main thread. `report` hears the
    /// page being read and the number of pages, now and then, for a file with many pages.
    static func read(url: URL, report: @escaping @Sendable (Int, Int) -> Void = { _, _ in }) -> Result<ImportedText, ImportFailure> {
        #if canImport(UIKit)
        // Files from the system picker are outside the app. Ask for access first.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        #endif

        let kind = Kind(url: url)
        let limit = kind == .text ? maxBytes : maxBookBytes
        switch readData(at: url, limit: limit, tooLarge: kind == .text ? .tooLarge : .tooLargeBook) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let data):
            switch kind {
            case .text:
                return decodeText(data, url: url)
            case .epub:
                return limitText(EPUBImport.extract(data: data, fileName: url.lastPathComponent))
            case .pdf:
                #if canImport(PDFKit)
                return limitText(PDFImport.extract(data: data, fileName: url.lastPathComponent, report: report))
                #else
                return .failure(.unreadablePDF)
                #endif
            }
        }
    }

    private static func decodeText(_ data: Data, url: URL) -> Result<ImportedText, ImportFailure> {
        guard let decoded = decode(data) else { return .failure(.unreadable) }
        let text = normalize(decoded)
        if text.isEmpty { return .failure(.empty) }
        if looksBinary(text) { return .failure(.notText) }
        let ext = url.pathExtension.lowercased()
        // Project Gutenberg's own header and licence are the only things looked for in a plain text.
        let cleanup = ImportCleanup.plainText(text)
        let kept = normalize(cleanup.text())
        return .success(ImportedText(
            text: kept.isEmpty ? text : kept,
            fileName: url.lastPathComponent,
            isMarkdown: markdownExtensions.contains(ext),
            cleanup: kept.isEmpty || cleanup.summary.isEmpty ? nil : cleanup
        ))
    }

    /// Text taken out of a book must fit the same cap as pasted text, because that is what is stored.
    private static func limitText(_ result: Result<ImportedText, ImportFailure>) -> Result<ImportedText, ImportFailure> {
        guard case .success(let file) = result else { return result }
        if file.text.utf8.count > maxBytes { return .failure(.textTooLong) }
        return result
    }

    // MARK: Reading

    private static func readData(at url: URL, limit: Int, tooLarge: ImportFailure) -> Result<Data, ImportFailure> {
        #if canImport(UIKit)
        // Coordinated read, so files that live in iCloud Drive are downloaded first.
        var coordinationError: NSError?
        var outcome: Result<Data, ImportFailure> = .failure(.unreadable)
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url,
            options: [],
            error: &coordinationError
        ) { readableURL in
            outcome = readCapped(readableURL, limit: limit, tooLarge: tooLarge)
        }
        if coordinationError != nil { return .failure(.unreadable) }
        return outcome
        #else
        return readCapped(url, limit: limit, tooLarge: tooLarge)
        #endif
    }

    /// Reads at most `limit + 1` bytes, so an oversized file is rejected without loading all of it.
    static func readCapped(_ url: URL, limit: Int = maxBytes, tooLarge: ImportFailure = .tooLarge) -> Result<Data, ImportFailure> {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: limit + 1) ?? Data()
            return data.count > limit ? .failure(tooLarge) : .success(data)
        } catch {
            return .failure(.unreadable)
        }
    }

    // MARK: Decoding

    /// UTF-16 when a byte order mark says so, or when the zero bytes show it (a zero byte is valid UTF-8,
    /// so this check has to come first). Then UTF-8, then Windows-1252, then ISO Latin-1, which accepts
    /// any byte and so never fails.
    static func decode(_ data: Data) -> String? {
        if data.isEmpty { return "" }

        let head = [UInt8](data.prefix(2))
        if head.count == 2 {
            let hasBOM = (head[0] == 0xFF && head[1] == 0xFE) || (head[0] == 0xFE && head[1] == 0xFF)
            if hasBOM, let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        }
        if let guessed = decodeUTF16WithoutBOM(data) { return guessed }

        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        // Old Japanese and Russian files.
        if let text = LegacyText.decode(data) { return text }
        if let windows = String(data: data, encoding: .windowsCP1252) { return windows }
        return String(data: data, encoding: .isoLatin1)
    }

    /// Text written by some Windows tools is UTF-16 with no byte order mark. English text then has a zero
    /// byte beside almost every letter, always on the same side. Without that pattern we do not guess.
    private static func decodeUTF16WithoutBOM(_ data: Data) -> String? {
        guard data.count >= 4, data.count % 2 == 0 else { return nil }
        let sample = [UInt8](data.prefix(4096))
        var zerosEven = 0, zerosOdd = 0
        for (i, byte) in sample.enumerated() where byte == 0 {
            if i % 2 == 0 { zerosEven += 1 } else { zerosOdd += 1 }
        }
        let threshold = (sample.count / 2) * 3 / 10
        if zerosOdd > threshold && zerosEven * 10 <= zerosOdd {
            return String(data: data, encoding: .utf16LittleEndian)
        }
        if zerosEven > threshold && zerosOdd * 10 <= zerosEven {
            return String(data: data, encoding: .utf16BigEndian)
        }
        return nil
    }

    // MARK: Cleaning

    /// Removes a byte order mark and NUL characters, turns every line ending into "\n", and trims the ends.
    static func normalize(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(raw.unicodeScalars.count)
        var previousWasCR = false
        var isFirst = true
        for scalar in raw.unicodeScalars {
            defer { isFirst = false }
            if isFirst && scalar.value == 0xFEFF { continue }
            if scalar.value == 0 { continue }
            if scalar == "\r" {
                scalars.append("\n")
                previousWasCR = true
                continue
            }
            if scalar == "\n" && previousWasCR {
                previousWasCR = false
                continue
            }
            previousWasCR = false
            scalars.append(scalar)
        }
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when a lot of the start of the text is control characters, which means it is not prose.
    static func looksBinary(_ text: String) -> Bool {
        var total = 0, control = 0
        for scalar in text.unicodeScalars.prefix(4096) {
            total += 1
            let v = scalar.value
            if v < 0x20 && v != 0x09 && v != 0x0A { control += 1 }
            else if v >= 0x7F && v <= 0x9F { control += 1 }
        }
        return total > 0 && Double(control) / Double(total) > 0.02
    }
}
