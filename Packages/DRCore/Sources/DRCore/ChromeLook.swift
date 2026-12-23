import Foundation

/// How a piece of app chrome (a bar, a switch, a chip) is drawn. One rule, kept out of the views so it can be tested
/// on Linux. The app reads the system settings and passes them in.
public enum ChromeLook: Equatable, Sendable {
    /// Real Liquid Glass (iOS 26 and later). Drawn by `Glass.swift` in the app.
    case glass
    /// Flat theme surface with an outline. Same shape and size as the glass, so changing between them never moves
    /// anything.
    case solid(Reason)

    public enum Reason: String, CaseIterable, Sendable {
        /// This iOS version (or this build) has no Liquid Glass.
        case notAvailable
        /// "Liquid Glass bars" is off in Settings, Look.
        case switchedOff
        /// The system's Reduce Transparency is on.
        case reduceTransparency
        /// The system's Increase Contrast is on. The system would turn glass "predominantly black or white", which the
        /// palette never uses, so the app draws its own flat bar with a stronger outline instead.
        case increaseContrast
    }

    public static func resolve(available: Bool, wanted: Bool,
                               reduceTransparency: Bool, increaseContrast: Bool) -> ChromeLook {
        if !available { return .solid(.notAvailable) }
        if !wanted { return .solid(.switchedOff) }
        if reduceTransparency { return .solid(.reduceTransparency) }
        if increaseContrast { return .solid(.increaseContrast) }
        return .glass
    }

    /// The person asked for glass, but a system setting keeps the bars flat. Settings says so under the switch, so it
    /// never looks broken.
    public var isHeldFlatBySystem: Bool {
        self == .solid(.reduceTransparency) || self == .solid(.increaseContrast)
    }
}
