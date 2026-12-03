import Foundation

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

    /// Computes `wordCount`. Dates are whole seconds so a save and load round trip is exact.
    public init(title: String, text: String, isMarkdown: Bool = false) {
        let now = Document.wholeSeconds(Date())
        self.id = UUID()
        self.title = title
        self.text = text
        self.isMarkdown = isMarkdown
        self.wordCount = TextModel.wordCount(TextModel.blocks(from: text, markdown: isMarkdown))
        self.position = 0
        self.created = now
        self.updated = now
    }

    /// Parsed on every call (it walks the whole text). Callers that read it often should keep the result.
    public var blocks: [Block] { TextModel.blocks(from: text, markdown: isMarkdown) }

    /// `position / wordCount`, 0...1.
    public var progress: Double {
        guard wordCount > 0 else { return 0 }
        return min(1, max(0, Double(position) / Double(wordCount)))
    }

    // MARK: Codable (tolerant of missing keys so older and newer files still open)

    private enum CodingKeys: String, CodingKey {
        case id, title, text, isMarkdown, wordCount, position, created, updated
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
        if let wc = (try? c.decodeIfPresent(Int.self, forKey: .wordCount)) ?? nil, wc >= 0 {
            wordCount = wc
        } else {
            wordCount = TextModel.wordCount(TextModel.blocks(from: text, markdown: isMarkdown))
        }
        position = max(0, ((try? c.decodeIfPresent(Int.self, forKey: .position)) ?? nil) ?? 0)
    }

    private static func wholeSeconds(_ d: Date) -> Date {
        Date(timeIntervalSince1970: d.timeIntervalSince1970.rounded(.down))
    }
}
