import OfflineFlowCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var engineStates: [ASREngineKind: ModelInstallState] = [:]
    @State private var confirmDeleteAll = false

    private let polisher = FoundationModelsCleaner()

    var body: some View {
        NavigationStack {
            Form {
                Section("Speech engine") {
                    ForEach(ASREngineKind.allCases, id: \.self) { kind in
                        Button {
                            appState.settings.engine = kind
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(kind.displayName).foregroundStyle(.primary)
                                    Text(stateDescription(kind))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if appState.settings.engine == kind {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                    Text("Apple Speech needs no download. Parakeet is the fast English download. Whisper is the optional multilingual download. Downloads happen once, only when you tap; dictation itself is always offline.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Cleanup") {
                    Picker("Level", selection: $appState.settings.cleanupLevel) {
                        ForEach(CleanupLevel.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    Text(appState.settings.cleanupLevel.summary)
                        .font(.caption).foregroundStyle(.secondary)
                    if polisher.isAvailable {
                        Label("Apple Intelligence cleanup available on this iPhone",
                              systemImage: "checkmark.circle.fill")
                            .font(.caption).foregroundStyle(.green)
                    } else {
                        Label(polisher.unavailableReason, systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section("Language") {
                    // English-only v1. Locale is stored so adding
                    // languages later is a settings change, not a refactor.
                    LabeledContent("Dictation language", value: "English (US)")
                    Text("Other languages, including Telugu/Hindi code-switching, are a later evaluation, not v1.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Developer") {
                    NavigationLink("WER self-test") { SelfTestView() }
                    LabeledContent("App Group container",
                                   value: appState.store.isUsingAppGroup ? "Connected" : "Not entitled yet")
                    Text("Raw vs cleaned text and latency are shown after every dictation. Engine and cleanup pickers above are the developer controls; there is no hidden debug menu.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Privacy") {
                    Toggle("Save history on this phone", isOn: $appState.settings.saveHistory)
                    NavigationLink("How your data is handled") { PrivacyView() }
                    Button("Delete history", role: .destructive) {
                        appState.deleteHistory()
                    }
                    Button("Delete everything", role: .destructive) {
                        confirmDeleteAll = true
                    }
                }
            }
            .navigationTitle("Settings")
            .task { await refreshEngineStates() }
            .confirmationDialog(
                "Delete history, dictionary, snippets and settings from this phone?",
                isPresented: $confirmDeleteAll,
                titleVisibility: .visible
            ) {
                Button("Delete everything", role: .destructive) {
                    appState.deleteEverything()
                }
            }
        }
    }

    private func stateDescription(_ kind: ASREngineKind) -> String {
        switch engineStates[kind] {
        case .installed: return kind == .appleSpeech ? "Built into iOS, on-device" : "Downloaded, ready offline"
        case .notDownloaded: return "Not downloaded yet"
        case .downloading(let progress): return "Downloading… \(Int(progress * 100))%"
        case .unavailable(let reason): return reason
        case .notIntegrated: return "Not linked in this build yet (see README)"
        case nil: return "Checking…"
        }
    }

    private func refreshEngineStates() async {
        for kind in ASREngineKind.allCases {
            engineStates[kind] = await ASREngineFactory.make(kind).installState()
        }
    }
}

struct PrivacyView: View {
    var body: some View {
        List {
            Section("What happens to your voice") {
                Text("Audio is captured in memory, transcribed by a model running on this iPhone, cleaned up on this iPhone, and then discarded. Audio is never saved and never sent anywhere.")
                Text("There is no account, no analytics, no advertising SDK, and no network call in the dictation path. The only possible network activity is a one-time model download that you explicitly start in Settings, plus iOS downloading Apple's speech asset for your language.")
            }
            Section("What is stored") {
                Text("Transcript history (optional, capped, deletable), your dictionary, your snippets, and settings — in the app's shared container on this phone, so the keyboard can insert text. Deleting the app deletes all of it.")
            }
            Section("Keyboard Full Access") {
                Text("iOS keyboards cannot use the microphone. Full Access lets the Offline Flow keyboard open this app to record, read the finished text from the shared container, and insert it. It is not used to send keystrokes anywhere; this app has no server to send them to.")
            }
        }
        .navigationTitle("Privacy")
    }
}
