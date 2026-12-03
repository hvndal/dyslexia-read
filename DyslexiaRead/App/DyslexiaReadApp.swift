import SwiftUI
import UIKit

@main
@MainActor
struct DyslexiaReadApp: App {
    @State private var model = AppModel()
    @State private var library = LibraryModel()

    init() {
        // Zero motion app-wide. RootView also clears SwiftUI animations on every transaction.
        UIView.setAnimationsEnabled(false)
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model, library: library)
                .onOpenURL { url in openFromSystem(url) }
        }
    }

    /// A file handed over by the system: another app's "Open in", the share sheet, or Files. It is copied
    /// into the library the same way as a picked file, then opened. During first-run setup it is only
    /// added, so the setup screens are not skipped.
    private func openFromSystem(_ url: URL) {
        guard url.isFileURL else { return }
        let model = self.model
        let setupPending = model.route == .onboarding
        library.importFile(at: url) { result in
            guard !setupPending else { return }
            switch result {
            case .success(let doc): model.go(.reader(doc.id))
            case .failure: model.go(.library)
            }
        }
    }
}
