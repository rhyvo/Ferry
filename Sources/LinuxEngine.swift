import Foundation

enum LinuxEngine {
    static let folderName = "linux-engine"
    static let logsFolderName = "linux-engine"
    static let logHeader = "Ferry: started on MetalSharp Wine's Linux engine (beta)."
    static let marker = ".linuxhost"

    static func steamAppID(exePath: String) -> String? {
        let parts = exePath.components(separatedBy: "/")
        guard let i = parts.lastIndex(where: { $0.lowercased() == "steamapps" }), i + 2 < parts.count,
              parts[i + 1].lowercased() == "common" else { return nil }
        let steamapps = URL(fileURLWithPath: parts[...i].joined(separator: "/"), isDirectory: true)
        let installDir = parts[i + 2]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: steamapps.path)) ?? []
        for name in names.sorted() where name.hasPrefix("appmanifest_") && name.hasSuffix(".acf") {
            guard let text = try? String(contentsOf: steamapps.appendingPathComponent(name), encoding: .utf8),
                  let m = manifest(text) else { continue }
            if m.installDir.caseInsensitiveCompare(installDir) == .orderedSame { return m.appID }
        }
        return nil
    }

    static func manifest(_ text: String) -> (appID: String, installDir: String)? {
        func value(_ key: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: "\"\(key)\"\\s+\"([^\"]*)\"", options: .caseInsensitive),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(m.range(at: 1), in: text) else { return nil }
            return String(text[r])
        }
        guard let id = value("appid"), !id.isEmpty, id.allSatisfy(\.isNumber), let dir = value("installdir"), !dir.isEmpty else { return nil }
        return (id, dir)
    }

    static func hasEasyAntiCheat(_ names: [String]) -> Bool {
        names.contains { let n = $0.lowercased(); return n.contains("easyanticheat") || n.hasPrefix("start_protected_game") }
    }

    static func gameVariables(_ s: GameSettings) -> [String: String] {
        var env = GameSettings.controllerEnvironment
        if !s.metalSharpBackend.isEmpty { env["GRAPHICS_BACKEND"] = s.metalSharpBackend }
        if !s.windowsLanguage.isEmpty {
            env["LANG"] = s.windowsLanguage + ".UTF-8"
            env["LC_ALL"] = s.windowsLanguage + ".UTF-8"
        }
        for (key, value) in EnvText.pairs(s.extraEnv) where !reservedVariable(key) { env[key] = value }
        return env
    }

    static func reservedVariable(_ key: String) -> Bool {
        let k = key.uppercased()
        return ["WINEPREFIX", "WINE_LINUXHOST", "WINESERVER", "WINELOADER", "LINUXHOST_TWIN_PREFIX", "LINUXHOST_CACHE",
                "LINUXHOST_LOG", "LINUXHOST_ROOT", "METALSHARP_APP_NAME", "METALSHARP_LINUX_ENGINE_LOG"].contains(k)
            || k.hasPrefix("LINUXHOST_STEAM_")
    }

    static let ferryMarker = ".ferry-linux-engine"

    static func windowServerPath(appName: String) -> String {
        let name = appName.replacingOccurrences(of: "/", with: "-")
        let id = String(name.utf8.map { b -> Character in
            (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) ? Character(UnicodeScalar(b)) : "-"
        })
        return "/metalsharp-apps/\(id)/\(name).app/Contents/MacOS/wsd"
    }

    static func appName(_ name: String) -> String {
        let cleaned = name.map { "/:\\".contains($0) ? "-" : $0 }
        return String(cleaned).trimmingCharacters(in: .whitespaces).isEmpty ? "Game" : String(cleaned)
    }

    static func newestStart(_ names: [String]) -> [String] {
        let sessions = names.filter { $0.hasSuffix(".log") && !$0.hasSuffix("-boot.log") && !$0.hasSuffix("-steambridge.log") }
        guard let session = sessions.max() else { return [] }
        let stamp = String(session.dropLast(".log".count))
        return [session, stamp + "-steambridge.log", stamp + "-boot.log"].filter(names.contains)
    }
}
