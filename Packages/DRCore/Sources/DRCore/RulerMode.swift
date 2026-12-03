import Foundation

/// How the active line is marked. See docs/RESEARCH.md for the evidence behind each mode.
public enum RulerMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case off, grey, shade, underline, lightbox

    public var id: String { rawValue }

    /// Short name for menus.
    public var label: String {
        switch self {
        case .off: return "Off"
        case .grey: return "Grey bar"
        case .shade: return "Shade"
        case .underline: return "Underline"
        case .lightbox: return "Gentle focus"
        }
    }

    /// One plain sentence. No health claims.
    public var blurb: String {
        switch self {
        case .off: return "No guide."
        case .grey: return "A soft bar behind the line. It helped speed in one study."
        case .shade: return "Lines below the bar fade a little."
        case .underline: return "A thin rule under the line."
        case .lightbox: return "Dims the other lines, but never to unreadable."
        }
    }
}
