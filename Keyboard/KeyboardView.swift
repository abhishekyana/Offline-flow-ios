import OfflineFlowCore
import SwiftUI

/// Keyboard surface: big mic button, snippet/dictionary chips, and the
/// minimum typing keys needed to fix up a dictation without switching
/// keyboards. This is deliberately not a full QWERTY replacement in v1;
/// switch to the system keyboard for heavy typing.
struct KeyboardView: View {
    var hasFullAccess: Bool
    var needsGlobeKey: Bool
    var snippets: [Snippet]
    var dictionary: [DictionaryEntry]
    var onMic: () -> Void
    var onInsert: (String) -> Void
    var onDelete: () -> Void
    var onNextKeyboard: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if !hasFullAccess {
                Text("Turn on Allow Full Access for Offline Flow in Settings → General → Keyboard to dictate. Full Access is only used to talk to the Offline Flow app on this phone.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button(action: onMic) {
                Label("Dictate", systemImage: "mic.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!hasFullAccess)

            if !snippets.isEmpty || !dictionary.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(snippets) { snippet in
                            Button(snippet.trigger) { onInsert(snippet.expansion) }
                                .buttonStyle(.bordered)
                        }
                        ForEach(dictionary) { entry in
                            Button(entry.replacement) { onInsert(entry.replacement) }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }

            HStack(spacing: 8) {
                if needsGlobeKey {
                    keyButton(systemImage: "globe", action: onNextKeyboard)
                }
                Button("space") { onInsert(" ") }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                keyButton(systemImage: "delete.left", action: onDelete)
                Button("return") { onInsert("\n") }
                    .buttonStyle(.bordered)
            }
        }
        .padding(10)
    }

    private func keyButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage).padding(.horizontal, 6)
        }
        .buttonStyle(.bordered)
    }
}
