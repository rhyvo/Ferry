import Foundation

extension AppModel {
    static let templateSignature = GameSettings().registrySignature

    func templateURL(_ kind: RuntimeKind) -> URL {
        Paths.templates.appendingPathComponent("windows-\(kind.rawValue)", isDirectory: true)
    }

    private func templateReady(_ kind: RuntimeKind) -> Bool {
        fm.exists(templateURL(kind).appendingPathComponent("system.reg"))
    }

    func refreshSetupState() {
        refreshComponentStatus()
        let finished = UserDefaults.standard.bool(forKey: "setupComplete")
        setupComplete = finished && (!RuntimeKind.gptk.availableHere || templateReady(.gptk)) && templateReady(.staging)
        let current = "libs\(Self.librarySetVersion)"
        librariesOutdated = setupComplete && [RuntimeKind.gptk, .staging, .arm64, .mach9, .x64].contains { kind in
            guard templateReady(kind) else { return false }
            let marker = (try? String(contentsOf: templateURL(kind).appendingPathComponent(".ferry-template"), encoding: .utf8)) ?? ""
            return !marker.contains(current)
        }
    }

    func downloadEstimates() async -> [Component: Int] {
        var sizes: [Component: Int] = [:]
        for component in Component.allCases {
            guard let kind = component.runtime, runtimes.info[kind] == nil else { continue }
            if let found = try? await GitHub.latestAsset(repo: kind.repo, matching: kind.matches) {
                sizes[component] = found.asset.size
            }
        }
        if !runtimes.gstreamerInstalled, let package = await runtimes.gstreamerPackage() {
            sizes[.gstreamer] = await runtimes.remoteSize(package.url) ?? 0
        }
        return sizes
    }

    static func plannedBytes(measured: [Component: Int]) -> Int {
        Component.allCases.filter(Component.isOn).reduce(0) { $0 + (measured[$1] ?? $1.approxBytes) }
    }

    func runSetup() {
        guard !setupRunning else { return }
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
                        throw FerryError("Rosetta 2 didn't install. macOS asks for your password to install it; click Try Again and enter it.")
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
                        skipped.append("GStreamer (video cutscenes)")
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
                        skipped.append("7-Zip (faster unpacking)")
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
                        skipped.append("MetalSharp Wine (\(error.localizedDescription))")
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
                        skipped.append("Mach9 Wine (\(error.localizedDescription))")
                    }
                } else {
                    setupSteps[.mach9] = .off
                }

                current = .libraries
                setupSteps[.libraries] = .running
                skipped += await downloadWindowsLibraries()
                if Component.isOn(.dotNet48) {
                    do { try await installDotNetLoader(); try await installManagedDirectX() } catch { skipped.append(".NET loader and Managed DirectX") }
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
                            return ["the Mullion Windows environment"]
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
                            return ["the Mach9 Windows environment"]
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

                UserDefaults.standard.set(true, forKey: "setupComplete")
                refreshSetupState()
                let missing = Array(Set(skipped)).sorted()
                if !missing.isEmpty {
                    noticeMessage = "Setup finished, but these were skipped: \(missing.joined(separator: ", ")). Most games don't need them; use Settings ▸ System ▸ Run Setup Again later to add them."
                }
            } catch {
                setupSteps[current] = .failed
                setupError = error.localizedDescription
                if setupComplete { errorMessage = "Setup didn't finish: \(error.localizedDescription)" }
            }
        }
    }

    func report(_ text: String?, for kind: RuntimeKind) {
        buildStatus[kind] = text
        let labels: [RuntimeKind: String] = [.staging: "Wine Staging", .gptk: "D3DMetal", .arm64: "Mullion", .mach9: "Mach9",
                                             .x64: "D3DMetal 4"]
        let active = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64].compactMap { k in buildStatus[k].map { (labels[k] ?? k.title, $0) } }
        switch active.count {
        case 0: status = nil
        case 1: status = active[0].1
        default: status = active.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
        }
    }

    @discardableResult
    func buildTemplate(_ kind: RuntimeKind) async throws -> [String] {
        guard let wine = runtimes.wine(for: kind, arch: .x64) else {
            throw FerryError("\(kind.title) isn't installed.")
        }
        let destination = templateURL(kind)
        let kept = Self.checkableLibraries.filter { libraryInstalled($0, in: kind) }.map(\.rawValue)
        let building = Paths.templates.appendingPathComponent("windows-\(kind.rawValue).building", isDirectory: true)
        let log = Paths.logs.appendingPathComponent("setup-\(kind.rawValue).log")
        fm.removeIfPresent(building)
        _ = Shell.openLog(log, truncate: true).map { try? $0.close() }

        let env = baseEnvironment(prefix: building)
        let server = runtimes.wineserver(for: kind)
        let what = "setting up the \(templateLabel(kind)) Windows environment"
        func waitForWine() async throws {
            if let server { try await runLimited(server.path, ["-w"], env: env, log: log, kind: kind, limit: Self.wineWaitLimit, what: what) }
        }
        func giveUp(_ error: Error) -> Error {
            fm.removeIfPresent(building)
            report(nil, for: kind)
            return error
        }

        report("Creating the \(templateLabel(kind)) Windows environment…", for: kind)
        do {
            try await runLimited(wine.path, ["wineboot", "--init"], env: env, log: log, kind: kind, limit: Self.winebootLimit, what: what)
            try await waitForWine()
        } catch { throw giveUp(error) }
        guard fm.exists(building.appendingPathComponent("system.reg")) else {
            throw giveUp(FerryError("Wine couldn't create a Windows environment. Details are in \(log.path)."))
        }

        report("Applying default settings…", for: kind)
        await applyWindowsSettings(GameSettings(), wine: wine, env: env, prefix: building, log: log, kind: kind)

        let skipped = await installWindowsLibraries(wine: wine, env: env, prefix: building, kind: kind, log: log)
        report("Adding fonts…", for: kind)
        await installFonts(wine: wine, env: env, prefix: building, log: log)
        if kind == .staging, runtimes.info[.dxvk] != nil { installDXVK(into: building) }
        do { try await waitForWine() } catch { throw giveUp(error) }

        writeTemplateMarker(kind, in: building)
        try? kept.joined(separator: " ").write(to: building.appendingPathComponent(".ferry-keep"), atomically: true, encoding: .utf8)
        let gaps = LibraryGaps.parse(try? String(contentsOf: building.appendingPathComponent(LibraryGaps.fileName), encoding: .utf8))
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
            throw FerryError("Wine stopped responding while \(what), so Ferry stopped it after \(Int(limit / 60)) minutes. Details are in \(log.path).")
        }
        return status
    }

    func templateLabel(_ kind: RuntimeKind) -> String {
        switch kind {
        case .gptk: return "D3DMetal"
        case .arm64: return "Mullion"
        case .mach9: return "Mach9"
        case .x64: return "D3DMetal 4"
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
        report("Updating the \(templateLabel(kind)) Windows environment…", for: kind)
        let env = baseEnvironment(prefix: building)
        var updated: Int32 = -1
        let what = "updating the \(templateLabel(kind)) Windows environment"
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
        if kind == .staging, runtimes.info[.dxvk] != nil { installDXVK(into: building) }
        writeTemplateMarker(kind, in: building)
        try fm.swapIn(building, for: destination)
        await fillMissingLibraries(kind)
        report(nil, for: kind)
        return []
    }

    func updateDXVKInTemplate() {
        let staging = templateURL(.staging)
        if fm.exists(staging.appendingPathComponent("system.reg")) { installDXVK(into: staging) }
    }

    func updateEngine(_ kind: RuntimeKind) async throws {
        if let refusal = updateRefusal { throw FerryError(refusal) }
        guard !updating else { return }
        updating = true
        defer { updating = false; status = nil }
        try await runtimes.install(kind, tag: EngineReleases.installTarget(installed: runtimes.info[kind]?.version,
                                                                            updateAvailable: runtimes.updateAvailable(kind)))
        if kind == .dxvk { updateDXVKInTemplate() } else if runtimes.info[kind] != nil { try await refreshTemplate(kind, byUser: true) }
        refreshSetupState()
    }

    func goBack(_ kind: RuntimeKind, to tag: String) async throws {
        if let refusal = updateRefusal { throw FerryError(refusal) }
        guard !updating, !setupRunning, let installed = runtimes.info[kind]?.version else {
            throw FerryError("Ferry is already installing something. Try again when it's done.")
        }
        updating = true
        defer { updating = false; status = nil }
        let tags = try await runtimes.install(kind, tag: tag)
        runtimes.setSkipped(EngineReleases.skippedAfterGoingBack(runtimes.skipped(kind), tagsNewestFirst: tags,
                                                                 installed: installed, chosen: tag), for: kind)
        if kind == .dxvk { updateDXVKInTemplate() } else { try await refreshTemplate(kind, byUser: true) }
        refreshSetupState()
        noticeMessage = "\(kind.title) is back to \(tag). Games and apps pick it up the next time they start."
    }

    func removeEngine(_ kind: RuntimeKind) {
        runtimes.remove(kind)
        if kind != .dxvk {
            fm.removeIfPresent(templateURL(kind))
            fm.removeIfPresent(templateURL(kind).appendingPathExtension("old"))
        }
        refreshSetupState()
    }
}

#if !FERRY_RELEASE
import AppKit

extension AppModel {
    func devLaunchActions() {
        let env = ProcessInfo.processInfo.environment
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if let tab = env["FERRY_DEV_SETTINGS"] {
                UserDefaults.standard.set(tab, forKey: SettingsView.tabKey)
                if let appMenu = NSApp.mainMenu?.items.first?.submenu,
                   let i = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," }) {
                    appMenu.performActionForItem(at: i)
                }
            }
            if env["FERRY_DEV_SETUP"] == "1" && !setupComplete { runSetup() }
            guard let paths = env["FERRY_DEV_ADD"] else { return }
            while setupRunning || !setupComplete { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            for path in paths.split(separator: ":") {
                _ = await add(URL(fileURLWithPath: String(path))).value
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }
}
#endif
