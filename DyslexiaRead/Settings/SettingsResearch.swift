import SwiftUI
import DRCore

// "What the research says": what the app builds and why, with an honest evidence label, and the things it
// deliberately does not do. The wording follows docs/RESEARCH.md. Rules for this text:
//  - say "studies suggest", never "proves"
//  - no medical claims and no named conditions: say "many people", "sensitive eyes", "tired eyes"
//  - the label says how strong the evidence is, not how good the feature is
//  - every sentence is a string literal so it lands in the string catalog

/// One thing the app does, why, and how strong the evidence is.
private struct SettingsBuiltItem {
    let key: String
    let title: Text
    let why: Text
    let level: EvidenceLevel
}

/// One thing the app does not do, and why.
private struct SettingsAvoidedItem {
    let key: String
    let title: Text
    let why: Text
}

private func settingsEvidenceWord(_ level: EvidenceLevel) -> Text {
    switch level {
    case .strong: return Text("Strong")
    case .moderate: return Text("Moderate")
    case .experimental: return Text("Experimental")
    }
}

/// The body of the "What the research says" section.
struct SettingsResearchList: View {
    let theme: Theme

    // In order of how strong the evidence is: Strong, Moderate, Experimental.
    private static let built: [SettingsBuiltItem] = [
        SettingsBuiltItem(
            key: "lines",
            title: Text("Short lines"),
            why: Text("Studies suggest lines of about 45 characters are quicker to read and need less going back over words."),
            level: .strong),
        SettingsBuiltItem(
            key: "spacing",
            title: Text("Looser spacing"),
            why: Text("Studies suggest extra space between letters helped children who find reading hard, and helps adults a little. Too much slows skilled readers, so the gaps between words always grow even more than the gaps between letters."),
            level: .moderate),
        SettingsBuiltItem(
            key: "relaxed",
            title: Text("Relaxed spacing to start"),
            why: Text("A 2024 study (Cai and colleagues) found that the spacing people read best with differs from person to person, so Lagom offers three clear steps instead of one right answer. It starts on Relaxed, the roomiest; Compact and Open are one tap away."),
            level: .moderate),
        SettingsBuiltItem(
            key: "bar",
            title: Text("Gray bar"),
            why: Text("A soft bar behind one line. It added about 19 words a minute in one study."),
            level: .moderate),
        SettingsBuiltItem(
            key: "aloud",
            title: Text("Read-along listening"),
            why: Text("Studies suggest hearing a text while following it in print helps many people understand more. The effect is small to moderate."),
            level: .moderate),
        SettingsBuiltItem(
            key: "paper",
            title: Text("Soft cream pages"),
            why: Text("Studies suggest dark text on a light page reads better than light text on dark. We use a soft cream and never pure white."),
            level: .moderate),
        SettingsBuiltItem(
            key: "peach",
            title: Text("Peach page"),
            why: Text("A 2017 study (Rello and Bigham) found that warm page colors such as peach helped people read, and the effect was not limited to one group of readers. Peach is one of the page colors you can choose."),
            level: .moderate),
        SettingsBuiltItem(
            key: "font",
            title: Text("Find my fastest font"),
            why: Text("In one study of 352 adults, people read up to 35 percent faster in their own fastest font, and the font they liked best was not always the fastest."),
            level: .moderate),
        SettingsBuiltItem(
            key: "focus",
            title: Text("Gentle focus"),
            why: Text("Dims the other lines, but never below a readable level. Some readers prefer it, though it was a little slower in one study."),
            level: .moderate),
        SettingsBuiltItem(
            key: "comfort",
            title: Text("Comfort filter"),
            why: Text("A soft tint, a little less brightness, fine grain, a gentle focus band and a little more space between lines, saved as one set you can turn on and off. No study has tested this set while reading. A few small reports describe tints making a bright page more comfortable for light-sensitive eyes, but studies find no reliable benefit for reading difficulty. Treat it as an experiment, not a fix."),
            level: .experimental),
        SettingsBuiltItem(
            key: "dark",
            title: Text("Soft dark pages"),
            why: Text("For sensitive eyes and dim rooms. We use a soft charcoal and never pure black. This rests on reasoning about glare, not on reading trials."),
            level: .experimental),
        SettingsBuiltItem(
            key: "accents",
            title: Text("Room for accents"),
            why: Text("Letters with marks, such as é, ñ and ő, need room above them. For languages like French, Spanish, Polish and Turkish the page keeps the space between lines wide enough that a mark never touches the line above. This follows from how the marks are drawn, not from a reading trial."),
            level: .experimental),
        SettingsBuiltItem(
            key: "word",
            title: Text("Hear a word"),
            why: Text("Press and hold a word to hear it said aloud and see it split into parts. Studies suggest hearing a text while following it helps many people understand more. We know of no study of hearing a single word this way, so treat it as an experiment."),
            level: .experimental),
        SettingsBuiltItem(
            key: "motion",
            title: Text("No motion"),
            why: Text("Pages change instantly. Nothing slides, fades or scrolls, which is easier on tired or sensitive eyes. This follows how motion affects vision more than any reading trial."),
            level: .experimental),
        SettingsBuiltItem(
            key: "dimmer",
            title: Text("Screen dimmer"),
            why: Text("A still shade over the whole app, for dim rooms and tired eyes. It is offered for comfort. No reading study has tested it."),
            level: .experimental),
        SettingsBuiltItem(
            key: "oneword",
            title: Text("One word at a time (Labs)"),
            why: Text("One small 2025 study (Moussaoui) tried a single-word view as a focus aid. Other studies found that seeing one word at a time can lower understanding, so it stays in Labs, off unless you turn it on, with no flashing beyond the change of word."),
            level: .experimental),
        SettingsBuiltItem(
            key: "boldstarts",
            title: Text("Bold word starts (Labs)"),
            why: Text("No study shows that bolding the start of each word helps reading. It is in Labs only because some people like the look."),
            level: .experimental),
        SettingsBuiltItem(
            key: "margin",
            title: Text("Margin guide"),
            why: Text("Studies suggest it helps your eye land nearer the start of the next line, but it did not make reading faster."),
            level: .experimental),
        SettingsBuiltItem(
            key: "grain",
            title: Text("Static grain"),
            why: Text("A frozen, very fine texture. No study has tested it while reading."),
            level: .experimental),
        SettingsBuiltItem(
            key: "tired",
            title: Text("Tired-eyes and rest reminders"),
            why: Text("A calm suggestion to listen for a while, or to look up and away for 20 seconds. Short breaks are widely recommended, but the research on them is mostly observational."),
            level: .experimental),
    ]

    private static let avoided: [SettingsAvoidedItem] = [
        SettingsAvoidedItem(
            key: "flash",
            title: Text("Flashing single words as the default"),
            why: Text("Studies suggest it lowers understanding, and a flicker in one spot can bother sensitive eyes. The one-word view in Labs is opt-in and changes words without any flash.")),
        SettingsAvoidedItem(
            key: "zebra",
            title: Text("Zebra stripes"),
            why: Text("Alternating shaded lines can add a stripe pattern to the page. We found no study showing a benefit.")),
        SettingsAvoidedItem(
            key: "blur",
            title: Text("Blur"),
            why: Text("Studies suggest blurring the edges slows reading, because you lose sight of the words just ahead.")),
        SettingsAvoidedItem(
            key: "drift",
            title: Text("Drifting text"),
            why: Text("Studies suggest it is slower to read, and moving text can make many people dizzy.")),
        SettingsAvoidedItem(
            key: "turns",
            title: Text("Animated page turns"),
            why: Text("Fades and slides add motion across the whole page.")),
        SettingsAvoidedItem(
            key: "noise",
            title: Text("Moving noise"),
            why: Text("Flickering or shifting grain can bother sensitive eyes. Our grain option never moves.")),
        SettingsAvoidedItem(
            key: "fonts",
            title: Text("Specialty fonts"),
            why: Text("Studies find no reliable benefit once the spacing is right, so we offer a few clear fonts.")),
        SettingsAvoidedItem(
            key: "overlays",
            title: Text("Colored overlays as a fix"),
            why: Text("Studies find no reliable benefit for reading difficulty. The comfort filter's tint is an optional experiment for comfort, not a fix.")),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            subheading(Text("What is built, and why"))
            ForEach(Self.built, id: \.key) { item in
                builtRow(item)
                Hairline(theme: theme)
            }

            subheading(Text("What we deliberately do not do"))
                .padding(.top, 24)
            ForEach(Self.avoided, id: \.key) { item in
                avoidedRow(item)
                Hairline(theme: theme)
            }

            Text("A reading-comfort app. Not a medical device.")
                .font(ChromeFont.label(.footnote))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    private func subheading(_ text: Text) -> some View {
        text
            .font(ChromeFont.label(.headline, bold: true))
            .foregroundStyle(theme.textColor)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 8)
    }

    private func builtRow(_ item: SettingsBuiltItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                item.title
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SettingsBadge(theme: theme, text: settingsEvidenceWord(item.level))
            }
            item.why
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func avoidedRow(_ item: SettingsAvoidedItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            item.title
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
            item.why
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
