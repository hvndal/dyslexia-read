import SwiftUI
import DRCore

extension View {
    /// The one quiet panel: theme surface fill, a 10 pt radius and a fine outline. For grouped controls and
    /// short inline notices. Anything else is separated by hairlines, not boxes.
    /// Colours come from the theme only. No shadow, no gradient.
    func themedPanel(_ theme: Theme, padding: CGFloat = 16, radius: CGFloat = AppMetrics.panelRadius) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surfaceColor, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(theme.borderColor, lineWidth: AppMetrics.hairline)
            )
    }
}
