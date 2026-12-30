import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @State private var step = 0
    @State private var micGranted = false
    @State private var speechGranted = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            Text("Offline Flow")
                .font(.largeTitle.bold())
            Text("Dictation that never leaves your phone.\nNo account. No cloud. No analytics.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            switch step {
            case 0:
                VStack(spacing: 12) {
                    permissionRow(
                        title: "Microphone",
                        detail: "To hear you. Audio is transcribed on-device and never saved.",
                        granted: micGranted
                    ) {
                        micGranted = await Permissions.requestMicrophone()
                    }
                    permissionRow(
                        title: "Speech recognition",
                        detail: "Apple's on-device recogniser. Works in airplane mode.",
                        granted: speechGranted
                    ) {
                        speechGranted = await Permissions.requestSpeech()
                    }
                }
                Button("Continue") { step = 1 }
                    .buttonStyle(.borderedProminent)
                    .disabled(!micGranted)
            case 1:
                VStack(alignment: .leading, spacing: 12) {
                    Text("Add the keyboard").font(.headline)
                    Text("Settings → General → Keyboard → Keyboards → Add New Keyboard → Offline Flow. Then tap Offline Flow and turn on Allow Full Access, so the keyboard can hand dictation to this app and insert the result. Full Access is not used for networking — this app makes no network calls while dictating.")
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                Button("Start dictating") {
                    appState.settings.hasCompletedOnboarding = true
                }
                .buttonStyle(.borderedProminent)
            default:
                EmptyView()
            }
            Spacer()
        }
        .padding()
    }

    private func permissionRow(
        title: String,
        detail: String,
        granted: Bool,
        action: @escaping () async -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Allow") { Task { await action() } }
                    .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}
