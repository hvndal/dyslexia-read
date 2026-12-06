import StoreKitTest
import XCTest

/// Free person taps a Plus feature, sees the offer where they are, buys, and the feature is on. Uses Apple's local
/// StoreKit testing with `Lagom.storekit`, so no real money or account is involved.
final class PlusFlowTests: XCTestCase {
    private let app = XCUIApplication()

    func testTapFeatureBuyAndItTurnsOn() throws {
        let session = try SKTestSession(configurationFileNamed: "Lagom")
        session.disableDialogs = true
        session.clearTransactions()

        app.launchArguments = ["-LagomShot", "reading", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let comfort = button(startingWith: "Comfort")
        XCTAssertTrue(comfort.waitForExistence(timeout: 20), "reader did not open")
        comfort.tap()

        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "no offer after tapping a Plus feature")
        try snapshot("prompt")
        notNow.tap()
        XCTAssertFalse(notNow.exists, "offer did not close")
        XCTAssertTrue(button(startingWith: "Listen").exists, "Not now should leave you in the reader")

        button(startingWith: "Comfort").tap()
        let unlock = button(startingWith: "Unlock")
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: unlock)
        wait(for: [ready], timeout: 15)
        unlock.tap()

        XCTAssertTrue(button(startingWith: "Comfort on").waitForExistence(timeout: 20),
                      "buying did not switch the feature on")
        XCTAssertFalse(app.buttons["Not now"].exists, "offer still up after buying")
        try snapshot("unlocked")
    }

    private func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", label)).firstMatch
    }

    private func snapshot(_ name: String) throws {
        Thread.sleep(forTimeInterval: 1)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/lagom_\(name).png"))
    }
}
