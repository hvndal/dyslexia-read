import Foundation

/// Finds where a new word or phrase starts in a run of text written without spaces.
/// The app gives DRCore one of these. `PhraseModel` (below) needs nothing from Apple, so it is tested on Linux.
public protocol WordSegmenting: Sendable {
    /// `run` holds no white space. `script` is what the whole text is written in (Han letters in a Japanese text come
    /// as `.japanese`). Returns indices inside `run`, rising, never `startIndex`. An empty answer means "no idea".
    func wordStarts(in run: String, script: Script) -> [String.Index]
}

/// One phrase model per script, and an optional fallback (the app passes its `NLTokenizer` wrapper) for the rest.
public struct SegmenterSet: WordSegmenting {
    private let models: [Script: PhraseModel]
    private let fallback: (any WordSegmenting)?
    public init(models: [Script: PhraseModel], fallback: (any WordSegmenting)? = nil) {
        self.models = models
        self.fallback = fallback
    }
    public func wordStarts(in run: String, script: Script) -> [String.Index] {
        models[script]?.wordStarts(in: run) ?? fallback?.wordStarts(in: run, script: script) ?? []
    }
}

/// Phrase model of the BudouX project (Google, Apache License 2.0): 13 small score tables and one threshold.
public struct PhraseModel: Sendable {
    private let tables: [[UInt64: Int32]]
    private let total: Int
    private static let names = ["UW1", "UW2", "UW3", "UW4", "UW5", "UW6", "BW1", "BW2", "BW3", "TW1", "TW2", "TW3", "TW4"]

    /// `json` is one of the project's model files (ja.json, zh-hans.json, zh-hant.json, th.json).
    public init(json: Data) throws {
        let raw = try JSONDecoder().decode([String: [String: Int32]].self, from: json)
        tables = Self.names.map { name in
            var t: [UInt64: Int32] = [:]
            for (k, v) in raw[name] ?? [:] {
                var key: UInt64 = 0
                for u in k.unicodeScalars { key = key << 21 | UInt64(u.value) }
                t[key] = v
            }
            return t
        }
        total = raw.values.reduce(0) { $0 + $1.values.reduce(0) { $0 + Int($1) } }
    }

    public func wordStarts(in run: String) -> [String.Index] {
        let view = run.unicodeScalars
        let s = view.map { UInt64($0.value) }
        guard s.count > 1 else { return [] }
        var out: [String.Index] = []
        var index = view.startIndex
        func t(_ k: Int, _ key: UInt64) -> Int { Int(tables[k][key] ?? 0) }
        func two(_ a: Int) -> UInt64 { s[a] << 21 | s[a + 1] }
        func three(_ a: Int) -> UInt64 { s[a] << 42 | s[a + 1] << 21 | s[a + 2] }
        for i in 1..<s.count {
            index = view.index(after: index)
            var score = t(2, s[i - 1]) + t(3, s[i]) + t(7, two(i - 1))
            if i > 2 { score += t(0, s[i - 3]) + t(9, three(i - 3)) }
            if i > 1 { score += t(1, s[i - 2]) + t(6, two(i - 2)) + t(10, three(i - 2)) }
            if i + 1 < s.count { score += t(4, s[i + 1]) + t(8, two(i)) + t(11, three(i - 1)) }
            if i + 2 < s.count { score += t(5, s[i + 2]) + t(12, three(i)) }
            if 2 * score > total { out.append(index) }
        }
        return out
    }
}
