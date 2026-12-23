import Foundation
import SwiftUI

extension AppModel {
    static let templateSignature = GameSettings().registrySignature

    func templateURL(_ kind: RuntimeKind) -> URL {
        Paths.templates.appendingPathComponent(kind.environmentFolder, isDirectory: true)
    }

    private func templateReady(_ kind: RuntimeKind) -> Bool {
        fm.exists(templateURL(kind).appendingPathComponent("system.reg"))
    }

    func refreshSetupState() {
        refreshComponentStatus()
        let finished = UserDefaults.standard.bool(forKey: "setupComplete")
        setupComplete = finished && (!RuntimeKind.gptk.availableHere || templateReady(.gptk)) && templateReady(.staging)
        let current = "libs\(Self.librarySetVersion)"
        librariesOutdated = setupComplete && [RuntimeKind.gptk, .staging, .arm64, .mach9, .x64, .ferry].contains { kind in
            guard templateReady(kind) else { return false }
            let marker = (try? String(contentsOf: templateURL(kind).appendingPathComponent(".ferry-template"), encoding: .utf8)) ?? ""
            return !marker.contains(current)
        }
    }

    func downloadEstimates() async -> [Component: Int] {
        var sizes: [Component: Int] = [:]
        for component in Component.allCases {
            if isDownloaded(component) { sizes[component] = 0; continue }
            guard let kind = component.runtime else { continue }
            if let found = try? await GitHub.latestAsset(repo: kind.repo, matching: kind.matches) {
                sizes[component] = found.asset.size
            }
        }
        if !runtimes.gstreamerInstalled, let package = await runtimes.gstreamerPackage() {
            sizes[.gstreamer] = await runtimes.remoteSize(package.url)
        }
        return sizes
    }

    static func plannedBytes(measured: [Component: Int]) -> Int? {
        SetupSpace.download(Component.allCases.filter(Component.isOn), measured: measured)
    }

    func setupPeak() -> Int64 {
        let ticked = Component.allCases.filter(Component.isOn)
        return SetupSpace.setupPeak(adding: ticked.filter { !isDownloaded($0) },
                                    environments: ticked.compactMap(\.runtime).filter(\.hasEnvironment), libraries: ticked)
    }

    func peak(of c: Component) -> Int64 {
        SetupSpace.componentPeak(c, missingFrom: environments(for: c).filter { !libraryInstalled(c, in: $0) }.count, cached: isCached(c))
    }

    private func isDownloaded(_ c: Component) -> Bool {
        if let kind = c.runtime { return runtimes.info[kind] != nil }
        if SetupSpace.size(c).inEach == 0 { return computeComponentStatus(c).installed }
        return isCached(c)
    }

    private func isCached(_ c: Component) -> Bool {
        let files = Self.windowsLibraries.filter { $0.component == c }.map(\.file)
        return !files.isEmpty && files.allSatisfy { runtimes.isCached($0) || ($0 == Self.dotNet40File && cachedDotNetLoader() != nil) }
    }

    func hasRoom(for peak: Int64) -> Bool {
        guard let free = DiskUsage.free(at: Paths.root), let needed = SetupSpace.shortfall(free: free, peak: peak) else { return true }
        let alert = NSAlert()
        alert.messageText = String(localized: "Not enough space to install")
        alert.informativeText = SetupSpace.message(needed: needed, free: free)
        alert.addButton(withTitle: String(localized: "Free Up Space…"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Install Anyway"))
        let asking = NSApp.keyWindow
        #if !FERRY_RELEASE
        devPressFreeUpSpace(alert)
        #endif
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            openStorage(from: asking)
            return false
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func openStorage(from window: NSWindow?) {
        if !setupComplete {
            NSWorkspace.shared.open(Self.macStorageSettings)
        } else if let window, AppDelegate.isSettings(window) {
            UserDefaults.standard.set("storage", forKey: SettingsView.tabKey)
        } else if troubleshootGame != nil {
            troubleshootGame = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showStorage = true }
        } else {
            showStorage = true
        }
    }

    func runSetup(spaceChecked: Bool = false) {
        guard !installBusy else { return }
        guard spaceChecked || hasRoom(for: setupPeak()), !installBusy else { return }
        setupRunning = true
        setupError = nil
        for step in SetupStep.allCases { setupSteps[step] = step.availableHere ? .pending : .off }

        Task {
            defer { setupRunning = false; status = nil; buildStatus = [:] }
            var current = SetupStep.rosetta
            do {
                if SetupStep.rosetta.availableHere {
                    current = .rosetta
                    setupSteps[.rosetta] = .running
                    await runtimes.checkRosetta()
                    if !runtimes.rosetta { await runtimes.installRosetta() }
                    guard runtimes.rosetta else {
                        throw FerryError(String(localized: "Rosetta 2 didn't install. macOS asks for your password to install it; click Try Again and enter it."))
                    }
                    setupSteps[.rosetta] = .done
                }
                var skipped: [String] = []

                current = .gstreamer
                if Component.isOn(.gstreamer) {
                    setupSteps[.gstreamer] = .running
                    do {
                        try await runtimes.installGStreamer()
                        setupSteps[.gstreamer] = .done
                    } catch {
                        setupSteps[.gstreamer] = .skipped
                        skipped.append(String(localized: "GStreamer (video cutscenes)"))
                    }
                } else {
                    setupSteps[.gstreamer] = .off
                }

                current = .sevenZip
                if Component.isOn(.sevenZip) {
                    setupSteps[.sevenZip] = .running
                    do {
                        try await runtimes.installSevenZip()
                        setupSteps[.sevenZip] = .done
                    } catch {
                        setupSteps[.sevenZip] = .skipped
                        skipped.append(String(localized: "7-Zip (faster unpacking)"))
                    }
                } else {
                    setupSteps[.sevenZip] = .off
                }

                for (step, kind) in [(SetupStep.gptk, RuntimeKind.gptk), (.staging, .staging)] where step.availableHere {
                    current = step
                    setupSteps[step] = .running
                    try await runtimes.ensure(kind)
                    setupSteps[step] = .done
                }
                current = .dxvk
                if Component.isOn(.dxvk) {
                    setupSteps[.dxvk] = .running
                    try await runtimes.ensure(.dxvk)
                    setupSteps[.dxvk] = .done
                } else {
                    setupSteps[.dxvk] = .off
                }

                current = .arm64
                if Component.isOn(.metalSharp) {
                    setupSteps[.arm64] = .running
                    do {
                        try await runtimes.ensure(.arm64)
                        setupSteps[.arm64] = .done
                    } catch {
                        setupSteps[.arm64] = .skipped
                        skipped.append(String(localized: "MetalSharp Wine (\(error.localizedDescription))"))
                    }
                } else {
                    setupSteps[.arm64] = .off
                }

                current = .mach9
                if Component.isOn(.mach9) {
                    setupSteps[.mach9] = .running
                    do {
                        try await runtimes.ensure(.mach9)
                        setupSteps[.mach9] = .done
                    } catch {
                        setupSteps[.mach9] = .skipped
                        skipped.append(String(localized: "Mach9 Wine (\(error.localizedDescription))"))
                    }
                } else {
                    setupSteps[.mach9] = .off
                }

                current = .libraries
                setupSteps[.libraries] = .running
                skipped += await downloadWindowsLibraries()
                if Component.isOn(.dotNet48) {
                    do { try await installDotNetLoader(); try await installManagedDirectX() } catch { skipped.append(String(localized: ".NET loader and Managed DirectX")) }
                }
                setupSteps[.libraries] = .done

                var mullionJob: Task<[String], Never>? = nil
                if runtimes.info[.arm64] != nil && Component.isOn(.metalSharp) {
                    setupSteps[.arm64Template] = .running
                    mullionJob = Task {
                        do {
                            let missed = try await self.buildTemplate(.arm64)
                            self.setupSteps[.arm64Template] = .done
                            return missed
                        } catch {
                            self.setupSteps[.arm64Template] = .skipped
                            return [String(localized: "the Mullion Windows environment")]
                        }
                    }
                } else {
                    setupSteps[.arm64Template] = Component.isOn(.metalSharp) ? .skipped : .off
                }
                var mach9Job: Task<[String], Never>? = nil
                if runtimes.info[.mach9] != nil && Component.isOn(.mach9) {
                    setupSteps[.mach9Template] = .running
                    mach9Job = Task {
                        do {
                            let missed = try await self.buildTemplate(.mach9)
                            self.setupSteps[.mach9Template] = .done
                            return missed
                        } catch {
                            self.setupSteps[.mach9Template] = .skipped
                            return [String(localized: "the Mach9 Windows environment")]
                        }
                    }
                } else {
                    setupSteps[.mach9Template] = Component.isOn(.mach9) ? .skipped : .off
                }

                var buildError: Error? = nil
                do {
                    for (step, kind) in [(SetupStep.stagingTemplate, RuntimeKind.staging), (.gptkTemplate, .gptk)] where step.availableHere {
                        current = step
                        setupSteps[step] = .running
                        skipped += try await buildTemplate(kind)
                        setupSteps[step] = .done
                    }
                } catch {
                    buildError = error
                }
                if let mullionJob { skipped += await mullionJob.value }
                if let mach9Job { skipped += await mach9Job.value }
                if let buildError { throw buildError }

                if Component.isOn(.webView2) {
                    do { try await installWebView2() } catch { skipped.append("WebView2") }
                }

                if Component.isOn(.metalVR) {
                    do { try await runtimes.ensure(.metalvr) } catch { skipped.append("MetalVR") }
                }
                if Component.isOn(.sunshine) {
                    do { try await runtimes.ensure(.sunshine); sunshineInstalled() } catch { skipped.append("Sunshine") }
                }
                if Component.isOn(.metalVulkan) {
                    do { try await runtimes.ensure(.metalvulkan) } catch { skipped.append("MetalVulkan") }
                }

                UserDefaults.standard.set(true, forKey: "setupComplete")
                refreshSetupState()
                let missing = Array(Set(skipped)).sorted()
                if !missing.isEmpty {
                    noticeMessage = String(localized: "Setup finished, but these were skipped: \(ListFormatter.localizedString(byJoining: missing)). Most games don't need them; use Settings ▸ System ▸ Run Setup Again later to add them.")
                }
            } catch {
                setupSteps[current] = .failed
                setupError = error.localizedDescription
                if setupComplete { errorMessage = String(localized: "Setup didn't finish: \(error.localizedDescription)") }
            }
        }
    }

    func report(_ text: String?, for kind: RuntimeKind) {
        buildStatus[kind] = text
        let labels: [RuntimeKind: String] = [.staging: "Wine Staging", .gptk: "D3DMetal", .arm64: "Mullion", .mach9: "Mach9",
                                             .x64: "D3DMetal 4", .ferry: "Ferry's Wine Engine"]
        let active = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64, .ferry].compactMap { k in buildStatus[k].map { (labels[k] ?? k.title, $0) } }
        switch active.count {
        case 0: status = nil
        case 1: status = active[0].1
        default: status = active.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
        }
    }

    @discardableResult
    func buildTemplate(_ kind: RuntimeKind) async throws -> [String] {
        guard let wine = runtimes.wine(for: kind, arch: .x64) else {
            throw FerryError(String(localized: "\(kind.title) isn't installed."))
        }
        let destination = templateURL(kind)
        let kept = Self.checkableLibraries.filter { libraryInstalled($0, in: kind) }.map(\.rawValue)
        let building = Paths.templates.appendingPathComponent("windows-\(kind.rawValue).building", isDirectory: true)
        let log = Paths.logs.appendingPathComponent("setup-\(kind.rawValue).log")
        fm.removeIfPresent(building)
        _ = Shell.openLog(log, truncate: true).map { try? $0.close() }

        let env = baseEnvironment(prefix: building)
        let server = runtimes.wineserver(for: kind)
        let what = String(localized: "setting up the \(templateLabel(kind)) Windows environment")
        func waitForWine() async throws {
            if let server { try await runLimited(server.path, ["-w"], env: env, log: log, kind: kind, limit: Self.wineWaitLimit, what: what) }
        }
        func giveUp(_ error: Error) -> Error {
            fm.removeIfPresent(building)
            report(nil, for: kind)
            return error
        }

        report(String(localized: "Creating the \(templateLabel(kind)) Windows environment…"), for: kind)
        do {
            try await runLimited(wine.path, ["wineboot", "--init"], env: env, log: log, kind: kind, limit: Self.winebootLimit, what: what)
            try await waitForWine()
        } catch { throw giveUp(error) }
        guard fm.exists(building.appendingPathComponent("system.reg")) else {
            throw giveUp(FerryError(String(localized: "Wine couldn't create a Windows environment. Details are in \(log.path).")))
        }

        report(String(localized: "Applying default settings…"), for: kind)
        do {
            try await applyWindowsSettings(GameSettings(), wine: wine, env: env, prefix: building, log: log, kind: kind, what: what)
        } catch { throw giveUp(error) }

        let skipped = await installWindowsLibraries(wine: wine, env: env, prefix: building, kind: kind, log: log)
        report(String(localized: "Adding fonts…"), for: kind)
        await installFonts(wine: wine, env: env, prefix: building, log: log)
        if kind == .staging || kind == .ferry, runtimes.info[.dxvk] != nil { installDXVK(into: building) }
        do { try await waitForWine() } catch { throw giveUp(error) }

        writeTemplateMarker(kind, in: building)
        try? kept.joined(separator: " ").write(to: building.appendingPathComponent(".ferry-keep"), atomically: true, encoding: .utf8)
        let gaps = libraryGaps(in: building)
        if !gaps.isEmpty {
            try? LibraryGaps.markTried(gaps, retried: nil, version: runtimes.info[kind]?.version ?? "?")
                .write(to: building.appendingPathComponent(LibraryGaps.retriedFileName), atomically: true, encoding: .utf8)
        }
        try fm.swapIn(building, for: destination)
        await fillMissingLibraries(kind)
        report(nil, for: kind)
        return skipped
    }

    static let winebootLimit: TimeInterval = 10 * 60
    static let wineWaitLimit: TimeInterval = 2 * 60
    nonisolated static let wineKillLimit: TimeInterval = 30

    @discardableResult
    func runLimited(_ path: String, _ args: [String], env: [String: String], log: URL, kind: RuntimeKind,
                    limit: TimeInterval, what: String) async throws -> Int32 {
        let server = runtimes.wineserver(for: kind)?.path
        let status = await Shell.run(path, args, env: env, log: log, limit: limit, stop: {
            if let server { _ = await Shell.run(server, ["-k"], env: env, log: log, limit: Self.wineKillLimit, stop: {}) }
        })
        guard let status else {
            throw FerryError(String(localized: "Wine stopped responding while \(what), so Ferry stopped it after \(Int(limit / 60)) minutes. Details are in \(log.path)."))
        }
        return status
    }

    func templateLabel(_ kind: RuntimeKind) -> String {
        switch kind {
        case .gptk: return "D3DMetal"
        case .arm64: return "Mullion"
        case .mach9: return "Mach9"
        case .x64: return "D3DMetal 4"
        case .ferry: return "Ferry's Wine Engine"
        default: return "Wine Staging"
        }
    }

    private func writeTemplateMarker(_ kind: RuntimeKind, in prefix: URL) {
        try? "\(runtimes.info[kind]?.version ?? "?") \(runtimes.info[kind]?.asset ?? "") libs\(Self.librarySetVersion)"
            .write(to: prefix.appendingPathComponent(".ferry-template"), atomically: true, encoding: .utf8)
    }

    @discardableResult
    func updateTemplate(_ kind: RuntimeKind) async throws -> [String] {
        let destination = templateURL(kind)
        let marker = try? String(contentsOf: destination.appendingPathComponent(".ferry-template"), encoding: .utf8)
        guard fm.exists(destination.appendingPathComponent("system.reg")),
              TemplateUpdate.decide(marker: marker, newAsset: runtimes.info[kind]?.asset, librarySet: Self.librarySetVersion) == .refresh,
              let wine = runtimes.wine(for: kind, arch: .x64) else { return try await buildTemplate(kind) }
        let building = Paths.templates.appendingPathComponent("windows-\(kind.rawValue).building", isDirectory: true)
        let log = Paths.logs.appendingPathComponent("setup-\(kind.rawValue).log")
        fm.removeIfPresent(building)
        _ = Shell.openLog(log, truncate: true).map { try? $0.close() }
        report(String(localized: "Updating the \(templateLabel(kind)) Windows environment…"), for: kind)
        let env = baseEnvironment(prefix: building)
        var updated: Int32 = -1
        let what = String(localized: "updating the \(templateLabel(kind)) Windows environment")
        do {
            if await Shell.run("/bin/cp", ["-cR", destination.path, building.path], log: log) == 0 {
                updated = try await runLimited(wine.path, ["wineboot", "--update"], env: env, log: log, kind: kind,
                                               limit: Self.winebootLimit, what: what)
                if let server = runtimes.wineserver(for: kind) {
                    try await runLimited(server.path, ["-w"], env: env, log: log, kind: kind, limit: Self.wineWaitLimit, what: what)
                }
            }
        } catch {
            fm.removeIfPresent(building)
            report(nil, for: kind)
            throw error
        }
        guard updated == 0, fm.exists(building.appendingPathComponent("system.reg")) else {
            fm.removeIfPresent(building)
            report(nil, for: kind)
            return try await buildTemplate(kind)
        }
        if kind == .staging || kind == .ferry, runtimes.info[.dxvk] != nil { installDXVK(into: building) }
        writeTemplateMarker(kind, in: building)
        try fm.swapIn(building, for: destination)
        await fillMissingLibraries(kind)
        report(nil, for: kind)
        return []
    }

    func updateDXVKInTemplate() {
        for kind in [RuntimeKind.staging, .ferry] {
            let template = templateURL(kind)
            if fm.exists(template.appendingPathComponent("system.reg")) { installDXVK(into: template) }
        }
    }

    func updateEngine(_ kind: RuntimeKind) async throws {
        if let refusal = updateRefusal { throw FerryError(refusal) }
        guard !updating else { return }
        updating = true
        defer { updating = false; status = nil }
        try await runtimes.install(kind, tag: EngineReleases.installTarget(installed: runtimes.info[kind]?.version,
                                                                            updateAvailable: runtimes.updateAvailable(kind)))
        if kind == .dxvk { updateDXVKInTemplate() } else if kind.hasEnvironment, runtimes.info[kind] != nil { try await refreshTemplate(kind, byUser: true) }
        refreshSetupState()
    }

    func goBack(_ kind: RuntimeKind, to tag: String) async throws {
        if let refusal = updateRefusal { throw FerryError(refusal) }
        guard !updating, !setupRunning, let installed = runtimes.info[kind]?.version else {
            throw FerryError(String(localized: "Ferry is already installing something. Try again when it's done."))
        }
        updating = true
        defer { updating = false; status = nil }
        let tags = try await runtimes.install(kind, tag: tag)
        runtimes.setSkipped(EngineReleases.skippedAfterGoingBack(runtimes.skipped(kind), tagsNewestFirst: tags,
                                                                 installed: installed, chosen: tag), for: kind)
        if kind == .dxvk { updateDXVKInTemplate() } else if kind.hasEnvironment { try await refreshTemplate(kind, byUser: true) }
        refreshSetupState()
        noticeMessage = String(localized: "\(kind.title) is back to \(tag). Games and apps pick it up the next time they start.")
    }

    func removeEngine(_ kind: RuntimeKind) {
        if kind == .sunshine, Sunshine.running() != nil {
            errorMessage = String(localized: "Quit Sunshine first: Settings ▸ Streaming ▸ Quit Sunshine. Then remove it.")
            return
        }
        runtimes.remove(kind)
        if kind == .sunshine { syncSunshineApps() }
        if kind == .metalvulkan { removeMetalVulkanCopies() }
        if kind.hasEnvironment {
            fm.removeIfPresent(templateURL(kind))
            fm.removeIfPresent(templateURL(kind).appendingPathExtension("old"))
        }
        refreshSetupState()
    }
}

struct SetupSpaceLine: View {
    @EnvironmentObject var model: AppModel
    let measured: [Component: Int]?
    let ticks: Int
    @State private var peak: Int64? = nil
    @State private var free: Int64? = nil

    private struct Reading: Equatable {
        let ticks: Int
        let free: Int64?
    }

    var body: some View {
        VStack(spacing: 10) {
            if let free, let peak, let short = SetupSpace.shortfall(free: free, peak: peak) {
                Text(SetupSpace.message(needed: short, free: free))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let measured, let peak {
                Group {
                    if let download = AppModel.plannedBytes(measured: measured) {
                        Text("About \(DiskSpace.text(Int64(download))) to download, \(SetupSpace.text(peak)) on disk")
                    } else {
                        Text("About \(SetupSpace.text(peak)) on disk")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .task(id: Reading(ticks: ticks, free: model.freeBytes)) {
            peak = model.setupPeak()
            free = DiskUsage.free(at: Paths.root)
        }
    }
}

#if !FERRY_RELEASE
import AppKit

extension AppModel {
    func devLaunchActions() {
        let env = ProcessInfo.processInfo.environment
        if let perf = env["FERRY_DEV_PERF"] {
            UserDefaults.standard.set("performance", forKey: "taskManagerTab")
            UserDefaults.standard.set(perf == "cores" ? "cpu" : perf == "network" ? "net" : perf, forKey: "performanceSelection")
            UserDefaults.standard.set(perf == "cores", forKey: "performanceEachCore")
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if let tab = env["FERRY_DEV_SETTINGS"] {
                UserDefaults.standard.set(tab, forKey: SettingsView.tabKey)
                if let appMenu = NSApp.mainMenu?.items.first?.submenu,
                   let i = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," }) {
                    appMenu.performActionForItem(at: i)
                }
                let size = (env["FERRY_DEV_WINDOW"] ?? "").split(separator: "x").compactMap { Double($0) }
                if size.count == 2 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    for window in NSApp.windows where window.isVisible && window.identifier?.rawValue.contains("Settings") == true {
                        window.setContentSize(NSSize(width: size[0], height: size[1]))
                    }
                }
            }
            if env["FERRY_DEV_TROUBLESHOOT"] != nil, let first = games.first { troubleshootGame = first.id }
            if let open = env["FERRY_DEV_OPEN"] { await devOpenWindow(open, analyze: env["FERRY_DEV_ANALYZE"]) }
            if let shown = env["FERRY_DEV_RUNNING"], shown == "1" || shown.hasSuffix("s"), let first = games.first {
                running.insert(first.id)
                startedAt[first.id] = Date().addingTimeInterval(shown == "1" ? -12 * 60 : -(Double(shown.dropLast()) ?? 0))
            }
            if env["FERRY_DEV_GAME_SETTINGS"] != nil, let first = games.first { settingsGame = first.id }
            if env["FERRY_DEV_SETUP"] == "1" && !setupComplete { runSetup(spaceChecked: true) }
            if let show = env["FERRY_DEV_SHOW"] { devShow(show) }
            if let install = env["FERRY_DEV_INSTALL"] {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if install == "setup" { runSetup() } else if let c = Component(rawValue: install) { installComponentNow(c) }
            }
            guard let paths = env["FERRY_DEV_ADD"] else { return }
            while setupRunning || !setupComplete { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            for path in paths.split(separator: ":") {
                _ = await add(URL(fileURLWithPath: String(path))).value
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }
}

extension AppModel {
    fileprivate func devPressFreeUpSpace(_ alert: NSAlert) {
        guard let after = ProcessInfo.processInfo.environment["FERRY_DEV_FREE_UP"].flatMap(Double.init) else { return }
        RunLoop.main.add(Timer(timeInterval: after, repeats: false) { _ in
            MainActor.assumeIsolated { alert.buttons[0].performClick(nil) }
        }, forMode: .common)
    }

    private func devOpenWindow(_ value: String, analyze: String?) async {
        let parts = value.split(separator: "@").map(String.init)
        let id = parts[0]
        if id == "logs", let first = games.first { showLog(first.id, "game") }
        if id == "analyzer", let analyze { AnalyzerModel.shared.analyze(URL(fileURLWithPath: analyze)) }
        let size = (parts.count > 1 ? parts[1] : "").split(separator: "x").compactMap { Double($0) }
        guard size.count == 2 else { return }
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        for window in NSApp.windows where window.isVisible && window.identifier?.rawValue.hasPrefix(id) == true {
            window.setContentSize(NSSize(width: size[0], height: size[1]))
        }
    }
}

extension AppModel {
    fileprivate func devShow(_ what: String) {
        switch what {
        case "setup":
            let states: [StepState] = [.done, .done, .done, .running, .failed, .skipped, .off]
            for (i, step) in SetupStep.allCases.filter(\.availableHere).enumerated() {
                setupSteps[step] = i < states.count ? states[i] : .pending
            }
        case "mods", "mods-more", "modConfirm":
            if let first = games.first { modsGame = first.id }
        case "updates": showUpdatePrompt = true
        case "updated":
            showUpdatePrompt = false
            finishedUpdate = updateItems
        case "banners":
            showUpdatePrompt = false
            ferryUpdate = "1.6.1"
            librariesOutdated = true
            freeBytes = 2_000_000_000
        case "busy":
            installingComponent = .physX
            librariesOutdated = true
        case "assistant": devAssistant()
        case "prompt": devPrompt()
        case "tv", "tv-install", "tv-menu", "tv-prompt": TVModeController.shared.devShow(what)
        default: break
        }
    }

    private func devAssistant() {
        guard let first = games.first else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { openAssistant(for: first.id) }
        guard let session = assistantSession else { return }
        let fix = FixStep(id: "usedx9", title: "Use DirectX 9 instead of DirectX 11",
                          detail: "Some games start on a black screen with DirectX 11 but run with DirectX 9.",
                          action: .settings([]), button: FixStep.turnOn, inEffect: false)
        session.items = [
            .person(id: UUID(), text: "It starts on a black screen."),
            .assistant(id: UUID(), text: "Its log shows the DirectX 11 renderer failing to start. Switching it to DirectX 9 usually helps."),
            .card(id: UUID(), AssistantCard(kind: .fix(fix), game: first.id, title: fix.title, reason: "", detail: fix.detail, state: .ready)),
            .activity(id: UUID(), text: "Changed a setting"),
            .card(id: UUID(), AssistantCard(kind: .changes([UUID()]), game: first.id, title: "Turned on Windowed mode",
                                            reason: "Fullscreen at a size the display doesn't offer can leave the screen black.", state: .done)),
            .card(id: UUID(), AssistantCard(kind: .changes([UUID()]), game: first.id, title: "Set the frame rate limit to 60",
                                            reason: "Keeps the game from running faster than the display.", state: .failed("The game is running; stop it first."))),
        ]
    }

    private func devPrompt() {
        guard let first = games.first,
              let main = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" || $0.identifier?.rawValue.hasPrefix("main-") == true })
        else { return }
        let prompt = AssistantPrompts.prompt(chat: UUID(), kind: .editConfig, always: .saveFile, game: (first.id, first.name),
                                             detail: "save these changes to Settings.ini:\n- Fullscreen=1\n+ Fullscreen=0\n- Width=3840\n+ Width=1920\n- Height=2160\n+ Height=1080")
        let host = NSHostingController(rootView: AssistantPromptView(prompt: prompt) { _ in })
        host.sizingOptions = [.preferredContentSize]
        let panel = NSPanel(contentViewController: host)
        panel.styleMask = [.titled]
        panel.title = "Ferry"
        main.beginSheet(panel)
    }
}

extension ModSearch {
    static func devResults() -> [ModResult]? {
        guard ["mods", "mods-more", "modConfirm"].contains(ProcessInfo.processInfo.environment["FERRY_DEV_SHOW"] ?? "") else { return nil }
        let long = "Download the widescreen fix and extract it into the installation folder. Open the .ini file it adds and set "
            + "the width and height to your display's resolution. Set the field of view to 90 for a 16:9 display, or 110 for "
            + "21:9. If the menus stretch, turn on the HUD fix in the same file. Start the game once to make it write its own "
            + "settings, then quit and start it again so the fix takes effect."
        return [
            ModResult(id: "dev-wide", title: "Widescreen fix", detail: long, source: .pcgamingwiki,
                      link: .directFile(URL(string: "https://example.com/widescreen-fix.zip")!), steps: 4),
            ModResult(id: "dev-fps", title: "Frame rate unlock", detail: "Set the frame rate cap to your display's refresh rate.",
                      source: .pcgamingwiki, link: nil),
            ModResult(id: "dev-repo", title: "community-patch", detail: long, source: .github,
                      link: .githubRepo(owner: "example", repo: "community-patch")),
        ]
    }
}

private struct DevModConfirm: ViewModifier {
    @Binding var pending: PendingMod?
    let game: Game?

    func body(content: Content) -> some View {
        content.onAppear {
            guard ProcessInfo.processInfo.environment["FERRY_DEV_SHOW"] == "modConfirm", let game else { return }
            let root = URL(fileURLWithPath: game.exePath).deletingLastPathComponent()
            let staging = FileManager.default.temporaryDirectory.appendingPathComponent("ferry-dev-mod")
            let copies = ["d3d9.dll", "widescreen.ini", "data/hud.pak"].map {
                ModCopy(from: staging.appendingPathComponent($0), to: root.appendingPathComponent($0))
            }
            let plan = ModPlan(recipe: .dropIn, copies: copies, overrides: ["d3d9=n,b"], programExe: nil)
            let result = ModResult(id: "dev-repo", title: "community-patch", detail: "", source: .github,
                                   link: .githubRepo(owner: "example", repo: "community-patch"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                pending = PendingMod(prep: .ready(plan: plan, staging: staging, name: "community-patch", source: "github.com/example/community-patch",
                                                  reviewed: false), result: result, ownFile: nil)
            }
        }
    }
}

private struct DevXbox: ViewModifier {
    @Binding var shown: Bool

    func body(content: Content) -> some View {
        content.onAppear {
            guard ProcessInfo.processInfo.environment["FERRY_DEV_SHOW"] == "xbox" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { shown = true }
        }
    }
}

extension View {
    func devModConfirm(pending: Binding<PendingMod?>, game: Game?) -> some View { modifier(DevModConfirm(pending: pending, game: game)) }

    func devXbox(_ shown: Binding<Bool>) -> some View { modifier(DevXbox(shown: shown)) }
}

private struct DevOpenWindow: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            guard let id = ProcessInfo.processInfo.environment["FERRY_DEV_OPEN"]?.split(separator: "@").first.map(String.init),
                  ["analyzer", "taskManager", "controller"].contains(id) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { openWindow(id: id) }
        }
    }
}

private struct DevTroubleshoot: ViewModifier {
    @Binding var symptom: Symptom?

    func body(content: Content) -> some View {
        content.onAppear {
            if let raw = ProcessInfo.processInfo.environment["FERRY_DEV_TROUBLESHOOT"], let s = Symptom(rawValue: raw) { symptom = s }
        }
    }
}

extension View {
    func devOpenWindow() -> some View { modifier(DevOpenWindow()) }

    func devTroubleshoot(symptom: Binding<Symptom?>) -> some View { modifier(DevTroubleshoot(symptom: symptom)).devScrollAnchor() }

    func devScrollAnchor() -> some View {
        let value = ProcessInfo.processInfo.environment["FERRY_DEV_SCROLL"]
        return defaultScrollAnchor(value == "bottom" ? .bottom : value.flatMap(Double.init).map { UnitPoint(x: 0.5, y: $0) })
    }
}

private struct DevGameSheet: ViewModifier {
    @Binding var tab: GameSettingsView.SettingsTab
    @Binding var showAdvanced: Bool

    func body(content: Content) -> some View {
        content.onAppear {
            let env = ProcessInfo.processInfo.environment
            guard let page = env["FERRY_DEV_GAME_SETTINGS"].flatMap(GameSettingsView.SettingsTab.init(rawValue:)) else { return }
            tab = page
            showAdvanced = true
            let size = (env["FERRY_DEV_SHEET"] ?? "").split(separator: "x").compactMap { Double($0) }
            guard size.count == 2 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                for window in NSApp.windows where window.sheetParent != nil {
                    window.setContentSize(NSSize(width: size[0], height: size[1]))
                }
            }
        }
    }
}

extension View {
    func devGameSheet(tab: Binding<GameSettingsView.SettingsTab>, showAdvanced: Binding<Bool>) -> some View {
        modifier(DevGameSheet(tab: tab, showAdvanced: showAdvanced))
    }
}
#endif
