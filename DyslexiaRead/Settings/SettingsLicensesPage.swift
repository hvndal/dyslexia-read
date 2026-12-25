import SwiftUI
import DRCore

/// The fonts that come with the app, with every license text in full. A tap opens a text where it stands.
@MainActor
struct SettingsLicensesPage: View {
    @Environment(\.drTheme) private var theme

    @State private var open: String?

    /// The files of Resources/Fonts, by the font they belong to. Names are proper names and stay as they are.
    private static let files: [(font: String, file: String)] = [
        ("Atkinson Hyperlegible", "OFL-AtkinsonHyperlegible"),
        ("Inclusive Sans", "OFL-InclusiveSans"),
        ("Luciole", "CC-BY-4.0-Luciole"),
        ("Lexend", "OFL-Lexend"),
        ("Literata", "OFL-Literata"),
        ("Aleo", "OFL-Aleo"),
        ("OpenDyslexic", "OFL-OpenDyslexic"),
        ("Comic Relief", "OFL-ComicRelief"),
        ("Courier Prime", "OFL-CourierPrime"),
    ]

    var body: some View {
        SettingsScaffold { _, _ in
            ScreenNote(Text("These fonts come with the app. Their makers share them under the licenses below. The other fonts in the list are part of your device."))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Self.files, id: \.file) { entry in
                    let isOpen = open == entry.file
                    Button {
                        open = isOpen ? nil : entry.file
                    } label: {
                        VStack(spacing: 0) {
                            RowStack {
                                RowWords(title: Text(verbatim: entry.font))
                                Text(isOpen ? LocalizedStringKey("Hide") : LocalizedStringKey("Show"))
                                    .font(ChromeFont.label(.subheadline, bold: true))
                                    .foregroundStyle(theme.textColor)
                            }
                            .padding(.vertical, 12)
                            .frame(minHeight: 56)
                            HairlineRule(theme: theme)
                        }
                    }
                    .buttonStyle(PressTintStyle(radius: 8))
                    if isOpen {
                        Text(verbatim: Self.text(entry.file))
                            .font(ChromeFont.label(.footnote))
                            .foregroundStyle(theme.textColor)
                            .environment(\.layoutDirection, .leftToRight)
                            .padding(.vertical, 12)
                    }
                }
            }
            SmallPrint(Text("Text in Japanese, Chinese and Thai is split into words with BudouX by Google (Apache License 2.0)."))
        }
    }

    private static func text(_ file: String) -> String {
        guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }
}
