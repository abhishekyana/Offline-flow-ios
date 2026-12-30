import OfflineFlowCore
import SwiftUI

/// Developer self-test: read a known English phrase, get word error
/// rate for the raw transcript plus transcribe/cleanup latency.
/// Use it to compare Apple Speech vs Parakeet vs Whisper on your own
/// voice, in your own rooms, instead of trusting public benchmarks.
struct SelfTestView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var coordinator: DictationCoordinator
    @State private var selectedPhrase: String?

    static let phrases = [
        "The meeting moved to Thursday afternoon at three thirty",
        "Please send the quarterly report to the finance team",
        "I need to book a flight to Dallas for the wedding",
        "The new model runs entirely on the phone without a network",
        "Remind me to call the venue about the outdoor decoration",
    ]

    var body: some View {
        List {
            Section {
                Text("Pick a phrase, read it aloud with the button below, and compare engines. Lower WER is better.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(Self.phrases, id: \.self) { phrase in
                    Button {
                        selectedPhrase = phrase
                        coordinator.reset()
                    } label: {
                        HStack {
                            Text(phrase).foregroundStyle(.primary)
                            Spacer()
                            if selectedPhrase == phrase {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } header: {
                Text("Engine: \(appState.settings.engine.displayName)")
            }

            if let phrase = selectedPhrase {
                Section("Read this") {
                    Text(phrase).font(.title3)
                    Button(coordinator.phase == .recording ? "Stop" : "Start recording") {
                        Task {
                            if coordinator.phase == .recording {
                                await coordinator.stop(appState: appState)
                            } else {
                                await coordinator.start(appState: appState)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    if case .done(let cleaned) = coordinator.phase {
                        let rawWER = WordErrorRate.compute(
                            reference: phrase, hypothesis: coordinator.lastRawText)
                        let cleanedWER = WordErrorRate.compute(
                            reference: phrase, hypothesis: cleaned)
                        LabeledContent("Heard", value: coordinator.lastRawText)
                        LabeledContent("Raw WER", value: String(format: "%.1f%%", rawWER * 100))
                        LabeledContent("Cleaned WER", value: String(format: "%.1f%%", cleanedWER * 100))
                        if let ms = coordinator.lastTranscribeMilliseconds {
                            LabeledContent("Transcribe latency", value: "\(ms) ms")
                        }
                        if let ms = coordinator.lastCleanupMilliseconds {
                            LabeledContent("Cleanup latency", value: "\(ms) ms")
                        }
                    }
                    if case .failed(let message) = coordinator.phase {
                        Text(message).foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle("WER self-test")
    }
}
