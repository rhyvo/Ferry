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

        func inEffect(_ s: GameSettings, engine current: EngineID, linuxEngine: Bool, linuxEngineInstalled: Bool,
                      webView2Installed: Bool, free: Int64?) -> Bool {
            switch self {
            case .engine(let engine): return current == engine
            case .webView2: return webView2Installed && s.webView2
            case .fastSyncOff: return !s.fastSync
            case .useDX9: return s.useDX9
            case .linuxEngine: return linuxEngine && linuxEngineInstalled
            case .freeSpace: return free != nil && DiskSpace.level(free: free) == .ok
            case .reportMultiplyAdd: return s.reportMultiplyAdd
            case .reportAllDX9Features: return s.reportAllDX9Features
            case .library, .none: return false
            }
        }
    }
    let id: String
    let title: String
    let detail: String
    let fix: Fix
    let evidence: String

    var switchesEngine: Bool { if case .engine = fix { return true } else { return false } }
    static let dialogNote = "macpanel"
    static let dlssNotes: Set<String> = ["dlss-foreign", "dlss-unwritable"]
    static let microphoneNote = "microphone"
    var isNote: Bool { id == Self.dialogNote || id == Self.microphoneNote || Self.dlssNotes.contains(id) }
}

enum LogDoctor {
    static func read(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return "" }
        let part = 512 * 1024
        if data.count <= 2 * part { return String(decoding: data, as: UTF8.self) }
        return String(decoding: data.prefix(part), as: UTF8.self) + "\n" + String(decoding: data.suffix(part), as: UTF8.self)
    }

    static func diagnose(_ log: String, next: EngineID?, engineHasFastSync: Bool) -> [LogFinding] {
        var findings: [LogFinding] = []
        var missing: [String: (dlls: [String], line: String)] = [:]
        var order: [String] = []
        var dialogLine: String?
        var dlssLine: String?
        var micLine: String?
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
                add(LogFinding(id: "arch", title: String(localized: "\(dll) is the wrong kind for this program"),
                               detail: String(localized: "It found a 32-bit copy of \(dll) where it needs a 64-bit one, or the other way round. It's usually a file that was copied into its folder by hand: remove it, or replace it with the right version."),
                               fix: .none, evidence: line))
            }
            if (lower.contains("you must install") && lower.contains(".net")) || (lower.contains("hostfxr.dll") && lower.contains("not found")) {
                add(library(.dotNetModern, String(localized: "It needs .NET 6 or 8"), String(localized: "It's built on Microsoft's newer .NET, which isn't in its Windows environment."), line))
            }
            if lower.contains("err:mscoree") && (lower.contains("mono is not installed") || lower.contains("getruntimehost")) {
                add(library(.dotNet48, String(localized: "It needs the .NET Framework"), String(localized: "It's a .NET program and its Windows environment has no .NET Framework."), line))
            }
            if lower.contains("could not load file or assembly 'microsoft.xna.framework") {
                add(library(.xna, String(localized: "It needs the XNA Framework"), String(localized: "It's an XNA game, and XNA isn't in its Windows environment."), line))
            }
            if lower.contains("unimplemented function"), let dll = capture(line, #"unimplemented function ([^\s,]+)"#) {
                if let c = component(for: dll.components(separatedBy: ".").first ?? "") {
                    add(library(c, String(localized: "It needs \(c.shownTitle)"), String(localized: "It called \(dll), which Wine only has a stand-in for."), line))
                } else if let next {
                    add(LogFinding(id: "unimplemented", title: String(localized: "This engine is missing a Windows function it uses"),
                                   detail: String(localized: "It called \(dll), which this engine's Wine doesn't have. Another engine's Wine may."),
                                   fix: .engine(next), evidence: line))
                }
            }
            if lower.contains("webview2"), ["fail", "error", "not found", "0x8007", "0x8000"].contains(where: lower.contains) {
                add(LogFinding(id: "webview2", title: String(localized: "The launcher couldn't start WebView2"),
                               detail: String(localized: "It shows its window or login page with WebView2, Microsoft's browser engine. Turn on WebView2 for launchers (Ferry installs WebView2 once, about 215 MB, and shares it between games). It doesn't work for every launcher under Wine."),
                               fix: .webView2, evidence: line))
            }
            if lower.contains("lacking support for single texel alignment") {
                add(LogFinding(id: "vkd3d-driver", title: String(localized: "DirectX 12 couldn't start on this Vulkan driver"),
                               detail: String(localized: "vkd3d-proton refused the Mac's Vulkan driver. On an Intel Mac, DirectX 12 needs MetalVulkan's own vkd3d-proton: install MetalVulkan in Settings ▸ Components and turn on DirectX 12 through vkd3d-proton on Ferry's Wine Engine (Graphics ▸ Advanced). If the program's folder has a d3d12.dll it didn't come with, remove it."),
                               fix: .none, evidence: line))
            }
            if lower.contains("vkgetphysicaldeviceproperties2 exception 0xc0000005") {
                add(LogFinding(id: "vkd3d-fixme", title: String(localized: "Wine's fixme messages stopped vkd3d-proton"),
                               detail: String(localized: "vkd3d-proton crashed as it read the graphics' details, which MetalVulkan's does while Wine's fixme messages are on. Ferry keeps them off for DirectX 12 through vkd3d-proton; if WINEDEBUG is in the program's environment variables (Compatibility, in its settings), remove it."),
                               fix: .none, evidence: line))
            }
            if ["no adapters found", "vk_error_initialization_failed", "vk_error_incompatible_driver",
                "failed to create d3d device", "d3d11createdevice failed", "vkcreateinstance failed"].contains(where: lower.contains), let next {
                add(LogFinding(id: "graphics", title: String(localized: "This engine's graphics couldn't start"),
                               detail: String(localized: "The engine couldn't set up DirectX for it. Engines translate graphics in different ways, so another one may work."),
                               fix: .engine(next), evidence: line))
            }
            if lower.contains("steamapi_init") && (lower.contains("fail") || lower.contains("must be running")) {
                add(LogFinding(id: "steam", title: String(localized: "The game wants Steam running"),
                               detail: String(localized: "It checks for Steam when it starts. Add Steam to Ferry, then add this game inside Steam's environment and start it from there."),
                               fix: .none, evidence: line))
            }
            if lower.contains("rtlpwaitforcriticalsection"), lower.contains("wait timed out") {
                add(engineHasFastSync
                    ? LogFinding(id: "stall", title: String(localized: "Part of it was stuck waiting for over a minute"),
                                 detail: String(localized: "One part of the program waited more than a minute for another. With Fast Sync on, a busy part can keep a shared lock to itself, so the waiting part never gets its turn: textures stay blurry because the sharp ones never load, loading screens hang, or sounds go missing. Turning off Fast Sync for this program usually fixes it; if it doesn't, turn it back on."),
                                 fix: .fastSyncOff, evidence: line)
                    : LogFinding(id: "stall", title: String(localized: "Part of it was stuck waiting for over a minute"),
                                 detail: String(localized: "One part of the program waited more than a minute for another, so textures may stay blurry, a loading screen may hang, or sounds may go missing. This engine doesn't have Fast Sync, so that isn't the cause. Engines handle this waiting differently, so another one may get past it."),
                                 fix: next.map { .engine($0) } ?? .none, evidence: line))
            }
            if lower.contains("macpanel: fallback:"), dialogLine == nil || lower.contains("display is captured") {
                if dialogLine?.lowercased().contains("display is captured") != true { dialogLine = line }
            }
            if line.hasPrefix(MullionDLSS.foreignNote) || line.hasPrefix(MullionDLSS.unwritableNote) { dlssLine = line }
            if lower.contains("d3d8 = wined3d"), lower.contains("mtld3d needs d3d9 = mtld3d") {
                add(LogFinding(id: "d3d8-wined3d", title: String(localized: "DirectX 8 through Metal couldn't be used"),
                               detail: String(localized: "The DirectX 8 through Metal setting is on, but Mach9 drew this program's DirectX 8 with WineD3D instead, because it needs Mach9 renderer set to Metal too. Set Mach9 renderer to Metal (Graphics ▸ Advanced in the game's settings), or turn DirectX 8 through Metal off."),
                               fix: .none, evidence: line))
            }
            if lower.contains("wants to connect and is not trusted") {
                add(LogFinding(id: "metalvr-untrusted", title: String(localized: "MetalVR saw your headset but wouldn't stream to it"),
                               detail: String(localized: "The headset asked to connect, but its name isn't the one set in this game's settings. Open the ALVR app on the headset, read the name it shows (such as 1234.client), type exactly that in Headset name (Compatibility, in the game's settings), and start the game again."),
                               fix: .none, evidence: line))
            }
            if lower.contains("xr_error_runtime_unavailable") {
                add(LogFinding(id: "metalvr-no-server", title: String(localized: "The game couldn't reach MetalVR's server"),
                               detail: String(localized: "The game asked for a VR headset and MetalVR's server wasn't answering, so it started without VR (or stopped). Check that VR (Beta) is on and the headset kind and name are right in its settings, that the headset is on and connected, and read metalvr-server.log in Ferry's Logs folder."),
                               fix: .none, evidence: line))
            }
            if lower.contains("mullion is needed") {
                add(LogFinding(id: "metalvr-needs-mullion", title: String(localized: "VR needs the Mullion engine"),
                               detail: String(localized: "MetalVR can only show games that draw with Mullion. Switch this game's engine to Mullion."),
                               fix: .engine(.mullion), evidence: line))
            }
            if lower.contains("microphone permission was denied") { micLine = line }
            if line.hasPrefix(dx9QuitNote), line.contains(dx9QuitAgain) {
                add(LogFinding(id: "dx9caps-all", title: String(localized: "It still closed by itself with MULTIPLYADD reported"),
                               detail: String(localized: "With Report MULTIPLYADD blending on, the program still closed by itself, with no error, right after its DirectX 9 graphics started on Mach9. It's checking for some other feature Mach9 leaves out. Report all DirectX 9 features, the fallback, tells it the graphics can do everything DirectX 9 offers, including things Mach9 can't draw, so parts of it may look wrong. If it still closes, or looks wrong, WineD3D (slower) reports features like a Windows graphics card."),
                               fix: .reportAllDX9Features, evidence: line))
            } else if line.hasPrefix(dx9QuitNote) {
                add(LogFinding(id: "dx9caps", title: String(localized: "It closed by itself right after its DirectX 9 graphics started"),
                               detail: String(localized: "Mach9's DirectX 9 started without a problem, then the program closed by itself, with no error, a few seconds in. RenderWare games do that when the graphics don't list the MULTIPLYADD texture blend, which Mach9 can't draw yet. Report MULTIPLYADD blending lists it: the game then starts, and wherever it uses that blend it gets a simpler one. Other games that close like this may be checking for something else."),
                               fix: .reportMultiplyAdd, evidence: line))
            }
            if lower.contains("=>0"), let dll = capture(line, #"=>0 0x[0-9a-f]+ in (d3d10core|d3d10_1|d3d10|d3d11|dxgi) "#) {
                add(LogFinding(id: "dx10crash", title: String(localized: "It crashed inside DirectX 10/11"),
                               detail: String(localized: "The crash happened in \(dll), the engine's translation of DirectX 10 and 11, not in the program. If it also has a DirectX 9 renderer, as many games from around 2006–2010 do, Use DirectX 9 avoids that translation."),
                               fix: .useDX9, evidence: line))
            }
            if linux {
                if lower.contains("linuxhost: steam is not running") {
                    add(LogFinding(id: "linux-steam", title: String(localized: "Steam wasn't running"),
                                   detail: String(localized: "On the Linux engine, a Steam game connects to the Steam in Ferry. Start Steam from your library, sign in, then press Play again."),
                                   fix: .none, evidence: line))
                }
                if lower.contains("[eac bootstrapper]") && lower.contains("[error]") {
                    add(LogFinding(id: "linux-eac", title: String(localized: "Easy Anti-Cheat didn't start"),
                                   detail: String(localized: "The game's anti-cheat stopped on the Linux engine. It runs there only in games whose developer allows Linux players (as on Steam Deck); areweanticheatyet.com lists which do. If this game allows them, start it again: after a force quit, wait a minute first, since some games' servers refuse a new session until the old one times out. \(AntiCheat.offline)"),
                                   fix: .none, evidence: line))
                }
                if lower.contains("has no whole linux engine") {
                    add(LogFinding(id: "linux-missing", title: String(localized: "MetalSharp Wine's Linux engine is incomplete"),
                                   detail: String(localized: "Part of the Linux engine is missing from the installed MetalSharp Wine. Update or reinstall Mullion in Settings ▸ Engines."),
                                   fix: .none, evidence: line))
                }
            } else if ["easyanticheat", "battleye", "beservice"].contains(where: lower.contains) {
                add(LogFinding(id: "anticheat", title: String(localized: "The game uses anti-cheat"),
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
                let refill = c == .visualCpp ? String(localized: "At its next start or engine update, Ferry also checks its ready-made Windows environments, which new programs are copied from, and runs a Visual C++ installer again where it didn't install.") : ""
                add(library(c, String(localized: "It needs \(c.shownTitle)"), String(localized: "It couldn't find \(names), which come with \(c.shownTitle)."), entry.line, also: refill))
            } else if key == "steam" {
                add(LogFinding(id: "missing-steam", title: String(localized: "The game's Steam file is missing"),
                               detail: String(localized: "It couldn't find \(names), which normally comes with the game. Check that the whole game folder was copied or extracted."),
                               fix: .none, evidence: entry.line))
            } else {
                add(LogFinding(id: "missing-\(key)", title: String(localized: "It's missing \(names)"),
                               detail: String(localized: "This file isn't part of Windows or of a library Ferry installs, so it normally comes with the program. Check that its whole folder was copied or extracted, or search for what \(names) belongs to."),
                               fix: .none, evidence: entry.line))
            }
        }

        let crashed = log.contains("wine: Unhandled") || log.contains("Unhandled exception")
        for f in others where !(crashed && f.id == "stall") { add(f) }

        if findings.isEmpty, let next,
           let line = log.split(whereSeparator: \.isNewline).first(where: { $0.contains("wine: Unhandled") }) {
            add(LogFinding(id: "crash", title: String(localized: "It crashed"),
                           detail: String(localized: "Windows reported a crash inside the program and the log names no missing file. That usually means this engine can't run it."),
                           fix: .engine(next), evidence: String(line)))
        }
        if let line = dlssLine {
            findings.append(line.hasPrefix(MullionDLSS.foreignNote)
                ? LogFinding(id: "dlss-foreign", title: String(localized: "DLSS used a launch file Ferry didn't write"),
                             detail: String(localized: "DLSS via MetalFX is on, but the game's folder already has a .metalsharp/launch.env that Ferry didn't write, probably from MetalSharp's own app. Ferry leaves it alone, so that file decides the game's renderer and whether it's set up for DLSS. If you no longer use MetalSharp's app for this game, delete the .metalsharp folder in the game's folder and start it again: Ferry then writes its own."),
                             fix: .none, evidence: line)
                : LogFinding(id: "dlss-unwritable", title: String(localized: "Ferry couldn't set the game up for DLSS"),
                             detail: String(localized: "DLSS via MetalFX is on, but Ferry couldn't write .metalsharp/launch.env in the game's folder, so the game started without DLSS set up and won't offer it. The folder may be read-only or on a locked drive: move the game to a folder you can change, such as one in your home folder, and start it again."),
                             fix: .none, evidence: line))
        }
        if let line = micLine {
            findings.append(LogFinding(id: LogFinding.microphoneNote, title: String(localized: "macOS didn't allow the microphone"),
                                       detail: String(localized: "The program tried to record, and macOS refused Ferry the microphone, so it heard only silence. Turn on Ferry in System Settings ▸ Privacy & Security ▸ Microphone, then start the program again."),
                                       fix: .none, evidence: line))
        }
        if let line = dialogLine, let reason = capture(line, #"macpanel: fallback: (.+)$"#) {
            let captured = line.lowercased().contains("display is captured")
            findings.append(LogFinding(id: LogFinding.dialogNote, title: String(localized: "A file dialog stayed the Windows one"),
                                       detail: sentences(String(localized: "Mac Open and Save panels are on, but a dialog showed as a Windows one: \(reason). That's on purpose: the Mac panel can't do exactly what was asked, so a Windows dialog does it."),
                                                         captured ? String(localized: "To get the Mac panel, turn off Exclusive full-screen mode in the program's settings, or play in a window.") : String(localized: "Nothing needs fixing.")),
                                       fix: .none, evidence: line))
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

    private static func library(_ c: Component, _ title: String, _ why: String, _ line: String, also: String = "") -> LogFinding {
        LogFinding(id: c.rawValue, title: title,
                   detail: sentences(why, String(localized: "Ferry can install it into its Windows environment (this reinstalls its Windows libraries and can take a few minutes)."), also),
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

    static func sunshine(_ log: String) -> [LogFinding] {
        let lines = log.split(whereSeparator: \.isNewline).map(String.init)
        return Sunshine.Permission.allCases.compactMap { p in
            guard let wanted = p.logLines, let line = lines.last(where: { l in wanted.contains { l.contains($0) } }) else { return nil }
            return LogFinding(id: "sunshine-\(p.rawValue)", title: String(localized: "macOS didn't allow Sunshine: \(p.title)"),
                              detail: sentences(p.why, String(localized: "Turn on Sunshine in that pane of System Settings, then click Restart Sunshine in Settings ▸ Streaming: macOS applies it only when Sunshine starts again.")),
                              fix: .none, evidence: line)
        }
    }

    static func diskFull(_ evidence: String) -> LogFinding {
        LogFinding(id: "diskFull", title: String(localized: "Your Mac ran out of space"),
                   detail: String(localized: "A file couldn't be written because the disk was full. Games can crash, fail to start or lose progress without room for their saves, logs and settings. Free up a few GB, then start it again."),
                   fix: .freeSpace, evidence: evidence)
    }

    private static func capture(_ text: String, _ pattern: String, group: Int = 1) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }
}
