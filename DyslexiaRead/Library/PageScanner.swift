import SwiftUI
import UIKit
import Observation
import AVFoundation
import PhotosUI
import ImageIO
import Vision
import VisionKit
import DRCore

// "Scan a page": photos from the camera or the photo library, turned into words on this device. The photos are only
// held while they are read and are never written anywhere.

/// One scan, from the tap to the words. It belongs to the app and not to a screen: the reading goes on when the screen is
/// left, and what was tapped is still known after Lagom Plus was bought on a screen of its own.
@MainActor
@Observable
final class PageScan {
    static let shared = PageScan()

    struct Progress: Equatable {
        var page: Int
        var total: Int
    }

    /// The words of each page that had some, and how many photos could not be opened at all.
    struct Outcome {
        var pages: [String] = []
        var unopened = 0
    }

    /// "Take a photo" and "Choose a photo" are on show.
    private(set) var isChoosing = false
    var showsCamera = false
    var showsPhotos = false
    var picked: [PhotosPickerItem] = []
    private(set) var reading: Progress?
    /// Why the camera did not open.
    private(set) var problem: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    static var hasCamera: Bool { VNDocumentCameraViewController.isSupported }

    /// "Scan a page": camera or photo, and a second tap closes the choice. Without a camera there is nothing to choose.
    func choose() {
        if Self.hasCamera { isChoosing.toggle() } else { choosePhoto() }
    }

    /// The camera where there is one, the photo library otherwise.
    func start() {
        if Self.hasCamera { takePhoto() } else { choosePhoto() }
    }

    func takePhoto() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            // The camera page would open black and say nothing.
            cameraFailed()
        default:
            problem = nil
            showsCamera = true
        }
    }

    func choosePhoto() {
        problem = nil
        showsPhotos = true
    }

    func cameraFailed() {
        let words = String(localized: "The camera could not start. Allow it in the Settings app of this device, or choose a photo instead.")
        problem = words
        LibraryVoice.say(words)
    }

    func dismissProblem() {
        problem = nil
    }

    /// The screen was left: nothing of it may still be open when it comes back.
    func close() {
        isChoosing = false
        showsCamera = false
        showsPhotos = false
    }

    func cancel() {
        task?.cancel()
        task = nil
        reading = nil
    }

    func read(_ scan: VNDocumentCameraScan, then finished: @escaping @MainActor (Outcome) -> Void) {
        read(count: scan.pageCount, image: { scan.imageOfPage(at: $0) }, then: finished)
    }

    func readPicked(then finished: @escaping @MainActor (Outcome) -> Void) {
        let items = picked
        guard !items.isEmpty else { return }
        picked = []
        read(count: items.count, image: { index in
            guard let data = try? await items[index].loadTransferable(type: Data.self) else { return nil }
            return UIImage(data: data)
        }, then: finished)
    }

    private func read(count: Int, image: @escaping @MainActor (Int) async -> UIImage?,
                      then finished: @escaping @MainActor (Outcome) -> Void) {
        guard count > 0 else { return }
        cancel()
        isChoosing = false
        reading = Progress(page: 1, total: count)
        task = Task { [weak self] in
            var outcome = Outcome()
            for index in 0..<count {
                guard let self, !Task.isCancelled else { return }
                self.reading = Progress(page: index + 1, total: count)
                LibraryVoice.say(LibraryWords.readingPage(index + 1, of: count))
                guard let photo = await image(index), let cgImage = photo.cgImage else {
                    outcome.unopened += 1
                    continue
                }
                let orientation = Self.orientation(photo.imageOrientation)
                let landscape = photo.size.width > photo.size.height
                outcome.pages += await Task.detached(priority: .userInitiated) {
                    ScanLayout.pages(Self.lines(in: cgImage, orientation: orientation), landscape: landscape)
                }.value
            }
            guard let self, !Task.isCancelled else { return }
            self.reading = nil
            self.task = nil
            finished(outcome)
        }
    }

    /// Accurate recognition, the language found by itself.
    private nonisolated static func lines(in image: CGImage, orientation: CGImagePropertyOrientation) -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
        guard (try? handler.perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { found in
            found.topCandidates(1).first.map { RecognizedLine(text: $0.string, box: found.boundingBox) }
        }
    }

    private nonisolated static func orientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

/// "Reading page 2 of 5" with "Cancel", or why the camera did not open.
struct PageScanStatus: View {
    private let scan = PageScan.shared
    @Environment(\.drTheme) private var theme

    var body: some View {
        Group {
            if let problem = scan.problem {
                AreaCard(area: .study, spacing: 8) {
                    ProblemWords(message: problem, onTint: true)
                    WrapRow(spacing: 8, lineSpacing: 8) {
                        AreaButton(Text("Choose a photo"), symbol: "photo", fillsWidth: false, compact: true) { scan.choosePhoto() }
                        AreaButton(Text("Dismiss"), kind: .line, fillsWidth: false, compact: true) { scan.dismissProblem() }
                            .accessibilityLabel(Text("Dismiss message"))
                    }
                }
            }
            if let reading = scan.reading {
                AreaCard(area: .study, spacing: 8) {
                    Text(verbatim: LibraryWords.readingPage(reading.page, of: reading.total))
                        .font(ChromeFont.label(.subheadline, bold: true))
                        .foregroundStyle(theme.textColor)
                    ProgressBar(fraction: Double(reading.page - 1) / Double(max(1, reading.total)))
                    CardPrint(Text("The photos are read on this device and are not kept."))
                    AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { scan.cancel() }
                }
            }
        }
        .environment(\.drArea, .study)
    }
}

extension View {
    /// The system's camera and photo picker, for a screen that offers scanning. `route` is that screen.
    func pageScanner(on route: AppModel.Route) -> some View {
        modifier(PageScannerModifier(route: route))
    }
}

private struct PageScannerModifier: ViewModifier {
    let route: AppModel.Route

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library

    func body(content: Content) -> some View {
        @Bindable var scan = PageScan.shared
        content
            .fullScreenCover(isPresented: $scan.showsCamera) {
                DocumentCamera { result in
                    scan.showsCamera = false
                    switch result {
                    case .pages(let pages): scan.read(pages, then: add)
                    case .closed: break
                    case .failed: scan.cameraFailed()
                    }
                }
                .ignoresSafeArea()
            }
            // In the order they are tapped, because that is the order of the pages.
            .photosPicker(isPresented: $scan.showsPhotos, selection: $scan.picked, selectionBehavior: .ordered, matching: .images)
            .onChange(of: scan.picked) { _, _ in scan.readPicked(then: add) }
            // Something else opened over this screen. The camera must not come back by itself with it.
            .onDisappear { if model.route != route { scan.close() } }
    }

    private var add: @MainActor (PageScan.Outcome) -> Void {
        { [model, library] outcome in
            library.clearMessages()
            if outcome.pages.isEmpty && outcome.unopened > 0 {
                library.errorMessage = String(localized: "Could not open that file. Try another one.")
                return
            }
            // Without any words this says so.
            guard let document = library.addScan(outcome.pages, title: "") else { return }
            if outcome.unopened > 0 {
                library.errorMessage = String(localized: "Not every photo could be opened. The other pages are in your library.")
            } else if model.route == .addText || model.route == .library {
                FileOpener.show(document, model: model, library: library)
            } else {
                // Somebody who went elsewhere while the pages were read is not pulled away.
                library.infoMessage = String(localized: "Added \u{201C}\(document.title)\u{201D}.")
            }
        }
    }
}

/// The system's page camera. It finds the edges of a page and straightens it.
private struct DocumentCamera: UIViewControllerRepresentable {
    enum Result {
        case pages(VNDocumentCameraScan)
        case closed
        case failed
    }

    let done: @MainActor (Result) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let done: @MainActor (Result) -> Void

        init(done: @escaping @MainActor (Result) -> Void) {
            self.done = done
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done(.pages(scan))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            done(.closed)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            done(.failed)
        }
    }
}
