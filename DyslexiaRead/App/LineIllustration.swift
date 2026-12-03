import SwiftUI
import UIKit
import DRCore

/// One of the minimal line drawings from the asset catalog (`IllustrationOnboarding`,
/// `IllustrationEmptyLibrary`, `IllustrationFinish`), drawn as a template image and tinted with the theme's
/// muted colour so it follows every theme. Decorative: hidden from VoiceOver.
///
/// Fails soft. If the image is not in the catalog (the Figma export may land later) it draws nothing and
/// takes no space, so the layout stays right either way.
struct LineIllustration: View {
    let name: String
    let theme: Theme
    var maxHeight: CGFloat = 160

    var body: some View {
        if UIImage(named: name) != nil {
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: .leading)
                .foregroundStyle(theme.mutedColor)
                .accessibilityHidden(true)
        }
    }
}
