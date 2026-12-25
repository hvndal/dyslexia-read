import Foundation

// What "Find a setting" looks through. Foundation only: the view hands in the names it shows, so the search finds
// a page colour, font, guide, start point or sound by the word the person sees.

/// A place a search result can jump to. One for every control, so nothing can be on a page and not be found.
enum SettingsAnchor: String, CaseIterable {
    case unlock
    case pageColor, comfortLink, comfortSwitch, tint, tintStrength, pageDim, fineGrain, fineGrainStrength
    case gentleFocus, extraLineSpacing, resetComfort, dimmer, softPictures, areaColors, paperGrain, grainStrength, glass
    case font, textSize, spacing, letterSpacing, lineHeight, lineLength, paragraphSpacing
    case fontList, fastestFont, compareFonts
    case startPoint, layout, guide, guideDim, pictures, timeLeft, marginGuide, whereLeft, keepScreenOn, plainReader, labs
    case oneWord, pace, boldStarts
    case voice, sample, speed, highlight, sleepTimer, lockScreen, describePictures
    case voiceList, naturalVoice, personalVoice
    case soundNow, chooseSound, quieter, finishSentence, chime, notify, breakLength, keepAwake, tiredReminder, restReminder
    case soundList
    case howItWorks, intro, privacy, support, licenses, research, credits
}

struct SettingsSearchEntry: Identifiable, Equatable {
    let anchor: SettingsAnchor
    /// The page's case name in `SettingsPage`.
    let page: String
    let title: String
    /// Other words that lead here: the names of the choices.
    var words: [String] = []

    var id: String { anchor.rawValue }

    func matches(_ query: String) -> Bool {
        title.localizedStandardContains(query) || words.contains { $0.localizedStandardContains(query) }
    }
}

enum SettingsSearch {
    /// The entries that match, in the order of the pages. An empty question finds nothing.
    static func results(_ query: String, in entries: [SettingsSearchEntry]) -> [SettingsSearchEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return entries.filter { $0.matches(trimmed) }
    }
}
