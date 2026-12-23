import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

struct PreparedGame {
    let game: Game
    let engine: EngineID
    let kind: RuntimeKind
    let wine: URL
    let prefix: URL
    let env: [String: String]
    var linuxEngine = false
}

struct PairOffer {
    let gameID: UUID
    let gameName: String
    let program: URL
    let role: ProgramRole
}

struct InstalledOffer {
    let gameID: UUID
    let installer: String
    let engine: EngineID
    let programs: [InstalledPrograms.Candidate]
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let runtimes = RuntimeManager()
    private var readiness: AnyCancellable? = nil
    @Published var games: [Game] = []
    @Published private(set) var dlssFound: [String: Bool] = [:]
    private var dlssLooking: Set<String> = []
    @Published private(set) var antiCheatSeen: [String: Bool] = [:]
    private var antiCheatLooking: Set<String> = []
    @Published var running: Set<UUID> = []
    @Published var preparing: Set<UUID> = []
    @Published var gettingReady = 0
    @Published var status: String? = nil
    @Published var errorMessage: String? = nil
    @Published var iconRevision = 0
    @Published var showStorage = false
    @Published var lowPowerPrompt: UUID? = nil
    @Published var freeBytes: Int64? = nil
    @Published var lowDiskHiddenAt: DiskSpace.Level? = nil
    @Published var lowDiskPrompt: LowDiskPrompt? = nil
    @Published var logsRequest: LogsRequest? = nil
    var setupLogMark: [UUID: UInt64] = [:]
    @Published var webView2Installed = false
    @Published var componentStatus: [Component: ComponentStatus] = [:]
    @Published var installingComponent: Component? = nil
    @Published var rovPrompt: UUID? = nil
    @Published var stallPrompt: UUID? = nil
    @Published var installedOffer: InstalledOffer? = nil
    @Published var pairOffer: PairOffer? = nil
    @Published var linuxEngineOffer: LinuxEngineOffer? = nil
    var antiCheatScans: [String: (found: [String], steamID: String)] = [:]
    @Published var antiCheatListVersion = 0
    private let backdrop = FullscreenBackdrop()
    private var installWatches: [UUID: (before: InstalledPrograms.Snapshot, engine: EngineID, driveC: URL)] = [:]
    @Published var troubleshootGame: UUID? = nil
    @Published var settingsGame: UUID? = nil
    var startedAt: [UUID: Date] = [:]
    @Published var modsGame: UUID? = nil
    var modWorkInFlight = 0
    var lowPowerAcknowledged = false
    @Published var storageSuggestion: Int64? = nil

    @Published var setupComplete = false
    @Published var setupRunning = false
    @Published var setupSteps: [SetupStep: StepState] = [:]
    @Published var setupError: String? = nil

    @Published var librariesOutdated = false
    var buildStatus: [RuntimeKind: String] = [:]

    @Published var showUpdatePrompt = false
    @Published var ferryUpdate: String? = nil
    @Published var ferryUpdateHidden = false
    @Published var knowledge = KnowledgePack(docs: [])
    @Published var updating = false
    @Published var noticeMessage: String? = nil { didSet { noticeLink = nil } }
    @Published var noticeLink: NoticeLink? = nil
    @Published var finishedUpdate: [ReleaseNotes.Item] = []
    var promptedForUpdates: Set<String> = []

    @Published var launchFailure: LaunchFailure? = nil
    var stopping: Set<UUID> = []
    var discordCurrent: UUID? = nil
    @Published var assistantChats: [UUID: AssistantChat] = [:]
    let assistantPrompter = AssistantPrompter()
    @Published var assistantChangeRevision = 0
    @Published var assistantHandoff: AssistantHandoff? = nil
    @Published var assistantSession: AssistantChatSession? = nil
    @Published var assistantDockOpen = false {
        didSet { if assistantDockOpen { assistantSession?.unread = false } }
    }
    private(set) var assistantServer: AssistantServer?
    var lastEnded: [UUID: AssistantRuns.GameEnd] = [:]
    var startFailures: [UUID: String] = [:]

    private var processes: [UUID: Process] = [:]
    private var handoffPIDs: [UUID: [Int32]] = [:]
    var linuxSessions: Set<UUID> = []
    private var helpers: [UUID: Process] = [:]
    private var padKeysHelpers: [UUID: Process] = [:]
    var vrServer: Process?
    var vrShare = MetalVR.ServerShare()
    let fm = FileManager.default

    init() {
        readiness = runtimes.readinessChanged.sink { [weak self] in self?.objectWillChange.send() }
        Paths.ensure()
        fm.deleteInBackground(fm.restoreInterruptedSwaps(in: Paths.templates))
        clearModWork()
        load()
        detectMissingFrameworks()
        lookUpUnknownGraphics()
        refreshMissingIcons()
        refreshSetupState()
        finishInterruptedRebuilds()
        if let removed = runtimes.removeIncompatibleD3DMetal() {
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                noticeMessage = String(localized: "D3DMetal \(removed) needs a newer Wine than Ferry's D3DMetal engine has, so games couldn't start with it. Ferry put the bundled D3DMetal back. D3DMetal \(removed) can be imported again once a Game Porting Toolkit 4 build of Wine is released.")
            }
        }
        reloadKnowledge()
        startUpdateChecks()
        startDiscordStatus()
        updateAssistantServer()
        #if !FERRY_RELEASE
        devLaunchActions()
        #endif
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateAssistantServer() }
        }
        Task { [weak self] in
            while let self {
                self.backdrop.update(gamesRunning: !self.running.isEmpty)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            checkForReclaimableStorage()
        }
        Task { await endLeftoverWine() }
        Task { [weak self] in
            while let self {
                self.refreshFreeSpace()
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }

    init(libraryOnly: ()) {
        load()
        refreshSetupState()
        reloadKnowledge()
    }

    func updateAssistantServer() {
        let on = UserDefaults.standard.bool(forKey: AISettingsView.mcpEnabledKey)
        if on, assistantServer == nil {
            let tools: [[String: Any]] = Self.assistantTools.map { ["name": $0.name, "description": $0.description, "inputSchema": $0.schema] }
            let server = AssistantServer(path: Paths.root.appendingPathComponent("assistant.sock").path, handler: AssistantServer.Handler(
                instructions: Self.assistantInstructions,
                tools: tools,
                open: { [weak self] chat, client in self?.assistantChats[chat] = AssistantChat(id: chat, client: client) },
                call: { [weak self] chat, tool, args in
                    guard let self else { return ([], true) }
                    let r = await self.runAssistantTool(tool, AssistantCall(chat: chat, args: args))
                    return (r.content.map {
                        switch $0 {
                        case .text(let s): return ["type": "text", "text": s]
                        case .image(let png): return ["type": "image", "data": png.base64EncodedString(), "mimeType": "image/png"]
                        }
                    }, r.isError)
                },
                end: { [weak self] chat in self?.endAssistantChat(chat) }))
            server.start()
            assistantServer = server
        } else if !on, let server = assistantServer {
            assistantServer = nil
            server.stop()
        }
    }

    func game(_ id: UUID) -> Game? { games.first { $0.id == id } }

    func saveSettings(_ draft: Game, openedAs original: Game? = nil) {
        guard let live = game(draft.id) else { return update(draft) }
        var g = original.map { AssistantEdits.merged(live: live, original: $0, edited: draft) } ?? draft
        g.runtimesInstalled = live.runtimesInstalled
        g.applied = live.applied
        g.lastPlayed = live.lastPlayed
        g.cncDdrawPlaced = live.cncDdrawPlaced
        g.dxvkD3D9Placed = live.dxvkD3D9Placed
        g.hideROVPlaced = live.hideROVPlaced
        g.drawCopiesPlaced = live.drawCopiesPlaced
        g.vsyncPlaced = live.vsyncPlaced
        g.dxgiRegistryKeys = live.dxgiRegistryKeys
        g.placedFiles = live.placedFiles
        g.placedHashes = live.placedHashes
        g.rovSeen = live.rovSeen
        g.rovWatchLaunches = live.rovWatchLaunches
        g.stallPrompted = live.stallPrompted
        g.learnedTessellation = live.learnedTessellation
        update(g)
    }

    func update(_ game: Game) {
        guard let i = games.firstIndex(where: { $0.id == game.id }) else { return }
        let old = games[i]
        games[i] = game
        save()
        if game.iconMode == .auto && (old.exePath != game.exePath || old.iconMode != .auto) { refreshAutoIcon(game) }
    }

    private func detectMissingFrameworks() {
        let unchecked = games.filter { g in
            let exe = URL(fileURLWithPath: g.exePath)
            guard fm.exists(exe) else { return false }
            return g.framework == nil || (g.framework != GDKGame.framework && GDKGame.isGDKFolder(exe.deletingLastPathComponent()))
        }
        guard !unchecked.isEmpty else { return }
        let rosetta = runtimes.rosetta
        Task {
            for g in unchecked {
                let exe = URL(fileURLWithPath: g.exePath)
                guard let handle = try? FileHandle(forReadingFrom: exe) else { continue }
                try? handle.close()
                let found = await Task.detached {
                    Analyzer.analyze(exe: exe, root: exe.deletingLastPathComponent(), candidates: [], rosetta: rosetta).framework
                }.value
                guard var current = game(g.id) else { continue }
                current.framework = found ?? ""
                update(current)
            }
        }
    }

    private func lookUpUnknownGraphics() {
        let unknown = games.filter {
            $0.graphics == .unknown && $0.sharedWith == nil && URL(fileURLWithPath: $0.exePath).pathExtension.lowercased() == "exe"
        }
        guard GameWiki.enabled, !unknown.isEmpty else { return }
        Task {
            for g in unknown {
                let exe = URL(fileURLWithPath: g.exePath)
                guard let handle = try? FileHandle(forReadingFrom: exe) else { continue }
                try? handle.close()
                guard let found = await GameWiki.lookup(exe: exe)?.graphics, var current = game(g.id),
                      current.graphics == .unknown else { continue }
                current.graphics = found
                update(current)
            }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Paths.library) else { return }
        games = (try? JSONDecoder().decode([Game].self, from: data)) ?? []
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(games) { try? data.write(to: Paths.library, options: .atomic) }
        syncSunshineApps()
    }

    static let acceptedExtensions = ["exe", "msi", "bat"]

    @discardableResult
    func add(_ url: URL, launch: Bool = true, settings: GameSettings? = nil, name: String? = nil) -> Task<UUID?, Never> {
        guard setupComplete, !setupRunning else {
            errorMessage = String(localized: "Finish setting up Ferry first: click Install in the main window. After that you can drop in games and apps.")
            return Task { nil }
        }
        guard Self.acceptedExtensions.contains(url.pathExtension.lowercased()) else {
            errorMessage = String(localized: "Ferry runs Windows .exe, .msi and .bat files. For a folder or a .zip, .rar or .7z, use Check Compatibility (⌘K), which finds the program inside.")
            return Task { nil }
        }
        if var existing = games.first(where: { $0.exePath == url.path }) {
            if let settings {
                existing.settings = settings
                update(existing)
            }
            if launch { play(existing.id) }
            return Task { existing.id }
        }
        let rosetta = runtimes.rosetta
        return Task {
            let report = await Task.detached {
                await Analyzer.analyzeWithLookup(exe: url, root: url.deletingLastPathComponent(), candidates: [], rosetta: rosetta)
            }.value
            if report.verdict == .wontWork, let blocker = report.findings.first(where: { $0.level == .blocker }) {
                errorMessage = String(localized: "\(url.lastPathComponent) can't run in Ferry. \(blocker.text)")
                return nil
            }
            var g = Game(name: name ?? Self.friendlyName(for: url), exePath: url.path, arch: report.arch, graphics: report.graphics,
                         settings: settings ?? report.settings)
            g.framework = report.framework ?? ""
            let joins = BottleChoice.canJoin(
                enabled: UserDefaults.standard.object(forKey: BottleChoice.defaultsKey) as? Bool ?? true,
                fileExtension: url.pathExtension, isInstaller: InstalledPrograms.looksLikeInstaller(url),
                isXbox: g.framework == GDKGame.framework)
            if joins, let owner = sharedEnvironmentOwner(for: runtimeKind(g)) {
                g.sharedWith = owner
                g.groupedByRuntime = true
            }
            games.insert(g, at: 0)
            save()
            refreshAutoIcon(g)
            if !antiCheatReport(g).found.isEmpty { Task { await refreshAntiCheatList() } }
            if linuxEngineOffer == nil && shouldOfferLinuxEngine(g) {
                linuxEngineOffer = LinuxEngineOffer(gameID: g.id, gameName: g.name, play: launch)
                return g.id
            }
            if launch { play(g.id) }
            await offerPartnerProgram(for: g)
            return g.id
        }
    }

    static func friendlyName(for url: URL) -> String {
        Naming.friendlyName(for: url) { PEVersionInfo.string("ProductName", in: $0) ?? PEVersionInfo.string("FileDescription", in: $0) }
    }

    func sharers(of id: UUID) -> [Game] { games.filter { $0.sharedWith == id } }

    func environmentOwner(of g: Game) -> Game {
        if let ownerID = g.sharedWith, let owner = game(ownerID) { return owner }
        return g
    }

    func sharedEnvironmentOwner(for kind: RuntimeKind, excluding: UUID? = nil) -> UUID? {
        let owners = games.filter { $0.sharedWith == nil && $0.id != excluding }.map { g -> BottleChoice.Owner in
            let inside = sharers(of: g.id)
            return BottleChoice.Owner(
                id: g.id, kind: runtimeKind(g),
                ready: fm.exists(prefixURL(g.id, kind).appendingPathComponent("system.reg")),
                members: 1 + inside.count, created: g.createdAt,
                eligible: g.framework != GDKGame.framework && g.name != "Steam" && inside.allSatisfy(\.groupedByRuntime))
        }
        return BottleChoice.owner(for: kind, among: owners)
    }

    func environmentHeir(of id: UUID) -> Game? {
        guard game(id)?.sharedWith == nil else { return nil }
        return BottleChoice.heir(among: sharers(of: id).map { ($0.id, $0.groupedByRuntime) }).flatMap(game)
    }

    func giveOwnEnvironment(_ g: Game) -> Game {
        var g = g
        g.sharedWith = nil
        g.groupedByRuntime = false
        g.applied = [:]
        g.runtimesInstalled = []
        return g
    }

    private func handOverEnvironment(of owner: Game, to heir: Game) -> Bool {
        let from = bottleURL(owner.id), to = bottleURL(heir.id)
        let names = ((try? fm.contentsOfDirectory(atPath: from.path)) ?? []).filter(BottleChoice.movesWithEnvironment)
        try? fm.createDirectory(at: to, withIntermediateDirectories: true)
        guard !names.contains(where: { fm.exists(to.appendingPathComponent($0)) }) else { return false }
        var done: [String] = []
        for name in names {
            do {
                try fm.moveItem(at: from.appendingPathComponent(name), to: to.appendingPathComponent(name))
                done.append(name)
            } catch {
                for name in done { try? fm.moveItem(at: to.appendingPathComponent(name), to: from.appendingPathComponent(name)) }
                return false
            }
        }
        let oldSaves = from.appendingPathComponent("saves").path, newSaves = to.appendingPathComponent("saves").path
        for name in names where name.hasPrefix("windows-") {
            relinkSaves(prefix: to.appendingPathComponent(name), from: oldSaves, to: newSaves)
        }
        for i in games.indices where games[i].id != owner.id {
            var g = BottleChoice.repointed(games[i], from: from.path, to: to.path)
            if g.id == heir.id {
                g = giveOwnEnvironment(g)
                g.applied = owner.applied
                g.runtimesInstalled = owner.runtimesInstalled
                g.settings = BottleChoice.heirSettings(g.settings, keeping: owner.settings)
            } else if g.sharedWith == owner.id {
                g.sharedWith = heir.id
            }
            games[i] = g
        }
        return true
    }

    func remove(_ id: UUID, deleteWindowsFiles: Bool) {
        if let owner = game(id), let heir = environmentHeir(of: id) {
            let users = [owner] + sharers(of: id)
            if let busy = users.first(where: { running.contains($0.id) || preparing.contains($0.id) }) {
                errorMessage = String(localized: "\(busy.name) is running in the Windows environment \(owner.name) shares with other games. Quit it first, then remove \(owner.name).")
                return
            }
            guard handOverEnvironment(of: owner, to: heir) else {
                errorMessage = String(localized: "Ferry couldn't hand \(owner.name)'s Windows environment over to \(heir.name), so nothing was removed.")
                return
            }
            installWatches[id] = nil
            games.removeAll { $0.id == id }
            save()
            if !fm.exists(bottleURL(id).appendingPathComponent("mod-backups")) { fm.removeIfPresent(bottleURL(id)) }
            removeIcons(id)
            return
        }
        let ids = [id] + sharers(of: id).map(\.id)
        for gone in ids { stop(gone); installWatches[gone] = nil }
        games.removeAll { ids.contains($0.id) }
        save()
        for gone in ids where deleteWindowsFiles || gone != id {
            fm.removeIfPresent(bottleURL(gone))
        }
        for gone in ids { removeIcons(gone) }
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.acceptedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.message = String(localized: "Choose a Windows game, app or installer")
        if panel.runModal() == .OK, let url = panel.url { add(url) }
    }

    func pickExecutable(for game: Game) async -> Game? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.acceptedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.message = String(localized: "Choose the .exe Ferry should start for \(game.name)")
        let exe = URL(fileURLWithPath: game.exePath)
        let driveC = activePrefix(game).appendingPathComponent("drive_c")
        let installed = !fm.exists(exe) || ModLayout.looksLikeInstaller(exe)
        panel.directoryURL = installed && fm.exists(driveC) ? driveC : programFolder(for: exe)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return await retarget(game, to: url)
    }

    func retarget(_ game: Game, to url: URL) async -> Game {
        let rosetta = runtimes.rosetta
        let report = await Task.detached {
            Analyzer.analyze(exe: url, root: url.deletingLastPathComponent(), candidates: [], rosetta: rosetta)
        }.value
        var changed = game
        changed.exePath = url.path
        changed.arch = report.arch
        changed.graphics = report.graphics
        changed.framework = report.framework ?? ""
        return changed
    }

    func programFolder(for exe: URL) -> URL {
        let folder = exe.deletingLastPathComponent()
        let plumbing = ["bin", "bin32", "bin64", "binaries", "win32", "win64", "x86", "x64", "system", "system32"]
        return plumbing.contains(folder.lastPathComponent.lowercased()) ? folder.deletingLastPathComponent() : folder
    }

    func runtimeKind(_ g: Game) -> RuntimeKind {
        if usesLinuxEngine(g) { return .arm64 }
        let engine = resolvedEngine(g)
        return engine == .mullion && mullionOnRosetta(g) ? .x64 : engine.runtime
    }

    func startBlocker(_ g: Game) -> String? {
        let kind = runtimeKind(g), engine = resolvedEngine(g)
        return StartBlocker.of(name: g.name, engine: engine, kind: kind, installed: runtimes.info[kind] != nil,
                               canRun: Self.canRun(g.arch, on: engine), rosetta: runtimes.rosetta,
                               mach9Available: Platform.mach9Available, linuxEngine: usesLinuxEngine(g),
                               hasLinuxEngine: linuxEngineWine() != nil)
    }

    func engineHasFastSync(_ g: Game) -> Bool { runtimes.info[runtimeKind(g)]?.hasFastSync == true }

    func mullionOnRosetta(_ g: Game) -> Bool {
        (g.groupedByRuntime ? g : environmentOwner(of: g)).settings.mullionRosetta && runtimes.info[.x64] != nil && runtimes.rosetta
    }

    func resolvedEngine(_ g: Game) -> EngineID {
        let own = ownEngine(g)
        if usesLinuxEngine(g) { return own }
        let owner = environmentOwner(of: g)
        if owner.id != g.id && !g.groupedByRuntime {
            let ownerEngine = ownEngine(owner)
            if own.runtime != ownerEngine.runtime { return ownerEngine }
        }
        return own
    }

    func usesLinuxEngine(_ g: Game) -> Bool {
        g.settings.linuxEngine && g.framework != GDKGame.framework && ownEngine(g) == .mullion
    }

    func ownEngineChoice(_ g: Game) -> EngineID { ownEngine(g) }

    private func ownEngine(_ g: Game) -> EngineID {
        let stored = g.framework == GDKGame.framework
            ? GDKGame.storedEngine(g.settings.engine, x64Installed: runtimes.info[.x64] != nil, rosetta: runtimes.rosetta)
            : g.settings.engine
        if stored != .auto { return stored }
        return recommendedEngine(g)
    }

    func recommendedEngine(_ g: Game) -> EngineID {
        let isExe = g.exePath.lowercased().hasSuffix(".exe")
        let framework = (g.framework?.isEmpty ?? true) ? nil : g.framework
        return EngineAdvisor.pick(arch: g.arch, graphics: g.drawsWith, framework: framework, isExe: isExe, rosetta: runtimes.rosetta).engine
    }

    static var metalSharpRuns32bit: Bool { Platform.metalSharpRuns32bit }

    static func canRun(_ arch: PEArch, on engine: EngineID) -> Bool {
        guard arch == .x86 else { return true }
        if engine == .d3dmetal { return false }
        if engine == .mullion { return metalSharpRuns32bit }
        return true
    }

    func fallbackOrder(for g: Game) -> [EngineID] {
        EngineAdvisor.fallbacks(after: recommendedEngine(g), arch: g.arch, graphics: g.drawsWith, rosetta: runtimes.rosetta, framework: g.framework,
                                ferryInstalled: runtimes.info[.ferry] != nil)
    }

    func subtitle(for g: Game) -> String {
        let engine = resolvedEngine(g)
        let engineText = usesLinuxEngine(g) ? String(localized: "\(engine.short) on the Linux engine")
            : g.settings.engine == .auto ? String(localized: "\(engine.short) (Automatic)") : engine.short
        var parts = (g.framework == GDKGame.framework ? [GDKGame.framework] : [])
            + (g.drawsWith == .unknown ? [] : [g.drawsWith.label]) + [g.arch.label, engineText]
        let owner = environmentOwner(of: g)
        if owner.id != g.id { parts.append(String(localized: "in \(owner.name)")) }
        return parts.joined(separator: " · ")
    }

    func bottleURL(_ id: UUID) -> URL { Paths.bottles.appendingPathComponent(id.uuidString, isDirectory: true) }

    func prefixURL(_ id: UUID, _ kind: RuntimeKind) -> URL {
        let ownerID = game(id)?.sharedWith ?? id
        return bottleURL(ownerID).appendingPathComponent(kind.environmentFolder, isDirectory: true)
    }

    func logURL(_ id: UUID, _ name: String) -> URL {
        bottleURL(id).appendingPathComponent("logs/\(name).log")
    }

    func baseEnvironment(prefix: URL) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["WINEPREFIX"] = prefix.path
        env["WINEDEBUG"] = "-all"
        env["WINEBOOT_HIDE_DIALOG"] = "1"
        if prefix.lastPathComponent.hasPrefix("windows-\(RuntimeKind.x64.rawValue)"),
           let lib = runtimes.binDir(.x64)?.deletingLastPathComponent().appendingPathComponent("lib", isDirectory: true),
           fm.exists(lib.appendingPathComponent("libSDL2-2.0.0.dylib")) {
            env["DYLD_FALLBACK_LIBRARY_PATH"] = [lib.path, env["DYLD_FALLBACK_LIBRARY_PATH"] ?? "/usr/local/lib:/usr/lib"].joined(separator: ":")
        }
        return env
    }

    func environment(for g: Game, engine: EngineID, prefix: URL) -> [String: String] {
        let s = g.settings
        var env = baseEnvironment(prefix: prefix)
        env["WINEDEBUG"] = "fixme-all"
        env.merge(s.fastSyncEnvironment) { $1 }
        env.merge(s.ferryEngineEnvironment(engine: engine, arch: g.arch)) { $1 }
        env.merge(s.engineFeatureEnvironment(engine: engine, engineVersion: runtimes.info[.ferry]?.version)) { $1 }
        if !s.explorerFileDialogs { env["FERRY_FILEDLG"] = "off" }
        if s.advertiseAVX { env["ROSETTA_ADVERTISE_AVX"] = "1" }
        env.merge(MetalVR.environment(settings: s, engine: engine, installed: runtimes.info[.metalvr] != nil)) { $1 }
        if s.metalHUD { env["MTL_HUD_ENABLED"] = "1" }
        if !s.windowsLanguage.isEmpty {
            env["LANG"] = s.windowsLanguage + ".UTF-8"
            env["LC_ALL"] = s.windowsLanguage + ".UTF-8"
        }
        let cap = frameCap(g)
        if let cap {
            env["FERRY_FPS"] = "\(cap)"
            if s.vsync { env["FERRY_VSYNC"] = "1" }
        }

        let ownerID = g.sharedWith ?? g.id
        let path = engine.stagingPath(drawing: g.drawsWith)
        var overrides: String
        switch path {
        case .dxvk:
            overrides = "dxgi,d3d10core,d3d11=n,b;d3d9,d3d12=b"
            env["DXVK_LOG_PATH"] = "none"
            try? FileManager.default.createDirectory(at: shaderCacheURL(ownerID), withIntermediateDirectories: true)
            env["DXVK_STATE_CACHE_PATH"] = shaderCacheURL(ownerID).path
            env["MVK_CONFIG_RESUME_LOST_DEVICE"] = "1"
            if s.metalHUD { env["DXVK_HUD"] = "fps,devinfo" }
        case .d3dmetal where engine.runtime == .x64:
            overrides = ""
            if usesVSyncD3D12(g, engine: engine) {
                overrides = "d3d12=n,b"
                if !s.hideROV && !watchesForROV(g, engine: engine) { env["FERRY_ROV_MODE"] = "off" }
            }
            env["GRAPHICS_BACKEND"] = "d3dmetal"
            if s.reportNVIDIA && env["D3DM_DEVICE_DESCRIPTION"] == nil {
                env["D3DM_DEVICE_DESCRIPTION"] = "NVIDIA GeForce RTX 3060"
                env["D3DM_VENDOR_ID"] = "0x10DE"
                env["D3DM_DEVICE_ID"] = "0x2503"
            }
            if s.metalFX { env["D3DM_ENABLE_METALFX"] = "1" }
        case .d3dmetal:
            overrides = "dxgi,d3d9,d3d10core,d3d11,d3d12=b"
            if watchesForROV(g, engine: engine) {
                overrides = "dxgi,d3d9,d3d10core,d3d11=b;d3d12=n,b"
                env["FERRY_ROV_MODE"] = "watch"
                env["FERRY_ROV_REPORT"] = "Z:" + rovReportURL(g.id).path.replacingOccurrences(of: "/", with: "\\")
            } else if s.hideROV {
                overrides = "dxgi,d3d9,d3d10core,d3d11=b;d3d12=n,b"
            } else if usesVSyncD3D12(g, engine: engine) {
                overrides = "dxgi,d3d9,d3d10core,d3d11=b;d3d12=n,b"
                env["FERRY_ROV_MODE"] = "off"
            }
            if s.reportNVIDIA && env["D3DM_DEVICE_DESCRIPTION"] == nil {
                env["D3DM_DEVICE_DESCRIPTION"] = "NVIDIA GeForce RTX 3060"
                env["D3DM_VENDOR_ID"] = "0x10DE"
                env["D3DM_DEVICE_ID"] = "0x2503"
            }
            if s.metalFX { env["D3DM_ENABLE_METALFX"] = "1" }
        case .mullion where mullionOnRosetta(g):
            overrides = ""
            env["GRAPHICS_BACKEND"] = s.metalSharpBackend.isEmpty ? "dxmt" : s.metalSharpBackend
            if !s.metalSharpOpenGL.isEmpty { env["OPENGL_BACKEND"] = s.metalSharpOpenGL }
        case .mullion:
            overrides = ""
            if !s.metalSharpBackend.isEmpty { env["GRAPHICS_BACKEND"] = s.metalSharpBackend }
            if !s.metalSharpOpenGL.isEmpty { env["OPENGL_BACKEND"] = s.metalSharpOpenGL }
            if s.mullionVulkan == "kosmickrisp", let driver = runtimes.kosmicKrispDriver() {
                env["VK_DRIVER_FILES"] = driver.path
                env["VK_ICD_FILENAMES"] = driver.path
            }
            let bundled = usesBundledDXVK(g, engine: engine)
            if bundled || usesBetaDXVK(g, engine: engine), let driver = runtimes.kosmicKrispDriver() {
                if bundled && s.metalSharpBackend.isEmpty { env["GRAPHICS_BACKEND"] = "dxvk" }
                env["VK_DRIVER_FILES"] = driver.path
                env["VK_ICD_FILENAMES"] = driver.path
            }
        case .mach9:
            overrides = ""
        case .wined3d, .auto, .ferry:
            overrides = "dxgi,d3d9,d3d10core,d3d11,d3d12=b"
        }
        if s.dgVoodoo && g.arch == .x86 {
            overrides = Self.setting(["ddraw", "d3dimm"], to: "n,b", in: overrides)
        } else if s.cncDdraw {
            overrides += overrides.isEmpty ? "ddraw=n,b" : ";ddraw=n,b"
        }
        if g.arch == .x86 && s.nativeDirectMusic {
            overrides = Self.setting(Self.loadOrderNames(Self.directMusicFiles), to: "n,b", in: overrides)
        }
        if g.arch == .x86 && s.nativeDirectPlay {
            overrides = Self.setting(Self.loadOrderNames(Self.directPlayFiles), to: "n,b", in: overrides)
        }
        let vkd3d = usesVKD3DProton(g, engine: engine)
        MetalVulkan.startEnvironment(overrides: &overrides, env: &env, vkd3d: vkd3d,
                                     driver: usesMetalVulkanDriver(g, engine: engine) ? metalVulkanDriver() : nil)
        if usesUpstreamDXMT(g, engine: engine) {
            overrides = Self.setting(["dxgi", "d3d10core", "d3d11"], to: "n,b", in: overrides)
            if let cap {
                env["DXMT_CONFIG"] = ["d3d11.preferredMaxFrameRate=\(cap)", env["DXMT_CONFIG"]].compactMap { $0 }.joined(separator: ";")
            }
        }
        if s.dxvkD3D9 && engine != .mach9 {
            overrides = overrides.replacingOccurrences(of: "d3d9,", with: "")
            overrides += overrides.isEmpty ? "d3d9=n,b" : ";d3d9=n,b"
            env["DXVK_LOG_PATH"] = "none"
            try? FileManager.default.createDirectory(at: shaderCacheURL(ownerID), withIntermediateDirectories: true)
            env["DXVK_STATE_CACHE_PATH"] = shaderCacheURL(ownerID).path
            env["MVK_CONFIG_RESUME_LOST_DEVICE"] = "1"
        }
        if s.dxvkD3D9 && g.arch != .x86 && [EngineID.wined3d, .dxvk, .auto].contains(path), let resources = Bundle.main.resourcePath,
           fm.exists(URL(fileURLWithPath: resources + "/ferry-vk-layer.json")) {
            env["VK_ADD_LAYER_PATH"] = resources
            env["VK_INSTANCE_LAYERS"] = "VK_LAYER_FERRY_moltenvk_features"
        }
        var dxvkConfig: [String] = []
        if s.dxvkD3D9 && engine != .mach9, let mb = s.dxvkMemoryLimit(macGB: Platform.memoryGB) {
            dxvkConfig.append("d3d9.maxAvailableMemory = \(mb)")
        }
        let dxvkDraws = path == .dxvk || (s.dxvkD3D9 && engine != .mach9) || (engine == .mullion && s.metalSharpBackend == "dxvk") || vkd3d
        if dxvkDraws, let cap {
            env["DXVK_FRAME_RATE"] = "\(cap)"
            dxvkConfig += ["dxgi.maxFrameRate = \(cap)", "d3d9.maxFrameRate = \(cap)"]
        }
        if dxvkDraws && s.vsync {
            dxvkConfig += ["dxgi.syncInterval = 1", "d3d9.presentInterval = 1"]
        }
        if !dxvkConfig.isEmpty {
            let file = bottleURL(ownerID).appendingPathComponent("dxvk.conf")
            try? (dxvkConfig.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
            env["DXVK_CONFIG_FILE"] = "Z:" + file.path.replacingOccurrences(of: "/", with: "\\")
        }
        if engine == .mullion, let cap, ["", "dxmt"].contains(s.metalSharpBackend) {
            env["MULLION_CONFIG"] = ["d3d11.preferredMaxFrameRate=\(cap)", env["MULLION_CONFIG"]].compactMap { $0 }.joined(separator: ";")
        }
        if s.vsync && (engine == .mach9 || env["VK_DRIVER_FILES"] != nil) { env["MESA_VK_WSI_PRESENT_MODE"] = "fifo" }
        if usesD3D9Helper(g) && !drawsCopies(g) { env["FERRY_D3D9_COPIES"] = "off" }
        if reportsMultiplyAdd(g) { env["FERRY_D3D9_MULTIPLYADD"] = "1" }
        if usesD3D9Helper(g) && !overrides.contains("d3d9=n,b") {
            overrides = overrides.replacingOccurrences(of: "d3d9,", with: "")
            overrides += overrides.isEmpty ? "d3d9=n,b" : ";d3d9=n,b"
        }
        if usesD3D9Helper(g) && !s.dxvkD3D9 && [EngineID.wined3d, .dxvk, .auto].contains(path),
           let wine = runtimes.wine(for: engine == .ferry ? .ferry : .staging, arch: g.arch == .x86 ? .x86 : .x64) {
            let own = wine.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("lib/wine/\(g.arch == .x86 ? "i386" : "x86_64")-windows/d3d9.dll")
            if fm.exists(own) { env["FERRY_D3D9_NEXT"] = "Z:" + own.path.replacingOccurrences(of: "/", with: "\\") }
        }
        if [EngineID.wined3d, .dxvk].contains(path) {
            var d3d: [String] = []
            if s.wined3dVulkan { d3d.append("renderer=vulkan") }
            if s.wined3dSingleThread { d3d.append("csmt=0") }
            if !d3d.isEmpty { env["WINE_D3D_CONFIG"] = d3d.joined(separator: ",") }
        }

        let vsync = vsyncHelpers(g, engine: engine)
        for name in vsync.filter({ $0 != "dxgi" }) + padHelpers(g) { overrides = Self.nativeFirst(name, in: overrides) }
        if [EngineID.wined3d, .dxvk, .auto].contains(path), let lib = wineLib(g, engine: engine) { env["FERRY_WINE_LIB"] = lib }
        if g.drawsWith != g.graphics {
            overrides = Self.setting(["d3d10", "d3d10_1", "d3d10core", "d3d11", "dxgi"], to: "", in: overrides)
        }
        if !padHelpers(g).isEmpty { env["FERRY_PAD_MAP"] = PadMap.current }
        if g.framework == GDKGame.framework { overrides = Self.setting(["xgameruntime"], to: "n", in: overrides) }
        for o in nativeXAudio2Overrides(g, engine: engine, prefix: prefix) + modOverrides(g) {
            overrides = overrides.isEmpty ? o : overrides + ";" + o
        }
        for (key, value) in EnvText.pairs(s.extraEnv) {
            if key == "WINEDLLOVERRIDES" {
                overrides = overrides.isEmpty ? value : overrides + ";" + value
            } else {
                env[key] = value
            }
        }
        MetalVulkan.finishEnvironment(&env, vkd3d: vkd3d)
        if engine == .mach9 {
            mach9Environment(&env, settings: s, frameCap: cap, overrides: overrides, graphics: g.drawsWith, arch: g.arch,
                             tessellation: tessellationCap(g))
        } else if !overrides.isEmpty {
            env["WINEDLLOVERRIDES"] = overrides
        }
        return env
    }

    private func mach9Environment(_ env: inout [String: String], settings s: GameSettings, frameCap cap: Int?, overrides: String,
                                  graphics: GraphicsAPI, arch: PEArch, tessellation: Int?) {
        env["WINEDLLOVERRIDES"] = nil
        env["WINE_PROF_SERVICE"] = nil
        func escaped(_ value: String) -> String {
            var out = ""
            for scalar in value.unicodeScalars {
                if scalar == "%" || scalar == ";" || scalar.value < 0x20 || scalar.value == 0x7F {
                    out += String(format: "%%%02X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
            return out
        }
        var rule = ["exe=*"]
        if s.mach9Direct3D == "wined3d" { rule += ["d3d9=wined3d", "dxgi=wined3d"] }
        if let d3d8 = SettingsCatalog.mach9D3D8Rule(s, mach9Version: runtimes.info[.mach9]?.version, macOSMajor: GitHub.macOSMajor) { rule.append(d3d8) }
        if arch == .x86 && s.fullMemory32 { rule.append("large_address_aware=true") }
        if let prefix = env["WINEPREFIX"],
           fm.exists(URL(fileURLWithPath: prefix).appendingPathComponent("drive_c/windows/Microsoft.NET/Framework/v4.0.30319/clr.dll")) {
            rule.append("dll_overrides=mscoree=n,b")
        }
        for group in overrides.split(separator: ";") where group.contains("=") {
            rule.append("dll_overrides=" + escaped(String(group)))
        }
        for (key, value) in EnvText.pairs(s.extraEnv) where key != "WINEDLLOVERRIDES" {
            rule.append("env=" + escaped(key) + "=" + escaped(value))
        }
        if rule.count > 1 { env["WINE_COMPATDB"] = rule.joined(separator: ";") }

        if s.mach9Direct3D == "wined3d" {
            var d3d: [String] = []
            if s.wined3dVulkan { d3d.append("renderer=vulkan") }
            if s.wined3dSingleThread { d3d.append("csmt=0") }
            if !d3d.isEmpty, env["WINE_D3D_CONFIG"] == nil { env["WINE_D3D_CONFIG"] = d3d.joined(separator: ",") }
        } else {
            if s.retina && graphics == .dx9 {
                env["MTLD3D_CONFIG"] = ["display.maxResolutions=32", env["MTLD3D_CONFIG"]].compactMap { $0 }.joined(separator: ";")
            }
        }
        if s.mach9Direct3D != "wined3d" && graphics == .dx9 && s.reportMultiplyAdd && s.reportAllDX9Features {
            env["MTLD3D_CONFIG"] = ["debug.capsAll=true", env["MTLD3D_CONFIG"]].compactMap { $0 }.joined(separator: ";")
        }
        if s.mach9Direct3D != "wined3d", let cap {
            env["MTLD3D_CONFIG"] = ["present.maxFps=\(cap)", env["MTLD3D_CONFIG"]].compactMap { $0 }.joined(separator: ";")
            env["DXMT_CONFIG"] = ["d3d11.preferredMaxFrameRate=\(cap)", env["DXMT_CONFIG"]].compactMap { $0 }.joined(separator: ";")
        }
        if s.mach9Direct3D != "wined3d", let tessellation {
            env["DXMT_CONFIG"] = ["d3d11.maxTessFactor=\(tessellation)", env["DXMT_CONFIG"]].compactMap { $0 }.joined(separator: ";")
        }
        if s.mach9Direct3D != "wined3d" && s.vsync {
            env["DXMT_CONFIG"] = ["dxgi.vsync=on", env["DXMT_CONFIG"]].compactMap { $0 }.joined(separator: ";")
        }
        if s.mach9Direct3D != "wined3d" && s.metalFX {
            if graphics == .dx9 {
                env["MTLD3D_CONFIG"] = ["render.scale=0.75", env["MTLD3D_CONFIG"]].compactMap { $0 }.joined(separator: ";")
            } else if env["DXMT_METALFX_SPATIAL_SWAPCHAIN"] == nil {
                env["DXMT_METALFX_SPATIAL_SWAPCHAIN"] = "1"
            }
        }
    }

    func prepare(_ id: UUID, forLaunch: Bool = false) async throws -> PreparedGame {
        guard var g = game(id) else { throw FerryError(String(localized: "That program isn't in the library anymore.")) }
        if let refusal = EngineUpdateGate.startRefusal(updating: updating) { throw FerryError(refusal) }
        gettingReady += 1
        defer { gettingReady -= 1 }
        if usesLinuxEngine(g) { return try await prepareLinuxEngine(g, forLaunch: forLaunch) }
        let engine = resolvedEngine(g)
        let kind = runtimeKind(g)
        if g.groupedByRuntime, !fm.exists(prefixURL(id, kind).appendingPathComponent("system.reg")) {
            if let owner = sharedEnvironmentOwner(for: kind, excluding: id) {
                g.sharedWith = owner
            } else {
                g = giveOwnEnvironment(g)
            }
            update(g)
        }
        if kind.needsRosetta && !runtimes.rosetta { await runtimes.checkRosetta() }
        if let refusal = startBlocker(g) { throw FerryError(refusal) }
        try await runtimes.ensure(kind)
        let drawsWithDXVK = engine.stagingPath(drawing: g.drawsWith) == .dxvk
        if drawsWithDXVK { try await runtimes.ensure(.dxvk) }
        if engine == .mullion && g.arch == .x86 && kind == .arm64 {
            if runtimes.info[.arm64]?.asset?.lowercased().hasSuffix(".zip") != true {
                let others = games.filter { $0.id != id && (running.contains($0.id) || preparing.contains($0.id)) && runtimeKind($0) == .arm64 }
                if let refusal = EngineUpdateGate.swapRefusal(othersUsingEngine: others.count) { throw FerryError(refusal) }
                status = String(localized: "Updating MetalSharp Wine to the version that runs 32-bit games…")
                updating = true
                defer { updating = false }
                try await runtimes.install(.arm64)
            }
            let template = templateURL(.arm64)
            let marker = try? String(contentsOf: template.appendingPathComponent(".ferry-template"), encoding: .utf8)
            if !fm.exists(template.appendingPathComponent("system.reg")) || Mullion32.lacks32Bit(template) {
                status = String(localized: "Building the Mullion Windows environment for 32-bit games…")
                try await buildTemplate(.arm64)
            } else if !TemplateUpdate.isCurrent(marker: marker, asset: runtimes.info[.arm64]?.asset ?? "?", librarySet: Self.librarySetVersion) {
                status = String(localized: "Updating the Mullion Windows environment for 32-bit games…")
                _ = try? await refreshTemplate(.arm64, byUser: false)
            }
            let own = prefixURL(id, .arm64)
            if Mullion32.lacks32Bit(own) {
                let owner = environmentOwner(of: g)
                let users = games.filter { $0.id != id && (running.contains($0.id) || preparing.contains($0.id)) && prefixURL($0.id, .arm64) == own }
                if !users.isEmpty {
                    let names = ListFormatter.localizedString(byJoining: users.map(\.name))
                    throw FerryError(String(localized: "\(owner.name)'s Windows environment can't run 32-bit programs and has to be replaced. Quit \(names) first: they use it. [\(users.count)]", comment: "The [number] only chooses between it uses and they use; it isn't shown"))
                }
                if let aside = try Mullion32.moveAsideIfLacks32Bit(own) {
                    let moved = String(localized: "\(owner.name)'s Windows environment was made by an older MetalSharp Wine that can't run 32-bit programs, so Ferry moved it aside to \(aside.path). Anything saved in it is still there.")
                    status = String(localized: "Moved \(owner.name)'s old Windows environment aside; making a new one…")
                    g.applied[RuntimeKind.arm64.rawValue] = nil
                    if g.sharedWith != nil {
                        throw FerryError(sentences(moved, String(localized: "Start \(owner.name) once to make a new one, then reinstall what was in it.")))
                    }
                    noticeMessage = sentences(moved, String(localized: "A new one is being made; reinstall anything that was installed into the old one."))
                }
            }
        }
        guard let wine = runtimes.wine(for: kind, arch: g.arch) else {
            throw FerryError(String(localized: "\(kind.title) is installed but its wine program is missing. Reinstall it in Settings ▸ Engines."))
        }

        let prefix = prefixURL(id, kind)
        let env = environment(for: g, engine: engine, prefix: prefix)
        let setupLog = logURL(id, "setup")

        if g.sharedWith != nil {
            let owner = environmentOwner(of: g)
            guard fm.exists(prefix.appendingPathComponent("system.reg")) else {
                throw FerryError(String(localized: "\(g.name) runs inside \(owner.name)'s Windows environment, which hasn't been created yet. Start \(owner.name) once first."))
            }
            if drawsWithDXVK { installDXVK(into: prefix) }
            return PreparedGame(game: g, engine: engine, kind: kind, wine: wine, prefix: prefix, env: env)
        }

        let template = templateURL(kind)
        if [RuntimeKind.mach9, .x64, .ferry].contains(kind), !fm.exists(prefix.appendingPathComponent("system.reg")),
           !fm.exists(template.appendingPathComponent("system.reg")) {
            status = kind == .x64 ? String(localized: "Preparing D3DMetal 4's Windows environment (first time only, a few minutes)…")
                : kind == .ferry ? String(localized: "Preparing Ferry's Wine Engine's Windows environment (first time only, a few minutes)…")
                : String(localized: "Preparing Mach9's Windows environment (first time only, a few minutes)…")
            try await buildTemplate(kind)
        }
        if !fm.exists(prefix.appendingPathComponent("system.reg")),
           fm.exists(template.appendingPathComponent("system.reg")) {
            status = String(localized: "Setting up \(g.name)…")
            try? fm.createDirectory(at: bottleURL(id), withIntermediateDirectories: true)
            fm.removeIfPresent(prefix)
            await Shell.run("/bin/cp", ["-cR", template.path, prefix.path], log: setupLog)
            if fm.exists(prefix.appendingPathComponent("system.reg")) {
                g.applied[kind.rawValue] = Self.templateSignature
                if !g.runtimesInstalled.contains(kind.rawValue) { g.runtimesInstalled.append(kind.rawValue) }
                update(g)
            }
        }

        if !fm.exists(prefix.appendingPathComponent("system.reg")) {
            status = String(localized: "Creating a Windows environment for \(g.name)…")
            try? fm.createDirectory(at: bottleURL(id), withIntermediateDirectories: true)
            let what = String(localized: "creating \(g.name)'s Windows environment")
            try await runLimited(wine.path, ["wineboot", "--init"], env: env, log: setupLog, kind: kind, limit: Self.winebootLimit, what: what)
            if let server = runtimes.wineserver(for: kind) {
                try await runLimited(server.path, ["-w"], env: env, log: setupLog, kind: kind, limit: Self.wineWaitLimit, what: what)
            }
            guard fm.exists(prefix.appendingPathComponent("system.reg")) else {
                throw FerryError(String(localized: "Wine couldn't create the Windows environment. Open its settings and click Show Setup Log for details."))
            }
            g.applied[kind.rawValue] = nil
        }

        let dpi = g.settings.windowsDPI(graphics: g.drawsWith)
        let signature = g.settings.registrySignature(kind: kind) + "|dpi\(dpi)" + (kind == .mach9 ? "|virtual-modes" : "") + "|pads-as-xbox"
        if g.applied[kind.rawValue] != signature {
            status = String(localized: "Applying settings…")
            do {
                try await applyWindowsSettings(g.settings, wine: wine, env: env, prefix: prefix, log: setupLog, kind: kind,
                                               what: String(localized: "applying \(g.name)'s Windows settings"), dpi: dpi)
            } catch {
                throw FerryError(sentences(error.localizedDescription,
                                           String(localized: "Start the \(g.shownNoun) again: Ferry applies the settings at the next start. If it stops here again, choose Troubleshoot… for the \(g.shownNoun).")))
            }
            if !running.contains(where: { prefixURL($0, kind) == prefix }),
               let server = runtimes.wineserver(for: kind) {
                _ = await Shell.run(server.path, ["-k"], env: env, log: setupLog, limit: Self.wineKillLimit, stop: {})
            }
            g.applied[kind.rawValue] = signature
            update(g)
        }

        await installFonts(wine: wine, env: env, prefix: prefix, log: setupLog)
        await shareSaves(prefix: prefix, ownerID: id)
        if drawsWithDXVK { installDXVK(into: prefix) }
        return PreparedGame(game: g, engine: engine, kind: kind, wine: wine, prefix: prefix, env: env)
    }

    func installDXVK(into prefix: URL) {
        let version = runtimes.info[.dxvk]?.version ?? "?"
        let marker = prefix.appendingPathComponent(".ferry-dxvk")
        if (try? String(contentsOf: marker, encoding: .utf8)) == version { return }
        let dirs = runtimes.dxvkFolders()
        let windows = prefix.appendingPathComponent("drive_c/windows")
        for (source, target) in [(dirs.x64, "system32"), (dirs.x32, "syswow64")] {
            guard let source, let dlls = try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) else { continue }
            let dest = windows.appendingPathComponent(target)
            guard fm.isDirectory(dest) else { continue }
            for dll in dlls where dll.pathExtension.lowercased() == "dll" {
                let out = dest.appendingPathComponent(dll.lastPathComponent)
                fm.removeIfPresent(out)
                try? fm.copyItem(at: dll, to: out)
            }
        }
        try? version.write(to: marker, atomically: true, encoding: .utf8)
    }

    func play(_ id: UUID, spaceChecked: Bool = false) {
        guard !running.contains(id), !preparing.contains(id) else { return }
        if ProcessInfo.processInfo.isLowPowerModeEnabled && !lowPowerAcknowledged {
            lowPowerPrompt = id
            return
        }
        if !spaceChecked {
            let free = DiskUsage.free(at: Paths.root)
            freeBytes = free
            if DiskSpace.level(free: free) == .full { lowDiskPrompt = .play(id); return }
        }
        do { try claimStart(id, spaceChecked: true) } catch {
            errorMessage = error.localizedDescription
            return
        }
        Task {
            do { try await startClaimed(id) } catch { errorMessage = error.localizedDescription }
        }
    }

    func startGame(_ id: UUID) async throws {
        try claimStart(id)
        try await startClaimed(id)
    }

    func startGameInBackground(_ id: UUID) throws {
        try claimStart(id)
        Task { try? await startClaimed(id) }
    }

    private func claimStart(_ id: UUID, spaceChecked: Bool = false) throws {
        guard !running.contains(id), !preparing.contains(id) else {
            throw FerryError(String(localized: "\(game(id)?.name ?? String(localized: "That program")) is already running or starting."))
        }
        if !spaceChecked, let free = DiskUsage.free(at: Paths.root), DiskSpace.level(free: free) == .full {
            throw FerryError(String(localized: "Only \(DiskSpace.text(free)) is free on this Mac. Games write saves, logs and settings as they run: with this little room they can crash, fail to start or lose progress. Free up a few GB first (Ferry's Storage, or System Settings ▸ General ▸ Storage)."))
        }
        if ProcessInfo.processInfo.isLowPowerModeEnabled && !lowPowerAcknowledged {
            throw FerryError(String(localized: "Low Power Mode is on. macOS slows the processor and graphics in Low Power Mode, so games run noticeably slower and their sound can crackle. Turn it off in System Settings ▸ Battery, or Control Center, for the best performance."))
        }
        if let refusal = EngineUpdateGate.startRefusal(updating: updating) { throw FerryError(refusal) }
        preparing.insert(id)
        startFailures[id] = nil
    }

    private func startClaimed(_ id: UUID) async throws {
        defer { preparing.remove(id); status = nil }
        setupLogMark[id] = (try? FileManager.default.attributesOfItem(atPath: logURL(id, "setup").path)[.size] as? UInt64) ?? 0
        var prepared: PreparedGame?
        do {
            let p = try await prepare(id, forLaunch: true)
            prepared = p
            if p.linuxEngine {
                _ = await applyMullionDLSS(p)
                status = String(localized: "Starting \(p.game.name)…")
                try launch(p)
                return
            }
            let autoRuntimes = UserDefaults.standard.object(forKey: "autoRuntimes") as? Bool ?? true
            if autoRuntimes && p.game.sharedWith == nil && !p.game.runtimesInstalled.contains(p.kind.rawValue) {
                _ = await installLibraries(p)
            }
            await applyDDrawFixes(p)
            await applyLegacyDirectX(p)
            await prepareDotNet(p)
            await applyFileDialogs(p)
            await prepareGDK(p)
            let vkd3d = usesVKD3DProton(p.game, engine: p.engine)
            var vkd3dNotes = vkd3d ? [] : applyVKD3DProton(p)
            applyVSyncHelpers(p)
            if vkd3d { vkd3dNotes = applyVKD3DProton(p) }
            applyUpstreamDXMT(p)
            await applyDXGIHelperOverride(p)
            await applyDXVKD3D9(p)
            syncD3DMetal(p)
            applyDrawCopies(p)
            applyHideROV(p)
            let ready = withWebView2(p)
            let dlssNote = await applyMullionDLSS(ready)
            await watchInstaller(p)
            try await prepareMetalVR(p)
            status = String(localized: "Starting \(p.game.name)…")
            try launch(ready, logNotes: vkd3dNotes + (dlssNote.map { [$0] } ?? []))
        } catch {
            metalVRGameEnded(id)
            installWatches[id] = nil
            startFailures[id] = error.localizedDescription
            if let p = prepared { await storeGDKSignIn(p.game, prefix: p.prefix) }
            throw error
        }
    }

    func pendingDownloads(_ id: UUID) -> [String] {
        guard let g = game(id) else { return [] }
        if usesLinuxEngine(g) { return runtimes.info[.arm64] == nil ? [RuntimeKind.arm64.title] : [] }
        let engine = resolvedEngine(g), kind = runtimeKind(g)
        let prefix = prefixURL(id, kind), template = templateURL(kind)
        let hasEnvironment = fm.exists(prefix.appendingPathComponent("system.reg"))
        let hasTemplate = fm.exists(template.appendingPathComponent("system.reg"))
        var f = AssistantRuns.StartFacts()
        f.engineTitle = kind.title
        f.engineInstalled = runtimes.info[kind] != nil
        if engine == .mullion && g.arch == .x86 {
            f.mullion32 = true
            let asset = runtimes.info[.arm64]?.asset
            f.metalSharpFullBuild = asset?.lowercased().hasSuffix(".zip") == true
            let marker = (try? String(contentsOf: templateURL(.arm64).appendingPathComponent(".ferry-template"), encoding: .utf8)) ?? ""
            f.mullionTemplateCurrent = asset.map { marker.contains($0) } == true && marker.contains("libs\(Self.librarySetVersion)")
        }
        let s = g.settings
        f.usesDXVK = engine.stagingPath(drawing: g.drawsWith) == .dxvk
            || (s.dxvkD3D9 && engine != .mach9 && !usesBundledDXVK(g, engine: engine) && !usesBetaDXVK(g, engine: engine))
        f.dxvkInstalled = runtimes.info[.dxvk] != nil
        f.shared = g.sharedWith != nil
        f.buildsTemplateOnFirstUse = [RuntimeKind.mach9, .x64, .ferry].contains(kind)
        f.hasEnvironment = hasEnvironment
        f.hasTemplate = hasTemplate
        f.librariesInstalled = g.runtimesInstalled.contains(kind.rawValue)
        f.autoLibraries = UserDefaults.standard.object(forKey: "autoRuntimes") as? Bool ?? true
        var components: [Component] = []
        for lib in Self.windowsLibraries where Component.isOn(lib.component) && !(lib.needs32bitWine && !kind.supports32bit)
                                               && !runtimes.isCached(lib.file) && !components.contains(lib.component) {
            if case .cacheOnly = lib.method { continue }
            components.append(lib.component)
        }
        f.uncachedLibraries = components.map { $0.title + ($0.approxBytes > 0 ? " (about \($0.approxBytes / 1_000_000) MB)" : "") }
        f.x86 = g.arch == .x86
        f.dgVoodooOn = s.dgVoodoo
        f.dgVoodooReady = dgVoodooFiles() != nil
        f.cncDdrawOn = s.cncDdraw
        f.cncDdrawReady = cachedCncDdrawDLL() != nil
        f.cncDdrawZipCached = runtimes.isCached("cnc-ddraw.zip")
        f.ddrawBesideGame = fm.exists(URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("ddraw.dll"))
        f.directMusicOrPlayOn = s.nativeDirectMusic || s.nativeDirectPlay
        f.legacyDirectXReady = cachedLegacyDirectX() != nil
        f.legacyPackageCached = Self.windowsLibraries.first { $0.component == .legacyDirectX }.map { runtimes.isCached($0.file) } ?? false
        f.dotNetProgram = PEParser.parse(URL(fileURLWithPath: g.exePath))?.isDotNet == true
        f.dotNet48On = Component.isOn(.dotNet48)
        let environment: URL? = f.mullion32 ? nil : hasEnvironment ? prefix : hasTemplate ? template : nil
        if let windows = environment?.appendingPathComponent("drive_c/windows", isDirectory: true) {
            f.dotNetInEnvironment = fm.exists(windows.appendingPathComponent("Microsoft.NET/Framework/v4.0.30319/clr.dll"))
                || fm.exists(windows.appendingPathComponent("Microsoft.NET/Framework64/v4.0.30319/clr.dll"))
            f.managedDirectXInEnvironment = fm.exists(windows.appendingPathComponent("assembly/GAC/Microsoft.DirectX.Direct3D"))
        } else {
            f.dotNetInEnvironment = nil
            f.managedDirectXInEnvironment = nil
        }
        f.dotNetLoaderReady = cachedDotNetLoader() != nil
        f.dotNetPackageCached = runtimes.isCached(Self.dotNet40File)
        f.managedDirectXReady = cachedManagedDirectX() != nil
        f.directXPackageCached = Self.windowsLibraries.first { $0.component == .directX }.map { runtimes.isCached($0.file) } ?? false
        f.sevenZipInstalled = runtimes.sevenZipInstalled
        return AssistantRuns.startDownloads(f)
    }

    func rovReportURL(_ id: UUID) -> URL { logURL(id, "rov-detected").deletingPathExtension().appendingPathExtension("txt") }

    func watchesForROV(_ g: Game, engine: EngineID) -> Bool {
        guard engine == .d3dmetal, !g.settings.hideROV, !g.rovSeen, g.rovWatchLaunches < 3, g.sharedWith == nil,
              [.dx12, .unknown].contains(g.graphics), g.exePath.lowercased().hasSuffix(".exe") else { return false }
        let dir = URL(fileURLWithPath: g.exePath).deletingLastPathComponent()
        if modOwning(dir.appendingPathComponent("d3d12.dll"), in: g) != nil { return false }
        return !hasAntiCheat(g)
    }

    func hasAntiCheat(_ g: Game) -> Bool { Self.antiCheatFound(exePath: g.exePath) ?? false }

    private nonisolated static func antiCheatFound(exePath: String) -> Bool? {
        let fm = FileManager.default, dir = URL(fileURLWithPath: exePath).deletingLastPathComponent()
        guard let beside = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }
        let names = beside + ((try? fm.contentsOfDirectory(atPath: dir.deletingLastPathComponent().path)) ?? [])
        let antiCheat = ["easyanticheat", "battleye", "beservice", "vgk", "xigncode", "gameguard", "eaanticheat", "ace-base"]
        return names.contains { name in antiCheat.contains { name.lowercased().contains($0) } }
    }

    func lookAtGameFolder(_ exePath: String) {
        XAudio2Usage.look(in: URL(fileURLWithPath: exePath, isDirectory: false)) { [weak self] in self?.objectWillChange.send() }
        guard antiCheatLooking.insert(exePath).inserted else { return }
        Task {
            await lookForAntiCheat(exePath)
            antiCheatLooking.remove(exePath)
        }
    }

    func lookForAntiCheat(_ exePath: String) async {
        let found = await Task.detached { Self.antiCheatFound(exePath: exePath) }.value
        if let found, antiCheatSeen[exePath] != found { antiCheatSeen[exePath] = found }
    }

    static let autoTessellationStart = SettingsCatalog.autoTessellationStart
    static let tessellationLevels = SettingsCatalog.tessellationLevels

    func tessellationCap(_ g: Game) -> Int? {
        guard g.drawsWith == .dx11 else { return nil }
        let level = g.settings.maxTessellation > 0 ? g.settings.maxTessellation : (g.learnedTessellation ?? Self.autoTessellationStart)
        return level >= 64 ? nil : level
    }

    private func checkTessellation(_ id: UUID, engine: EngineID) {
        guard engine == .mach9, let g = game(id), g.settings.maxTessellation == 0, g.drawsWith == .dx11 else { return }
        let log = logURL(id, "game")
        Task {
            let refused = await Task.detached {
                (try? Data(contentsOf: log, options: .alwaysMapped))?.range(of: Data("Failed to create tessellation raster PSO".utf8)) != nil
            }.value
            guard refused, var g = game(id), g.settings.maxTessellation == 0 else { return }
            g.learnedTessellation = max(Self.tessellationLevels[0], (g.learnedTessellation ?? Self.autoTessellationStart) - 4)
            update(g)
        }
    }

    private func checkForStall(_ id: UUID) {
        guard let g = game(id), g.settings.fastSync, !g.stallPrompted, !usesLinuxEngine(g), engineHasFastSync(g) else { return }
        let log = logURL(id, "game")
        Task {
            let stalled = await Task.detached {
                LogDoctor.diagnose(LogDoctor.read(log), next: nil, engineHasFastSync: true).contains { $0.fix == .fastSyncOff }
            }.value
            guard stalled, var g = game(id), g.settings.fastSync, !g.stallPrompted else { return }
            g.stallPrompted = true
            update(g)
            if running.isEmpty && rovPrompt == nil { stallPrompt = id }
        }
    }

    private func checkROVReport(_ id: UUID) {
        let report = rovReportURL(id)
        guard fm.exists(report), var g = game(id) else { return }
        fm.removeIfPresent(report)
        g.rovSeen = true
        update(g)
        if !g.settings.hideROV && running.isEmpty { rovPrompt = id }
    }

    private func applyHideROV(_ p: PreparedGame) {
        guard var g = game(p.game.id) else { return }
        let target = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("d3d12.dll")
        guard let helper = Bundle.main.url(forResource: "d3d12-hide-rov", withExtension: "dll") else { return }
        if (g.settings.hideROV || watchesForROV(g, engine: p.engine) || usesVSyncD3D12(g, engine: p.engine)) && p.engine == .d3dmetal {
            if g.settings.hideROV, let mod = modOwning(target, in: g) {
                noteModOwns(target, mod, setting: String(localized: "Hide ROV support"), game: g)
                return
            }
            if watchesForROV(g, engine: p.engine) {
                fm.removeIfPresent(rovReportURL(g.id))
                g.rovWatchLaunches += 1
                update(g)
            }
            let ours = fm.contentsEqual(atPath: target.path, andPath: helper.path)
            if ours && g.hideROVPlaced == target.path { return }
            if fm.exists(target) && !ours {
                if g.settings.hideROV {
                    errorMessage = String(localized: "\(g.name) comes with its own d3d12.dll, so Ferry can't add its ROV helper there. Hide ROV support is off for this game.")
                }
                return
            }
            fm.removeIfPresent(target)
            if (try? fm.copyItem(at: helper, to: target)) != nil {
                g.hideROVPlaced = target.path
                update(g)
            }
        } else if let placed = g.hideROVPlaced {
            let url = URL(fileURLWithPath: placed)
            if fm.contentsEqual(atPath: placed, andPath: helper.path) { fm.removeIfPresent(url) }
            g.hideROVPlaced = nil
            update(g)
        }
    }

    private func applyDXVKD3D9(_ p: PreparedGame) async {
        guard var g = game(p.game.id) else { return }
        let target = URL(fileURLWithPath: g.exePath).deletingLastPathComponent()
            .appendingPathComponent(usesD3D9Helper(g) ? "d3d9-dxvk.dll" : "d3d9.dll")
        if g.settings.dxvkD3D9 && p.engine != .mach9 && !usesBundledDXVK(g, engine: p.engine) {
            if let mod = modOwning(target, in: g) {
                noteModOwns(target, mod, setting: String(localized: "DirectX 9 via DXVK"), game: g)
                return
            }
            if let placed = g.dxvkD3D9Placed, placed != target.path {
                removeDXVKD3D9(placed, arch: g.arch)
                g.dxvkD3D9Placed = nil
                update(g)
            }
            let dll: URL
            if usesBetaDXVK(g, engine: p.engine), let beta = betaDXVK32() {
                dll = beta
            } else {
                if g.dxvkD3D9Placed == nil || !fm.exists(target) { status = String(localized: "Adding DXVK's DirectX 9…") }
                try? await runtimes.ensure(.dxvk)
                let dirs = runtimes.dxvkFolders()
                guard let folder = g.arch == .x86 ? dirs.x32 : dirs.x64 else { return }
                dll = folder.appendingPathComponent("d3d9.dll")
                guard fm.exists(dll) else {
                    errorMessage = String(localized: "This DXVK version doesn't include DirectX 9, so \(g.name) will keep using WineD3D.")
                    return
                }
            }
            if g.dxvkD3D9Placed == target.path && fm.exists(target) {
                if fm.contentsEqual(atPath: target.path, andPath: dll.path) { return }
                fm.removeIfPresent(target)
            }
            if isDrawCopiesHelper(target.path) { fm.removeIfPresent(target) }
            guard !fm.exists(target) else { return }
            if (try? fm.copyItem(at: dll, to: target)) != nil {
                g.dxvkD3D9Placed = target.path
                update(g)
            }
        } else if let placed = g.dxvkD3D9Placed {
            removeDXVKD3D9(placed, arch: g.arch)
            g.dxvkD3D9Placed = nil
            update(g)
        }
    }

    func usesBundledDXVK(_ g: Game, engine: EngineID) -> Bool {
        guard engine == .mullion, !mullionOnRosetta(g), g.settings.dxvkD3D9, g.arch != .x86, runtimes.kosmicKrispDriver() != nil,
              let bin = runtimes.binDir(.arm64) else { return false }
        return fm.exists(bin.deletingLastPathComponent().appendingPathComponent("lib/dxvk/x86_64-windows/d3d9.dll"))
    }

    private func removeDXVKD3D9(_ placed: String, arch: PEArch) {
        let dirs = runtimes.dxvkFolders()
        let ours = [(arch == .x86 ? dirs.x32 : dirs.x64)?.appendingPathComponent("d3d9.dll"), arch == .x86 ? betaDXVK32() : nil]
        if ours.contains(where: { $0.map { fm.contentsEqual(atPath: placed, andPath: $0.path) } ?? false }) {
            fm.removeIfPresent(URL(fileURLWithPath: placed))
        }
    }

    func drawsCopies(_ g: Game) -> Bool {
        g.settings.drawCopies ?? (g.drawsWith == .dx9 || (g.framework == "Clickteam Fusion" && g.drawsWith == .unknown))
    }

    func usesD3D9Helper(_ g: Game) -> Bool {
        drawsCopies(g) || (frameCap(g) != nil && g.drawsWith == .dx9) || reportsMultiplyAdd(g)
    }

    func reportsMultiplyAdd(_ g: Game) -> Bool {
        g.settings.reportMultiplyAdd && g.drawsWith == .dx9 && resolvedEngine(g) == .mach9 && g.settings.mach9Direct3D != "wined3d"
    }

    func frameCap(_ g: Game) -> Int? {
        let limit = g.settings.fpsLimit > 0 ? g.settings.fpsLimit : nil
        guard g.settings.vsync else { return limit }
        return min(limit ?? Int.max, Platform.displayHz)
    }

    func helpersAllowed(_ g: Game) -> Bool {
        g.sharedWith == nil && g.exePath.lowercased().hasSuffix(".exe") && !hasAntiCheat(g)
    }

    func helpersShown(_ g: Game) -> Bool {
        guard g.sharedWith == nil, g.exePath.lowercased().hasSuffix(".exe") else { return false }
        if let seen = antiCheatSeen[g.exePath] { return !seen }
        lookAtGameFolder(g.exePath)
        return true
    }

    func hasFrameLimiter(_ g: Game) -> Bool {
        let engine = resolvedEngine(g), s = g.settings
        let path = engine.stagingPath(drawing: g.drawsWith)
        if path == .dxvk || (s.dxvkD3D9 && engine != .mach9) { return true }
        if engine == .mach9 && s.mach9Direct3D != "wined3d" { return true }
        if engine == .mullion && [.dx10, .dx11, .dx12].contains(g.drawsWith) && ["", "dxvk"].contains(s.metalSharpBackend) { return true }
        if g.drawsWith == .dx9 { return true }
        if path == .d3dmetal && [.dx10, .dx11, .dx12, .unknown].contains(g.drawsWith) { return helpersShown(g) }
        if path == .wined3d && [.dx10, .dx11, .dx12, .unknown].contains(g.drawsWith) { return helpersShown(g) && vsyncHelperMissing(g) == nil }
        return false
    }

    func vsyncHelperMissing(_ g: Game) -> VSyncHelper.Missing? {
        let engine = resolvedEngine(g)
        guard engine.stagingPath(drawing: g.drawsWith) == .wined3d, [.dx10, .dx11, .dx12, .unknown].contains(g.drawsWith),
              helpersShown(g), !wantsUpstreamDXMT(g, engine: engine), !usesVKD3DProton(g, engine: engine) else { return nil }
        let folder = URL(fileURLWithPath: g.exePath, isDirectory: false).deletingLastPathComponent()
        if !VSyncHelper.folderNameWorks(folder, prefix: prefixURL(g.id, engine.runtime)) { return .folderName }
        if runtimes.info[engine.runtime] != nil && wineLib(g, engine: engine) == nil {
            return VSyncHelper.wineLibTooLong(wine: runtimes.wine(for: engine.runtime, arch: g.arch)) ? .enginePath : .wineDXGI
        }
        return nil
    }

    func vsyncHelpers(_ g: Game, engine: EngineID) -> [String] {
        guard frameCap(g) != nil, helpersAllowed(g), !usesUpstreamDXMT(g, engine: engine), !usesVKD3DProton(g, engine: engine) else { return [] }
        return VSyncHelper.names(path: engine.stagingPath(drawing: g.drawsWith), graphics: g.drawsWith,
                                 dxgiReady: wineLib(g, engine: engine) != nil && dxgiKeys(g, engine: engine) != nil)
    }

    func dxgiKeys(_ g: Game, engine: EngineID) -> [String]? {
        VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: g.exePath).deletingLastPathComponent(), prefix: prefixURL(g.id, engine.runtime))
    }

    func wineLib(_ g: Game, engine: EngineID) -> String? {
        VSyncHelper.wineLib(wine: runtimes.wine(for: engine.runtime, arch: g.arch), arch: g.arch, exists: { self.fm.exists($0) })
    }

    func usesVSyncD3D12(_ g: Game, engine: EngineID) -> Bool {
        engine == .d3dmetal && frameCap(g) != nil && [.dx12, .unknown].contains(g.drawsWith) && helpersAllowed(g)
    }

    static func nativeFirst(_ name: String, in overrides: String) -> String { setting([name], to: "n,b", in: overrides) }

    static func setting(_ names: [String], to mode: String, in overrides: String) -> String {
        DLLOverrides.setting(names, to: mode, in: overrides)
    }

    func padHelpers(_ g: Game) -> [String] {
        PadMap.current.isEmpty || !helpersAllowed(g) ? [] : Self.xinputNames
    }
    static let xinputNames = ["xinput1_3", "xinput1_4", "xinput9_1_0", "xinput1_2", "xinput1_1"]

    private func helper(_ name: String, _ arch: PEArch) -> URL? {
        let base = name.hasPrefix("xinput") ? "xinput-remap" : "dxgi-vsync"
        return Bundle.main.url(forResource: base + (arch == .x86 ? "-x86" : "-x64"), withExtension: "dll")
    }

    private func applyVSyncHelpers(_ p: PreparedGame) {
        guard var g = game(p.game.id) else { return }
        let dir = URL(fileURLWithPath: g.exePath).deletingLastPathComponent()
        let wanted = Set(vsyncHelpers(g, engine: p.engine) + padHelpers(g))
        var placed = g.vsyncPlaced
        for name in ["dxgi", "d3d11"] + Self.xinputNames {
            let target = dir.appendingPathComponent("\(name).dll")
            let ours = placed.contains(target.path)
            if wanted.contains(name), let helper = helper(name, g.arch), modOwning(target, in: g) == nil {
                if fm.contentsEqual(atPath: target.path, andPath: helper.path) {
                    if !ours { placed.append(target.path) }
                    continue
                }
                if fm.exists(target) && !ours { continue }
                fm.removeIfPresent(target)
                if (try? fm.copyItem(at: helper, to: target)) != nil, !ours { placed.append(target.path) }
            } else if ours {
                if modOwning(target, in: g) == nil { fm.removeIfPresent(target) }
                placed.removeAll { $0 == target.path }
            }
        }
        for path in placed where URL(fileURLWithPath: path).deletingLastPathComponent().path != dir.path {
            let target = URL(fileURLWithPath: path), name = target.deletingPathExtension().lastPathComponent
            let ferrys = [PEArch.x86, .x64].contains { helper(name, $0).map { fm.contentsEqual(atPath: path, andPath: $0.path) } ?? false }
            if ferrys && modOwning(target, in: g) == nil { fm.removeIfPresent(target) }
            placed.removeAll { $0 == path }
        }
        if placed != g.vsyncPlaced {
            g.vsyncPlaced = placed
            update(g)
        }
    }

    private func applyDXGIHelperOverride(_ p: PreparedGame) async {
        guard var g = game(p.game.id) else { return }
        let helper = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("dxgi.dll").path
        let keys = dxgiKeys(g, engine: p.engine) ?? []
        let wanted = g.vsyncPlaced.contains(helper) ? keys : []
        let userReg = (try? Data(contentsOf: p.prefix.appendingPathComponent("user.reg"))).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let change = VSyncHelper.registryChange(wanted: wanted, others: g.dxgiRegistryKeys + keys, userReg: userReg)
        if let lines = change.lines {
            let log = logURL(p.game.id, "setup")
            do {
                try await applyRegistryLimited(lines, name: "ferry-dxgi-helper", wine: p.wine, env: p.env, prefix: p.prefix, log: log,
                                               kind: p.kind, what: String(localized: "applying \(g.name)'s Windows settings"))
            } catch {
                let line = "Ferry: the VSync helper's registry keys weren't written (\(error.localizedDescription)) and are tried again next start.\n"
                if let out = try? FileHandle(forWritingTo: log) { _ = try? out.seekToEnd(); try? out.write(contentsOf: Data(line.utf8)); try? out.close() }
            }
        }
        if change.record != g.dxgiRegistryKeys {
            g.dxgiRegistryKeys = change.record
            update(g)
        }
    }

    private func drawCopiesHelper(_ arch: PEArch) -> URL? {
        Bundle.main.url(forResource: arch == .x86 ? "d3d9-ferry-x86" : "d3d9-ferry-x64", withExtension: "dll")
    }

    private func isDrawCopiesHelper(_ path: String) -> Bool {
        [PEArch.x86, .x64].contains { drawCopiesHelper($0).map { fm.contentsEqual(atPath: path, andPath: $0.path) } ?? false }
    }

    private func syncD3DMetal(_ p: PreparedGame) {
        guard p.kind == .gptk else { return }
        let system32 = p.prefix.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        guard fm.isDirectory(system32) else { return }
        for dll in runtimes.d3dmetalDLLs() {
            let copy = system32.appendingPathComponent(dll.lastPathComponent)
            if fm.contentsEqual(atPath: dll.path, andPath: copy.path) { continue }
            fm.removeIfPresent(copy)
            try? fm.copyItem(at: dll, to: copy)
        }
    }

    private func applyDrawCopies(_ p: PreparedGame) {
        guard var g = game(p.game.id), let helper = drawCopiesHelper(g.arch) else { return }
        let target = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("d3d9.dll")
        if usesD3D9Helper(g) {
            if let mod = modOwning(target, in: g) {
                if g.settings.drawCopies == true { noteModOwns(target, mod, setting: String(localized: "Faster screen copies"), game: g) }
                return
            }
            let current = fm.contentsEqual(atPath: target.path, andPath: helper.path)
            if current && g.drawCopiesPlaced == target.path { return }
            if fm.exists(target) && !current && g.drawCopiesPlaced != target.path {
                if g.settings.drawCopies == true {
                    errorMessage = String(localized: "\(g.name) comes with its own d3d9.dll, so Ferry can't add its faster screen copies there.")
                }
                return
            }
            fm.removeIfPresent(target)
            if (try? fm.copyItem(at: helper, to: target)) != nil {
                g.drawCopiesPlaced = target.path
                update(g)
            }
        } else if let placed = g.drawCopiesPlaced {
            if isDrawCopiesHelper(placed) { fm.removeIfPresent(URL(fileURLWithPath: placed)) }
            g.drawCopiesPlaced = nil
            update(g)
        }
    }

    func applyCncDdraw(_ p: PreparedGame) async {
        guard var g = game(p.game.id) else { return }
        let target = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("ddraw.dll")
        if g.settings.cncDdraw && !(g.settings.dgVoodoo && g.arch == .x86) {
            if let mod = modOwning(target, in: g) {
                noteModOwns(target, mod, setting: String(localized: "the old 2D game fix"), game: g)
                return
            }
            if g.cncDdrawPlaced == target.path && fm.exists(target) { return }
            guard !fm.exists(target) else { return }
            status = String(localized: "Adding the old 2D game fix…")
            if let dll = await cncDdrawDLL(), (try? fm.copyItem(at: dll, to: target)) != nil {
                g.cncDdrawPlaced = target.path
                update(g)
            }
        } else if let placed = g.cncDdrawPlaced {
            if let dll = cachedCncDdrawDLL(), fm.contentsEqual(atPath: placed, andPath: dll.path) {
                fm.removeIfPresent(URL(fileURLWithPath: placed))
            }
            g.cncDdrawPlaced = nil
            update(g)
        }
    }

    private func applyMullionDLSS(_ p: PreparedGame) async -> String? {
        let exe = URL(fileURLWithPath: p.game.exePath)
        let (s, engine, linux, backend) = (p.game.settings, p.engine, p.linuxEngine, p.env["GRAPHICS_BACKEND"])
        return await Task.detached {
            let route = MullionDLSS.wantedRoute(settings: s, engine: engine, linuxEngine: linux, exe: exe, graphicsBackend: backend)
            return MullionDLSS.logLine(MullionDLSS.apply(folder: exe.deletingLastPathComponent(), route: route))
        }.value
    }

    func shipsDLSS(_ g: Game) -> Bool? {
        let path = g.exePath
        if let known = dlssFound[path] { return known }
        guard !dlssLooking.contains(path) else { return nil }
        dlssLooking.insert(path)
        Task {
            let found = await Task.detached { MullionDLSS.shipsDLSS(exe: URL(fileURLWithPath: path)) }.value
            dlssLooking.remove(path)
            dlssFound[path] = found
        }
        return nil
    }

    private func launch(_ p: PreparedGame, logNotes: [String] = []) throws {
        let exe = URL(fileURLWithPath: p.game.exePath)
        guard fm.exists(exe) else {
            throw FerryError(String(localized: "\(exe.lastPathComponent) isn't where it used to be (\(exe.deletingLastPathComponent().path)). If you moved the \(p.game.noun), use Change Executable in its settings."))
        }
        var args: [String]
        switch exe.pathExtension.lowercased() {
        case "msi": args = ["msiexec", "/i", exe.path]
        case "bat": args = ["cmd", "/c", exe.path]
        default: args = [exe.path]
        }
        args += splitArguments(p.game.settings.arguments)
        if p.game.drawsWith != p.game.graphics && !p.linuxEngine && !args.contains(where: { $0.lowercased() == "-dx9" }) { args.append("-dx9") }

        let process = Process()
        let gameMode = (game(p.game.id) ?? p.game).usesGameMode
        process.executableURL = (p.kind == .gptk && gameMode ? runtimes.gameLauncher(for: .gptk, arch: p.game.arch) : nil) ?? p.wine
        process.arguments = args
        process.environment = p.env
        process.currentDirectoryURL = exe.deletingLastPathComponent()
        let log = Shell.openLog(logURL(p.game.id, "game"), truncate: true)
        if p.linuxEngine { log?.write(Data((LinuxEngine.logHeader + "\n").utf8)) }
        for note in logNotes { log?.write(Data((note + "\n").utf8)) }
        process.standardOutput = log ?? FileHandle.nullDevice
        process.standardError = log ?? FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let id = p.game.id
        let engine = p.engine
        let started = Date()
        let launched = p.game, prefix = p.prefix
        process.terminationHandler = { proc in
            try? log?.close()
            let status = proc.terminationStatus
            let seconds = Date().timeIntervalSince(started)
            Task { @MainActor in
                AppModel.shared.finished(id, status: status, seconds: seconds, engine: engine, launched: launched, prefix: prefix)
            }
        }
        try process.run()
        processes[id] = process
        startedAt[id] = started
        running.insert(id)
        if p.linuxEngine {
            linuxSessions.insert(id)
            watchLinuxEngineWindow(id, env: p.env)
        }
        if p.game.settings.macFullScreenButton && !p.linuxEngine { startWindowButtonsHelper(p) }
        if PadKeys.isOn && !hasAntiCheat(p.game) && !p.linuxEngine { startPadKeysHelper(p) }
        discordGameStarted(p.game)

        if var g = game(p.game.id) {
            g.lastPlayed = Date()
            update(g)
        }
    }

    private func finished(_ id: UUID, status: Int32, seconds: TimeInterval, engine: EngineID, launched: Game, prefix: URL) {
        processes[id] = nil
        let started = Date().addingTimeInterval(-seconds)
        Task {
            var status = status, seconds = seconds
            if !stopping.contains(id), let g = game(id) {
                var handedOff = false
                var lookUntil: Date? = nil
                if status == 0, seconds < 10 {
                    let (_, ps) = await Shell.capture("/bin/ps", ["-axww", "-o", "command="])
                    lookUntil = AssistantRuns.restartLookDeadline(status: status, seconds: seconds,
                                                                  steamRunning: AssistantRuns.steamClientRunning(psOutput: ps.lowercased()), now: Date())
                }
                while true {
                    let pids = await Self.programsRunning(from: g)
                    self.handoffPIDs[id] = pids
                    guard AssistantRuns.keepLooking(found: !pids.isEmpty, handedOff: &handedOff, now: Date(), until: lookUntil,
                                                    stoppedByFerry: stopping.contains(id)) else { break }
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                }
                self.handoffPIDs[id] = nil
                if handedOff {
                    status = 0
                    seconds = Date().timeIntervalSince(started)
                }
            }
            if prefix.lastPathComponent == LinuxEngine.folderName { appendLinuxEngineLogs(id, prefix: prefix, since: started) }
            await storeGDKSignIn(launched, prefix: prefix)
            gameEnded(id, status: status, seconds: seconds, engine: engine)
        }
    }

    static func programsRunning(from g: Game) async -> [Int32] {
        let dir = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().path
        let windowsDir = windowsFolder(of: g)
        let needles = [windowsDir.lowercased() + "\\", dir.lowercased() + "/"]
        let (_, output) = await Shell.capture("/bin/ps", ["-axww", "-o", "pid=,command="])
        var pids: [Int32] = []
        for line in output.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard let space = text.firstIndex(of: " "), let pid = Int32(text[..<space]) else { continue }
            let command = text[space...].lowercased()
            if command.contains(".exe"), !command.contains("ferry-winbuttons"), !command.contains("ferry-padkeys"), needles.contains(where: { command.contains($0) }) { pids.append(pid) }
        }
        return pids
    }

    private func startWindowButtonsHelper(_ p: PreparedGame) {
        guard let helper = Bundle.main.url(forResource: "ferry-winbuttons", withExtension: "exe") else { return }
        let helperProcess = Process()
        helperProcess.executableURL = p.wine
        helperProcess.arguments = [helper.path, Self.windowsFolder(of: p.game)]
        helperProcess.environment = p.env
        helperProcess.standardOutput = FileHandle.nullDevice
        helperProcess.standardError = FileHandle.nullDevice
        helperProcess.standardInput = FileHandle.nullDevice
        if (try? helperProcess.run()) != nil { helpers[p.game.id] = helperProcess }
    }

    private func startPadKeysHelper(_ p: PreparedGame) {
        guard let helper = Bundle.main.url(forResource: "ferry-padkeys", withExtension: "exe") else { return }
        let helperProcess = Process()
        helperProcess.executableURL = p.wine
        helperProcess.arguments = [helper.path, Self.windowsFolder(of: p.game)]
        var env = p.env
        env["FERRY_PAD_KEYS"] = PadKeys.current
        helperProcess.environment = env
        helperProcess.standardOutput = FileHandle.nullDevice
        helperProcess.standardError = FileHandle.nullDevice
        helperProcess.standardInput = FileHandle.nullDevice
        if (try? helperProcess.run()) != nil { padKeysHelpers[p.game.id] = helperProcess }
    }

    static func windowsFolder(of g: Game) -> String {
        let dir = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().path
        if let range = dir.range(of: "/drive_c/") {
            return "C:\\" + dir[range.upperBound...].replacingOccurrences(of: "/", with: "\\")
        }
        return "Z:" + dir.replacingOccurrences(of: "/", with: "\\")
    }

    func endLeftoverWine() async {
        let root = Paths.root.path
        let pids = await Task.detached { TaskList.leftovers(root: root) }.value
        guard !pids.isEmpty else { return }
        for pid in pids { kill(pid, SIGTERM) }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        for pid in pids where kill(pid, 0) == 0 { kill(pid, SIGKILL) }
    }

    private func gameEnded(_ id: UUID, status: Int32, seconds: TimeInterval, engine: EngineID) {
        linuxSessions.remove(id)
        helpers.removeValue(forKey: id)?.terminate()
        padKeysHelpers.removeValue(forKey: id)?.terminate()
        metalVRGameEnded(id)
        startedAt[id] = nil
        running.remove(id)
        Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            await endLeftoverWine()
        }
        checkROVReport(id)
        checkForStall(id)
        checkTessellation(id, engine: engine)
        discordGameEnded(id)
        let stoppedByUser = stopping.remove(id) != nil
        let end = AssistantRuns.GameEnd(status: status, seconds: seconds, stoppedByFerry: stoppedByUser, at: Date())
        lastEnded[id] = end
        let crashed = end.closedTooSoon
        if crashed, status == 0 { noteQuietDX9Quit(id, engine: engine, seconds: seconds) }
        if let watch = installWatches.removeValue(forKey: id) {
            Task {
                if await offerInstalledProgram(id, watch) { return }
                checkForReclaimableStorage()
                if crashed && status != 0, let g = game(id) { offerAnotherEngine(for: g, failed: engine, status: status) }
            }
            return
        }
        checkForReclaimableStorage()
        refreshFreeSpace()
        guard crashed, let g = game(id) else { return }
        offerAnotherEngine(for: g, failed: engine, status: status)
    }

    private func noteQuietDX9Quit(_ id: UUID, engine: EngineID, seconds: TimeInterval) {
        guard engine == .mach9, let g = game(id), g.drawsWith == .dx9, g.settings.mach9Direct3D != "wined3d",
              !(g.settings.reportMultiplyAdd && g.settings.reportAllDX9Features)
        else { return }
        let logs = URL(fileURLWithPath: g.exePath).deletingLastPathComponent().appendingPathComponent("mtld3d-logs")
        guard LogDoctor.mtld3dMadeDevice(logs: logs, since: Date().addingTimeInterval(-seconds)),
              let out = try? FileHandle(forWritingTo: logURL(id, "game")) else { return }
        defer { try? out.close() }
        _ = try? out.seekToEnd()
        let again = g.settings.reportMultiplyAdd ? " \(LogDoctor.dx9QuitAgain)" : ""
        try? out.write(contentsOf: Data("\n\(LogDoctor.dx9QuitNote) \(Int(seconds.rounded())) seconds after starting, without an error code.\(again)\n".utf8))
    }

    private func watchInstaller(_ p: PreparedGame) async {
        installWatches[p.game.id] = nil
        guard p.game.sharedWith == nil, !p.game.exePath.hasPrefix(bottleURL(p.game.id).path + "/") else { return }
        let exe = URL(fileURLWithPath: p.game.exePath)
        let driveC = p.prefix.appendingPathComponent("drive_c")
        let before = await Task.detached {
            InstalledPrograms.looksLikeInstaller(exe) ? InstalledPrograms.snapshot(driveC: driveC) : nil
        }.value
        if let before { installWatches[p.game.id] = (before, p.engine, driveC) }
    }

    private func offerInstalledProgram(_ id: UUID, _ watch: (before: InstalledPrograms.Snapshot, engine: EngineID, driveC: URL)) async -> Bool {
        guard let g = game(id) else { return false }
        let installer = URL(fileURLWithPath: g.exePath)
        let programs = await Task.detached {
            InstalledPrograms.candidates(before: watch.before, after: InstalledPrograms.snapshot(driveC: watch.driveC),
                                         driveC: watch.driveC, installer: installer) { PEVersionInfo.string("ProductName", in: $0) }
        }.value
        guard !programs.isEmpty, let current = game(id) else { return false }
        installedOffer = InstalledOffer(gameID: id, installer: current.name, engine: watch.engine, programs: programs)
        return true
    }

    func useInstalledProgram(_ program: InstalledPrograms.Candidate, from offer: InstalledOffer) {
        Task {
            let exe = program.exe
            let (arch, api) = await Task.detached { (PEInspector.arch(of: exe), PEInspector.graphicsAPI(for: exe)) }.value
            guard var g = game(offer.gameID) else { return }
            g.exePath = exe.path
            g.arch = arch
            g.graphics = api
            g.name = program.name
            let engine = arch == .x64 ? EngineID.auto : Self.engine(running: arch, sameEnvironmentAs: offer.engine)
            g.settings.engine = engine ?? .auto
            update(g)
            var text = String(localized: "\(program.name) is set up. Press Play to start it. You can delete the installer.")
            let installer = offer.engine.short
            if engine == .auto, runtimeKind(g) != offer.engine.runtime {
                text = String(localized: "\(program.name) is 64-bit, so Ferry will start it with \(resolvedEngine(g).short), which runs 64-bit programs best. If it's missing settings its installer made, set its engine to \(installer) in Settings.\n\n") + text
            } else if engine == nil {
                text = String(localized: "\(program.name) is \(arch.label), which \(installer) can't run, so Ferry will start it with \(resolvedEngine(g).short). It won't see settings its installer made in \(installer)'s environment.\n\n") + text
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
            noticeMessage = text
        }
    }

    static func engine(running arch: PEArch, sameEnvironmentAs installer: EngineID) -> EngineID? {
        let sameEnvironment = EngineID.allCases.filter { $0 != .auto && $0 != installer && $0.runtime == installer.runtime }
        return ([installer] + sameEnvironment).first { canRun(arch, on: $0) && $0.runtime.availableHere }
    }

    func stop(_ id: UUID) {
        guard let g = game(id) else { return }
        if running.contains(id) { stopping.insert(id) }
        let kind = runtimeKind(g)
        let stopPrefix = prefixURL(id, kind)
        let othersPlaying = games.contains {
            $0.id != id && running.contains($0.id) && ($0.groupedByRuntime || g.groupedByRuntime) && prefixURL($0.id, runtimeKind($0)) == stopPrefix
        }
        if g.sharedWith != nil || othersPlaying || linuxSessions.contains(id) {
            processes[id]?.terminate()
            for pid in handoffPIDs[id] ?? [] { kill(pid, SIGTERM) }
            return
        }
        if let server = runtimes.wineserver(for: kind) {
            var env = ProcessInfo.processInfo.environment
            env["WINEPREFIX"] = prefixURL(id, kind).path
            Task { await Shell.run(server.path, ["-k"], env: env) }
        }
        processes[id]?.terminate()
    }

    func runTool(_ id: UUID, _ args: [String]) {
        let linux = game(id).map(usesLinuxEngine) ?? false
        if linux {
            guard !preparing.contains(id), !running.contains(id) else {
                errorMessage = String(localized: "Quit \(game(id)?.name ?? String(localized: "it")) first, or close the tool already open: on the Linux engine its Windows environment can only run one thing at a time.")
                return
            }
            preparing.insert(id)
        }
        Task {
            defer { if linux { preparing.remove(id) } }
            do {
                let p = try await prepare(id)
                status = nil
                await Shell.run(p.wine.path, args, env: p.env, log: logURL(id, "setup"))
            } catch {
                status = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    func openDriveC(_ id: UUID) {
        guard let g = game(id) else { return }
        let driveC = activePrefix(g).appendingPathComponent("drive_c")
        if fm.exists(driveC) {
            NSWorkspace.shared.open(driveC)
        } else {
            errorMessage = String(localized: "\(g.name) doesn't have a Windows environment yet. Press Play once and it'll be created.")
        }
    }

    func openGamesFolder() {
        let dir = UnpackDestination.shownFolder
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func showGameInFinder(_ id: UUID) {
        guard let g = game(id) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: g.exePath)])
    }

    func showLog(_ id: UUID?, _ name: String) {
        let mainOpen = NSApp.windows.contains { $0.isVisible && $0.identifier?.rawValue.hasPrefix("main") == true }
        if !mainOpen, let id {
            let url = logURL(id, name)
            if fm.exists(url) { NSWorkspace.shared.open(url) } else { errorMessage = String(localized: "There's no \(name) log yet.") }
            return
        }
        logsRequest = LogsRequest(gameID: id, name: name)
    }

    func addProgram(toEnvironmentOf id: UUID) {
        guard let picked = game(id) else { return }
        let owner = environmentOwner(of: picked)
        let driveC = activePrefix(owner).appendingPathComponent("drive_c")
        guard fm.exists(driveC) else {
            errorMessage = String(localized: "\(owner.name) doesn't have a Windows environment yet. Start it once, then add programs to it.")
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.acceptedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = driveC
        panel.message = String(localized: "Choose a program inside \(owner.name)'s Windows environment (games Steam installs are in Program Files (x86)/Steam/steamapps/common)")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task {
            let (arch, api) = await Task.detached { (PEInspector.arch(of: url), PEInspector.graphicsAPI(for: url)) }.value
            var settings = owner.settings
            settings.engine = .auto
            settings.arguments = ""
            var g = Game(name: Self.friendlyName(for: url), exePath: url.path, arch: arch, graphics: api, settings: settings)
            g.sharedWith = owner.id
            let index = (games.lastIndex { $0.id == owner.id || $0.sharedWith == owner.id } ?? -1) + 1
            games.insert(g, at: min(index, games.count))
            save()
            refreshAutoIcon(g)
            if !antiCheatReport(g).found.isEmpty { Task { await refreshAntiCheatList() } }
            if linuxEngineOffer == nil && shouldOfferLinuxEngine(g) { linuxEngineOffer = LinuxEngineOffer(gameID: g.id, gameName: g.name, play: false) }
        }
    }

    func partnerProgram(of g: Game, among programs: [Analyzer.ProgramCandidate]) -> Analyzer.ProgramCandidate? {
        guard let chosen = programs.firstIndex(where: { $0.url.path == g.exePath }) else { return nil }
        let inLibrary = programs.map { program in games.contains { $0.exePath == program.url.path } }
        return ProgramChoice.partner(of: chosen, roles: programs.map(\.role), inLibrary: inLibrary).map { programs[$0] }
    }

    func offerPartnerProgram(for g: Game) async {
        let exe = URL(fileURLWithPath: g.exePath)
        guard !ModLayout.looksLikeInstaller(exe) else { return }
        let folder = programFolder(for: exe)
        let programs = await Task.detached { Analyzer.rankedPrograms(in: folder) }.value
        guard let partner = partnerProgram(of: g, among: programs) else { return }
        pairOffer = PairOffer(gameID: g.id, gameName: g.name, program: partner.url, role: partner.role)
    }

    func addPartnerProgram(_ offer: PairOffer) {
        guard let owner = game(offer.gameID).map(environmentOwner(of:)) else { return }
        Task {
            let read = await retarget(owner, to: offer.program)
            var settings = owner.settings
            settings.arguments = ""
            var g = Game(name: "\(owner.name) (\(offer.role.label ?? offer.program.lastPathComponent))", exePath: offer.program.path,
                         arch: read.arch, graphics: read.graphics, settings: settings)
            g.framework = read.framework
            g.sharedWith = owner.id
            let index = (games.lastIndex { $0.id == owner.id || $0.sharedWith == owner.id } ?? -1) + 1
            games.insert(g, at: min(index, games.count))
            save()
            refreshAutoIcon(g)
        }
    }

    static let steamInstaller = "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"
    static let steamArguments = "-cef-disable-gpu -cef-disable-gpu-compositing -no-cef-sandbox"

    func installSteam() {
        guard Platform.steamWorks else {
            errorMessage = translated(Platform.steamOnIntel)
            return
        }
        guard setupComplete, !setupRunning else {
            errorMessage = String(localized: "Finish setting up Ferry first, then install Steam.")
            return
        }
        let id: UUID
        if let existing = games.first(where: { $0.name == "Steam" && $0.sharedWith == nil }) {
            if !existing.exePath.isEmpty, fm.exists(URL(fileURLWithPath: existing.exePath)) {
                play(existing.id)
                return
            }
            id = existing.id
        } else {
            var settings = GameSettings.defaults()
            settings.engine = Platform.steamEntryEngine()
            settings.arguments = Self.steamArguments
            let steam = Game(name: "Steam", exePath: "", arch: .x64, graphics: .unknown, settings: settings)
            games.insert(steam, at: 0)
            save()
            id = steam.id
        }
        guard !preparing.contains(id), !running.contains(id) else { return }
        preparing.insert(id)
        Task {
            do {
                guard let url = URL(string: Self.steamInstaller) else { return }
                status = String(localized: "Downloading Steam…")
                let installer = try await runtimes.cachedInstaller(url, name: "SteamSetup.exe")

                var found: URL? = nil
                for engine in (Platform.isIntel ? [EngineID.ferry] : [.d3dmetal, .dxvk]).filter(\.offeredHere) {
                    if var g = game(id) {
                        g.settings.engine = engine
                        update(g)
                    }
                    let p = try await prepare(id)
                    status = String(localized: "Installing Steam…")
                    await Shell.run(p.wine.path, [installer.path, "/S"], env: p.env, log: logURL(id, "setup"))
                    if let server = runtimes.wineserver(for: p.kind) {
                        await Shell.run(server.path, ["-w"], env: p.env, log: logURL(id, "setup"))
                    }
                    found = fm.firstItem(under: p.prefix.appendingPathComponent("drive_c")) {
                        $0.lastPathComponent.lowercased() == "steam.exe" && $0.deletingLastPathComponent().lastPathComponent == "Steam"
                    }
                    if found != nil { break }
                }

                guard let steamExe = found, var g = game(id) else {
                    throw FerryError(String(localized: "Steam's installer didn't finish. Click Install Steam again to retry; if it keeps failing, open Steam's settings in Ferry and click Show Setup Log."))
                }
                g.exePath = steamExe.path
                g.arch = PEInspector.arch(of: steamExe)
                update(g)
                preparing.remove(id)
                status = nil
                play(id)
            } catch {
                preparing.remove(id)
                status = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    func makeShortcut(_ id: UUID) {
        guard let g = game(id) else { return }
        do {
            let safe = g.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            let app = Paths.shortcuts.appendingPathComponent("\(safe).app", isDirectory: true)
            let macOS = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
            fm.removeIfPresent(app)
            try fm.createDirectory(at: macOS, withIntermediateDirectories: true)

            let script = macOS.appendingPathComponent("launch")
            try "#!/bin/sh\nexec /usr/bin/open \"ferry://launch/\(id.uuidString)\"\n".write(to: script, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

            let plist: [String: Any] = [
                "CFBundleExecutable": "launch",
                "CFBundleIdentifier": "app.ferry.game.\(id.uuidString.lowercased())",
                "CFBundleName": g.name,
                "CFBundleDisplayName": g.name,
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": "1.0",
                "LSUIElement": true,
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: app.appendingPathComponent("Contents/Info.plist"))

            if let icon = self.icon(for: g) ?? NSApp.applicationIconImage {
                NSWorkspace.shared.setIcon(icon, forFile: app.path, options: [])
            }
            NSWorkspace.shared.activateFileViewerSelecting([app])
        } catch {
            errorMessage = String(localized: "Couldn't make the shortcut: \(error.localizedDescription)")
        }
    }

    func handle(_ url: URL) {
        guard let id = LaunchLink.gameID(url) else { return }
        if game(id) != nil { play(id) } else { errorMessage = String(localized: "That shortcut's program was removed from Ferry.") }
    }
}
