import SwiftUI
import DRCore

/// The words of the Try screens. A look with a name goes into one sentence for all of them. "No guide" is no name, and
/// "You picked no guide" cannot be put together from pieces in every language, so such a look has whole sentences.
enum CompareNames {
    /// nil for a look without a name: the person's own spacing, no guide, reading silently.
    private static func known(_ look: String, topic: CompareTopic) -> String? {
        switch topic {
        case .letters:
            let face = ReaderFont.byId(look)
            return face.id == "system" ? String(localized: "Device default") : face.name
        case .spacing:
            switch SpacingDensity(rawValue: look) {
            case .compact: return String(localized: "Compact spacing")
            case .open: return String(localized: "Open spacing")
            case .relaxed: return String(localized: "Relaxed spacing")
            case nil: return nil
            }
        case .pageColor:
            return Theme.byId(look).localizedNameString
        case .guide:
            let mode = RulerMode(rawValue: look) ?? .off
            return mode == .off ? nil : mode.localizedLabelString
        case .listening:
            return look == "listen" ? String(localized: "Read and listen") : nil
        }
    }

    static func picked(_ look: String, topic: CompareTopic) -> Text {
        if let name = known(look, topic: topic) { return Text("You picked \(name)") }
        switch topic {
        case .guide: return Text("You picked no guide")
        case .listening: return Text("You picked reading silently")
        case .letters, .spacing, .pageColor: return Text("You picked your own spacing")
        }
    }

    static func feltEasier(_ look: String, topic: CompareTopic, _ timesWon: Int, of roundTotal: Int) -> Text {
        if let name = known(look, topic: topic) {
            return Text("\(name) felt easier \(timesWon) times out of \(roundTotal)")
        }
        switch topic {
        case .guide: return Text("No guide felt easier \(timesWon) times out of \(roundTotal)")
        case .listening: return Text("Reading silently felt easier \(timesWon) times out of \(roundTotal)")
        case .letters, .spacing, .pageColor:
            return Text("Your own spacing felt easier \(timesWon) times out of \(roundTotal)")
        }
    }

    /// On the button that changes the setting. Of the looks without a name only "no guide" is ever offered there.
    static func use(_ look: String, topic: CompareTopic) -> Text {
        if let name = known(look, topic: topic) { return Text("Use \(name)") }
        return Text("Read without a guide")
    }

    /// On the button that leaves everything as it is.
    static func keep(_ look: String, topic: CompareTopic) -> Text {
        if let name = known(look, topic: topic) { return Text("Keep \(name)") }
        return topic == .guide ? Text("Keep reading without a guide") : Text("Keep your own spacing")
    }

    static func title(_ topic: CompareTopic) -> Text {
        switch topic {
        case .letters: return Text("Letters")
        case .spacing: return Text("Spacing")
        case .pageColor: return Text("Page color")
        case .guide: return Text("Reading guide")
        case .listening: return Text("Read and listen")
        }
    }

    static func symbol(_ topic: CompareTopic) -> String {
        switch topic {
        case .letters: return "textformat"
        case .spacing: return "arrow.up.and.down.text.horizontal"
        case .pageColor: return "paintpalette"
        case .guide: return "text.line.first.and.arrowtriangle.forward"
        case .listening: return "headphones"
        }
    }

    static func area(_ topic: CompareTopic) -> AppArea {
        switch topic {
        case .letters: return .read
        case .spacing: return .library
        case .pageColor: return .comfort
        case .guide: return .study
        case .listening: return .listen
        }
    }
}
