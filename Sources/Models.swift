import Foundation

enum PEArch: String, Codable {
    case x86, x64, arm64, unknown

    var label: String {
        switch self {
        case .x86: return String(localized: "32-bit")
        case .x64: return String(localized: "64-bit")
        case .arm64: return "ARM64"
        case .unknown: return String(localized: "unknown arch")
        }
    }
}

enum GraphicsAPI: String, Codable {
    case dx12, dx11, dx10, dx9, dx8, vulkan, opengl, unknown

    var label: String {
        switch self {
        case .dx12: return "DirectX 12"
        case .dx11: return "DirectX 11"
        case .dx10: return "DirectX 10"
        case .dx9: return "DirectX 9"
        case .dx8: return "DirectX 8"
        case .vulkan: return "Vulkan"
        case .opengl: return "OpenGL"
        case .unknown: return String(localized: "Graphics unknown")
        }
    }

    var hasDX9Fallback: Bool { self == .dx10 || self == .dx11 }
}

enum RuntimeKind: String, CaseIterable, Codable, Identifiable {
    case gptk, staging, dxvk, arm64, mach9
    case x64
    case ferry
    case metalvr
    case sunshine
    case metalvulkan

    var id: String { rawValue }

    var hasEnvironment: Bool { ![.dxvk, .metalvr, .sunshine, .metalvulkan].contains(self) }

    var environmentFolder: String { "windows-\(rawValue)" }

    var title: String {
        switch self {
        case .gptk: return String(localized: "Game Porting Toolkit (D3DMetal)")
        case .staging: return "Wine Staging"
        case .dxvk: return "DXVK for macOS"
        case .arm64: return String(localized: "MetalSharp Wine (no Rosetta)")
        case .mach9: return String(localized: "Mach9 Wine (no Rosetta)")
        case .x64: return String(localized: "MetalSharp Wine x86_64 (D3DMetal 4, beta)")
        case .ferry: return String(localized: "Ferry's Wine Engine (beta)")
        case .metalvr: return String(localized: "MetalVR (VR headsets, beta)")
        case .sunshine: return String(localized: "Sunshine (play on another screen)")
        case .metalvulkan: return String(localized: "MetalVulkan (DirectX 12 and newer Vulkan)")
        }
    }

    nonisolated(unsafe) static var d3dmetalWine: RuntimeKind = .gptk

    var needsRosetta: Bool { ![.arm64, .mach9, .metalvr, .sunshine, .metalvulkan].contains(self) }

    var supports32bit: Bool {
        self == .staging || self == .ferry || self == .mach9 || self == .x64 || (self == .arm64 && Platform.metalSharpRuns32bit)
    }

    var availableHere: Bool {
        if self == .sunshine { return Sunshine.availableHere }
        if self == .metalvulkan { return Platform.isIntel }
        if Platform.isIntel { return self == .staging || self == .dxvk || self == .ferry }
        return self != .mach9 || Platform.mach9Available
    }

    var blurb: String {
        switch self {
        case .gptk: return String(localized: "Apple's DirectX 11/12 → Metal translator on Apple's Game Porting Toolkit Wine. Fastest for modern 64-bit games.")
        case .staging: return String(localized: "Latest WineHQ build with extra patches. Runs 32- and 64-bit programs, older DirectX and OpenGL.")
        case .dxvk: return String(localized: "DirectX 10/11 → Vulkan → Metal. Used with Wine Staging when D3DMetal can't run a game.")
        case .arm64: return String(localized: "A native Apple-silicon Wine that runs game code through FEX instead of Rosetta, with Mullion (a DXMT fork) for DirectX 10/11/12 → Metal and an OpenGL-on-Metal layer for older games. Runs 32-bit programs on macOS 26.4 and later.")
        case .x64: return String(localized: "MetalSharp's Intel build of Wine 11 with Apple's D3DMetal inside: Game Porting Toolkit 4's D3DMetal on macOS 27 and later, 3.0's before. Runs through Rosetta. When installed, the D3DMetal engine uses it instead of the Game Porting Toolkit's Wine 7.7.")
        case .ferry: return String(localized: "Ferry's own build of Wine Staging, with Ferry's fixes: 4 GB of memory for 32-bit games, its own Vulkan driver (nothing else to install), Steam's sign-in window and Windows programs' menus in the Mac menu bar; from 11.23-ferry2 also the EA app's and Battle.net's sign-in pages, Fast synchronization (MSync), the Mac's own Open and Save panels and Mac notifications. Draws DirectX 10/11 with DXVK and everything else with WineD3D. Runs through Rosetta on Apple silicon. Beta.")
        case .metalvr: return String(localized: "An open-source OpenXR runtime and server for Apple-silicon Macs that show PC VR games running on Mullion in a headset: a Meta Quest (streamed with ALVR), an Oculus Rift, a Vive, a Valve Index or a PlayStation VR2. Used only by games where VR (Beta) is turned on. A beta: it hasn't been tried with every headset.")
        case .sunshine: return String(localized: "LizardByte's open-source game-stream host. Streams this Mac's screen to Moonlight on a phone, tablet or TV and passes back its touch, keyboard and mouse. Each game in your library is listed in Moonlight; set it up in Settings ▸ Streaming.")
        case .metalvulkan: return String(localized: "Runs DirectX 12 games, and Vulkan games that need more than the built-in MoltenVK, on Ferry's Wine Engine (beta): MetalVulkan's vkd3d-proton and its MoltenVK, from MetalVulkan's own releases (about 22 MB), checked against their checksums. For Intel Macs with AMD graphics that support Metal 3, on macOS 15 or later. Not yet tried on a real Intel Mac.")
        case .mach9: return String(localized: "A native Apple-silicon Wine made for launchers: FEX instead of Rosetta, mtld3d for DirectX 9 → Metal, DXMT for DirectX 10/11 → Metal and vkd3d-proton for DirectX 12. Picks the right one per game by itself. macOS 26.4 and later.")
        }
    }

    var repo: String {
        switch self {
        case .gptk: return "Gcenx/game-porting-toolkit"
        case .staging: return "Gcenx/macOS_Wine_builds"
        case .dxvk: return "Gcenx/DXVK-macOS"
        case .arm64: return "metalsharp/MetalSharp-Wine"
        case .mach9: return "athei/mach9"
        case .x64: return "metalsharp/MetalSharp-Wine"
        case .ferry: return "rhyvo/ferry-wine"
        case .metalvr: return MetalVR.repo
        case .sunshine: return Sunshine.repo
        case .metalvulkan: return MetalVulkan.repo
        }
    }

    func matches(_ assetName: String) -> Bool {
        let n = assetName.lowercased()
        switch self {
        case .gptk: return n.hasSuffix(".tar.xz")
        case .staging: return n.hasPrefix("wine-staging-") && (n.hasSuffix("osx64.tar.xz") || n.hasSuffix("macos-x64.tar.xz"))
        case .dxvk: return n.contains("dxvk") && !n.contains("async") && (n.hasSuffix(".tar.gz") || n.hasSuffix(".tar.xz"))
        case .arm64: return n.hasPrefix("metalsharp-wine") && n.hasSuffix("arm64.zip")
        case .mach9: return n.hasPrefix("wine-") && n.hasSuffix("-macos-arm64.tar.xz") && !n.contains("symbol") && !n.contains("debug")
        case .x64: return n.hasPrefix("metalsharp-wine") && n.hasSuffix("x86_64.zip")
        case .ferry: return n.hasPrefix("ferry-wine-") && n.hasSuffix("macos-x64.tar.xz")
        case .metalvr: return n.hasPrefix("metalvr-") && n.hasSuffix("-macos-arm64.tar.gz")
        case .sunshine: return n == (Platform.isIntel ? "sunshine-macos-x86_64.dmg" : "sunshine-macos-arm64.dmg")
        case .metalvulkan: return MetalVulkan.isPackage(n)
        }
    }
}

extension RuntimeKind {
    var reinstalledOnlyFromComponents: Bool { [.x64, .ferry, .metalvr, .sunshine, .metalvulkan].contains(self) }

    var serves: String? {
        switch self {
        case .sunshine: return String(localized: "Used by Settings ▸ Streaming.")
        case .metalvr: return String(localized: "Used by games with VR (Beta) turned on.")
        case .metalvulkan: return String(localized: "Used by DirectX 12 games, and Vulkan games set to MetalVulkan's MoltenVK, on Ferry's Wine Engine.")
        default: return nil
        }
    }

    func storageNote(users: [String]) -> String {
        let back = String(localized: "Ferry doesn't download it again by itself: to use it again, reinstall it from Settings ▸ Components.")
        if let serves { return sentences(serves, back) }
        if !users.isEmpty { return String(localized: "Used by \(users.joined(separator: ", ")).") }
        let unused = String(localized: "Not used by any program in your library. To remove it, use Settings ▸ Engines.")
        return reinstalledOnlyFromComponents ? sentences(unused, back) : unused
    }

    var removeHelp: String {
        reinstalledOnlyFromComponents ? String(localized: "Deletes it; to use it again, reinstall it from Settings ▸ Components.")
            : String(localized: "Deletes this engine; Ferry downloads it again if a game needs it.")
    }
}

enum EngineID: String, Codable, CaseIterable, Identifiable {
    case auto, d3dmetal, mach9, mullion, dxvk, wined3d
    case ferry

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Auto (best for this game)"
        case .d3dmetal: return "D3DMetal — DirectX 11/12 → Metal"
        case .mach9: return "Mach9 — DirectX 9–12 and Vulkan 1.4 → Metal, no Rosetta"
        case .mullion: return "Mullion (MetalSharp Wine) — DirectX and OpenGL 4.6 → Metal, no Rosetta"
        case .dxvk: return "Wine Staging + DXVK — DirectX 10/11 → Vulkan → Metal"
        case .wined3d: return "Wine Staging (WineD3D) — DirectX 9 and older, OpenGL 4.1, Vulkan → Metal"
        case .ferry: return "Ferry's Wine Engine (beta) — DirectX 11 and older, OpenGL → Metal"
        }
    }

    var shownTitle: String {
        switch self {
        case .auto: return String(localized: "Auto (best for this game)")
        case .d3dmetal: return String(localized: "D3DMetal — DirectX 11/12 → Metal")
        case .mach9: return String(localized: "Mach9 — DirectX 9–12 and Vulkan 1.4 → Metal, no Rosetta")
        case .mullion: return String(localized: "Mullion (MetalSharp Wine) — DirectX and OpenGL 4.6 → Metal, no Rosetta")
        case .dxvk: return String(localized: "Wine Staging + DXVK — DirectX 10/11 → Vulkan → Metal")
        case .wined3d: return String(localized: "Wine Staging (WineD3D) — DirectX 9 and older, OpenGL 4.1, Vulkan → Metal")
        case .ferry: return String(localized: "Ferry's Wine Engine (beta) — DirectX 11 and older, OpenGL → Metal")
        }
    }

    var short: String {
        switch self {
        case .auto: return "Auto"
        case .d3dmetal: return "D3DMetal"
        case .mach9: return "Mach9"
        case .mullion: return "Mullion"
        case .dxvk: return "DXVK"
        case .wined3d: return "WineD3D"
        case .ferry: return "Ferry's Wine"
        }
    }

    static var offered: [EngineID] { Platform.isIntel ? [.auto, .dxvk, .wined3d, .ferry] : allCases }

    var offeredHere: Bool { Self.offered.contains(self) }

    var runtime: RuntimeKind {
        switch self {
        case .auto, .d3dmetal: return RuntimeKind.d3dmetalWine
        case .mullion: return .arm64
        case .mach9: return .mach9
        case .dxvk, .wined3d: return .staging
        case .ferry: return .ferry
        }
    }

    func stagingPath(drawing graphics: GraphicsAPI) -> EngineID {
        guard self == .ferry else { return self }
        return graphics == .dx10 || graphics == .dx11 ? .dxvk : .wined3d
    }
}

enum VSyncHelper {
    enum Missing: Equatable {
        case folderName, wineDXGI, enginePath
        var needsText: String {
            switch self {
            case .folderName: return SettingsCatalog.vsyncFolderNeedsText
            case .wineDXGI: return SettingsCatalog.vsyncWineDXGINeedsText
            case .enginePath: return SettingsCatalog.vsyncEnginePathNeedsText
            }
        }
    }

    static let maxTail = "\\x86_64-windows\\dxgi.dll".utf16.count

    static func wineLib(wine: URL?, arch: PEArch, exists: (URL) -> Bool) -> String? {
        guard let wine, !wineLibTooLong(wine: wine) else { return nil }
        let lib = libFolder(wine)
        return exists(lib.appendingPathComponent("\(arch == .x86 ? "i386" : "x86_64")-windows/dxgi.dll")) ? windowsPath(lib) : nil
    }

    static func wineLibTooLong(wine: URL?) -> Bool {
        wine.map { windowsPath(libFolder($0)).utf16.count + maxTail >= 260 } ?? false
    }
    private static func libFolder(_ wine: URL) -> URL {
        wine.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("lib/wine")
    }
    private static func windowsPath(_ u: URL) -> String { "Z:" + u.path.replacingOccurrences(of: "/", with: "\\") }

    static func overrideKeys(folder: URL, prefix: URL) -> [String]? {
        guard folderNameWorks(folder, prefix: prefix) else { return nil }
        let driveC = prefix.appendingPathComponent("drive_c").path, driveCFile = fileID(driveC)
        func isDriveC(_ path: String) -> Bool { path == driveC || driveCFile != nil && fileID(path) == driveCFile }
        func key(_ drive: String, _ path: Substring) -> String? {
            isPlain(path) ? drive + path.replacingOccurrences(of: "/", with: "\\") + "\\dxgi" : nil
        }
        func keys(_ path: String) -> [String?] {
            var above = path[...]
            while !above.isEmpty && !isDriveC(String(above)) { above = above[..<(above.lastIndex(of: "/") ?? above.startIndex)] }
            return (above.isEmpty ? [] : [key("C:", path[above.endIndex...])]) + [key("Z:", path[...])]
        }
        var all: [String] = []
        for case let k? in keys(collapsed(folder.path)) + (realPath(folder.path).map(keys) ?? []) where !all.contains(k) { all.append(k) }
        return all
    }

    static func folderNameWorks(_ folder: URL, prefix: URL) -> Bool {
        let path = collapsed(folder.path), driveC = prefix.appendingPathComponent("drive_c", isDirectory: true).path
        return isPlain(path == driveC || path.hasPrefix(driveC + "/") ? path.dropFirst(driveC.count) : path[...])
    }
    private static func isPlain(_ path: Substring) -> Bool {
        path.unicodeScalars.allSatisfy { (0x20..<0x7F).contains($0.value) && !"\\*?\"<>|".unicodeScalars.contains($0) }
    }
    private static func collapsed(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/") where part != "." {
            if part == ".." { _ = parts.popLast() } else { parts.append(part) }
        }
        return "/" + parts.joined(separator: "/")
    }

    private static func fileID(_ path: String) -> [UInt64]? {
        var s = stat()
        return stat(path, &s) == 0 ? [UInt64(bitPattern: Int64(s.st_dev)), UInt64(s.st_ino)] : nil
    }
    private static func realPath(_ path: String) -> String? {
        guard let p = realpath(path, nil) else { return nil }
        defer { free(p) }
        return String(cString: p)
    }

    static func registryChange(wanted: [String], others: [String], userReg: String) -> (lines: [String]?, record: [String]) {
        func escaped(_ key: String) -> String { key.replacingOccurrences(of: "\\", with: "\\\\") }
        let section = userReg.lowercased().split(whereSeparator: \.isNewline)
            .drop { !$0.hasPrefix("[software\\\\wine\\\\dlloverrides]") }.dropFirst().prefix { !$0.hasPrefix("[") }
        let set = Set(section)
        func present(_ key: String) -> Bool { set.contains("\"\(escaped(key))\"=\"native,builtin\"".lowercased()[...]) }
        let wantedLower = Set(wanted.map { $0.lowercased() })
        var stale: [String] = []
        for key in others where !wantedLower.contains(key.lowercased()) && present(key)
            && !stale.contains(where: { $0.lowercased() == key.lowercased() }) { stale.append(key) }
        let missing = wanted.filter { !present($0) }
        let lines = missing.isEmpty && stale.isEmpty ? nil : ["[HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides]"]
            + missing.map { "\"\(escaped($0))\"=\"native,builtin\"" } + stale.map { "\"\(escaped($0))\"=-" } + [""]
        return (lines, wanted + stale)
    }

    static func names(path: EngineID, graphics: GraphicsAPI, dxgiReady: @autoclosure () -> Bool) -> [String] {
        switch path {
        case .d3dmetal: return [.dx10, .dx11, .unknown].contains(graphics) ? ["d3d11"] : []
        case .wined3d, .auto: return [.dx10, .dx11, .dx12, .unknown].contains(graphics) && dxgiReady() ? ["dxgi"] : []
        default: return []
        }
    }
}

struct GameSettings: Codable, Equatable {
    var engine: EngineID = .auto
    var windowsVersion: String = "win10"
    var retina: Bool = false
    var uiScale: Int = 0
    var gameMode: Int = 0
    var fastSync: Bool = true
    var metalHUD: Bool = false
    var metalFX: Bool = false
    var mullionDLSS: Bool = false
    var advertiseAVX: Bool = true
    var arguments: String = ""
    var extraEnv: String = ""
    var commandIsCtrl: Bool = false
    var optionIsAlt: Bool = false
    var captureFullscreen: Bool = false
    var wined3dVulkan: Bool = false
    var openGLBackingStore: Bool = false
    var wined3dSingleThread: Bool = false
    var metalSharpBackend: String = ""
    var metalSharpOpenGL: String = ""
    var mullionVulkan: String = ""
    var mullionRosetta: Bool = false
    var mach9Direct3D: String = ""
    var mach9D3D8Metal: Bool = false
    var ferryVulkanDriver: String = ""
    var ferryVKD3D: Bool = true
    var maxTessellation: Int = 0
    var reportMultiplyAdd: Bool = false
    var reportAllDX9Features: Bool = false
    var useDX9: Bool = false
    var fullMemory32: Bool = true
    var windowsMenusInMenuBar: Bool = true
    var macFullScreenButton: Bool = true
    var fpsLimit: Int = 0
    var vsync: Bool = true
    var reportNVIDIA: Bool = false { didSet { if !reportNVIDIA { hideROV = false } } }
    var hideROV: Bool = false { didSet { if hideROV { reportNVIDIA = true } } }
    var dxvkD3D9: Bool = false
    var dxvkVideoMemory: Int = 0
    var drawCopies: Bool? = nil
    var dxvkBeta: Bool = false
    var cncDdraw: Bool = false
    var dgVoodoo: Bool = false
    var dxmtUpstream: Bool = false
    var nativeDirectMusic: Bool = false
    var nativeDirectPlay: Bool = false
    var windowsLanguage: String = ""
    var playStationPads: String = ""
    static let windowsLanguages: [(code: String, name: String)] = [
        ("ja_JP", english("Japanese")), ("zh_CN", english("Chinese (Simplified)")), ("zh_TW", english("Chinese (Traditional)")),
        ("ko_KR", english("Korean")), ("ru_RU", english("Russian")), ("pl_PL", english("Polish")), ("en_US", english("English (US)")),
    ]
    var nativeXAudio2: Bool = true
    var webView2: Bool = false
    var showOnDiscord: Bool = true
    var explorerFileDialogs: Bool = true
    var macFilePanels: Bool = true
    var macNotifications: Bool = true
    var linuxEngine: Bool = false
    var vrMetalVR: Bool = false
    var vrHeadset: String = "alvr"
    var vrHeadsetName: String = ""

    static func defaults() -> GameSettings {
        let d = UserDefaults.standard
        var s = GameSettings()
        s.fastSync = d.object(forKey: "defaultFastSync") as? Bool ?? true
        s.advertiseAVX = d.object(forKey: "defaultAVX") as? Bool ?? true
        s.retina = d.object(forKey: "defaultRetina") as? Bool ?? false
        s.metalFX = d.object(forKey: "defaultMetalFX") as? Bool ?? false
        s.commandIsCtrl = d.object(forKey: "defaultCommandIsCtrl") as? Bool ?? false
        s.vsync = d.object(forKey: "defaultVSync") as? Bool ?? true
        return s
    }
}

extension GameSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GameSettings()
        engine = (try? c.decodeIfPresent(EngineID.self, forKey: .engine)) ?? d.engine
        windowsVersion = (try? c.decodeIfPresent(String.self, forKey: .windowsVersion)) ?? d.windowsVersion
        retina = (try? c.decodeIfPresent(Bool.self, forKey: .retina)) ?? d.retina
        uiScale = (try? c.decodeIfPresent(Int.self, forKey: .uiScale)) ?? d.uiScale
        gameMode = (try? c.decodeIfPresent(Int.self, forKey: .gameMode)) ?? d.gameMode
        fastSync = (try? c.decodeIfPresent(Bool.self, forKey: .fastSync)) ?? d.fastSync
        metalHUD = (try? c.decodeIfPresent(Bool.self, forKey: .metalHUD)) ?? d.metalHUD
        metalFX = (try? c.decodeIfPresent(Bool.self, forKey: .metalFX)) ?? d.metalFX
        mullionDLSS = (try? c.decodeIfPresent(Bool.self, forKey: .mullionDLSS)) ?? d.mullionDLSS
        advertiseAVX = (try? c.decodeIfPresent(Bool.self, forKey: .advertiseAVX)) ?? d.advertiseAVX
        arguments = (try? c.decodeIfPresent(String.self, forKey: .arguments)) ?? d.arguments
        extraEnv = (try? c.decodeIfPresent(String.self, forKey: .extraEnv)) ?? d.extraEnv
        commandIsCtrl = (try? c.decodeIfPresent(Bool.self, forKey: .commandIsCtrl)) ?? d.commandIsCtrl
        optionIsAlt = (try? c.decodeIfPresent(Bool.self, forKey: .optionIsAlt)) ?? d.optionIsAlt
        captureFullscreen = (try? c.decodeIfPresent(Bool.self, forKey: .captureFullscreen)) ?? d.captureFullscreen
        wined3dVulkan = (try? c.decodeIfPresent(Bool.self, forKey: .wined3dVulkan)) ?? d.wined3dVulkan
        openGLBackingStore = (try? c.decodeIfPresent(Bool.self, forKey: .openGLBackingStore)) ?? d.openGLBackingStore
        wined3dSingleThread = (try? c.decodeIfPresent(Bool.self, forKey: .wined3dSingleThread)) ?? d.wined3dSingleThread
        metalSharpBackend = (try? c.decodeIfPresent(String.self, forKey: .metalSharpBackend)) ?? d.metalSharpBackend
        metalSharpOpenGL = (try? c.decodeIfPresent(String.self, forKey: .metalSharpOpenGL)) ?? d.metalSharpOpenGL
        mullionVulkan = (try? c.decodeIfPresent(String.self, forKey: .mullionVulkan)) ?? d.mullionVulkan
        mullionRosetta = (try? c.decodeIfPresent(Bool.self, forKey: .mullionRosetta)) ?? d.mullionRosetta
        mach9Direct3D = (try? c.decodeIfPresent(String.self, forKey: .mach9Direct3D)) ?? d.mach9Direct3D
        mach9D3D8Metal = (try? c.decodeIfPresent(Bool.self, forKey: .mach9D3D8Metal)) ?? d.mach9D3D8Metal
        ferryVulkanDriver = (try? c.decodeIfPresent(String.self, forKey: .ferryVulkanDriver)) ?? d.ferryVulkanDriver
        ferryVKD3D = (try? c.decodeIfPresent(Bool.self, forKey: .ferryVKD3D)) ?? d.ferryVKD3D
        reportMultiplyAdd = (try? c.decodeIfPresent(Bool.self, forKey: .reportMultiplyAdd)) ?? d.reportMultiplyAdd
        reportAllDX9Features = (try? c.decodeIfPresent(Bool.self, forKey: .reportAllDX9Features)) ?? d.reportAllDX9Features
        maxTessellation = (try? c.decodeIfPresent(Int.self, forKey: .maxTessellation)).flatMap { $0 }.map { $0 > 0 ? max(4, $0) : 0 } ?? d.maxTessellation
        useDX9 = (try? c.decodeIfPresent(Bool.self, forKey: .useDX9)) ?? d.useDX9
        fullMemory32 = (try? c.decodeIfPresent(Bool.self, forKey: .fullMemory32)) ?? d.fullMemory32
        windowsMenusInMenuBar = (try? c.decodeIfPresent(Bool.self, forKey: .windowsMenusInMenuBar)) ?? d.windowsMenusInMenuBar
        macFullScreenButton = (try? c.decodeIfPresent(Bool.self, forKey: .macFullScreenButton)) ?? d.macFullScreenButton
        fpsLimit = (try? c.decodeIfPresent(Int.self, forKey: .fpsLimit)) ?? d.fpsLimit
        vsync = (try? c.decodeIfPresent(Bool.self, forKey: .vsync)) ?? d.vsync
        hideROV = (try? c.decodeIfPresent(Bool.self, forKey: .hideROV)) ?? d.hideROV
        reportNVIDIA = (try? c.decodeIfPresent(Bool.self, forKey: .reportNVIDIA)) ?? hideROV
        dxvkD3D9 = (try? c.decodeIfPresent(Bool.self, forKey: .dxvkD3D9)) ?? d.dxvkD3D9
        dxvkVideoMemory = (try? c.decodeIfPresent(Int.self, forKey: .dxvkVideoMemory)) ?? d.dxvkVideoMemory
        drawCopies = (try? c.decodeIfPresent(Bool.self, forKey: .drawCopies)) ?? d.drawCopies
        dxvkBeta = (try? c.decodeIfPresent(Bool.self, forKey: .dxvkBeta)) ?? d.dxvkBeta
        cncDdraw = (try? c.decodeIfPresent(Bool.self, forKey: .cncDdraw)) ?? d.cncDdraw
        dgVoodoo = (try? c.decodeIfPresent(Bool.self, forKey: .dgVoodoo)) ?? d.dgVoodoo
        dxmtUpstream = (try? c.decodeIfPresent(Bool.self, forKey: .dxmtUpstream)) ?? d.dxmtUpstream
        nativeDirectMusic = (try? c.decodeIfPresent(Bool.self, forKey: .nativeDirectMusic)) ?? d.nativeDirectMusic
        nativeDirectPlay = (try? c.decodeIfPresent(Bool.self, forKey: .nativeDirectPlay)) ?? d.nativeDirectPlay
        windowsLanguage = (try? c.decodeIfPresent(String.self, forKey: .windowsLanguage)) ?? d.windowsLanguage
        playStationPads = (try? c.decodeIfPresent(String.self, forKey: .playStationPads)) ?? d.playStationPads
        showOnDiscord = (try? c.decodeIfPresent(Bool.self, forKey: .showOnDiscord)) ?? d.showOnDiscord
        explorerFileDialogs = (try? c.decodeIfPresent(Bool.self, forKey: .explorerFileDialogs)) ?? d.explorerFileDialogs
        macFilePanels = (try? c.decodeIfPresent(Bool.self, forKey: .macFilePanels)) ?? d.macFilePanels
        macNotifications = (try? c.decodeIfPresent(Bool.self, forKey: .macNotifications)) ?? d.macNotifications
        linuxEngine = (try? c.decodeIfPresent(Bool.self, forKey: .linuxEngine)) ?? d.linuxEngine
        webView2 = (try? c.decodeIfPresent(Bool.self, forKey: .webView2)) ?? d.webView2
        vrMetalVR = (try? c.decodeIfPresent(Bool.self, forKey: .vrMetalVR)) ?? d.vrMetalVR
        vrHeadset = (try? c.decodeIfPresent(String.self, forKey: .vrHeadset)) ?? d.vrHeadset
        vrHeadsetName = (try? c.decodeIfPresent(String.self, forKey: .vrHeadsetName)) ?? d.vrHeadsetName
        nativeXAudio2 = (try? c.decodeIfPresent(Bool.self, forKey: .nativeXAudio2)) ?? d.nativeXAudio2
    }
}

enum IconMode: String, Codable, CaseIterable, Identifiable {
    case auto, custom, standard
    var id: String { rawValue }

    func title(_ noun: String) -> String {
        switch self {
        case .auto: return String(localized: "From \(noun) files")
        case .custom: return String(localized: "Custom image")
        case .standard: return String(localized: "Default")
        }
    }
}

struct Game: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var exePath: String
    var arch: PEArch = .unknown
    var graphics: GraphicsAPI = .unknown
    var settings: GameSettings = GameSettings()
    var drawsWith: GraphicsAPI { settings.useDX9 && graphics.hasDX9Fallback ? .dx9 : graphics }
    var runtimesInstalled: [String] = []
    var applied: [String: String] = [:]
    var createdAt: Date = Date()
    var lastPlayed: Date? = nil
    var sharedWith: UUID? = nil
    var cncDdrawPlaced: String? = nil
    var dxvkD3D9Placed: String? = nil
    var hideROVPlaced: String? = nil
    var drawCopiesPlaced: String? = nil
    var vsyncPlaced: [String] = []
    var dxgiRegistryKeys: [String] = []
    var placedFiles: [String: [String]] = [:]
    var placedHashes: [String: String] = [:]
    var rovSeen: Bool = false
    var rovWatchLaunches: Int = 0
    var stallPrompted: Bool = false
    var learnedTessellation: Int? = nil
    var iconMode: IconMode = .auto
    var framework: String? = nil
    var mods: [InstalledMod] = []
}

extension Game {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        exePath = try c.decode(String.self, forKey: .exePath)
        arch = (try? c.decodeIfPresent(PEArch.self, forKey: .arch)) ?? .unknown
        graphics = (try? c.decodeIfPresent(GraphicsAPI.self, forKey: .graphics)) ?? .unknown
        settings = (try? c.decodeIfPresent(GameSettings.self, forKey: .settings)) ?? GameSettings()
        runtimesInstalled = (try? c.decodeIfPresent([String].self, forKey: .runtimesInstalled)) ?? []
        applied = (try? c.decodeIfPresent([String: String].self, forKey: .applied)) ?? [:]
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        lastPlayed = try? c.decodeIfPresent(Date.self, forKey: .lastPlayed)
        sharedWith = try? c.decodeIfPresent(UUID.self, forKey: .sharedWith)
        cncDdrawPlaced = try? c.decodeIfPresent(String.self, forKey: .cncDdrawPlaced)
        dxvkD3D9Placed = try? c.decodeIfPresent(String.self, forKey: .dxvkD3D9Placed)
        hideROVPlaced = try? c.decodeIfPresent(String.self, forKey: .hideROVPlaced)
        drawCopiesPlaced = try? c.decodeIfPresent(String.self, forKey: .drawCopiesPlaced)
        vsyncPlaced = (try? c.decodeIfPresent([String].self, forKey: .vsyncPlaced)) ?? []
        dxgiRegistryKeys = (try? c.decodeIfPresent([String].self, forKey: .dxgiRegistryKeys)) ?? []
        placedFiles = (try? c.decodeIfPresent([String: [String]].self, forKey: .placedFiles)) ?? [:]
        placedHashes = (try? c.decodeIfPresent([String: String].self, forKey: .placedHashes)) ?? [:]
        rovSeen = (try? c.decodeIfPresent(Bool.self, forKey: .rovSeen)) ?? false
        rovWatchLaunches = (try? c.decodeIfPresent(Int.self, forKey: .rovWatchLaunches)) ?? 0
        stallPrompted = (try? c.decodeIfPresent(Bool.self, forKey: .stallPrompted)) ?? false
        learnedTessellation = (try? c.decodeIfPresent(Int.self, forKey: .learnedTessellation)).flatMap { $0 }.map { max(4, $0) }
        iconMode = (try? c.decodeIfPresent(IconMode.self, forKey: .iconMode)) ?? .auto
        framework = try? c.decodeIfPresent(String.self, forKey: .framework)
        mods = (try? c.decodeIfPresent(LossyList<InstalledMod>.self, forKey: .mods))?.items ?? []
    }
}

extension GameSettings {
    func windowsDPI(graphics: GraphicsAPI) -> Int {
        switch uiScale {
        case 100: return 96
        case 200: return 192
        default: return retina && graphics == .unknown ? 192 : 96
        }
    }

    var registrySignature: String {
        "\(windowsVersion)|\(retina)|\(commandIsCtrl)|\(optionIsAlt)|\(captureFullscreen)|\(openGLBackingStore)"
    }

    func registrySignature(kind: RuntimeKind) -> String {
        registrySignature + (kind == .ferry ? "|menus\(windowsMenusInMenuBar)" : "")
    }

    func macDriverLines(kind: RuntimeKind?) -> [String] {
        func yn(_ on: Bool) -> String { on ? "\"y\"" : "\"n\"" }
        return [
            "[HKEY_CURRENT_USER\\Software\\Wine\\Mac Driver]",
            "\"RetinaMode\"=\(yn(retina))",
            "\"LeftCommandIsCtrl\"=\(yn(commandIsCtrl))",
            "\"RightCommandIsCtrl\"=\(yn(commandIsCtrl))",
            "\"LeftOptionIsAlt\"=\(yn(optionIsAlt))",
            "\"RightOptionIsAlt\"=\(yn(optionIsAlt))",
            "\"CaptureDisplaysForFullscreen\"=\(yn(captureFullscreen))",
            "\"ForceOpenGLBackingStore\"=\(yn(openGLBackingStore))",
        ] + (kind == .ferry ? ["\"WindowsMenusInMenuBar\"=\(yn(windowsMenusInMenuBar))"] : [])
    }

    var fastSyncEnvironment: [String: String] {
        let v = fastSync ? "1" : "0"
        return ["WINEMSYNC": v, "WINEESYNC": v]
    }

    func ferryEngineEnvironment(engine: EngineID, arch: PEArch) -> [String: String] {
        engine == .ferry && arch == .x86 && fullMemory32 ? ["WINE_LARGE_ADDRESS_AWARE": "1"] : [:]
    }

    static let macFeaturesVersion = "11.23-ferry2"
    static func hasMacFeatures(_ ferryEngineVersion: String?) -> Bool {
        ferryEngineVersion.map { !EngineReleases.isNewer(macFeaturesVersion, than: $0) } ?? false
    }

    static let fullScreenClicksVersion = "11.23-ferry3"

    static let controllerEnvironment = ["SDL_JOYSTICK_HIDAPI_PS4_RUMBLE": "1", "SDL_JOYSTICK_HIDAPI_PS5_RUMBLE": "1"]

    func engineFeatureEnvironment(engine: EngineID, engineVersion: String?) -> [String: String] {
        var env = Self.controllerEnvironment
        if engine == .ferry && Self.hasMacFeatures(engineVersion) {
            if macFilePanels { env["FERRY_MAC_PANELS"] = "on" }
            if macNotifications { env["FERRY_MAC_NOTIFICATIONS"] = "on" }
        }
        return env
    }
}

enum ArgsText {
    static func options(_ text: String) -> [String] {
        var out: [String] = []
        for word in splitArguments(text) {
            let shown = word.contains(where: \.isWhitespace) || word.isEmpty ? "\"\(word)\"" : word
            if let first = word.first, "-+/".contains(first) || out.isEmpty {
                out.append(shown)
            } else {
                out[out.count - 1] += " " + shown
            }
        }
        return out
    }
}

enum EnvText {
    static func pairs(_ text: String) -> [(key: String, value: String)] {
        var out: [(key: String, value: String)] = []
        for line in text.split(whereSeparator: \.isNewline) {
            var current = ""
            for word in line.split(whereSeparator: { $0 == " " || $0 == "\t" }) {
                if startsPair(word), !current.isEmpty { add(current, to: &out); current = "" }
                current += current.isEmpty ? String(word) : " " + word
            }
            add(current, to: &out)
        }
        return out
    }

    static func text(_ pairs: [(key: String, value: String)]) -> String {
        pairs.filter { !$0.key.isEmpty }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
    }

    private static func startsPair(_ word: Substring) -> Bool {
        guard let eq = word.firstIndex(of: "="), eq != word.startIndex, !word.first!.isNumber else { return false }
        return word[..<eq].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private static func add(_ s: String, to out: inout [(key: String, value: String)]) {
        let parts = s.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty else { return }
        out.append((parts[0], parts[1]))
    }
}

extension GameSettings {
    func dxvkMemoryLimit(macGB: Int) -> Int? {
        switch dxvkVideoMemory {
        case 0: return macGB <= 8 ? 1024 : nil
        case ..<0: return nil
        default: return dxvkVideoMemory
        }
    }
}
