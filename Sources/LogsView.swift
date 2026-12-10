import AppKit
import SwiftUI

struct LogsView: View {
    @EnvironmentObject var model: AppModel
    @State private var source: UUID? = nil
    @State private var files: [LogFile] = []
    @State private var selected: URL? = nil
    @State private var text = ""
    @State private var skipped: Int64 = 0
    @State private var search = ""
    @State private var problemsOnly = false
    @State private var shown = ""
    @State private var loading = false

    private var folder: URL {
        source.map { model.logURL($0, "game").deletingLastPathComponent() } ?? Paths.logs
    }

    private var games: [Game] { model.games.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }

    var body: some View {
        VStack(spacing: 0) {
            Card {
                CardRow(symbol: "doc.text") {
                    logPickers
                }
                CardDivider()
                CardRow(symbol: "line.3.horizontal.decrease.circle") {
                    filterRow
                }
            }
            .padding(FerryUI.rowHorizontal)
            if skipped > 0 {
                Text("Showing the last \(DiskSpace.text(Int64(LogFiles.shownBytes))) of this log; \(DiskSpace.text(skipped)) before it is in the file.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, FerryUI.pagePadding).padding(.bottom, FerryUI.smallSpacing)
            }
            Divider()
            ZStack {
                LogTextView(text: shown)
                if loading { ProgressView().controlSize(.small) }
                else if selected != nil && shown.isEmpty {
                    EmptyState(symbol: text.isEmpty ? "doc" : "line.3.horizontal.decrease.circle",
                               title: text.isEmpty ? String(localized: "This log is empty.") : String(localized: "No lines match."))
                } else if selected == nil {
                    EmptyState(symbol: "doc.text", title: String(localized: "No logs yet"))
                }
            }
        }
        .frame(minWidth: 640, minHeight: 360)
        .onAppear { applyRequest() }
        .onChange(of: model.logsRequest) { _, _ in applyRequest() }
        .onChange(of: source) { _, _ in listFiles(prefer: nil) }
        .onChange(of: selected) { _, _ in reload() }
        .onChange(of: search) { _, _ in refilter() }
        .onChange(of: problemsOnly) { _, _ in refilter() }
    }

    private var logPickers: some View {
        HStack(spacing: FerryUI.spacing) {
            Picker("Logs of", selection: $source) {
                Text("Ferry").tag(UUID?.none)
                Divider()
                ForEach(games) { g in Text(g.name).tag(UUID?.some(g.id)) }
            }
            .frame(maxWidth: 260)
            Picker("Log", selection: $selected) {
                if files.isEmpty { Text("No logs yet").tag(URL?.none) }
                ForEach(files) { f in
                    Text("\(f.title) · \(DiskSpace.text(f.size)) · \(f.modified.formatted(.relative(presentation: .named)))")
                        .tag(URL?.some(f.url))
                }
            }
            .labelsHidden()
            .frame(maxWidth: 380)
            Spacer()
            Button { reload() } label: { Image(systemName: "arrow.clockwise") }
                .help("Read the log again")
            Button { if let selected { NSWorkspace.shared.activateFileViewerSelecting([selected]) } } label: {
                Image(systemName: "folder")
            }
            .help("Show this log in Finder")
            .disabled(selected == nil)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(shown, forType: .string)
            } label: { Label("Copy", systemImage: "doc.on.doc") }
            .help("Copy the lines shown, for a bug report or a forum post")
            .disabled(shown.isEmpty)
        }
    }

    private var filterRow: some View {
        HStack(spacing: FerryUI.headerSpacing) {
            TextField("Filter", text: $search, prompt: Text("Show only lines containing…"))
                .textFieldStyle(.roundedBorder)
            Toggle("Problems only", isOn: $problemsOnly)
                .help("Only Wine's errors, crashes and what Ferry couldn't do; hides Wine's \"fixme\" notes, which are usually harmless")
        }
    }

    private func applyRequest() {
        guard let request = model.logsRequest else { listFiles(prefer: nil); return }
        model.logsRequest = nil
        if source != request.gameID { source = request.gameID }
        listFiles(prefer: request.name)
    }

    private func listFiles(prefer name: String?) {
        files = LogFiles.list(in: folder)
        let pick = files.first { $0.name == name } ?? files.first { $0.url == selected } ?? files.first
        if pick?.url != selected { selected = pick?.url } else { reload() }
    }

    private func reload() {
        guard let url = selected else { text = ""; shown = ""; skipped = 0; loading = false; return }
        loading = true
        Task {
            let (t, s) = await Task.detached { LogFiles.tail(url) }.value
            guard url == selected else { return }
            text = t
            skipped = s
            loading = false
            refilter()
            files = LogFiles.list(in: folder)
        }
    }

    private func refilter() {
        let t = text, q = search, p = problemsOnly
        Task {
            let result = await Task.detached { LogFiles.filter(t, search: q, problemsOnly: p) }.value
            if t == text && q == search && p == problemsOnly { shown = result }
        }
    }
}

private struct LogTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.backgroundColor = .textBackgroundColor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        view.string = text
        view.scrollToEndOfDocument(nil)
    }
}
