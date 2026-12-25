import SwiftUI
import UIKit

@main
@MainActor
struct DyslexiaReadApp: App {
    @State private var model = AppModel()
    @State private var library = LibraryModel()
    @State private var study = StudyModel()

    init() {
        // Zero motion app-wide. RootView also clears SwiftUI animations on every transaction.
        UIView.setAnimationsEnabled(false)
        // Lagom Plus: listen for App Store transactions from launch and confirm the cached unlock.
        PurchaseManager.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model, library: library, study: study)
                .onOpenURL { url in openFromSystem(url) }
                #if DEBUG
                .task { ShotMode.apply(model, library, study) }
                #endif
        }
    }

    /// A file handed over by the system: another app's "Open in", the share sheet, or Files. It is read into the library the
    /// same way as a picked file, then opened. During first-run setup it is only added, so the setup screens are not skipped.
    private func openFromSystem(_ url: URL) {
        guard url.isFileURL else { return }
        library.importFile(at: url) { [model, library] result in
            FileOpener.finish(result, model: model, library: library, opens: model.route != .onboarding)
        }
    }
}

/// What happens after a file was read, the same from every place that opens files.
@MainActor
enum FileOpener {
    static func finish(_ result: Result<Document, ImportFailure>, model: AppModel, library: LibraryModel, opens: Bool = true) {
        switch result {
        case .success(let doc):
            if opens { show(doc, model: model, library: library) }
        case .failure(.needsPlus):
            // The file has been read and waits. Buying opens it at once; "Not now" forgets it and changes nothing else.
            // During the welcome it waits. `OnboardingView` offers it when the welcome is left.
            guard opens else { return }
            model.offerPlus(.books, then: {
                if let doc = library.addReadyFile() { show(doc, model: model, library: library) }
            }, declined: {
                library.dropReadyFile()
            })
        case .failure:
            // The reason is shown where a text would have appeared.
            if opens { model.openTab(.library) }
        }
    }

    /// "Ready to read" first when pages were left out, otherwise straight to the page.
    static func show(_ doc: Document, model: AppModel, library: LibraryModel) {
        if library.hasReport(doc.id) {
            model.go(.importReport(doc.id))
        } else {
            model.open(doc.id)
        }
    }
}
