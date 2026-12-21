import StoreKitTest
import XCTest

/// Free person taps a Plus feature, sees the offer where they are, buys, and the feature is on. Uses Apple's local
/// StoreKit testing with `Lagom.storekit`, so no real money or account is involved.
final class PlusFlowTests: XCTestCase {
    private let app = XCUIApplication()

    func testTapFeatureBuyAndItTurnsOn() throws {
        continueAfterFailure = false
        let session = try SKTestSession(configurationFileNamed: "Lagom")
        session.disableDialogs = true
        session.clearTransactions()

        app.launchArguments = ["-LagomShot", "settings", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let more = app.buttons["More settings"]
        for _ in 0..<12 where !more.isHittable { app.swipeUp() }
        more.tap()
        for _ in 0..<12 where !oneWord.isHittable { app.swipeUp() }
        try snapshot("labs")
        oneWord.tap()

        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "no offer after tapping a Plus feature")
        try snapshot("prompt")
        notNow.tap()
        XCTAssertFalse(notNow.exists, "offer did not close")

        oneWord.tap()
        let unlock = button(startingWith: "Unlock for")
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: unlock)
        wait(for: [ready], timeout: 15)
        unlock.tap()

        let on = expectation(for: NSPredicate(format: "value IN %@", ["On", "1"]), evaluatedWith: oneWord)
        let result = XCTWaiter().wait(for: [on], timeout: 25)
        try snapshot("after_unlock")
        XCTAssertEqual(result, .completed, "buying did not switch the feature on")
        XCTAssertFalse(app.buttons["Not now"].exists, "offer still up after buying")
    }

    /// A Labs switch (Plus). Found by name, whatever its type.
    private var oneWord: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "One word at a time")).firstMatch
    }

    private func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", label)).firstMatch
    }

    private func snapshot(_ name: String) throws {
        Thread.sleep(forTimeInterval: 1)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/lagom_\(name).png"))
    }
}
