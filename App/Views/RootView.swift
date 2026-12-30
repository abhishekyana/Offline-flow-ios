import OfflineFlowCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.settings.hasCompletedOnboarding {
                TabView {
                    DictateView()
                        .tabItem { Label("Dictate", systemImage: "mic.fill") }
                    HistoryView()
                        .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                    DictionaryView()
                        .tabItem { Label("Dictionary", systemImage: "character.book.closed") }
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape") }
                }
            } else {
                OnboardingView()
            }
        }
    }
}
