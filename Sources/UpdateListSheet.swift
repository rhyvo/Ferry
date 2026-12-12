import SwiftUI

struct UpdateListSheet: View {
    let title: String
    let items: [ReleaseNotes.Item]
    var note: String? = nil
    var symbol = "arrow.triangle.2.circlepath"
    let primary: String
    let secondary: String?
    let action: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: FerryUI.headerSpacing) {
                IconTile(symbol: symbol)
                Text(title).font(.headline)
            }
            Card {
                CardRows {
                    ForEach(items, id: \.title) { item in
                        CardRowDivider(inset: 44)
                        CardRow(symbol: "cpu") {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: FerryUI.textGap) {
                                    Text(item.title).font(.callout.weight(.semibold))
                                    Text(item.change).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let url = item.url { Link("What's new", destination: url).font(.callout) }
                            }
                        }
                    }
                }
            }
            if let note {
                Text(note).cardFooter()
            }
            HStack {
                Spacer()
                if let secondary { Button(secondary, role: .cancel) { dismiss() } }
                Button(primary) { dismiss(); action() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

struct UpdatePrompts: ViewModifier {
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        let count = model.updateItems.count
        let asking = Binding(get: { model.showUpdatePrompt }, set: { model.showUpdatePrompt = $0 })
        let finished = Binding(get: { !model.finishedUpdate.isEmpty }, set: { if !$0 { model.finishedUpdate = [] } })
        content
            .alert("Updates available", isPresented: Binding(get: { asking.wrappedValue && count <= 1 }, set: { asking.wrappedValue = $0 })) {
                Button("Update Now") { model.installUpdates() }
                if let url = model.updateItems.first?.url { Button("What's New") { NSWorkspace.shared.open(url) } }
                Button("Later", role: .cancel) {}
            } message: {
                Text(model.updateSummary)
            }
            .sheet(isPresented: Binding(get: { asking.wrappedValue && count > 1 }, set: { asking.wrappedValue = $0 })) {
                UpdateListSheet(title: String(localized: "Updates available"), items: model.updateItems, note: model.updateNote,
                                primary: String(localized: "Update Now"), secondary: String(localized: "Later")) { model.installUpdates() }
            }
            .sheet(isPresented: finished) {
                UpdateListSheet(title: String(localized: "Updated"), items: model.finishedUpdate,
                                note: String(localized: "Games and apps pick up the new versions the next time they start."),
                                symbol: "checkmark.circle",
                                primary: String(localized: "OK"), secondary: nil) {}
            }
    }
}
