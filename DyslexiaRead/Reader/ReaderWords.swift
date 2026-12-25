// The sentences the reader and the find screen say: where the person is, how long a part takes, how far the text is read.
// Pure, so that the numbers can be tested without a screen. Foundation only.

import Foundation
import DRCore

enum ReaderWords {

    /// The number a chapter is known by. The part before the first heading ("Beginning") has none.
    static func number(of chapter: Chapter, in chapters: [Chapter]) -> Int? {
        if chapter.title.isEmpty { return nil }
        return chapter.index + (chapters.first?.title.isEmpty == true ? 0 : 1)
    }

    /// The steps of "Space between lines" in Quick settings. The first three are the line heights of the three spacings.
    static let lineStops: [Double] = [1.5, 1.55, 1.65, 1.8]

    /// Which stop a line height counts as, so that any value from Settings has a word.
    static func lineStop(_ lineHeight: Double) -> Int {
        lineStops.indices.min { abs(lineStops[$0] - lineHeight) < abs(lineStops[$1] - lineHeight) } ?? 0
    }

    /// The next stop down or up from `lineHeight`, nil at the end.
    static func lineHeight(after lineHeight: Double, step: Int) -> Double? {
        let next = step < 0 ? lineStops.last { $0 < lineHeight - 0.001 } : lineStops.first { $0 > lineHeight + 0.001 }
        return next
    }

    /// Whole percent of the text before word `position`. Rounded down, so 100 is only said at the very end.
    static func percent(position: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return min(max(0, position), total) * 100 / total
    }

    /// The percent sign is written and placed differently from language to language.
    static func percentText(_ percent: Int) -> String {
        (Double(percent) / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    /// The place button: "Ch. 3, 24%", or only the percent in a text without chapters.
    static func place(chapter: Int?, percent: Int) -> String {
        guard let chapterNumber = chapter else { return percentText(percent) }
        return String(localized: "Ch. \(chapterNumber), \(percentText(percent))")
    }

    /// The place button while a study session runs: "24%, 18 min".
    static func sessionPlace(percent: Int, minutesLeft: Int?) -> String {
        guard let sessionLeft = minutesLeft else { return percentText(percent) }
        let wholeMinutes: Int = sessionLeft
        return String(localized: "\(percentText(percent)), \(wholeMinutes) min")
    }

    static func percentRead(_ percent: Int) -> String {
        String(localized: "\(percent) percent read")
    }

    static func chapterName(_ chapterNumber: Int) -> String {
        String(localized: "Chapter \(chapterNumber)")
    }

    static func minutesLeft(_ minutes: Int) -> String {
        String(localized: "\(minutes) minutes left")
    }

    static func aboutMinutes(_ minutes: Int) -> String {
        String(localized: "About \(minutes) minutes")
    }

    static func hereAbout(minutesLeft minutes: Int) -> String {
        String(localized: "You are here, about \(minutes) minutes left")
    }

    static func finished(_ title: String) -> String {
        String(localized: "You finished \(title).")
    }

    /// The note after a change of look, with the "Put it back" button: "Now Lexend, 23 points".
    static func changedLook(font: String, points: Int) -> String {
        String(localized: "Now \(font), \(points) points")
    }

    /// Above the results of "Find a word". `limited` means there may be more than are listed.
    static func found(_ passageCount: Int, limited: Bool) -> String {
        if passageCount == 0 { return String(localized: "No passages found.") }
        if limited { return String(localized: "First \(passageCount) passages") }
        return String(localized: "\(passageCount) passages found")
    }

    /// The speed pill: "Speed 1.0".
    static func speed(_ rate: Double) -> String {
        let speedText: String = rate.formatted(.number.precision(.fractionLength(1...2)))
        return String(localized: "Speed \(speedText)")
    }
}
