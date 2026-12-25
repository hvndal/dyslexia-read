import Foundation

/// A free picture book in the app. The catalogue is read only: opening a book makes a copy in the library.
public struct PictureBook: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case story, poem, nature, space, places, art

        /// A kind that a later catalogue adds is shown as a story, so its book is not lost.
        public init(from decoder: Decoder) throws {
            let name = try? decoder.singleValueContainer().decode(String.self)
            self = name.flatMap(Kind.init(rawValue:)) ?? .story
        }
    }

    /// Also the name of the book's folder.
    public var id: String
    public var title: String
    /// For small places, when the title is long.
    public var shortTitle: String?
    public var byline: String
    public var kind: Kind
    public var blurb: String
    public var credit: String
    public var language: String
    /// File name of the cover inside the book's folder.
    public var cover: String
    /// File name of the text inside the book's folder.
    public var text: String
    /// Words without the pictures.
    public var words: Int
    /// One for each picture paragraph of the text, in order.
    public var pictures: [DocumentPicture]
    /// Place on the shelf, lowest first.
    public var order: Int

    public init(id: String, title: String, shortTitle: String? = nil, byline: String, kind: Kind, blurb: String, credit: String,
                language: String, cover: String, text: String, words: Int, pictures: [DocumentPicture], order: Int) {
        self.id = id
        self.title = title
        self.shortTitle = shortTitle
        self.byline = byline
        self.kind = kind
        self.blurb = blurb
        self.credit = credit
        self.language = language
        self.cover = cover
        self.text = text
        self.words = words
        self.pictures = pictures
        self.order = order
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, shortTitle, byline, kind, blurb, credit, language, cover, text, words, pictures, order
    }

    /// A book needs an id, a title and a text. Everything else may be missing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func string(_ key: CodingKeys) -> String? { (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil }
        func needed(_ key: CodingKeys) throws -> String {
            let value = try c.decode(String.self, forKey: key)
            guard !value.isEmpty else { throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "Empty") }
            return value
        }
        id = try needed(.id)
        title = try needed(.title)
        text = try needed(.text)
        shortTitle = string(.shortTitle).flatMap { $0.isEmpty ? nil : $0 }
        byline = string(.byline) ?? ""
        kind = ((try? c.decodeIfPresent(Kind.self, forKey: .kind)) ?? nil) ?? .story
        blurb = string(.blurb) ?? ""
        credit = string(.credit) ?? ""
        language = string(.language) ?? "en"
        cover = string(.cover) ?? ""
        words = max(0, ((try? c.decodeIfPresent(Int.self, forKey: .words)) ?? nil) ?? 0)
        pictures = DocumentPicture.list(from: c, forKey: .pictures) ?? []
        order = ((try? c.decodeIfPresent(Int.self, forKey: .order)) ?? nil) ?? .max
    }
}

/// The list of free books, `Resources/Books/catalog.json`. A broken entry is left out; it never takes the shelf with it.
public struct BookCatalog: Codable, Equatable, Sendable {
    public var version: Int
    /// In shelf order. No id comes twice.
    public var books: [PictureBook]

    public init(version: Int = 1, books: [PictureBook]) {
        self.version = version
        self.books = books
    }

    private enum CodingKeys: String, CodingKey { case version, books }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = ((try? c.decodeIfPresent(Int.self, forKey: .version)) ?? nil) ?? 1
        var seen = Set<String>()
        let read = ((try? c.decodeIfPresent([Readable<PictureBook>].self, forKey: .books)) ?? nil) ?? []
        let books = read.compactMap(\.value).filter { seen.insert($0.id).inserted }
        // Sorted by hand, because `sort` does not promise to keep the order of books with the same number.
        self.books = books.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element)
    }
}

/// An entry of a list that may be broken: reading it never fails, so the entries after it are still read.
struct Readable<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}
