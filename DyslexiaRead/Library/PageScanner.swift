import SwiftUI
import UIKit
import Observation
import PhotosUI
import ImageIO
import Vision
import VisionKit
import DRCore

// "Scan a page": photos from the camera or the photo library, turned into words on this device. The photos are only
// held while they are read and are never written anywhere.

/// One scan, from the tap to the words. Each screen that offers scanning has its own.
@MainActor
@Observable
final class PageScan {
    struct Progress: Equatable {
        var page: Int
        var total: Int
    }

    var showsCamera = false
    var showsPhotos = false
    var picked: [PhotosPickerItem] = []
    private(set) var reading: Progress?
    @ObservationIgnored private var task: Task<Void, Never>?

    static var hasCamera: Bool { VNDocumentCameraViewController.isSupported }

    /// The camera where there is one, the photo library otherwise.
    func start() {
        if Self.hasCamera { takePhoto() } else { choosePhoto() }
    }

    func takePhoto() {
        showsCamera = true
    }

    func choosePhoto() {
        showsPhotos = true
    }

    func cancel() {
        task?.cancel()
        task = nil
        reading = nil
    }

    func cameraFinished(_ scan: VNDocumentCameraScan?) {
        showsCamera = false
        guard let scan, scan.pageCount > 0 else { return }
        read(count: scan.pageCount) { scan.imageOfPage(at: $0) }
    }

    func photosChanged(finished: @escaping @MainActor ([String]) -> Void) {
        let items = picked
        guard !items.isEmpty else { return }
        picked = []
        self.finished = finished
        read(count: items.count) { index in
            guard let data = try? await items[index].loadTransferable(type: Data.self) else { return nil }
            return UIImage(data: data)
        }
    }

    /// What to do with the words of the pages, set by the screen.
    @ObservationIgnored var finished: (@MainActor ([String]) -> Void)?

    private func read(count: Int, image: @escaping @MainActor (Int) async -> UIImage?) {
        cancel()
        reading = Progress(page: 1, total: count)
        task = Task { [weak self] in
            var pages: [String] = []
            for index in 0..<count {
                guard let self, !Task.isCancelled else { return }
                self.reading = Progress(page: index + 1, total: count)
                self.announce(index + 1, of: count)
                guard let photo = await image(index), let cgImage = photo.cgImage else { continue }
                let orientation = Self.orientation(photo.imageOrientation)
                let landscape = photo.size.width > photo.size.height
                let text = await Task.detached(priority: .userInitiated) {
                    ScanLayout.text(Self.lines(in: cgImage, orientation: orientation), landscape: landscape)
                }.value
                if !text.isEmpty { pages.append(text) }
            }
            guard let self, !Task.isCancelled else { return }
            self.reading = nil
            self.task = nil
            self.finished?(pages)
        }
    }

    private func announce(_ page: Int, of total: Int) {
        UIAccessibility.post(notification: .announcement, argument: LibraryWords.readingPage(page, of: total))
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

/// "Reading page 2 of 5" with "Cancel".
struct PageScanStatus: View {
    let scan: PageScan
    @Environment(\.drTheme) private var theme

    var body: some View {
        if let reading = scan.reading {
            AreaCard(area: .study, spacing: 8) {
                Text(verbatim: LibraryWords.readingPage(reading.page, of: reading.total))
                    .font(ChromeFont.label(.subheadline, bold: true))
                    .foregroundStyle(theme.textColor)
                ProgressBar(fraction: Double(reading.page - 1) / Double(max(1, reading.total)))
                SmallPrint(Text("The photos are read on your phone and are not kept."))
                AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { scan.cancel() }
            }
        }
    }
}

extension View {
    /// The system's camera and photo picker for `scan`. `finished` gets the words of each page that had some.
    func pageScanner(_ scan: PageScan, finished: @escaping @MainActor ([String]) -> Void) -> some View {
        modifier(PageScannerModifier(scan: scan, finished: finished))
    }
}

private struct PageScannerModifier: ViewModifier {
    @Bindable var scan: PageScan
    let finished: @MainActor ([String]) -> Void

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $scan.showsCamera) {
                DocumentCamera { result in
                    scan.finished = finished
                    scan.cameraFinished(result)
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $scan.showsPhotos, selection: $scan.picked, matching: .images)
            .onChange(of: scan.picked) { _, _ in scan.photosChanged(finished: finished) }
    }
}

/// The system's page camera. It finds the edges of a page and straightens it.
private struct DocumentCamera: UIViewControllerRepresentable {
    /// nil: closed without a scan.
    let done: @MainActor (VNDocumentCameraScan?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let done: @MainActor (VNDocumentCameraScan?) -> Void

        init(done: @escaping @MainActor (VNDocumentCameraScan?) -> Void) {
            self.done = done
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done(scan)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            done(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            done(nil)
        }
    }
}
