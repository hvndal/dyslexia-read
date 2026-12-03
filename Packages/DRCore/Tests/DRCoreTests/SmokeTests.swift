import XCTest
@testable import DRCore

final class SmokeTests: XCTestCase {
    func testVersion() { XCTAssertEqual(DRCoreInfo.version, "0.1.0") }
}
