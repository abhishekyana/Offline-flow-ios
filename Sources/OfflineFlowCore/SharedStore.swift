import Foundation

/// Local-only persistence shared between the host app and the keyboard
/// extension through the App Group container.
///
/// Design choices, deliberately boring:
/// - JSON files in the shared container (history, dictionary, snippets,
///   settings, handoff). No database, no cloud sync, no analytics.
/// - The keyboard only ever *reads* dictionary/snippets and the pending
///   result, and *writes* a pending request. The host app owns history.
/// - Everything is deletable from Settings > Privacy, and deleting the
///   app deletes the container.
public struct SharedStore: Sendable {
    public let containerURL: URL

    public init(containerURL: URL) {
        self.containerURL = containerURL
    }

    /// App Group container when entitled (host app + keyboard with Full
    /// Access), otherwise the app's own Documents directory so the host
    /// app still works before entitlements are configured.
    public static func `default`() -> SharedStore {
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: OfflineFlowConfig.appGroupID
        ) {
            return SharedStore(containerURL: groupURL)
        }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return SharedStore(containerURL: documents)
    }

    public var isUsingAppGroup: Bool {
        containerURL.path.contains(OfflineFlowConfig.appGroupID)
    }

    // MARK: Generic JSON file helpers

    private func fileURL(_ name: String) -> URL {
        containerURL.appendingPathComponent(name)
    }

    private func load<T: Decodable>(_ type: T.Type, from name: String, fallback: T) -> T {
        guard let data = try? Data(contentsOf: fileURL(name)),
              let value = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }
        return value
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        // Atomic write: the keyboard may read while the app writes.
        try? data.write(to: fileURL(name), options: [.atomic])
    }

    // MARK: Settings / dictionary / snippets / history

    public func loadSettings() -> AppSettings {
        load(AppSettings.self, from: "settings.json", fallback: AppSettings())
    }

    public func saveSettings(_ settings: AppSettings) {
        save(settings, to: "settings.json")
    }

    public func loadDictionary() -> [DictionaryEntry] {
        load([DictionaryEntry].self, from: "dictionary.json", fallback: Self.seedDictionary)
    }

    public func saveDictionary(_ entries: [DictionaryEntry]) {
        save(entries, to: "dictionary.json")
    }

    public func loadSnippets() -> [Snippet] {
        load([Snippet].self, from: "snippets.json", fallback: [])
    }

    public func saveSnippets(_ snippets: [Snippet]) {
        save(snippets, to: "snippets.json")
    }

    public func loadHistory() -> [TranscriptRecord] {
        load([TranscriptRecord].self, from: "history.json", fallback: [])
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func saveHistory(_ records: [TranscriptRecord]) {
        // Cap history so the file (and the privacy surface) stays small.
        save(Array(records.prefix(500)), to: "history.json")
    }

    public func deleteHistory() {
        try? FileManager.default.removeItem(at: fileURL("history.json"))
    }

    public func deleteEverything() {
        for name in ["history.json", "dictionary.json", "snippets.json",
                     "settings.json", "pending-request.json", "pending-result.json"] {
            try? FileManager.default.removeItem(at: fileURL(name))
        }
    }

    /// A couple of starter entries so the feature is discoverable.
    /// TODO(AY): edit or delete in the app; these are guesses, not data.
    public static let seedDictionary: [DictionaryEntry] = [
        DictionaryEntry(spoken: "kruthi", replacement: "Kruthi"),
        DictionaryEntry(spoken: "wispr flow", replacement: "Wispr Flow"),
        DictionaryEntry(spoken: "core ml", replacement: "Core ML"),
        DictionaryEntry(spoken: "swift ui", replacement: "SwiftUI"),
        DictionaryEntry(spoken: "x code", replacement: "Xcode"),
        DictionaryEntry(spoken: "test flight", replacement: "TestFlight"),
    ]
}

// MARK: - Keyboard <-> host app handoff

/// Written by the keyboard when the mic button is tapped, then the
/// keyboard opens the host app via URL scheme. iOS keyboard extensions
/// cannot access the microphone, so recording always happens in the
/// host app (see README "Why the keyboard opens the app").
public struct PendingDictationRequest: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date

    public init(id: UUID = UUID(), createdAt: Date = Date()) {
        self.id = id
        self.createdAt = createdAt
    }

    /// Requests older than this are ignored, so a stale tap from
    /// yesterday never starts recording unexpectedly.
    public var isFresh: Bool { Date().timeIntervalSince(createdAt) < 120 }
}

/// Written by the host app after transcription + cleanup. The keyboard
/// reads it on next appearance, inserts the text, and clears it.
public struct PendingDictationResult: Codable, Equatable, Sendable {
    public var requestID: UUID
    public var text: String
    public var createdAt: Date

    public init(requestID: UUID, text: String, createdAt: Date = Date()) {
        self.requestID = requestID
        self.text = text
        self.createdAt = createdAt
    }

    public var isFresh: Bool { Date().timeIntervalSince(createdAt) < 600 }
}

public extension SharedStore {
    func savePendingRequest(_ request: PendingDictationRequest) {
        save(request, to: "pending-request.json")
    }

    func loadPendingRequest() -> PendingDictationRequest? {
        let request = load(PendingDictationRequest?.self, from: "pending-request.json", fallback: nil)
        return (request?.isFresh == true) ? request : nil
    }

    func clearPendingRequest() {
        try? FileManager.default.removeItem(at: fileURL("pending-request.json"))
    }

    func savePendingResult(_ result: PendingDictationResult) {
        save(result, to: "pending-result.json")
    }

    func loadPendingResult() -> PendingDictationResult? {
        let result = load(PendingDictationResult?.self, from: "pending-result.json", fallback: nil)
        return (result?.isFresh == true) ? result : nil
    }

    func clearPendingResult() {
        try? FileManager.default.removeItem(at: fileURL("pending-result.json"))
    }
}
