import Foundation

enum ComponentTier {
    case required, recommended, optional, beta

    var label: String {
        switch self {
        case .required: return String(localized: "Required")
        case .recommended: return String(localized: "Recommended")
        case .optional: return String(localized: "Optional")
        case .beta: return String(localized: "Optional beta downloads")
        }
    }

    var badge: String { self == .beta ? String(localized: "Beta") : label }
}

enum Component: String, CaseIterable, Identifiable {
    case rosetta, gptk, staging, visualCpp, directX
    case metalSharp, mach9, dxvk, gstreamer, dotNet48, dotNetModern, xna, vb6, openAL, physX, lav, shaderCompiler, cncDdraw, sevenZip
    case webView2, legacyDirectX, dgVoodoo, metalVR, sunshine, metalVulkan
    case dxvk3, d3dmetal4, dxmt, ferryWine

    var id: String { rawValue }

    var tier: ComponentTier {
        switch self {
        case .rosetta, .gptk, .staging, .visualCpp, .directX: return .required
        case .webView2, .legacyDirectX, .dgVoodoo, .metalVR, .sunshine, .metalVulkan: return .optional
        case .dxvk3, .d3dmetal4, .dxmt, .ferryWine: return .beta
        default: return .recommended
        }
    }

    var title: String {
        switch self {
        case .rosetta: return english("Rosetta 2")
        case .gptk: return english("Game Porting Toolkit (D3DMetal)")
        case .staging: return english("Wine Staging")
        case .visualCpp: return english("Visual C++ 2005–2022")
        case .directX: return english("DirectX (June 2010)")
        case .metalSharp: return english("MetalSharp Wine (Mullion)")
        case .mach9: return english("Mach9 Wine")
        case .dxvk: return english("DXVK")
        case .gstreamer: return english("GStreamer")
        case .dotNet48: return english(".NET Framework (2.0–4.8)")
        case .dotNetModern: return english(".NET 6 and 8")
        case .xna: return english("XNA Framework 4.0")
        case .vb6: return english("Visual Basic 6 runtime")
        case .openAL: return english("OpenAL")
        case .physX: return english("PhysX (legacy)")
        case .lav: return english("LAV Filters")
        case .shaderCompiler: return english("DirectX shader compiler")
        case .cncDdraw: return english("Old 2D game fix (cnc-ddraw)")
        case .sevenZip: return english("7-Zip")
        case .webView2: return english("WebView2")
        case .legacyDirectX: return english("DirectMusic and DirectPlay")
        case .dgVoodoo: return english("Old 3D game fix (dgVoodoo2)")
        case .metalVR: return english("MetalVR (VR headsets, beta)")
        case .sunshine: return english("Sunshine (play on another screen)")
        case .metalVulkan: return english("MetalVulkan (DirectX 12 and newer Vulkan)")
        case .dxvk3: return english("DXVK 3 on KosmicKrisp (beta)")
        case .d3dmetal4: return english("D3DMetal 4 (beta)")
        case .dxmt: return english("DXMT (beta)")
        case .ferryWine: return english("Ferry's Wine Engine (beta)")
        }
    }

    var shownTitle: String { translated(title) }

    var detail: String {
        switch self {
        case .rosetta: return String(localized: "Lets Apple silicon run Windows' Intel code for the D3DMetal and Wine Staging engines.")
        case .gptk: return String(localized: "The main engine for modern 64-bit games and programs (DirectX 11/12 → Metal).")
        case .staging: return String(localized: "Runs 32-bit and older games and programs, and the installers every library needs.")
        case .visualCpp: return String(localized: "The C++ runtime libraries nearly every Windows game and program is built against.")
        case .directX: return String(localized: "DirectX 9–11 helper libraries, sound (XAudio) and controllers (XInput) for older games.")
        case .metalSharp: return String(localized: "A native Apple-silicon Wine that doesn't need Rosetta; best for Clickteam, OpenGL and some 32-bit games.")
        case .mach9: return String(localized: "A native Apple-silicon Wine that turns DirectX 9 straight into Metal (mtld3d), plus DirectX 10–12 (DXMT). The best engine for DirectX 9 games and 32-bit DirectX 10/11 games. macOS 26.4 and later.")
        case .dxvk: return String(localized: "DirectX 10/11 → Vulkan → Metal, the second engine for DirectX 11 games.")
        case .gstreamer: return String(localized: "Plays video cutscenes in Wine Staging games and programs. macOS asks for your password.")
        case .dotNet48: return String(localized: "Microsoft's .NET Framework 4.8 for older .NET games, tools and launchers, which also runs ones made for .NET 2.0–3.5. Includes Microsoft's .NET loader (from its .NET 4.0 package, which Wine hasn't got) and Managed DirectX, which older launchers use for their graphics settings. The slowest to install.")
        case .dotNetModern: return String(localized: "Desktop runtimes for newer .NET apps: mod managers, editors, launchers.")
        case .xna: return String(localized: "For indie games built with XNA (early Terraria, Fez, Bastion).")
        case .vb6: return String(localized: "Microsoft's runtime for programs written in Visual Basic 6: older games, launchers, editors and tools. Wine has no version of its own.")
        case .openAL: return String(localized: "A sound library many older games use; Wine doesn't include it.")
        case .physX: return String(localized: "NVIDIA's physics library for 2008–2013 games like Mirror's Edge and Borderlands.")
        case .lav: return String(localized: "Video decoders for older games and programs that play video the old Windows way.")
        case .shaderCompiler: return String(localized: "Microsoft's compiler for graphics effects; Wine's own copy occasionally fails.")
        case .cncDdraw: return String(localized: "Fixes slow or broken 90s and 2000s 2D games. Only used for games where it's switched on.")
        case .sevenZip: return String(localized: "Unpacks games that come as archives faster, including multi-part ones (.part1.rar, .7z.001). Under 1 MB.")
        case .metalVR: return String(localized: "Lets PC VR games on the Mullion engine show in a VR headset: a Meta Quest (streamed with ALVR), an Oculus Rift, a Vive, a Valve Index or a PlayStation VR2. Downloaded from MetalVR's own releases (about 20 MB) and checked against its checksum. Only used by games where VR (Beta) is turned on; only helps people with a headset. A beta: it hasn't been tried with every headset. Apple silicon only. Remove it in Settings ▸ Engines.")
        case .sunshine: return String(localized: "Streams your games to a phone, tablet or TV with Moonlight, a free app for the other device. LizardByte's open-source game-stream host, downloaded from its own releases (about 40 MB) and checked to be signed by LizardByte. Each game in your library shows in Moonlight's list. Set it up and pair a device in Settings ▸ Streaming.")
        case .metalVulkan: return String(localized: "Runs DirectX 12 games, and Vulkan games that need more than the built-in MoltenVK, on Ferry's Wine Engine (beta): MetalVulkan's vkd3d-proton and its MoltenVK, from MetalVulkan's own releases (about 22 MB), checked against their checksums. For Intel Macs with AMD graphics that support Metal 3, on macOS 15 or later. Not yet tried on a real Intel Mac.")
        case .dxvk3: return String(localized: "The newest official DXVK, for 32-bit DirectX 9 games on Mullion, drawn through KosmicKrisp (from Mach9) instead of MoltenVK. Ferry's regular DXVK for these games is from 2023. Experimental: used only for games where you turn it on, next to DirectX 9 via DXVK.")
        case .dxmt: return String(localized: "The newest official DXMT (DirectX 10/11 → Metal) from its own project, for DirectX 10 and 11 games on the DXVK and WineD3D engines (Wine Staging, through Rosetta). A third choice next to Mach9's and Mullion's own versions of DXMT, for games one of those crashes or draws wrong. Experimental: used only for games where you turn it on.")
        case .ferryWine: return String(localized: "Ferry's own build of Wine Staging, with fixes Wine Staging doesn't have: 4 GB of memory for 32-bit games, its own Vulkan driver, launcher windows and sign-in pages that draw (Steam, the EA app, Battle.net), Fast synchronization (MSync), Windows programs' menus in the Mac menu bar, the Mac's own Open and Save panels, and Mac notifications. Used only by games and apps whose Translation is set to Ferry's Wine Engine (beta); each gets a Windows environment of its own (the first start sets it up), and its other environments stay as they are. Draws DirectX 10/11 with DXVK and everything else with WineD3D. Runs through Rosetta on Apple silicon, and on Intel Macs too. Remove it in Settings ▸ Engines.")
        case .d3dmetal4: return String(localized: "Apple's newest D3DMetal (Game Porting Toolkit 4 beta: DirectX 12 through Metal 4) on Wine 11, from MetalSharp's x86_64 build, instead of the Game Porting Toolkit's Wine 7.7. Once installed, every game on the D3DMetal engine uses it, each with a new Windows environment of its own (the first start sets it up). On macOS before 27 it brings D3DMetal 3.0. Runs through Rosetta. Remove it in Settings ▸ Engines to go back.")
        case .legacyDirectX: return String(localized: "Microsoft's DirectMusic (music in many 1998–2005 games) and DirectPlay (their LAN and online multiplayer), whose Wine versions are incomplete. Only used for 32-bit games where it's switched on, since Wine's own versions work for many games. Taken from Microsoft's DirectX package of February 2010 (about 105 MB to download).")
        case .dgVoodoo: return String(localized: "Draws 3dfx Glide and DirectX 1–7 games from the late 1990s through DirectX 11, which runs on every engine. Only used for games where it's switched on. Experimental under Wine: some games crash with it.")
        case .webView2: return String(localized: "The browser engine some newer launchers use for their window or login page. Installed once and shared; each game or app uses it only with WebView2 for launchers turned on in its settings. Often doesn't work under Wine.")
        }
    }

    var withoutIt: String? {
        switch self {
        case .metalSharp: return String(localized: "Without it: no Mullion engine, and no fallback once Rosetta is limited after macOS 27. Downloaded later if a game or app is set to use it.")
        case .dxvk: return String(localized: "Without it: downloaded later the first time a game or app needs DXVK.")
        case .mach9: return String(localized: "Without it: downloaded later the first time a DirectX 9 game needs it, which makes that first start take a few minutes longer.")
        case .gstreamer: return String(localized: "Without it: some cutscenes may show black or freeze.")
        case .dotNet48, .dotNetModern, .xna, .vb6, .physX, .openAL: return String(localized: "Without it: games and programs that need it won't start.")
        case .legacyDirectX: return String(localized: "Without it: the Microsoft DirectMusic and DirectPlay switches stay greyed out, and games use Wine's versions.")
        case .dgVoodoo: return String(localized: "Without it: the old 3D game fix switch stays greyed out.")
        case .metalVR: return String(localized: "Without it: the VR (Beta) switch in each game's settings stays greyed out. You can install it below at any time.")
        case .sunshine: return String(localized: "Without it: Settings ▸ Streaming can't stream games to another screen. You can install it below at any time.")
        case .metalVulkan: return String(localized: "Without it: DirectX 12 games don't run on this Mac, and the Vulkan driver and DirectX 12 settings on Ferry's Wine Engine stay greyed out.")
        case .lav: return String(localized: "Without it: some older videos may not play.")
        case .shaderCompiler: return String(localized: "Without it: Wine's built-in compiler is used, which misses some effects.")
        case .cncDdraw: return String(localized: "Without it: the old 2D game fix switch won't do anything.")
        case .sevenZip: return String(localized: "Without it: archives unpack with macOS's slower built-in tool, and 7-Zip is downloaded the first time you drop a multi-part archive.")
        case .webView2: return String(localized: "Without it: the WebView2 for launchers switch in each game's or app's settings stays greyed out. You can install it below at any time.")
        default: return nil
        }
    }

    var approxBytes: Int {
        switch self {
        case .visualCpp: return 95_000_000
        case .directX: return 100_000_000
        case .dotNet48: return 170_000_000
        case .dotNetModern: return 222_000_000
        case .xna: return 7_000_000
        case .physX: return 30_000_000
        case .lav: return 13_000_000
        case .shaderCompiler: return 8_000_000
        case .webView2: return 215_000_000
        case .dxvk3: return 18_000_000
        case .openAL, .cncDdraw, .vb6: return 2_000_000
        case .legacyDirectX: return 105_000_000
        case .dgVoodoo: return 7_000_000
        case .dxmt: return 18_000_000
        case .metalVR: return 21_000_000
        case .sunshine: return 40_000_000
        case .metalVulkan: return 22_000_000
        case .sevenZip: return 1_000_000
        default: return 0
        }
    }

    var availableHere: Bool {
        if self == .sunshine { return Sunshine.availableHere }
        if self == .metalVulkan { return Platform.isIntel && MetalVulkan.macNeedsHere == nil }
        if Platform.isIntel { return ![.rosetta, .gptk, .metalSharp, .mach9, .dxvk3, .d3dmetal4, .dxmt, .metalVR].contains(self) }
        return self != .mach9 || Platform.mach9Available
    }

    var needs: String? {
        switch self {
        case .sunshine: return Sunshine.unavailableReason
        case .metalVulkan: return Platform.isIntel ? MetalVulkan.macNeedsHere.map(translated) : nil
        default: return nil
        }
    }

    var englishNeeds: String? {
        switch self {
        case .sunshine: return needs == nil ? nil : "it needs macOS 14.2 or later"
        case .metalVulkan: return Platform.isIntel ? MetalVulkan.macNeedsHere : nil
        default: return nil
        }
    }

    var listedHere: Bool { availableHere || needs != nil }

    var defaultsKey: String { "component.\(rawValue)" }

    static func isOn(_ component: Component) -> Bool {
        if !component.availableHere { return false }
        if component.tier == .required { return true }
        if component.tier == .beta { return false }
        return UserDefaults.standard.object(forKey: component.defaultsKey) as? Bool ?? (component.tier == .recommended)
    }

    var installerLimit: TimeInterval {
        switch self {
        case .visualCpp: return 3 * 60
        case .dotNet48: return 30 * 60
        default: return 10 * 60
        }
    }

    var runtime: RuntimeKind? {
        switch self {
        case .gptk: return .gptk
        case .staging: return .staging
        case .dxvk: return .dxvk
        case .metalSharp: return .arm64
        case .mach9: return .mach9
        case .d3dmetal4: return .x64
        case .ferryWine: return .ferry
        case .metalVR: return .metalvr
        case .sunshine: return .sunshine
        case .metalVulkan: return .metalvulkan
        default: return nil
        }
    }
}

enum SetupStep: Int, CaseIterable, Identifiable {
    case rosetta, gstreamer, sevenZip, gptk, staging, dxvk, arm64, mach9, libraries, stagingTemplate, gptkTemplate, arm64Template, mach9Template

    var id: Int { rawValue }

    var availableHere: Bool {
        switch self {
        case .rosetta: return !Platform.isIntel
        case .gptk, .gptkTemplate: return RuntimeKind.gptk.availableHere
        case .arm64, .arm64Template: return RuntimeKind.arm64.availableHere
        case .mach9, .mach9Template: return RuntimeKind.mach9.availableHere
        default: return true
        }
    }

    var title: String {
        switch self {
        case .rosetta: return String(localized: "Rosetta 2")
        case .gstreamer: return String(localized: "GStreamer")
        case .sevenZip: return String(localized: "7-Zip")
        case .gptk: return String(localized: "Game Porting Toolkit (D3DMetal)")
        case .staging: return String(localized: "Wine Staging")
        case .dxvk: return String(localized: "DXVK")
        case .arm64: return String(localized: "MetalSharp Wine (no Rosetta)")
        case .mach9: return String(localized: "Mach9 Wine (no Rosetta)")
        case .libraries: return String(localized: "Download Windows libraries")
        case .gptkTemplate: return String(localized: "Windows environment for D3DMetal")
        case .stagingTemplate: return String(localized: "Windows environment for Wine Staging")
        case .arm64Template: return String(localized: "Windows environment for Mullion")
        case .mach9Template: return String(localized: "Windows environment for Mach9")
        }
    }

    var detail: String {
        switch self {
        case .rosetta: return String(localized: "Lets Apple silicon run Windows' Intel code")
        case .gstreamer: return String(localized: "Video cutscenes for Wine Staging games (asks for your password)")
        case .sevenZip: return String(localized: "Faster unpacking for games that come as archives, including multi-part ones")
        case .gptk: return String(localized: "DirectX 11/12 → Metal, for modern 64-bit games")
        case .staging: return String(localized: "32-bit games, older DirectX, OpenGL")
        case .dxvk: return "DirectX 10/11 → Vulkan → Metal"
        case .arm64: return String(localized: "Native Apple-silicon Wine with Mullion (DXMT); doesn't need Rosetta")
        case .mach9: return String(localized: "DirectX 9 → Metal (mtld3d) and DirectX 10–12 → Metal (DXMT, vkd3d-proton); doesn't need Rosetta")
        case .libraries:
            let names: [(Component, String)] = [(.visualCpp, "Visual C++ 2005–2022"), (.directX, "DirectX 2010"),
                (.shaderCompiler, String(localized: "its shader compiler")), (.dotNet48, ".NET Framework 2.0–4.8"), (.dotNetModern, ".NET 6 and 8"),
                (.xna, "XNA 4.0"), (.openAL, "OpenAL"), (.physX, "PhysX"), (.lav, String(localized: "LAV video codecs"))]
            let ticked = ListFormatter.localizedString(byJoining: names.filter { Component.isOn($0.0) }.map(\.1))
            return String(localized: "\(ticked). Installed into each Windows environment below.")
        case .gptkTemplate: return String(localized: "64-bit Visual C++ (copied from Wine Staging's), the shader compiler and fonts")
        case .stagingTemplate:
            return Component.isOn(.dotNet48) ? String(localized: "Every library and font, plus DXVK, so new games and apps start instantly (.NET takes several minutes)")
                : String(localized: "Every library and font, plus DXVK, so new games and apps start instantly")
        case .arm64Template: return String(localized: "Every library and font, including the 32-bit ones (macOS 26.4 and later)")
        case .mach9Template: return String(localized: "Every library and font, 32- and 64-bit, for DirectX 9–12 games on Metal")
        }
    }
}

enum StepState { case pending, running, done, failed, skipped, off }

enum TemplateUpdate: Equatable {
    case refresh, rebuild

    static func decide(marker: String?, newAsset: String?, librarySet: Int) -> TemplateUpdate {
        let parts = (marker ?? "").split(separator: " ").map(String.init)
        guard let libs = parts.last(where: { $0.hasPrefix("libs") }), libs == "libs\(librarySet)" else { return .rebuild }
        func type(_ name: String?) -> String? {
            guard let n = name?.lowercased(), !n.isEmpty else { return nil }
            return n.hasSuffix(".zip") ? "zip" : n.contains(".tar") ? "tar" : nil
        }
        if let old = parts.dropFirst().compactMap({ type($0) }).first, let new = type(newAsset), old != new { return .rebuild }
        return .refresh
    }
    static func isCurrent(marker: String?, asset: String, librarySet: Int) -> Bool {
        let parts = (marker ?? "").split(separator: " ").map(String.init)
        return parts.contains(asset) && parts.contains("libs\(librarySet)")
    }
}

enum Mullion32 {
    static func lacks32Bit(_ prefix: URL) -> Bool {
        let fm = FileManager.default
        return fm.exists(prefix.appendingPathComponent("system.reg"))
            && !fm.isDirectory(prefix.appendingPathComponent("drive_c/windows/syswow64"))
    }

    static func moveAsideIfLacks32Bit(_ prefix: URL, now: Date = Date()) throws -> URL? {
        guard lacks32Bit(prefix) else { return nil }
        let fm = FileManager.default
        let day = ISO8601DateFormatter.string(from: now, timeZone: .current, formatOptions: [.withFullDate])
        let parent = prefix.deletingLastPathComponent()
        var aside = parent.appendingPathComponent("Old Windows environment \(day)", isDirectory: true)
        var n = 2
        while fm.exists(aside) {
            aside = parent.appendingPathComponent("Old Windows environment \(day) (\(n))", isDirectory: true)
            n += 1
        }
        try fm.moveItem(at: prefix, to: aside)
        return aside
    }
}

enum EngineUpdateGate {
    static func refusal(running: Bool, preparing: Bool) -> String? {
        if running { return String(localized: "Quit the games and apps running in Ferry first, then update. Updating Wine underneath a running program can crash it.") }
        if preparing { return String(localized: "Wait until the games and apps getting ready in Ferry have started, then update. Updating Wine while one is being set up can break its Windows environment.") }
        return nil
    }

    static func sunshineRefusal(updates: [RuntimeKind], sunshineOpen: Bool) -> String? {
        updates.contains(.sunshine) && sunshineOpen
            ? String(localized: "Quit Sunshine first: Settings ▸ Streaming ▸ Quit Sunshine. Then try again.") : nil
    }

    static func startRefusal(updating: Bool) -> String? {
        updating ? String(localized: "Ferry is installing updates. It can start once they finish.") : nil
    }

    static func swapRefusal(othersUsingEngine: Int) -> String? {
        othersUsingEngine == 0 ? nil
            : String(localized: "MetalSharp Wine has to be updated before it can run 32-bit programs. Quit the games and apps using Mullion first, then try again. Updating Wine underneath a running program can crash it.")
    }
}

enum UpdateCheck: Equatable {
    case checked, nothingInstalled, unreachable

    static func result(enginesInstalled: Int, enginesReached: Bool, ferryReached: Bool) -> UpdateCheck {
        if enginesInstalled == 0 { return ferryReached ? .nothingInstalled : .unreachable }
        return enginesReached ? .checked : .unreachable
    }
}

enum StartBlocker {
    static var ferryEngineMissing: String {
        String(localized: "Ferry's Wine Engine (beta) isn't installed. Install it in Settings ▸ Components, or set Translation to another engine.")
    }

    static func linuxEngineMissing(_ name: String) -> String {
        String(localized: "\(name) is set to Anti-cheat (Linux engine), which needs MetalSharp Wine 11.12 or later. Update Mullion in Settings ▸ Engines, or turn the setting off in \(name)'s settings.")
    }

    static func rosettaMissing(_ engine: EngineID) -> String {
        String(localized: "Rosetta 2 isn't installed, and \(engine.short) needs it. Open Ferry ▸ Settings ▸ System and click Install Rosetta, or set Translation to Mullion, which doesn't need Rosetta.")
    }

    static func d3dmetal32Bit(_ name: String) -> String {
        String(localized: "D3DMetal only runs 64-bit programs, and \(name) is 32-bit. In its settings, set Translation to DXVK, WineD3D or Mullion.")
    }

    static func mach9Unavailable(_ name: String) -> String {
        String(localized: "Mach9 needs macOS 26.4 or later. In \(name)'s settings, set Translation to Auto.")
    }

    static var mullion32Bit: String {
        String(localized: "MetalSharp Wine runs 32-bit programs only on macOS 26.4 or later. Set Translation to DXVK or WineD3D.")
    }

    static func of(name: String, engine: EngineID, kind: RuntimeKind, installed: Bool, canRun: Bool, rosetta: Bool,
                   mach9Available: Bool, linuxEngine: Bool, hasLinuxEngine: Bool) -> String? {
        if linuxEngine { return installed && !hasLinuxEngine ? linuxEngineMissing(name) : nil }
        if kind.needsRosetta && !rosetta { return rosettaMissing(engine) }
        if engine == .d3dmetal && !canRun { return d3dmetal32Bit(name) }
        if engine == .mach9 && !mach9Available { return mach9Unavailable(name) }
        if engine == .mullion && !canRun { return mullion32Bit }
        return kind == .ferry && !installed ? ferryEngineMissing : nil
    }
}

enum RefreshAttempts {
    static let limit = 2

    private static func parse(_ stored: String?) -> (version: String, count: Int)? {
        let parts = (stored ?? "").split(separator: " ")
        guard parts.count == 2, let n = Int(parts[1]) else { return nil }
        return (String(parts[0]), n)
    }

    static func mayRetry(_ stored: String?, version: String) -> Bool {
        guard let s = parse(stored), s.version == version else { return true }
        return s.count < limit
    }

    static func isLastTry(_ stored: String?, version: String) -> Bool { !mayRetry(stored, version: version) }

    static func started(_ stored: String?, version: String, byUser: Bool = false) -> String {
        guard !byUser, let s = parse(stored), s.version == version else { return "\(version) 1" }
        return "\(version) \(s.count + 1)"
    }
}

enum LibraryGaps {
    static let fileName = ".ferry-missing"
    static let retriedFileName = ".ferry-retried"

    static func parse(_ text: String?) -> [String] { (text ?? "").split(separator: " ").map(String.init) }

    static func updated(_ existing: String?, tried: Set<String>, failed: Set<String>) -> String {
        Set(parse(existing)).subtracting(tried).union(failed).sorted().joined(separator: " ")
    }

    static func retried(_ record: String?, version: String) -> [String] {
        let parts = parse(record)
        guard parts.first == version else { return [] }
        return Array(parts.dropFirst())
    }

    static func markTried(_ files: [String], retried record: String?, version: String) -> String {
        var all = retried(record, version: version)
        for f in files where !all.contains(f) { all.append(f) }
        return ([version] + all).joined(separator: " ")
    }

    static func retryPlan(gaps: [String], retried record: String?, version: String) -> (toTry: [String], record: String) {
        let done = retried(record, version: version)
        let toTry = gaps.filter { !done.contains($0) }
        return (toTry, markTried(toTry, retried: record, version: version))
    }

    static let visualCppRuntimes: [(folder: String, dlls: [String], installer: String)] = [
        ("syswow64", ["msvcp100", "msvcr100"], "vcredist_2010.x86.exe"),
        ("system32", ["msvcp100", "msvcr100"], "vcredist_2010.x64.exe"),
        ("syswow64", ["msvcp110", "msvcr110"], "vcredist_2012.x86.exe"),
        ("system32", ["msvcp110", "msvcr110"], "vcredist_2012.x64.exe"),
        ("syswow64", ["msvcp120", "msvcr120"], "vcredist_2013.x86.exe"),
        ("system32", ["msvcp120", "msvcr120"], "vcredist_2013.x64.exe"),
        ("syswow64", ["msvcp140", "vcruntime140"], "vc_redist_2015-2022.x86.exe"),
        ("system32", ["msvcp140", "vcruntime140", "vcruntime140_1"], "vc_redist_2015-2022.x64.exe"),
    ]

    static func isWineBuiltin(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 0x40 + 20), head.count > 0x40 else { return false }
        let marker = head.dropFirst(0x40)
        return marker.starts(with: Data("Wine builtin DLL".utf8)) || marker.starts(with: Data("Wine placeholder DLL".utf8))
    }

    static func visualCppGaps(windows: URL, ticked: Bool) -> [String] {
        guard ticked else { return [] }
        var isDir: ObjCBool = false
        return visualCppRuntimes.filter { runtime in
            let folder = windows.appendingPathComponent(runtime.folder)
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { return false }
            return runtime.dlls.allSatisfy { dll in
                let file = folder.appendingPathComponent(dll + ".dll")
                return !FileManager.default.fileExists(atPath: file.path) || isWineBuiltin(file)
            }
        }.map(\.installer)
    }
}
