// DictionaryLookup.swift
// "Look up" on the Word card (CONTRACT-R4 section 4): the iPhone's own offline dictionary,
// `UIReferenceLibraryViewController`. Like the file importer and the share sheet, it is an allowed system
// presentation. It is presented without animation (`animated: false`; the app also turns UIView animations off), as a
// form sheet so an iPad needs no popover anchor, from the top-most view controller of the key window.
//
// The button is only shown when `dictionaryHasDefinition(forTerm:)` says the installed dictionaries know the word.
// That check is made once, when the card opens (`WordCardState.canLookUp`), never while drawing. No network: the
// system dictionaries are on the phone (a person may download more in iOS Settings; this app never does).
//
// App-target code (UIKit): written for the iOS 17 SDK, unverified until macOS CI.

import UIKit

@MainActor
enum DictionaryLookup {
    /// True when an installed dictionary has an entry for `term`. Empty terms never do.
    static func hasDefinition(_ term: String) -> Bool {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: trimmed)
    }

    /// Shows the dictionary entry for `term`. Returns false when there is nothing to present from (no key window).
    @discardableResult
    static func present(_ term: String) -> Bool {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let host = topViewController() else { return false }
        let controller = UIReferenceLibraryViewController(term: trimmed)
        controller.modalPresentationStyle = .formSheet
        host.present(controller, animated: false, completion: nil)
        return true
    }

    /// The view controller on top of the key window of the foreground scene.
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let scene = active else { return nil }
        let window = scene.windows.first { $0.isKeyWindow } ?? scene.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed {
            top = next
        }
        return top
    }
}
