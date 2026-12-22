import Foundation
import DRCore
#if canImport(PDFKit)
import PDFKit
import UIKit

/// Reads the text layer of a PDF with PDFKit and tidies it with DRCore's `PDFTextCleaner`.
/// Nothing is sent anywhere and no text recognition is done: a scanned PDF has no text layer and is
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
        return .success(ImportedText(
            text: cleaned, fileName: fileName, isMarkdown: false, title: title, cover: cover(of: document)))
    }
}
#endif
