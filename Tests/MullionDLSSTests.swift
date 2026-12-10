import Foundation

func runMullionDLSSTests() {
    let fm = FileManager.default
    func launchEnv(_ folder: URL) -> URL { folder.appendingPathComponent(".metalsharp/launch.env") }
    func text(_ folder: URL) -> String? { try? String(contentsOf: launchEnv(folder), encoding: .utf8) }
    func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }

    for name in ["nvngx_dlss.dll", "NVNGX_DLSSD.DLL", "sl.interposer.dll"] {
        let d = tempDir(); make(d, ["game.exe", name])
        check(MullionDLSS.shipsDLSS(exe: d.appendingPathComponent("game.exe")), "ships DLSS: \(name)")
    }
    let plain = tempDir(); make(plain, ["game.exe", "nvngx_dlss.txt", ".hidden/nvngx_dlss.dll"])
    check(!MullionDLSS.shipsDLSS(exe: plain.appendingPathComponent("game.exe")), "no DLSS file (hidden folders skipped)")
    let deep = tempDir(); make(deep, ["bin/game.exe", "bin/1/2/3/4/5/6/7/8/nvngx_dlss.dll"])
    check(MullionDLSS.shipsDLSS(exe: deep.appendingPathComponent("bin/game.exe")), "found 8 folders down")
    let tooDeep = tempDir(); make(tooDeep, ["bin/game.exe", "bin/1/2/3/4/5/6/7/8/9/nvngx_dlss.dll"])
    check(!MullionDLSS.shipsDLSS(exe: tooDeep.appendingPathComponent("bin/game.exe")), "not 9 folders down")
    let beside = tempDir(); make(beside, ["bin/game.exe", "other/nvngx_dlss.dll"])
    check(!MullionDLSS.shipsDLSS(exe: beside.appendingPathComponent("bin/game.exe")), "a neighbouring folder isn't searched")
    let unreal = tempDir(); make(unreal, ["Proj/Binaries/Win64/Proj-Win64-Shipping.exe", "Engine/Plugins/Runtime/Nvidia/DLSS/Binaries/ThirdParty/Win64/nvngx_dlss.dll"])
    let unrealExe = unreal.appendingPathComponent("Proj/Binaries/Win64/Proj-Win64-Shipping.exe")
    check(MullionDLSS.searchRoot(exe: unrealExe).standardizedFileURL.path == unreal.standardizedFileURL.path, "Unreal: the game's folder")
    check(MullionDLSS.shipsDLSS(exe: unrealExe), "Unreal: DLSS under Engine/")
    let steam = tempDir(); make(steam, ["steamapps/common/Game/bin/x64/game.exe", "steamapps/common/Game/streamline/sl.interposer.dll", "steamapps/common/Other/nvngx_dlss.dll"])
    let steamExe = steam.appendingPathComponent("steamapps/common/Game/bin/x64/game.exe")
    check(MullionDLSS.searchRoot(exe: steamExe).lastPathComponent == "Game", "Steam: the game's folder")
    check(MullionDLSS.shipsDLSS(exe: steamExe), "Steam: DLSS elsewhere in the game's folder")
    let steamNone = tempDir(); make(steamNone, ["steamapps/common/Game/game.exe", "steamapps/common/Other/nvngx_dlss.dll"])
    check(!MullionDLSS.shipsDLSS(exe: steamNone.appendingPathComponent("steamapps/common/Game/game.exe")), "Steam: another game's DLSS doesn't count")

    check(MullionDLSS.route(graphicsBackend: nil) == "dxmt" && MullionDLSS.route(graphicsBackend: "") == "dxmt", "route: Mullion by default")
    for r in ["dxmt", "vkd3d", "dxvk"] { check(MullionDLSS.route(graphicsBackend: r) == r, "route: \(r)") }
    check(MullionDLSS.route(graphicsBackend: "wine") == nil && MullionDLSS.route(graphicsBackend: "d3dmetal") == nil, "route: none for WineD3D and D3DMetal")

    let dlss = tempDir(); make(dlss, ["game.exe", "nvngx_dlss.dll"])
    let dlssExe = dlss.appendingPathComponent("game.exe")
    var on = GameSettings(); on.mullionDLSS = true
    func wanted(_ s: GameSettings, _ e: EngineID = .mullion, linux: Bool = false, exe: URL = dlssExe, backend: String? = nil) -> String? {
        MullionDLSS.wantedRoute(settings: s, engine: e, linuxEngine: linux, exe: exe, graphicsBackend: backend)
    }
    check(wanted(on) == "dxmt", "wanted: on, Mullion, DLSS")
    check(wanted(GameSettings()) == nil, "wanted: setting off")
    check(wanted(on, exe: plain.appendingPathComponent("game.exe")) == nil, "wanted: no DLSS files")
    for e in EngineID.allCases where e != .mullion { check(wanted(on, e) == nil, "wanted: not on \(e)") }
    check(wanted(on, linux: true) == nil, "wanted: not on the Linux engine")
    check(wanted(on, backend: "wine") == nil, "wanted: not with WineD3D")
    check(GameSettings().mullionDLSS == false && GameSettings.defaults().mullionDLSS == false, "default stays off")
    let old = try? JSONDecoder().decode(GameSettings.self, from: Data(#"{"metalFX": true}"#.utf8))
    check(old?.mullionDLSS == false, "older saved settings decode with it off")

    var reasons: [String] = []
    var tuned = EngineAdvisor.tune(GameSettings(), engine: .d3dmetal, arch: .x64, graphics: .dx12, reasons: &reasons)
    check(tuned.metalFX && !tuned.mullionDLSS, "Analyzer: D3DMetal's switch on, Mullion's off")
    tuned.engine = .mullion
    let switched = tempDir(); make(switched, ["game.exe", "nvngx_dlss.dll"])
    let route = wanted(tuned, exe: switched.appendingPathComponent("game.exe"))
    check(route == nil && MullionDLSS.apply(folder: switched, route: route) == .none && !exists(switched.appendingPathComponent(".metalsharp")),
          "Analyzer's metalFX + a switch to Mullion: nothing written")
    for engine in EngineID.allCases {
        for graphics in [GraphicsAPI.dx9, .dx11, .dx12, .unknown] {
            var r: [String] = []
            check(!EngineAdvisor.tune(GameSettings(), engine: engine, arch: .x64, graphics: graphics, reasons: &r).mullionDLSS, "Analyzer never turns on \(engine)/\(graphics)")
        }
    }

    let g = tempDir(); make(g, ["game.exe", "nvngx_dlss.dll"])
    check(MullionDLSS.apply(folder: g, route: "dxmt") == .written(route: "dxmt"), "apply: written")
    check(text(g) == "\(MullionDLSS.marker)\n\(MullionDLSS.madeFolder)\nGRAPHICS_BACKEND=dxmt\n", "file: mark, made-folder note and route only")
    check(MullionDLSS.marker.hasPrefix("#") && MullionDLSS.madeFolder.hasPrefix("#"), "the notes are comments")
    check(MullionDLSS.apply(folder: g, route: "vkd3d") == .written(route: "vkd3d") && text(g)?.hasSuffix("GRAPHICS_BACKEND=vkd3d\n") == true,
          "apply: Ferry's own file follows the renderer")
    check(MullionDLSS.logLine(.written(route: "vkd3d"))?.contains("GRAPHICS_BACKEND=vkd3d") == true, "log: says it was set up")

    make(g, [".metalsharp/dlss"])
    check(MullionDLSS.apply(folder: g, route: nil) == .none, "apply off: nothing to say")
    check(!exists(launchEnv(g)) && !exists(g.appendingPathComponent(".metalsharp")), "off: file and Ferry's folder removed")
    check(MullionDLSS.logLine(.none) == nil, "log: nothing when there's nothing to do")
    let keep = tempDir()
    _ = MullionDLSS.apply(folder: keep, route: "dxmt")
    make(keep, [".metalsharp/trace"])
    _ = MullionDLSS.apply(folder: keep, route: nil)
    check(!exists(launchEnv(keep)) && exists(keep.appendingPathComponent(".metalsharp/trace")), "off: a folder with other files stays")
    check(MullionDLSS.apply(folder: tempDir(), route: nil) == .none, "off with no file: nothing")
    let theirsDir = tempDir(); make(theirsDir, [".metalsharp/"])
    check(MullionDLSS.apply(folder: theirsDir, route: "dxmt") == .written(route: "dxmt") && text(theirsDir) == "\(MullionDLSS.marker)\nGRAPHICS_BACKEND=dxmt\n",
          "existing folder: no made-folder note")
    _ = MullionDLSS.apply(folder: theirsDir, route: nil)
    check(!exists(launchEnv(theirsDir)) && exists(theirsDir.appendingPathComponent(".metalsharp")), "existing folder kept when off")

    let foreign = tempDir()
    make(foreign, [".metalsharp/"])
    let theirs = "GRAPHICS_BACKEND=vkd3d\nMTL_HUD_ENABLED=1\n"
    try? theirs.write(to: launchEnv(foreign), atomically: true, encoding: .utf8)
    check(MullionDLSS.apply(folder: foreign, route: "dxmt") == .foreign, "apply: foreign file left alone")
    check(text(foreign) == theirs, "foreign file unchanged when on")
    check(MullionDLSS.apply(folder: foreign, route: nil) == .none && text(foreign) == theirs, "foreign file kept when off")
    let foreignLine = MullionDLSS.logLine(.foreign)
    check(foreignLine?.hasPrefix(MullionDLSS.foreignNote) == true, "log: foreign file")
    let marked = tempDir(); make(marked, [".metalsharp/"])
    try? "GRAPHICS_BACKEND=dxmt\n\(MullionDLSS.marker)\n".write(to: launchEnv(marked), atomically: true, encoding: .utf8)
    check(MullionDLSS.apply(folder: marked, route: nil) == .none && text(marked) != nil, "the mark only counts on the first line")

    let locked = tempDir()
    try? fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
    if case .unwritable = MullionDLSS.apply(folder: locked, route: "dxmt") {} else { check(false, "apply: unwritable folder") }
    check(!exists(launchEnv(locked)), "unwritable: nothing written")
    check(MullionDLSS.logLine(.unwritable("denied"))?.hasPrefix(MullionDLSS.unwritableNote) == true, "log: unwritable folder")
    try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
    let lockedInside = tempDir(); make(lockedInside, [".metalsharp/"])
    let inner = lockedInside.appendingPathComponent(".metalsharp")
    try? fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: inner.path)
    if case .unwritable = MullionDLSS.apply(folder: lockedInside, route: "dxmt") {} else { check(false, "apply: unwritable .metalsharp") }
    check(exists(inner), "unwritable: a .metalsharp folder Ferry didn't make stays")
    try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: inner.path)

    let foreignFinding = LogDoctor.diagnose("\(foreignLine ?? "")\nwine: Unhandled page fault\n", next: .dxvk, engineHasFastSync: false)
    check(foreignFinding.contains { $0.id == "dlss-foreign" && $0.isNote && $0.fix == .none }, "log doctor: foreign launch.env")
    check(foreignFinding.contains { $0.id == "crash" }, "log doctor: a DLSS note doesn't hide the crash")
    let lockedFinding = LogDoctor.diagnose((MullionDLSS.logLine(.unwritable("Permission denied")) ?? "") + "\n", next: nil, engineHasFastSync: false)
    check(lockedFinding.first?.id == "dlss-unwritable" && lockedFinding.first?.isNote == true, "log doctor: unwritable folder")
    check(LogDoctor.diagnose((MullionDLSS.logLine(.written(route: "dxmt")) ?? "") + "\n", next: nil, engineHasFastSync: false).isEmpty,
          "log doctor: nothing to say when it was set up")

    for e in EngineID.allCases where e != .auto {
        let c = SettingContext.test(engine: e, graphics: .dx12)
        check(c.applies("metalFX") == [.d3dmetal, .mach9].contains(e), "metalFX shown on \(e): \(c.applies("metalFX"))")
        check(c.applies("mullionDLSS") == (e == .mullion), "mullionDLSS shown on \(e): \(c.applies("mullionDLSS"))")
    }
    var linux = SettingContext.test(engine: .mullion, graphics: .dx12)
    linux.settings.linuxEngine = true; linux.linuxEngineInstalled = true
    check(!linux.applies("mullionDLSS") && !linux.applies("metalFX"), "hidden on the Linux engine")
    let d3d = SettingContext.test(engine: .d3dmetal, graphics: .dx12), mach9 = SettingContext.test(engine: .mach9, graphics: .dx9)
    check(d3d.title("metalFX") == "DLSS via MetalFX"
          && d3d.info("metalFX") == "When DLSS is selected in the game's graphics options, D3DMetal upscales with Apple's MetalFX instead.", "D3DMetal unchanged")
    check(mach9.title("metalFX") == "MetalFX upscaling"
          && mach9.info("metalFX") == "Renders at 75% resolution and upscales with MetalFX for a higher frame rate.", "Mach9 unchanged")
    var mullion = SettingContext.test(engine: .mullion, graphics: .dx12)
    let info = mullion.info("mullionDLSS")
    check(mullion.title("mullionDLSS") == "DLSS via MetalFX" && info.contains("own graphics settings")
          && info.contains("Frame Generation, when the game offers them, with Mullion or VKD3D-Proton")
          && info.contains(".metalsharp") && !info.contains("macOS"), "Mullion's ⓘ: \(info)")
    let general = SettingsCatalog.entry("metalFX")!.info
    check(general.contains("Super Resolution only") && !general.contains("macOS"), "knowledge text: D3DMetal is Super Resolution only")
    check(mullion.needs("mullionDLSS") == nil, "ready on Mullion's renderer")
    mullion.settings.metalSharpBackend = "wine"
    check(mullion.needs("mullionDLSS") == "Needs MetalSharp renderer set to Automatic, DXVK or VKD3D-Proton.", "greyed on WineD3D")
    for b in ["dxvk", "vkd3d"] { mullion.settings.metalSharpBackend = b; check(mullion.needs("mullionDLSS") == nil, "ready on \(b)") }
    let views = (try? String(contentsOfFile: (ProcessInfo.processInfo.environment["FERRY_REPO"] ?? ".") + "/Sources/GameSettingsView.swift", encoding: .utf8)) ?? ""
    check(views.contains(#"SettingRow("mullionDLSS", context: c)"#)
          && views.contains(#"settingLabel(context.title(key), needs: context.needs(key))"#)
          && views.contains(#".disabled(c.needs("mullionDLSS") != nil && !game.wrappedValue.settings.mullionDLSS)"#), "the window greys it with what it needs")

    func fixes(_ e: EngineID, _ edit: (inout FixContext) -> Void = { _ in }) -> [FixStep] {
        var c = FixContext(setting: SettingContext.test(engine: e, graphics: .dx12), fallbackOrder: [.d3dmetal, .mullion, .dxvk],
                           lowPowerMode: false, rovSeen: false, learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [])
        edit(&c)
        return TroubleshootFixes.steps(for: .noDLSS, c)
    }
    func setsMullionDLSS(_ steps: [FixStep]) -> Bool {
        steps.contains { if case .settings(let ch) = $0.action { return ch.contains { $0.key == "mullionDLSS" } }; return false }
    }
    for e in EngineID.allCases {
        for backend in ["", "wine"] {
            check(!setsMullionDLSS(fixes(e) { $0.setting.settings.metalSharpBackend = backend; $0.shipsDLSS = true }), "noDLSS never turns on mullionDLSS (\(e))")
        }
    }
    let mull = fixes(.mullion) { $0.shipsDLSS = true }
    check(mull.contains { $0.action == .note && $0.detail.contains("Turn on DLSS via MetalFX") }, "noDLSS on Mullion: says where the switch is")
    check(mull.contains { $0.action == .note && $0.detail.contains("own graphics settings") }, "noDLSS: choose it in the game")
    check(!fixes(.mullion) { $0.setting.settings.mullionDLSS = true }.contains { $0.detail.contains("Turn on DLSS via MetalFX") }, "noDLSS: no pointer once on")
    check(fixes(.mullion) { $0.shipsDLSS = false }.contains { $0.action == .note && $0.detail.contains("nvngx_dlss.dll") }, "noDLSS: no DLSS files found")
    let wined3d = fixes(.mullion) { $0.setting.settings.metalSharpBackend = "wine"; $0.shipsDLSS = true }
    check(wined3d.first?.id == "dlss-renderer" && wined3d.first?.action == .settings([SettingChange(key: "metalSharpBackend", value: "")]), "noDLSS: off WineD3D first")
    let d3dSteps = fixes(.d3dmetal)
    check(d3dSteps.first { $0.id == "dlss" }?.action == .settings([SettingChange(key: "metalFX", value: "on")]), "noDLSS on D3DMetal: turn it on")
    check(d3dSteps.contains { $0.id == "engine-mullion" }, "noDLSS on D3DMetal: Mullion for Ray Reconstruction and Frame Generation")
    for e in [EngineID.mach9, .dxvk, .wined3d, .ferry] {
        let steps = fixes(e)
        check(!steps.contains { $0.id == "dlss" } && steps.contains { $0.id == "engine-mullion" }, "noDLSS on \(e): try Mullion")
    }
    let guide = Symptom.noDLSS.guide
    check(!guide.contains("macOS") && guide.contains("launch.env") && guide.contains("Frame Generation, when the game offers them, with Mullion or VKD3D-Proton"), "noDLSS guide")
}
