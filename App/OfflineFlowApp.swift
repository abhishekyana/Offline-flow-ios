import OfflineFlowCore
import SwiftUI

@main
struct OfflineFlowApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var coordinator = DictationCoordinator()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(coordinator)
                .onOpenURL { url in
                    handle(url: url)
                }
        }
    }

    /// Keyboard handoff: offlineflow://dictate?request=<uuid>
    /// Starts recording immediately; the result is written to the App
    /// Group container for the keyboard to insert on return.
    private func handle(url: URL) {
        guard url.scheme == OfflineFlowConfig.urlScheme,
              url.host == OfflineFlowConfig.dictateURLHost else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let raw = components?.queryItems?.first(where: { $0.name == "request" })?.value,
           let id = UUID(uuidString: raw) {
            coordinator.pendingRequestID = id
        } else if let request = appState.store.loadPendingRequest() {
            coordinator.pendingRequestID = request.id
        }
        Task { await coordinator.start(appState: appState) }
    }
}
