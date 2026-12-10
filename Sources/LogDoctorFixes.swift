import Foundation

extension AppModel {
    func logFindings(_ g: Game) -> [LogFinding] {
        let current = resolvedEngine(g)
        let order = fallbackOrder(for: g)
        let next = order.firstIndex(of: current).flatMap { $0 + 1 < order.count ? order[$0 + 1] : nil }
            ?? order.first(where: { $0 != current })
        var found = LogDoctor.diagnose(LogDoctor.read(logURL(g.id, "game")), next: g.sharedWith == nil && !usesLinuxEngine(g) ? next : nil,
                                       engineHasFastSync: engineHasFastSync(g))
            .filter { !($0.fix == .webView2 && g.settings.webView2) && !($0.fix == .fastSyncOff && !g.settings.fastSync)
                && !($0.fix == .useDX9 && (g.settings.useDX9 || !g.graphics.hasDX9Fallback))
                && !($0.fix == .reportMultiplyAdd && (g.settings.reportMultiplyAdd || current != .mach9 || g.settings.mach9Direct3D == "wined3d"))
                && !($0.fix == .reportAllDX9Features && (g.settings.reportAllDX9Features || !g.settings.reportMultiplyAdd || current != .mach9
                     || g.settings.mach9Direct3D == "wined3d")) }
            .filter { f in !usesLinuxEngine(g) || ![.webView2, .fastSyncOff, .useDX9, .reportMultiplyAdd, .reportAllDX9Features].contains(f.fix) && { if case .library = f.fix { return false }; return true }() }
            .map { f in
                f.fix == .linuxEngine && (linuxEngineWine() == nil || g.framework == GDKGame.framework)
                    ? LogFinding(id: f.id, title: f.title, detail: f.detail, fix: .none, evidence: f.evidence) : f
            }
        if !found.contains(where: { $0.id == "diskFull" }) {
            if let mark = setupLogMark[g.id], let line = DiskSpace.fullDiskLine(in: Self.tail(of: logURL(g.id, "setup"), from: mark)) {
                found.insert(LogDoctor.diskFull(line), at: 0)
            } else if DiskSpace.level(free: freeBytes) == .full, let free = freeBytes {
                found.append(LogDoctor.diskFull(String(localized: "\(DiskSpace.text(free)) free on this Mac now")))
            }
        } else if let i = found.firstIndex(where: { $0.id == "diskFull" }) {
            found.insert(found.remove(at: i), at: 0)
        }
        return found
    }

    static func tail(of url: URL, from offset: UInt64) -> String {
        guard let h = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? h.close() }
        try? h.seek(toOffset: offset)
        return String(decoding: (try? h.read(upToCount: 1_000_000)) ?? Data(), as: UTF8.self)
    }

    func apply(_ fix: LogFinding.Fix, to id: UUID) {
        switch fix {
        case .library(let c):
            UserDefaults.standard.set(true, forKey: c.defaultsKey)
            reinstallLibraries(id)
        case .engine(let engine):
            guard var g = game(id) else { return }
            g.settings.engine = engine
            update(g)
        case .webView2:
            guard webView2Installed, var g = game(id) else { return }
            g.settings.webView2 = true
            update(g)
        case .fastSyncOff:
            guard var g = game(id) else { return }
            g.settings.fastSync = false
            update(g)
        case .useDX9:
            guard var g = game(id) else { return }
            g.settings.useDX9 = true
            update(g)
        case .reportMultiplyAdd:
            guard var g = game(id) else { return }
            g.settings.reportMultiplyAdd = true
            update(g)
        case .reportAllDX9Features:
            guard var g = game(id) else { return }
            g.settings.reportMultiplyAdd = true
            g.settings.reportAllDX9Features = true
            update(g)
        case .linuxEngine:
            turnOnLinuxEngine(id)
        case .freeSpace:
            showStorage = true
        case .none:
            break
        }
    }
}
