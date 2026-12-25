#if DUO
import XCTest

/// Opens the iPhone Duo and takes a picture of each scene on the big inner screen, on its side and upright.
/// Needs Xcode 27.3 (XCUIHinge) and the flag DUO. Pictures go to /tmp/lagom-duo: the simulator shares the Mac's /tmp.
final class DuoShots: XCTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/lagom-duo")

    @MainActor
    func testOpenPhone() throws {
        continueAfterFailure = true
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge, "this device has no hinge")
        for (name, orientation) in [("side", UIDeviceOrientation.portrait), ("upright", .landscapeLeft)] {
            for scene in ["reading", "listening", "scroll", "gallery", "study", "library", "report"] {
                let app = XCUIApplication()
                app.launchArguments = ["-LagomShot", scene, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
                app.launch()
                hinge.angle = .pi
                XCUIDevice.shared.orientation = orientation
                Thread.sleep(forTimeInterval: 10)
                let picture = XCUIScreen.main.screenshot()
                try picture.pngRepresentation.write(to: folder.appendingPathComponent("\(name)-\(scene).png"))
                print("DUO \(name) \(scene) angle \(hinge.angle) \(picture.image.size)")
            }
        }
        // Half open, and closed again while the app runs: nothing may get lost.
        hinge.angle = .pi / 2
        Thread.sleep(forTimeInterval: 6)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("half.png"))
        hinge.angle = 0
        Thread.sleep(forTimeInterval: 6)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("closed-again.png"))
    }
}
#endif
