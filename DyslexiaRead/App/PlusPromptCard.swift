import SwiftUI
import UIKit
import DRCore

/// The offer over the screen you are on when you tap something that needs Lagom Plus (docs/CONTRACT-R5.md section 3.1):
/// what was tapped, four plain benefits, the price on the button. Buying carries on where you were: RootView closes the
/// offer and does what the tap asked for. No sheet, no animation.
///
/// "What Plus includes" opens the whole page here too, over the same screen, instead of leaving it. So the screen below keeps
/// what was typed and chosen, buying on that page still does what was asked, and Back leads to this card again.
@MainActor
struct PlusPromptCard: View {
    let model: AppModel
    let purchases: PurchaseManager
    let feature: PlusFeature
    let theme: Theme

    @Environment(LibraryModel.self) private var library
    @Environment(StudyModel.self) private var study

    /// The sound that was being tried when the card came up. Kept, so the headline does not change when the try ends.
    @State private var tried: StudySound?
    /// "What Plus includes" is open.
    @State private var showsPage = false
    /// The least room for the lines above the price. With less than this the whole card scrolls.
    @ScaledMetric(relativeTo: .title2) private var leastRoom: CGFloat = 150

    private let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
    private static let inset: CGFloat = 22
    private static let gap: CGFloat = 14

    var body: some View {
        ZStack(alignment: .bottom) {
            if showsPage {
                page
            } else {
                Color(hex: DimmerScrim.color(for: theme))
                    .opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture { notNow() }
                    .accessibilityHidden(true)
                card
            }
        }
        .environment(\.drArea, .library)
        // VoiceOver stays on the offer. Its escape gesture goes one step back: from the page to the card, and there it means
        // "Not now".
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            if showsPage { showsPage = false } else { notNow() }
        }
        .onAppear {
            tried = study.trying
            // A keyboard that is still up would cover half of the offer. What was typed stays.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onChange(of: showsPage) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        // Something else is offered now, for example a second file from "Open in". Its card comes first.
        .onChange(of: feature) { _, _ in showsPage = false }
        .onChange(of: library.readyFile) { _, file in
            if file != nil { showsPage = false }
        }
        .onChange(of: study.trying) { _, sound in
            if let sound { tried = sound }
        }
        .onChange(of: purchases.statusMessage) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
        .task {
            purchases.clearStatus()
            await purchases.loadProducts()
        }
    }

    // MARK: Card and page

    /// The price and "Not now" are always in view. Where the card is too high for the screen, only the lines above them
    /// scroll. Where that leaves too little room (very large text, a phone on its side), all of it scrolls, and the price
    /// comes right after what was tapped.
    private var card: some View {
        ViewThatFits(in: .vertical) {
            column {
                tapped
                benefits
                answers
            }
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    column {
                        tapped
                        benefits
                    }
                }
                .frame(minHeight: leastRoom, idealHeight: leastRoom, maxHeight: .infinity)
                HairlineRule(theme: theme)
                column { answers }
            }
            ScrollView(.vertical) {
                column {
                    tapped
                    answers
                    benefits
                }
            }
        }
        .background(theme.bgColor, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        .frame(maxWidth: 520)
        .padding(12)
    }

    private func column<Lines: View>(@ViewBuilder _ lines: () -> Lines) -> some View {
        VStack(alignment: .leading, spacing: Self.gap) { lines() }
            .padding(Self.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var page: some View {
        PlusPage(purchases: purchases, feature: feature, backTitle: LocalizedStringKey("Back"), onBack: { showsPage = false })
            .background(theme.bgColor.ignoresSafeArea())
            .overlay { GrainOverlay(settings: model.settings.effective()) }
    }

    @ViewBuilder
    private var tapped: some View {
        if feature == .sounds, let sound = study.trying, let name = Self.name(of: sound) {
            hearing(name, symbol: StudyWords.soundSymbol(sound))
        }
        headline
    }

    private var benefits: some View {
        ForEach(PlusBenefit.main) { benefit in
            PlusBenefitRow(benefit: benefit)
        }
    }

    /// The price, what it buys, what the store says, and the ways to go on without buying.
    @ViewBuilder
    private var answers: some View {
        PlusBuyButton(purchases: purchases)
        Text("One payment. No subscription. Family Sharing included.")
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        PlusStoreLine(purchases: purchases)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                notNowButton
                Spacer(minLength: 0)
                restoreButton
            }
            VStack(alignment: .leading, spacing: 4) {
                notNowButton
                restoreButton
            }
        }
        AreaButton(Text("What Plus includes"), kind: .plain) {
            if feature == .sounds { study.endTrying() }
            showsPage = true
        }
    }

    // MARK: What was tapped

    private func hearing(_ name: String, symbol: String) -> some View {
        Painted(area: .listen) { paint in
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                Text("You are hearing \(name)")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(ChromeFont.label(.subheadline, bold: true))
            .foregroundStyle(paint.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(paint.tint))
        }
    }

    @ViewBuilder
    private var headline: some View {
        if feature == .books, let file = library.readyFile {
            RowStack {
                BookCover(image: file.cover, cloth: .library, width: 56, radius: 6)
                VStack(alignment: .leading, spacing: 2) {
                    title(Text("Open \(file.title)"))
                    if let pages = file.pages {
                        Text("\(Int(pages)) pages")
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The first words of the file: it was read, and this is what will open.
            if !file.preview.isEmpty {
                Text(verbatim: file.preview + "\u{2026}")
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if feature == .sounds, let sound = study.trying ?? tried, let name = Self.name(of: sound) {
            title(Text("\(name) is part of Lagom Plus"))
        } else {
            title(Text(feature.reason))
        }
    }

    private func title(_ text: Text) -> some View {
        text
            .font(ChromeFont.serifTitle(.title2))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The names of the sounds that need Plus.
    private static func name(of sound: StudySound) -> String? {
        switch sound {
        case .rain: return String(localized: "Rain")
        case .stream: return String(localized: "Stream")
        case .waves: return String(localized: "Waves")
        case .wind: return String(localized: "Wind")
        case .fan: return String(localized: "Fan")
        case .train: return String(localized: "Train")
        case .night: return String(localized: "Night")
        case .pulse: return String(localized: "Pulse")
        case .white, .pink, .brown, .green: return nil
        }
    }

    // MARK: Buttons

    private var restoreButton: some View {
        AreaButton(Text("Restore purchase"), kind: .plain, fillsWidth: false) {
            Task { await purchases.restore() }
        }
        .disabled(purchases.activity != .idle)
    }

    private var notNowButton: some View {
        AreaButton(Text("Not now"), kind: .plain, fillsWidth: false) { notNow() }
            .keyboardShortcut(.cancelAction)
    }

    private func notNow() {
        // A sound that was only tried stops with the offer.
        if feature == .sounds { study.endTrying() }
        model.dismissPlusPrompt()
    }
}

// MARK: - Parts shared with the Plus page

/// One thing Lagom Plus adds, with its symbol.
struct PlusBenefit: Identifiable {
    let symbol: String
    let title: LocalizedStringKey

    var id: String { symbol }

    /// The four on the card. The Plus page starts with them, in the same order.
    static var main: [PlusBenefit] {
        [
            PlusBenefit(symbol: "doc.text", title: LocalizedStringKey("Open your own PDFs and books")),
            PlusBenefit(symbol: "cloud.rain", title: LocalizedStringKey("Rain, stream, waves, fan and pulse")),
            PlusBenefit(symbol: "moon", title: LocalizedStringKey("Sleep timer and Lock Screen listening")),
            // Not "any" link: some sites do not let an app read their pages.
            PlusBenefit(symbol: "link", title: LocalizedStringKey("Fetch text from a web link")),
        ]
    }

    /// Everything else that needs Plus (`Entitlement.plusFeatures`).
    static var others: [PlusBenefit] {
        [
            PlusBenefit(symbol: "wind", title: LocalizedStringKey("Wind, train and night sounds")),
            PlusBenefit(symbol: "camera", title: LocalizedStringKey("Scan a page with the camera or from a photo")),
            // Saving from Share is free. Opening the texts after the first ones is not (`FreeLimits.sharedTexts`).
            PlusBenefit(symbol: "square.and.arrow.up", title: LocalizedStringKey("Open more than 3 texts from the Share menu")),
            PlusBenefit(symbol: "speedometer", title: LocalizedStringKey("Read aloud faster than 1.25x")),
            PlusBenefit(symbol: "person.wave.2", title: LocalizedStringKey("Your own voice (Personal Voice)")),
            PlusBenefit(symbol: "testtube.2", title: LocalizedStringKey("Labs experiments")),
        ]
    }
}

struct PlusBenefitRow: View {
    let benefit: PlusBenefit
    @Environment(\.drTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Painted { paint in
                Image(systemName: benefit.symbol)
                    .foregroundStyle(paint.ink)
                    .frame(minWidth: 26)
            }
            .accessibilityHidden(true)
            Text(benefit.title)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// "Unlock for" with the price the App Store gives, or "Unlock" while there is none.
struct PlusBuyButton: View {
    let purchases: PurchaseManager

    var body: some View {
        Button {
            Task { await purchases.purchase() }
        } label: {
            if let price = purchases.displayPrice {
                Text("Unlock for \(price)")
            } else {
                Text("Unlock")
            }
        }
        .buttonStyle(AreaButtonStyle(area: .library))
        .disabled(purchases.activity != .idle)
        .accessibilityHint(Text("Opens the App Store purchase confirmation"))
    }
}

/// What the store is doing, or what it said last, in one quiet line. Words instead of a spinner.
struct PlusStoreLine: View {
    let purchases: PurchaseManager

    var body: some View {
        switch purchases.activity {
        case .purchasing:
            SmallPrint(Text("Waiting for the App Store."))
        case .restoring:
            SmallPrint(Text("Checking your purchases."))
        case .idle, .loadingProducts:
            if let message = purchases.statusMessage {
                SmallPrint(Text(message))
            } else if purchases.displayPrice == nil {
                if purchases.productLoadFailed {
                    SmallPrint(Text("Could not load the price. Check your connection."))
                } else {
                    SmallPrint(Text("Getting the price from the App Store."))
                }
            }
        }
    }
}
