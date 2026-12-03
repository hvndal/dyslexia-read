import Foundation

/// Pure helpers for the static grain texture. Foundation only, so the logic can be tested on any platform.
enum GrainNoise {
    /// Tile edge in pixels. White noise has no pattern, so a small tile repeats without visible seams.
    static let side = 128

    /// Allowed overlay strength (docs/RESEARCH.md: 2 to 5 percent, never animated).
    static let opacityRange: ClosedRange<Double> = 0.02...0.05

    /// Used when a stored value is not a number.
    static let defaultOpacity = 0.03

    static func clampedOpacity(_ value: Double) -> Double {
        if value.isNaN { return defaultOpacity }
        return min(max(value, opacityRange.lowerBound), opacityRange.upperBound)
    }

    /// Deterministic grey noise, one byte per pixel (xorshift64*). The same seed always gives the same tile,
    /// so the texture is identical on every launch. It is generated once and never changes while running.
    static func bytes(count: Int, seed: UInt64 = 0x9E37_79B9_7F4A_7C15) -> [UInt8] {
        guard count > 0 else { return [] }
        var state: UInt64 = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        var out = [UInt8](repeating: 0, count: count)
        for i in 0..<count {
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            let mixed = state &* 2_685_821_657_736_338_717
            out[i] = UInt8(truncatingIfNeeded: mixed >> 56)
        }
        return out
    }
}
