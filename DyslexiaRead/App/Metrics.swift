import SwiftUI
import DRCore

/// Layout constants for the "Nordic reader" look (docs/CONTRACT-R2.md section 4).
/// An 8 pt grid, generous margins, hairlines instead of boxes.
enum AppMetrics {
    /// Base unit. Spacing is a multiple of this.
    static let grid: CGFloat = 8
    /// Vertical rhythm between sections.
    static let sectionGap: CGFloat = 32
    /// Side margin on iPhone (compact width).
    static let marginPhone: CGFloat = 24
    /// Side margin on iPad (regular width).
    static let marginPad: CGFloat = 56
    /// Widest the reading column gets before it is centred.
    static let readingColumn: CGFloat = 640
    /// Thin rule between list rows.
    static let hairline: CGFloat = 0.5
    /// Outline of a control or field.
    static let outline: CGFloat = 1
    /// The one quiet panel: surface fill, this radius.
    static let panelRadius: CGFloat = 10
    /// Corner radius of buttons.
    static let controlRadius: CGFloat = 10
    /// Smallest touch target.
    static let minTarget: CGFloat = 44
    /// Height of the progress tick under a library title.
    static let progressTick: CGFloat = 2
}

/// Side margins (24 pt iPhone, 56 pt iPad) and a centred reading column. Content stays left aligned.
struct ScreenMargins: ViewModifier {
    let maxWidth: CGFloat

    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let margin = sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone
        content
            .padding(.horizontal, margin)
            .frame(maxWidth: maxWidth + margin * 2, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    /// Applies the screen margins and centres a reading column of at most `maxWidth` points.
    func screenMargins(maxWidth: CGFloat = AppMetrics.readingColumn) -> some View {
        modifier(ScreenMargins(maxWidth: maxWidth))
    }
}

/// A thin rule in the theme's border colour. Decorative, hidden from VoiceOver.
struct HairlineRule: View {
    let theme: Theme
    var thickness: CGFloat = AppMetrics.hairline

    var body: some View {
        Rectangle()
            .fill(theme.borderColor)
            .frame(height: thickness)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

// Short names used by the Reader and Settings screens.
typealias Metrics = AppMetrics
typealias Hairline = HairlineRule
