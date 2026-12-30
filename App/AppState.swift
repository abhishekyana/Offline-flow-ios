import Foundation
import OfflineFlowCore
import SwiftUI

/// Observable app state, backed by the App Group SharedStore so the
/// keyboard extension sees the same dictionary/snippets/settings.
@MainActor
final class AppState: ObservableObject {
    @Published var settings: AppSettings {
        didSet { store.saveSettings(settings) }
    }
    @Published var dictionary: [DictionaryEntry] {
        didSet { store.saveDictionary(dictionary) }
    }
    @Published var snippets: [Snippet] {
        didSet { store.saveSnippets(snippets) }
    }
    @Published private(set) var history: [TranscriptRecord]

    let store: SharedStore

    init(store: SharedStore = .default()) {
        self.store = store
        self.settings = store.loadSettings()
        self.dictionary = store.loadDictionary()
        self.snippets = store.loadSnippets()
        self.history = store.loadHistory()
    }

    func record(_ record: TranscriptRecord) {
        guard settings.saveHistory else { return }
        history.insert(record, at: 0)
        store.saveHistory(history)
    }

    func deleteHistory() {
        history = []
        store.deleteHistory()
    }

    func deleteEverything() {
        history = []
        dictionary = []
        snippets = []
        settings = AppSettings(hasCompletedOnboarding: true)
        store.deleteEverything()
        store.saveSettings(settings)
    }
}
