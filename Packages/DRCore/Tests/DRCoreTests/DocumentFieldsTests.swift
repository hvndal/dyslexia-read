import XCTest
@testable import DRCore

/// The fields that came with version 1.2: they may be missing, they may be damaged, and they never cost a person a text.
final class DocumentFieldsTests: XCTestCase {
    private let id = "3F2504E0-4F89-41D3-9A0C-0305E82C3301"

    private func decode(_ extra: String, text: String = "one two three") throws -> Document {
        let json = #"{"id":"\#(id)","title":"T","text":"\#(text)","position":1,"wordCount":3,"created":"2026-07-01T10:00:00Z","updated":"2026-07-02T10:00:00Z"\#(extra)}"#
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try d.decode(Document.self, from: Data(json.utf8))
    }

    private func keys(_ doc: Document) throws -> Set<String> {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return Set((try JSONSerialization.jsonObject(with: e.encode(doc)) as? [String: Any] ?? [:]).keys)
    }

    // MARK: Files

    /// A text that uses nothing new is written exactly as version 1.1 writes it.
    func testNewFieldsAreWrittenOnlyWhenSet() throws {
        var doc = Document(title: "T", text: "one two")
        let old: Set<String> = ["id", "title", "text", "isMarkdown", "wordCount", "position", "created", "updated"]
        XCTAssertEqual(try keys(doc), old)
        doc.catalogID = "peter-rabbit"
        doc.pictures = []
        doc.savedPlaces = []
        doc.finished = false
        doc.segmentation = 1
        XCTAssertEqual(try keys(doc), old.union(["catalogID", "pictures", "savedPlaces", "finished", "segmentation"]))
    }

    func testRoundTripOfEveryField() throws {
        var doc = Document(title: "Résumé “T”", text: "one\n\n\u{FFFC}\n\ntwo")
        doc.catalogID = "a"
        doc.pictures = [DocumentPicture(file: "p0001.jpg", width: 1600, height: 900, alt: "A boat", caption: "By the sea")]
        doc.savedPlaces = [SavedPlace(word: 2, created: Date(timeIntervalSince1970: 1_780_000_000.9), snippet: "two")]
        doc.finished = true
        doc.segmentation = 1
        doc.position = 2
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try d.decode(Document.self, from: e.encode(doc)), doc)
    }

    func testMissingFieldsAreNil() throws {
        let doc = try decode("")
        XCTAssertNil(doc.catalogID); XCTAssertNil(doc.pictures); XCTAssertNil(doc.savedPlaces); XCTAssertNil(doc.finished); XCTAssertNil(doc.segmentation)
        let null = try decode(#","catalogID":null,"pictures":null,"savedPlaces":null,"finished":null,"segmentation":null,"later":{"a":[1]}"#)
        XCTAssertEqual(null, doc)
    }

    func testFieldsOfTheWrongKindNeverCostTheText() throws {
        let doc = try decode(#","catalogID":7,"pictures":"many","savedPlaces":{"word":3},"finished":"yes","segmentation":"new""#)
        XCTAssertEqual(doc, try decode(""))
        XCTAssertEqual(doc.text, "one two three")
        XCTAssertEqual(doc.position, 1)
        XCTAssertNil(try decode(#","segmentation":-1"#).segmentation)
        XCTAssertNil(try decode(#","segmentation":1.5"#).segmentation)
        XCTAssertEqual(try decode(#","segmentation":9"#).segmentation, 9, "a later rule is kept, not lost")
    }

    /// With one entry less, every picture after a broken one would show the wrong thing.
    func testABrokenPictureKeepsItsPlace() throws {
        let doc = try decode(#","pictures":[{"file":"a.jpg","width":8,"height":6,"alt":"A"},5,null,{"width":"x","height":-4},{"file":"b.jpg","new":1,"caption":2}]"#)
        XCTAssertEqual(doc.pictures?.map(\.file), ["a.jpg", "", "", "", "b.jpg"])
        XCTAssertEqual(doc.pictures?[0], DocumentPicture(file: "a.jpg", width: 8, height: 6, alt: "A"))
        XCTAssertEqual(doc.pictures?[3], DocumentPicture(file: "", width: 0, height: 0, alt: ""))
        XCTAssertNil(doc.pictures?[4].caption)
    }

    func testABrokenSavedPlaceIsLeftOutAndTheOthersStay() throws {
        let doc = try decode(#","savedPlaces":[{"id":"\#(id)","word":4,"created":"2026-07-01T10:00:00Z","snippet":"four"},{"snippet":"no word"},"x",null,{"word":-3},{"word":9,"created":"yesterday"}]"#)
        XCTAssertEqual(doc.savedPlaces?.map(\.word), [4, 0, 9])
        XCTAssertEqual(doc.savedPlaces?[0].id.uuidString, id)
        XCTAssertEqual(doc.savedPlaces?[0].snippet, "four")
        XCTAssertEqual(doc.savedPlaces?[2].created, Date(timeIntervalSince1970: 0))
        XCTAssertEqual(doc.savedPlaces?[2].snippet, "")
        XCTAssertEqual(Set(doc.savedPlaces!.map(\.id)).count, 3)
    }

    func testSavedPlacesAreWholeSecondsAndNeverNegative() {
        let p = SavedPlace(word: -8, created: Date(timeIntervalSince1970: 100.75), snippet: "s")
        XCTAssertEqual(p.word, 0)
        XCTAssertEqual(p.created, Date(timeIntervalSince1970: 100))
    }

    // MARK: Progress

    func testFinishedIsAHundredPercentWhereverThePlaceIs() {
        var doc = Document(title: "T", text: "one two three four")
        doc.position = 1
        XCTAssertEqual(doc.progress, 0.25)
        XCTAssertEqual(doc.percentRead, 25)
        doc.finished = true
        XCTAssertEqual(doc.progress, 1)
        XCTAssertEqual(doc.percentRead, 100)
        doc.finished = false
        XCTAssertEqual(doc.progress, 0.25)
        doc.wordCount = 0
        XCTAssertEqual(doc.progress, 0)
        XCTAssertEqual(doc.percentRead, 0)
    }

    func testThePercentageNeverSaysDoneTooEarlyNorUnreadTooLate() {
        XCTAssertEqual(Document.percent(position: 0, of: 1_000_000), 0)
        XCTAssertEqual(Document.percent(position: 1, of: 1_000_000), 1)
        XCTAssertEqual(Document.percent(position: 999_999, of: 1_000_000), 99)
        XCTAssertEqual(Document.percent(position: 1_000_000, of: 1_000_000), 100)
        XCTAssertEqual(Document.percent(position: 35, of: 100), 35)
        XCTAssertEqual(Document.percent(position: 1, of: 3), 33)
        for (position, count) in [(-5, 100), (5, 0), (5, -9), (.min, .min), (0, 0)] { XCTAssertEqual(Document.percent(position: position, of: count), 0) }
        XCTAssertEqual(Document.percent(position: .max, of: 5), 100)
        XCTAssertEqual(Document.percent(position: .max - 1, of: .max), 99)
        var last = 0
        for p in 0...1_671 {
            let now = Document.percent(position: p, of: 1_671)
            XCTAssertGreaterThanOrEqual(now, last)
            XCTAssertEqual(now == 100, p == 1_671)
            XCTAssertEqual(now == 0, p == 0)
            last = now
        }
    }

    func testReadableWordsLeavePicturesOut() {
        var doc = Document(title: "T", text: "one two\n\n\u{FFFC}\n\nthree")
        XCTAssertEqual(doc.wordCount, 4)
        XCTAssertEqual(doc.readableWordCount, 4, "no pictures are known")
        doc.pictures = [DocumentPicture(file: "a.jpg", width: 1, height: 1, alt: "")]
        XCTAssertEqual(doc.readableWordCount, 3)
        XCTAssertEqual(doc.readableWordCount, TextModel.readableWordCount(doc.blocks))
        doc.pictures = Array(repeating: doc.pictures![0], count: 9)
        XCTAssertEqual(doc.readableWordCount, 0)
    }
}
