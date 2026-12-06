import SwiftUI
import DRCore

// The "Lagom Plus" section of Settings (docs/CONTRACT-R4.md section 6): where things stand, Unlock, Restore purchases,
// and a way to see what Plus includes. Plain Buttons, no alert, no sheet, no spinner: what the store is doing is said
// in words. Apple shows its own purchase confirmation; that is the only system presentation involved.
//
// Symbols relied on (store7): PurchaseManager.shared (isPlus, displayPrice, activity, statusMessage, purchase(),
// restore(), loadProducts()), AppModel.showPlus(_:). Written without a compiler on this machine: unverified until CI.

/// The Comfort filter's rule for every Plus switch in Settings: switching off (or choosing "Off") is always free;
/// switching a Plus feature on without Plus opens the Plus screen instead, so Settings never shows "On" for
/// something the reader will not do (`ReaderFeatures` drops these without Plus).
@MainActor
enum SettingsPlusGate {
    /// True when `feature` may be used now.
    static func allows(_ feature: LagomFeature) -> Bool {
        Entitlement.isAllowed(feature, isPlus: PurchaseManager.shared.isPlus)
    }

    /// Runs `apply` when the switch is on (turning it off) or the feature is allowed; otherwise asks for Plus.
    static func toggle(isOn: Bool, _ feature: LagomFeature, ask: PlusFeature, model: AppModel, apply: @escaping () -> Void) {
        if isOn || allows(feature) {
            apply()
        } else {
            model.showPlus(ask, then: apply)
        }
    }
}

/// A small outlined "Plus" word next to a control that is part of Lagom Plus. The meaning is in the word.
struct SettingsPlusMark: View {
    let theme: Theme

    var body: some View {
        SettingsBadge(theme: theme, text: Text("Plus"))
            .accessibilityLabel(Text("Part of Lagom Plus"))
    }
}

/// The Plus mark with one muted line beside it: "Speeds above 1.25x are part of Lagom Plus."
struct SettingsPlusNote: View {
    let theme: Theme
    let text: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            SettingsPlusMark(theme: theme)
            text
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@MainActor
struct SettingsPlusSection: View {
    let model: AppModel
    let theme: Theme

    /// The one shared store. Reading its properties in `body` keeps this section current.
    private var store: PurchaseManager { PurchaseManager.shared }

    var body: some View {
        SettingsSection(
            theme: theme,
            title: Text("Lagom Plus"),
            note: Text("One purchase, no subscription. Family Sharing included. Reading the texts already in your library is always free.")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                statusLine
                if let message = store.statusMessage {
                    // Already localised by PurchaseManager.
                    SettingsNote(theme: theme, text: Text(verbatim: message))
                }
                if store.activity != .idle {
                    SettingsNote(theme: theme, text: activityText(store.activity))
                }
                buttons
                    .padding(.top, 4)
            }
        }
        .task {
            await store.loadProducts()
        }
    }

    private var statusLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: store.isPlus ? "checkmark.seal" : "lock")
                .imageScale(.small)
                .accessibilityHidden(true)
            if store.isPlus {
                Text("Lagom Plus is unlocked.")
            } else {
                Text("Lagom Plus is not unlocked yet.")
            }
        }
        .font(ChromeFont.label(.body, bold: true))
        .foregroundStyle(theme.textColor)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func activityText(_ activity: PurchaseManager.Activity) -> Text {
        switch activity {
        case .idle: return Text(verbatim: "")
        case .loadingProducts: return Text("Checking the App Store\u{2026}")
        case .purchasing: return Text("Waiting for the App Store\u{2026}")
        case .restoring: return Text("Restoring your purchase\u{2026}")
        }
    }

    /// Unlock and Restore stack when the row is too narrow (large Dynamic Type).
    private var buttons: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !store.isPlus {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        unlockButton
                        restoreButton
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        unlockButton
                        restoreButton
                    }
                }
            } else {
                HStack {
                    restoreButton
                    Spacer(minLength: 0)
                }
            }
            Button {
                model.showPlus(nil)
            } label: {
                Text("What Plus includes")
            }
            .buttonStyle(ThemedButtonStyle(theme, kind: .quiet))
        }
    }

    private var unlockButton: some View {
        Button {
            Task { await store.purchase() }
        } label: {
            if let price = store.displayPrice {
                Text("Unlock for \(price)")
            } else {
                Text("Unlock")
            }
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .primary))
        .disabled(store.activity != .idle)
        .accessibilityHint(Text("A one-time purchase. Apple asks you to confirm."))
    }

    private var restoreButton: some View {
        Button {
            Task { await store.restore() }
        } label: {
            Text("Restore purchase")
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
        .disabled(store.activity != .idle)
    }
}
