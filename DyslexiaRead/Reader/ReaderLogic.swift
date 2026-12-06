// ReaderLogic.swift
// The reader's decisions as plain values: which page is next, where the ruler goes, which words a page owns,
// how speech offsets map back to words, which voice is best. Foundation and DRCore only (no UIKit, no
// SwiftUI, no AVFoundation), so it type-checks and is tested on Linux. TextKit, SwiftUI and AVFoundation
// code elsewhere in this folder only feeds numbers in and draws what comes out.

import Foundation
import DRCore

// MARK: - Pages

/// One laid-out page of a window.
struct TypesetPage: Equatable {
    /// UTF-16 range of the page inside the window string.
    var chars: NSRange
    /// Global indices of the words whose first character is on this page. Pages tile the words exactly.
    /// Empty only for a page that holds nothing but the tail of an overlong word.
    var words: Range<Int>
    /// Ruler bands in page coordinates (y grows downward from the top of the page).
    var lines: [LineBox]
}

enum ReaderPaging {
    /// What the TextKit chain reports for one page.
    struct RawPage {
        var chars: NSRange
        var lines: [PageMath.RawLine]
    }

    /// Turns raw layout output into pages, drops the unfinished last page of a window that stops before the
    /// end of the document, and says where the window really ends.
    ///
    /// `endWord` is the first word the next window must start with (or the end of the document).
    static func build(rawPages: [RawPage], rendered: RenderedText, total: Int, exactEnd: Bool,
                      ascent: Double, descent: Double, fallbackPitch: Double) -> (pages: [TypesetPage], endWord: Int) {
        let first = rendered.firstWord
        let requestedEnd = first + rendered.wordRanges.count
        var pages: [TypesetPage] = []
        pages.reserveCapacity(rawPages.count)
        for raw in rawPages {
            let range = raw.chars.location..<(raw.chars.location + raw.chars.length)
            let words = PageMath.words(onPageChars: range, wordRanges: rendered.wordRanges, firstWord: first)
            let lines = PageMath.lineBoxes(raw: raw.lines, wordRanges: rendered.wordRanges, firstWord: first,
                                           ascent: ascent, descent: descent, fallbackPitch: fallbackPitch)
            pages.append(TypesetPage(chars: raw.chars, words: words, lines: lines))
        }
        let keep = PageMath.retainedPageCount(pageCount: pages.count, windowEnd: requestedEnd, total: total, exactEnd: exactEnd)
        let reachedEnd = exactEnd || requestedEnd >= total
        if keep < pages.count { pages.removeLast(pages.count - keep) }
        let end: Int
        if pages.isEmpty {
            end = first
        } else if reachedEnd && keep == rawPages.count {
            end = requestedEnd
        } else {
            end = pages[pages.count - 1].words.upperBound
        }
        return (pages, end)
    }
}

// MARK: - Cursor

/// Where the reader is inside the typeset window, and the one place that decides what a page or line step does.
/// The view model owns one and applies the outcome.
struct ReaderCursor: Equatable {
    var total: Int
    var windowFirstWord: Int
    /// First word the next window starts with (end of the retained pages).
    var windowEndWord: Int
    /// Ruler lines on each page of the window.
    var lineCounts: [Int]
    var pageIndex: Int
    var activeLine: Int
    var windowSize: Int = TextModel.windowSize

    static let empty = ReaderCursor(total: 0, windowFirstWord: 0, windowEndWord: 0, lineCounts: [], pageIndex: 0, activeLine: 0)

    enum Outcome: Equatable {
        /// Document edge. Nothing changed.
        case stayed
        /// Another page or line of the window on screen. The cursor already holds the new place.
        case moved
        /// Typeset a window that starts at this word and show its first page (ruler on line 0).
        case loadForward(start: Int)
        /// Typeset exactly this word range and show its last page (ruler on its last line).
        case loadBackward(Range<Int>)
    }

    var pageCount: Int { lineCounts.count }

    var lineCount: Int { lineCounts.indices.contains(pageIndex) ? lineCounts[pageIndex] : 0 }

    var hasNextPage: Bool {
        PageMath.moveForward(pageIndex: pageIndex, pageCount: pageCount, windowFirstWord: windowFirstWord,
                             windowEndWord: windowEndWord, total: total) != .stay
    }

    /// Forward page change: the ruler goes back to the first line.
    mutating func nextPage() -> Outcome {
        switch PageMath.moveForward(pageIndex: pageIndex, pageCount: pageCount, windowFirstWord: windowFirstWord,
                                    windowEndWord: windowEndWord, total: total) {
        case .stay:
            return .stayed
        case .page(let p):
            pageIndex = p
            activeLine = 0
            return .moved
        case .forwardWindow(let start):
            return .loadForward(start: start)
        case .backwardWindow(let range):
            return .loadBackward(range)
        }
    }

    /// Backward page change: the ruler goes to the last line, so reading carries on upward.
    mutating func previousPage() -> Outcome {
        switch PageMath.moveBackward(pageIndex: pageIndex, windowFirstWord: windowFirstWord, windowSize: windowSize) {
        case .stay:
            return .stayed
        case .page(let p):
            pageIndex = p
            activeLine = max(0, lineCounts[p] - 1)
            return .moved
        case .forwardWindow(let start):
            return .loadForward(start: start)
        case .backwardWindow(let range):
            return .loadBackward(range)
        }
    }

    /// One ruler step (+1 down, -1 up). Past the last line the page turns forward, before the first it turns back.
    mutating func stepLine(_ delta: Int) -> Outcome {
        switch PageMath.step(active: activeLine, delta: delta, lineCount: lineCount) {
        case .line(let n):
            activeLine = n
            return .moved
        case .nextPage:
            return nextPage()
        case .previousPage:
            return previousPage()
        }
    }
}

// MARK: - Speech

/// The words of one utterance and where each one starts in its text.
struct SpokenRun: Equatable {
    var text: String
    var words: [String]
    /// UTF-16 start of each word inside `text`.
    var wordOffsets: [Int]
    /// Global index of `words[0]`.
    var firstWord: Int
}

enum ReaderSpeech {
    /// The text to speak for the global words `words` (all of them inside `rendered`). Blocks stay separated
    /// by a newline, so the voice pauses at paragraphs. nil when the range holds no word.
    static func run(rendered: RenderedText, words: Range<Int>) -> SpokenRun? {
        let ranges = rendered.wordRanges
        let a = words.lowerBound - rendered.firstWord
        let b = words.upperBound - rendered.firstWord
        guard a >= 0, b <= ranges.count, a < b else { return nil }
        let units = Array(rendered.string.utf16)
        let start = ranges[a].lowerBound
        let end = ranges[b - 1].upperBound
        guard start >= 0, end <= units.count, start < end else { return nil }
        func slice(_ r: Range<Int>) -> String { String(decoding: units[r], as: UTF16.self) }
        var parts: [String] = []
        var offsets: [Int] = []
        parts.reserveCapacity(b - a)
        offsets.reserveCapacity(b - a)
        for i in a..<b {
            parts.append(slice(ranges[i]))
            offsets.append(ranges[i].lowerBound - start)
        }
        return SpokenRun(text: slice(start..<end), words: parts, wordOffsets: offsets, firstWord: rendered.firstWord + a)
    }

    /// Global index of the word being spoken at `offset` (UTF-16, from `willSpeakRangeOfSpeechString`).
    static func globalWord(atUtteranceOffset offset: Int, run: SpokenRun) -> Int {
        run.firstWord + SpeechPlan.wordIndex(atUTF16: offset, offsets: run.wordOffsets)
    }

    /// `s` without leading and trailing whitespace and newlines.
    static func trimmed(_ s: String) -> String {
        var sub = Substring(s)
        while let first = sub.first, first.isWhitespace { sub.removeFirst() }
        while let last = sub.last, last.isWhitespace { sub.removeLast() }
        return String(sub)
    }

    /// Words of the line `index` on a page: from its first word up to the next line's first word
    /// (or the end of the page).
    static func lineWords(lines: [LineBox], index: Int, pageWords: Range<Int>) -> Range<Int> {
        guard lines.indices.contains(index) else { return pageWords.lowerBound..<pageWords.lowerBound }
        let lo = min(max(lines[index].firstWord, pageWords.lowerBound), pageWords.upperBound)
        let hiRaw = index + 1 < lines.count ? lines[index + 1].firstWord : pageWords.upperBound
        let hi = min(max(hiRaw, lo), pageWords.upperBound)
        return lo..<hi
    }
}

/// Timing for voices that send no word callbacks.
enum SpeechTimeline {
    /// The word being spoken `elapsed` seconds after speech began, and how long it still lasts.
    /// Past the end this is the last word with nothing left. nil for an empty list.
    static func position(atElapsed elapsed: Double, durations: [Double]) -> (index: Int, remaining: Double)? {
        guard !durations.isEmpty else { return nil }
        let t = elapsed.isFinite ? max(0, elapsed) : 0
        var end = 0.0
        for (i, d) in durations.enumerated() {
            end += max(0, d)
            if end > t { return (i, end - t) }
        }
        return (durations.count - 1, 0)
    }
}

// MARK: - Voices

enum ReaderVoice {
    /// Does a voice speaking `voiceLanguage` ("de-DE", "pt_BR") speak `target` ("de", "pt-BR")?
    static func speaks(voiceLanguage: String, target: String) -> Bool {
        let v = normalise(voiceLanguage), t = normalise(target)
        guard !v.isEmpty, !t.isEmpty else { return false }
        return v == t || v.hasPrefix(t + "-")
    }

    /// "pt-BR" gives "pt". Empty stays empty.
    static func primaryLanguage(_ tag: String) -> String {
        normalise(tag).split(separator: "-").first.map(String.init) ?? ""
    }

    /// Best voice: higher quality first (premium, enhanced, default), then a voice from the device's region,
    /// then the smallest identifier so the pick is stable.
    static func best<T>(_ items: [T], quality: (T) -> Int, regionMatches: (T) -> Bool, identifier: (T) -> String) -> T? {
        var best: T?
        var bestScore = Int.min
        var bestId = ""
        for item in items {
            let score = quality(item) * 10 + (regionMatches(item) ? 1 : 0)
            let id = identifier(item)
            if best == nil || score > bestScore || (score == bestScore && id < bestId) {
                best = item
                bestScore = score
                bestId = id
            }
        }
        return best
    }

    // MARK: Choosing a voice (Foundation only, so it is tested on Linux; VoiceCatalog.swift feeds it)

    /// One installed voice reduced to what the choice needs.
    struct Candidate: Equatable {
        var id: String
        /// BCP 47 tag of the voice ("en-US").
        var language: String
        /// 1 default, 2 enhanced, 3 premium (`AVSpeechSynthesisVoiceQuality.rawValue`).
        var quality: Int
        /// A voice the person recorded on this phone (Personal Voice). Never picked by itself.
        var isPersonal: Bool
        /// A joke voice (Bubbles, Zarvox ...). Never picked by itself and left out of lists.
        var isNovelty: Bool

        init(id: String, language: String, quality: Int, isPersonal: Bool = false, isNovelty: Bool = false) {
            self.id = id
            self.language = language
            self.quality = quality
            self.isPersonal = isPersonal
            self.isNovelty = isNovelty
        }
    }

    /// The old robotic "Eloquence" voices (Eddy, Flo, Grandma ...) share the plain quality level of the ordinary
    /// voices, so they would otherwise win a tie on their identifier alone. They are the last choice at a level.
    static func isEloquence(_ id: String) -> Bool {
        id.hasPrefix("com.apple.eloquence.")
    }

    /// How good a voice is for choosing by itself. Premium before enhanced before default; at one level an
    /// ordinary voice before an Eloquence one, then a voice from the device's region, then the voice the system
    /// itself would use for that language.
    static func score(_ c: Candidate, region: String?, systemDefaultIds: Set<String>) -> Int {
        var score = min(max(c.quality, 0), 3) * 1000
        if !isEloquence(c.id) { score += 100 }
        if let region, !region.isEmpty, normalise(c.language).hasSuffix("-" + region.lowercased()) { score += 10 }
        if systemDefaultIds.contains(c.id) { score += 1 }
        return score
    }

    /// The voices that speak `target`, best first: the person's own voices at the top (they only show up once
    /// Personal Voice is allowed), then by `score`, then by identifier so the order is stable. Joke voices are
    /// left out. Empty when no voice speaks `target`.
    private static func ranked(_ candidates: [Candidate], target: String, region: String?,
                               systemDefaultIds: Set<String>) -> [Candidate] {
        candidates
            .filter { !$0.isNovelty && speaks(voiceLanguage: $0.language, target: target) }
            .sorted { a, b in
                if a.isPersonal != b.isPersonal { return a.isPersonal }
                let sa = score(a, region: region, systemDefaultIds: systemDefaultIds)
                let sb = score(b, region: region, systemDefaultIds: systemDefaultIds)
                if sa != sb { return sa > sb }
                return a.id < b.id
            }
    }

    /// Languages to try, in order: the document's (when known), the device's, then English.
    private static func targets(document: String?, deviceLanguage: String) -> [String] {
        var out: [String] = []
        if let document, !primaryLanguage(document).isEmpty { out.append(document) }
        if !out.contains(deviceLanguage) { out.append(deviceLanguage) }
        if !out.contains("en") { out.append("en") }
        return out
    }

    /// The voices to offer for `language` (nil = the device language), best first: the person's own voices at the
    /// top, then premium before enhanced before default (see `score`). When no voice speaks `language`, the voices
    /// of the device language are listed instead, then English. Joke voices are left out.
    static func listing(_ candidates: [Candidate], language: String?, deviceLanguage: String, deviceRegion: String?,
                        systemDefaultIds: Set<String> = []) -> [Candidate] {
        for target in targets(document: language, deviceLanguage: deviceLanguage) {
            let found = ranked(candidates, target: target, region: deviceRegion, systemDefaultIds: systemDefaultIds)
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The identifier of the voice to speak with.
    ///
    /// 1. `preferred` (the voice chosen in Settings, when it is installed) if it speaks the document's language,
    ///    or when the language of the document is not known.
    /// 2. Otherwise the best ordinary voice for the document's language,
    /// 3. else for the device language,
    /// 4. else for English.
    /// A personal voice or a joke voice is only ever used when the person chose it (step 1).
    /// nil when no voice speaks any of those (the system default is then used).
    static func pick(preferred: Candidate?, candidates: [Candidate], documentLanguage: String?,
                     deviceLanguage: String, deviceRegion: String?, systemDefaultIds: Set<String> = []) -> String? {
        let document = documentLanguage.flatMap { primaryLanguage($0).isEmpty ? nil : $0 }
        if let chosen = preferred {
            if let document {
                if speaks(voiceLanguage: chosen.language, target: document) { return chosen.id }
            } else {
                return chosen.id
            }
        }
        let ordinary = candidates.filter { !$0.isPersonal }
        for target in targets(document: document, deviceLanguage: deviceLanguage) {
            if let best = ranked(ordinary, target: target, region: deviceRegion, systemDefaultIds: systemDefaultIds).first {
                return best.id
            }
        }
        return nil
    }

    private static func normalise(_ tag: String) -> String {
        tag.replacingOccurrences(of: "_", with: "-").lowercased()
    }
}
