import Foundation

extension AppModel {
    func startUpdateChecks() {
        Task {
            var opening = true
            while true {
                await checkForUpdatesIfDue(opening: opening)
                opening = false
                try? await Task.sleep(nanoseconds: 3_600 * 1_000_000_000)
            }
        }
    }

    private func checkForUpdatesIfDue(opening: Bool) async {
        guard setupComplete, !setupRunning, !updating else { return }
        let defaults = UserDefaults.standard
        let daily = defaults.object(forKey: "autoUpdateCheck") as? Bool ?? true
        let onOpen = opening && (defaults.object(forKey: "checkOnLaunch") as? Bool ?? true)
        let dayAgo = Date().addingTimeInterval(-24 * 3600)
        if onOpen || (daily && (lastFerryCheck ?? .distantPast) < dayAgo) { await checkFerryVersion() }
        if onOpen || (daily && (runtimes.lastUpdateCheck ?? .distantPast) < dayAgo) { await runtimes.checkForUpdates() }
        if (onOpen || daily) && UserDefaults.standard.bool(forKey: AISettingsView.mcpEnabledKey)
            && (lastKnowledgeCheck ?? .distantPast) < dayAgo { await checkKnowledgePack() }
        promptIfNew()
    }

    var lastFerryCheck: Date? {
        get { UserDefaults.standard.object(forKey: "lastFerryCheck") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastFerryCheck") }
    }

    private func promptIfNew() {
        let pending = runtimes.availableUpdates
        guard !pending.isEmpty else { return }
        let key = Set(pending.map { "\($0.rawValue)=\(runtimes.latest[$0] ?? "")" })
        guard !key.isSubset(of: promptedForUpdates) else { return }
        promptedForUpdates.formUnion(key)
        showUpdatePrompt = true
    }

    func checkForUpdatesNow() {
        guard setupComplete else {
            errorMessage = "Finish Ferry's setup first; it installs the newest versions of everything."
            return
        }
        Task {
            await checkFerryVersion()
            ferryUpdateHidden = false
            guard await runtimes.checkForUpdates() else {
                errorMessage = "Couldn't reach GitHub to check for updates. Check your internet connection and try again."
                return
            }
            if runtimes.availableUpdates.isEmpty {
                noticeMessage = ferryUpdate.map { "Ferry \($0) is available. Download it from the banner at the top of Ferry's window\(Platform.isIntel ? " (Ferry-\($0)-Intel.dmg, the Intel Mac version)" : "")." }
                    ?? "Everything is up to date."
            } else {
                showUpdatePrompt = true
            }
        }
    }

    static let releasesPage = URL(string: "https://github.com/rhyvo/Ferry/releases/latest")!

    static func updateHowTo(_ version: String) -> String {
        Platform.isIntel
            ? "Download Ferry-\(version)-Intel.dmg (the Intel Mac version, not the other .dmg) and drag it into Applications; your games and settings are kept."
            : "Download it and drag it into Applications; your games and settings are kept."
    }

    func checkFerryVersion() async {
        guard let (tag, _) = try? await GitHub.latestAssets(repo: "rhyvo/Ferry"), !tag.isEmpty else { return }
        lastFerryCheck = Date()
        let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        ferryUpdate = Self.isNewer(latest, than: mine) ? latest : nil
    }

    static func isNewer(_ a: String, than b: String) -> Bool { KnowledgeManifest.isNewer(a, than: b) }

    var updateSummary: String {
        var lines = runtimes.availableUpdates.map { kind in
            "\(kind.title): \(runtimes.info[kind]?.version ?? "?") → \(runtimes.latest[kind] ?? "?")"
        }
        if runtimes.availableUpdates.contains(.gptk), runtimes.info[.gptk]?.d3dmetalImported != nil {
            lines.append("\nUpdating Game Porting Toolkit replaces the D3DMetal you imported; import it again afterwards if you still need it.")
        }
        lines.append("\nYour games, apps, settings and saves are kept.")
        return lines.joined(separator: "\n")
    }

    func finishInterruptedRebuilds() {
        guard setupComplete, !updating, !setupRunning, updateRefusal == nil else { return }
        let stale = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64].filter { kind in
            guard let installed = runtimes.info[kind]?.version,
                  fm.exists(templateURL(kind).appendingPathComponent("system.reg")) else { return false }
            let marker = (try? String(contentsOf: templateURL(kind).appendingPathComponent(".ferry-template"), encoding: .utf8)) ?? ""
            return marker.split(separator: " ").first.map(String.init) != installed
                && RefreshAttempts.mayRetry(UserDefaults.standard.string(forKey: Self.refreshKey(kind)), version: installed)
        }
        let unfilled = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64].filter { runtimes.info[$0] != nil && !stale.contains($0) && needsFilling($0) }
        guard !stale.isEmpty || !unfilled.isEmpty else { return }
        updating = true
        Task {
            defer { updating = false; status = nil }
            for kind in stale {
                do { try await refreshTemplate(kind, byUser: false) } catch {
                    if errorMessage == nil, refreshGaveUp(kind) { errorMessage = error.localizedDescription }
                }
            }
            for kind in unfilled { await fillMissingLibraries(kind) }
            refreshSetupState()
            refreshComponentStatus()
        }
    }

    static func refreshKey(_ kind: RuntimeKind) -> String { "templateRefresh.\(kind.rawValue)" }

    func refreshGaveUp(_ kind: RuntimeKind) -> Bool {
        RefreshAttempts.isLastTry(UserDefaults.standard.string(forKey: Self.refreshKey(kind)), version: runtimes.info[kind]?.version ?? "?")
    }

    @discardableResult
    func refreshTemplate(_ kind: RuntimeKind, byUser: Bool) async throws -> [String] {
        let key = Self.refreshKey(kind), version = runtimes.info[kind]?.version ?? "?"
        let defaults = UserDefaults.standard
        guard byUser || RefreshAttempts.mayRetry(defaults.string(forKey: key), version: version) else {
            throw FerryError(refreshHelp(kind))
        }
        defaults.set(RefreshAttempts.started(defaults.string(forKey: key), version: version, byUser: byUser), forKey: key)
        do {
            let missed = try await updateTemplate(kind)
            defaults.removeObject(forKey: key)
            return missed
        } catch {
            guard refreshGaveUp(kind) else { throw error }
            throw FerryError("\(error.localizedDescription)\n\n\(refreshHelp(kind))")
        }
    }

    func refreshHelp(_ kind: RuntimeKind) -> String {
        "Ferry couldn't bring the \(templateLabel(kind)) Windows environment up to \(kind.title) \(runtimes.info[kind]?.version ?? ""), and won't keep trying by itself. Games still start with the environment they have. To try again, click Reinstall or Update next to \(kind.title) in Settings ▸ Engines."
    }

    var updateRefusal: String? {
        EngineUpdateGate.refusal(running: !running.isEmpty, preparing: !preparing.isEmpty || gettingReady > 0)
    }

    func installUpdates(spaceChecked: Bool = false) {
        guard !updating, !setupRunning else { return }
        if let refusal = updateRefusal {
            errorMessage = refusal
            return
        }
        let kinds = runtimes.availableUpdates
        guard !kinds.isEmpty else { return }
        let free = DiskUsage.free(at: Paths.root)
        if !spaceChecked, let free, let needed = DiskSpace.updateShortfall(free: free, engines: kinds) {
            lowDiskPrompt = .update(needed: needed, free: free)
            return
        }
        updating = true
        Task {
            defer { updating = false; status = nil }
            do {
                let order = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64, .dxvk]
                for kind in kinds.sorted(by: { (order.firstIndex(of: $0) ?? 9) < (order.firstIndex(of: $1) ?? 9) }) {
                    try await runtimes.install(kind)
                    if kind == .dxvk { updateDXVKInTemplate() }
                    else if runtimes.info[kind] != nil { try await refreshTemplate(kind, byUser: true) }
                }
                refreshSetupState()
                noticeMessage = "Updated \(kinds.map(\.title).joined(separator: ", ")). Games and apps pick up the new version the next time they start."
            } catch {
                errorMessage = "The update didn't finish: \(error.localizedDescription)"
            }
        }
    }
}
