import Foundation
import Darwin

extension AppModel {
    private var metalVRConfigDir: URL { Paths.root.appendingPathComponent("MetalVR", isDirectory: true) }

    private static func metalVRServerUp() -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(MetalVR.port).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
        }
    }

    private var metalVRPidFile: URL { metalVRConfigDir.appendingPathComponent("metalvrd.pid") }
    private func metalVRMarker(_ prefix: URL) -> URL { prefix.appendingPathComponent(".ferry-metalvr") }

    private func metalVRActive(_ g: Game, engine: EngineID) -> Bool {
        !MetalVR.environment(settings: g.settings, engine: engine, installed: runtimes.info[.metalvr] != nil).isEmpty
    }

    func prepareMetalVR(_ p: PreparedGame) async throws {
        let s = p.game.settings
        guard !p.linuxEngine, metalVRActive(p.game, engine: p.engine),
              let root = runtimes.metalVRRoot(), let server = runtimes.binDir(.metalvr)?.appendingPathComponent("metalvrd") else {
            await cleanUpMetalVR(p)
            return
        }
        let log = logURL(p.game.id, "setup")
        let manifest = root.appendingPathComponent(MetalVR.runtimeManifest)
        let registry = (try? Data(contentsOf: p.prefix.appendingPathComponent("system.reg"))).map { String(decoding: $0, as: UTF8.self) } ?? ""
        var done = Set((try? String(contentsOf: metalVRMarker(p.prefix), encoding: .utf8))?.split(separator: " ").map(String.init) ?? [])
        if !MetalVR.isRegistered(registry: registry, runtimeJSON: manifest) {
            await applyRegistry(MetalVR.registryLines(runtimeJSON: manifest) + [""], name: "ferry-metalvr", wine: p.wine, env: p.env, prefix: p.prefix, log: log)
        }
        done.insert("runtime")
        if await registerMetalVRSteamDriver(p, root: root, log: log) { done.insert("steamvr") }
        try? done.sorted().joined(separator: " ").write(to: metalVRMarker(p.prefix), atomically: true, encoding: .utf8)
        let args = try MetalVR.serverArguments(headset: MetalVR.Headset(rawValue: s.vrHeadset) ?? .alvr, name: s.vrHeadsetName,
                                               configDir: metalVRConfigDir.path)
        guard vrShare.acquire(p.game.id.hashValue) else { return }
        if vrServer == nil { await stopLeftoverMetalVRServer() }
        if Self.metalVRServerUp() { return }
        try? fm.createDirectory(at: metalVRConfigDir, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = server
        process.arguments = args
        let serverLog = Shell.openLog(Paths.logs.appendingPathComponent("metalvr-server.log"), truncate: true)
        process.standardOutput = serverLog ?? FileHandle.nullDevice
        process.standardError = serverLog ?? FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch {
            try? serverLog?.close()
            _ = vrShare.release(p.game.id.hashValue)
            throw FerryError(String(localized: "MetalVR's server couldn't start: \(error.localizedDescription)"))
        }
        try? serverLog?.close()
        vrServer = process
        try? MetalVR.pidRecord(pid: process.processIdentifier, executable: server.path).write(to: metalVRPidFile, atomically: true, encoding: .utf8)
        for _ in 0..<30 where !Self.metalVRServerUp() && process.isRunning { try? await Task.sleep(nanoseconds: 500_000_000) }
        guard Self.metalVRServerUp() else {
            stopMetalVRServer()
            _ = vrShare.release(p.game.id.hashValue)
            throw FerryError(String(localized: "MetalVR's server didn't start. Its log is in Ferry's Logs folder (metalvr-server.log); it says what's wrong with the headset's name or connection."))
        }
    }

    private func stopLeftoverMetalVRServer() async {
        defer { try? fm.removeItem(at: metalVRPidFile) }
        guard let text = try? String(contentsOf: metalVRPidFile, encoding: .utf8), let rec = MetalVR.parsePidRecord(text) else { return }
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(rec.pid, &buffer, UInt32(buffer.count)) > 0, String(cString: buffer) == rec.executable else { return }
        kill(rec.pid, SIGINT)
        for _ in 0..<10 where kill(rec.pid, 0) == 0 { try? await Task.sleep(nanoseconds: 500_000_000) }
        if kill(rec.pid, 0) == 0 { kill(rec.pid, SIGTERM) }
    }

    private func registerMetalVRSteamDriver(_ p: PreparedGame, root: URL, log: URL) async -> Bool {
        guard let vrpath = steamVRPaths(in: p.prefix) else { return false }
        let driver = MetalVR.windowsPath(root.appendingPathComponent(MetalVR.steamVRDriver))
        if let old = try? Data(contentsOf: vrpath), let new = MetalVR.registeringDriver(in: old, driver: driver) {
            let backup = vrpath.appendingPathExtension("metalvr-orig")
            if !fm.exists(backup) { try? old.write(to: backup) }
            try? new.write(to: vrpath)
        }
        let settings = p.prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam/config/steamvr.vrsettings")
        if let old = try? Data(contentsOf: settings), let new = MetalVR.adjustingSteamVRSettings(old) { try? new.write(to: settings) }
        await applyRegistry(MetalVR.steamVRRegistryLines + [""], name: "ferry-metalvr-steamvr", wine: p.wine, env: p.env, prefix: p.prefix, log: log)
        return true
    }

    private func steamVRPaths(in prefix: URL) -> URL? {
        let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        return fm.firstItem(under: users, where: {
            $0.lastPathComponent == "openvrpaths.vrpath" && $0.pathComponents.count - users.pathComponents.count <= 5
        })
    }

    private func cleanUpMetalVR(_ p: PreparedGame) async {
        guard let text = try? String(contentsOf: metalVRMarker(p.prefix), encoding: .utf8) else { return }
        let owner = p.game.sharedWith ?? p.game.id
        let engineKind = runtimeKind(p.game)
        let stillOn = games.contains { g in
            (g.sharedWith ?? g.id) == owner && g.id != p.game.id && runtimeKind(g) == engineKind && metalVRActive(g, engine: resolvedEngine(g))
        }
        guard !stillOn else { return }
        let done = Set(text.split(separator: " ").map(String.init))
        let log = logURL(p.game.id, "setup")
        if done.contains("runtime") {
            await applyRegistry(MetalVR.runtimeOffRegistryLines + [""], name: "ferry-metalvr-off", wine: p.wine, env: p.env, prefix: p.prefix, log: log)
        }
        if done.contains("steamvr") {
            if let vrpath = steamVRPaths(in: p.prefix), let old = try? Data(contentsOf: vrpath), let new = MetalVR.removingDriver(in: old) { try? new.write(to: vrpath) }
            await applyRegistry(MetalVR.steamVROffRegistryLines + [""], name: "ferry-metalvr-steamvr-off", wine: p.wine, env: p.env, prefix: p.prefix, log: log)
        }
        try? fm.removeItem(at: metalVRMarker(p.prefix))
    }

    func metalVRGameEnded(_ id: UUID) {
        if vrShare.release(id.hashValue) {
            addMetalVRServerLines(toLogOf: id)
            stopMetalVRServer()
        }
    }

    private func addMetalVRServerLines(toLogOf id: UUID) {
        guard let text = try? String(contentsOf: Paths.logs.appendingPathComponent("metalvr-server.log"), encoding: .utf8),
              let handle = try? FileHandle(forWritingTo: logURL(id, "game")) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        let tail = text.split(whereSeparator: \.isNewline).suffix(40).joined(separator: "\n")
        try? handle.write(contentsOf: Data(("\nMetalVR server:\n" + tail + "\n").utf8))
    }

    func stopMetalVRForQuit() {
        if let process = vrServer, process.isRunning { process.interrupt() }
        vrServer = nil
        try? fm.removeItem(at: metalVRPidFile)
    }

    private func stopMetalVRServer() {
        guard let process = vrServer else { return }
        vrServer = nil
        if process.isRunning { process.interrupt() }
        try? fm.removeItem(at: metalVRPidFile)
        Task {
            for _ in 0..<10 where process.isRunning { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            if process.isRunning { process.terminate() }
        }
    }
}
