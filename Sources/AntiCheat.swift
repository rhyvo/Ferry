import Foundation

enum AntiCheat {
    enum Kind { case linuxCapable, kernel, unknown }

    static func kind(of name: String) -> Kind {
        let n = name.lowercased()
        if ["easy anti-cheat", "easyanticheat", "easy anticheat", "battleye", "beservice"].contains(where: n.contains) { return .linuxCapable }
        if ["vanguard", "vgk", "xigncode", "gameguard", "mhyprot", "mihoyo", "ea anti-cheat", "ea anticheat", "eaanticheat", "javelin",
            "ace anti-cheat", "ace-base", "anti-cheat expert", "anticheatexpert", "ricochet", "faceit"].contains(where: n.contains) { return .kernel }
        return .unknown
    }

    static let easyAntiCheat = "Easy Anti-Cheat"

    static let signatures: [(needle: String, label: String)] = [
        ("easyanticheat", easyAntiCheat), ("start_protected_game", easyAntiCheat),
        ("battleye", "BattlEye"), ("beservice", "BattlEye"),
        ("vgk.sys", "Riot Vanguard"), ("vgc.exe", "Riot Vanguard"),
        ("xigncode", "XIGNCODE"), ("gameguard", "nProtect GameGuard"), ("mhyprot", "miHoYo anti-cheat"),
        ("eaanticheat", "EA Anti-Cheat"), ("ace-base", "ACE anti-cheat"), ("anticheatexpert", "ACE anti-cheat"),
    ]

    static func squashed(_ s: String) -> String { s.lowercased().filter { $0 != " " && $0 != "-" } }

    static func detect(_ names: [String]) -> [String] {
        var out: [String] = []
        for name in names {
            let n = name.lowercased()
            for s in signatures where n.contains(s.needle) && !out.contains(s.label) { out.append(s.label) }
        }
        return out
    }

    private static let plumbing: Set<String> = ["binaries", "bin", "bin32", "bin64", "win32", "win64", "x64", "x86", "system", "exe",
                                               "retail", "shipping"]
    private static let skipped: Set<String> = ["steamapps", "windows", "users", "$recycle.bin"]

    static func searchRoot(exeFolder: URL) -> URL {
        let fm = FileManager.default
        var cur = exeFolder
        for _ in 0..<3 where plumbing.contains(cur.lastPathComponent.lowercased()) { cur = cur.deletingLastPathComponent() }
        if cur != exeFolder {
            let parent = cur.deletingLastPathComponent()
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: parent.appendingPathComponent("Engine").path, isDirectory: &isDir), isDir.boolValue { cur = parent }
        }
        return cur
    }

    static func scan(exe: URL, home: String = NSHomeDirectory()) -> [String] {
        let fm = FileManager.default
        let exeFolder = exe.deletingLastPathComponent()
        var names: [String] = []
        func list(_ dir: URL) { names += (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] }
        func walk(_ dir: URL, depth: Int) {
            guard !AssistantLookup.isPersonalFolder(dir, home: home) else { return list(dir) }
            guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsPackageDescendants]) else { return }
            var seen = 0
            while let url = e.nextObject() as? URL {
                seen += 1
                if seen > 20_000 { break }
                let name = url.lastPathComponent
                names.append(name)
                if e.level >= depth || skipped.contains(name.lowercased()) { e.skipDescendants() }
            }
        }
        let root = searchRoot(exeFolder: exeFolder)
        walk(root, depth: 3)
        if root != exeFolder { walk(exeFolder, depth: 2) }
        let parent = exeFolder.deletingLastPathComponent()
        if parent != root, parent.pathComponents.count > 2 { list(parent) }
        return detect(names)
    }

    struct Report: Equatable {
        var found: [String] = []
        var listed: AntiCheatList.Entry? = nil
        var listChecked = false

        var labels: [String] {
            var out = found
            for a in listed?.anticheats ?? [] where !AntiCheatList.harmless.contains(a) {
                let known = signatures.first { squashed(a).contains($0.needle) }?.label ?? a
                if !out.contains(known) { out.append(known) }
            }
            return out
        }
        var hasEasyAntiCheat: Bool { labels.contains(AntiCheat.easyAntiCheat) }
        var kernel: String? { labels.first { kind(of: $0) == .kernel } }
        var worksOnLinux: Bool? { listed.map { $0.status.works } }
    }

    static func listed(_ labels: [String]) -> String {
        guard labels.count >= 2 else { return labels.joined() }
        let head = labels.dropLast().joined(separator: String(localized: ", ", comment: "Between names in a list"))
        return String(localized: "\(head) and \(labels[labels.count - 1])", comment: "The last two names of a list")
    }

    static var linuxWhy: String { Platform.isIntel ? intelWhy : appleSiliconWhy }
    private static var intelWhy: String { String(localized: "Easy Anti-Cheat and BattlEye only work outside Windows in games that allow Linux players (as on Steam Deck), on MetalSharp Wine's Linux engine, which only runs on Apple-silicon Macs.") }
    private static var appleSiliconWhy: String { String(localized: "Easy Anti-Cheat and BattlEye only work outside Windows in games that allow Linux players (as on Steam Deck). For those, set the game's engine to Mullion and turn on Anti-cheat (Linux engine) in its settings: a beta that runs it on MetalSharp Wine's Linux engine. It's tested with Easy Anti-Cheat, not yet with BattlEye.") }
    static var offline: String { String(localized: "Single-player or offline modes may still work.") }
    static var kernelWhy: String { String(localized: "kernel-level anti-cheat, which runs inside Windows itself and can't run on a Mac at all, so online play won't work in Ferry on any engine.") }

    static func warning(_ label: String, listed: AntiCheatList.Entry? = nil) -> String {
        sentences(String(localized: "\(label) found."), verdict(label, listed: listed))
    }

    static func verdict(_ label: String, listed: AntiCheatList.Entry? = nil) -> String {
        if kind(of: label) == .kernel {
            return sentences(String(localized: "It's \(kernelWhy)"), offline)
        }
        if let e = listed {
            let says = String(localized: "AreWeAntiCheatYet says \(e.status.meaning) (\(e.name)).")
            if !e.status.works { return sentences(says, String(localized: "So online play won't work in Ferry."), offline) }
            if Platform.isIntel, kind(of: label) == .linuxCapable { return sentences(says, intelWhy, offline) }
            if label == easyAntiCheat {
                return sentences(says, String(localized: "Turn on Anti-cheat (Linux engine) in its settings, with the engine set to Mullion: a beta that runs it on MetalSharp Wine's Linux engine."), offline)
            }
            if kind(of: label) == .linuxCapable {
                return sentences(says, String(localized: "Ferry's Linux engine runs Easy Anti-Cheat but hasn't been tested with \(label) yet, so online play may not work."), offline)
            }
        }
        switch kind(of: label) {
        case .linuxCapable:
            return sentences(String(localized: "Online play only works if the game allows Linux players."), linuxWhy, offline)
        case .kernel, .unknown:
            return sentences(String(localized: "Anti-cheat usually blocks online play in Ferry, and kernel-level anti-cheat can't run on a Mac at all."), offline)
        }
    }

    static func summary(_ r: Report) -> String? {
        guard let label = r.kernel ?? r.labels.first else { return nil }
        return sentences(String(localized: "Uses \(listed(r.labels))."), verdict(label, listed: r.listed))
    }

    static var logDetail: String { sentences(String(localized: "This engine can't run it, so online play won't work here."), linuxWhy, offline) }

    static var multiplayerNote: String {
        Platform.isIntel ? String(localized: "Games with anti-cheat usually can't play online in Ferry on an Intel Mac, and kernel-level anti-cheat can't run on a Mac at all.")
            : String(localized: "Online games with Easy Anti-Cheat that allow Linux players can try Anti-cheat (Linux engine) in their settings (a beta, on Mullion); other anti-cheat games usually can't play online in Ferry, and kernel-level anti-cheat can't run on a Mac at all.")
    }
}
