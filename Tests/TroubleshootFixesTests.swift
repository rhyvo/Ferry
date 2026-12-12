import Foundation

private func fixContext(engine: EngineID = .mach9, graphics: GraphicsAPI = .dx9, arch: PEArch = .x86,
                        edit: (inout FixContext) -> Void = { _ in }) -> FixContext {
    var s = SettingContext.test(engine: engine, graphics: graphics)
    s.arch = arch
    var c = FixContext(setting: s, fallbackOrder: [.mach9, .dxvk, .wined3d], lowPowerMode: false, rovSeen: false,
                       learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [])
    edit(&c)
    return c
}

func runTroubleshootFixesTests() {
    let low = TroubleshootFixes.steps(for: .lowSpace, fixContext { $0.freeBytes = 119_000_000 })
    check(low.first?.detail.contains("almost none") == true, "low space: says it's almost none")
    check(low.map(\.id).filter { $0 != "note1" && $0 != "note2" } == ["ferrystorage", "macstorage", "log"], "low space: storage, mac storage, log")
    check(low.contains { $0.action == .open(.ferryStorage) } && low.contains { $0.action == .open(.macStorage) }, "low space: opens both storages")

    var c = fixContext { $0.setting.settings.fullMemory32 = false }
    var first = TroubleshootFixes.steps(for: .crashes, c).first
    check(first?.id == "laa", "crashes: laa first")
    check(first?.action == .settings([SettingChange(key: "fullMemory32", value: "on")]), "crashes: laa turns it on")
    check(first?.inEffect == false, "crashes: laa not in effect when off")
    check(first?.title == "Large address aware (4 GB)", "crashes: laa title")
    c = fixContext { $0.setting.settings.fullMemory32 = true }
    first = TroubleshootFixes.steps(for: .crashes, c).first
    check(first?.id == "laa" && first?.inEffect == true, "crashes: laa in effect when on")
    c = fixContext(arch: .x64)
    check(!TroubleshootFixes.steps(for: .crashes, c).contains { $0.id == "laa" }, "crashes: no laa on 64-bit")

    c = fixContext()
    let caps = TroubleshootFixes.steps(for: .crashes, c).first { $0.id == "dx9caps" }
    check(caps?.action == .settings([SettingChange(key: "reportMultiplyAdd", value: "on")]) && caps?.inEffect == false, "crashes: MULTIPLYADD")
    check(!TroubleshootFixes.steps(for: .crashes, fixContext { $0.setting.settings.mach9Direct3D = "wined3d" }).contains { $0.id == "dx9caps" },
          "crashes: no MULTIPLYADD step on WineD3D")
    check(!TroubleshootFixes.steps(for: .crashes, fixContext(engine: .dxvk)).contains { $0.id == "dx9caps" }, "crashes: none off Mach9")
    check(!TroubleshootFixes.steps(for: .crashes, fixContext()).contains { $0.id == "dx9caps-all" }, "crashes: no fallback before MULTIPLYADD")
    let fallback = TroubleshootFixes.steps(for: .crashes, fixContext { $0.setting.settings.reportMultiplyAdd = true }).first { $0.id == "dx9caps-all" }
    check(fallback?.action == .settings([SettingChange(key: "reportAllDX9Features", value: "on")]) && fallback?.inEffect == false,
          "crashes: fallback once MULTIPLYADD is on")
    check(!TroubleshootFixes.steps(for: .crashes, fixContext(graphics: .dx11, arch: .x64)).contains { $0.id == "dx9caps" }, "crashes: none for DirectX 11")

    c = fixContext(graphics: .dx11, arch: .x64)
    let dx9 = TroubleshootFixes.steps(for: .crashes, c).first { $0.id == "usedx9" }
    check(dx9?.action == .settings([SettingChange(key: "useDX9", value: "on")]), "crashes: dx9 fallback")

    let dxmtChanges = [SettingChange(key: "engine", value: "dxvk"), SettingChange(key: "useDX9", value: "off"),
                       SettingChange(key: "dxmtUpstream", value: "on")]
    c = fixContext(graphics: .dx11, arch: .x64) { $0.componentInstalled = ["dxmt"] }
    check(TroubleshootFixes.steps(for: .crashes, c).first { $0.id == "dxmt" }?.action == .settings(dxmtChanges), "dxmt: changes together")
    c = fixContext(graphics: .dx11, arch: .x64)
    check(TroubleshootFixes.steps(for: .crashes, c).first { $0.id == "dxmt" }?.action == .install(component: "dxmt", then: dxmtChanges),
          "dxmt: install first")
    c = fixContext(graphics: .dx11, arch: .x64) { $0.componentInstalled = ["dxmt"]; $0.setting.isGDK = true }
    check(!TroubleshootFixes.steps(for: .crashes, c).contains { $0.id == "dxmt" }, "dxmt: not offered for GDK games")

    c = fixContext(engine: .mach9)
    let sw = TroubleshootFixes.steps(for: .crashes, c).first { $0.id == "engine-dxvk" }
    check(sw?.action == .settings([SettingChange(key: "engine", value: "dxvk")]) && sw?.button == "Switch", "engine: next in order")

    c = fixContext()
    let fps = TroubleshootFixes.steps(for: .slow, c).first { $0.id == "fps" }
    check(fps?.action == .settings([SettingChange(key: "fpsLimit", value: "30")]) && fps?.button == "Set", "slow: frame limit")
    c = fixContext { $0.setting.hasFrameLimiter = false }
    let steps = TroubleshootFixes.steps(for: .slow, c)
    check(!steps.contains { $0.id == "fps" }, "slow: no limiter step")
    check(steps.contains { $0.action == .note && $0.detail.contains("own graphics settings") }, "slow: note about the game's settings")
    check(steps.last?.action == .note && steps.last?.detail.contains("Task Manager ▸ Performance") == true
          && steps.last?.detail.contains("marks when it started") == true, "slow: last note points to Task Manager ▸ Performance")
    check(Symptom.slow.guide.contains("Task Manager ▸ Performance"), "slow guide: Task Manager ▸ Performance")

    c = fixContext()
    let lang = TroubleshootFixes.steps(for: .garbledText, c).first { $0.id == "lang" }
    if case .picker(let key, let choices)? = lang?.action {
        check(key == "windowsLanguage", "lang: key")
        check(choices.first == PickerChoice(value: "", label: "Same as this Mac"), "lang: first choice")
        check(Array(choices.dropFirst()).map(\.value) == GameSettings.windowsLanguages.map(\.code), "lang: languages in order")
    } else {
        check(false, "lang: picker step")
    }

    let open = TroubleshootFixes.steps(for: .mouseStuck, c).first { $0.action == .open(.desktopAndDock) }
    check(open?.button == "Desktop & Dock", "mouseStuck: desktop and dock")

    func clicks(_ c: FixContext) -> [FixStep] { TroubleshootFixes.steps(for: .clicksTooLow, c) }
    check(clicks(c).map(\.id) == ["note1", "engine-dxvk"] && clicks(c)[0].detail.hasPrefix("Leave full screen, then go into it again"),
          "clicksTooLow: leave and re-enter, then another engine")
    func onFerry(_ version: String?) -> [FixStep] {
        clicks(fixContext(engine: .ferry) { $0.setting.ferryEngineInstalled = version != nil; $0.setting.ferryEngineVersion = version }).filter { $0.action == .note }
    }
    check(onFerry("11.23-ferry2").count == 2 && onFerry("11.23-ferry2").last?.detail.contains("11.23-ferry3") == true, "clicksTooLow: update before 11.23-ferry3")
    check(onFerry("11.23-ferry3").count == 1 && onFerry("11.24-ferry1").count == 1 && onFerry(nil).count == 1, "clicksTooLow: no update note from 11.23-ferry3")
    let xbox = clicks(fixContext(engine: .d3dmetal, graphics: .dx12, arch: .x64) { $0.setting.isGDK = true; $0.fallbackOrder = [.d3dmetal, .mullion] })
    check(xbox.map(\.action) == [.note, .note] && xbox[0].detail.contains("Ferry corrects its size by itself"), "clicksTooLow: Xbox PC games, Ferry's own fix first, no engine switch")
    let clicksArticle = repoText("Knowledge/known-issues/mouse-pointer-mach9.md") + repoText("Knowledge/how-it-works/microsoft-gdk-games.md")
    check(clicksArticle.components(separatedBy: "Troubleshoot ▸ \"\(Symptom.clicksTooLow.title)\"").count == 3, "clicksTooLow: both articles name Troubleshoot's page")
    check(Symptom.clicksTooLow.guide.contains("11.23-ferry3") && Symptom.clicksTooLow.guide.contains("leaving full screen and going into it again"),
          "clicksTooLow: the guide")

    var s = GameSettings()
    TroubleshootFixes.apply([SettingChange(key: "engine", value: "dxvk"), SettingChange(key: "dxmtUpstream", value: "on")], to: &s)
    check(s.engine == .dxvk && s.dxmtUpstream, "apply sets in order")

    c = fixContext(engine: .mach9, graphics: .dx9, arch: .x86)
    for symptom in Symptom.shownHere {
        check(!TroubleshootFixes.steps(for: symptom, c).isEmpty, "steps for \(symptom.rawValue)")
    }

    let missing = TroubleshootFixes.steps(for: .missingFile, fixContext())
    check(missing.map(\.id).filter { !$0.hasPrefix("note") } == ["libraries", "log"], "missingFile: reinstall, then the log")
    check(missing.first { $0.id == "libraries" }?.action == .library(component: "visualCpp"), "missingFile: reinstall is the library fix")
    check(missing.contains { $0.action == .note && $0.detail.contains("Visual C++") && $0.detail.contains("engine update")
                             && $0.detail.contains("once per engine version") }, "missingFile: says Ferry refills Visual C++")
    check(Symptom.missingFile.guide.contains("Visual C++") && Symptom.missingFile.guide.contains("Reinstall Windows Libraries"),
          "missingFile: guide names the refill and the reinstall")
    let linux = TroubleshootFixes.steps(for: .missingFile, fixContext(engine: .mullion, graphics: .dx11, arch: .x64) {
        $0.setting.settings.linuxEngine = true; $0.setting.linuxEngineInstalled = true
    })
    check(!linux.contains { $0.id == "libraries" } && linux.contains { $0.id == "log" }, "missingFile: no reinstall on the Linux engine")
    let vc = LogDoctor.diagnose("0024:err:module:import_dll Library MSVCP140.dll (which is needed by L\"C:\\\\game\\\\game.exe\") not found\n",
                                next: nil, engineHasFastSync: false).first
    check(vc?.id == "visualCpp" && vc?.fix == .library(.visualCpp) && vc?.detail.contains("ready-made") == true,
          "log doctor: missing Visual C++ finding mentions the refill")
    let xna = LogDoctor.diagnose("0024:err:module:import_dll Library xinput1_3.dll (which is needed by L\"C:\\\\game\\\\game.exe\") not found\n",
                                 next: nil, engineHasFastSync: false).first
    check(xna != nil && xna?.detail.contains("ready-made") == false, "log doctor: other libraries' findings unchanged")
}

func runRockstarTroubleshootTests() {
    let installer = "/Users/x/Downloads/Rockstar-Games-Launcher.exe"
    let launcher = "/Users/x/Library/Ferry/Bottles/A/drive_c/Program Files/Rockstar Games/Launcher/Launcher.exe"
    check(TroubleshootFixes.isRockstarLauncher(installer), "the installer by its file name")
    check(TroubleshootFixes.isRockstarLauncher(installer.uppercased()), "the installer, any case")
    check(TroubleshootFixes.isRockstarLauncher(launcher), "the launcher by its folder")
    check(TroubleshootFixes.isRockstarLauncher(#"C:\Program Files\rockstar games\launcher\LauncherPatcher.exe"#), "a Windows-style path, any case")
    check(!TroubleshootFixes.isRockstarLauncher("/Games/Rockstar Games/Some Game/Game.exe"), "a game in Rockstar Games' folder isn't the launcher")
    check(!TroubleshootFixes.isRockstarLauncher("/Games/Notepad++/notepad++.exe"), "an unrelated program")
    check(!TroubleshootFixes.isRockstarLauncher("/Games/Rockstar-Games-Launcher.exe.bak"), "only the .exe itself")

    let words = "Rockstar's installer stops at Preparing to Install under Wine, and the launcher can't open without the Social Club it would install. Rockstar games bought on Steam install the launcher through Steam instead; that hasn't been tested in Ferry yet."
    for symptom in Symptom.allCases {
        let rockstar = TroubleshootFixes.steps(for: symptom, fixContext { $0.rockstarLauncher = true })
        check(rockstar.first?.id == "rockstar" && rockstar.first?.action == .note && rockstar.first?.detail == words,
              "\(symptom.rawValue): the Rockstar note comes first")
        check(rockstar.filter { $0.id == "rockstar" }.count == 1, "\(symptom.rawValue): one Rockstar note")
        let other = TroubleshootFixes.steps(for: symptom, fixContext())
        check(Array(rockstar.dropFirst()) == other, "\(symptom.rawValue): the other steps are unchanged")
        check(!other.contains { $0.id == "rockstar" }, "\(symptom.rawValue): no Rockstar note for other programs")
    }
    let views = repoText("Sources/Views.swift")
    check(views.contains("rockstarLauncher: TroubleshootFixes.isRockstarLauncher(g.exePath)"), "Troubleshoot's context checks the program's path")
    let article = repoText("Knowledge/known-issues/rockstar-games-launcher.md")
    check(article.contains("Preparing to Install") && article.contains("Social Club") && article.contains("hasn't been tested in Ferry"),
          "Knowledge has the Rockstar known issue")
    check(!repoText("Knowledge/ferry/ferry-wine-engine-fixes.md").contains("Quitting Steam, the Rockstar Games Launcher"),
          "the engine's fixes page doesn't claim Command-Q for Rockstar")
}
