import Foundation
import DRCore

/// Which shared links the extension will not keep (docs/CONTRACT-R3.md section 6). Foundation and DRCore only, so
/// the rule is type-checked and tested on Linux. The extension is a separate target and cannot see the app's own
/// `LinkPolicy`, so the two lines of wording below are the same as the app's and a test keeps them in step.
enum ShareLinkRules {
    /// A link that can never be read as text.
    enum Refusal: Equatable, Sendable {
        case facebook
        case instagram

        /// Plain words for the share screen. Already localised.
        var message: String {
            switch self {
            case .facebook:
                return String(localized: "Facebook does not let apps read posts. Copy the text or share a screenshot instead.")
            case .instagram:
                return String(localized: "Instagram does not let apps read posts. Copy the text or share a screenshot instead.")
            }
        }
    }

    /// Why `link` is not kept, or nil when it can be saved as a link waiting. Said at once in the share screen,
    /// so a link that is sure to fail is not left on the list. Facebook is DRCore's `LinkKind.facebook` (it knows
    /// the short-link hosts too). Instagram is `unsupported` there, so it is named here by host.
    static func refusal(for link: String) -> Refusal? {
        if let url = URL(string: link), LinkKind.classify(url) == .facebook { return .facebook }
        if let host = ShareText.host(of: link),
           ["instagram.com", "instagr.am"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            return .instagram
        }
        return nil
    }
}
