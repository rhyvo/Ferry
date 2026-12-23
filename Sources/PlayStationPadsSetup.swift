import Foundation
import GameController

extension PlayStationPads {
    static var connected: Bool {
        GCController.controllers().contains { $0.extendedGamepad is GCDualSenseGamepad || $0.extendedGamepad is GCDualShockGamepad }
    }
}

extension AppModel {
    /// Whether the game should see PlayStation controllers as themselves. Asks PCGamingWiki only for Automatic, and
    /// only with such a controller connected; a slow answer never holds up the game for more than a few seconds.
    func wantsNativePads(_ g: Game) async -> Bool {
        let remap = !PadMap.current.isEmpty || PadKeys.isOn
        var supports: Bool? = nil
        if g.settings.playStationPads.isEmpty && !remap && PlayStationPads.connected {
            let exe = URL(fileURLWithPath: g.exePath)
            supports = await withTaskGroup(of: Bool?.self) { group in
                group.addTask { await GameWiki.lookup(exe: exe)?.playStation }
                group.addTask { try? await Task.sleep(nanoseconds: 5_000_000_000); return nil }
                defer { group.cancelAll() }
                return await group.next() ?? nil
            }
        }
        return PlayStationPads.isNative(setting: g.settings.playStationPads, gameSupports: supports, usesXInputRemap: remap)
    }

    /// Sets how the game's Windows environment shows PlayStation controllers. It is one switch for the whole
    /// environment, which games can share, so it is compared with what the environment has at every start. Wine reads it
    /// only as the environment starts, so it is left alone while anything runs there, in the library or not.
    func applyPlayStationPads(_ p: PreparedGame) async {
        let native = await wantsNativePads(p.game)
        let file = p.prefix.appendingPathComponent("system.reg")
        let now = await Task.detached { (try? Data(contentsOf: file, options: .alwaysMapped)).map { PlayStationPads.isNative(systemReg: String(decoding: $0, as: UTF8.self)) } }.value
        guard let now, now != native, let server = runtimes.wineserver(for: p.kind) else { return }
        let id = p.game.id, log = logURL(id, "setup")
        let other = games.first { $0.id != id && (running.contains($0.id) || preparing.contains($0.id)) && prefixURL($0.id, runtimeKind($0)) == p.prefix }
        // wineserver -w returns once nothing runs in the environment: a few seconds after Ferry's own setup steps.
        let idle = other == nil ? await Shell.run(server.path, ["-w"], env: p.env, log: log, limit: 10, stop: {}) == 0 : false
        guard idle else {
            // Automatic says nothing: the game still plays, with the other kind of icons.
            if let other, !p.game.settings.playStationPads.isEmpty {
                noticeMessage = String(localized: "\(other.name) is running in the same Windows environment, so PlayStation controllers stay as they are until you quit it and start \(p.game.name) again.")
            }
            return
        }
        do {
            try await applyRegistryLimited(PlayStationPads.registryLines(native: native), name: "ferry-pads", wine: p.wine, env: p.env, prefix: p.prefix,
                                           log: log, kind: p.kind, what: String(localized: "applying \(p.game.name)'s Windows settings"))
        } catch { return }   // tried again at the next start
        _ = await Shell.run(server.path, ["-w"], env: p.env, log: log, limit: 10, stop: {})
    }
}
