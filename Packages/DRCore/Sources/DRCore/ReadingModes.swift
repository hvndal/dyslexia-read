import Foundation

// Small setting types added in CONTRACT-R4 (spacing presets and the read-aloud highlight).

/// Three spacing presets (CONTRACT-R4 section 1, after Cai et al., CHI 2024: people read best with different spacing,
/// so a few clear steps beat one "right" value). Each sets letter spacing, line height and paragraph gap together.
/// First-run default: `.relaxed`.
public enum SpacingDensity: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact, open, relaxed

    public var id: String { rawValue }

    /// Extra letter spacing in em.
    public var letterEm: Double {
        switch self {
        case .compact: return 0.02
        case .open: return 0.04
        case .relaxed: return 0.06
        }
    }

    /// Line height multiple.
    public var lineHeight: Double {
        switch self {
        case .compact: return 1.5
        case .open: return 1.55
        case .relaxed: return 1.65
        }
    }

    /// Gap after a paragraph, in line heights.
    public var paragraphSpacing: Double {
        switch self {
        case .compact: return 0.6
        case .open: return 0.9
        case .relaxed: return 1.2
        }
    }

    /// The first-run default.
    public static let firstRunDefault: SpacingDensity = .relaxed

    /// The density whose three values `letterEm`, `lineHeight` and `paragraphSpacing` all match (within 0.001),
    /// or nil when the person has a custom mix.
    public static func matching(letterEm: Double, lineHeight: Double, paragraphSpacing: Double) -> SpacingDensity? {
        allCases.first {
            abs($0.letterEm - letterEm) < 0.001 && abs($0.lineHeight - lineHeight) < 0.001
                && abs($0.paragraphSpacing - paragraphSpacing) < 0.001
        }
    }
}

/// What the read-aloud highlight shows (CONTRACT-R4 section 3). Both marks are steady tints, never animated.
public enum HighlightMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Soft band under the sentence plus the word mark. Default.
    case sentenceAndWord
    case word
    case sentence
    case off

    public var id: String { rawValue }

    /// True when the sentence band (`Theme.sentenceBand`) is drawn.
    public var showsSentence: Bool { self == .sentenceAndWord || self == .sentence }
    /// True when the spoken word gets the steady `Theme.speak` mark.
    public var showsWord: Bool { self == .sentenceAndWord || self == .word }
}

extension ReaderSettings {
    /// The spacing density these settings match exactly, or nil for a custom mix.
    public var spacingDensity: SpacingDensity? {
        SpacingDensity.matching(letterEm: letterEm, lineHeight: lineHeight, paragraphSpacing: paragraphSpacing)
    }

    /// Sets letter spacing, line height and paragraph gap to `density`, then sanitises. Nothing else changes.
    public mutating func apply(_ density: SpacingDensity) {
        letterEm = density.letterEm
        lineHeight = density.lineHeight
        paragraphSpacing = density.paragraphSpacing
        sanitize()
    }

    /// A copy with `density` applied (see `apply(_:)`).
    public func applying(_ density: SpacingDensity) -> ReaderSettings {
        var r = self
        r.apply(density)
        return r
    }
}
