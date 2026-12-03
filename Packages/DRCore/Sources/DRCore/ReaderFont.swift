import Foundation

/// A font the reader can use. Bundled fonts are all SIL OFL. `regular`/`bold` are PostScript names;
/// nil means "use the system font".
public struct ReaderFont: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let regular: String?
    public let bold: String?

    public init(id: String, name: String, regular: String?, bold: String?) {
        self.id = id; self.name = name; self.regular = regular; self.bold = bold
    }

    public static let atkinson = ReaderFont(
        id: "atkinson", name: "Atkinson Hyperlegible",
        regular: "AtkinsonHyperlegible-Regular", bold: "AtkinsonHyperlegible-Bold")
    public static let lexend = ReaderFont(
        id: "lexend", name: "Lexend", regular: "Lexend-Regular", bold: "Lexend-Bold")
    public static let literata = ReaderFont(
        id: "literata", name: "Literata", regular: "Literata-Regular", bold: "Literata-Bold")
    public static let system = ReaderFont(
        id: "system", name: "Device default", regular: nil, bold: nil)

    /// In display order.
    public static let all: [ReaderFont] = [atkinson, lexend, literata, system]

    /// Unknown ids fall back to Atkinson Hyperlegible.
    public static func byId(_ id: String) -> ReaderFont {
        all.first { $0.id == id } ?? atkinson
    }
}
