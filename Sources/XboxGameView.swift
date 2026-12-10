import SwiftUI
import UniformTypeIdentifiers

struct XboxGameView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var targeted = false

    static let guideID = "how-it-works/installing-microsoft-gdk-games"
    static let vmGuideID = "how-it-works/windows-vm-utm"

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: FerryUI.padding) {
                VStack(alignment: .leading, spacing: FerryUI.captionGap) {
                    Text("Add an Xbox PC Game").font(.title2.bold())
                    if let intro = model.knowledge.doc(Self.guideID).flatMap({ GuideLayout.parse($0.body)?.intro }), !intro.isEmpty {
                        Text(verbatim: intro)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
                dropArea
            }
            .padding(FerryUI.pagePadding)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: FerryUI.spacing) {
                    if let guide = model.knowledge.doc(Self.guideID) {
                        GuideCards(text: guide.body, showsIntro: false)
                    } else {
                        GuideCards(text: GDKGame.copySteps)
                    }
                    if let vm = model.knowledge.doc(Self.vmGuideID) {
                        Divider().padding(.top, FerryUI.spacing)
                        Text(verbatim: vm.title).font(.title3.bold()).padding(.top, FerryUI.spacing)
                        GuideCards(text: vm.body)
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(FerryUI.pagePadding)
            }
            #if !FERRY_RELEASE
            .devScrollAnchor()
            #endif
            Divider()
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
        }
        .frame(width: 600, height: 680)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            check(url)
            return true
        } isTargeted: { targeted = $0 }
    }

    private var dropArea: some View {
        let shape = FerryUI.cardShape
        return HStack(spacing: FerryUI.headerSpacing) {
            IconTile(symbol: "arrow.down.doc", tint: targeted ? nil : .secondary)
            VStack(alignment: .leading, spacing: FerryUI.textGap) {
                Text("Drop the game you copied from Windows here").font(.headline)
                Text("The .zip, or the Content folder. Don't have it yet? Follow the steps below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Choose…") { choose() }
        }
        .padding(FerryUI.padding)
        .background(shape.fill(targeted ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(FerryUI.fill)))
        .overlay(shape.strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [7, 5]))
            .foregroundStyle(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.4))))
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = (AnalyzerModel.archivePickerExtensions + AnalyzerModel.programExtensions)
            .compactMap { UTType(filenameExtension: $0) } + [.folder]
        panel.message = String(localized: "Choose the .zip or the Content folder you copied from Windows")
        if panel.runModal() == .OK, let url = panel.url { check(url) }
    }

    private func check(_ url: URL) {
        dismiss()
        AnalyzerModel.shared.analyze(url)
        openWindow(id: "analyzer")
    }
}

private struct GuideCards: View {
    let text: String
    var showsIntro = true

    var body: some View {
        if let layout = GuideLayout.parse(text) {
            VStack(alignment: .leading, spacing: FerryUI.spacing) {
                if showsIntro && !layout.intro.isEmpty {
                    Text(verbatim: layout.intro)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(layout.sections.enumerated()), id: \.offset) { _, section in
                    if let title = section.title { SectionHeading(title) }
                    ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                        switch block {
                        case .card(let entries): card(entries)
                        case .note(let title, let text):
                            Banner(symbol: "info.circle", kind: .neutral, title: title, text: text) { EmptyView() }
                                .padding(.top, FerryUI.spacing)
                        }
                    }
                }
            }
        } else {
            Card {
                Text(verbatim: text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(FerryUI.padding)
            }
        }
    }

    private func card(_ entries: [GuideLayout.Entry]) -> some View {
        Card {
            ForEach(Array(entries.enumerated()), id: \.offset) { i, entry in
                switch entry {
                case .step(let number, let title, let details):
                    if i > 0 { CardDivider(inset: 48) }
                    ChecklistStep(number: number, done: false, title: title,
                                  caption: details.isEmpty ? nil : details.joined(separator: "\n"))
                case .row(let title, let detail):
                    if i > 0 { CardDivider() }
                    CardRow(symbol: GuideLayout.symbol(forRow: title)) {
                        VStack(alignment: .leading, spacing: FerryUI.textGap) {
                            Text(verbatim: title).fontWeight(.medium)
                            if let detail {
                                Text(verbatim: detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
