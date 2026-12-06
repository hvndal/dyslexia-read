import SwiftUI
import DRCore

/// First run. Choose a starting point; the page changes at once so you can see it. Continue keeps the choice.
///
/// Type-led: a serif headline, then the three presets as quiet rows separated by hairlines. The row that is
/// on shows a check and the word "Selected", and its title is set in bold, so it never relies on colour alone.
@MainActor
struct OnboardingView: View {
    let model: AppModel

    private var theme: Theme { model.settings.effectiveTheme }

    /// The preset whose look the page has right now, if any. Presets are compared with the first-run spacing
    /// (relaxed) on top, which is how this screen applies them.
    private var selectedID: String? {
        Preset.all.first { AppModel.onboardingSettings($0, from: model.settings) == model.settings }?.id
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: Brand.appName)
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)

                LineIllustration(name: "IllustrationOnboarding", theme: theme)
                    .padding(.top, AppMetrics.sectionGap)

                Text("Comfortable reading starts here")
                    .font(ChromeFont.serifTitle(.largeTitle))
                    .foregroundStyle(theme.textColor)
                    .padding(.top, AppMetrics.sectionGap)
                    .accessibilityAddTraits(.isHeader)

                Text("Pick a starting point and see it on this page. You can change everything later in Settings.")
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .lineSpacing(4)
                    .padding(.top, AppMetrics.grid * 2)

                VStack(alignment: .leading, spacing: 0) {
                    HairlineRule(theme: theme)
                    ForEach(Preset.all) { preset in
                        OnboardingPresetRow(
                            preset: preset,
                            theme: theme,
                            isSelected: selectedID == preset.id,
                            choose: { model.applyOnboardingPreset(preset) }
                        )
                    }
                }
                .padding(.top, AppMetrics.sectionGap)

                Button("Continue") {
                    finish()
                }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
                .accessibilityHint("Keeps this setup and opens your library")
                .padding(.top, AppMetrics.sectionGap)

                Text("A reading-comfort app. Not a medical device.")
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .lineSpacing(3)
                    .padding(.top, AppMetrics.sectionGap)
            }
            .padding(.vertical, AppMetrics.sectionGap)
            .screenMargins()
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func finish() {
        model.finishOnboarding()
        model.go(.library)
    }
}

/// One starting point: serif name, muted description, a hairline underneath, and a "Selected" mark when on.
@MainActor
private struct OnboardingPresetRow: View {
    let preset: Preset
    let theme: Theme
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(preset.localizedName)
                        .font(ChromeFont.serifTitle(.title3, bold: isSelected))
                        .foregroundStyle(theme.textColor)
                    Spacer(minLength: 8)
                    if isSelected {
                        Label("Selected", systemImage: "checkmark")
                            .font(ChromeFont.label(.subheadline, bold: true))
                            .foregroundStyle(theme.accentColor)
                    }
                }
                Text(preset.localizedBlurb)
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .lineSpacing(3)
            }
        }
        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
        .accessibilityLabel(preset.localizedName)
        .accessibilityValue(preset.localizedBlurb)
        .accessibilityHint("Applies this setup to the page")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
