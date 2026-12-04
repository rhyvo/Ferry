import Foundation

struct LogFinding: Identifiable, Equatable {
    enum Fix: Equatable {
        case library(Component)
        case engine(EngineID)
        case webView2
        case fastSyncOff
        case useDX9
        case linuxEngine
        case freeSpace
        case reportMultiplyAdd
        case reportAllDX9Features
        case none
    }
    let id: String
    let title: String
    let detail: String
    let fix: Fix
    let evidence: String

    var switchesEngine: Bool { if case .engine = fix { return true } else { return false } }
}

enum LogDoctor {
    static func read(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return "" }
        let part = 512 * 1024
        if data.count <= 2 * part { return String(decoding: data, as: UTF8.self) }
        return String(decoding: data.prefix(part), as: UTF8.self) + "\n" + String(decoding: data.suffix(part), as: UTF8.self)
    }

    static func diagnose(_ log: String, next: EngineID?) -> [LogFinding] {
        var findings: [LogFinding] = []
        var missing: [String: (dlls: [String], line: String)] = [:]
        var order: [String] = []
        func add(_ f: LogFinding) { if !findings.contains(where: { $0.id == f.id }) { findings.append(f) } }
        let linux = log.contains(LinuxEngine.logHeader)

        for raw in log.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            let lower = line.lowercased()

            if DiskSpace.isFullDiskLine(lower) { add(diskFull(line)) }

            if lower.contains("err:module:import_dll"), lower.contains("not found"),
               let dll = capture(line, #"Library (\S+?\.dll)"#),
               !isWindowsTool(capture(line, #"needed by L?"([^"]+)""#)) {
                let key = missingKey(dll)
                if missing[key] == nil { missing[key] = ([], line); order.append(key) }
                if !missing[key]!.dlls.contains(where: { $0.caseInsensitiveCompare(dll) == .orderedSame }) { missing[key]!.dlls.append(dll) }
            }
            if lower.contains("err:module:import_dll"), lower.contains("c000007b"), let dll = capture(line, #"Loading library (\S+?\.dll)"#) {
                add(LogFinding(id: "arch", title: "\(dll) is the wrong kind for this program",
                               detail: "It found a 32-bit copy of \(dll) where it needs a 64-bit one, or the other way round. It's usually a file that was copied into its folder by hand: remove it, or replace it with the right version.",
                               fix: .none, evidence: line))
            }
            if (lower.contains("you must install") && lower.contains(".net")) || (lower.contains("hostfxr.dll") && lower.contains("not found")) {
                add(library(.dotNetModern, "It needs .NET 6 or 8", "It's built on Microsoft's newer .NET, which isn't in its Windows environment.", line))
            }
            if lower.contains("err:mscoree") && (lower.contains("mono is not installed") || lower.contains("getruntimehost")) {
                add(library(.dotNet48, "It needs the .NET Framework", "It's a .NET program and its Windows environment has no .NET Framework.", line))
            }
            if lower.contains("could not load file or assembly 'microsoft.xna.framework") {
                add(library(.xna, "It needs the XNA Framework", "It's an XNA game, and XNA isn't in its Windows environment.", line))
            }
            if lower.contains("unimplemented function"), let dll = capture(line, #"unimplemented function ([^\s,]+)"#) {
                if let c = component(for: dll.components(separatedBy: ".").first ?? "") {
                    add(library(c, "It needs \(c.title)", "It called \(dll), which Wine only has a stand-in for.", line))
                } else if let next {
                    add(LogFinding(id: "unimplemented", title: "This engine is missing a Windows function it uses",
                                   detail: "It called \(dll), which this engine's Wine doesn't have. Another engine's Wine may.",
                                   fix: .engine(next), evidence: line))
                }
            }
            if lower.contains("webview2"), ["fail", "error", "not found", "0x8007", "0x8000"].contains(where: lower.contains) {
                add(LogFinding(id: "webview2", title: "The launcher couldn't start WebView2",
                               detail: "It shows its window or login page with WebView2, Microsoft's browser engine. Turn on WebView2 for launchers (Ferry installs WebView2 once, about 215 MB, and shares it between games). It doesn't work for every launcher under Wine.",
                               fix: .webView2, evidence: line))
            }
            if ["no adapters found", "vk_error_initialization_failed", "vk_error_incompatible_driver",
                "failed to create d3d device", "d3d11createdevice failed", "vkcreateinstance failed"].contains(where: lower.contains), let next {
                add(LogFinding(id: "graphics", title: "This engine's graphics couldn't start",
                               detail: "The engine couldn't set up DirectX for it. Engines translate graphics in different ways, so another one may work.",
                               fix: .engine(next), evidence: line))
            }
            if lower.contains("steamapi_init") && (lower.contains("fail") || lower.contains("must be running")) {
                add(LogFinding(id: "steam", title: "The game wants Steam running",
                               detail: "It checks for Steam when it starts. Add Steam to Ferry, then add this game inside Steam's environment and start it from there.",
                               fix: .none, evidence: line))
            }
            if lower.contains("rtlpwaitforcriticalsection"), lower.contains("wait timed out") {
                add(LogFinding(id: "stall", title: "Part of it was stuck waiting for over a minute",
                               detail: "One part of the program waited more than a minute for another. With Fast Sync on, a busy part can keep a shared lock to itself, so the waiting part never gets its turn: textures stay blurry because the sharp ones never load, loading screens hang, or sounds go missing. Turning off Fast Sync for this program usually fixes it; if it doesn't, turn it back on.",
                               fix: .fastSyncOff, evidence: line))
            }
            if line.hasPrefix(dx9QuitNote), line.contains(dx9QuitAgain) {
                add(LogFinding(id: "dx9caps-all", title: "It still closed by itself with MULTIPLYADD reported",
                               detail: "With Report MULTIPLYADD blending on, the program still closed by itself, with no error, right after its DirectX 9 graphics started on Mach9. It's checking for some other feature Mach9 leaves out. Report all DirectX 9 features, the fallback, tells it the graphics can do everything DirectX 9 offers, including things Mach9 can't draw, so parts of it may look wrong. If it still closes, or looks wrong, WineD3D (slower) reports features like a Windows graphics card.",
                               fix: .reportAllDX9Features, evidence: line))
            } else if line.hasPrefix(dx9QuitNote) {
                add(LogFinding(id: "dx9caps", title: "It closed by itself right after its DirectX 9 graphics started",
                               detail: "Mach9's DirectX 9 started without a problem, then the program closed by itself, with no error, a few seconds in. RenderWare games do that when the graphics don't list the MULTIPLYADD texture blend, which Mach9 can't draw yet. Report MULTIPLYADD blending lists it: the game then starts, and wherever it uses that blend it gets a simpler one. Other games that close like this may be checking for something else.",
                               fix: .reportMultiplyAdd, evidence: line))
            }
            if lower.contains("=>0"), let dll = capture(line, #"=>0 0x[0-9a-f]+ in (d3d10core|d3d10_1|d3d10|d3d11|dxgi) "#) {
                add(LogFinding(id: "dx10crash", title: "It crashed inside DirectX 10/11",
                               detail: "The crash happened in \(dll), the engine's translation of DirectX 10 and 11, not in the program. If it also has a DirectX 9 renderer, as many games from around 2006–2010 do, Use DirectX 9 avoids that translation.",
                               fix: .useDX9, evidence: line))
            }
            if linux {
                if lower.contains("linuxhost: steam is not running") {
                    add(LogFinding(id: "linux-steam", title: "Steam wasn't running",
                                   detail: "On the Linux engine, a Steam game connects to the Steam in Ferry. Start Steam from your library, sign in, then press Play again.",
                                   fix: .none, evidence: line))
                }
                if lower.contains("[eac bootstrapper]") && lower.contains("[error]") {
                    add(LogFinding(id: "linux-eac", title: "Easy Anti-Cheat didn't start",
                                   detail: "The game's anti-cheat stopped on the Linux engine. It runs there only in games whose developer allows Linux players (as on Steam Deck); areweanticheatyet.com lists which do. If this game allows them, start it again: after a force quit, wait a minute first, since some games' servers refuse a new session until the old one times out. \(AntiCheat.offline)",
                                   fix: .none, evidence: line))
                }
                if lower.contains("has no whole linux engine") {
                    add(LogFinding(id: "linux-missing", title: "MetalSharp Wine's Linux engine is incomplete",
                                   detail: "Part of the Linux engine is missing from the installed MetalSharp Wine. Update or reinstall Mullion in Settings ▸ Engines.",
                                   fix: .none, evidence: line))
                }
            } else if ["easyanticheat", "battleye", "beservice"].contains(where: lower.contains) {
                add(LogFinding(id: "anticheat", title: "The game uses anti-cheat",
                               detail: AntiCheat.logDetail,
                               fix: lower.contains("easyanticheat") ? .linuxEngine : .none, evidence: line))
            }
        }

        let others = findings
        findings = []
        for key in order {
            guard let entry = missing[key] else { continue }
            let names = entry.dlls.joined(separator: ", ")
            if let c = Component(rawValue: key) {
                add(library(c, "It needs \(c.title)", "It couldn't find \(names), which come with \(c.title).", entry.line))
            } else if key == "steam" {
                add(LogFinding(id: "missing-steam", title: "The game's Steam file is missing",
                               detail: "It couldn't find \(names), which normally comes with the game. Check that the whole game folder was copied or extracted.",
                               fix: .none, evidence: entry.line))
            } else {
                add(LogFinding(id: "missing-\(key)", title: "It's missing \(names)",
                               detail: "This file isn't part of Windows or of a library Ferry installs, so it normally comes with the program. Check that its whole folder was copied or extracted, or search for what \(names) belongs to.",
                               fix: .none, evidence: entry.line))
            }
        }

        let crashed = log.contains("wine: Unhandled") || log.contains("Unhandled exception")
        for f in others where !(crashed && f.fix == .fastSyncOff) { add(f) }

        if findings.isEmpty, let next,
           let line = log.split(whereSeparator: \.isNewline).first(where: { $0.contains("wine: Unhandled") }) {
            add(LogFinding(id: "crash", title: "It crashed",
                           detail: "Windows reported a crash inside the program and the log names no missing file. That usually means this engine can't run it.",
                           fix: .engine(next), evidence: String(line)))
        }
        return findings
    }

    static let dx9QuitNote = "Ferry: Mach9's DirectX 9 (mtld3d) set up the graphics, then the program closed by itself"
    static let dx9QuitAgain = "(MULTIPLYADD was already reported.)"

    static func mtld3dMadeDevice(logs folder: URL, since: Date) -> Bool {
        let fm = FileManager.default
        let newest = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == "log" }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }
            .max { $0.1 < $1.1 }
        guard let (url, modified) = newest, modified >= since.addingTimeInterval(-2) else { return false }
        return read(url).contains("CreateDevice succeeded")
    }

    private static func library(_ c: Component, _ title: String, _ why: String, _ line: String) -> LogFinding {
        LogFinding(id: c.rawValue, title: title,
                   detail: "\(why) Ferry can install it into its Windows environment (this reinstalls its Windows libraries and can take a few minutes).",
                   fix: .library(c), evidence: line)
    }

    private static func isWindowsTool(_ path: String?) -> Bool {
        let p = (path ?? "").lowercased().replacingOccurrences(of: "\\", with: "/")
        return p.hasPrefix("c:/windows/") || p.hasPrefix("c://windows//")
    }

    private static func missingKey(_ dll: String) -> String {
        let name = dll.lowercased().replacingOccurrences(of: ".dll", with: "")
        if name.hasPrefix("steam_api") { return "steam" }
        return component(for: name)?.rawValue ?? name
    }

    static func component(for dll: String) -> Component? {
        let n = dll.lowercased()
        func starts(_ prefixes: [String]) -> Bool { prefixes.contains(where: n.hasPrefix) }
        if starts(["msvcp", "msvcr", "vcruntime", "mfc", "vcomp", "concrt", "vccorlib", "vcamp", "atl1"]) { return .visualCpp }
        if n == "d3dcompiler_47" { return .shaderCompiler }
        if starts(["d3dx9", "d3dx10", "d3dx11", "xinput1_", "xaudio2_", "x3daudio", "xapofx", "d3dcompiler_", "d3dcsx", "xactengine"]) { return .directX }
        if n == "openal32" || n == "wrap_oal" { return .openAL }
        if starts(["physxloader", "physxcore", "physxcooking", "physxextensions", "nxcooking"]) { return .physX }
        if n == "mscoree" { return .dotNet48 }
        if n == "hostfxr" || n == "hostpolicy" { return .dotNetModern }
        if n == "msvbvm60" { return .vb6 }
        return nil
    }

    static func diskFull(_ evidence: String) -> LogFinding {
        LogFinding(id: "diskFull", title: "Your Mac ran out of space",
                   detail: "A file couldn't be written because the disk was full. Games can crash, fail to start or lose progress without room for their saves, logs and settings. Free up a few GB, then start it again.",
                   fix: .freeSpace, evidence: evidence)
    }

    private static func capture(_ text: String, _ pattern: String, group: Int = 1) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }
}

extension AppModel {
    func logFindings(_ g: Game) -> [LogFinding] {
        let current = resolvedEngine(g)
        let order = fallbackOrder(for: g)
        let next = order.firstIndex(of: current).flatMap { $0 + 1 < order.count ? order[$0 + 1] : nil }
            ?? order.first(where: { $0 != current })
        var found = LogDoctor.diagnose(LogDoctor.read(logURL(g.id, "game")), next: g.sharedWith == nil && !usesLinuxEngine(g) ? next : nil)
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
                found.append(LogDoctor.diskFull("\(DiskSpace.text(free)) free on this Mac now"))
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
