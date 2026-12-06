import XCTest

/// Drives the real app for the App Store preview video. `tools/screenshots/record.sh` records the simulator while this
/// runs and trims the video to the times written to /tmp/lagom_tour.txt (the simulator shares the Mac's /tmp).
/// A button that cannot be found is skipped, so one renamed label does not lose the whole recording.
final class PreviewTour: XCTestCase {
    private let app = XCUIApplication()

    func testTour() throws {
        app.launchArguments = ["-LagomShot", "reading", "-LagomPlus", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        tap("Got it", wait: 5)
        pause(1)
        let start = Date().timeIntervalSince1970

        pause(2)                                        // the reading page
        for _ in 0..<3 { tap("Next line"); pause(0.8) } // the reading bar moves one line at a time
        tap("Next page"); pause(2)                           // instant page turn
        tap("Comfort filter"); pause(3)                        // Comfort filter on
        tap("Comfort filter"); pause(1.5)                      // and off
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.28)).press(forDuration: 0.8)
        pause(3)                                        // hear and see one word
        tap("Close the word card"); pause(0.5)
        tap("Read aloud"); pause(5)                         // read aloud with the word highlighted
        tap("Settings"); pause(3)

        let end = Date().timeIntervalSince1970
        try "\(start) \(end)".write(toFile: "/tmp/lagom_tour.txt", atomically: true, encoding: .utf8)
    }

    private func tap(_ label: String, wait: TimeInterval = 2) {
        let named = NSPredicate(format: "label BEGINSWITH[c] %@", label)
        var button = app.buttons.matching(named).firstMatch
        if !button.exists, app.switches.matching(named).firstMatch.exists { button = app.switches.matching(named).firstMatch }
        if button.waitForExistence(timeout: wait), button.isHittable {
            button.tap()
        } else {
            print("PreviewTour: no button '\(label)'")
        }
    }

    private func pause(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }
}
