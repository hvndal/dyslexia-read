import Foundation

/// One picture of a text. Its place is a paragraph that holds only `TextModel.pictureWord`: the nth such paragraph shows the
/// nth picture.
public struct DocumentPicture: Codable, Equatable, Sendable {
    /// File name in the document's picture folder, or in the folder of a free book. "" when the picture is lost.
    public var file: String
    /// Pixels of the file, so room is kept before the picture is read.
    public var width: Int
    public var height: Int
    /// What the picture shows, for VoiceOver and the voice. "" when nobody described it.
    public var alt: String
    /// Words that stood under the picture. They are not part of the text.
    public var caption: String?

    public init(file: String, width: Int, height: Int, alt: String, caption: String? = nil) {
        self.file = file
        self.width = width
        self.height = height
        self.alt = alt
        self.caption = caption
    }

    private enum CodingKeys: String, CodingKey { case file, width, height, alt, caption }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        file = ((try? c.decodeIfPresent(String.self, forKey: .file)) ?? nil) ?? ""
        width = max(0, ((try? c.decodeIfPresent(Int.self, forKey: .width)) ?? nil) ?? 0)
        height = max(0, ((try? c.decodeIfPresent(Int.self, forKey: .height)) ?? nil) ?? 0)
        alt = ((try? c.decodeIfPresent(String.self, forKey: .alt)) ?? nil) ?? ""
        caption = (try? c.decodeIfPresent(String.self, forKey: .caption)) ?? nil
    }

    /// The pictures of a document or a book, nil when there is no such list. A broken entry becomes an empty picture instead
    /// of vanishing: with one entry less, every picture after it would move to the wrong place.
    static func list<Key>(from c: KeyedDecodingContainer<Key>, forKey key: Key) -> [DocumentPicture]? {
        let read = (try? c.decodeIfPresent([Readable<DocumentPicture>].self, forKey: key)) ?? nil
        return read?.map { $0.value ?? DocumentPicture(file: "", width: 0, height: 0, alt: "") }
    }
}

/// A place a person chose to keep.
public struct SavedPlace: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// Global word number, like `Document.position`.
    public var word: Int
    public var created: Date
    /// The first words at the place (`ReadingText.snippet`), so the list needs no text.
    public var snippet: String

    /// `created` is kept in whole seconds, so a save and load round trip is exact.
    public init(id: UUID = UUID(), word: Int, created: Date, snippet: String) {
        self.id = id
        self.word = max(0, word)
        self.created = Document.wholeSeconds(created)
        self.snippet = snippet
    }

    private enum CodingKeys: String, CodingKey { case id, word, created, snippet }

    /// Only the word is needed. Without a date the place is the oldest.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        word = max(0, try c.decode(Int.self, forKey: .word))
        id = ((try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? nil) ?? UUID()
        created = ((try? c.decodeIfPresent(Date.self, forKey: .created)) ?? nil) ?? Date(timeIntervalSince1970: 0)
        snippet = ((try? c.decodeIfPresent(String.self, forKey: .snippet)) ?? nil) ?? ""
    }
}

/// One saved text. Stored as one JSON file by `DocumentStore`.
public struct Document: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var text: String
    public var isMarkdown: Bool
    public var wordCount: Int
    /// Global index of the first word of the page last read.
    public var position: Int
    public var created: Date
    public var updated: Date

    // Since version 1.2. All of them may be missing and are written only when set, so the file of a text that uses none of
    // them is the file version 1.1 writes.

    /// The free book this text is a copy of (`PictureBook.id`). Its pictures lie in the app, not beside the text.
    public var catalogID: String?
    /// The nth picture paragraph of the text shows the nth picture. When the numbers differ, no picture is shown.
    public var pictures: [DocumentPicture]?
    public var savedPlaces: [SavedPlace]?
    /// The end was reached, or the person says so.
    public var finished: Bool?
    /// How the text is cut into words. nil and 0 mean white space only, which is every text of version 1.1 and older.
    public var segmentation: Int?

    /// Computes `wordCount`. Dates are whole seconds so a save and load round trip is exact.
    public init(title: String, text: String, isMarkdown: Bool = false, segmentation: Int? = nil) {
        let now = Document.wholeSeconds(Date())
        self.id = UUID()
        self.title = title
        self.text = text
        self.isMarkdown = isMarkdown
        self.segmentation = segmentation == Segmentation.none ? nil : segmentation
        self.wordCount = TextModel.wordCount(TextModel.blocks(from: text, markdown: isMarkdown, segmentation: segmentation))
        self.position = 0
        self.created = now
        self.updated = now
    }

    /// Parsed on every call (it walks the whole text). Callers that read it often should keep the result.
    public var blocks: [Block] { TextModel.blocks(from: text, markdown: isMarkdown, segmentation: segmentation) }

    /// `position / wordCount`, 0...1. 1 for a text that is finished, wherever the place is now.
    public var progress: Double {
        if finished == true { return 1 }
        guard wordCount > 0 else { return 0 }
        return min(1, max(0, Double(position) / Double(wordCount)))
    }

    /// For "35% read": 100 only at the end or when finished, 0 only at the first word.
    public var percentRead: Int {
        finished == true ? 100 : Document.percent(position: position, of: wordCount)
    }

    /// The percentage shown for a place. Rounding must not call a text finished before its end, nor unread after its first page.
    public static func percent(position: Int, of wordCount: Int) -> Int {
        guard wordCount > 0, position > 0 else { return 0 }
        if position >= wordCount { return 100 }
        return min(99, max(1, Int((Double(position) / Double(wordCount) * 100).rounded())))
    }

    /// Words without the pictures: for "1,671 words" and reading times. The text is not parsed for it.
    public var readableWordCount: Int { max(0, wordCount - (pictures?.count ?? 0)) }

    // MARK: Codable (tolerant of missing keys so older and newer files still open)

    private enum CodingKeys: String, CodingKey {
        case id, title, text, isMarkdown, wordCount, position, created, updated
        case catalogID, pictures, savedPlaces, finished, segmentation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
        title = ((try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil) ?? "Untitled"
        isMarkdown = ((try? c.decodeIfPresent(Bool.self, forKey: .isMarkdown)) ?? nil) ?? false
        let now = Document.wholeSeconds(Date())
        let created = ((try? c.decodeIfPresent(Date.self, forKey: .created)) ?? nil)
        let updated = ((try? c.decodeIfPresent(Date.self, forKey: .updated)) ?? nil)
        self.created = created ?? updated ?? now
        self.updated = updated ?? created ?? now
        segmentation = ((try? c.decodeIfPresent(Int.self, forKey: .segmentation)) ?? nil).flatMap { $0 >= 0 ? $0 : nil }
        if let wc = (try? c.decodeIfPresent(Int.self, forKey: .wordCount)) ?? nil, wc >= 0 {
            wordCount = wc
        } else {
            wordCount = TextModel.wordCount(TextModel.blocks(from: text, markdown: isMarkdown, segmentation: segmentation))
        }
        position = max(0, ((try? c.decodeIfPresent(Int.self, forKey: .position)) ?? nil) ?? 0)
        catalogID = (try? c.decodeIfPresent(String.self, forKey: .catalogID)) ?? nil
        pictures = DocumentPicture.list(from: c, forKey: .pictures)
        savedPlaces = ((try? c.decodeIfPresent([Readable<SavedPlace>].self, forKey: .savedPlaces)) ?? nil)?.compactMap(\.value)
        finished = (try? c.decodeIfPresent(Bool.self, forKey: .finished)) ?? nil
    }

    static func wholeSeconds(_ d: Date) -> Date {
        Date(timeIntervalSince1970: d.timeIntervalSince1970.rounded(.down))
    }
}
