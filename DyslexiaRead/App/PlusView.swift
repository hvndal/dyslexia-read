import SwiftUI
import UIKit
import DRCore

/// The Lagom Plus screen. Calm and honest: what stays free, what Plus adds, one clear one-time price, Unlock,
/// Restore, a Family Sharing note and "Not now". No countdowns, no fake discounts, no pre-ticked anything,
/// no timers, no motion. Reached from Settings, the library, and any locked feature (`model.showPlus(_:)`).
/// Reading text that is already in the library is never blocked, and this screen says so.
/// Written without Xcode: unverified until the CI build.
@MainActor
struct PlusView: View {
    let model: AppModel
    let purchases: PurchaseManager

    private var theme: Theme { model.settings.effectiveTheme }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topBar

                Text("Lagom Plus")
                    .font(ChromeFont.serifTitle(.largeTitle))
                    .foregroundStyle(theme.textColor)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, AppMetrics.grid * 2)

                if let feature = model.plusFeature, !purchases.isPlus {
                    Text(feature.reason)
                        .font(ChromeFont.label(.body))
                        .foregroundStyle(theme.textColor)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, AppMetrics.grid * 2)
                }

                if purchases.isPlus {
                    unlockedBlock
                        .padding(.top, AppMetrics.sectionGap)
                } else {
                    Text("One payment, yours to keep. No subscription. Reading stays free.")
                        .font(ChromeFont.label(.body))
                        .foregroundStyle(theme.mutedColor)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, AppMetrics.grid * 2)
                    // The price and Unlock come first, so nobody has to scroll past the lists to buy.
                    buyBlock
                        .padding(.top, AppMetrics.sectionGap)
                }

                featureList(
                    title: "With Plus",
                    items: Self.plusItems
                )
                .padding(.top, AppMetrics.sectionGap)

                featureList(
                    title: "Always free",
                    items: Self.freeItems
                )
                .padding(.top, AppMetrics.sectionGap)

                notes
                    .padding(.top, AppMetrics.sectionGap)
            }
            .padding(.vertical, AppMetrics.grid * 2)
            .screenMargins()
        }
        .scrollBounceBehavior(.basedOnSize)
        .task {
            await purchases.loadProducts()
        }
        // Bought (or restored) after tapping a feature: go back to it. The Comfort filter is switched on, because
        // that is what the tap asked for.
        .onChange(of: purchases.isPlus) { was, now in
            guard now, !was, let feature = model.plusFeature else { return }
            if feature == .comfortFilter { model.settings.comfortOn = true }
            model.closePlus()
        }
        .onChange(of: purchases.statusMessage) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            if purchases.isPlus {
                Button("Done") { model.closePlus() }
                    .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                    .accessibilityHint("Goes back")
            } else {
                Button("Not now") { model.closePlus() }
                    .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                    .accessibilityHint("Goes back without buying")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Lists

    /// What Plus adds. Plain words, the same list as docs/CONTRACT-R4.md section 6.
    private static let plusItems: [LocalizedStringKey] = [
        "Import EPUB and PDF books",
        "Save from the Share menu, as often as you like",
        "Fetch text from a web link",
        "Listen from the Lock Screen, with a sleep timer",
        "Read aloud faster than 1.25x",
        "Comfort filter",
        "Your own voice (Personal Voice)",
        "Find my fastest font",
        "Labs experiments and the rest reminder",
    ]

    /// What every person gets, with or without Plus.
    private static let freeItems: [LocalizedStringKey] = [
        "The reader, the gray bar and the other reading guides",
        "Page colors and spacing",
        "Paste text, and import .txt and .md files",
        "Read aloud from 0.7x to 1.25x, with highlight",
        "Hear a word, and look it up",
        "A short recap when you come back to a text",
        "Everything already in your library",
    ]

    private func featureList(title: LocalizedStringKey, items: [LocalizedStringKey]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(ChromeFont.label(.subheadline, bold: true))
                .foregroundStyle(theme.mutedColor)
                .accessibilityAddTraits(.isHeader)
            HairlineRule(theme: theme)
                .padding(.top, AppMetrics.grid)
            ForEach(items.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 0) {
                    Text(items[index])
                        .font(ChromeFont.label(.body))
                        .foregroundStyle(theme.textColor)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: AppMetrics.minTarget, alignment: .leading)
                        .padding(.vertical, AppMetrics.grid / 2)
                    HairlineRule(theme: theme)
                }
            }
        }
    }

    // MARK: Buy

    private var buyBlock: some View {
        VStack(alignment: .leading, spacing: AppMetrics.grid * 2) {
            priceLine

            Button {
                Task { await purchases.purchase() }
            } label: {
                if let price = purchases.displayPrice {
                    Text("Unlock for \(price)")
                } else {
                    Text("Unlock")
                }
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
            .disabled(purchases.activity != .idle)
            .accessibilityHint("Opens the App Store purchase confirmation")

            Button("Restore purchase") {
                Task { await purchases.restore() }
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
            .disabled(purchases.activity != .idle)
            .accessibilityHint("Unlocks Plus again if you or your family already bought it")

            activityLine

            if let message = purchases.statusMessage {
                Text(message)
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .themedPanel(theme)
            }
        }
    }

    @ViewBuilder
    private var priceLine: some View {
        if let price = purchases.displayPrice {
            Text("One-time price: \(price)")
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
        } else if purchases.productLoadFailed {
            VStack(alignment: .leading, spacing: AppMetrics.grid) {
                Text("Could not load the price. Check your connection.")
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try again") {
                    Task { await purchases.loadProducts() }
                }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                .disabled(purchases.activity != .idle)
            }
        } else {
            Text("Getting the price from the App Store.")
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.mutedColor)
        }
    }

    /// Words instead of a spinner.
    @ViewBuilder
    private var activityLine: some View {
        switch purchases.activity {
        case .purchasing:
            Text("Waiting for the App Store.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
        case .restoring:
            Text("Checking your purchases.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
        case .idle, .loadingProducts:
            EmptyView()
        }
    }

    // MARK: Unlocked

    private var unlockedBlock: some View {
        VStack(alignment: .leading, spacing: AppMetrics.grid) {
            Label("Unlocked", systemImage: "checkmark")
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.accentColor)
            Text("Lagom Plus is unlocked on this device. Thank you for supporting Lagom.")
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Notes

    private var notes: some View {
        VStack(alignment: .leading, spacing: AppMetrics.grid * 2) {
            Text("Family Sharing included. People in your Family Sharing group get Plus too, at no extra cost.")
            Text("Payment goes through your Apple Account. We never see your payment details, and the app keeps no account of its own.")
            Text("Texts already in your library always open, with or without Plus.")
        }
        .font(ChromeFont.label(.footnote))
        .foregroundStyle(theme.mutedColor)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
    }
}
