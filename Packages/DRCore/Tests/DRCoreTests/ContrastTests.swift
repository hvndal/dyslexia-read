import XCTest
@testable import DRCore

final class ContrastTests: XCTestCase {
    func testLuminanceExtremes() {
        XCTAssertEqual(Contrast.luminance(0xFFFFFF), 1.0, accuracy: 1e-9)
        XCTAssertEqual(Contrast.luminance(0x000000), 0.0, accuracy: 1e-9)
    }

    func testBlackOnWhiteIs21() {
        XCTAssertEqual(Contrast.ratio(0xFFFFFF, 0x000000), 21.0, accuracy: 1e-6)
    }

    func testRatioIsSymmetricAndIdentityIsOne() {
        XCTAssertEqual(Contrast.ratio(0x1F1F1F, 0xF3EDE2), Contrast.ratio(0xF3EDE2, 0x1F1F1F), accuracy: 1e-12)
        XCTAssertEqual(Contrast.ratio(0x336699, 0x336699), 1.0, accuracy: 1e-12)
    }

    func testKnownWCAGValue() {
        // #777777 on white is the classic "just fails AA" grey: 4.48:1.
        XCTAssertEqual(Contrast.ratio(0x777777, 0xFFFFFF), 4.48, accuracy: 0.01)
    }

    func testMixEndpoints() {
        XCTAssertEqual(Contrast.mix(0xFF0000, 0x0000FF, alpha: 0), 0x0000FF)
        XCTAssertEqual(Contrast.mix(0xFF0000, 0x0000FF, alpha: 1), 0xFF0000)
    }

    func testMixHalfwayAndRounding() {
        XCTAssertEqual(Contrast.mix(0xFFFFFF, 0x000000, alpha: 0.5), 0x808080)   // 127.5 rounds up
        XCTAssertEqual(Contrast.mix(0x102030, 0x102030, alpha: 0.37), 0x102030)
    }

    func testMixClampsAlphaAndHandlesNaN() {
        XCTAssertEqual(Contrast.mix(0xAA0000, 0x0000BB, alpha: -3), 0x0000BB)
        XCTAssertEqual(Contrast.mix(0xAA0000, 0x0000BB, alpha: 9), 0xAA0000)
        XCTAssertEqual(Contrast.mix(0xAA0000, 0x0000BB, alpha: .nan), 0xAA0000)
    }

    func testRGBRoundTripAndMasking() {
        let c = Contrast.rgb(0x12AB9F)
        XCTAssertEqual(c.r, 0x12)
        XCTAssertEqual(c.g, 0xAB)
        XCTAssertEqual(c.b, 0x9F)
        XCTAssertEqual(Contrast.hex(r: c.r, g: c.g, b: c.b), 0x12AB9F)
        XCTAssertEqual(Contrast.hex(r: 300, g: -4, b: 5), 0xFF0005)
        XCTAssertEqual(Contrast.rgb(0xAB12_3456).r, 0x12)   // bits above 24 are ignored
    }

    func testLuminanceIsMonotonicInGrey() {
        var last = -1.0
        for v in stride(from: 0, through: 255, by: 5) {
            let hex = Contrast.hex(r: v, g: v, b: v)
            let l = Contrast.luminance(hex)
            XCTAssertGreaterThan(l, last)
            last = l
        }
    }
}
