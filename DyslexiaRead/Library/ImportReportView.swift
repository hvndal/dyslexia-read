import SwiftUI
import DRCore

/// "Ready to read": what was left out when a file came in, each part with "Put back".
struct ImportReportView: View {
    let documentID: UUID

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        let document = library.document(documentID)
        let cleanup = library.report(documentID)
        ScreenScroll {
            BackButton()
            ScreenTitle(Text("Ready to read"))
            if let document {
                Text(verbatim: document.title)
                    .font(ChromeFont.serifTitle(.title3))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 2) {
                    if let pages = library.pageCount(documentID) { ScreenNote(Text("\(Int(pages)) pages")) }
                    if let place = cleanup?.startsAt { ScreenNote(Text(verbatim: LibraryWords.startsAt(place))) }
                }
                if let cleanup, !cleanup.summary.isEmpty {
                    leftOut(cleanup)
                }
                LibraryMessagesLine()
                AreaButton(Text("Start reading"), symbol: "book", area: .read) { model.open(documentID) }
                if let cleanup, !cleanup.summary.isEmpty {
                    keepAll(cleanup)
                    SmallPrint(Text("If Lagom is not sure about a page, it keeps it."))
                }
            }
        }
        .environment(\.drArea, .library)
    }

    private func leftOut(_ cleanup: ImportCleanup) -> some View {
        AreaCard(area: .library, spacing: 0) {
            Text("Left out for you")
                .font(ChromeFont.label(.subheadline, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(cleanup.summary) { item in
                row(item, cleanup: cleanup)
            }
        }
    }

    private func row(_ item: LeftOutSummary, cleanup: ImportCleanup) -> some View {
        let kept = cleanup.putBack.contains(item.reason)
        let name = LibraryWords.reasonName(item.reason)
        return VStack(spacing: 0) {
            RowStack {
                RowWords(title: Text(verbatim: name),
                         detail: Text(verbatim: LibraryWords.reasonDetail(item.reason, words: item.words, sample: item.sample)),
                         onTint: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                putBackButton(kept: kept, name: name) { toggle(item.reason, cleanup: cleanup) }
            }
            .padding(.vertical, 10)
            HairlineRule(theme: theme)
        }
    }

    private func putBackButton(kept: Bool, name: String, action: @escaping () -> Void) -> some View {
        AreaButton(kept ? Text("Kept") : Text("Put back"), symbol: kept ? "checkmark" : nil,
                   kind: kept ? .solid : .line, fillsWidth: false, compact: true, action: action)
            .accessibilityLabel(Text("Put back \(name)"))
            .accessibilityValue(kept ? Text("On") : Text("Off"))
            .accessibilityAddTraits(kept ? .isSelected : [])
    }

    @ViewBuilder
    private func keepAll(_ cleanup: ImportCleanup) -> some View {
        let all = Set(cleanup.summary.map(\.reason))
        if all.isSubset(of: cleanup.putBack) {
            AreaButton(Text("Leave them out again"), kind: .plain) { library.setPutBack([], for: documentID) }
        } else {
            AreaButton(Text("Keep everything"), kind: .plain) { library.setPutBack(all, for: documentID) }
        }
    }

    private func toggle(_ reason: LeftOutReason, cleanup: ImportCleanup) {
        var reasons = cleanup.putBack
        if reasons.remove(reason) == nil { reasons.insert(reason) }
        library.setPutBack(reasons, for: documentID)
    }
}
