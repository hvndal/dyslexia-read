import XCTest
@testable import DRCore

final class EntitlementR5Tests: XCTestCase {
    func testScanAndSoundsArePlusAndTheRestOfTheRedesignIsFree() {
        for f in [LagomFeature.scan, .sounds] {
            XCTAssertTrue(f.requiresPlus, f.rawValue)
            XCTAssertFalse(Entitlement.isAllowed(f, isPlus: false))
            XCTAssertTrue(Entitlement.isAllowed(f, isPlus: true))
        }
        for f in [LagomFeature.study, .scrolling, .freeBooks, .search, .compare] {
            XCTAssertFalse(f.requiresPlus, f.rawValue)
            XCTAssertTrue(Entitlement.isAllowed(f, isPlus: false))
        }
    }

    /// Nothing that was free in 1.1 may ever need Plus.
    func testWhatWasFreeStaysFree() {
        for raw in ["reader", "rulers", "pageColors", "spacing", "pasteAndTextImport", "readAloud", "hearWord", "lookUp", "recap",
                    "comfortFilter", "fontTest", "restReminder"] {
            XCTAssertEqual(LagomFeature(rawValue: raw)?.requiresPlus, false, raw)
        }
    }
}
