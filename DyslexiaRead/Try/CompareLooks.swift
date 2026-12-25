import Foundation
import DRCore

/// Which two looks a comparison shows, and what choosing one of them changes. A look is kept as a short id (a font, a
/// page colour, a spacing), so an old result can still be named later. No views and no words here.
enum CompareLooks {
    static let rounds = 5

    /// The spacing that matches none of the three sets.
    static let ownSpacing = "current"

    struct Pair: Equatable {
        /// The person's own look.
        var a: String
        /// The same with one difference.
        var b: String
    }

    /// `fonts` are the faces that can draw the texts; `tries` is how often this topic was finished before, so "Try again"
    /// moves on to another font or page colour.
    static func pair(_ topic: CompareTopic, settings: ReaderSettings, fonts: [String], tries: Int) -> Pair {
        switch topic {
        case .letters:
            let first = settings.fontId == "lexend" ? "atkinson" : "lexend"
            let others = [first] + fonts.filter { $0 != first }
            let candidates = others.filter { $0 != settings.fontId && fonts.contains($0) }
            return Pair(a: settings.fontId, b: rotated(candidates, tries) ?? first)
        case .spacing:
            let now = SpacingDensity.matching(letterEm: settings.letterEm, lineHeight: settings.lineHeight,
                                              paragraphSpacing: settings.paragraphSpacing)
            // The next wider set. Where nothing is wider: the one below the widest, or the widest itself against a mix of
            // the person's own that goes beyond it.
            let wider = SpacingDensity.allCases.first { $0.letterEm > settings.letterEm + 0.001 }
            return Pair(a: now?.rawValue ?? ownSpacing, b: (wider ?? (now == .relaxed ? .open : .relaxed)).rawValue)
        case .pageColor:
            var candidates = ["oat", "softDark"]
            if Theme.byId(settings.themeId).dark { candidates = ["oat", "cream"] }
            candidates.removeAll { $0 == settings.themeId }
            return Pair(a: settings.themeId, b: rotated(candidates, tries) ?? "oat")
        case .guide:
            // The guide the reader really draws, also when it comes from the Comfort filter.
            let now = settings.effective().ruler
            return Pair(a: now.rawValue, b: (now == .off ? RulerMode.grey : .off).rawValue)
        case .listening:
            return Pair(a: "read", b: "listen")
        }
    }

    private static func rotated(_ list: [String], _ tries: Int) -> String? {
        list.isEmpty ? nil : list[max(0, tries) % list.count]
    }

    /// The guide on a page with this look. In every other comparison a guide would be a second difference.
    static func guide(_ look: String, topic: CompareTopic) -> RulerMode {
        topic == .guide ? RulerMode(rawValue: look) ?? .off : .off
    }

    /// The person's own settings with this look: what a page is drawn with, and what "Use ..." saves.
    static func applying(_ look: String, topic: CompareTopic, to settings: ReaderSettings) -> ReaderSettings {
        var new = settings
        switch topic {
        case .letters: new.fontId = look
        case .spacing:
            if let density = SpacingDensity(rawValue: look) { new = new.applying(density) }
        case .pageColor: new.themeId = look
        case .guide:
            let mode = guide(look, topic: topic)
            new.ruler = mode
            // The Comfort filter would put its own guide in place of the chosen one.
            if new.comfortOn && mode != .lightbox { new.comfort.gentleFocus = false }
        case .listening: break
        }
        return new
    }
}
