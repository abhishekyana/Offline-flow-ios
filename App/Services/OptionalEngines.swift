import Foundation
import OfflineFlowCore

// MARK: - Parakeet via FluidAudio (primary downloadable engine, English v1)
//
// English-only v1 makes Parakeet TDT 0.6B v3 the most attractive download:
// fast on the Neural Engine, strong English/European accuracy, batch
// transcription of 16 kHz mono Float32 — exactly our capture format.
// It does NOT cover Telugu/Hindi; that is a roadmap evaluation, not v1.
//
// TODO(integration): add the SPM dependency and replace the stub body.
//   Package: https://github.com/FluidInference/FluidAudio.git
//   Product: FluidAudio   (iOS 17+, Swift tools 6.0; check latest tag)
//   Model:   FluidInference/parakeet-tdt-0.6b-v3-coreml on Hugging Face
//            (downloaded on first use, cached; ~0.6B params, verify size)
//   Licence: SDK MIT/Apache-2.0; model card declares CC-BY-4.0 for the
//            weights (upstream nvidia/parakeet-tdt-0.6b-v3) — attribution
//            required if distributed. Verify before App Store submission.
//
//   import FluidAudio
//   let models = try await AsrModels.downloadAndLoad(version: .v3)
//   let asr = AsrManager(config: .default)
//   try await asr.initialize(models: models)
//   let result = try await asr.transcribe(samples, source: .system)
//   // result.text
//
// API names above are from the FluidAudio README/model card as of
// Dec 2026; confirm against the pinned tag, docs have drifted before.
final class ParakeetEngine: ASREngine, @unchecked Sendable {
    let kind: ASREngineKind = .parakeetFluidAudio
    private var samples: [Float] = []
    private let lock = NSLock()

    func installState() async -> ModelInstallState { .notIntegrated }

    func prepare(progress: @Sendable @escaping (Double?) -> Void) async throws {
        throw ASRError.notIntegrated(kind)
    }

    func begin(locale: Locale, onPartial: @Sendable @escaping (String) -> Void) async throws {
        throw ASRError.notIntegrated(kind)
    }

    func append(samples: [Float]) {
        lock.lock(); defer { lock.unlock() }
        self.samples.append(contentsOf: samples)
    }

    func finish() async throws -> String { throw ASRError.notIntegrated(kind) }
    func cancel() { lock.lock(); samples = []; lock.unlock() }
}

// MARK: - Whisper large-v3-turbo via WhisperKit (optional, multilingual)
//
// Kept as the multilingual escape hatch (99 languages incl. Hindi/Telugu
// in principle) and for noisy/far-field audio. Not needed for English v1,
// and the largest download, so it is off by default.
//
// TODO(integration): add the SPM dependency and replace the stub body.
//   Package: https://github.com/argmaxinc/argmax-oss-swift.git
//            (formerly argmaxinc/WhisperKit; old URL redirects)
//   Product: WhisperKit   (iOS 16+/macOS 14+, check latest tag)
//   Model:   argmaxinc/whisperkit-coreml on Hugging Face; recommended
//            variant "large-v3-v20240930_626MB" (compressed turbo).
//            Full-precision turbo CoreML builds are ~1.6 GB.
//   Licence: WhisperKit MIT; Whisper weights MIT. Verify at pin time.
//
//   import WhisperKit
//   let config = WhisperKitConfig(model: "large-v3-v20240930_626MB")
//   let pipe = try await WhisperKit(config)
//   let results = try await pipe.transcribe(audioArray: samples)
//   // results.first?.text
//
// For streaming partials WhisperKit offers AudioStreamTranscriber;
// v1 can batch-transcribe on release of the talk button.
final class WhisperKitEngine: ASREngine, @unchecked Sendable {
    let kind: ASREngineKind = .whisperKitTurbo
    private var samples: [Float] = []
    private let lock = NSLock()

    func installState() async -> ModelInstallState { .notIntegrated }

    func prepare(progress: @Sendable @escaping (Double?) -> Void) async throws {
        throw ASRError.notIntegrated(kind)
    }

    func begin(locale: Locale, onPartial: @Sendable @escaping (String) -> Void) async throws {
        throw ASRError.notIntegrated(kind)
    }

    func append(samples: [Float]) {
        lock.lock(); defer { lock.unlock() }
        self.samples.append(contentsOf: samples)
    }

    func finish() async throws -> String { throw ASRError.notIntegrated(kind) }
    func cancel() { lock.lock(); samples = []; lock.unlock() }
}

/// Engine factory. Apple Speech requires iOS 26; on older systems the
/// downloadable engines are the fallback once integrated.
enum ASREngineFactory {
    static func make(_ kind: ASREngineKind) -> any ASREngine {
        switch kind {
        case .appleSpeech:
            if #available(iOS 26.0, *) {
                return AppleSpeechEngine()
            }
            // Deployment target is iOS 26 (assumption, see README), so
            // this branch only matters if the target is lowered.
            return ParakeetEngine()
        case .parakeetFluidAudio:
            return ParakeetEngine()
        case .whisperKitTurbo:
            return WhisperKitEngine()
        }
    }
}
