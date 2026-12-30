import OfflineFlowCore
import SwiftUI

/// Personal dictionary + snippets, tuned for English names and technical
/// terms in v1. Both are applied by the deterministic cleanup rules and
/// are insertable from the keyboard.
struct DictionaryView: View {
    @EnvironmentObject private var appState: AppState
    @State private var newSpoken = ""
    @State private var newReplacement = ""
    @State private var newTrigger = ""
    @State private var newExpansion = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(appState.dictionary) { entry in
                        HStack {
                            Text(entry.spoken).foregroundStyle(.secondary)
                            Image(systemName: "arrow.right").font(.caption)
                            Text(entry.replacement).bold()
                        }
                    }
                    .onDelete { appState.dictionary.remove(atOffsets: $0) }

                    HStack {
                        TextField("Heard as", text: $newSpoken)
                        TextField("Write as", text: $newReplacement)
                        Button("Add") {
                            guard !newSpoken.isEmpty, !newReplacement.isEmpty else { return }
                            appState.dictionary.append(
                                DictionaryEntry(spoken: newSpoken, replacement: newReplacement))
                            newSpoken = ""; newReplacement = ""
                        }
                    }
                } header: {
                    Text("Dictionary")
                } footer: {
                    Text("Names and technical terms the recogniser gets wrong, e.g. a person's name, a product, an acronym.")
                }

                Section {
                    ForEach(appState.snippets) { snippet in
                        VStack(alignment: .leading) {
                            Text("Say: “\(snippet.trigger)”").font(.subheadline)
                            Text(snippet.expansion)
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .onDelete { appState.snippets.remove(atOffsets: $0) }

                    VStack {
                        TextField("Trigger phrase, e.g. my email", text: $newTrigger)
                        TextField("Expansion text", text: $newExpansion, axis: .vertical)
                        Button("Add snippet") {
                            guard !newTrigger.isEmpty, !newExpansion.isEmpty else { return }
                            appState.snippets.append(
                                Snippet(trigger: newTrigger, expansion: newExpansion))
                            newTrigger = ""; newExpansion = ""
                        }
                    }
                } header: {
                    Text("Snippets")
                } footer: {
                    Text("Say the trigger and the expansion is inserted verbatim. Also tappable from the keyboard.")
                }
            }
            .navigationTitle("Dictionary")
        }
    }
}
