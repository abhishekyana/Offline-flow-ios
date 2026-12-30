import AVFoundation
import Foundation
import OfflineFlowCore
import Speech

/// Default engine: Apple `SpeechAnalyzer` + `SpeechTranscriber` (iOS 26).
///
/// Why default: zero download (system-managed model asset, shared between
/// apps), fully on-device, strong English accuracy, streaming volatile
/// results. English-only v1 means its locale list is not a limitation.
///
/// VERIFY IN XCODE 27 SDK (written on Linux against WWDC25 session 277 and
/// Apple's published Speech framework reference; preset names changed
/// during the iOS 26 beta cycle, e.g. `.offlineTranscription` ->
/// `.transcription`, `.progressiveLiveTranscription` ->
/// `.progressiveTranscription`):
/// - `SpeechTranscriber.isAvailable`, `.supportedLocale(equivalentTo:)`
/// - `AssetInventory.assetInstallationRequest(supporting:)` /
///   `downloadAndInstall()`
/// - `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`
/// - `AnalyzerInput(buffer:)`, `analyzer.start(inputSequence:)`,
///   `analyzer.finalizeAndFinishThroughEndOfInput()`
/// - `result.text` (AttributedString), `result.isFinal`
@available(iOS 26.0, *)
final class AppleSpeechEngine: ASREngine, @unchecked Sendable {
    let kind: ASREngineKind = .appleSpeech

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<String, Error>?
    private var analyzerFormat: AVAudioFormat?
    private let lock = NSLock()
    private var pendingSamples: [Float] = []

    func installState() async -> ModelInstallState {
        guard SpeechTranscriber.isAvailable else {
            return .unavailable(reason: "This device cannot run Apple's SpeechTranscriber. Try Parakeet or Whisper.")
        }
        return .installed // System asset; installed on demand in prepare().
    }

    func prepare(progress: @Sendable @escaping (Double?) -> Void) async throws {
        // Locale asset is requested in begin(), where the locale is known.
        progress(1)
    }

    func begin(locale: Locale, onPartial: @Sendable @escaping (String) -> Void) async throws {
        guard SpeechTranscriber.isAvailable else {
            throw ASRError.notAvailable("Apple SpeechTranscriber is not available on this device.")
        }
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw ASRError.notAvailable("Apple Speech does not support \(locale.identifier) yet.")
        }

        let transcriber = SpeechTranscriber(
            locale: supported,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )
        self.transcriber = transcriber

        // One-time system model download for this locale, if needed.
        // This is the only network activity associated with this engine,
        // it is performed by iOS, and dictation itself is offline.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        self.analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])

        // Collect results concurrently; final segments accumulate,
        // volatile segments replace the live tail for display only.
        resultsTask = Task {
            var finalText = ""
            for try await result in transcriber.results {
                let segment = String(result.text.characters)
                if result.isFinal {
                    finalText += segment
                    onPartial(finalText)
                } else {
                    onPartial(finalText + segment)
                }
            }
            return finalText.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        inputContinuation = continuation
        try await analyzer.start(inputSequence: stream)

        // Flush anything captured while the model was loading.
        lock.lock()
        let queued = pendingSamples
        pendingSamples = []
        lock.unlock()
        if !queued.isEmpty { append(samples: queued) }
    }

    func append(samples: [Float]) {
        lock.lock()
        guard let continuation = inputContinuation, let format = analyzerFormat else {
            pendingSamples.append(contentsOf: samples)
            lock.unlock()
            return
        }
        lock.unlock()

        guard let buffer = Self.makeBuffer(samples: samples, format: format) else { return }
        continuation.yield(AnalyzerInput(buffer: buffer))
    }

    func finish() async throws -> String {
        guard let analyzer, let resultsTask else {
            throw ASRError.transcriptionFailed("Session was not started.")
        }
        inputContinuation?.finish()
        inputContinuation = nil
        // Without this, the tail of the utterance is lost and the
        // results stream never ends.
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        let text = try await resultsTask.value
        cleanup()
        return text
    }

    func cancel() {
        inputContinuation?.finish()
        inputContinuation = nil
        resultsTask?.cancel()
        if let analyzer {
            Task { await analyzer.cancelAndFinishNow() }
        }
        cleanup()
    }

    private func cleanup() {
        transcriber = nil
        analyzer = nil
        resultsTask = nil
        analyzerFormat = nil
        lock.lock()
        pendingSamples = []
        lock.unlock()
    }

    /// 16 kHz mono Float32 samples -> PCM buffer in the analyzer's
    /// preferred format (converted when they differ; the analyzer does
    /// not convert for you on iOS 26).
    private static func makeBuffer(samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let sourceFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
        ), let source = AVAudioPCMBuffer(
            pcmFormat: sourceFormat, frameCapacity: AVAudioFrameCount(samples.count)
        ) else { return nil }
        source.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { pointer in
            source.floatChannelData?[0].update(from: pointer.baseAddress!, count: samples.count)
        }
        if sourceFormat == format { return source }

        guard let converter = AVAudioConverter(from: sourceFormat, to: format) else { return nil }
        let capacity = AVAudioFrameCount(Double(samples.count) * format.sampleRate / 16_000) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var error: NSError?
        var supplied = false
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if supplied {
                outStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return source
        }
        return status == .error ? nil : output
    }
}
