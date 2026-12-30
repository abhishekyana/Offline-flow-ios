import Foundation

/// Errors surfaced by any speech engine, in user-presentable form.
public enum ASRError: Error, LocalizedError, Sendable {
    case notAvailable(String)
    case modelNotDownloaded(ASREngineKind)
    case notIntegrated(ASREngineKind)
    case permissionDenied
    case audioSessionFailed(String)
    case transcriptionFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notAvailable(let reason): return reason
        case .modelNotDownloaded(let kind): return "\(kind.displayName) needs a one-time download first."
        case .notIntegrated(let kind): return "\(kind.displayName) is not linked in this build yet."
        case .permissionDenied: return "Microphone or speech permission was denied."
        case .audioSessionFailed(let detail): return "Audio session failed: \(detail)"
        case .transcriptionFailed(let detail): return "Transcription failed: \(detail)"
        case .cancelled: return "Dictation cancelled."
        }
    }
}

/// One dictation session against an on-device speech engine.
///
/// Audio is always 16 kHz mono Float32 in [-1, 1] — the common denominator
/// of Apple Speech, WhisperKit and FluidAudio/Parakeet. Engines that want
/// another format convert internally. No engine may make a network call
/// during a session; model downloads happen only in `prepare()`.
public protocol ASREngine: AnyObject, Sendable {
    var kind: ASREngineKind { get }

    /// Cheap, synchronous-ish availability check for UI state.
    func installState() async -> ModelInstallState

    /// Download/install model assets if needed. This is the ONLY place a
    /// network call is allowed, and only after explicit user action.
    /// `progress` is 0...1, or nil when indeterminate.
    func prepare(progress: @Sendable @escaping (Double?) -> Void) async throws

    /// Begin a session. `onPartial` receives volatile (may-change) text
    /// for live display; it is never inserted into other apps.
    func begin(locale: Locale, onPartial: @Sendable @escaping (String) -> Void) async throws

    /// Feed a chunk of 16 kHz mono samples. Called from the audio tap;
    /// implementations must not block.
    func append(samples: [Float])

    /// Stop and return the final transcript.
    func finish() async throws -> String

    /// Abandon the session, discarding audio and partial results.
    func cancel()
}

public extension ASREngine {
    func prepare() async throws {
        try await prepare(progress: { _ in })
    }
}
