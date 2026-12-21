import Foundation
import DRCore

/// Turns an EPUB file into plain text. The zip container is read by `ZipReader`; the book structure
/// (container.xml, the package file, the reading order, HTML to text) is read by DRCore's `EPUBImporter`.
/// Foundation and DRCore only, so it can run off the main thread.
enum EPUBImport {
    static func extract(
        data: Data,
        fileName: String,
        inflater: RawInflating = SystemInflater()
    ) -> Result<ImportedText, ImportFailure> {
        do {
            let zip = try ZipReader(data: data, inflater: inflater)
            let book = try EPUBImporter.extract(from: zip)
            let text = LibraryImport.normalize(book.text)
            if text.isEmpty { return .failure(.empty) }
            let title = book.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success(ImportedText(
                text: text,
                fileName: fileName,
                isMarkdown: false,
                title: title.isEmpty ? nil : title,
                cover: EPUBImporter.coverImage(from: zip).flatMap(CoverImage.thumbnail)
            ))
        } catch let zipError as ZipReadError {
            return .failure(.book(zipError.message))
        } catch {
            return .failure(.book(String(localized: "That book could not be read. It may be damaged or protected.")))
        }
    }
}
