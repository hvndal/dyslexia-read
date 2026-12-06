import UIKit
import UniformTypeIdentifiers
import DRCore

/// "Send to reader". Takes text, an image of text, or a web link, and puts it in the shared inbox for the app.
/// A link is saved as a link waiting: the app fetches it only when the person taps "Fetch text (online)", never
/// from here. Nothing in this extension uses the network. Static screen, no animation, theme-matched colours.
/// Written without Xcode, so unverified until the CI build.
final class ShareViewController: UIViewController {
    private let messageLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private var started = false

    // The colours come from DRCore's default light page (Cream white) and its Soft dark page, so they cannot
    // drift from the app: never pure white or black. This target cannot see the app's own `UIColor(hex:)`.
    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
    private static let lightBackground = color(Theme.creamWhite.bg)
    private static let darkBackground = color(Theme.softDark.bg)
    private static let lightText = color(Theme.creamWhite.text)
    private static let darkText = color(Theme.softDark.text)

    private static let background = UIColor { traits in
        traits.userInterfaceStyle == .dark ? ShareViewController.darkBackground : ShareViewController.lightBackground
    }
    private static let textColor = UIColor { traits in
        traits.userInterfaceStyle == .dark ? ShareViewController.darkText : ShareViewController.lightText
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        UIView.setAnimationsEnabled(false)
        view.backgroundColor = Self.background

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.font = UIFont.preferredFont(forTextStyle: .title3)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = Self.textColor
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.text = String(localized: "Reading the text.")
        view.addSubview(messageLabel)

        var configuration = UIButton.Configuration.plain()
        configuration.title = String(localized: "Done")
        configuration.baseForegroundColor = Self.textColor
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24)
        doneButton.configuration = configuration
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        doneButton.isHidden = true
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        view.addSubview(doneButton)

        NSLayoutConstraint.activate([
            messageLabel.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 8),
            messageLabel.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -8),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -24),
            doneButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            doneButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            doneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        Task { [weak self] in
            let found = await ShareLoader.load(from: providers)
            self?.finish(with: found)
        }
    }

    // MARK: Result

    private func finish(with found: ShareLoader.Found) {
        switch found {
        case .text(let title, let body):
            save(title: title, body: body)
        case .link(let link):
            saveLink(link)
        case .nothing:
            showProblem(String(localized: "No text found. Share text, or a picture of text."))
        }
    }

    private func save(title: String, body: String) {
        guard let directory = SharedInbox.appGroupDirectory() else {
            showProblem(String(localized: "Could not save. Open the app once and try again."))
            return
        }
        do {
            try SharedInbox(directory: directory).add(InboxItem(title: title, text: body))
        } catch SharedInboxError.tooLarge {
            showProblem(String(localized: "That text is too long to save."))
            return
        } catch {
            showProblem(String(localized: "Could not save. Open the app once and try again."))
            return
        }
        if Self.freeSharesUsedUp {
            // Still saved, so nothing is lost. Said plainly, once, with no pressure.
            finishSaved(String(localized: "Saved. Shared texts after the first 3 open with Lagom Plus."))
        } else {
            finishSaved(String(localized: "Saved. Open the app to read."))
        }
    }

    /// True when Lagom Plus is not unlocked and the 3 free shared texts are used. Read from the values the app keeps
    /// in the App Group (PlusAccess.swift in the app: "lagom.plus.unlocked.v1", "lagom.shared.freeUsed.v1").
    /// Only changes the wording here; the app decides what opens.
    private static var freeSharesUsedUp: Bool {
        guard let group = UserDefaults(suiteName: SharedInbox.appGroupID) else { return false }
        if group.bool(forKey: "lagom.plus.unlocked.v1") { return false }
        return group.integer(forKey: "lagom.shared.freeUsed.v1") >= 3
    }

    /// A link and nothing to read. It is saved as a link waiting. Nothing is fetched here: the person taps
    /// "Fetch text (online)" in the app when they want the text.
    private func saveLink(_ link: String) {
        // Facebook and Instagram do not let apps read posts. Say so now, rather than keep a link that cannot work.
        if let refusal = ShareLinkRules.refusal(for: link) {
            showProblem(refusal.message)
            return
        }
        guard let directory = SharedInbox.appGroupDirectory() else {
            showProblem(String(localized: "Could not save. Open the app once and try again."))
            return
        }
        do {
            try SharedInbox(directory: directory).add(InboxItem(link: link))
        } catch {
            showProblem(String(localized: "Could not save. Open the app once and try again."))
            return
        }
        finishSaved(String(localized: "Saved the link. Open the app and tap Fetch text."))
    }

    private func finishSaved(_ message: String) {
        show(message)
        // Calm confirmation, then close. No animation anywhere.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
        }
    }

    private func showProblem(_ message: String) {
        show(message)
        doneButton.isHidden = false
    }

    private func show(_ message: String) {
        messageLabel.text = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    @objc private func doneTapped() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
