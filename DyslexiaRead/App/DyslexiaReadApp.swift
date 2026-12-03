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
        }
    }
}
