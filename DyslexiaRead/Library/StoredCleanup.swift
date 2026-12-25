import Foundation
import DRCore

/// What is kept beside an imported text: its parts, and all its pictures, also those in parts that are left out now.
struct StoredCleanup: Codable, Equatable {
    var cleanup: ImportCleanup
    var pictures: [DocumentPicture]?
    /// How many pages the file had, for a PDF.
    var pages: Int?

    init(cleanup: ImportCleanup, pictures: [DocumentPicture]?, pages: Int? = nil) {
        self.cleanup = cleanup
        self.pictures = pictures?.isEmpty == true ? nil : pictures
        self.pages = pages
    }

    init?(data: Data) {
        guard let read = try? JSONDecoder().decode(StoredCleanup.self, from: data) else { return nil }
        self = read
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// The pictures of the text as it is now, in order: one for each picture paragraph.
    var keptPictures: [DocumentPicture]? {
        guard let pictures else { return nil }
        var kept: [DocumentPicture] = []
        var next = 0
        for part in cleanup.parts {
            let count = TextModel.pictureWords(TextModel.blocks(from: part.text, markdown: false)).count
            let isKept = part.reason.map { cleanup.putBack.contains($0) } ?? true
            for _ in 0..<count where next < pictures.count {
                if isKept { kept.append(pictures[next]) }
                next += 1
            }
        }
        return kept.isEmpty ? nil : kept
    }
}
