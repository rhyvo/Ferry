import Foundation

enum MullionDLSS {
    static let marker = "# Written by Ferry for DLSS via MetalFX; Ferry removes it when that setting is off."
    static let madeFolder = "# Ferry made this folder."
    static let files: Set<String> = ["nvngx_dlss.dll", "nvngx_dlssd.dll", "sl.interposer.dll"]
    static let searchDepth = 8, searchBudget = 200_000
    static let foreignNote = "Ferry: DLSS via MetalFX: left .metalsharp/launch.env in the game's folder alone"
    static let unwritableNote = "Ferry: DLSS via MetalFX: couldn't write .metalsharp/launch.env in the game's folder"

    enum Outcome: Equatable {
        case none
        case written(route: String)
        case foreign
        case unwritable(String)
    }

    static func searchRoot(exe: URL) -> URL {
        let parts = exe.deletingLastPathComponent().standardizedFileURL.pathComponents
        if let i = parts.firstIndex(where: { $0.lowercased() == "steamapps" }), i + 2 < parts.count, parts[i + 1].lowercased() == "common" {
            return URL(fileURLWithPath: NSString.path(withComponents: Array(parts[...(i + 2)])), isDirectory: true)
        }
        if parts.count > 4, parts[parts.count - 2].lowercased() == "binaries", parts[parts.count - 1].lowercased() == "win64" {
            return URL(fileURLWithPath: NSString.path(withComponents: Array(parts.dropLast(3))), isDirectory: true)
        }
        return exe.deletingLastPathComponent()
    }

    static func shipsDLSS(exe: URL) -> Bool {
        guard let walk = FileManager.default.enumerator(at: searchRoot(exe: exe), includingPropertiesForKeys: [.isDirectoryKey],
                                                       options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return false }
        var budget = searchBudget
        while budget > 0, let u = walk.nextObject() as? URL {
            budget -= 1
            if files.contains(u.lastPathComponent.lowercased()) { return true }
            if walk.level > searchDepth, (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { walk.skipDescendants() }
        }
        return false
    }

    static func route(graphicsBackend: String?) -> String? {
        let b = (graphicsBackend ?? "").lowercased()
        if b.isEmpty { return "dxmt" }
        return ["dxmt", "mullion", "vkd3d", "dxvk"].contains(b) ? b : nil
    }

    static func wantedRoute(settings: GameSettings, engine: EngineID, linuxEngine: Bool, exe: URL, graphicsBackend: String?) -> String? {
        guard engine == .mullion, !linuxEngine, settings.mullionDLSS, let r = route(graphicsBackend: graphicsBackend), shipsDLSS(exe: exe) else { return nil }
        return r
    }

    static func apply(folder: URL, route: String?) -> Outcome {
        let fm = FileManager.default
        let dir = folder.appendingPathComponent(".metalsharp", isDirectory: true)
        let file = dir.appendingPathComponent("launch.env")
        let creating = !fm.fileExists(atPath: dir.path)
        var made = creating
        if fm.fileExists(atPath: file.path) {
            let existing = try? String(contentsOf: file, encoding: .utf8)
            let lines = existing?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) ?? []
            guard lines.first == marker else { return route == nil ? .none : .foreign }
            made = lines.dropFirst().first == madeFolder
            guard let route else {
                try? fm.removeItem(at: file)
                if made {
                    try? fm.removeItem(at: dir.appendingPathComponent("dlss"))
                    if (try? fm.contentsOfDirectory(atPath: dir.path))?.isEmpty == true { try? fm.removeItem(at: dir) }
                }
                return .none
            }
            if existing == contents(route, madeFolder: made) { return .written(route: route) }
        }
        guard let route else { return .none }
        do {
            if creating { try fm.createDirectory(at: dir, withIntermediateDirectories: false) }
            try contents(route, madeFolder: made).write(to: file, atomically: true, encoding: .utf8)
            return .written(route: route)
        } catch {
            if creating, (try? fm.contentsOfDirectory(atPath: dir.path))?.isEmpty == true { try? fm.removeItem(at: dir) }
            return .unwritable(error.localizedDescription)
        }
    }

    static func contents(_ route: String, madeFolder: Bool) -> String {
        ([marker] + (madeFolder ? [Self.madeFolder] : []) + ["GRAPHICS_BACKEND=\(route)"]).joined(separator: "\n") + "\n"
    }

    static func logLine(_ o: Outcome) -> String? {
        switch o {
        case .none: return nil
        case .written(let route):
            return "Ferry: DLSS via MetalFX: the game comes with DLSS, so .metalsharp/launch.env next to its program asks MetalSharp Wine to set it up (GRAPHICS_BACKEND=\(route))."
        case .foreign:
            return foreignNote + ": Ferry didn't write it (MetalSharp's own app may have), so that file decides this game's renderer and DLSS."
        case .unwritable(let why):
            return unwritableNote + " (\(why)), so it started without DLSS set up."
        }
    }
}
