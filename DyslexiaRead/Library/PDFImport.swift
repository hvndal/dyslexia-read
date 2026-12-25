import Foundation
import DRCore
#if canImport(PDFKit)
import NaturalLanguage
import PDFKit
import UIKit

/// Reads the text layer of a PDF with PDFKit and tidies it with DRCore's `PDFTextCleaner`, which also says what is not part
/// of the text: page numbers, the page with the year and the publisher, lists of contents and so on.
/// Nothing is sent anywhere and no text recognition is done: a PDF made of photos has no text layer and is
/// refused with a plain message. Call it off the main thread for big files.
enum PDFImport {
    /// Pages read at most. A guard against absurd files, far above any normal book.
    static let maxPages = 5_000

    /// The first page as a picture, but only when that page holds an image. A page of plain text would make a
    /// poor cover, so those books show their title instead.
    private static func cover(of document: PDFDocument) -> Data? {
        guard let page = document.page(at: 0), let ref = page.pageRef, hasImage(ref) else { return nil }
        return page.thumbnail(of: CGSize(width: CoverImage.maxSide, height: CoverImage.maxSide), for: .cropBox)
            .jpegData(compressionQuality: 0.8)
    }

    private static func hasImage(_ page: CGPDFPage) -> Bool {
        guard let dictionary = page.dictionary else { return false }
        var resources: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources else { return false }
        var objects: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return false }
        var found = false
        CGPDFDictionaryApplyBlock(objects, { _, object, _ in
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &stream), let stream,
                  let info = CGPDFStreamGetDictionary(stream) else { return true }
            var subtype: UnsafePointer<CChar>?
            // A form can hold the picture, so it counts too.
            if CGPDFDictionaryGetName(info, "Subtype", &subtype), let subtype,
               ["Image", "Form"].contains(String(cString: subtype)) {
                found = true
                return false
            }
            return true
        }, nil)
        return found
    }

    static func extract(
        data: Data,
        fileName: String,
        report: @escaping @Sendable (Int, Int) -> Void = { _, _ in }
    ) -> Result<ImportedText, ImportFailure> {
        guard let document = PDFDocument(data: data) else { return .failure(.unreadablePDF) }
        if document.isLocked { return .failure(.lockedPDF) }

        let pageCount = min(document.pageCount, maxPages)
        if pageCount == 0 { return .failure(.empty) }

        var pages: [PDFPageText] = []
        pages.reserveCapacity(pageCount)
        var letters = 0
        var lastReport = Date()
        for index in 0..<pageCount {
            if Task.isCancelled { return .failure(.cancelled) }
            let page = autoreleasepool { text(of: document.page(at: index)) }
            letters += page.text.unicodeScalars.reduce(0) { $0 + (CharacterSet.alphanumerics.contains($1) ? 1 : 0) }
            pages.append(page)
            // Short files are done before the first report, so nothing flickers.
            if Date().timeIntervalSince(lastReport) > 0.4 {
                lastReport = Date()
                report(index + 1, pageCount)
            }
        }

        // Almost nothing across the whole file means pictures of pages, not text.
        if letters < 20 { return .failure(.scannedPDF) }

        let sample = pages.lazy.map(\.text).filter { $0.count > 400 }.prefix(4).joined(separator: "\n")
        let cleanup = PDFTextCleaner.cleanup(pages: pages, outline: outline(of: document), language: language(of: sample))
        let cleaned = LibraryImport.normalize(cleanup.text())
        if cleaned.isEmpty { return .failure(.scannedPDF) }

        var title: String?
        if let raw = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { title = trimmed }
        }
        return .success(ImportedText(
            text: cleaned, fileName: fileName, isMarkdown: false, title: title, cover: cover(of: document),
            cleanup: cleanup, pages: document.pageCount))
    }

    /// The words of a page and, line by line, the size of its letters: a line that is clearly larger is a heading.
    private static func text(of page: PDFPage?) -> PDFPageText {
        guard let page else { return PDFPageText(text: "", lineSizes: nil) }
        let plain = page.string ?? ""
        guard let styled = page.attributedString, styled.length > 0, styled.string == plain else {
            return PDFPageText(text: plain, lineSizes: nil)
        }
        var sizes: [Double] = []
        var start = 0
        for line in plain.components(separatedBy: "\n") {
            let length = line.utf16.count
            sizes.append(letterSize(in: styled, range: NSRange(location: start, length: length)))
            start += length + 1
        }
        return PDFPageText(text: plain, lineSizes: sizes)
    }

    /// The size most letters of the line have. 0 when the PDF does not say.
    private static func letterSize(in text: NSAttributedString, range: NSRange) -> Double {
        guard range.length > 0 else { return 0 }
        var lengths: [Double: Int] = [:]
        text.enumerateAttribute(.font, in: range) { value, run, _ in
            guard let font = value as? UIFont else { return }
            lengths[(Double(font.pointSize) * 2).rounded() / 2, default: 0] += run.length
        }
        return lengths.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? 0
    }

    /// The PDF's own list of chapters, if it has one.
    private static func outline(of document: PDFDocument) -> [PDFOutlineItem] {
        guard let root = document.outlineRoot else { return [] }
        var items: [PDFOutlineItem] = []
        func add(_ outline: PDFOutline, level: Int) {
            guard level < 7, items.count < 5_000 else { return }
            for index in 0..<outline.numberOfChildren {
                guard let child = outline.child(at: index) else { continue }
                let title = (child.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty, let page = child.destination?.page {
                    let number = document.index(for: page)
                    if number != NSNotFound { items.append(PDFOutlineItem(title: title, page: number, level: level)) }
                }
                add(child, level: level + 1)
            }
        }
        add(root, level: 1)
        return items
    }

    private static func language(of text: String) -> String? {
        guard !text.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(4_000)))
        return recognizer.dominantLanguage?.rawValue
    }
}
#endif
