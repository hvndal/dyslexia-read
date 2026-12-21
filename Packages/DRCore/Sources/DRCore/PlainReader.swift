import Foundation

/// The settings that make the page look like a reading aid. "Plain reader" swaps them for an ordinary book page
/// and keeps the originals here to put back.
public struct ReadingLook: Codable, Equatable, Sendable {
    public var themeId: String
    public var fontId: String
    public var cpl: Int
    public var letterEm: Double
    public var lineHeight: Double
    public var paragraphSpacing: Double
    public var ruler: RulerMode
    public var marginGuide: Bool
    public var grain: Bool
    public var comfortOn: Bool
    public var labOneWord: Bool
    public var labBoldStarts: Bool

    init(_ s: ReaderSettings) {
        themeId = s.themeId
        fontId = s.fontId
        cpl = s.cpl
        letterEm = s.letterEm
        lineHeight = s.lineHeight
        paragraphSpacing = s.paragraphSpacing
        ruler = s.ruler
        marginGuide = s.marginGuide
        grain = s.grain
        comfortOn = s.comfortOn
        labOneWord = s.labOneWord
        labBoldStarts = s.labBoldStarts
    }

    func apply(to s: inout ReaderSettings) {
        s.themeId = themeId
        s.fontId = fontId
        s.cpl = cpl
        s.letterEm = letterEm
        s.lineHeight = lineHeight
        s.paragraphSpacing = paragraphSpacing
        s.ruler = ruler
        s.marginGuide = marginGuide
        s.grain = grain
        s.comfortOn = comfortOn
        s.labOneWord = labOneWord
        s.labBoldStarts = labBoldStarts
    }
}

extension ReaderSettings {
    public var isPlain: Bool { plainBackup != nil }

    /// Turns "Plain reader" on or off. On: the device font, ordinary spacing, long lines and no guides, so the app
    /// reads like any other book app. Text size, voice and speed stay. Off: the earlier look comes back exactly.
    public func settingPlain(_ on: Bool) -> ReaderSettings {
        var s = self
        if on {
            guard s.plainBackup == nil else { return s }
            s.plainBackup = ReadingLook(s)
            s.themeId = s.theme.dark ? Theme.softDark.id : Theme.creamWhite.id
            s.fontId = ReaderFont.system.id
            s.cpl = Typo.cpl.upperBound
            s.letterEm = Typo.letterEm.lowerBound
            s.lineHeight = Typo.lineHeight.lowerBound
            s.paragraphSpacing = ReaderSettings.legacyParagraphSpacing
            s.ruler = .off
            s.marginGuide = false
            s.grain = false
            s.comfortOn = false
            s.labOneWord = false
            s.labBoldStarts = false
        } else if let look = s.plainBackup {
            look.apply(to: &s)
            s.plainBackup = nil
        }
        s.sanitize()
        return s
    }
}
