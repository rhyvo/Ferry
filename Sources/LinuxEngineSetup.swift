import Foundation

struct LinuxEngineOffer: Identifiable {
    let gameID: UUID
    let gameName: String
    let play: Bool
    var id: UUID { gameID }
}

struct SteamLink {
    let appID: String
    let prefix: URL
    let wine: URL
    let folder: URL
}

extension AppModel {
    func linuxEnginePrefix(_ id: UUID) -> URL {
        bottleURL(id).appendingPathComponent(LinuxEngine.folderName, isDirectory: true)
    }

    func linuxEngineLogs(_ id: UUID) -> URL {
        logURL(id, "game").deletingLastPathComponent().appendingPathComponent(LinuxEngine.logsFolderName, isDirectory: true)
    }

    var linuxEngineCache: URL { Paths.root.appendingPathComponent("Linux Engine", isDirectory: true) }

    func linuxEngineWine() -> URL? {
        guard let bin = runtimes.binDir(.arm64) else { return nil }
        let wine = bin.appendingPathComponent("wine-linuxhost")
        let engine = bin.deletingLastPathComponent().appendingPathComponent("lib/linuxhost/bin/linuxhost")
        return fm.exists(wine) && fm.exists(engine) ? wine : nil
    }

    func activePrefix(_ g: Game) -> URL {
        usesLinuxEngine(g) ? linuxEnginePrefix(g.id) : prefixURL(g.id, runtimeKind(g))
    }

    func antiCheatReport(_ g: Game) -> AntiCheat.Report {
        let exe = URL(fileURLWithPath: g.exePath)
        let scan = antiCheatScans[g.exePath] ?? {
            let s = (found: AntiCheat.scan(exe: exe), steamID: LinuxEngine.steamAppID(exePath: g.exePath) ?? "")
            antiCheatScans[g.exePath] = s
            return s
        }()
        let list = AntiCheatList.cached()
        let names = [g.name, AntiCheat.searchRoot(exeFolder: exe.deletingLastPathComponent()).lastPathComponent]
        return AntiCheat.Report(found: scan.found, listed: AntiCheatList.match(list, steamID: scan.steamID.isEmpty ? nil : scan.steamID, names: names),
                                listChecked: !list.isEmpty)
    }

    func refreshAntiCheatList() async {
        guard AntiCheatList.isStale else { return }
        if await AntiCheatList.refreshIfStale() { antiCheatListVersion += 1 }
    }

    func hasEasyAntiCheat(_ g: Game) -> Bool { antiCheatReport(g).hasEasyAntiCheat }

    func shouldOfferLinuxEngine(_ g: Game) -> Bool {
        guard !g.settings.linuxEngine, g.framework != GDKGame.framework, linuxEngineWine() != nil else { return false }
        let r = antiCheatReport(g)
        return r.hasEasyAntiCheat && r.kernel == nil && r.worksOnLinux != false
    }

    func turnOnLinuxEngine(_ id: UUID) {
        guard var g = game(id) else { return }
        g.settings.engine = .mullion
        g.settings.linuxEngine = true
        update(g)
    }

    func prepareLinuxEngine(_ g: Game, forLaunch: Bool) async throws -> PreparedGame {
        if !forLaunch && running.contains(g.id) {
            throw FerryError("Quit \(g.name) first: on the Linux engine its Windows environment can only run one thing at a time.")
        }
        try await runtimes.ensure(.arm64)
        guard let wine = linuxEngineWine() else {
            throw FerryError("\(g.name) is set to Anti-cheat (Linux engine), which needs MetalSharp Wine 11.12 or later. Update Mullion in Settings ▸ Engines, or turn the setting off in \(g.name)'s settings.")
        }
        let prefix = linuxEnginePrefix(g.id)
        if fm.exists(prefix.appendingPathComponent("system.reg")) && !fm.exists(prefix.appendingPathComponent(LinuxEngine.marker))
            && !fm.exists(prefix.appendingPathComponent(LinuxEngine.ferryMarker)) {
            throw FerryError("\(g.name)'s Linux engine environment wasn't made by the Linux engine, so Ferry won't use it. Delete the folder \(prefix.path) and press Play again to make a new one.")
        }
        let steam = forLaunch ? try steamLink(for: g) : nil
        let setupLog = logURL(g.id, "setup")
        if !fm.exists(prefix.appendingPathComponent("system.reg")) {
            status = "Setting up the Linux engine for \(g.name) (first time only, a minute or two)…"
            try? fm.createDirectory(at: prefix, withIntermediateDirectories: true)
            try? Data().write(to: prefix.appendingPathComponent(LinuxEngine.ferryMarker))
            await Shell.run(wine.path, ["wineboot", "--init"], env: linuxEngineEnvironment(g, prefix: prefix, steam: nil, forLaunch: false), log: setupLog)
            guard fm.exists(prefix.appendingPathComponent("system.reg")) else {
                throw FerryError("The Linux engine couldn't create \(g.name)'s Windows environment. Open its settings and click Show Setup Log for details.")
            }
        }
        if let steam {
            status = "Connecting \(g.name) to Steam…"
            let source = steam.folder
            await Task.detached { Self.copySteam(from: source, into: prefix) }.value
        }
        return PreparedGame(game: g, engine: .mullion, kind: .arm64, wine: wine, prefix: prefix,
                            env: linuxEngineEnvironment(g, prefix: prefix, steam: steam, forLaunch: forLaunch), linuxEngine: true)
    }

    func steamLink(for g: Game) throws -> SteamLink? {
        let owner = environmentOwner(of: g)
        guard owner.id != g.id, owner.exePath.lowercased().hasSuffix("/steam.exe"),
              let appID = LinuxEngine.steamAppID(exePath: g.exePath) else { return nil }
        guard running.contains(owner.id) else {
            throw FerryError("\(g.name) is a Steam game, so on the Linux engine it connects to the Steam in Ferry, which isn't running. Start \(owner.name), sign in, then press Play again.")
        }
        let kind = runtimeKind(owner)
        guard let wine = runtimes.wine(for: kind, arch: .x64) else {
            throw FerryError("\(kind.title), which \(owner.name) runs on, is missing its wine program. Reinstall it in Settings ▸ Engines.")
        }
        return SteamLink(appID: appID, prefix: prefixURL(owner.id, kind), wine: wine,
                         folder: URL(fileURLWithPath: owner.exePath).deletingLastPathComponent())
    }

    func linuxEngineEnvironment(_ g: Game, prefix: URL, steam: SteamLink?, forLaunch: Bool) -> [String: String] {
        let s = g.settings
        var env = ProcessInfo.processInfo.environment
        if !s.metalSharpBackend.isEmpty { env["GRAPHICS_BACKEND"] = s.metalSharpBackend }
        if !s.windowsLanguage.isEmpty {
            env["LANG"] = s.windowsLanguage + ".UTF-8"
            env["LC_ALL"] = s.windowsLanguage + ".UTF-8"
        }
        for (key, value) in EnvText.pairs(s.extraEnv) where !LinuxEngine.reservedVariable(key) { env[key] = value }
        for key in env.keys where LinuxEngine.reservedVariable(key) { env[key] = nil }
        env["WINEPREFIX"] = prefix.path
        env["LINUXHOST_CACHE"] = linuxEngineCache.path
        env["LINUXHOST_LOG"] = forLaunch ? linuxEngineLogs(g.id).path : linuxEngineLogs(g.id).path + "-tools"
        env["METALSHARP_APP_NAME"] = LinuxEngine.appName(g.name)
        env["LINUXHOST_EAC"] = "1"
        if let steam {
            env["LINUXHOST_STEAM_APPID"] = steam.appID
            env["LINUXHOST_STEAM_PREFIX"] = steam.prefix.path
            env["LINUXHOST_STEAM_WINE"] = steam.wine.path
        }
        return env
    }

    nonisolated static func copySteam(from source: URL, into prefix: URL) {
        let fm = FileManager.default
        let dest = prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam", isDirectory: true)
        let marker = dest.appendingPathComponent(".ferry-steam")
        let client = (try? fm.attributesOfItem(atPath: source.appendingPathComponent("steamclient64.dll").path)) ?? [:]
        let stamp = "\(source.path)|\((client[.size] as? Int64) ?? 0)|\((client[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        if (try? String(contentsOf: marker, encoding: .utf8)) == stamp { return }
        try? fm.removeItem(at: dest)
        try? fm.createDirectory(at: dest, withIntermediateDirectories: true)
        for entry in (try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)) ?? []
        where entry.lastPathComponent.lowercased() != "steamapps" {
            try? fm.copyItem(at: entry, to: dest.appendingPathComponent(entry.lastPathComponent))
        }
        try? stamp.write(to: marker, atomically: true, encoding: .utf8)
    }

    func appendLinuxEngineLogs(_ id: UUID, prefix: URL, since: Date) {
        let folder = linuxEngineLogs(id)
        let recent: (URL) -> Bool = { url in
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return modified >= since.addingTimeInterval(-5)
        }
        var parts: [(title: String, url: URL)] = []
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in LinuxEngine.newestStart(names) where recent(folder.appendingPathComponent(name)) {
            let title = name.hasSuffix("-steambridge.log") ? "Steam bridge" : name.hasSuffix("-boot.log") ? "Linux engine setup" : "Linux engine session"
            parts.append((title, folder.appendingPathComponent(name)))
        }
        let eac = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        if let walk = fm.enumerator(at: eac, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for case let url as URL in walk where url.lastPathComponent == "anticheatlauncher.log"
                && url.path.contains("/AppData/Roaming/EasyAntiCheat/") && recent(url) {
                parts.append(("Easy Anti-Cheat", url))
            }
        }
        for dir in [folder, URL(fileURLWithPath: folder.path + "-tools")] {
            let all = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".log") }
            for name in all.sorted().dropLast(30) { try? fm.removeItem(at: dir.appendingPathComponent(name)) }
        }
        guard !parts.isEmpty, let out = try? FileHandle(forWritingTo: logURL(id, "game")) else { return }
        defer { try? out.close() }
        _ = try? out.seekToEnd()
        for part in parts {
            let text = LogFiles.tail(part.url, limit: 1_000_000).text
            out.write(Data("\n--- \(part.title) (\(part.url.lastPathComponent)) ---\n\(text)\n".utf8))
        }
    }

    func watchLinuxEngineWindow(_ id: UUID, env: [String: String]) {
        let needle = LinuxEngine.windowServerPath(appName: env["METALSHARP_APP_NAME"] ?? "Game")
        Task {
            var seen = false
            while linuxSessions.contains(id) {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                let (_, output) = await Shell.capture("/bin/ps", ["-axww", "-o", "command="])
                let up = output.split(whereSeparator: \.isNewline).contains { $0.contains(needle) }
                if up { seen = true } else if seen {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if linuxSessions.contains(id) { stop(id) }
                    return
                }
            }
        }
    }
}
