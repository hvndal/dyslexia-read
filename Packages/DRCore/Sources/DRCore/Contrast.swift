import Foundation

/// WCAG 2.x colour maths on `0xRRGGBB` values. Pure functions so every theme can be unit tested.
public enum Contrast {
    /// Red, green and blue (0...255) of a `0xRRGGBB` value. Bits above 24 are ignored.
    public static func rgb(_ hex: UInt32) -> (r: Int, g: Int, b: Int) {
        (Int((hex >> 16) & 0xFF), Int((hex >> 8) & 0xFF), Int(hex & 0xFF))
    }

    /// `0xRRGGBB` from channels. Each channel is clamped to 0...255.
    public static func hex(r: Int, g: Int, b: Int) -> UInt32 {
        func c(_ v: Int) -> UInt32 { UInt32(min(255, max(0, v))) }
        return (c(r) << 16) | (c(g) << 8) | c(b)
    }

    /// WCAG relative luminance, 0 (black) ... 1 (white).
    public static func luminance(_ hex: UInt32) -> Double {
        let (r, g, b) = rgb(hex)
        func lin(_ v: Int) -> Double {
            let c = Double(v) / 255.0
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// WCAG contrast ratio, 1 ... 21. Symmetric in its arguments.
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        let hi = max(la, lb), lo = min(la, lb)
        return (hi + 0.05) / (lo + 0.05)
    }

    /// `fg` painted over `bg` at `alpha` opacity (alpha is clamped to 0...1), rounded to 8 bit channels.
    public static func mix(_ fg: UInt32, _ bg: UInt32, alpha: Double) -> UInt32 {
        let a = alpha.isFinite ? min(1, max(0, alpha)) : 1
        let f = rgb(fg), b = rgb(bg)
        func blend(_ x: Int, _ y: Int) -> Int { Int((Double(x) * a + Double(y) * (1 - a)).rounded()) }
        return hex(r: blend(f.r, b.r), g: blend(f.g, b.g), b: blend(f.b, b.b))
    }
}
