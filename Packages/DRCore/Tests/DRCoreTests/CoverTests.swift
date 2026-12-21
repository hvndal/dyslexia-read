import Foundation
import XCTest
@testable import DRCore

final class CoverTests: XCTestCase {
    private struct Zip: ZipEntryReader {
        let files: [String: Data]
        func entryNames() throws -> [String] { Array(files.keys) }
        func data(for name: String) throws -> Data { files[name] ?? Data() }
    }

    private func book(metadata: String = "", manifest: String) -> Zip {
        let container = #"<container><rootfiles><rootfile full-path="OEBPS/c.opf"/></rootfiles></container>"#
        let opf = "<package><metadata>\(metadata)</metadata><manifest>\(manifest)</manifest><spine/></package>"
        return Zip(files: [
            "META-INF/container.xml": Data(container.utf8), "OEBPS/c.opf": Data(opf.utf8),
            "OEBPS/img/a.jpg": Data("A".utf8), "OEBPS/img/cover.png": Data("C".utf8),
        ])
    }

    private func cover(_ zip: Zip) -> String? {
        EPUBImporter.coverImage(from: zip).map { String(decoding: $0, as: UTF8.self) }
    }

    func testCoverImagePropertyWins() {
        XCTAssertEqual(cover(book(manifest: """
        <item id="x" href="img/cover.png" media-type="image/png"/>
        <item id="y" href="img/a.jpg" media-type="image/jpeg" properties="cover-image"/>
        """)), "A")
    }

    func testEPUB2Meta() {
        XCTAssertEqual(cover(book(metadata: #"<meta name="cover" content="y"/>"#, manifest: """
        <item id="x" href="img/cover.png" media-type="image/png"/>
        <item id="y" href="img/a.jpg" media-type="image/jpeg"/>
        """)), "A")
    }

    func testFileNamedCover() {
        XCTAssertEqual(cover(book(manifest: """
        <item id="x" href="img/a.jpg" media-type="image/jpeg"/>
        <item id="y" href="img/cover.png" media-type="image/png"/>
        """)), "C")
    }

    func testNoCover() {
        XCTAssertNil(cover(book(manifest: #"<item id="x" href="img/a.jpg" media-type="image/jpeg"/>"#)))
    }

    func testStoreKeepsAndDeletesCover() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try DocumentStore(directory: dir)
        let doc = Document(title: "A", text: "one two")
        try store.save(doc)
        try store.saveCover(Data([1, 2]), for: doc.id)
        XCTAssertEqual(store.cover(doc.id), Data([1, 2]))
        XCTAssertEqual(try store.list().count, 1)
        try store.delete(doc.id)
        XCTAssertNil(store.cover(doc.id))
    }
}
