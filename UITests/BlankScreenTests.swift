import XCTest

/// Regression test for the "whole screen turns the page colour" bug: once a text field had been used, changing the page
/// colour painted a hidden system window that sits above the app, covering everything.
final class BlankScreenTests: XCTestCase {
    private let app = XCUIApplication()

    func testChangingPageColourAfterTypingKeepsTheScreen() throws {
        app.launchArguments = ["-LagomShot", "paste", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 15), "paste screen did not open")
        editor.tap()                     // brings up the keyboard and the system's text windows
        Thread.sleep(forTimeInterval: 2)
        tap("Cancel")
        tap("Settings")
        let comfort = app.descendants(matching: .any)["settings.comfort"].firstMatch
        XCTAssertTrue(comfort.waitForExistence(timeout: 10), "Comfort row not found")
        comfort.tap()

        let peach = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Peach")).firstMatch
        XCTAssertTrue(peach.waitForExistence(timeout: 10), "Peach row not found")
        for _ in 0..<6 where !peach.isHittable { app.swipeUp() }
        peach.tap()
        Thread.sleep(forTimeInterval: 2)

        let shot = XCUIScreen.main.screenshot()
        try shot.pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/lagom_after_theme.png"))
        XCTAssertGreaterThan(distinctColours(shot.image), 4, "the screen is one flat colour: the app is covered")
    }

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no button \(label)")
        button.tap()
    }

    /// Distinct colours in the middle of the screen (the status bar and home indicator are cut off).
    private func distinctColours(_ image: UIImage) -> Int {
        guard let cg = image.cgImage,
              let crop = cg.cropping(to: CGRect(x: 0, y: cg.height / 8, width: cg.width, height: cg.height * 3 / 4))
        else { return 0 }
        let w = 60, h = 120
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var seen = Set<Int>()
        for i in stride(from: 0, to: pixels.count, by: 4) {
            seen.insert(Int(pixels[i] >> 4) << 8 | Int(pixels[i + 1] >> 4) << 4 | Int(pixels[i + 2] >> 4))
        }
        return seen.count
    }
}
