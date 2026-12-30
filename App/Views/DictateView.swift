import OfflineFlowCore
import SwiftUI
import UIKit

struct DictateView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var coordinator: DictationCoordinator
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                statusText
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 40)

                WaveformView(levels: coordinator.audio.levelHistory,
                             isRecording: coordinator.phase == .recording)
                    .frame(height: 72)

                transcriptArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding()
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))

                if case .done(let text) = coordinator.phase, !text.isEmpty {
                    HStack {
                        Button {
                            UIPasteboard.general.string = text
                            copied = true
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                        ShareLink(item: text) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                talkButton
            }
            .padding()
            .navigationTitle("Dictate")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Cleanup", selection: $appState.settings.cleanupLevel) {
                        ForEach(CleanupLevel.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch coordinator.phase {
        case .idle:
            Text("Hold the button and speak. Everything stays on this phone.")
        case .preparing(let message):
            Text(message)
        case .recording:
            Text("Listening… release to finish, or pause and it will stop itself.")
        case .transcribing:
            Text("Transcribing on-device…")
        case .cleaning:
            Text("Cleaning up…")
        case .done:
            Text(coordinator.pendingRequestID == nil
                 ? "Done. Copy it, or use the keyboard in any app."
                 : "Done. Swipe back to your app and the keyboard will insert it.")
        case .failed(let message):
            Text(message).foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var transcriptArea: some View {
        switch coordinator.phase {
        case .recording, .transcribing, .cleaning:
            Text(coordinator.partialText.isEmpty ? "…" : coordinator.partialText)
                .font(.title3)
        case .done(let text):
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(text).font(.title3)
                    // Developer comparison: what the engine heard vs
                    // what cleanup produced, plus latency. Personal-use
                    // build, so this is always visible, not hidden.
                    if !coordinator.lastRawText.isEmpty,
                       coordinator.lastRawText != text {
                        Divider()
                        Text("Raw: \(coordinator.lastRawText)")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let ms = coordinator.lastTranscribeMilliseconds {
                        Text("Transcribe \(ms) ms · cleanup \(coordinator.lastCleanupMilliseconds ?? 0) ms · audio \(String(format: "%.1f", coordinator.lastAudioSeconds ?? 0))s")
                            .font(.caption.monospaced())
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .failed(let message):
            Text(message).foregroundStyle(.red)
        case .idle, .preparing:
            Text("Your words will appear here.")
                .foregroundStyle(.secondary)
        }
    }

    /// Hold-to-talk, Wispr-style. A plain tap also works: press starts,
    /// release stops. Minimum-duration guard avoids accidental taps
    /// transcribing silence.
    private var talkButton: some View {
        let recording = coordinator.phase == .recording
        return Circle()
            .fill(recording ? Color.red : Color.accentColor)
            .frame(width: 88, height: 88)
            .overlay {
                Image(systemName: recording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
            }
            .scaleEffect(recording ? 1.08 : 1)
            .animation(.easeInOut(duration: 0.15), value: recording)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if coordinator.phase == .idle || isDoneOrFailed {
                            copied = false
                            Task { await coordinator.start(appState: appState) }
                        }
                    }
                    .onEnded { _ in
                        if coordinator.phase == .recording {
                            Task { await coordinator.stop(appState: appState) }
                        }
                    }
            )
            .accessibilityLabel(recording ? "Stop dictation" : "Hold to dictate")
    }

    private var isDoneOrFailed: Bool {
        switch coordinator.phase {
        case .done, .failed: return true
        default: return false
        }
    }
}

struct WaveformView: View {
    var levels: [Float]
    var isRecording: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<48, id: \.self) { index in
                let level = index < levels.count ? levels[levels.count - 1 - index] : 0.04
                Capsule()
                    .fill(isRecording ? Color.accentColor : Color.secondary.opacity(0.4))
                    .frame(width: 4, height: max(4, CGFloat(level) * 68))
            }
        }
        .animation(.linear(duration: 0.08), value: levels)
    }
}
