import SwiftUI

struct EngineGoBackSheet: View {
    let kind: RuntimeKind
    let installed: String
    let releases: [EarlierRelease]
    let skipped: Set<String>
    let goBack: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?
    @State private var confirming = false

    static func shown(_ tag: String) -> String {
        tag.hasPrefix("v") && tag.dropFirst().first?.isNumber == true ? String(tag.dropFirst()) : tag
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: FerryUI.headerSpacing) {
                IconTile(symbol: "clock.arrow.circlepath")
                VStack(alignment: .leading, spacing: FerryUI.textGap) {
                    Text("Go Back to an Earlier Version").font(.headline)
                    Text("\(kind.title) \(Self.shown(installed)) is installed. Choose the version to go back to.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card {
                List(releases, selection: $selection) { release in
                    HStack(spacing: 8) {
                        Text(Self.shown(release.tag))
                        if skipped.contains(release.tag) {
                            Badge(String(localized: "Skipped"), kind: .neutral)
                        }
                        Spacer()
                        if let date = release.published {
                            Text(date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                        }
                    }
                    .tag(release.tag)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .frame(height: 220)
            }
            Text("The versions you go back from aren't offered as updates again. Newer versions still are.")
                .cardFooter()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Go Back…") { confirming = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { if selection == nil { selection = releases.first?.tag } }
        .alert("Go back from \(Self.shown(installed)) to \(Self.shown(selection ?? ""))?", isPresented: $confirming) {
            Button("Go Back") {
                if let selection { goBack(selection) }
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Ferry downloads \(kind.title) \(Self.shown(selection ?? "")) and brings its ready-made Windows environment to it. Games and apps pick it up the next time they start.")
        }
    }
}
