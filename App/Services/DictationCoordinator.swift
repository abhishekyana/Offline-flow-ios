import Foundation
import OfflineFlowCore

/// Orchestrates one dictation: capture -> ASR -> rules cleanup ->
/// optional Foundation Models polish -> history / keyboard handoff.
///
/// State machine is intentionally small and explicit; the UI renders
/// `phase` and never talks to engines directly.
@MainActor
final class DictationCoordinator: ObservableObject {
    enum Phase: Equatable {
        case idle
        case preparing(String)
        case recording
        case transcribing
        case cleaning
        case done(String)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var partialText: String = ""
    @Published private(set) var lastRawText: String = ""
    /// Developer metrics for the last dictation (personal-use build:
    /// these are shown in the UI so engines can be compared honestly).
    @Published private(set) var lastTranscribeMilliseconds: Int?
    @Published private(set) var lastCleanupMilliseconds: Int?
    @Published private(set) var lastAudioSeconds: Double?

    let audio = AudioCaptureService()
    private let cleanup = CleanupEngine()
    private let polisher = FoundationModelsCleaner()
    private var engine: (any ASREngine)?
    private var startedAt: Date?
    /// Set when dictation was triggered from the keyboard; the result is
    /// written to the shared container for the keyboard to insert.
    var pendingRequestID: UUID?

    var isBusy: Bool {
        switch phase {
        case .preparing, .recording, .transcribing, .cleaning: return true
        case .idle, .done, .failed: return false
        }
    }

    func start(appState: AppState) async {
        guard !isBusy else { return }
        partialText = ""
        lastRawText = ""

        guard await Permissions.requestMicrophone() else {
            phase = .failed("Microphone permission denied. Enable it in Settings > Privacy.")
            return
        }
        _ = await Permissions.requestSpeech()

        let engine = ASREngineFactory.make(appState.settings.engine)
        self.engine = engine
        phase = .preparing("Preparing \(appState.settings.engine.displayName)…")

        do {
            try await engine.prepare()
            try await engine.begin(
                locale: Locale(identifier: appState.settings.localeIdentifier)
            ) { [weak self] partial in
                Task { @MainActor in self?.partialText = partial }
            }
        } catch {
            phase = .failed(error.localizedDescription)
            self.engine = nil
            return
        }

        audio.onSamples = { [weak engine] samples in
            engine?.append(samples: samples)
        }
        audio.onEndpointDetected = { [weak self] in
            guard let self, self.phase == .recording else { return }
            Task { await self.stop(appState: appState) }
        }

        do {
            try audio.start()
        } catch {
            engine.cancel()
            phase = .failed(error.localizedDescription)
            self.engine = nil
            return
        }
        startedAt = Date()
        phase = .recording
    }

    func stop(appState: AppState) async {
        guard phase == .recording, let engine else { return }
        audio.stop()
        phase = .transcribing
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? 0

        do {
            let transcribeStart = Date()
            let raw = try await engine.finish()
            lastTranscribeMilliseconds = Int(Date().timeIntervalSince(transcribeStart) * 1000)
            lastAudioSeconds = duration
            lastRawText = raw
            phase = .cleaning

            let ruled = cleanup.clean(
                raw,
                level: appState.settings.cleanupLevel,
                dictionary: appState.dictionary,
                snippets: appState.snippets
            )
            let cleanupStart = Date()
            let polished = await polisher.polish(ruled, level: appState.settings.cleanupLevel)
            lastCleanupMilliseconds = Int(Date().timeIntervalSince(cleanupStart) * 1000)
            // Re-apply dictionary after the LLM pass in case it
            // "corrected" a name back to the common spelling.
            let final = cleanup.clean(
                polished,
                level: .verbatim,
                dictionary: appState.dictionary,
                snippets: []
            )

            appState.record(TranscriptRecord(
                rawText: raw,
                cleanedText: final,
                engine: appState.settings.engine,
                cleanupLevel: appState.settings.cleanupLevel,
                durationSeconds: duration
            ))

            if let pendingRequestID {
                appState.store.savePendingResult(PendingDictationResult(
                    requestID: pendingRequestID, text: final
                ))
                appState.store.clearPendingRequest()
                self.pendingRequestID = nil
            }

            partialText = ""
            phase = .done(final)
        } catch {
            phase = .failed(error.localizedDescription)
        }
        self.engine = nil
    }

    func cancel() {
        audio.stop()
        engine?.cancel()
        engine = nil
        partialText = ""
        phase = .idle
    }

    func reset() {
        if !isBusy { phase = .idle }
    }
}
