import XCTest
@testable import DRCore

final class ChromeLookTests: XCTestCase {
    func testGlassNeedsAllFourConditions() {
        for available in [true, false] { for wanted in [true, false] {
            for transparency in [true, false] { for contrast in [true, false] {
                let look = ChromeLook.resolve(available: available, wanted: wanted,
                                              reduceTransparency: transparency, increaseContrast: contrast)
                XCTAssertEqual(look == .glass, available && wanted && !transparency && !contrast)
            } }
        } }
    }

    func testOnlyASystemSettingCountsAsHeldFlat() {
        XCTAssertTrue(ChromeLook.solid(.reduceTransparency).isHeldFlatBySystem)
        XCTAssertTrue(ChromeLook.solid(.increaseContrast).isHeldFlatBySystem)
        XCTAssertFalse(ChromeLook.solid(.switchedOff).isHeldFlatBySystem)
        XCTAssertFalse(ChromeLook.solid(.notAvailable).isHeldFlatBySystem)
        XCTAssertFalse(ChromeLook.glass.isHeldFlatBySystem)
        // The person's own "off" wins: Settings must not blame the system for it.
        XCTAssertEqual(ChromeLook.resolve(available: true, wanted: false, reduceTransparency: true, increaseContrast: true),
                       .solid(.switchedOff))
    }
}
