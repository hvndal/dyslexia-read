import Foundation
import DRCore

#if DEBUG
/// Screenshot mode for the CI screenshot job (tools/screenshots). Only compiled into Debug builds, so it can never
/// ship. Launch with `-LagomShot <scene>`; the app then opens that screen with fixed settings. Scenes:
/// reading, comfort, dark, library, settings, plus.
@MainActor
enum ShotMode {
    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-LagomShot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func apply(_ model: AppModel, _ library: LibraryModel) {
        guard let scene else { return }
        var s = model.settings
        s.onboarded = true
        s.comfortOn = false
        s.themeId = "creamWhite"
        switch scene {
        case "comfort": s.comfortOn = true
        case "dark": s.themeId = "softDark"
        case "word": s.themeId = "oat"
        default: break
        }
        model.settings = s
        switch scene {
        case "library": model.go(.library)
        case "settings": model.go(.settings)
        case "paste": model.go(.paste)
        case "plus": model.go(.plus)
        default:
            if let doc = library.documents.first { model.open(doc.id) } else { model.go(.library) }
        }
    }
}
#endif
