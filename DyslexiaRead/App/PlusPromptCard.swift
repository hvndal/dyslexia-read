import SwiftUI
import DRCore

/// The offer that appears over the screen you are on when you tap a Plus feature: why, the price, one button.
/// Buying switches the feature on right there, so nobody loses their place. Static: no sheet, no animation.
@MainActor
struct PlusPromptCard: View {
    let model: AppModel
    let purchases: PurchaseManager
    let feature: PlusFeature
    let theme: Theme

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: DimmerScrim.color(for: theme))
                .opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { model.dismissPlusPrompt() }
                .accessibilityHidden(true)

            // Scrolls only when very large text would not fit.
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .background(theme.surfaceColor, in: shape)
            .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
            .frame(maxWidth: 520)
            .padding(12)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { model.dismissPlusPrompt() }
        .task {
            purchases.clearStatus()
            await purchases.loadProducts()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lagom Plus")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)

            line(Text(feature.reason), color: theme.textColor)
            line(Text("One payment, yours to keep. No subscription. Reading stays free."), color: theme.mutedColor)

            if purchases.productLoadFailed && purchases.displayPrice == nil {
                line(Text("Could not load the price. Check your connection."), color: theme.textColor)
            }

            Button {
                Task { await purchases.purchase() }
            } label: {
                Group {
                    if let price = purchases.displayPrice {
                        Text("Unlock for \(price)")
                    } else {
                        Text("Unlock")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
            .disabled(purchases.activity != .idle)
            .accessibilityHint("Opens the App Store purchase confirmation")

            if purchases.activity == .purchasing {
                line(Text("Waiting for the App Store."), color: theme.mutedColor)
            } else if purchases.activity == .restoring {
                line(Text("Checking your purchases."), color: theme.mutedColor)
            }
            if let message = purchases.statusMessage {
                line(Text(message), color: theme.textColor)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    restoreButton
                    Spacer(minLength: 0)
                    notNowButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    restoreButton
                    notNowButton
                }
            }

            Button("What Plus includes") { model.openPlusScreen() }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ text: Text, color: Color) -> some View {
        text
            .font(ChromeFont.label(.body))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var restoreButton: some View {
        Button("Restore purchase") {
            Task { await purchases.restore() }
        }
        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
        .disabled(purchases.activity != .idle)
    }

    private var notNowButton: some View {
        Button("Not now") { model.dismissPlusPrompt() }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
    }
}
