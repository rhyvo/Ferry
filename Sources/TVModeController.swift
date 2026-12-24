import AppKit
import Combine
import GameController
import IOKit.pwr_mgt
import SwiftUI

/// Controller Mode: the library full screen on a TV, used with a controller. Opens with the PS or Xbox button or when a
/// controller connects (Settings ▸ Controller Mode), and keeps out of the way of games.
@MainActor
final class TVModeController: ObservableObject {
    static let shared = TVModeController()

    enum Section: CaseIterable { case library, install }
    enum InstallRow: Equatable { case steam, folder(URL), program(URL) }

    @Published private(set) var isOpen = false
    @Published private(set) var section = Section.library
    @Published private(set) var focusedGame: UUID?
    @Published private(set) var folders: [URL] = []
    @Published private(set) var rows: [InstallRow] = []
    @Published private(set) var focusedRow = 0
    @Published private(set) var menuFocus: Int?
    @Published private var promptFocus = (prompt: "", choice: 0)
    @Published private(set) var pad: GCExtendedGamepad?
    @Published private(set) var screenSize = CGSize(width: 1920, height: 1080)
    let art = TVArtwork()
    static let columns = 6

    private var model: AppModel { .shared }
    private var window: TVWindow?
    private let displays = TVDisplays()
    private let sounds = TVSoundPlayer()
    private var observers: [NSObjectProtocol] = []
    private var watching: AnyCancellable?
    private var timer: Timer?
    private var repeater = PadRepeater()
    private var startedHere: Set<UUID> = []
    private var started = Date()

    // MARK: Opening

    func start() {
        guard observers.isEmpty else { return }
        started = Date()
        UserDefaults.standard.register(defaults: [TVMode.homeKey: true, TVMode.scaleKey: 100, TVMode.soundsKey: true])
        func on(_ name: Notification.Name, _ run: @escaping @MainActor () -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { run() }
            })
        }
        on(.GCControllerDidConnect) { [weak self] in self?.connected() }
        on(.GCControllerDidDisconnect) { [weak self] in self?.watchControllers() }
        on(.GCControllerDidBecomeCurrent) { [weak self] in self?.watchControllers() }
        on(UserDefaults.didChangeNotification) { [weak self] in self?.watchControllers(); self?.place() }
        on(NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.place() }
        // The Controller window gives the PS or Xbox button back to macOS as it closes.
        on(NSWindow.willCloseNotification) { [weak self] in DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.watchControllers() } }
        watching = model.$running.sink { [weak self] now in
            guard let self else { return }
            let before = self.model.running
            DispatchQueue.main.async { self.runningChanged(from: before, to: now) }
        }
        watchControllers()
    }

    private var ready: Bool { model.setupComplete && !model.setupRunning }
    private var homeOpens: Bool { UserDefaults.standard.bool(forKey: TVMode.homeKey) }

    private func connected() {
        watchControllers()
        if !isOpen, TVMode.opensOnConnect(enabled: UserDefaults.standard.bool(forKey: TVMode.connectKey), ready: ready,
                                          busy: !model.running.isEmpty || !model.preparing.isEmpty, sinceStart: Date().timeIntervalSince(started)) { open() }
    }

    /// Takes the PS or Xbox button from macOS on every controller while it has something to do here, and gives it back.
    private func watchControllers() {
        let wanted = homeOpens || isOpen
        if GCController.shouldMonitorBackgroundEvents != wanted { GCController.shouldMonitorBackgroundEvents = wanted }
        for controller in GCController.controllers() {
            guard let home = controller.extendedGamepad?.buttonHome else { continue }
            home.preferredSystemGestureState = wanted ? .disabled : .enabled
            home.pressedChangedHandler = !wanted ? nil : { [weak self] _, _, pressed in
                if pressed { MainActor.assumeIsolated { self?.homePressed() } }
            }
        }
        let now = GCController.current?.extendedGamepad ?? GCController.controllers().lazy.compactMap(\.extendedGamepad).first
        if now !== pad { pad = now }
    }

    private func homePressed() {
        if isOpen && isListening { return }
        let playing = !model.running.isEmpty || !model.preparing.isEmpty
        if TVMode.opensOnHome(enabled: homeOpens, ready: ready, gameRunning: playing,
                              startedHere: isOpen && (!playing || !startedHere.isDisjoint(with: model.running))) { open() }
    }

    func open() {
        guard ready else {
            model.errorMessage = String(localized: "Finish setting up Ferry first: click Install in the main window. After that you can drop in games and apps.")
            return
        }
        if !isOpen {
            isOpen = true
            sounds.play(.open)
            section = .library
            menuFocus = nil
            folders = []
            startedHere = model.running
            focus(games.first { model.running.contains($0.id) }?.id ?? games.first?.id)
            let new = window ?? makeWindow()
            window = new
            new.contentView = NSHostingView(rootView: TVModeView(tv: self, art: art).environmentObject(model).environmentObject(model.runtimes).ferryTheme())
            watchControllers()
        }
        place()
        comeForward()
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        sounds.play(.close)
        startedHere = []
        listen(false)
        window?.orderOut(nil)
        window?.contentView = nil
        NSApp.presentationOptions = []
        if model.running.isEmpty { displays.restore() }
        watchControllers()
    }

    private func comeForward() {
        NSApp.activate(ignoringOtherApps: true)   // from the background there is no click for macOS to go by
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        // macOS may refuse an app that activates itself from the background; opening it again is always allowed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, isOpen, !NSApp.isActive else { return }
            let options = NSWorkspace.OpenConfiguration()
            options.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options) { _, _ in
                DispatchQueue.main.async { if self.isOpen { self.window?.makeKeyAndOrderFront(nil) } }
            }
        }
    }

    private func makeWindow() -> TVWindow {
        let w = TVWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.title = String(localized: "Controller Mode")
        w.backgroundColor = .black
        w.isReleasedWhenClosed = false
        w.animationBehavior = .none
        w.collectionBehavior = [.fullScreenNone, .managed]
        w.onCommand = { [weak self] in self?.handle($0) }
        w.onKey = { [weak self] in self?.listen($0) }
        return w
    }

    /// Fills the TV, now and whenever displays change.
    private func place() {
        guard isOpen, let screen = TVDisplays.screen(), let window else { return }
        displays.makeMain(screen.displayID)
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        if window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
        if screenSize != screen.frame.size { screenSize = screen.frame.size }
    }

    private func runningChanged(from before: Set<UUID>, to now: Set<UUID>) {
        if isOpen { startedHere.formUnion(now.subtracting(before)) }
        let ended = startedHere.intersection(before.subtracting(now))
        startedHere.subtract(ended)
        guard now.isEmpty else { return }
        if isOpen { if !ended.isEmpty { comeForward() } } else { displays.restore() }
    }

    // MARK: Input

    private var isListening: Bool { timer != nil }

    /// Reads the controller only while Controller Mode is the key window: Ferry also hears it while a game is played.
    private func listen(_ on: Bool) {
        timer?.invalidate()
        timer = nil
        guard on else { return }
        repeater.ignoreHeld(pad.map(Self.held) ?? [])
        let new = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(new, forMode: .common)
        timer = new
    }

    private func tick() {
        let commands = repeater.commands(held: pad.map(Self.held) ?? [], at: ProcessInfo.processInfo.systemUptime)
        guard !commands.isEmpty else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
        var assertion: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Ferry controller input" as CFString, kIOPMUserActiveLocal, &assertion)   // a controller doesn't keep the TV awake
        commands.forEach(handle)
    }

    static func held(_ p: GCExtendedGamepad) -> Set<String> {
        let x = p.leftThumbstick.xAxis.value, y = p.leftThumbstick.yAxis.value
        let tilted = max(abs(x), abs(y)) > 0.55, sideways = abs(x) > abs(y)
        let buttons: [(String, Bool)] = [
            ("a", p.buttonA.isPressed), ("b", p.buttonB.isPressed), ("x", p.buttonX.isPressed), ("start", p.buttonMenu.isPressed),
            ("lb", p.leftShoulder.isPressed), ("rb", p.rightShoulder.isPressed),
            ("up", p.dpad.up.isPressed || (tilted && !sideways && y > 0)), ("down", p.dpad.down.isPressed || (tilted && !sideways && y < 0)),
            ("left", p.dpad.left.isPressed || (tilted && sideways && x < 0)), ("right", p.dpad.right.isPressed || (tilted && sideways && x > 0)),
        ]
        return Set(buttons.filter(\.1).map(\.0))
    }

    /// The button's own picture on the connected controller; the keyboard's key without one.
    func symbol(_ command: TVMode.Command) -> String {
        let element: GCControllerElement?, key: String
        switch command {
        case .select: (element, key) = (pad?.buttonA, "return")
        case .back: (element, key) = (pad?.buttonB, "escape")
        case .stop: (element, key) = (pad?.buttonX, "delete.left")
        case .menu: (element, key) = (pad?.buttonMenu, "space")
        case .previousTab: (element, key) = (pad?.leftShoulder, "arrow.left.to.line")
        case .nextTab: (element, key) = (pad?.rightShoulder, "arrow.right.to.line")
        default: (element, key) = (pad?.dpad, "dpad")
        }
        return element?.sfSymbolsName ?? key
    }

    /// What a command can change on screen, compared before and after to tell whether it did anything.
    private struct State: Equatable {
        let section: Section, game: UUID?, row: Int, folders: Int, menu: Int?, prompt: String?, choice: Int, scale: Int
    }

    private var state: State {
        let prompt = model.tvPrompt
        return State(section: section, game: focusedGame, row: focusedRow, folders: folders.count, menu: menuFocus, prompt: prompt?.id,
                     choice: prompt.map(focus(in:)) ?? 0, scale: UserDefaults.standard.integer(forKey: TVMode.scaleKey))
    }

    func handle(_ command: TVMode.Command) {
        let before = state, starting = model.preparing
        perform(command)
        guard isOpen else { return }   // closing has its own sound
        if let sound = TVSound.after(command, changed: state != before, launched: !model.preparing.isSubset(of: starting)) { sounds.play(sound) }
    }

    private func perform(_ command: TVMode.Command) {
        if let prompt = model.tvPrompt { return handle(command, prompt) }
        if let row = menuFocus { return handleMenu(command, row) }
        switch command {
        case .menu: menuFocus = 0
        case .previousTab, .nextTab: show(section == .library ? .install : .library)
        case .back: back()
        default: section == .library ? handleLibrary(command) : handleInstall(command)
        }
    }

    private func back() {
        if section == .install, !folders.isEmpty {
            let left = folders.removeLast()
            loadRows(focusing: left)
        } else if section == .install {
            show(.library)
        } else {
            menuFocus = 0
        }
    }

    // MARK: Library

    var games: [Game] {
        model.games.enumerated().sorted {
            let (a, b) = ($0.element.lastPlayed ?? .distantPast, $1.element.lastPlayed ?? .distantPast)
            return a != b ? a > b : $0.offset < $1.offset
        }.map(\.element)
    }

    func show(_ new: Section) {
        section = new
        if new == .install { folders = []; loadRows() }
    }

    func focus(_ id: UUID?) {
        focusedGame = id
        art.focus(id.flatMap(model.game))
    }

    private func handleLibrary(_ command: TVMode.Command) {
        let list = games
        let index = list.firstIndex { $0.id == focusedGame } ?? 0
        guard list.indices.contains(index) else { if command == .select { show(.install) }; return }
        switch command {
        case .select: play(list[index].id)
        case .stop:
            guard model.running.contains(list[index].id) else { return }
            model.stop(list[index].id)
            sounds.play(.back)
        default: if let next = TVMode.move(index, command, count: list.count, columns: Self.columns) { focus(list[next].id) }
        }
    }

    func play(_ id: UUID) {
        focus(id)
        if model.running.contains(id) { resume(id) } else { model.play(id) }
    }

    private func resume(_ id: UUID) {
        guard let g = model.game(id) else { return }
        Task {
            let apps = await AppModel.programsRunning(from: g).compactMap(NSRunningApplication.init(processIdentifier:))
            guard let app = apps.first(where: { $0.activationPolicy == .regular }) ?? apps.first else { return }
            NSApp.yieldActivation(to: app)
            app.activate()
        }
    }

    // MARK: Install

    private func loadRows(focusing: URL? = nil) {
        let folder = folders.last, steam = Platform.steamWorks && !games.contains { $0.name == "Steam" && !$0.exePath.isEmpty }
        focusedRow = 0
        rows = []
        Task {
            let found = await Task.detached { () -> [InstallRow] in
                if let folder { return TVMode.browse(folder, extensions: AppModel.acceptedExtensions).map { $0.isFolder ? .folder($0.url) : .program($0.url) } }
                return (steam ? [.steam] : []) + Self.places().map(InstallRow.folder)
            }.value
            guard folders.last == folder else { return }
            rows = found
            focusedRow = focusing.flatMap { f in found.firstIndex { $0 == .folder(f) } } ?? 0
        }
    }

    private nonisolated static func places() -> [URL] {
        let fm = FileManager.default
        let own = [FileManager.SearchPathDirectory.downloadsDirectory, .desktopDirectory].compactMap { fm.urls(for: $0, in: .userDomainMask).first }
        let drives = (fm.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []).filter { $0.path.hasPrefix("/Volumes/") }
        return (own + [UnpackDestination.shownFolder] + drives).filter { fm.isDirectory($0) }
    }

    private func handleInstall(_ command: TVMode.Command) {
        if command == .select { return choose(focusedRow) }
        if let next = TVMode.move(focusedRow, command, count: rows.count, columns: 1) { focusedRow = next }
    }

    func choose(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        focusedRow = index
        switch rows[index] {
        case .steam:
            model.installSteam()
            showFirst()
        case .folder(let url):
            folders.append(url)
            loadRows()
        case .program(let url):
            Task { if let id = await model.add(url).value, isOpen { focus(id) } }
            show(.library)
        }
    }

    private func showFirst() {
        show(.library)
        focus(model.games.first { $0.name == "Steam" }?.id ?? focusedGame)
    }

    // MARK: Menu and prompts

    private func handleMenu(_ command: TVMode.Command, _ row: Int) {
        switch command {
        case .back, .menu: menuFocus = nil
        case .up, .down: menuFocus = 1 - row
        case .left where row == 0: changeScale(-1)
        case .right where row == 0: changeScale(1)
        case .select: chooseMenu(row)
        default: break
        }
    }

    func chooseMenu(_ row: Int) {
        menuFocus = row
        if row == 0 { changeScale(1, wraps: true) } else { menuFocus = nil; close() }
    }

    private func changeScale(_ by: Int, wraps: Bool = false) {
        let i = TVMode.scales.firstIndex(of: UserDefaults.standard.integer(forKey: TVMode.scaleKey)) ?? 1
        let next = wraps ? (i + by) % TVMode.scales.count : min(max(i + by, 0), TVMode.scales.count - 1)
        UserDefaults.standard.set(TVMode.scales[next], forKey: TVMode.scaleKey)
    }

    private func handle(_ command: TVMode.Command, _ prompt: TVPrompt) {
        let at = focus(in: prompt)
        switch command {
        case .left, .up: promptFocus = (prompt.id, max(at - 1, 0))
        case .right, .down: promptFocus = (prompt.id, min(at + 1, prompt.choices.count - 1))
        case .select: answer(prompt, at)
        case .back: answer(prompt, prompt.choices.count - 1)
        default: break
        }
    }

    /// The choice in focus: the first one until it is moved, so a new question never inherits the last one's.
    func focus(in prompt: TVPrompt) -> Int {
        promptFocus.prompt == prompt.id ? min(promptFocus.choice, prompt.choices.count - 1) : 0
    }

    func answer(_ prompt: TVPrompt, _ index: Int) {
        promptFocus = ("", 0)
        prompt.dismiss()
        prompt.choices[index].run()
    }

    #if !FERRY_RELEASE
    func devShow(_ what: String) {
        open()
        if what == "tv-install" { show(.install) }
        if what == "tv-menu" { menuFocus = 0 }
        if what == "tv-prompt" { model.lowPowerPrompt = model.games.first?.id }
    }
    #endif
}

/// Full screen without a macOS full-screen space, so a game opens over it on the same screen. The keyboard works too.
final class TVWindow: NSWindow {
    var onCommand: ((TVMode.Command) -> Void)?
    var onKey: ((Bool) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func becomeKey() { super.becomeKey(); onKey?(true) }
    override func resignKey() { super.resignKey(); onKey?(false) }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.isDisjoint(with: [.command, .control, .option]), let command = Self.commands[event.keyCode] {
            if !event.isARepeat || [.up, .down, .left, .right].contains(command) { onCommand?(command) }
            return
        }
        super.sendEvent(event)
    }

    private static let commands: [UInt16: TVMode.Command] = [
        126: .up, 125: .down, 123: .left, 124: .right, 36: .select, 76: .select, 53: .back, 51: .stop, 49: .menu, 48: .nextTab,
    ]
}

/// Steam's artwork for the library's games. One game is looked up at a time: GameWiki keeps its answers in one file.
@MainActor
final class TVArtwork: ObservableObject {
    @Published private(set) var covers: [UUID: NSImage] = [:]
    @Published private(set) var hero: (game: UUID, image: NSImage)?
    private var appIDs: [UUID: String?] = [:]
    private var queue: [Game] = []
    private var worker: Task<Void, Never>?
    private var focused: UUID?

    func want(_ g: Game) {
        guard GameWiki.enabled, appIDs[g.id] == nil, !queue.contains(where: { $0.id == g.id }) else { return }
        queue.append(g)
        guard worker == nil else { return }
        worker = Task {
            while !queue.isEmpty {
                let g = queue.removeFirst()
                let exe = URL(fileURLWithPath: g.exePath)
                var id = await Task.detached { GameArtwork.validID(LinuxEngine.steamAppID(exePath: exe.path)) }.value
                if id == nil { id = GameArtwork.validID(await GameWiki.lookup(exe: exe)?.steamAppID) }
                appIDs[g.id] = .some(id)
                if focused == g.id { loadHero(g.id) }
                if let id, let file = await GameArtwork.cover.fetch(appID: id), let image = NSImage(contentsOf: file) { covers[g.id] = image }
            }
            worker = nil
        }
    }

    func focus(_ g: Game?) {
        focused = g?.id
        guard let g else { return }
        if appIDs[g.id] != nil { loadHero(g.id) } else {
            queue.removeAll { $0.id == g.id }
            want(g)
            if let i = queue.firstIndex(where: { $0.id == g.id }) { queue.insert(queue.remove(at: i), at: 0) }
        }
    }

    private func loadHero(_ game: UUID) {
        guard let id = appIDs[game] ?? nil, hero?.game != game else { return }
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)   // passing over a game doesn't load its picture
            guard focused == game, let file = await GameArtwork.hero.fetch(appID: id), focused == game, let image = NSImage(contentsOf: file) else { return }
            hero = (game, image)
        }
    }
}
