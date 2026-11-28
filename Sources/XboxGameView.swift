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
            VStack(alignment: .leading, spacing: 14) {
                Text("Add an Xbox PC Game").font(.title2.bold())
                dropArea
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let guide = model.knowledge.doc(Self.guideID) {
                        GuideText(text: guide.body)
                    } else {
                        Text(GDKGame.copySteps).fixedSize(horizontal: false, vertical: true)
                    }
                    if let vm = model.knowledge.doc(Self.vmGuideID) {
                        Divider()
                        Text(vm.title).font(.headline)
                        GuideText(text: vm.body)
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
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
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 14) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text("Drop the game you copied from Windows here").font(.headline)
                Text("The .zip, or the Content folder. Don't have it yet? Follow the steps below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Choose…") { choose() }
        }
        .padding(16)
        .background(shape.fill(targeted ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Color.secondary.opacity(0.06))))
        .overlay(shape.strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [7, 5]))
            .foregroundStyle(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.4))))
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = (AnalyzerModel.archivePickerExtensions + AnalyzerModel.programExtensions)
            .compactMap { UTType(filenameExtension: $0) } + [.folder]
        panel.message = "Choose the .zip or the Content folder you copied from Windows"
        if panel.runModal() == .OK, let url = panel.url { check(url) }
    }

    private func check(_ url: URL) {
        dismiss()
        AnalyzerModel.shared.analyze(url)
        openWindow(id: "analyzer")
    }
}

private struct GuideText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    Spacer().frame(height: 4)
                } else if (trimmed.hasSuffix(":") || trimmed.hasPrefix("Part ")) && !line.hasPrefix(" ")
                            && !trimmed.hasPrefix("-") && !(trimmed.first?.isNumber ?? false) {
                    Text(verbatim: trimmed.hasSuffix(":") ? String(trimmed.dropLast()) : trimmed).font(.headline).padding(.top, 4)
                } else {
                    Text(verbatim: trimmed)
                        .padding(.leading, line.hasPrefix(" ") ? 20 : 0)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
