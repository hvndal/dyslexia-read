import UIKit
import UniformTypeIdentifiers
import DRCore

/// "Send to reader". Takes text, an image of text, or a post that carries text, and puts it in the shared
/// inbox for the app. Nothing here uses the network. Static screen, no animation, theme-matched colours.
/// Written without Xcode, so unverified until the CI build.
final class ShareViewController: UIViewController {
    private let messageLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private var started = false

    // Same values as DRCore's cream and softDark themes: never pure white or black.
    private static let lightBackground = UIColor(red: 0xF8 / 255.0, green: 0xF4 / 255.0, blue: 0xEA / 255.0, alpha: 1)
    private static let darkBackground = UIColor(red: 0x22 / 255.0, green: 0x22 / 255.0, blue: 0x22 / 255.0, alpha: 1)
    private static let lightText = UIColor(red: 0x1F / 255.0, green: 0x1F / 255.0, blue: 0x1F / 255.0, alpha: 1)
    private static let darkText = UIColor(red: 0xD4 / 255.0, green: 0xD4 / 255.0, blue: 0xD4 / 255.0, alpha: 1)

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
        case .linkOnly:
            showProblem(String(localized: "Links need the text. Copy the post text and share that."))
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
        let message = String(localized: "Saved. Open the app to read.")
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
