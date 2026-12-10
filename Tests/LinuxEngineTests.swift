import Foundation

func runLinuxEngineTests() {
    let acf = """
    "AppState"
    {
    \t"appid"\t\t"438100"
    \t"Universe"\t\t"1"
    \t"name"\t\t"VRChat"
    \t"installdir"\t\t"VRChat"
    }
    """
    check(LinuxEngine.manifest(acf)! == ("438100", "VRChat"), "app id and folder from a manifest")
    check(LinuxEngine.manifest("\"appid\" \"x1\"\n\"installdir\" \"A\"") == nil, "a non-numeric app id isn't one")
    check(LinuxEngine.manifest("\"name\" \"No ids\"") == nil, "a manifest without ids")

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("ferry-linux-\(UUID().uuidString)")
    let steamapps = root.appendingPathComponent("Steam/steamapps")
    let game = steamapps.appendingPathComponent("common/VRChat")
    try? FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
    try? acf.write(to: steamapps.appendingPathComponent("appmanifest_438100.acf"), atomically: true, encoding: .utf8)
    try? "\"appid\" \"291550\"\n\"installdir\" \"Brawlhalla\"".write(to: steamapps.appendingPathComponent("appmanifest_291550.acf"), atomically: true, encoding: .utf8)
    check(LinuxEngine.steamAppID(exePath: game.appendingPathComponent("VRChat.exe").path) == "438100", "app id of a Steam game")
    check(LinuxEngine.steamAppID(exePath: game.appendingPathComponent("bin/x64/game.exe").path) == "438100", "a program deeper in the game's folder")
    check(LinuxEngine.steamAppID(exePath: steamapps.appendingPathComponent("common/Other/o.exe").path) == nil, "a folder with no manifest")
    check(LinuxEngine.steamAppID(exePath: root.appendingPathComponent("Steam/steam.exe").path) == nil, "Steam itself isn't a Steam game")
    try? FileManager.default.removeItem(at: root)

    let names = ["20261202T174355-1.log", "20261202T174355-1-steambridge.log", "20261202T174620-2.log",
                 "20261202T174620-2-steambridge.log", "20261202T174620-2-boot.log", "notes.txt"]
    check(LinuxEngine.newestStart(names) == ["20261202T174620-2.log", "20261202T174620-2-steambridge.log", "20261202T174620-2-boot.log"],
          "newest start's logs, session first")
    check(LinuxEngine.newestStart(["20261202T1-3.log"]) == ["20261202T1-3.log"], "a start without Steam or setup")
    check(LinuxEngine.newestStart([]).isEmpty, "no logs")
    check(LinuxEngine.appName("Half-Life: Source/2") == "Half-Life- Source-2" && LinuxEngine.appName("  ") == "Game", "app names")

    var c = SettingContext.test(engine: .mullion, graphics: .dx11)
    c.linuxEngineInstalled = true
    check(c.applies("linuxEngine") && c.needs("linuxEngine") == nil, "Linux engine offered on Mullion")
    check(!SettingContext.test(engine: .d3dmetal, graphics: .dx11).applies("linuxEngine"), "hidden on other engines")
    var inSteam = SettingContext.test(engine: .mach9, graphics: .dx11)
    inSteam.ownEngine = .mullion; inSteam.sharedEnvironmentOwner = "Steam"
    check(inSteam.applies("linuxEngine"), "offered to a Mullion game in Steam's Mach9 environment")
    var gdk = c; gdk.isGDK = true
    check(!gdk.applies("linuxEngine"), "not for GDK games")
    var old = c; old.linuxEngineInstalled = false
    check(old.needs("linuxEngine") == SettingsCatalog.linuxEngineNeedsText, "greyed without MetalSharp 11.12")
    c.engineHasFastSync = true
    check(c.applies("retina") && c.applies("fastSync") && !c.onLinuxEngine, "everything shows while it's off")
    c.settings.linuxEngine = true
    check(c.onLinuxEngine, "on the Linux engine")
    check(!c.applies("retina") && !c.applies("fastSync") && !c.applies("windowsVersion") && !c.applies("metalSharpOpenGL")
          && !c.applies("mullionRosetta") && !c.applies("fpsLimit"), "settings it doesn't read are hidden")
    check(c.applies("metalSharpBackend") && c.applies("extraEnv") && c.applies("arguments") && c.applies("linuxEngine")
          && c.applies("windowsLanguage"), "settings it reads stay")
    old.settings.linuxEngine = true
    check(!old.onLinuxEngine && old.applies("retina"), "without the engine installed, nothing is hidden")
    for key in SettingsCatalog.linuxEngineKeys { check(SettingsCatalog.entry(key) != nil, "linuxEngineKeys: \(key) is a setting") }
}

func runLinuxEngineLeftoverTests() {
    let app = "/Users/u/Library/Application Support/Ferry/Runtimes/arm64/MetalSharp-Wine.app/Contents"
    check(TaskList.isLinuxEngine(app + "/lib/linuxhost/engine/fexdarwin-run"), "the engine's FEX runner is never a leftover")
    check(!TaskList.isLinuxEngine(app + "/MacOS/wine"), "the arm64 Wine's programs still are")
}

func runLinuxEngineOfferTests() {
    check(LinuxEngine.hasEasyAntiCheat(["VRChat.exe", "EasyAntiCheat", "start_protected_game.exe"]), "EAC folder found")
    check(LinuxEngine.hasEasyAntiCheat(["Start_Protected_Game.exe"]), "EAC launcher found")
    check(!LinuxEngine.hasEasyAntiCheat(["BattlEye", "BEService.exe", "game.exe"]), "BattlEye isn't offered (untested)")
    check(!LinuxEngine.hasEasyAntiCheat([]), "no files")
}

func runLinuxEngineAssistantTests() {
    var c = SettingContext.test(engine: .mach9, graphics: .dx11)
    c.ownEngine = .d3dmetal; c.linuxEngineInstalled = true; c.sharedEnvironmentOwner = "Steam"
    func step(_ changes: [SettingChange]) -> FixStep {
        FixStep(id: "t", title: "t", detail: "", action: .settings(changes), button: "Turn On", inEffect: false)
    }
    let card = step([SettingChange(key: "engine", value: "mullion"), SettingChange(key: "linuxEngine", value: "on")])
    check(AppleChatLogic.refusal(card, c) == nil, "Mullion then the Linux engine, in one card")
    check(AppleChatLogic.refusal(step([SettingChange(key: "linuxEngine", value: "on")]), c) == "Not a setting for this game.",
          "the Linux engine alone needs Mullion first")
    var on = SettingContext.test(engine: .mullion, graphics: .dx11)
    on.linuxEngineInstalled = true; on.settings.linuxEngine = true
    check(AppleChatLogic.refusal(step([SettingChange(key: "fastSync", value: "off")]), on) == "Not a setting for this game.",
          "a setting the Linux engine doesn't read is refused")
}

func runLinuxEngineTroubleshootTests() {
    func context(_ edit: (inout FixContext) -> Void) -> FixContext {
        var s = SettingContext.test(engine: .d3dmetal, graphics: .dx11)
        s.linuxEngineInstalled = true
        var c = FixContext(setting: s, fallbackOrder: [.d3dmetal, .mach9], lowPowerMode: false, rovSeen: false,
                           learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [])
        edit(&c)
        return c
    }
    let eac = TroubleshootFixes.steps(for: .antiCheat, context { $0.hasEasyAntiCheat = true })
    check(eac.map(\.id) == ["note1", "linuxengine"], "anti-cheat: a verdict, then the Linux engine")
    check(eac.last?.action == .settings([SettingChange(key: "engine", value: "mullion"), SettingChange(key: "linuxEngine", value: "on")]),
          "anti-cheat: sets Mullion, then the switch")
    check(TroubleshootFixes.steps(for: .multiplayer, context { $0.hasEasyAntiCheat = true }).contains { $0.id == "linuxengine" },
          "multiplayer offers it too")
    check(!TroubleshootFixes.steps(for: .antiCheat, context { _ in }).contains { $0.id == "linuxengine" }, "no EAC, no switch")
    let old = TroubleshootFixes.steps(for: .antiCheat, context { $0.hasEasyAntiCheat = true; $0.setting.linuxEngineInstalled = false })
    check(old.contains { $0.detail.contains("MetalSharp Wine 11.12") }, "says what it needs")
    let on = context { $0.hasEasyAntiCheat = true; $0.setting.engine = .mullion; $0.setting.settings.linuxEngine = true; $0.fallbackOrder = [] }
    let slow = TroubleshootFixes.steps(for: .slow, on)
    check(!slow.contains { if case .settings(let ch) = $0.action { return ch.contains { $0.key == "fpsLimit" } } else { return false } },
          "no frame limit on the Linux engine")
    check(TroubleshootFixes.steps(for: .antiCheat, on).first?.action == .note, "already on it: what to check next")
}

func runLinuxEngineSafetyTests() {
    for key in ["WINEPREFIX", "wineprefix", "LINUXHOST_TWIN_PREFIX", "LINUXHOST_STEAM_PREFIX", "WINE_LINUXHOST", "METALSHARP_APP_NAME"] {
        check(LinuxEngine.reservedVariable(key), "reserved: \(key)")
    }
    check(!LinuxEngine.reservedVariable("DXVK_HUD") && !LinuxEngine.reservedVariable("WINEDLLOVERRIDES"), "the game's own variables pass")
    check(!LinuxEngine.reservedVariable("LINUXHOST_GRAPHICS_BACKEND") && !LinuxEngine.reservedVariable("METALSHARP_INSTALL_DIR"),
          "the engine's own per-game choices pass")
    check(LinuxEngine.windowServerPath(appName: "VRChat") == "/metalsharp-apps/VRChat/VRChat.app/Contents/MacOS/wsd", "plain name")
    check(LinuxEngine.windowServerPath(appName: "ELDEN RING") == "/metalsharp-apps/ELDEN-RING/ELDEN RING.app/Contents/MacOS/wsd", "spaces")
    check(LinuxEngine.windowServerPath(appName: "Café: 2") == "/metalsharp-apps/Caf----2/Café: 2.app/Contents/MacOS/wsd", "symbols, by byte")
}
