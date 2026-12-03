import Foundation
import DRCore
#if canImport(PDFKit)
import PDFKit

/// Reads the text layer of a PDF with PDFKit and tidies it with DRCore's `PDFTextCleaner`.
/// Nothing is sent anywhere and no text recognition is done: a scanned PDF has no text layer and is
/// refused with a plain message. Call it off the main thread for big files.
enum PDFImport {
    /// Pages read at most. A guard against absurd files, far above any normal book.
    static let maxPages = 5_000

    static func extract(data: Data, fileName: String) -> Result<ImportedText, ImportFailure> {
        guard let document = PDFDocument(data: data) else { return .failure(.unreadablePDF) }
        if document.isLocked { return .failure(.lockedPDF) }

        let pageCount = min(document.pageCount, maxPages)
        if pageCount == 0 { return .failure(.empty) }

        var pages: [String] = []
        pages.reserveCapacity(pageCount)
        for index in 0..<pageCount {
            pages.append(document.page(at: index)?.string ?? "")
        }

        // Almost nothing across the whole file means pictures of pages, not text.
        let letters = pages.reduce(0) { total, page in
            total + page.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.count
        }
        if letters < 20 { return .failure(.scannedPDF) }

        let cleaned = LibraryImport.normalize(PDFTextCleaner.clean(pages: pages))
        if cleaned.isEmpty { return .failure(.scannedPDF) }

        var title: String?
        if let raw = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { title = trimmed }
        }
        return .success(ImportedText(text: cleaned, fileName: fileName, isMarkdown: false, title: title))
    }
}
#endif
