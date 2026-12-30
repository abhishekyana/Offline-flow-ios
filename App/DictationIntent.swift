import AppIntents
import Foundation
import OfflineFlowCore

/// App Intent for the Action Button, Shortcuts, and Spotlight:
/// "Start dictation in Offline Flow".
///
/// VERIFY IN XCODE (iOS 27 SDK): `openAppWhenRun`, `AppShortcutsProvider`
/// registration, and Action Button assignment (Settings > Action Button
/// > Shortcut > Offline Flow). The intent only opens the app; recording
/// starts from `OfflineFlowApp.handle(url:)`-equivalent flow once the
/// app is foregrounded, because background mic capture from an intent
/// is not something to rely on.
///
/// TODO: wire `perform()` to post a notification / set a flag the app
/// observes on launch so recording starts without a second tap.
struct StartDictationIntent: AppIntent {
    static var title: LocalizedStringResource = "Start dictation"
    static var description = IntentDescription(
        "Open Offline Flow and start on-device dictation."
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        // The app checks for a fresh pending request on becoming active.
        let store = SharedStore.default()
        store.savePendingRequest(PendingDictationRequest())
        return .result()
    }
}

struct OfflineFlowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartDictationIntent(),
            phrases: [
                "Start dictation in \(.applicationName)",
                "Dictate with \(.applicationName)",
            ],
            shortTitle: "Dictate",
            systemImageName: "mic.fill"
        )
    }
}
