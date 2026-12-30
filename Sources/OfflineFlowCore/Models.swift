import Foundation

/// Single source of truth for identifiers shared by the host app and the
/// keyboard extension. Change the App Group + bundle-id prefix before
/// creating the Xcode targets, and keep entitlements in sync.
public enum OfflineFlowConfig {
    /// TODO(AY): replace `com.ay` with your own reverse-DNS prefix.
    public static let appGroupID = "group.com.ay.offlineflow"
    public static let urlScheme = "offlineflow"
    public static let dictateURLHost = "dictate"
}

public enum CleanupLevel: String, Codable, CaseIterable, Sendable {
    /// Trim + user dictionary/snippets only. No filler removal, no
    /// punctuation or capitalisation changes.
    case verbatim
    /// Deterministic rules, then a light Foundation Models rewrite if
    /// Apple Intelligence is available.
    case light
    /// Deterministic rules, then a stronger rewrite (paragraphs, lists)
    /// if available. Rules-only output is identical to `.light`.
    case medium

    public var displayName: String {
        switch self {
        case .verbatim: return "Verbatim"
        case .light: return "Light"
        case .medium: return "Medium"
        }
    }

    public var summary: String {
        switch self {
        case .verbatim: return "Exactly what the recogniser heard, plus your dictionary and snippets."
        case .light: return "Removes fillers, fixes punctuation and capitalisation, keeps your wording."
        case .medium: return "Light cleanup plus paragraphing and list formatting. Never adds facts."
        }
    }
}

public enum ASREngineKind: String, Codable, CaseIterable, Sendable {
    case appleSpeech
    case whisperKitTurbo
    case parakeetFluidAudio

    public var displayName: String {
        switch self {
        case .appleSpeech: return "Apple Speech (built in)"
        case .whisperKitTurbo: return "Whisper large-v3-turbo (download)"
        case .parakeetFluidAudio: return "Parakeet TDT 0.6B v3 (download)"
        }
    }

    public var isDefault: Bool { self == .appleSpeech }
    public var requiresDownload: Bool { self != .appleSpeech }
}

public enum ModelInstallState: Equatable, Sendable {
    case notDownloaded
    case downloading(progress: Double)
    case installed
    case unavailable(reason: String)
    /// Stub engines report this until their SPM dependency is linked.
    case notIntegrated
}

public struct DictionaryEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// What the recogniser tends to hear, e.g. "kruthi".
    public var spoken: String
    /// What should be written, e.g. "Kruthi".
    public var replacement: String

    public init(id: UUID = UUID(), spoken: String, replacement: String) {
        self.id = id
        self.spoken = spoken
        self.replacement = replacement
    }
}

public struct Snippet: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// Spoken trigger phrase, e.g. "my email".
    public var trigger: String
    /// Text inserted instead, e.g. an email address or a sign-off.
    public var expansion: String

    public init(id: UUID = UUID(), trigger: String, expansion: String) {
        self.id = id
        self.trigger = trigger
        self.expansion = expansion
    }
}

public struct TranscriptRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var rawText: String
    public var cleanedText: String
    public var engine: ASREngineKind
    public var cleanupLevel: CleanupLevel
    public var durationSeconds: Double

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        rawText: String,
        cleanedText: String,
        engine: ASREngineKind,
        cleanupLevel: CleanupLevel,
        durationSeconds: Double
    ) {
        self.id = id
        self.createdAt = createdAt
        self.rawText = rawText
        self.cleanedText = cleanedText
        self.engine = engine
        self.cleanupLevel = cleanupLevel
        self.durationSeconds = durationSeconds
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var cleanupLevel: CleanupLevel
    public var engine: ASREngineKind
    public var localeIdentifier: String
    public var saveHistory: Bool
    public var hasCompletedOnboarding: Bool

    public init(
        cleanupLevel: CleanupLevel = .light,
        engine: ASREngineKind = .appleSpeech,
        localeIdentifier: String = "en-US",
        saveHistory: Bool = true,
        hasCompletedOnboarding: Bool = false
    ) {
        self.cleanupLevel = cleanupLevel
        self.engine = engine
        self.localeIdentifier = localeIdentifier
        self.saveHistory = saveHistory
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }
}
