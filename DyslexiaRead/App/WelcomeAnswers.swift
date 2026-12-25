import Foundation
import DRCore

// What a person says in the welcome, and what it does to the page (docs/CONTRACT-R5.md section 3.2).
// Foundation only, so the mapping can be checked without a screen. No condition is named: this is a comfort app.

/// What can make reading hard. Each answer only moves ordinary settings, all of them in Settings later.
enum WelcomeNeed: String, CaseIterable, Identifiable, Sendable {
    case losingPlace, glare, crowded, longWords, numbers, tiredness

    var id: String { rawValue }
}

/// The answers so far. They live in memory: nothing is stored until the welcome is left.
struct WelcomeAnswers: Equatable, Sendable {
    var needs: Set<WelcomeNeed> = []
    /// The font picked in step 3. nil keeps the default.
    var fontID: String?
    var layout: ReadingLayout = .pages

    mutating func toggle(_ need: WelcomeNeed) {
        if needs.contains(need) { needs.remove(need) } else { needs.insert(need) }
    }

    /// The settings these answers give on top of `base`, which is what a new install starts with. Always worked out from
    /// `base` again, so taking an answer back puts the page back. With no answers the result is `base`.
    func settings(from base: ReaderSettings) -> ReaderSettings {
        var s = base
        if needs.contains(.losingPlace) {
            s.ruler = .grey
            s.cpl = 38
        }
        if needs.contains(.glare) {
            s.themeId = Theme.oat.id
            // Only the dimming of the Comfort filter. Its tint, grain and focus band stay off, so a gray bar chosen
            // above is still a gray bar.
            var filter = ComfortFilter()
            filter.tint = .none
            filter.grain = false
            filter.gentleFocus = false
            filter.extraLineHeight = 0
            s.comfort = filter
            s.comfortOn = true
        }
        if needs.contains(.crowded) {
            // A new install already has Relaxed spacing, so this goes one step further than it.
            s.apply(SpacingDensity.relaxed)
            s.letterEm = 0.08
            s.lineHeight = 1.8
        }
        if needs.contains(.longWords) {
            s.letterEm = max(s.letterEm, 0.09)
            s.lineHeight = max(s.lineHeight, 1.7)
        }
        if needs.contains(.tiredness) { s.restReminder = true }
        // `.numbers` changes nothing: numbers in groups and in words are always there on the word card.
        if let fontID { s.fontId = fontID }
        s.layout = layout
        s.sanitize()
        return s
    }

    /// Three fonts that look clearly different and have every letter of `language`.
    static func fontChoices(language: String) -> [String] {
        let wanted = [ReaderFont.atkinson, .lexend, .literata, .inclusiveSans, .system]
        return Array(wanted.filter { $0.supports(language: language) }.prefix(3)).map(\.id)
    }
}
