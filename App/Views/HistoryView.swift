import OfflineFlowCore
import SwiftUI
import UIKit

struct HistoryView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            Group {
                if appState.history.isEmpty {
                    ContentUnavailableView(
                        "No dictations yet",
                        systemImage: "waveform",
                        description: Text("History is stored only on this phone and can be turned off in Settings.")
                    )
                } else {
                    List(appState.history) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(record.cleanedText)
                            HStack {
                                Text(record.createdAt, style: .time)
                                Text("·")
                                Text(record.engine.displayName)
                                Text("·")
                                Text("\(Int(record.durationSeconds))s")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            if record.rawText != record.cleanedText {
                                Text("Heard: \(record.rawText)")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .swipeActions {
                            Button {
                                UIPasteboard.general.string = record.cleanedText
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                if !appState.history.isEmpty {
                    Button("Delete all", role: .destructive) {
                        appState.deleteHistory()
                    }
                }
            }
        }
    }
}
