import AppKit
import SwiftUI

struct AISettingsView: View {
    static let mcpEnabledKey = "assistantMCPEnabled"
    static let claudeCodeSetup = "claude mcp add ferry -- /Applications/Ferry.app/Contents/MacOS/ferry-mcp"
    static let claudeDesktopSetup = #"{"mcpServers":{"ferry":{"command":"/Applications/Ferry.app/Contents/MacOS/ferry-mcp"}}}"#

    @EnvironmentObject var model: AppModel
    static let claudeCodeFile = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude.json")
    static let claudeDesktopFile = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")

    @AppStorage(AISettingsView.mcpEnabledKey) private var enabled = false
    @State private var setupMessage: String?
    @State private var refresh = 0

    @State private var choice = AssistantModelChoice.load(.standard)
    @State private var keyText = ""
    @State private var keyVersion = 0
    @State private var listed: [String] = []
    @State private var listError: String?
    @State private var loading = false
    @State private var keyMessage: String?
    @State private var replacingKey = false
    @State private var loadedBase = AssistantModelChoice.load(.standard).base

    @State private var servers = MCPServerConfig.load(.standard)
    @State private var addingServer = false
    @State private var testResults: [UUID: String] = [:]
    @State private var testFailed: Set<UUID> = []
    private static let testing = String(localized: "Testing…")

    private var appleReason: String? { AppleAssistant.unavailableReason }
    private func hasKey(_ p: AssistantProvider) -> Bool { AssistantChatSession.hasKey(p) }

    var body: some View {
        CardPage {
            assistantSection
            mcpSection
            otherAppsSection
            connectedSection
        }
    }

    private func doneLabel(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(.green)
    }

    private struct LoadID: Equatable { var provider: AssistantProvider; var base: String; var keyVersion: Int }

    private var providerTitles: [AssistantProvider: String] {
        let _ = keyVersion
        return Dictionary(uniqueKeysWithValues: AssistantProvider.allCases.map { p in
            let needs = AssistantModels.needs(p, hasKey: hasKey(p), appleReason: appleReason)
            return (p, needs.map { String(localized: "\(p.title) (\($0))", comment: "A choice, and what it needs before it can be chosen") } ?? p.title)
        })
    }

    private var assistantSection: some View {
        let _ = keyVersion
        let p = choice.provider
        let titles = providerTitles
        let blocker = AssistantModels.blocker(choice, hasKey: hasKey(p), appleReason: appleReason)
        let refusal: String? = {
            guard p == .other, case .refused(let why) = AssistantModels.baseURL(choice.base) else { return nil }
            return why
        }()
        let status = AssistantStatus.of(blocker: blocker != nil && blocker == refusal ? String(localized: "Check the address below.") : blocker)
        return VStack(alignment: .leading, spacing: FerryUI.spacing) {
            StatusCard(symbol: "sparkles", tint: Color(status.kind), title: String(localized: "Assistant"), status: status) {
                EmptyView()
            } secondary: {
                EmptyView()
            } notes: {
                LabeledContent {
                    Picker("Answers with", selection: Binding(get: { choice.provider }, set: { choose($0) })) {
                        ForEach(AssistantProvider.allCases, id: \.self) { prov in
                            Text(titles[prov] ?? prov.title).tag(prov)
                                .disabled(prov == .apple && appleReason != nil)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .info(String(localized: "The AI that answers in the assistant at the bottom of Ferry's window. Apple's runs on this Mac and sends nothing out. The others send your questions, and what Ferry reads of the game to answer them, to that service, using your own key."))
                } label: {
                    Text("Answers with")
                }
                Text("Changes apply to your next message.").font(.caption).foregroundStyle(.secondary)
            }
            if p != .apple {
                Card {
                    CardRow(symbol: "key") {
                        VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
                            keyRow(p)
                            if let keyMessage { Text(keyMessage).font(.callout).foregroundStyle(.orange) }
                        }
                    }
                    if p == .other {
                        CardDivider()
                        CardRow(symbol: "link") {
                            VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
                                LabeledContent {
                                    TextField("Address", text: $choice.base, prompt: Text("https://example.com/v1"))
                                        .labelsHidden()
                                        .onSubmit { commitBase() }
                                        .onChange(of: choice.base) { _, _ in commitBase() }
                                        .onDisappear { commitBase() }
                                } label: {
                                    Text("Address")
                                }
                                if !choice.base.trimmingCharacters(in: .whitespaces).isEmpty,
                                   case .refused(let why) = AssistantModels.baseURL(choice.base) {
                                    Text(why).font(.callout).foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                    CardDivider()
                    CardRow(symbol: "cube") {
                        VStack(alignment: .leading, spacing: FerryUI.smallSpacing) { modelRow }
                    }
                }
            }
        }
        .task(id: LoadID(provider: p, base: loadedBase, keyVersion: keyVersion)) { await loadModels() }
    }

    private func keyRow(_ p: AssistantProvider) -> some View {
        let saved = hasKey(p)
        let typed = !keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return LabeledContent {
            if saved && !replacingKey {
                HStack(spacing: 8) {
                    doneLabel(String(localized: "Saved"))
                    Button("Replace…") { replacingKey = true }
                    Button("Remove") { removeKey() }
                }
            } else {
                HStack {
                    SecureField("API key", text: $keyText, prompt: Text("Paste your key")).labelsHidden()
                        .onSubmit { if typed { saveKey() } }
                    Button("Save") { saveKey() }.disabled(!typed)
                    if replacingKey {
                        Button("Cancel") { replacingKey = false; keyText = "" }
                    }
                }
            }
        } label: {
            Text("API key")
        }
        .info(AssistantModels.billingNote(p))
    }

    static let mcpNeedsKeyModel = String(localized: "Needs a Claude, ChatGPT, Gemini or other model: Apple's model doesn't use actions.")

    private var mcpSection: some View {
        let apple = choice.provider == .apple
        return VStack(alignment: .leading, spacing: FerryUI.spacing) {
            SectionHeading(String(localized: "Extra Tools (MCP Servers)"),
                           info: String(localized: "Programs that give the assistant more tools, like reading files or searching the web. Ferry starts the ones that are on when a chat begins, and asks you before the assistant first uses each one's tools in a chat."))
            Card {
                if apple {
                    CardRow(symbol: "exclamationmark.circle") {
                        Text(Self.mcpNeedsKeyModel).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    CardDivider()
                }
                Group {
                    if servers.isEmpty {
                        CardRow(symbol: "server.rack") { Text("None added").foregroundStyle(.secondary) }
                        CardDivider()
                    }
                    ForEach($servers) { $server in
                        serverRow($server)
                        CardDivider()
                    }
                    CardRow(symbol: "plus.circle") {
                        Button("Add Server…") { addingServer = true }
                    }
                }
                .disabled(apple)
            }
            Text("Add only programs you trust: they run on this Mac with your permissions.").cardFooter()
        }
        .sheet(isPresented: $addingServer) {
            MCPServerAddSheet { servers.append($0); saveServers() }
        }
    }

    private func serverRow(_ server: Binding<MCPServerConfig>) -> some View {
        let s = server.wrappedValue
        let line = ([s.command] + [MCPServerConfig.joinArguments(s.arguments)]).filter { !$0.isEmpty }.joined(separator: " ")
        let result = testResults[s.id]
        let failed = testFailed.contains(s.id)
        let dot: Color = failed ? .orange : result != nil && result != Self.testing ? .green : .secondary
        return CardRow(symbol: "circlebadge.fill", color: dot) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name)
                    Text(line)
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                        .help(line)
                    if failed, let result {
                        Text(result).font(.caption).foregroundStyle(.orange).lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                if result == Self.testing {
                    ProgressView().controlSize(.small)
                } else if let result, !failed {
                    doneLabel(result)
                }
                Button("Test") { test(s) }.disabled(result == Self.testing)
                Button("Remove") {
                    let id = s.id
                    servers.removeAll { $0.id == id }
                    testResults[id] = nil
                    saveServers()
                }
                Toggle("On", isOn: Binding(get: { server.wrappedValue.enabled }, set: { server.wrappedValue.enabled = $0; saveServers() }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .help(s.enabled ? "On: started when a chat begins" : "Off")
            }
        }
    }

    static let ferryMCPPath = "/Applications/Ferry.app/Contents/MacOS/ferry-mcp"

    private var otherAppsSection: some View {
        VStack(alignment: .leading, spacing: FerryUI.spacing) {
            SectionHeading(String(localized: "Other AI Apps"))
            Card {
                CardRow(symbol: "app.connected.to.app.below.fill") {
                    Toggle("Use Ferry from other AI apps", isOn: $enabled)
                        .info(String(localized: "Lets AI apps on this Mac, like Claude Code or Claude Desktop, use Ferry: read a game's logs and settings, change them, and start and test it. Ferry asks you the first time each kind of action is used in a chat, and every time before downloading, deleting, touching save files or anything outside the game's folders. While it's on, any program on this Mac can connect to Ferry."))
                }
                CardDivider()
                setupRow("Claude Code", copy: String(localized: "Copy Command"), line: Self.claudeCodeSetup, file: Self.claudeCodeFile, app: nil,
                         about: String(localized: "Add puts Ferry in Claude Code's settings for you; that also covers the Code tab of the Claude app. Or copy the command and run it in Terminal."))
                CardDivider()
                setupRow("Claude Desktop", copy: String(localized: "Copy Config"), line: Self.claudeDesktopSetup, file: Self.claudeDesktopFile,
                         app: Self.claudeDesktopFile.deletingLastPathComponent(),
                         about: String(localized: "Add puts Ferry in Claude Desktop's config file for you. Or copy the config and add it yourself in Claude Desktop ▸ Settings ▸ Developer ▸ Edit Config. Quit and reopen Claude Desktop afterwards."))
                CardDivider()
                setupRow(String(localized: "Other AI apps"), copy: String(localized: "Copy Command"), line: Self.ferryMCPPath, file: nil, app: nil,
                         about: String(localized: "Give other AI apps this command as an MCP server (it talks over stdio)."))
                if let setupMessage {
                    CardDivider()
                    CardRow(symbol: "info.circle") {
                        Text(setupMessage).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text(enabled ? "Add puts Ferry in that app's settings for you. Copy gives you the line to add yourself."
                 : "Turn on Use Ferry from other AI apps to set them up.").cardFooter()
        }
    }

    private func setupRow(_ title: String, copy: String, line: String, file: URL?, app: URL?, about: String) -> some View {
        let _ = refresh
        let added = file.map { AssistantSetup.isAdded(try? Data(contentsOf: $0)) } ?? false
        let installed = app.map { FileManager.default.fileExists(atPath: $0.path) } ?? true
        return CardRow(symbol: added ? "checkmark.circle.fill" : "circle", color: added ? .green : .secondary) {
            LabeledContent {
                HStack(spacing: 8) {
                    if added {
                        doneLabel(String(localized: "Added"))
                    } else if !installed {
                        Text("Not installed").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(copy) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(line, forType: .string)
                    }
                    .help(line)
                    if let file, !added, installed {
                        Button("Add") { add(title, to: file) }
                    }
                }
            } label: {
                Text(title).foregroundStyle(enabled ? .primary : .tertiary)
            }
            .disabled(!enabled)
            .info(about + "\n\n" + line)
        }
    }

    private var connectedSection: some View {
        VStack(alignment: .leading, spacing: FerryUI.spacing) {
            SectionHeading(String(localized: "Connected Now"))
            Card {
                let chats = model.assistantChats.values.sorted { ($0.client, $0.id.uuidString) < ($1.client, $1.id.uuidString) }
                if chats.isEmpty {
                    CardRow(symbol: "circlebadge", color: .secondary) { Text("None right now").foregroundStyle(.secondary) }
                }
                ForEach(chats, id: \.id) { chat in
                    if chat.id != chats.first?.id { CardDivider() }
                    CardRow(symbol: "circlebadge.fill", color: .green) {
                        HStack {
                            Text(chat.client.isEmpty ? String(localized: "Unnamed app") : chat.client)
                            Spacer()
                            Button("Disconnect") { model.endAssistantChat(chat.id) }
                                .help("Ends this chat: Ferry forgets what you allowed in it and withdraws its questions.")
                        }
                    }
                }
            }
        }
    }

    private func saveServers() { MCPServerConfig.save(servers, .standard) }

    private func test(_ server: MCPServerConfig) {
        testResults[server.id] = Self.testing
        testFailed.remove(server.id)
        Task {
            let client = MCPClient(config: server)
            let text: String
            var failed = false
            do {
                let tools = try await client.start()
                text = String(localized: "\(tools.count) tools")
            } catch {
                text = String(localized: "Didn't start: \((error as? MCPClientError)?.message ?? error.localizedDescription)")
                failed = true
            }
            client.stop()
            if servers.contains(where: { $0.id == server.id }) {
                testResults[server.id] = text
                if failed { testFailed.insert(server.id) }
            }
        }
    }

    @ViewBuilder private var modelRow: some View {
        LabeledContent {
            if listed.isEmpty {
                TextField("Model", text: Binding(get: { choice.model }, set: { choice.model = $0; choice.save(.standard) }),
                          prompt: Text(loading ? "Loading…" : "Model name"))
                    .labelsHidden()
            } else {
                Picker("Model", selection: Binding(get: { choice.model }, set: { choice.model = $0; choice.save(.standard) })) {
                    if !listed.contains(choice.model) { Text("Choose…").tag(choice.model) }
                    ForEach(listed, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
        } label: {
            Text("Model")
        }
        if let listError { Text("Couldn't load the models: \(listError)").font(.callout).foregroundStyle(.secondary) }
    }

    private func choose(_ p: AssistantProvider) {
        UserDefaults.standard.set(p.rawValue, forKey: "assistantProvider")
        let base = choice.base
        choice = AssistantModelChoice.load(.standard)
        if choice.base.isEmpty { choice.base = base }
        loadedBase = choice.base
        keyText = ""
        keyMessage = nil
        replacingKey = false
        listed = []
        listError = nil
    }

    private func commitBase() {
        guard choice.provider == .other, case .ok = AssistantModels.baseURL(choice.base) else { return }
        choice.save(.standard)
        loadedBase = choice.base
    }

    private func saveKey() {
        let p = choice.provider
        do {
            try Keychain.write(keyText, account: p.rawValue)
            keyMessage = nil
        } catch {
            keyMessage = String(localized: "Couldn't save the key in your Keychain.")
        }
        keyText = ""
        replacingKey = false
        keyVersion += 1
    }

    private func removeKey() {
        Keychain.delete(choice.provider.rawValue)
        keyMessage = nil
        listed = []
        listError = nil
        keyVersion += 1
    }

    private func loadModels() async {
        let p = choice.provider
        listError = nil
        guard let wire = p.wire else { listed = []; return }
        let base: URL
        if let d = p.defaultBase { base = d } else if case .ok(let url) = AssistantModels.baseURL(loadedBase) { base = url } else { listed = []; return }
        if p.needsKey, !hasKey(p) { listed = []; return }
        var key = ""
        if hasKey(p) {
            switch Keychain.read(p.rawValue) {
            case .found(let k): key = k
            case .missing: if p.needsKey { listed = []; return }
            case .unreadable: listed = []; listError = nil; keyMessage = KeyRead.unreadableNote; return
            }
        }
        loading = true
        defer { loading = false }
        let request = wire.modelsRequest(base: base, key: key)
        do {
            let (data, status) = try await URLSession.shared.send(request)
            guard p == choice.provider else { return }
            guard (200...299).contains(status) else {
                listed = []
                listError = ChatWireError.message(status: status, body: data, provider: p == .other ? String(localized: "The service") : p.title, key: key)
                return
            }
            let ids = Array(Set(wire.parseModels(data))).sorted()
            guard !ids.isEmpty else {
                listed = []
                listError = String(localized: "\(p == .other ? String(localized: "The service") : p.title) sent a list Ferry couldn't read. Type the model's name.")
                return
            }
            listed = ids
            let picked = AssistantModels.pick(listed: ids, remembered: choice.model, suggested: model.suggestedModel(p))
            choice.model = picked ?? ""
            choice.save(.standard)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
            listed = []
            listError = (error as? URLError)?.code == .timedOut ? String(localized: "it took too long to answer. Type the model's name.")
                : String(localized: "Ferry couldn't reach it. Check the internet connection, then type the model's name.")
        }
    }

    private func add(_ title: String, to file: URL) {
        do {
            let data = try AssistantSetup.adding(to: try? Data(contentsOf: file), file: file.lastPathComponent)
            let mode = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions]
            try data.write(to: file, options: .atomic)
            if let mode { try? FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path) }
            setupMessage = title == "Claude Desktop" ? String(localized: "Added. Quit and reopen Claude Desktop to use Ferry there.")
                : String(localized: "Added. Start a new chat in Claude Code to use Ferry there.")
        } catch {
            setupMessage = error.localizedDescription
        }
        refresh += 1
    }
}

private struct MCPServerAddSheet: View {
    let add: (MCPServerConfig) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var command = ""
    @State private var arguments = ""

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add an MCP Server").font(.headline)
            Form {
                TextField("Name", text: $name, prompt: Text("Files"))
                TextField("Command", text: $command, prompt: Text("npx"))
                TextField("Arguments", text: $arguments, prompt: Text("-y @modelcontextprotocol/server-filesystem ~/Documents"))
            }
            Text("The command and arguments that start the server, as its instructions give them for other AI apps. Quote an argument that has spaces in it.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") {
                    add(MCPServerConfig(id: UUID(), name: trimmed(name), command: trimmed(command),
                                        arguments: MCPServerConfig.splitArguments(arguments), enabled: true))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed(name).isEmpty || trimmed(command).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
