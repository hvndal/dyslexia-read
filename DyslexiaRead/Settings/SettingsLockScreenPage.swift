import SwiftUI
import DRCore

/// What listening from the Lock Screen gives. There is nothing to switch: with Lagom Plus it simply works.
@MainActor
struct SettingsLockScreenPage: View {
    @Environment(AppModel.self) private var model
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        SettingsScaffold { _, _ in
            ScreenNote(Text("Listening goes on when the screen is locked or you use another app."))
            VStack(alignment: .leading, spacing: 0) {
                RuledRow(title: Text("The title"), detail: Text("The name of the text and how far you are")) {
                    EmptyView()
                }
                // The system shows either the page buttons or the 30 second ones, so the words name neither.
                RuledRow(title: Text("Buttons"), detail: Text("Play, pause, and go back or forward")) {
                    EmptyView()
                }
                RuledRow(title: Text("Headphones"), detail: Text("Their buttons work too, and so do the car's")) {
                    EmptyView()
                }
            }
            .settingsAnchor(.lockScreen)
            if purchases.isPlus {
                ScreenNote(Text("It is on. There is nothing to set."))
            } else {
                PlusTag()
                SmallPrint(Text("Without Lagom Plus the voice pauses when you leave the app, and keeps your place."))
                AreaButton(Text("See Lagom Plus"), symbol: "star") {
                    model.showPlus(.lockScreenListening) {}
                }
            }
        }
    }
}
