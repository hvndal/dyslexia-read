import SwiftUI
import UIKit
import DRCore

/// The Lagom Plus screen, opened on purpose from Settings or the library. The offer card shows the same page over the
/// screen a person is on (`PlusPromptCard`).
@MainActor
struct PlusView: View {
    let model: AppModel
    let purchases: PurchaseManager

    var body: some View {
        PlusPage(purchases: purchases, feature: model.plusFeature, onBack: { model.closePlus() })
            .task { await purchases.loadProducts() }
            .onChange(of: purchases.isPlus) { was, now in
                guard now, !was else { return }
                // RootView does what a tap was waiting for, and leaves this screen. Only when nothing was waiting is it
                // still here afterwards: then go back to where the feature is. Doing it at once could drop the waiting action.
                Task { @MainActor in
                    if model.route == .plus, model.plusFeature != nil { model.closePlus() }
                }
            }
            .onChange(of: purchases.statusMessage) { _, message in
                if let message { UIAccessibility.post(notification: .announcement, argument: message) }
            }
    }
}

/// Everything about Lagom Plus on one page, in the order of the offer card: why you are here, the four main things, the
/// price, restore, then the rest of Plus and what is free. The price comes before the long lists, so nobody has to scroll
/// past them to buy. No countdowns, no struck-out prices. A text that was opened once is never locked, and this page says
/// so. Only texts shared after the free ones wait for Plus, and it says that too.
@MainActor
struct PlusPage: View {
    let purchases: PurchaseManager
    /// What was tapped. nil when the page was opened on purpose.
    let feature: PlusFeature?
    /// nil: the name of the place Back leads to.
    var backTitle: LocalizedStringKey?
    let onBack: () -> Void

    var body: some View {
        ScreenScroll {
            BackButton(title: backTitle, action: onBack)
            ScreenTitle(Text("Lagom Plus"))

            if purchases.isPlus {
                unlocked
                SectionTitle(LocalizedStringKey("With Plus"))
                benefits(PlusBenefit.main + PlusBenefit.others)
            } else {
                if let feature { ScreenNote(Text(feature.reason)) }
                SectionTitle(LocalizedStringKey("With Plus"))
                benefits(PlusBenefit.main)
                buy
                SectionTitle(LocalizedStringKey("More with Plus"))
                benefits(PlusBenefit.others)
            }

            SectionTitle(LocalizedStringKey("Always free"))
            ScreenNote(Text("The free list is long, and it stays free."))
            VStack(spacing: 0) {
                ForEach(Self.free.indices, id: \.self) { index in
                    RuledRow(divider: index < Self.free.count - 1, title: Text(Self.free[index])) { EmptyView() }
                }
            }

            SmallPrint(Text("Family Sharing included. People in your Family Sharing group get Plus too, at no extra cost."))
            SmallPrint(Text("Payment goes through your Apple Account. We never see your payment details, and the app keeps no account of its own."))
            SmallPrint(Text("A text you have opened always opens again, with or without Plus."))
        }
        .environment(\.drArea, .library)
    }

    private func benefits(_ list: [PlusBenefit]) -> some View {
        AreaCard(spacing: 14) {
            ForEach(list) { benefit in
                PlusBenefitRow(benefit: benefit)
            }
        }
    }

    private var unlocked: some View {
        Painted { paint in
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .accessibilityHidden(true)
                Text("Unlocked. Thank you.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(ChromeFont.label(.body, bold: true))
            .foregroundStyle(paint.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private var buy: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlusBuyButton(purchases: purchases)
            SmallPrint(Text("One payment. No subscription. Family Sharing included."))
            PlusStoreLine(purchases: purchases)
            if purchases.productLoadFailed && purchases.displayPrice == nil {
                AreaButton(Text("Try again"), kind: .line) {
                    Task { await purchases.loadProducts() }
                }
                .disabled(purchases.activity != .idle)
            }
            AreaButton(Text("Restore purchase"), kind: .plain) {
                Task { await purchases.restore() }
            }
            .disabled(purchases.activity != .idle)
            .accessibilityHint(Text("Unlocks Plus again if you or your family already bought it"))
        }
    }

    /// What every person gets, with or without Plus (`Entitlement.freeFeatures`).
    private static let free: [LocalizedStringKey] = [
        "The reader, the gray bar and the other reading guides",
        "Pages or Scroll",
        "Every font, page color and spacing",
        "Comfort filter, font test and rest reminder",
        "Free picture books",
        "Paste text, and import .txt and .md files",
        "Read aloud from 0.7x to 1.25x, with highlight",
        "Natural voice and plain reader",
        "Hear a word, and look it up",
        "Numbers shown in words",
        "Chapters, search and saved places",
        "A short recap when you come back to a text",
        "Study timer with all its plans, and four plain noises",
        "Try, to compare two pages",
        "The first 3 texts from the Share menu",
    ]
}
