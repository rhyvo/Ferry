import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var targeted = false
    @State private var selection: UUID? = nil
    @State private var search = ""
    @State private var addingXboxGame = false
    @FocusState private var listFocused: Bool
    @FocusState private var searchFocused: Bool
    @AppStorage(LibrarySort.key) private var sort = LibrarySort.added

    var body: some View {
        if model.setupComplete && !model.setupRunning {
            library
        } else {
            SetupView()
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search games and apps", text: $search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onExitCommand { search = ""; searchFocused = false; listFocused = true }
                .onSubmit { searchFocused = false; listFocused = true }
            if !search.isEmpty {
                Button { search = ""; listFocused = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.secondary.opacity(0.1)))
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .background {
            Button("") { searchFocused = true }.keyboardShortcut("f").hidden()
        }
    }

    private var shownGames: [Game] {
        var list = model.games
        let query = search.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(query) } }
        switch sort {
        case .added: break
        case .engine: break
        case .name: list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .recent: list.sort { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
        }
        return list
    }

    private var library: some View {
        VStack(spacing: 0) {
            if !runtimes.availableUpdates.isEmpty && !model.updating {
                UpdateBanner()
                    .padding([.horizontal, .top], 16)
            }
            if model.ferryUpdate != nil && !model.ferryUpdateHidden {
                FerryUpdateBanner()
                    .padding([.horizontal, .top], 16)
            }
            if model.librariesOutdated {
                LibraryUpdateBanner()
                    .padding([.horizontal, .top], 16)
            }
            if model.showsLowDiskBanner {
                LowDiskBanner()
                    .padding([.horizontal, .top], 16)
            }
            DropZone(targeted: targeted, compact: !model.games.isEmpty)
                .padding(.horizontal, 16)
                .padding(.vertical, model.games.isEmpty ? 16 : 12)
            if !model.games.isEmpty { searchField }
            GeometryReader { geo in
                VStack(spacing: 0) {
                    if model.games.isEmpty {
                        Spacer()
                        EmptyState(symbol: "gamecontroller", title: String(localized: "Games and programs you add show up here."))
                        Button {
                            model.installSteam()
                        } label: {
                            Label("Install Steam", systemImage: "arrow.down.circle")
                        }
                        .disabled(!Platform.steamWorks)
                        .padding(.top, 6)
                        if !Platform.steamWorks {
                            Text(translated(Platform.steamOnIntel))
                                .font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).padding(.horizontal, 24)
                        }
                        Spacer()
                    } else if shownGames.isEmpty {
                        Spacer()
                        EmptyState(symbol: "magnifyingglass", title: String(localized: "No games or apps match \u{201C}\(search)\u{201D}."))
                        Spacer()
                    } else {
                        List(selection: $selection) {
                            if sort == .engine {
                                ForEach(BottleChoice.sections(shownGames, kind: model.runtimeKind), id: \.kind) { group in
                                    Section(group.kind.engineName) {
                                        ForEach(group.items) { game in
                                            GameRow(game: game).tag(game.id)
                                        }
                                    }
                                }
                            } else {
                                ForEach(shownGames) { game in
                                    GameRow(game: game).tag(game.id)
                                }
                            }
                        }
                        .listStyle(.inset)
                        .focused($listFocused)
                        .onExitCommand { selection = nil }
                        .onAppear { listFocused = true }
                        .onChange(of: selection) { _, new in if new != nil { listFocused = true } }
                        .contextMenu(forSelectionType: UUID.self) { ids in
                            if let id = ids.first, let g = model.game(id) { GameActions(game: g) }
                        } primaryAction: { ids in
                            if let id = ids.first, !model.running.contains(id), !model.preparing.contains(id) { model.play(id) }
                        }
                    }
                    AssistantDock(space: geo.size.height)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeOut(duration: 0.18), value: model.assistantDockOpen)
            }
        }
        .focusedSceneValue(\.selectedGame, selection)
        .onChange(of: model.assistantDockOpen) { _, open in if !open { listFocused = true } }
        .onChange(of: model.logsRequest) { _, request in if request != nil { openWindow(id: "logs") } }
        .onChange(of: model.showStorage) { _, shown in if !shown { model.refreshFreeSpace() } }
        .animation(.easeOut(duration: 0.18), value: targeted)
        .dropDestination(for: URL.self) { urls, _ in
            var checking = false
            for url in urls {
                if FileManager.default.isDirectory(url) || AnalyzerModel.isArchive(url) {
                    if !checking { AnalyzerModel.shared.analyze(url) }
                    checking = true
                    openWindow(id: "analyzer")
                } else {
                    model.add(url)
                }
            }
            return !urls.isEmpty
        } isTargeted: { targeted = $0 }
        .sheet(item: Binding(
            get: { model.settingsGame.map { TroubleshootTarget(id: $0) } },
            set: { model.settingsGame = $0?.id }
        )) { target in
            GameSettingsView(gameID: target.id)
                .environmentObject(model)
                .environmentObject(runtimes)
        }
        .sheet(isPresented: $model.showStorage) {
            StorageView()
                .environmentObject(model)
        }
        .sheet(isPresented: $addingXboxGame) {
            XboxGameView()
                .environmentObject(model)
        }
        #if !FERRY_RELEASE
        .devXbox($addingXboxGame)
        #endif
        .sheet(item: Binding(
            get: { model.troubleshootGame.map { TroubleshootTarget(id: $0) } },
            set: { model.troubleshootGame = $0?.id }
        )) { target in
            TroubleshootView(gameID: target.id)
                .environmentObject(model)
        }
        .sheet(item: Binding(
            get: { model.modsGame.map { TroubleshootTarget(id: $0) } },
            set: { model.modsGame = $0?.id }
        )) { target in
            ModsView(gameID: target.id)
                .environmentObject(model)
        }
        .modifier(ErrorAlert())
        .modifier(LowDiskAlert())
        .toolbar(id: "library") {
            ToolbarItem(id: "add") {
                Menu {
                    Button("Add Windows Program…") { model.chooseFile() }
                        .keyboardShortcut("o", modifiers: [.command])
                    if !Platform.isIntel { Button("Add Xbox PC Game…") { addingXboxGame = true } }
                    Button("Install Steam") { model.installSteam() }
                        .disabled(!Platform.steamWorks)
                        .help(Platform.steamWorks ? "" : translated(Platform.steamOnIntel))
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .menuIndicator(.hidden)
                .help("Add a Windows game or program (⌘O), an Xbox PC game, or install Steam")
                .accessibilityLabel("Add")
            }
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
            }
            ToolbarItem(id: "compatibility") {
                Button { openWindow(id: "analyzer") } label: { Label("Check Compatibility", systemImage: "stethoscope") }
                    .help("Check a program, folder or archive before adding it (⌘K)")
            }
            ToolbarItem(id: "taskManager") {
                Button { openWindow(id: "taskManager") } label: { Label("Task Manager", systemImage: "list.bullet.rectangle") }
                    .help("See every Windows program Ferry is running, and end stuck ones")
            }
            ToolbarItem(id: "controller") {
                Button { openWindow(id: "controller") } label: { Label("Controller", systemImage: "gamecontroller") }
                    .help("Remap controller buttons for every game and app, and save keybinds")
            }
            ToolbarItem(id: "storage") {
                settingsShortcut("Storage", "internaldrive", tab: "storage", help: "See what Ferry keeps on disk and free up space")
            }
            ToolbarItem(id: "settings") {
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Engines, defaults and system setup")
            }
            ToolbarShortcuts(model: model) { tab in
                UserDefaults.standard.set(tab, forKey: SettingsView.tabKey)
                openSettings()
            }
        }
    }
}

struct ToolbarShortcuts: CustomizableToolbarContent {
    let model: AppModel
    let openTab: (String) -> Void

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "engines", showsByDefault: false) {
            tabButton("Engines", "cpu", "engines", String(localized: "Settings ▸ Engines: update, reinstall or remove engines"))
        }
        ToolbarItem(id: "components", showsByDefault: false) {
            tabButton("Components", "shippingbox", "components", String(localized: "Settings ▸ Components: Windows libraries and optional downloads"))
        }
        ToolbarItem(id: "general", showsByDefault: false) {
            tabButton("General", "switch.2", "general", String(localized: "Settings ▸ General: theme, language, archives, Compatibility Check and Discord"))
        }
        ToolbarItem(id: "newGames", showsByDefault: false) {
            tabButton("New Games", "plus.app", "newGames", String(localized: "Settings ▸ New Games: what newly added games and apps start with"))
        }
        ToolbarItem(id: "system", showsByDefault: false) {
            tabButton("System", "lock.shield", "system", Platform.isIntel ? String(localized: "Settings ▸ System: folder access and repair") : String(localized: "Settings ▸ System: Rosetta, folder access and repair"))
        }
        ToolbarItem(id: "checkUpdates", showsByDefault: false) {
            Button { model.checkForUpdatesNow() } label: { Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath") }
                .help("Check for a new Ferry and new engines now")
        }
        ToolbarItem(id: "reportBug", showsByDefault: false) {
            Button { NSWorkspace.shared.open(URL(string: "https://github.com/rhyvo/Ferry/issues/new/choose")!) } label: {
                Label("Report a Bug", systemImage: "ladybug")
            }
            .help("Open a bug report on Ferry's GitHub")
        }
    }

    private func tabButton(_ title: LocalizedStringKey, _ icon: String, _ tab: String, _ help: String) -> some View {
        Button { openTab(tab) } label: { Label(title, systemImage: icon) }
            .help(help)
    }
}

extension ContentView {
    func settingsShortcut(_ title: LocalizedStringKey, _ icon: String, tab: String, help: LocalizedStringKey) -> some View {
        Button {
            UserDefaults.standard.set(tab, forKey: SettingsView.tabKey)
            openSettings()
        } label: { Label(title, systemImage: icon) }
        .help(help)
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case added, name, recent, engine
    static let key = "librarySort"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .added: return String(localized: "Date Added")
        case .name: return String(localized: "Name")
        case .recent: return String(localized: "Recently Played")
        case .engine: return String(localized: "Engine")
        }
    }
}

struct SelectedGameKey: FocusedValueKey { typealias Value = UUID }

extension FocusedValues {
    var selectedGame: UUID? {
        get { self[SelectedGameKey.self] }
        set { self[SelectedGameKey.self] = newValue }
    }
}

struct ErrorAlert: ViewModifier {
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .alert("Something went wrong", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
            .alert("Ferry", isPresented: Binding(
                get: { model.noticeMessage != nil },
                set: { if !$0 { model.noticeMessage = nil; model.noticeLink = nil } }
            )) {
                if let link = model.noticeLink { Button(link.title) { NSWorkspace.shared.open(link.url) } }
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.noticeMessage ?? "")
            }
            .alert("\(model.launchFailure?.name ?? String(localized: "The program")) closed right after starting",
                   isPresented: Binding(get: { model.launchFailure != nil }, set: { if !$0 { model.launchFailure = nil } }),
                   presenting: model.launchFailure) { failure in
                let logFix = failure.findings.first.map { !$0.switchesEngine } ?? false
                let firstFix = failure.findings.first?.fix
                let quickFix = firstFix == .reportMultiplyAdd || firstFix == .reportAllDX9Features
                if quickFix {
                    Button(firstFix == .reportAllDX9Features ? "Report Everything and Retry" : "Report MULTIPLYADD and Retry") {
                        model.retryWithFix(failure)
                    }
                    .keyboardShortcut(.defaultAction)
                }
                if let next = failure.next {
                    Button("Try \(next.short)") { model.retry(failure) }.keyboardShortcut(logFix || quickFix ? nil : .defaultAction)
                }
                if !quickFix || failure.next == nil {
                    Button("Troubleshoot…") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.troubleshootGame = failure.gameID }
                    }
                    .keyboardShortcut(!quickFix && (logFix || failure.next == nil) ? .defaultAction : nil)
                }
                Button("I Closed It", role: .cancel) {}
            } message: { failure in
                Text(launchFailureMessage(failure))
            }
            .alert("Free up \(DiskUsage.text(model.storageSuggestion ?? 0))?", isPresented: Binding(
                get: { model.storageSuggestion != nil },
                set: { if !$0 { model.storageSuggestion = nil } }
            )) {
                Button("Review") { model.showStorage = true }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("Some programs have Windows environments from engines they no longer use, or there are leftovers from removed programs. They aren't needed and can be deleted without losing saves.")
            }
            .alert("Low Power Mode is on", isPresented: Binding(
                get: { model.lowPowerPrompt != nil },
                set: { if !$0 { model.lowPowerPrompt = nil } }
            ), presenting: model.lowPowerPrompt) { id in
                Button("Play Anyway") {
                    model.lowPowerAcknowledged = true
                    DispatchQueue.main.async { model.play(id) }
                }
                Button("Open Battery Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("macOS slows the processor and graphics in Low Power Mode, so games run noticeably slower and their sound can crackle. Turn it off in System Settings ▸ Battery, or Control Center, for the best performance.")
            }
            .alert("\(model.rovPrompt.flatMap { model.game($0)?.name } ?? String(localized: "This game")) draws with ROV", isPresented: Binding(
                get: { model.rovPrompt != nil },
                set: { if !$0 { model.rovPrompt = nil } }
            ), presenting: model.rovPrompt) { id in
                Button("Turn On Hide ROV Support") {
                    if var g = model.game(id) { g.settings.hideROV = true; model.update(g) }
                }
                Button("Not Now", role: .cancel) {}
            } message: { _ in
                Text("Ferry noticed it uses rasterizer-ordered views (ROV), a drawing method D3DMetal says it supports but can show as a black screen or black objects. Hide ROV support makes the game use its ordinary method. If the game already looks right, you can leave it off.")
            }
            .alert("\(model.stallPrompt.flatMap { model.game($0)?.name } ?? String(localized: "This game")) got stuck waiting", isPresented: Binding(
                get: { model.stallPrompt != nil },
                set: { if !$0 { model.stallPrompt = nil } }
            ), presenting: model.stallPrompt) { id in
                Button("Turn Off Fast Sync") { model.apply(.fastSyncOff, to: id) }
                    .keyboardShortcut(.defaultAction)
                Button("Not Now", role: .cancel) {}
            } message: { _ in
                Text("Part of it waited more than a minute for another part. With Fast Sync on, that can leave textures blurry, loading screens stuck or sounds missing. Turning Fast Sync off for this game usually fixes it; you can turn it back on in its settings, and Troubleshoot keeps this suggestion.")
            }
            .alert("Turn on Anti-cheat (Linux engine) for \(model.linuxEngineOffer?.gameName ?? String(localized: "this game"))?",
                   isPresented: Binding(get: { model.linuxEngineOffer != nil }, set: { if !$0 { model.linuxEngineOffer = nil } }),
                   presenting: model.linuxEngineOffer) { offer in
                Button("Turn On") {
                    model.turnOnLinuxEngine(offer.gameID)
                    if offer.play { model.play(offer.gameID) }
                }
                .keyboardShortcut(.defaultAction)
                Button("Not Now", role: .cancel) { if offer.play { model.play(offer.gameID) } }
            } message: { offer in
                Text("\(offer.gameName) uses Easy Anti-Cheat. Its online play can only work on MetalSharp Wine's Linux engine, a beta, and only if the game allows Linux players (as on Steam Deck). Turn On sets its engine to Mullion with Anti-cheat (Linux engine) on, in a Windows environment of its own. You can change this in its settings.")
            }
            .alert("Also add \(model.pairOffer?.role.label?.lowercased() ?? String(localized: "the other program"))?",
                   isPresented: Binding(get: { model.pairOffer != nil }, set: { if !$0 { model.pairOffer = nil } }),
                   presenting: model.pairOffer) { offer in
                Button("Add \(offer.role.label ?? String(localized: "It"))") { model.addPartnerProgram(offer) }
                    .keyboardShortcut(.defaultAction)
                Button("Not Now", role: .cancel) {}
            } message: { offer in
                Text("\(offer.gameName) has a separate \(offer.role.label?.lowercased() ?? "") program, \(offer.program.lastPathComponent). Ferry can add it as its own entry, sharing this game's Windows environment and saves, so you can start either one directly instead of switching inside the game.")
            }
            .alert("\(model.installedOffer?.installer ?? String(localized: "The installer")) installed \(model.installedOffer?.programs.first?.name ?? String(localized: "a program"))",
                   isPresented: Binding(get: { model.installedOffer?.programs.count == 1 }, set: { if !$0 { model.installedOffer = nil } }),
                   presenting: model.installedOffer) { offer in
                Button("Use \(offer.programs[0].name) for This Entry") { model.useInstalledProgram(offer.programs[0], from: offer) }
                    .keyboardShortcut(.defaultAction)
                Button("Not Now", role: .cancel) {}
            } message: { offer in
                Text("Play still runs the installer. Ferry can start \(offer.programs[0].name) instead, with the engine the installer used. You can also choose a program later with Change Executable.")
            }
            .confirmationDialog("\(model.installedOffer?.installer ?? String(localized: "The installer")) installed \(model.installedOffer?.programs.count ?? 0) programs",
                                isPresented: Binding(get: { (model.installedOffer?.programs.count ?? 0) > 1 }, set: { if !$0 { model.installedOffer = nil } }),
                                titleVisibility: .visible, presenting: model.installedOffer) { offer in
                ForEach(offer.programs, id: \.exe) { program in
                    Button("Use \(program.name)") { model.useInstalledProgram(program, from: offer) }
                }
                Button("Not Now", role: .cancel) {}
            } message: { _ in
                Text("Play still runs the installer. Choose the program this entry should start instead; it keeps the engine the installer used. You can also choose later with Change Executable.")
            }
            .modifier(UpdatePrompts())
    }

    private func launchFailureMessage(_ f: LaunchFailure) -> String {
        let closedYourself = String(localized: "If you closed it yourself, you can ignore this.")
        if f.findings.first?.fix == .reportAllDX9Features {
            let fallback = String(localized: "It closed by itself again right after its DirectX 9 graphics started, even with MULTIPLYADD reported, so it's checking for something else Mach9 leaves out. As a fallback, Report Everything tells it the graphics can do everything DirectX 9 offers and starts it again on \(f.failed.short); parts of it may then look wrong, since Mach9 can't draw all of that.")
            let then = f.next.map { String(localized: "If it still closes or looks wrong, try \($0.short), which is slower but reports features like a Windows graphics card.") }
                ?? String(localized: "If it still closes or looks wrong, set Mach9 renderer to WineD3D in its settings (slower).")
            return closedYourself + "\n\n" + sentences(fallback, then, String(localized: "You can turn the fallback off again in its settings, under Advanced."))
        }
        if f.findings.first?.fix == .reportMultiplyAdd {
            return closedYourself + "\n\n" + String(localized: "It closed by itself a few seconds after its DirectX 9 graphics started, without an error. RenderWare games do that when the graphics don't list the MULTIPLYADD texture blend, which Mach9 can't draw yet. Report MULTIPLYADD lists it and starts it again on \(f.failed.short); wherever the game uses that blend, it gets a simpler one. You can turn it off again in its settings, under Advanced.")
        }
        let cantRun = String(localized: "If it closed on its own, or you closed it because it wasn't working (a black screen, an error, a freeze), \(f.failed.short) probably can't run it.")
        let next = f.next.map { String(localized: "Try \($0.short): it becomes its engine if it works.") } ?? String(localized: "There's no other engine left to try automatically.")
        if let found = f.findings.first {
            let cause = found.title.prefix(1).lowercased() + found.title.dropFirst()
            return closedYourself + "\n\n" + sentences(cantRun, next) + "\n\n" + String(localized: "Ferry read the log and found a likely cause: \(cause). Troubleshoot shows it and the fix.")
        }
        var text = closedYourself + "\n\n" + sentences(cantRun, next, String(localized: "Troubleshoot walks you through fixes for what you saw, including the log."))
        if !f.logTail.isEmpty { text += "\n\n" + String(localized: "End of the log:") + "\n" + f.logTail }
        return text
    }
}

struct LowDiskAlert: ViewModifier {
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .alert(model.lowDiskPrompt.map(lowDiskTitle) ?? "", isPresented: Binding(
                get: { model.lowDiskPrompt != nil },
                set: { if !$0 { model.lowDiskPrompt = nil } }
            ), presenting: model.lowDiskPrompt) { prompt in
                Button("Free Up Space…") { model.showStorage = true }
                switch prompt {
                case .play(let id): Button("Play Anyway") { model.play(id, spaceChecked: true) }
                case .update: Button("Update Anyway") { model.installUpdates(spaceChecked: true) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { prompt in
                Text(lowDiskMessage(prompt))
            }
    }

    private func lowDiskTitle(_ p: LowDiskPrompt) -> String {
        switch p {
        case .play: return String(localized: "Your Mac is almost out of space")
        case .update: return String(localized: "Not enough space to update")
        }
    }

    private func lowDiskMessage(_ p: LowDiskPrompt) -> String {
        switch p {
        case .play:
            return String(localized: "Only \(DiskSpace.text(model.freeBytes ?? 0)) is free. Games write saves, logs and settings as they run: with this little room they can crash, fail to start or lose progress, and Ferry may not get a log to say why. Free up a few GB first.")
        case .update(let needed, let free):
            return DiskSpace.updateMessage(needed: needed, free: free)
        }
    }
}

struct LowDiskBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let full = model.diskLevel == .full
        Banner(symbol: "externaldrive.badge.exclamationmark", kind: full ? .problem : .attention,
               title: full ? String(localized: "Your Mac is almost out of space") : String(localized: "Your Mac is running low on space"),
               text: String(localized: "\(DiskSpace.text(model.freeBytes ?? 0)) free. Games write saves, logs and settings as they run; without room they can crash, fail to start or lose progress.")) {
            Button("Not Now") { model.lowDiskHiddenAt = model.diskLevel }
                .help("Hide this until Ferry next opens, or until space gets lower")
            Button("Free Up Space…") { model.showStorage = true }
                .buttonStyle(.borderedProminent)
                .help("Ferry's Storage: old Windows environments and leftovers it doesn't need. macOS ▸ System Settings ▸ General ▸ Storage covers the rest of your Mac.")
        }
    }
}

struct LibraryUpdateBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Banner(symbol: "sparkles", kind: .neutral, title: String(localized: "New Windows libraries"),
               text: String(localized: "Includes a Visual C++ fix for D3DMetal games, plus .NET 6 and 8, PhysX and video codecs. New games and apps get them automatically after installing; for ones already in Ferry, use Reinstall Windows Libraries in their settings."),
               detail: { InstallWaitLine() }) {
            Button("Install") { model.runSetup() }
                .disabled(model.installBusy)
                .buttonStyle(.borderedProminent)
        }
    }
}

struct InstallWaitLine: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let wait = model.installWait {
            Text(wait).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct UpdateBanner: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager

    var body: some View {
        Banner(symbol: "sparkles", kind: .neutral, title: String(localized: "Updates available")) {
            ForEach(model.updateItems, id: \.title) { item in
                HStack(spacing: 6) {
                    Text("\(item.title) \(item.change)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = item.url { Link("What's new", destination: url).font(.caption) }
                }
            }
        } actions: {
            Button("Update") { model.installUpdates() }
                .buttonStyle(.borderedProminent)
        }
    }
}

struct FerryUpdateBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Banner(symbol: "sparkles", kind: .neutral, title: String(localized: "Ferry \(model.ferryUpdate ?? "") is available"),
               text: String(localized: "You have \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? String(localized: "an older version")). \(AppModel.updateHowTo(model.ferryUpdate ?? ""))")) {
            Button("Not Now") { model.ferryUpdateHidden = true }
                .help("Hide this until Ferry next opens")
            if let notes = ReleaseNotes.ferryURL(version: model.ferryUpdate ?? "") {
                Button("What's New") { NSWorkspace.shared.open(notes) }
                    .help("Open this version's release notes on GitHub")
            }
            Button("Download") { NSWorkspace.shared.open(AppModel.releasesPage) }
                .buttonStyle(.borderedProminent)
                .help("Open the new version's page on GitHub")
        }
    }
}

struct SetupView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    @State private var measured: [Component: Int]? = nil
    @State private var selectionVersion = 0

    private var showingProgress: Bool {
        model.setupRunning || model.setupSteps.values.contains { $0 != .pending }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 84, height: 84)
                    VStack(spacing: 6) {
                        Text("Set up Ferry")
                            .font(.largeTitle.weight(.bold))
                        Text(Platform.isIntel
                             ? "Install what Windows games and programs need on an Intel Mac, once. Ferry runs them on Wine Staging here; DirectX 12 games, Xbox PC games and anti-cheat need Apple silicon."
                             : "Install everything Windows games and programs need, once. After this, dropping in a game or app just works.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 460)
                    }

                    if !showingProgress {
                        ComponentChecklist { selectionVersion += 1 }
                            .frame(maxWidth: 520, alignment: .leading)
                    } else {
                    Card {
                        CardRows {
                            ForEach(SetupStep.allCases.filter(\.availableHere)) { step in
                                CardRowDivider(inset: 48)
                                let state = model.setupSteps[step] ?? .pending
                                ChecklistStep(number: number(step), done: state == .done, title: step.title, caption: step.detail,
                                              mark: state == .pending ? nil : AnyView(stateIcon(state)))
                            }
                        }
                    }
                    .frame(maxWidth: 480, alignment: .leading)
                    }

                    Text(Platform.isIntel
                         ? String(localized: "Engines come from the free, open-source Wine and DXVK builds on GitHub; Visual C++, DirectX and .NET come from Microsoft. You can keep using your Mac while it installs.")
                         : String(localized: "Engines come from the free, open-source Wine, Game Porting Toolkit, DXVK and MetalSharp builds on GitHub; Visual C++, DirectX and .NET come from Microsoft. You can keep using your Mac while it installs."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 460)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }

            Divider()

            VStack(spacing: 10) {
                if model.setupRunning {
                    TaskProgressBar(value: runtimes.progress)
                        .frame(maxWidth: 360)
                    Text(runtimes.task ?? model.status ?? String(localized: "Working…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let error = model.setupError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !model.setupRunning { SetupSpaceLine(measured: measured, ticks: selectionVersion) }
                Button {
                    model.runSetup()
                } label: {
                    Text(buttonTitle).frame(minWidth: 220)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.installBusy)
                if !model.setupRunning { InstallWaitLine() }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .modifier(ErrorAlert())
        .task(id: model.setupRunning) { measured = model.setupRunning ? nil : await model.downloadEstimates() }
    }

    private var buttonTitle: String {
        if model.setupRunning { return String(localized: "Installing…") }
        if model.setupError != nil { return String(localized: "Try Again") }
        return String(localized: "Install")
    }

    private func number(_ step: SetupStep) -> Int {
        (SetupStep.allCases.filter(\.availableHere).firstIndex(of: step) ?? 0) + 1
    }

    @ViewBuilder
    private func stateIcon(_ state: StepState) -> some View {
        switch state {
        case .pending:
            Image(systemName: "circle").foregroundStyle(.tertiary)
        case .running:
            ProgressView().controlSize(.small)
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
        case .skipped:
            Image(systemName: "minus.circle.fill").foregroundStyle(.orange)
        case .off:
            Image(systemName: "minus.circle").foregroundStyle(.tertiary).help("Not selected")
        }
    }
}

struct ComponentChecklist: View {
    var onChange: () -> Void = {}
    var showsStatus = false

    var body: some View {
        if showsStatus { cards } else { list }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: FerryUI.spacing) {
            ForEach([ComponentTier.required, .recommended, .optional, .beta], id: \.self) { tier in
                let components = Component.allCases.filter { $0.tier == tier && $0.listedHere }
                SectionHeading(tier.label, info: tier == .required
                               ? String(localized: "Ferry needs these to run Windows games and programs, so they can't be turned off.")
                               : tier == .beta
                               ? String(localized: "Experimental downloads, not part of setup. Each is installed only when you click its button, and used only where you turn it on.")
                               : nil)
                Card {
                    ForEach(components) { component in
                        ComponentRow(component: component, onChange: onChange, showsStatus: showsStatus)
                            .padding(.horizontal, FerryUI.rowHorizontal)
                            .padding(.vertical, FerryUI.rowVertical)
                        if component != components.last { CardDivider(inset: ComponentRow.dividerInset) }
                    }
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: FerryUI.spacing) {
            ForEach([ComponentTier.required, .recommended, .optional], id: \.self) { tier in
                let components = Component.allCases.filter { $0.tier == tier && $0.listedHere }
                VStack(alignment: .leading, spacing: FerryUI.controlSpacing) {
                    SectionHeading(tier.label)
                    if tier == .required {
                        Text("Ferry needs these to run Windows games and programs, so they can't be turned off.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, FerryUI.captionGap)
                    }
                    Card {
                        ForEach(components) { component in
                            ComponentRow(component: component, onChange: onChange, showsStatus: showsStatus)
                                .padding(.horizontal, FerryUI.rowHorizontal)
                                .padding(.vertical, FerryUI.rowVertical)
                            if component != components.last { CardDivider(inset: ComponentRow.dividerInset) }
                        }
                    }
                }
            }
        }
    }
}

struct ComponentInstallStatus: View {
    @EnvironmentObject var model: AppModel
    let component: Component

    var body: some View {
        let status = model.componentStatus[component]
        VStack(alignment: .trailing, spacing: 4) {
            if model.installingComponent == component {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Installing…").font(.caption).foregroundStyle(.secondary)
                }
            } else if status?.installed == true {
                Label("Installed", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                Button("Install Now") { model.installComponentNow(component) }
                    .controlSize(.small)
                    .disabled(component.needs != nil || model.installingComponent != nil || model.setupRunning || model.updating || !model.setupComplete)
                if let missing = status?.missingFrom, !missing.isEmpty {
                    Text("Missing from \(missing.map(\.engineName).joined(separator: ", "))")
                        .font(.caption2).foregroundStyle(.orange)
                        .multilineTextAlignment(.trailing)
                } else {
                    Text("Not installed").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(minWidth: 110, alignment: .trailing)
    }
}

struct ComponentRow: View {
    @EnvironmentObject var model: AppModel
    let component: Component
    let onChange: () -> Void
    let showsStatus: Bool
    @AppStorage private var isOn: Bool

    init(component: Component, onChange: @escaping () -> Void, showsStatus: Bool = false) {
        self.component = component
        self.onChange = onChange
        self.showsStatus = showsStatus
        _isOn = AppStorage(wrappedValue: component.tier == .recommended, component.defaultsKey)
    }

    static let controlColumn: CGFloat = 18
    static let dividerInset = FerryUI.rowHorizontal + controlColumn + FerryUI.spacing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: FerryUI.smallSpacing) {
                if component.tier == .required {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                        .help("Required")
                } else if component.tier == .beta {
                    Image(systemName: "flask")
                        .foregroundStyle(.orange)
                        .frame(width: 16)
                        .help("Optional beta download")
                } else {
                    Toggle("", isOn: $isOn)
                        .toggleStyle(.themedCheckbox)
                        .labelsHidden()
                        .disabled(component.needs != nil)
                        .onChange(of: isOn) { _, _ in onChange() }
                }
            }
            .frame(width: showsStatus ? Self.controlColumn : nil, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(component.shownTitle).font(.callout.weight(.medium))
                    TierBadge(tier: component.tier)
                    if showsStatus, EngineSettings.firstSentence(component.detail) != component.detail {
                        InfoButton(text: component.detail)
                    }
                }
                Text(showsStatus ? EngineSettings.firstSentence(component.detail) : component.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let needs = component.needs {
                    Text(needs).font(.caption2).foregroundStyle(.secondary)
                } else if component.tier != .required, !isOn, model.componentStatus[component]?.installed != true,
                   let without = component.withoutIt {
                    Text(without)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if showsStatus && component.tier != .required { ComponentInstallStatus(component: component) }
        }
    }

}

struct TierBadge: View {
    let tier: ComponentTier
    @AppStorage(Theme.key) private var stored = ""

    var body: some View {
        switch tier {
        case .required, .optional: Badge(tier.badge, kind: .neutral)
        case .recommended: Badge(tier.badge, color: Theme.tint(stored) ?? .accentColor)
        case .beta: Badge(tier.badge, kind: .attention)
        }
    }
}

struct ComponentSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var ticks = 0

    var body: some View {
        CardPage {
            let summary = self.summary
            StatusCard(symbol: "shippingbox", tint: Color(summary.kind), title: String(localized: "Components"), status: summary) {
                EmptyView()
            }
            ComponentChecklist(onChange: { ticks += 1 }, showsStatus: true)
            Card {
                CardRow(symbol: "arrow.clockwise") {
                    HStack(spacing: FerryUI.smallSpacing) {
                        Button("Run Setup Again") { model.runSetup() }
                            .disabled(model.setupRunning || model.updating || model.installingComponent != nil)
                        InfoButton(text: String(localized: "Install Now adds one component right away. The ticks decide what Run Setup Again installs; unticking doesn't remove anything. Games already in Ferry get new Windows libraries from Reinstall Windows Libraries in their settings."))
                        InstallWaitLine()
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.top, FerryUI.spacing)
        }
        .onAppear { model.refreshComponentStatus() }
        .onChange(of: model.updating) { _, _ in model.refreshComponentStatus() }
        .onChange(of: model.setupRunning) { _, _ in model.refreshComponentStatus() }
    }

    private var summary: FerryStatus {
        let _ = ticks
        let listed = Component.allCases.filter { $0.listedHere && $0.needs == nil && ($0.tier == .recommended || $0.tier == .optional) }
        let missing = listed.filter { Component.isOn($0) && model.componentStatus[$0]?.installed == false }.map(\.shownTitle)
        let recommended = listed.filter { $0.tier == .recommended && model.componentStatus[$0]?.installed == false }.count
        return ComponentsSummary.of(missing: missing, notInstalledRecommended: recommended, loaded: !model.componentStatus.isEmpty)
    }
}

struct TaskProgressBar: View {
    let value: Double?

    var body: some View {
        if let value {
            ProgressView(value: value)
        } else {
            ProgressView().progressViewStyle(.linear)
        }
    }
}

struct DropZone: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    let targeted: Bool
    let compact: Bool

    var body: some View {
        let slim = compact && !targeted
        let shape = RoundedRectangle(cornerRadius: slim ? FerryUI.cornerRadius : 18, style: .continuous)
        let message = runtimes.task ?? model.status
        Button {
            if runtimes.task == nil { model.chooseFile() }
        } label: {
            ZStack {
                shape.fill(targeted ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(FerryUI.fill))
                shape.strokeBorder(style: StrokeStyle(lineWidth: slim ? 1.5 : 2, dash: slim ? [6, 5] : [8, 6]))
                    .foregroundStyle(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.45)))
                if let message {
                    if slim {
                        HStack(spacing: FerryUI.headerSpacing) {
                            TaskProgressBar(value: runtimes.progress)
                                .frame(width: 140)
                            Text(message)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        .padding(.horizontal, FerryUI.padding)
                        .padding(.vertical, FerryUI.rowVertical)
                    } else {
                        VStack(spacing: FerryUI.spacing) {
                            TaskProgressBar(value: runtimes.progress)
                                .frame(maxWidth: 300)
                            Text(message)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(FerryUI.pagePadding)
                    }
                } else if slim {
                    HStack(spacing: FerryUI.spacing) {
                        Image(systemName: "arrow.down.app")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        Text("Drop a Windows game or app here, or click to add one")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, FerryUI.padding)
                    .padding(.vertical, FerryUI.headerSpacing)
                } else {
                    VStack(spacing: FerryUI.spacing) {
                        Image(systemName: "arrow.down.app")
                            .font(.system(size: 42, weight: .light))
                            .foregroundStyle(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary))
                        Text("Drop a Windows game or app here")
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(".exe, .msi or .bat to add it, or a folder or .zip/.rar/.7z to check it first")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(FerryUI.pagePadding)
                }
            }
            .frame(minHeight: slim ? 48 : 190)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(message == nil ? "Add a Windows game or app (⌘O)" : "")
        .accessibilityLabel(message ?? String(localized: "Add a Windows game or app"))
        .accessibilityHint(message == nil ? "Opens a file picker. You can also drop a program, folder or archive onto Ferry's window." : "")
    }
}

struct TroubleshootTarget: Identifiable { let id: UUID }

struct GameIconView: View {
    @EnvironmentObject var model: AppModel
    let game: Game
    let side: CGFloat

    var body: some View {
        if let image = model.icon(for: game) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous))
        } else {
            Image(systemName: "gamecontroller.fill")
                .font(side > 40 ? .title : .title3)
                .foregroundStyle(.tint)
                .frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).fill(.tint.opacity(0.14)))
        }
    }
}

struct GameRow: View {
    @EnvironmentObject var model: AppModel
    let game: Game
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            GameIconView(game: game, side: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.name).font(.headline).lineLimit(1)
                details.font(.caption).lineLimit(1)
            }
            .help(game.name)
            .accessibilityElement(children: .combine)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer(minLength: 8)
            if model.preparing.contains(game.id) {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Starting \(game.name)")
            } else if model.running.contains(game.id) {
                Button { model.stop(game.id) } label: { Label("Stop", systemImage: "stop.fill") }
                    .accessibilityLabel("Stop \(game.name)")
            } else {
                Button { model.play(game.id) } label: { Label("Play", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Play \(game.name)")
            }
            Button { model.settingsGame = game.id } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings for \(game.name) (⌘I)")
            .accessibilityLabel("Settings for \(game.name)")
            Menu {
                GameActions(game: game)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More for \(game.name): Troubleshoot, Mods, Show Log and more")
            .accessibilityLabel("More for \(game.name)")
        }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.primary.opacity(hovering ? 0.05 : 0))
            .padding(.horizontal, -6))
        .onHover { hovering = $0 }
        .accessibilityActions {
            Button("Settings") { model.settingsGame = game.id }
            Button("Troubleshoot") { model.troubleshootGame = game.id }
            Button("Mods") { model.modsGame = game.id }
            Button("Show Logs") { model.showLog(game.id, "game") }
            Button("Show Files in Finder") { model.showGameInFinder(game.id) }
        }
    }

    @ViewBuilder private var details: some View {
        let line = Text(model.subtitle(for: game)).foregroundStyle(.secondary)
        if model.running.contains(game.id), let start = model.startedAt[game.id] {
            TimelineView(.periodic(from: start, by: 30)) { context in
                line + Text(" · ").foregroundStyle(.secondary)
                    + Text("Running · \(Self.duration(from: start, to: context.date))").foregroundStyle(.tint)
            }
        } else if let last = game.lastPlayed {
            line + Text(" · Played \(last, format: .relative(presentation: .named))").foregroundStyle(.secondary)
        } else {
            line
        }
    }

    static func duration(from start: Date, to now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(start) / 60))
        if minutes < 1 { return String(localized: "just started") }
        if minutes < 60 { return String(localized: "\(minutes) min") }
        return minutes % 60 == 0 ? String(localized: "\(minutes / 60) h") : String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }
}

struct GameActions: View {
    @EnvironmentObject var model: AppModel
    let game: Game

    var body: some View {
        if model.running.contains(game.id) {
            Button("Stop") { model.stop(game.id) }
        } else {
            Button("Play") { model.play(game.id) }
        }
        Button("Settings…") { model.settingsGame = game.id }
        Divider()
        Button("Open C: Drive") { model.openDriveC(game.id) }
        Button("Show Files in Finder") { model.showGameInFinder(game.id) }
        Button("Make Mac Shortcut") { model.makeShortcut(game.id) }
        Button("Show Logs") { model.showLog(game.id, "game") }
        Button("Troubleshoot…") { model.troubleshootGame = game.id }
        Button("Mods…") { model.modsGame = game.id }
        Button("Ask the Assistant…") { model.openAssistant(for: game.id) }
        Divider()
        Button("Add Program to This Environment…") { model.addProgram(toEnvironmentOf: game.id) }
    }
}

extension AppModel {
    func settingContext(_ g: Game) -> SettingContext {
        SettingContext(settings: g.settings, engine: resolvedEngine(g), graphics: g.graphics, arch: g.arch,
                       dgVoodooInstalled: componentStatus[.dgVoodoo]?.installed ?? false,
                       kosmicKrispAvailable: runtimes.kosmicKrispDriver() != nil,
                       intelMullionInstalled: runtimes.info[.x64] != nil, mach9Available: Platform.mach9Available,
                       sharedEnvironmentOwner: g.sharedWith == nil ? nil : environmentOwner(of: g).name,
                       noun: g.noun, rosettaAvailable: runtimes.rosetta, betaDXVKInstalled: betaDXVK32() != nil,
                       dxmtInstalled: componentStatus[.dxmt]?.installed ?? false,
                       legacyDirectXInstalled: componentStatus[.legacyDirectX]?.installed ?? false,
                       webView2Installed: webView2Installed, usesSDKXAudio2: usesSDKXAudio2(g),
                       hasFrameLimiter: hasFrameLimiter(g), vsyncHelperMissing: vsyncHelperMissing(g), displayHz: Platform.displayHz,
                       betaDXVKVersion: betaDXVKVersion, upstreamDXMTVersion: upstreamDXMTVersion,
                       isGDK: g.framework == GDKGame.framework, ownEngine: ownEngineChoice(g),
                       linuxEngineInstalled: linuxEngineWine() != nil, ferryEngineInstalled: runtimes.info[.ferry] != nil,
                       mach9Version: runtimes.info[.mach9]?.version, metalVRInstalled: runtimes.info[.metalvr] != nil,
                       engineHasFastSync: engineHasFastSync(g), engineInstalled: runtimes.info[runtimeKind(g)] != nil,
                       ferryEngineVersion: runtimes.info[.ferry]?.version, metalVulkanNeeds: metalVulkanNeeds)
    }
}

extension AppModel {
    func fixContext(_ g: Game, for symptom: Symptom? = nil) -> FixContext {
        FixContext(setting: settingContext(g), fallbackOrder: fallbackOrder(for: g),
                   lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled, rovSeen: g.rovSeen,
                   learnedTessellation: g.learnedTessellation, usesUpstreamDXMT: usesUpstreamDXMT(g, engine: resolvedEngine(g)),
                   componentInstalled: Set(componentStatus.filter { $0.value.installed }.map { $0.key.rawValue }),
                   freeBytes: freeBytes, antiCheat: antiCheatReport(g), isSteamEntry: g.name == "Steam" && g.sharedWith == nil,
                   shipsDLSS: symptom == .noDLSS && resolvedEngine(g) == .mullion ? shipsDLSS(g) : nil,
                   rockstarLauncher: TroubleshootFixes.isRockstarLauncher(g.exePath))
    }
}

struct SettingsView: View {
    @AppStorage(SettingsView.tabKey) private var tab = "engines"
    static let tabKey = "settingsTab"

    @MainActor static func open(tab: String, with openSettings: OpenSettingsAction) {
        UserDefaults.standard.set(tab, forKey: tabKey)
        openSettings()
    }

    var body: some View {
        TabView(selection: $tab) {
            EngineSettings().tabItem { Label("Engines", systemImage: "cpu") }.tag("engines")
            ComponentSettings().tabItem { Label("Components", systemImage: "shippingbox") }.tag("components")
            DefaultSettings().tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            NewGameSettings().tabItem { Label("New Games", systemImage: "plus.app") }.tag("newGames")
            SystemSettings().tabItem { Label("System", systemImage: "lock.shield") }.tag("system")
            StreamingSettings().tabItem { Label("Streaming", systemImage: "tv") }.tag("streaming")
            StorageView(showsDone: false).tabItem { Label("Storage", systemImage: "internaldrive") }.tag("storage")
            AISettingsView().tabItem { Label("AI", systemImage: "sparkles") }.tag("ai")
        }
        .frame(minWidth: 620, idealWidth: 660, minHeight: 560, idealHeight: 640)
    }
}

struct EngineSettings: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    @State private var error: String? = nil
    @State private var spaceAsk: SpaceAsk? = nil
    @State private var goingBack: RuntimeKind? = nil
    @State private var chosenGoBack: (RuntimeKind, String)? = nil
    @AppStorage("autoUpdateCheck") private var autoUpdateCheck = true
    @AppStorage("checkOnLaunch") private var checkOnLaunch = true

    var body: some View {
        VStack(spacing: 0) {
            CardPage {
                let updates = UpdatesStatus.of(updates: runtimes.availableUpdates.count, checking: runtimes.checkingForUpdates)
                StatusCard(symbol: "arrow.triangle.2.circlepath", tint: Color(updates.kind), title: String(localized: "Updates"),
                           status: updates) {
                    Button { model.checkForUpdatesNow() } label: { Label("Check for Updates", systemImage: "arrow.clockwise") }
                        .disabled(runtimes.checkingForUpdates || busy)
                    if !runtimes.availableUpdates.isEmpty {
                        Button { model.installUpdates() } label: { Label("Update All", systemImage: "arrow.down.circle") }
                            .buttonStyle(.borderedProminent)
                            .disabled(busy)
                    }
                } secondary: {
                    EmptyView()
                } notes: {
                    Text(lastCheckedText).font(.caption).foregroundStyle(.secondary)
                    Toggle("Check for updates automatically", isOn: $autoUpdateCheck)
                        .help("Checks for new versions of Ferry and its engines and components once a day, and tells you when updates are available.")
                    Toggle("Check for updates when Ferry opens", isOn: $checkOnLaunch)
                        .help("Checks for new versions of Ferry and its engines and components each time Ferry opens, so updates show up as soon as they're out.")
                }

                SectionHeading(String(localized: "Engines"))
                ForEach([RuntimeKind.gptk, .x64, .staging, .ferry, .dxvk, .arm64, .mach9, .metalvr, .sunshine, .metalvulkan]
                    .filter { $0.availableHere && (![.x64, .ferry, .metalvr, .sunshine, .metalvulkan].contains($0) || runtimes.info[$0] != nil) }) { kind in
                    Card {
                        engineCard(kind)
                    }
                }
            }

            if let task = runtimes.task ?? model.status {
                HStack {
                    TaskProgressBar(value: runtimes.progress).frame(width: 160)
                    Text(task).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
        }
        .alert("Couldn't finish", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
        .task {
            await runtimes.lookUpEarlierReleases()
            #if !FERRY_RELEASE
            if let raw = ProcessInfo.processInfo.environment["FERRY_DEV_GOBACK"], let kind = RuntimeKind(rawValue: raw) { goingBack = kind }
            #endif
        }
        .sheet(item: $goingBack, onDismiss: {
            if let (kind, tag) = chosenGoBack {
                chosenGoBack = nil
                withSpaceCheck(kind, action: String(localized: "Go Back Anyway")) { try await model.goBack(kind, to: tag) }
            }
        }) { kind in
            EngineGoBackSheet(kind: kind, installed: runtimes.info[kind]?.version ?? "",
                              releases: runtimes.earlier[kind] ?? [], skipped: runtimes.skipped(kind)) { tag in
                chosenGoBack = (kind, tag)
            }
        }
        .alert("Not enough space to update", isPresented: Binding(get: { spaceAsk != nil }, set: { if !$0 { spaceAsk = nil } }),
               presenting: spaceAsk) { ask in
            Button("Free Up Space…") { UserDefaults.standard.set("storage", forKey: SettingsView.tabKey) }
            Button(ask.action) { perform(ask.run) }
            Button("Cancel", role: .cancel) {}
        } message: { ask in
            Text(DiskSpace.updateMessage(needed: ask.needed, free: ask.free))
        }
    }

    struct SpaceAsk {
        let needed: Int64
        let free: Int64
        let action: String
        let run: () async throws -> Void
    }

    private func withSpaceCheck(_ kind: RuntimeKind, action: String = String(localized: "Update Anyway"), _ work: @escaping () async throws -> Void) {
        if let free = DiskUsage.free(at: Paths.root), let needed = DiskSpace.updateShortfall(free: free, engines: [kind]) {
            spaceAsk = SpaceAsk(needed: needed, free: free, action: action, run: work)
        } else {
            perform(work)
        }
    }

    private var busy: Bool { runtimes.task != nil || model.setupRunning || model.updating }

    private func engineCard(_ kind: RuntimeKind) -> some View {
        let users = model.games.filter { model.runtimeKind($0) == kind }.map(\.name)
        let tracksUsage = ![.metalvr, .sunshine, .metalvulkan].contains(kind)
        let usage = runtimes.updateAvailable(kind) ? nil : versionUsage(kind)
        let status = EngineCardStatus.of(installed: runtimes.info[kind]?.version,
                                         latest: runtimes.updateAvailable(kind) ? runtimes.latest[kind] ?? "" : nil,
                                         inUse: usage ?? !users.isEmpty, tracksUsage: tracksUsage,
                                         usageShownElsewhere: usage != nil)
        return HStack(alignment: .center, spacing: FerryUI.spacing) {
            IconTile(symbol: kind.cardSymbol, tint: runtimes.info[kind] == nil ? .secondary : nil, size: 28)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: FerryUI.smallSpacing) {
                    Text(kind.title).font(.headline)
                        .info(kind.blurb)
                    if [.x64, .ferry, .metalvr].contains(kind) { Badge(String(localized: "Beta"), kind: .attention) }
                    Spacer(minLength: FerryUI.controlSpacing)
                    if runtimes.info[kind] != nil && !runtimes.updateAvailable(kind) {
                        Text(versionText(kind)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(Self.firstSentence(kind.blurb)).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: FerryUI.controlSpacing) {
                    StatusDot(runtimes.info[kind] == nil ? FerryStatus(kind: status.kind, symbol: status.symbol, text: versionText(kind)) : status)
                    if runtimes.updateAvailable(kind), let url = kind.notesURL(tag: runtimes.latest[kind] ?? "") {
                        Link("What's new", destination: url).font(.callout)
                    }
                }
                if let waiting = runtimes.waitsForFerry[kind] {
                    Label(MetalVulkan.waitsText(waiting), systemImage: "clock").font(.caption).foregroundStyle(.secondary)
                }
                if runtimes.info[kind] != nil && ![.metalvr, .sunshine, .metalvulkan].contains(kind) && !(users.isEmpty && usage != nil) {
                    Text(users.isEmpty ? String(localized: "Not used by any game or app right now")
                         : String(localized: "Used by \(ListFormatter.localizedString(byJoining: users))"))
                        .font(.caption)
                        .foregroundStyle(users.isEmpty ? .tertiary : .secondary)
                        .lineLimit(2)
                }
                if kind == .gptk, runtimes.info[.x64] != nil {
                    Label("D3DMetal games run on D3DMetal 4 (beta) below. Remove that to use this one again.", systemImage: "arrow.down.circle")
                        .font(.caption)
                        .foregroundStyle(.tint)
                }
                engineButtons(kind)
                    .padding(.top, 2)
                if runtimes.info[kind] != nil, let why = goBackUnavailable(kind) {
                    Text(why).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if kind == .gptk {
                    d3dmetalButtons
                    if runtimes.info[.x64] == nil && !runtimes.hasD3DMetalBackup {
                        Text("Only after importing a newer D3DMetal: it goes back to the one the Game Porting Toolkit came with.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, FerryUI.rowHorizontal)
        .padding(.vertical, FerryUI.padding)
    }

    private func engineButtons(_ kind: RuntimeKind) -> some View {
        FlowRow {
            if runtimes.updateAvailable(kind) {
                Button { withSpaceCheck(kind) { try await model.updateEngine(kind) } } label: { Label(actionTitle(kind), systemImage: "arrow.down.circle") }
                    .buttonStyle(.borderedProminent)
            } else {
                Button { withSpaceCheck(kind) { try await model.updateEngine(kind) } } label: { Label(actionTitle(kind), systemImage: "arrow.down.circle") }
            }
            let unavailable = goBackUnavailable(kind)
            Button { goingBack = kind } label: { Label("Go Back to an Earlier Version…", systemImage: "clock.arrow.circlepath") }
                .disabled(unavailable != nil)
                .help(unavailable ?? String(localized: "Lists the earlier versions of \(kind.title) to choose one to go back to."))
            Button(role: .destructive) { model.removeEngine(kind) } label: { Label("Remove", systemImage: "trash") }
                .disabled(runtimes.info[kind] == nil)
                .help(runtimes.info[kind] == nil ? String(localized: "It isn't installed.") : kind.removeHelp)
        }
        .disabled(busy)
    }

    private var d3dmetalButtons: some View {
        let d3dmetal4 = runtimes.info[.x64] != nil
        return FlowRow {
            Button { importD3DMetal() } label: { Label("Import Newer D3DMetal…", systemImage: "square.and.arrow.down") }
                .disabled(d3dmetal4)
                .help(d3dmetal4 ? "D3DMetal games run on D3DMetal 4 (beta) while it's installed. Remove it to use an imported D3DMetal."
                      : "Use the D3DMetal from Apple's \"Evaluation environment for Windows games\" .dmg")
            Button { runtimes.restoreBundledD3DMetal() } label: { Label("Restore Bundled Version", systemImage: "arrow.uturn.backward") }
                .disabled(d3dmetal4 || !runtimes.hasD3DMetalBackup)
                .help(runtimes.hasD3DMetalBackup ? "Goes back to the D3DMetal the Game Porting Toolkit came with."
                      : "Only after importing a newer D3DMetal: it goes back to the one the Game Porting Toolkit came with.")
        }
        .disabled(busy)
    }

    private func goBackUnavailable(_ kind: RuntimeKind) -> String? {
        if runtimes.info[kind] == nil { return String(localized: "It isn't installed.") }
        if runtimes.earlierUnreachable.contains(kind) { return String(localized: "Couldn't reach GitHub to list earlier versions. Check your connection, then open Settings again.") }
        guard let list = runtimes.earlier[kind] else { return String(localized: "Looking up earlier versions…") }
        return list.isEmpty ? String(localized: "There's no earlier version of \(kind.title) for this Mac.") : nil
    }

    static func firstSentence(_ text: String) -> String {
        if let end = text.range(of: ". ") { return String(text[..<end.lowerBound]) + "." }
        if let end = text.range(of: "。"), end.upperBound < text.endIndex { return String(text[..<end.upperBound]) }
        return text
    }

    private var lastCheckedText: String {
        guard let date = runtimes.lastUpdateCheck else { return String(localized: "Not checked yet") }
        let formatter = RelativeDateTimeFormatter()
        return String(localized: "Last checked \(formatter.localizedString(for: date, relativeTo: Date()))")
    }

    private func actionTitle(_ kind: RuntimeKind) -> String {
        if runtimes.info[kind] == nil { return String(localized: "Install") }
        return runtimes.updateAvailable(kind) ? String(localized: "Update") : String(localized: "Reinstall")
    }

    private func versionText(_ kind: RuntimeKind) -> String {
        guard let info = runtimes.info[kind] else { return String(localized: "Not installed — downloads automatically when a game or app needs it") }
        if let imported = info.d3dmetalImported { return "\(info.version) · D3DMetal \(imported)" }
        switch versionUsage(kind) {
        case true?: return String(localized: "\(info.version) · D3DMetal \(runtimes.x64D3DMetalVersion ?? "") · Wine 11 · In use")
        case false?: return String(localized: "\(info.version) · Not in use")
        case nil: return info.version
        }
    }

    private func versionUsage(_ kind: RuntimeKind) -> Bool? {
        guard let info = runtimes.info[kind], info.d3dmetalImported == nil else { return nil }
        if kind == .x64, runtimes.x64D3DMetalVersion != nil { return true }
        if kind == .gptk, runtimes.info[.x64] != nil { return false }
        return nil
    }

    private func perform(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = error.localizedDescription }
        }
    }

    private func importD3DMetal() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dmg") ?? .diskImage]
        panel.message = String(localized: "Choose Apple's Game Porting Toolkit .dmg (Evaluation environment for Windows games)")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform { try await runtimes.importD3DMetal(from: url) }
    }
}

extension RuntimeKind {
    var cardSymbol: String {
        switch self {
        case .gptk: return "apple.logo"
        case .x64: return "cpu"
        case .staging: return "wineglass"
        case .ferry: return "ferry"
        case .dxvk: return "square.stack.3d.up"
        case .arm64: return "memorychip"
        case .mach9: return "bolt"
        case .metalvr: return "eyeglasses"
        case .sunshine: return "sun.max"
        case .metalvulkan: return "mountain.2"
        }
    }
}

struct DefaultSettings: View {
    static var translationReportURL: URL { translationReport(language: Bundle.main.preferredLocalizations.first ?? "en") }

    @AppStorage("discordPresence") private var discordPresence = true
    @AppStorage("discordFallbackID") private var discordFallbackID = ""
    @AppStorage("discordShowFerry") private var discordShowFerry = true
    @AppStorage(UnpackDestination.defaultsKey) private var unpackDestination = UnpackDestination.games.rawValue
    @AppStorage(UnpackDestination.customFolderKey) private var unpackCustomFolder = ""
    @AppStorage("deleteArchiveAfterAdd") private var deleteArchiveAfterAdd = false
    @AppStorage(GameWiki.defaultsKey) private var onlineLookup = true
    @EnvironmentObject var model: AppModel

    var body: some View {
        CardPage {
            SectionHeading(String(localized: "Appearance"))
            Card {
                CardRow(symbol: "paintpalette") { ThemeColorSetting() }
            }

            SectionHeading(String(localized: "Language"))
            Card {
                let howTo = String(localized: "Ferry uses your Mac's language. To pick another one for Ferry only, open System Settings ▸ General ▸ Language & Region and add Ferry under Applications.")
                let machine = String(localized: "Translations other than English are made by machine and haven't been reviewed yet, so some may read oddly or be wrong.")
                CardRow(symbol: "globe") {
                    VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
                        HStack(spacing: FerryUI.smallSpacing) {
                            Text(EngineSettings.firstSentence(howTo)).fixedSize(horizontal: false, vertical: true)
                            InfoButton(text: howTo + "\n\n" + machine)
                        }
                        Link("Report a Bad Translation…", destination: Self.translationReportURL)
                            .help("Opens a new issue on Ferry's GitHub, with the language filled in")
                    }
                }
            }

            SectionHeading(String(localized: "Games and Apps from Archives"))
            Card {
                CardRow(symbol: "archivebox") {
                    HStack(spacing: FerryUI.controlSpacing) {
                        Text("Unpack to")
                        Spacer(minLength: FerryUI.controlSpacing)
                        Picker("Unpack to", selection: $unpackDestination) {
                            ForEach(UnpackDestination.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .info(String(localized: "Where games and apps that come as .zip, .rar or .7z archives (including multi-part ones like .part1.rar or .7z.001) are unpacked, so adding them is instant. Ferry checks there's enough free space first. \"Next to the archive\" keeps the game on the same drive as the archive, e.g. a big external drive."))
                    }
                }
                CardDivider()
                let customFolder = unpackDestination == UnpackDestination.custom.rawValue
                CardRow(symbol: "folder") {
                    LabeledContent {
                        HStack {
                            Text(unpackCustomFolder.isEmpty ? String(localized: "None chosen yet") : (unpackCustomFolder as NSString).abbreviatingWithTildeInPath)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                            Button("Choose…") { chooseUnpackFolder() }
                        }
                    } label: {
                        let needs = customFolder ? nil : String(localized: "Only with Unpack to set to \"\(UnpackDestination.custom.title)\".")
                        Text(String(localized: "Folder")).foregroundStyle(needs == nil ? .primary : .tertiary)
                        if let needs { Text(needs).font(.caption).foregroundStyle(.secondary) }
                    }
                    .disabled(!customFolder)
                }
                CardDivider()
                CardRow(symbol: "trash") {
                    Toggle("Permanently delete archives after adding what's in them", isOn: $deleteArchiveAfterAdd)
                        .info(String(localized: "Deletes an archive for good, not to the Trash, and only once the game or app in it is unpacked and safely in place."))
                }
            }
            Text(".zip, .rar and .7z games and apps are unpacked straight into this folder.").cardFooter()

            SectionHeading(String(localized: "Compatibility Check"))
            Card {
                CardRow(symbol: "magnifyingglass") {
                    Toggle("Look up games online when needed", isOn: $onlineLookup)
                        .info(String(localized: "When Ferry can't tell from a program's files which graphics it uses (DirectX 9, 11, Vulkan…), it looks the game up on PCGamingWiki, a community database of PC games, and checks it for anti-cheat. Each game is looked up once, and Ferry ignores a page unless its title matches the game."))
                }
            }
            Text("Only the game's name is sent, to PCGamingWiki.").cardFooter()

            SectionHeading(String(localized: "Discord"))
            Card {
                CardRow(symbol: "person.2.wave.2") {
                    Toggle("Show the current game on Discord", isOn: $discordPresence)
                        .info(String(localized: "Sets your Discord status to the game you're playing, through the Discord app on this Mac. Games Discord recognizes, like Call of Duty: Black Ops II, show with their real name and icon, plus \"Playing through Ferry on Mac\". Each game's settings can hide it from Discord."))
                }
                CardDivider()
                CardRow(symbol: "number") {
                    VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
                        Text("Ferry's Discord Application ID (optional)")
                            .foregroundStyle(discordPresence ? .primary : .tertiary)
                        if !discordPresence { Text(Self.discordNeedsPresence).font(.caption).foregroundStyle(.secondary) }
                        TextField("Ferry's Discord Application ID (optional)", text: $discordFallbackID,
                                  prompt: Text("For example, 1234567890123456789"))
                            .labelsHidden()
                            .disabled(!discordPresence)
                    }
                }
                CardDivider()
                CardRow(symbol: "app.badge") {
                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                        Toggle("Show \"Playing Ferry\" while Ferry is open", isOn: $discordShowFerry)
                            .info(String(localized: "Shows Ferry itself on Discord while it's open. Needs a Ferry application ID."))
                            .disabled(!discordPresence || discordFallbackID.isEmpty)
                        if !discordPresence {
                            Text(Self.discordNeedsPresence).font(.caption).foregroundStyle(.secondary)
                        } else if discordFallbackID.isEmpty {
                            Text("Needs Ferry's Discord Application ID above.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                CardDivider()
                CardRow(symbol: "questionmark.circle") {
                    FlowRow {
                        HStack(spacing: FerryUI.smallSpacing) {
                            Text("Setting up a Ferry application ID")
                            InfoButton(text: String(localized: "With a Ferry application ID, games Discord doesn't know (most fan games) show as \"Playing Ferry\" with the game's name, and Ferry itself can show while it's open.\n\n1. Create an application named \"Ferry\" at discord.com/developers/applications and paste its Application ID above.\n2. Click Save Ferry's Icon for Discord.\n3. Upload the icon as the App Icon (General Information) and as an art asset named exactly \"ferry\" (Rich Presence ▸ Art Assets)."))
                        }
                        Button { model.saveIconForDiscord() } label: { Label("Save Ferry's Icon for Discord…", systemImage: "square.and.arrow.down") }
                    }
                }
            }
        }
    }

    private static var discordNeedsPresence: String {
        String(localized: "Only with \"Show the current game on Discord\" turned on.")
    }

    private func chooseUnpackFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Use This Folder")
        panel.message = String(localized: "Choose where games from archives are unpacked")
        if panel.runModal() == .OK, let url = panel.url { unpackCustomFolder = url.path }
    }
}

struct NewGameSettings: View {
    @AppStorage("autoRuntimes") private var autoRuntimes = true
    @AppStorage(BottleChoice.defaultsKey) private var shareEnvironment = true
    @AppStorage("defaultFastSync") private var fastSync = true
    @AppStorage("defaultAVX") private var avx = true
    @AppStorage("defaultRetina") private var retina = false
    @AppStorage("defaultMetalFX") private var metalFX = false
    @AppStorage("defaultVSync") private var vsync = true
    @AppStorage("defaultCommandIsCtrl") private var commandIsCtrl = false

    var body: some View {
        CardPage {
            SectionHeading(String(localized: "Defaults for New Games and Apps"))
            Card {
                CardRow(symbol: "square.stack.3d.up") {
                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                        Toggle("Keep games on the same engine in one Windows environment", isOn: $shareEnvironment)
                            .info(String(localized: "A new game joins the Windows environment of a game already running on the same engine, instead of getting a copy of its own. Saves disk space. Games in one environment share its Windows version, display and keyboard settings and installed libraries. Installers, Xbox PC games and launchers such as Steam keep their own."))
                        Text("Games already in your library stay where they are. Sort the library by Engine (View menu) to see them grouped.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                CardDivider()
                CardRow(symbol: "shippingbox") {
                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                        Toggle("Install Windows libraries for games and apps outside the ready-made environments", isOn: $autoRuntimes)
                            .info(String(localized: "Installs Visual C++, DirectX, .NET and other libraries the first time a game or app runs, if it didn't get a copy of a ready-made environment."))
                        Text("New games and apps normally start from a ready-made environment that already has these.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                CardDivider()
                CardRow(symbol: "bolt.horizontal") {
                    Toggle("Fast synchronization (MSync)", isOn: $fastSync)
                        .info(String(localized: "Handles Windows synchronization with Mach semaphores instead of Wine's server. Faster; rarely incompatible. Only engines that have Fast Sync (MSync, or esync on the Game Porting Toolkit's Wine) use it; on the others a game's settings don't show it."))
                }
                if !Platform.isIntel {
                    CardDivider()
                    CardRow(symbol: "cpu") {
                        Toggle("Advertise AVX (Rosetta)", isOn: $avx)
                            .info(String(localized: "Reports AVX support to programs that require it. Applies to engines that run through Rosetta."))
                    }
                }
                CardDivider()
                CardRow(symbol: "display") {
                    Toggle("Retina resolution", isOn: $retina)
                        .info(String(localized: "Renders at the display's full pixel resolution. Sharper, but slower."))
                }
                if !Platform.isIntel {
                    CardDivider()
                    CardRow(symbol: "sparkles") {
                        Toggle("DLSS → MetalFX upscaling", isOn: $metalFX)
                            .info(String(localized: "Lets games that offer NVIDIA DLSS use Apple's MetalFX upscaling instead (D3DMetal), and upscales with MetalFX on Mach9."))
                    }
                }
                CardDivider()
                CardRow(symbol: "rectangle.on.rectangle") {
                    Toggle("VSync", isOn: $vsync)
                        .info(String(localized: "Shows each frame in step with the display's refresh, so the picture doesn't tear, and keeps games from drawing more frames than the display can show (\(Platform.displayHz) a second on this Mac's display). The time they'd spend on frames you never see goes to the game and macOS instead: cooler, quieter, and longer on battery."))
                }
                CardDivider()
                CardRow(symbol: "command") {
                    Toggle("⌘ Command as Ctrl", isOn: $commandIsCtrl)
                        .info(String(localized: "Command works as Ctrl in games and apps, so ⌘C and ⌘S act as Ctrl+C and Ctrl+S."))
                }
            }
            Text("Each game or app can change these in its own settings.").cardFooter()
        }
    }
}

struct SystemSettings: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager

    var body: some View {
        CardPage {
            SectionHeading(String(localized: "On this Mac"))
            Card {
                if !Platform.isIntel {
                    CardRow(symbol: runtimes.rosetta ? "checkmark.circle.fill" : "circle", color: runtimes.rosetta ? .green : .secondary) {
                        LabeledContent {
                            if runtimes.rosetta {
                                Label("Installed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Button("Install Rosetta") { Task { await runtimes.installRosetta() } }
                                    .disabled(runtimes.task != nil)
                            }
                        } label: {
                            Text("Rosetta 2").info(String(localized: "Windows games and programs are Intel code; Rosetta 2 translates it for Apple silicon. MetalSharp Wine uses FEX instead and doesn't need it."))
                        }
                    }
                    CardDivider()
                }
                CardRow(symbol: runtimes.gstreamerInstalled ? "checkmark.circle.fill" : "circle", color: runtimes.gstreamerInstalled ? .green : .secondary) {
                    LabeledContent {
                        if runtimes.gstreamerInstalled {
                            Label("Installed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button("Install GStreamer") {
                                Task {
                                    do { try await runtimes.installGStreamer() } catch { model.errorMessage = error.localizedDescription }
                                }
                            }
                            .disabled(runtimes.task != nil)
                        }
                    } label: {
                        Text("GStreamer (video cutscenes)").info(String(localized: "Plays video in Wine Staging games and programs. The other engines include their own."))
                    }
                }
                CardDivider()
                CardRow(symbol: runtimes.sevenZipInstalled ? "checkmark.circle.fill" : "circle", color: runtimes.sevenZipInstalled ? .green : .secondary) {
                    LabeledContent {
                        if runtimes.sevenZipInstalled {
                            Label(runtimes.sevenZipVersion.map { "Installed (\($0))" } ?? "Installed", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else {
                            Button("Install 7-Zip") {
                                Task {
                                    do { try await runtimes.installSevenZip() } catch { model.errorMessage = error.localizedDescription }
                                }
                            }
                            .disabled(runtimes.task != nil)
                        }
                    } label: {
                        Text("7-Zip (faster unpacking)").info(String(localized: "Unpacks games that come as archives, including multi-part ones. Without it, Ferry uses macOS's built-in unpacker for single archives."))
                    }
                }
            }

            SectionHeading(String(localized: "Folder Access"))
            Card {
                CardRow(symbol: "lock.open") {
                    VStack(alignment: .leading, spacing: FerryUI.controlSpacing) {
                        Text("macOS asks once when a game first reads Downloads, Documents, Desktop or an external drive. Full Disk Access skips those prompts.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: { Label("Open Full Disk Access Settings", systemImage: "gearshape") }
                    }
                }
            }

            SectionHeading(String(localized: "Repair"))
            Card {
                CardRow(symbol: "wrench.and.screwdriver") {
                    VStack(alignment: .leading, spacing: FerryUI.controlSpacing) {
                        Text("Reinstalls anything missing and rebuilds the ready-made Windows environments. Your games, settings and saves are kept.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button { model.runSetup() } label: { Label("Run Setup Again", systemImage: "arrow.clockwise") }
                            .disabled(model.installBusy)
                        InstallWaitLine()
                    }
                }
            }

            SectionHeading(String(localized: "Ferry's Files"))
            Card {
                CardRow(symbol: "folder") {
                    FlowRow {
                        Button { NSWorkspace.shared.open(Paths.root) } label: { Label("Show Ferry Data Folder", systemImage: "folder") }
                        Button {
                            try? FileManager.default.createDirectory(at: Paths.shortcuts, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(Paths.shortcuts)
                        } label: { Label("Show Mac Shortcuts Folder", systemImage: "macwindow") }
                    }
                }
            }
        }
    }
}
