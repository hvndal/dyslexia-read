import Foundation
import DRCore

/// Turns an EPUB file into text and pictures. The zip container is read by `ZipReader`; the book structure
/// (container.xml, the package file, the reading order, HTML to text, what is not part of the story) is read by DRCore's
/// `EPUBImporter`. Runs off the main thread.
enum EPUBImport {
    /// Guards against absurd files: a novel has a handful of pictures, an illustrated book a hundred or two.
    static let maxPictures = 400
    static let maxPictureBytes = 60 * 1024 * 1024

    static func extract(
        data: Data,
        fileName: String,
        inflater: RawInflating = SystemInflater()
    ) -> Result<ImportedText, ImportFailure> {
        do {
            let zip = try ZipReader(data: data, inflater: inflater)
            let book = try EPUBImporter.book(from: zip)
            let (cleanup, pictures) = pictures(of: book, in: zip)
            if Task.isCancelled { return .failure(.cancelled) }
            let text = LibraryImport.normalize(cleanup.text())
            if text.isEmpty { return .failure(.empty) }
            let title = book.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success(ImportedText(
                text: text,
                fileName: fileName,
                isMarkdown: false,
                title: title.isEmpty ? nil : title,
                cover: EPUBImporter.coverImage(from: zip).flatMap(CoverImage.thumbnail),
                cleanup: cleanup,
                pictures: pictures
            ))
        } catch let zipError as ZipReadError {
            return .failure(.book(zipError.message))
        } catch {
            return .failure(.book(String(localized: "That book could not be read. It may be damaged or protected.")))
        }
    }

    /// Reads the book's pictures and takes the places of those out of the text that cannot be shown: formats iOS does not know,
    /// ornaments, and what is over the limits.
    private static func pictures(of book: EPUBBook, in zip: ZipReader) -> (ImportCleanup, [ImportedPicture]) {
        var kept: [ImportedPicture] = []
        var dropped = Set<Int>()
        var bytes = 0
        for (index, picture) in book.pictures.enumerated() {
            if Task.isCancelled { break }
            let made: (data: Data, width: Int, height: Int)? = autoreleasepool {
                guard kept.count < maxPictures, bytes < maxPictureBytes,
                      let data = try? zip.data(for: picture.href) else { return nil }
                return CoverImage.page(data)
            }
            guard let made else {
                dropped.insert(index)
                continue
            }
            bytes += made.data.count
            kept.append(ImportedPicture(data: made.data, width: made.width, height: made.height, alt: picture.alt))
        }
        return (book.cleanup.droppingPictures(at: dropped), kept)
    }
}
