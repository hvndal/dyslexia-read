import SwiftUI
import DRCore

/// Every reading font, grouped by the look of its letters and drawn in itself.
@MainActor
struct SettingsFontsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let chosen = model.settings.fontId
        SettingsScaffold(preview: true) { _, _ in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ReaderFace.sections(language: AppLanguage.code, current: chosen), id: \.group) { section in
                    SettingsGroupTitle(title: name(section.group), small: true)
                        .padding(.bottom, 4)
                    ForEach(section.fonts) { face in
                        ChoiceRow(title: Text(face.localizedName), detail: line(face.id),
                                  titleFont: ReaderFace.scaled(face, size: 20, relativeTo: .title3),
                                  selected: chosen == face.id) {
                            model.settings.fontId = face.id
                        }
                    }
                }
            }
            .settingsAnchor(.fontList)

            SmallPrint(Text("No font has been shown to fix dyslexia. Choose the one that feels easiest. You can change it at any time."))

            AreaLink(title: Text("Not sure?"), detail: Text("Compare two at a time"), symbol: "eyeglasses",
                     area: .tryout) {
                model.go(.compare(.letters))
            }
            .settingsAnchor(.compareFonts)

            LinkRow(title: Text("Find my fastest font"),
                    detail: Text("Read a few short passages in different fonts and see which one is quickest for you.")) {
                model.go(.calibration)
            }
            .settingsAnchor(.fastestFont)
        }
    }

    private func name(_ group: FontGroup) -> Text {
        switch group {
        case .plain: return Text("Plain")
        case .wide: return Text("Wide and open")
        case .bookish: return Text("Bookish")
        case .heavyBottom: return Text("Heavy bottom")
        case .friendly: return Text("Friendly")
        case .typewriter: return Text("Typewriter")
        }
    }

    /// What a person can see in the letters. No claim about reading.
    private func line(_ id: String) -> Text? {
        switch id {
        case "atkinson": return Text("Letters that are hard to mix up")
        case "inclusivesans": return Text("I, l and 1 look different")
        case "luciole": return Text("Dark, open letters, drawn for low vision")
        case "system": return Text("The font your device uses")
        case "lexend": return Text("Wide and even")
        case "verdana": return Text("Wide letters made for screens")
        case "literata": return Text("A calm book font")
        case "newyork": return Text("Apple's book font")
        case "georgia": return Text("A book font made for screens")
        case "aleo": return Text("Book letters with thick, even strokes")
        case "opendyslexic": return Text("Heavy bottoms and wide gaps. Some people like it.")
        case "rounded": return Text("Soft, round letter ends")
        case "comicrelief": return Text("Like neat handwriting")
        case "courierprime": return Text("All letters have the same width")
        default: return nil
        }
    }
}
