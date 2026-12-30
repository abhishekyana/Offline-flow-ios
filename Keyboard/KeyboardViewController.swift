import OfflineFlowCore
import SwiftUI
import UIKit

/// Minimal dictation keyboard.
///
/// Reality check (see README): iOS keyboard extensions cannot access the
/// microphone. So the mic button writes a pending request to the App
/// Group container and opens the host app, which records + transcribes
/// on-device. When the user returns, `viewWillAppear` finds the pending
/// result and inserts it. Snippets/dictionary entries insert directly.
///
/// Requires Full Access (RequestsOpenAccess) for the shared container
/// and for opening the host app. Without it, the keyboard still types
/// basic keys but cannot dictate or read snippets.
final class KeyboardViewController: UIInputViewController {
    private let store = SharedStore.default()
    private var hostingController: UIHostingController<KeyboardView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        let view = KeyboardView(
            hasFullAccess: hasFullAccess,
            needsGlobeKey: needsInputModeSwitchKey,
            snippets: hasFullAccess ? store.loadSnippets() : [],
            dictionary: hasFullAccess ? store.loadDictionary() : [],
            onMic: { [weak self] in self?.startDictation() },
            onInsert: { [weak self] text in
                self?.textDocumentProxy.insertText(text)
            },
            onDelete: { [weak self] in
                self?.textDocumentProxy.deleteBackward()
            },
            onNextKeyboard: { [weak self] in
                self?.advanceToNextInputMode()
            }
        )
        let hosting = UIHostingController(rootView: view)
        hosting.view.backgroundColor = .clear
        addChild(hosting)
        self.view.addSubview(hosting.view)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: self.view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            hosting.view.heightAnchor.constraint(equalToConstant: 260),
        ])
        hosting.didMove(toParent: self)
        hostingController = hosting
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        insertPendingResultIfAny()
    }

    /// Insert-on-return: the host app wrote the cleaned transcript to
    /// the shared container while the user was away.
    private func insertPendingResultIfAny() {
        guard hasFullAccess, let result = store.loadPendingResult() else { return }
        textDocumentProxy.insertText(result.text)
        store.clearPendingResult()
    }

    private func startDictation() {
        guard hasFullAccess else { return }
        let request = PendingDictationRequest()
        store.savePendingRequest(request)
        let urlString = "\(OfflineFlowConfig.urlScheme)://\(OfflineFlowConfig.dictateURLHost)?request=\(request.id.uuidString)"
        guard let url = URL(string: urlString) else { return }
        // VERIFY ON DEVICE: extensionContext.open from a keyboard
        // extension requires Full Access and has changed behaviour
        // across iOS versions. If it no-ops on iOS 27, the fallback is
        // instructing the user to tap the Offline Flow notification /
        // app icon, or using the Action Button intent. Do NOT use the
        // responder-chain openURL hack in a build you care about
        // keeping; it is private-API-adjacent and review-risky.
        extensionContext?.open(url, completionHandler: nil)
    }
}
