import Foundation

extension AppModel {
    func startUpdateChecks() {
        announceNewFerryIfNeeded()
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
            errorMessage = String(localized: "Finish Ferry's setup first; it installs the newest versions of everything.")
            return
        }
        Task {
            let ferryReached = await checkFerryVersion()
            ferryUpdateHidden = false
            let enginesReached = await runtimes.checkForUpdates()
            let result = UpdateCheck.result(enginesInstalled: runtimes.info.count, enginesReached: enginesReached, ferryReached: ferryReached)
            let newFerry = ferryUpdate.map { Platform.isIntel
                ? String(localized: "Ferry \($0) is available. Download it from the banner at the top of Ferry's window (Ferry-\($0)-Intel.dmg, the Intel Mac version).")
                : String(localized: "Ferry \($0) is available. Download it from the banner at the top of Ferry's window.") }
            if result == .unreachable {
                errorMessage = String(localized: "Couldn't reach GitHub to check for updates. Check your internet connection and try again.")
            } else if result == .nothingInstalled {
                noticeMessage = sentences(newFerry ?? "", String(localized: "No engines are installed yet, so there's nothing to check. Install them with Settings ▸ Components ▸ Run Setup Again."))
            } else if runtimes.availableUpdates.isEmpty {
                let waiting = runtimes.waitsForFerry[.metalvulkan].map(MetalVulkan.waitsText) ?? ""
                defer { if !waiting.isEmpty { noticeMessage = sentences(noticeMessage ?? "", waiting) } }
                noticeMessage = newFerry ?? String(localized: "Everything is up to date.")
            } else {
                showUpdatePrompt = true
            }
        }
    }

    static var runningFerryVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    func announceNewFerryIfNeeded() {
        let key = "lastSeenFerryVersion", defaults = UserDefaults.standard
        let mine = Self.runningFerryVersion
        switch ReleaseNotes.ferryAnnouncement(seen: defaults.string(forKey: key), running: mine, setupDone: setupComplete) {
        case .nothing: return
        case .storeOnly: defaults.set(mine, forKey: key)
        case .announce:
            guard noticeMessage == nil else { return }
            defaults.set(mine, forKey: key)
            noticeMessage = String(localized: "Ferry \(mine) is installed. Your games and settings are kept.")
            noticeLink = ReleaseNotes.ferryURL(version: mine).map { NoticeLink(title: String(localized: "See What's New"), url: $0) }
        }
    }

    var updateItems: [ReleaseNotes.Item] {
        ReleaseNotes.items(kinds: runtimes.availableUpdates, installed: runtimes.info.mapValues(\.version), latest: runtimes.latest)
    }

    static let releasesPage = URL(string: "https://github.com/rhyvo/Ferry/releases/latest")!

    static func updateHowTo(_ version: String) -> String {
        Platform.isIntel
            ? String(localized: "Download Ferry-\(version)-Intel.dmg (the Intel Mac version, not the other .dmg) and drag it into Applications; your games and settings are kept.")
            : String(localized: "Download it and drag it into Applications; your games and settings are kept.")
    }

    @discardableResult
    func checkFerryVersion() async -> Bool {
        guard let (tag, _) = try? await GitHub.latestAssets(repo: "rhyvo/Ferry"), !tag.isEmpty else { return false }
        lastFerryCheck = Date()
        let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        ferryUpdate = Self.isNewer(latest, than: mine) ? latest : nil
        return true
    }

    static func isNewer(_ a: String, than b: String) -> Bool { KnowledgeManifest.isNewer(a, than: b) }

    var updateSummary: String {
        (updateItems.map { "\($0.title): \($0.change)" } + ["", updateNote]).joined(separator: "\n")
    }

    var updateNote: String {
        var lines: [String] = []
        if runtimes.availableUpdates.contains(.gptk), runtimes.info[.gptk]?.d3dmetalImported != nil {
            lines.append(String(localized: "Updating Game Porting Toolkit replaces the D3DMetal you imported; import it again afterwards if you still need it."))
        }
        lines.append(String(localized: "Your games, apps, settings and saves are kept."))
        return lines.joined(separator: "\n\n")
    }

    func finishInterruptedRebuilds() {
        guard setupComplete, !updating, !setupRunning, updateRefusal == nil else { return }
        let stale = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64, .ferry].filter { kind in
            guard let installed = runtimes.info[kind]?.version,
                  fm.exists(templateURL(kind).appendingPathComponent("system.reg")) else { return false }
            let marker = (try? String(contentsOf: templateURL(kind).appendingPathComponent(".ferry-template"), encoding: .utf8)) ?? ""
            return marker.split(separator: " ").first.map(String.init) != installed
                && RefreshAttempts.mayRetry(UserDefaults.standard.string(forKey: Self.refreshKey(kind)), version: installed)
        }
        let unfilled = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64, .ferry].filter { runtimes.info[$0] != nil && !stale.contains($0) && needsFilling($0) }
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
        String(localized: "Ferry couldn't bring the \(templateLabel(kind)) Windows environment up to \(kind.title) \(runtimes.info[kind]?.version ?? ""), and won't keep trying by itself. Games still start with the environment they have. To try again, click Reinstall or Update next to \(kind.title) in Settings ▸ Engines.")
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
        if let refusal = EngineUpdateGate.sunshineRefusal(updates: kinds, sunshineOpen: Sunshine.running() != nil) {
            errorMessage = refusal
            return
        }
        let items = updateItems
        let free = DiskUsage.free(at: Paths.root)
        if !spaceChecked, let free, let needed = DiskSpace.updateShortfall(free: free, engines: kinds) {
            lowDiskPrompt = .update(needed: needed, free: free)
            return
        }
        updating = true
        Task {
            defer { updating = false; status = nil }
            do {
                let order = [RuntimeKind.staging, .gptk, .arm64, .mach9, .x64, .ferry, .dxvk, .metalvr, .metalvulkan]
                for kind in kinds.sorted(by: { (order.firstIndex(of: $0) ?? 9) < (order.firstIndex(of: $1) ?? 9) }) {
                    try await runtimes.install(kind)
                    if kind == .dxvk { updateDXVKInTemplate() }
                    else if kind.hasEnvironment, runtimes.info[kind] != nil { try await refreshTemplate(kind, byUser: true) }
                }
                refreshSetupState()
                if items.count == 1, let item = items.first {
                    noticeMessage = String(localized: "Updated \(item.title): \(item.change). Games and apps pick up the new version the next time they start.")
                    noticeLink = item.url.map { NoticeLink(title: String(localized: "What's New"), url: $0) }
                } else {
                    finishedUpdate = items
                }
            } catch {
                errorMessage = String(localized: "The update didn't finish: \(error.localizedDescription)")
            }
        }
    }
}
