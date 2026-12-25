// One picture of a text with its caption. It is laid over the lines that keep its room, so it has no say in the layout:
// whoever places it gives it the frame, and the picture takes what the caption leaves. Taps go to the page below.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import UIKit
import DRCore

struct PictureView: View {
    /// The drawn theme.
    let theme: Theme
    /// nil while the file is read, or when it is lost: the room stays, quietly empty.
    let image: UIImage?
    /// What the picture shows. May be empty.
    let alt: String
    var caption: String?
    /// `softens(...)`: a veil of the page colour lies over the picture.
    let veiled: Bool

    static let veil: Double = 0.3

    /// Soft pictures are for dark pages and the Comfort filter, where a bright picture would glare.
    static func softens(setting: Bool, darkPage: Bool, comfortOn: Bool) -> Bool {
        setting && (darkPage || comfortOn)
    }

    /// The height to keep under a picture for its caption, two lines.
    static func captionRoom(for size: DynamicTypeSize) -> CGFloat {
        if size.isAccessibilitySize { return 72 }
        return size <= .large ? 44 : 56
    }

    var body: some View {
        VStack(spacing: 6) {
            picture
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let caption, !caption.isEmpty {
                Text(verbatim: caption)
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var picture: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .overlay {
                    if veiled { theme.bgColor.opacity(Self.veil) }
                }
        } else {
            RoundedRectangle(cornerRadius: AppMetrics.panelRadius, style: .continuous)
                .fill(theme.surfaceColor)
        }
    }

    private var description: Text {
        let words = [alt, caption ?? ""].filter { !$0.isEmpty }
        return words.isEmpty ? Text("Picture") : Text(verbatim: words.joined(separator: ", "))
    }
}
