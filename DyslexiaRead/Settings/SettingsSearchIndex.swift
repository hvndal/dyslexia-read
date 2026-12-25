import Foundation
import DRCore

/// The words of the pages, for "Find a setting". Titles are the ones on the pages; the extra words are the names
/// of the choices, so "peach", "rain" or "Lexend" find their page too.
enum SettingsSearchIndex {
    static func entries() -> [SettingsSearchEntry] {
        var out: [SettingsSearchEntry] = []
        func add(_ anchor: SettingsAnchor, _ page: SettingsPage, _ title: String, _ words: [String] = []) {
            out.append(SettingsSearchEntry(anchor: anchor, page: page.rawValue, title: title, words: words))
        }

        add(.unlock, .plus, String(localized: "Lagom Plus"),
            [String(localized: "Restore purchase"), String(localized: "Unlock"), String(localized: "What Plus includes")])

        add(.pageColor, .comfort, String(localized: "Page color"), Theme.all.map(\.localizedNameString))
        add(.comfortLink, .comfort, String(localized: "Comfort filter"))
        add(.dimmer, .comfort, String(localized: "Screen dimmer"), [String(localized: "Dimmer")])
        add(.softPictures, .comfort, String(localized: "Softer pictures"))
        add(.areaColors, .comfort, String(localized: "Color for each area"))
        add(.paperGrain, .comfort, String(localized: "Paper grain"), [String(localized: "Static grain")])
        add(.grainStrength, .comfort, String(localized: "Grain strength"))
        if #available(iOS 26.0, *) {
            add(.glass, .comfort, String(localized: "Liquid Glass bars"))
        }

        add(.comfortSwitch, .comfortFilter, String(localized: "Comfort filter"))
        add(.tint, .comfortFilter, String(localized: "Tint"), [String(localized: "Rose"), String(localized: "Amber")])
        add(.tintStrength, .comfortFilter, String(localized: "Tint strength"))
        add(.pageDim, .comfortFilter, String(localized: "Dim the page"))
        add(.fineGrain, .comfortFilter, String(localized: "Fine grain"))
        add(.fineGrainStrength, .comfortFilter, String(localized: "Grain strength"))
        add(.gentleFocus, .comfortFilter, String(localized: "Gentle focus"))
        add(.extraLineSpacing, .comfortFilter, String(localized: "Extra line spacing"))
        add(.resetComfort, .comfortFilter, String(localized: "Reset the comfort filter"))

        add(.font, .text, String(localized: "Font"))
        add(.textSize, .text, String(localized: "Text size"))
        add(.spacing, .text, String(localized: "Spacing"),
            [String(localized: "Compact"), String(localized: "Open"), String(localized: "Relaxed")])
        add(.letterSpacing, .text, String(localized: "Letter spacing"))
        add(.lineHeight, .text, String(localized: "Space between lines"), [String(localized: "Line height")])
        add(.lineLength, .text, String(localized: "Line length"),
            [String(localized: "Characters per line"), String(localized: "Narrow \(LineLengthStep.narrow)"),
             String(localized: "Standard \(LineLengthStep.standard)")])
        add(.paragraphSpacing, .text, String(localized: "Space between paragraphs"))

        add(.fontList, .fonts, String(localized: "Fonts"), ReaderFont.all.map { SettingsNames.font($0.id) })
        add(.compareFonts, .fonts, String(localized: "Compare two at a time"))
        add(.fastestFont, .fonts, String(localized: "Find my fastest font"))

        add(.layout, .reading, String(localized: "Pages or Scroll"),
            [String(localized: "Pages"), String(localized: "Scroll")])
        add(.guide, .reading, String(localized: "Reading guide"), RulerMode.allCases.map(\.localizedLabelString))
        add(.guideDim, .reading, String(localized: "Gentle focus dim"))
        add(.pictures, .reading, String(localized: "Pictures"))
        add(.timeLeft, .reading, String(localized: "Time left"))
        add(.marginGuide, .reading, String(localized: "Margin guide"))
        add(.whereLeft, .reading, String(localized: "Show where I left off"), [String(localized: "Where was I?")])
        add(.keepScreenOn, .reading, String(localized: "Keep the screen on"))
        add(.plainReader, .reading, String(localized: "Plain reader"))
        add(.startPoint, .reading, String(localized: "Start point"), Preset.all.map(\.localizedNameString))
        add(.labs, .reading, String(localized: "Labs"))

        add(.oneWord, .labs, String(localized: "One word at a time"))
        add(.pace, .labs, String(localized: "Pace"))
        add(.boldStarts, .labs, String(localized: "Bold word starts"))

        add(.sample, .listening, String(localized: "Hear a sample"))
        add(.voice, .listening, String(localized: "Change voice"), [String(localized: "Voice")])
        add(.speed, .listening, String(localized: "Speaking speed"))
        add(.highlight, .listening, String(localized: "Highlight while listening"),
            [String(localized: "Sentence and word"), String(localized: "Word"), String(localized: "Sentence")])
        add(.sleepTimer, .listening, String(localized: "Sleep timer"))
        add(.lockScreen, .listening, String(localized: "Lock Screen"))
        add(.describePictures, .listening, String(localized: "Describe pictures"))

        add(.voiceList, .voice, String(localized: "Voice"))
        add(.naturalVoice, .voice, String(localized: "Natural voice"), [String(localized: "Download voice")])
        add(.personalVoice, .voice, String(localized: "Use my own voice (Personal Voice)"))

        add(.soundNow, .study, String(localized: "Background sound"), [String(localized: "Volume")])
        add(.chooseSound, .study, String(localized: "Choose a sound"))
        add(.quieter, .study, String(localized: "Quieter while listening"))
        add(.finishSentence, .study, String(localized: "Finish the sentence first"))
        add(.chime, .study, String(localized: "Soft chime at the end"))
        add(.notify, .study, String(localized: "Tell me when the time is up"))
        add(.breakLength, .study, String(localized: "Break"))
        add(.keepAwake, .study, String(localized: "Keep the screen awake"))
        add(.tiredReminder, .study, String(localized: "Tired-eyes reminder"))
        add(.restReminder, .study, String(localized: "Rest reminder"))

        add(.soundList, .sounds, String(localized: "Sounds"), StudySound.allCases.map(SettingsNames.soundString))

        add(.howItWorks, .help, String(localized: "How it works"))
        add(.intro, .help, String(localized: "Watch the 25 second intro"))
        add(.privacy, .help, String(localized: "Privacy"))
        add(.support, .help, String(localized: "Get help and support"))
        add(.licenses, .help, String(localized: "Font licenses"))
        add(.research, .help, String(localized: "What the research says"))
        add(.credits, .help, String(localized: "Credits"), [String(localized: "Voices"), String(localized: "Books")])
        return out
    }
}
