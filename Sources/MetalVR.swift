import Foundation

enum MetalVR {
    static let repo = "metalsharp/MetalVR"
    static let runtimeManifest = "lib/metalvr/x86_64-windows/metalvr_openxr.json"
    static let steamVRDriver = "lib/metalvr/steamvr/metalvr"
    static let port = 37913

    enum Headset: String, CaseIterable {
        case alvr, rift, lighthouse, psvr2

        var label: String {
            switch self {
            case .alvr: return english("Meta Quest or another ALVR headset")
            case .rift: return english("Oculus Rift")
            case .lighthouse: return english("Vive, Vive Pro or Valve Index")
            case .psvr2: return english("PlayStation VR2")
            }
        }
    }

    static func environment(settings: GameSettings, engine: EngineID, installed: Bool) -> [String: String] {
        guard settings.vrMetalVR, engine == .mullion, installed, !Platform.isIntel else { return [:] }
        return ["MULLION_METALVR": "1", "METALVR_LOG": "1"]
    }

    static func windowsPath(_ file: URL) -> String { "Z:" + file.path.replacingOccurrences(of: "/", with: "\\") }

    private static func regEscaped(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    static func registryLines(runtimeJSON: URL) -> [String] {
        ["[HKEY_LOCAL_MACHINE\\Software\\Khronos\\OpenXR\\1]", "\"ActiveRuntime\"=\"\(regEscaped(windowsPath(runtimeJSON)))\""]
    }

    static func isRegistered(registry: String, runtimeJSON: URL) -> Bool {
        let wanted = "\"ActiveRuntime\"=\"\(regEscaped(windowsPath(runtimeJSON)))\""
        var inKey = false
        for line in registry.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("[") { inKey = line.lowercased().hasPrefix("[software\\\\khronos\\\\openxr\\\\1]") }
            else if inKey && line.trimmingCharacters(in: .whitespacesAndNewlines) == wanted { return true }
        }
        return false
    }

    static func serverArguments(headset: Headset, name: String, configDir: String) throws -> [String] {
        switch headset {
        case .alvr:
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { throw FerryError(String(localized: "Type the name your headset's ALVR app shows (such as 1234.client) in this game's settings under Headset name, so MetalVR knows which headset to stream to.")) }
            guard !n.hasPrefix("-"), !n.contains(where: \.isWhitespace) else { throw FerryError(String(localized: "The headset name \"\(n)\" doesn't look like the name ALVR shows (such as 1234.client). Check it in this game's settings.")) }
            return ["--driver", "alvr", "--config-dir", configDir, "--trust", n]
        case .rift, .lighthouse, .psvr2:
            return ["--driver", headset.rawValue]
        }
    }

    struct ServerShare {
        private var users: Set<Int> = []
        mutating func acquire(_ id: Int) -> Bool { let first = users.isEmpty; users.insert(id); return first }
        mutating func release(_ id: Int) -> Bool { users.remove(id) != nil && users.isEmpty }
    }

    static func checksumMatches(archive: URL, checksumFile: String) -> Bool {
        let parts = checksumFile.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let hash = parts.first?.lowercased(), hash.count == 64, hash.allSatisfy(\.isHexDigit) else { return false }
        if parts.count > 1, parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "*")) != archive.lastPathComponent { return false }
        let actual = ModFiles.sha256(archive)
        return !actual.isEmpty && actual == hash
    }

    static func registeringDriver(in vrpath: Data, driver: String) -> Data? {
        guard var paths = (try? JSONSerialization.jsonObject(with: vrpath)) as? [String: Any] else { return nil }
        var drivers = (paths["external_drivers"] as? [String] ?? []).filter { !isMetalVRDriver($0) && $0.lowercased() != driver.lowercased() }
        drivers.append(driver)
        paths["external_drivers"] = drivers
        return try? JSONSerialization.data(withJSONObject: paths, options: [.prettyPrinted, .withoutEscapingSlashes])
    }

    static func isMetalVRDriver(_ entry: String) -> Bool {
        entry.lowercased().replacingOccurrences(of: "/", with: "\\").hasSuffix("\\lib\\metalvr\\steamvr\\metalvr")
    }

    static func removingDriver(in vrpath: Data) -> Data? {
        guard var paths = (try? JSONSerialization.jsonObject(with: vrpath)) as? [String: Any],
              let drivers = paths["external_drivers"] as? [String], drivers.contains(where: isMetalVRDriver) else { return nil }
        let rest = drivers.filter { !isMetalVRDriver($0) }
        paths["external_drivers"] = rest.isEmpty ? NSNull() : rest as Any
        return try? JSONSerialization.data(withJSONObject: paths, options: [.prettyPrinted, .withoutEscapingSlashes])
    }

    static let runtimeOffRegistryLines = ["[HKEY_LOCAL_MACHINE\\Software\\Khronos\\OpenXR\\1]", "\"ActiveRuntime\"=-"]
    static let steamVROffRegistryLines = [
        "[HKEY_CURRENT_USER\\Environment]", "\"MULLION_METALVR\"=-", "",
        "[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\steam.exe\\DllOverrides]", "\"openvr_api\"=-",
    ]

    static func pidRecord(pid: Int32, executable: String) -> String { "\(pid)\n\(executable)\n" }
    static func parsePidRecord(_ text: String) -> (pid: Int32, executable: String)? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.count >= 2, let pid = Int32(lines[0]), pid > 1, !lines[1].isEmpty else { return nil }
        return (pid, lines[1])
    }

    static func adjustingSteamVRSettings(_ data: Data) -> Data? {
        guard var settings = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var changed = false
        if var section = settings["driver_metalvr"] as? [String: Any], section.removeValue(forKey: "blocked_by_safe_mode") != nil {
            if section.isEmpty { settings.removeValue(forKey: "driver_metalvr") } else { settings["driver_metalvr"] = section }
            changed = true
        }
        var dashboard = settings["dashboard"] as? [String: Any] ?? [:]
        for key in ["showDesktop", "enableWindowView", "useNewDesktop"] where dashboard[key] as? Bool != false { dashboard[key] = false; changed = true }
        var steamvr = settings["steamvr"] as? [String: Any] ?? [:]
        for (key, value) in [("doNotFadeToGrid", true), ("forceFadeOnBadTracking", false)] where steamvr[key] as? Bool != value { steamvr[key] = value; changed = true }
        guard changed else { return nil }
        settings["dashboard"] = dashboard
        settings["steamvr"] = steamvr
        return try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .withoutEscapingSlashes])
    }

    static let steamVRRegistryLines = [
        "[HKEY_CURRENT_USER\\Environment]", "\"MULLION_METALVR\"=\"1\"", "",
        "[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\steam.exe\\DllOverrides]", "\"openvr_api\"=\"\"",
    ]
}
