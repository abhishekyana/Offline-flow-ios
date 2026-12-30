import AVFoundation
import Foundation
import OfflineFlowCore

/// Microphone capture: AVAudioEngine tap -> 16 kHz mono Float32 samples.
///
/// - No audio is written to disk, ever. Samples live in memory for the
///   duration of one dictation and are handed to the ASR engine.
/// - Publishes a normalised level (0...1) for the waveform UI and runs a
///   simple energy-based endpoint detector (silence after speech) so
///   hold-to-talk can also auto-stop. `SpeechDetector` from the Speech
///   framework is the upgrade path if this proves too crude on device.
@MainActor
final class AudioCaptureService: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var level: Float = 0
    /// Rolling level history for the waveform (most recent last).
    @Published private(set) var levelHistory: [Float] = []

    /// Called on the main actor with each 16 kHz mono chunk.
    var onSamples: (([Float]) -> Void)?
    /// Called once when trailing silence suggests the user finished.
    var onEndpointDetected: (() -> Void)?

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16_000,
        channels: 1,
        interleaved: false
    )!

    private var heardSpeech = false
    private var silenceStartedAt: Date?
    /// Seconds of trailing silence before endpointing fires.
    var endpointSilenceSeconds: TimeInterval = 1.6
    private var endpointFired = false

    private var interruptionObserver: NSObjectProtocol?

    func start() throws {
        guard !isRecording else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // .playAndRecord + .defaultToSpeaker keeps background recording
            // (keyboard handoff flow) and Bluetooth headsets working.
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
        } catch {
            throw ASRError.audioSessionFailed(error.localizedDescription)
        }

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw ASRError.audioSessionFailed("Could not create 16 kHz converter from \(inputFormat)")
        }
        self.converter = converter
        heardSpeech = false
        silenceStartedAt = nil
        endpointFired = false
        levelHistory = []

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let samples = Self.convert(buffer, using: converter, to: self.targetFormat)
            guard !samples.isEmpty else { return }
            let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count))
            Task { @MainActor in
                self.handle(samples: samples, rms: rms)
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw ASRError.audioSessionFailed(error.localizedDescription)
        }
        isRecording = true
        observeInterruptions()
    }

    func stop() {
        guard isRecording else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRecording = false
        level = 0
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        // Deactivate so other apps' audio resumes promptly. Errors here
        // are non-fatal (e.g. another session is still active).
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Private

    private func handle(samples: [Float], rms: Float) {
        // Map RMS (typical speech ~0.02-0.2) to a lively 0...1 level.
        let normalised = min(1, max(0, (log10(max(rms, 0.0001)) + 3) / 2.2))
        level = normalised
        levelHistory.append(normalised)
        if levelHistory.count > 64 { levelHistory.removeFirst(levelHistory.count - 64) }

        // Energy VAD / endpointing hook.
        let speechThreshold: Float = 0.012
        if rms > speechThreshold {
            heardSpeech = true
            silenceStartedAt = nil
        } else if heardSpeech, !endpointFired {
            if silenceStartedAt == nil { silenceStartedAt = Date() }
            if let start = silenceStartedAt,
               Date().timeIntervalSince(start) >= endpointSilenceSeconds {
                endpointFired = true
                onEndpointDetected?()
            }
        }

        onSamples?(samples)
    }

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            // Phone call / alarm / Siri: stop cleanly rather than
            // recording silence and transcribing garbage.
            Task { @MainActor in
                self.stop()
                self.onEndpointDetected?()
            }
        }
    }

    private nonisolated static func convert(
        _ buffer: AVAudioPCMBuffer,
        using converter: AVAudioConverter,
        to format: AVAudioFormat
    ) -> [Float] {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            return []
        }
        var error: NSError?
        var supplied = false
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if supplied {
                outStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, let channel = output.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }
}
