import XCTest
@testable import DRCore

final class PictureBookTests: XCTestCase {
    private func catalog(_ json: String) throws -> BookCatalog { try JSONDecoder().decode(BookCatalog.self, from: Data(json.utf8)) }

    private let full = #"""
    {"version": 2, "books": [
      {"id": "peter-rabbit", "title": "The Tale of Peter Rabbit", "shortTitle": "Peter Rabbit", "byline": "Beatrix Potter", "kind": "story",
       "blurb": "A naughty rabbit.", "credit": "Text and pictures: Beatrix Potter, 1902.", "language": "en", "cover": "cover.webp",
       "text": "text.txt", "words": 950, "order": 2, "later": true,
       "pictures": [{"file": "p01.webp", "width": 800, "height": 600, "alt": "Four rabbits", "caption": "At home"}]},
      {"id": "moon", "title": "The Moon", "byline": "NASA", "kind": "space", "blurb": "", "credit": "NASA", "language": "en",
       "cover": "c.jpg", "text": "text.txt", "words": 300, "order": 1, "pictures": []}
    ]}
    """#

    func testAFullCatalogInShelfOrder() throws {
        let c = try catalog(full)
        XCTAssertEqual(c.version, 2)
        XCTAssertEqual(c.books.map(\.id), ["moon", "peter-rabbit"])
        XCTAssertEqual(c.books[1], PictureBook(
            id: "peter-rabbit", title: "The Tale of Peter Rabbit", shortTitle: "Peter Rabbit", byline: "Beatrix Potter", kind: .story,
            blurb: "A naughty rabbit.", credit: "Text and pictures: Beatrix Potter, 1902.", language: "en", cover: "cover.webp", text: "text.txt",
            words: 950, pictures: [DocumentPicture(file: "p01.webp", width: 800, height: 600, alt: "Four rabbits", caption: "At home")], order: 2))
        XCTAssertNil(c.books[0].shortTitle)
        XCTAssertEqual(try JSONDecoder().decode(BookCatalog.self, from: JSONEncoder().encode(c)), c)
    }

    func testEveryKindByItsName() throws {
        for kind in ["story", "poem", "nature", "space", "places", "art"] {
            let c = try catalog(#"{"books":[{"id":"a","title":"A","text":"t.txt","kind":"\#(kind)"}]}"#)
            XCTAssertEqual(c.books[0].kind.rawValue, kind)
        }
        XCTAssertEqual(PictureBook.Kind.allCases.count, 6)
        for kind in [#""opera""#, "7", "null", #"{"a":1}"#, #""""#] {
            XCTAssertEqual(try catalog(#"{"books":[{"id":"a","title":"A","text":"t.txt","kind":\#(kind)}]}"#).books.map(\.kind), [.story], kind)
        }
    }

    /// One bad entry must not empty the shelf.
    func testABrokenEntryIsLeftOut() throws {
        let c = try catalog(#"""
        {"version": "one", "books": [
          {"id": "a", "title": "A", "text": "t.txt"}, 5, null, "x", [], {}, {"title": "no id", "text": "t"}, {"id": "no-title", "text": "t"},
          {"id": "no-text", "title": "T"}, {"id": "", "title": "T", "text": "t"}, {"id": 7, "title": "T", "text": "t"},
          {"id": "b", "title": "B", "text": "t.txt", "words": "many", "pictures": "none", "order": "first", "language": 3, "shortTitle": ""},
          {"id": "a", "title": "Twice", "text": "t.txt"}, {"id": "c", "title": "C", "text": "t.txt", "words": -4, "pictures": [{"file": "p.jpg"}, 3], "order": -1}
        ]}
        """#)
        XCTAssertEqual(c.version, 1)
        XCTAssertEqual(c.books.map(\.id), ["c", "a", "b"], "without a number a book keeps its place, after those that have one")
        XCTAssertEqual(c.books[1].title, "A", "the first of two with one id")
        XCTAssertEqual(c.books[2].words, 0)
        XCTAssertEqual(c.books[2].language, "en")
        XCTAssertNil(c.books[2].shortTitle)
        XCTAssertEqual(c.books[2].pictures, [])
        XCTAssertEqual(c.books[0].words, 0)
        XCTAssertEqual(c.books[0].pictures.map(\.file), ["p.jpg", ""], "a broken picture keeps its place")
        XCTAssertEqual(try JSONDecoder().decode(BookCatalog.self, from: JSONEncoder().encode(c)), c)
    }

    func testCatalogsWithoutBooks() throws {
        XCTAssertEqual(try catalog("{}"), BookCatalog(books: []))
        XCTAssertEqual(try catalog(#"{"books":{"a":1},"version":3}"#), BookCatalog(version: 3, books: []))
        for bad in ["", "[]", "5", "{"] { XCTAssertThrowsError(try catalog(bad), bad) }
    }

    func testABookOpensAsADocumentWithItsPictures() throws {
        let p = TextModel.pictureWord
        let text = "The boat\n\n\(p)\n\nA boy sees it.\n\n\(p)"
        let pictures = [1, 2].map { DocumentPicture(file: "p\($0).jpg", width: 4, height: 3, alt: "") }
        var doc = Document(title: "The boat", text: text)
        doc.pictures = pictures
        let reading = ReadingText(blocks: doc.blocks, pictures: doc.pictures ?? [])
        XCTAssertEqual(reading.pictureWords.map { reading.picture($0)?.file }, ["p1.jpg", "p2.jpg"])
        XCTAssertEqual(doc.readableWordCount, 6)
        XCTAssertEqual(doc.readableWordCount, reading.readableTotal)
    }
}
