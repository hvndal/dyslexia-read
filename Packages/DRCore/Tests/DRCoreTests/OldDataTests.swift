import Foundation
import XCTest
@testable import DRCore

/// Updates must keep every text, every place and every setting.
///
/// The files under Tests/OldData were written by the released versions themselves, never by hand (OldData/README.txt).
/// If a test here fails, the new code would lose or move something a person already has. Fix the code, not the files.
final class OldDataTests: XCTestCase {
    private static let versions = ["v0.1.0", "v1.0", "v1.1"]

    /// Packages/DRCore/Tests/OldData, beside this target's folder so SwiftPM does not treat the files as its sources.
    private static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("OldData")
    }

    private struct Expected: Decodable {
        struct Doc: Decodable {
            var id: UUID, title: String, isMarkdown: Bool, wordCount: Int, position: Int, blocks: Int, headings: Int
            var wordAtPosition: String, wordsFNV1a64: String, created: Date, updated: Date
        }
        struct Item: Decodable { var id: UUID, kind: InboxItemKind, title: String, url: String? }
        var documents: [Doc], covers: [UUID], inbox: [Item], settings: [String]
    }

    private func expected(_ version: String) throws -> Expected {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try d.decode(Expected.self, from: Data(contentsOf: Self.root.appendingPathComponent("\(version)/expected.json")))
    }

    /// A fresh copy, so a test can never change the old files.
    private func copy(_ path: String) throws -> URL {
        let to = FileManager.default.temporaryDirectory.appendingPathComponent("old-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: Self.root.appendingPathComponent(path), to: to)
        addTeardownBlock { try? FileManager.default.removeItem(at: to) }
        return to
    }

    /// FNV-1a over every word. Equal means no word moved, joined, split or changed.
    private func fingerprint(_ words: [String]) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for w in words { for b in Array(w.utf8) + [0x1F] { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01b3 } }
        let s = String(h, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }

    func testEveryTextAndPlaceIsKept() throws {
        for version in Self.versions {
            let want = try expected(version)
            let store = try DocumentStore(directory: copy("\(version)/data/Library/Application Support/DyslexiaRead/Library"))
            // Twice: as found, and again after the new code saved every text once.
            for pass in ["as found", "after a save"] {
                let docs = try store.list()
                XCTAssertEqual(docs.map(\.id), want.documents.map(\.id), "\(version), \(pass): list or order")
                for (doc, e) in zip(docs, want.documents) {
                    let name = "\(version), \(pass), \(e.title)"
                    let words = doc.blocks.flatMap(\.words)
                    XCTAssertEqual(doc.title, e.title, name)
                    XCTAssertEqual(doc.isMarkdown, e.isMarkdown, name)
                    XCTAssertEqual(doc.position, e.position, "\(name): place")
                    XCTAssertEqual(words.indices.contains(doc.position) ? words[doc.position] : "", e.wordAtPosition, "\(name): word at the place")
                    XCTAssertEqual(fingerprint(words), e.wordsFNV1a64, "\(name): words")
                    XCTAssertEqual(words.count, e.wordCount, "\(name): counted words")
                    XCTAssertEqual(doc.wordCount, e.wordCount, "\(name): stored word count")
                    XCTAssertEqual(doc.blocks.count, e.blocks, "\(name): paragraphs")
                    XCTAssertEqual(doc.blocks.filter(\.heading).count, e.headings, "\(name): headings")
                    XCTAssertEqual(doc.created, e.created, name)
                    XCTAssertEqual(doc.updated, e.updated, name)
                    try store.save(doc)
                }
                for id in want.covers { XCTAssertNotNil(store.cover(id), "\(version), \(pass): cover") }
            }
        }
    }

    func testEverySettingIsKept() throws {
        for version in Self.versions {
            for name in try expected(version).settings {
                let raw = try Data(contentsOf: Self.root.appendingPathComponent("\(version)/settings/\(name).json"))
                let suite = "old-\(UUID().uuidString)"
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                defaults.set(raw, forKey: ReaderSettings.storageKey)
                let settings = ReaderSettings.load(defaults)
                XCTAssertTrue(settings.onboarded, "\(version) \(name): the welcome would open again")
                settings.save(defaults)
                let saved = try XCTUnwrap(defaults.data(forKey: ReaderSettings.storageKey))
                let old = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
                let new = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
                for key in old.keys.sorted() {
                    XCTAssertEqual(try text(old[key]), try text(new[key]), "\(version) \(name): \(key)")
                }
            }
        }
    }

    func testTheEarlierLookComesBackAfterThePlainReader() throws {
        let raw = try Data(contentsOf: Self.root.appendingPathComponent("v1.1/settings/plain-reader-on.json"))
        let settings = try JSONDecoder().decode(ReaderSettings.self, from: raw)
        XCTAssertTrue(settings.isPlain)
        let back = settings.settingPlain(false)
        XCTAssertFalse(back.isPlain)
        XCTAssertEqual(back.themeId, "oat")
        XCTAssertEqual(back.fontId, "literata")
        XCTAssertEqual(back.cpl, 36)
        XCTAssertEqual(back.ruler, .underline)
    }

    func testSharedTextsStillWaiting() throws {
        for version in Self.versions {
            let want = try expected(version).inbox
            let inbox = try SharedInbox(directory: copy("\(version)/group/Inbox"))
            let items = try inbox.pending()
            XCTAssertEqual(items.map(\.id), want.map(\.id), version)
            XCTAssertEqual(items.map(\.kind), want.map(\.kind), version)
            XCTAssertEqual(items.map(\.title), want.map(\.title), version)
            XCTAssertEqual(items.map(\.url), want.map(\.url), version)
        }
    }

    /// `true` and `1` stay different, and key order does not matter.
    private func text(_ value: Any?) throws -> String {
        guard let value else { return "missing" }
        return String(decoding: try JSONSerialization.data(withJSONObject: [value], options: [.sortedKeys]), as: UTF8.self)
    }
}
