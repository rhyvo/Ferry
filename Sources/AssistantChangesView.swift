import SwiftUI

struct AssistantChangesView: View {
    @EnvironmentObject var model: AppModel
    let game: UUID
    @State private var failure: String? = nil

    var body: some View {
        let _ = model.assistantChangeRevision
        let rows = AssistantChangeLog(url: model.assistantChangeLogURL(game)).rows
        if !rows.isEmpty, let g = model.game(game) {
            VStack(alignment: .leading, spacing: FerryUI.spacing) {
                SectionHeading(String(localized: "Changes by the assistant"))
                Card {
                    CardRows {
                        ForEach(rows, id: \.first!.id) { row in
                            let change = row[0]
                            CardRowDivider()
                            CardRow(symbol: "sparkles") {
                                HStack {
                                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                                        Text(row.map { model.assistantChangeSummary($0, game: g) }.joined(separator: "; "))
                                            .lineLimit(2)
                                            .truncationMode(.middle)
                                        Text(change.reason)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(change.date, format: .dateTime.day().month().year().hour().minute())
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button { undo { try model.undoAssistantChange(change.id) } } label: {
                                        Label("Undo", systemImage: "arrow.uturn.backward")
                                    }
                                }
                            }
                        }
                        CardRowDivider()
                        CardRow {
                            HStack {
                                Spacer()
                                Button { undo { try model.undoAllAssistantChanges(game: game) } } label: {
                                    Label("Undo All", systemImage: "arrow.uturn.backward.circle")
                                }
                            }
                        }
                    }
                }
                Text("Undo puts back the setting or file as it was. One changed since the assistant changed it is left as it is.")
                    .cardFooter()
            }
            .alert("Some changes weren't undone", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private func undo(_ action: () throws -> Void) {
        do { try action() } catch { failure = (error as? AssistantFailure)?.message ?? error.localizedDescription }
    }
}
