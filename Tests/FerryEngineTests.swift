import Foundation

func runFerryEngineTests() {
    let saved = Platform.isIntel
    defer { Platform.isIntel = saved }

    check(EngineID.ferry.runtime == .ferry, "ferry engine runs on the ferry runtime")
    check(RuntimeKind.ferry.repo == "rhyvo/ferry-wine", "ferry runtime repo")
    check(RuntimeKind.ferry.needsRosetta && RuntimeKind.ferry.supports32bit, "ferry runtime: rosetta, 32-bit")
    check(RuntimeKind.ferry.matches("ferry-wine-11.23-ferry1-macos-x64.tar.xz"), "ferry download name")
    check(!RuntimeKind.ferry.matches("wine-staging-11.23-macos-x64.tar.xz"), "wine staging's download isn't ferry's")
    check(!RuntimeKind.staging.matches("ferry-wine-11.23-ferry1-macos-x64.tar.xz"), "ferry's download isn't wine staging's")
    check(RuntimeKind.ferry.environmentFolder == "windows-ferry", "ferry environment folder")
    check(EngineID.ferry.runtime.environmentFolder != EngineID.wined3d.runtime.environmentFolder
          && EngineID.wined3d.runtime.environmentFolder == "windows-staging", "ferry environment apart from wine staging's")

    check(EngineID.ferry.stagingPath(drawing: .dx11) == .dxvk && EngineID.ferry.stagingPath(drawing: .dx10) == .dxvk, "ferry dx10/11 through dxvk")
    for g in [GraphicsAPI.dx12, .dx9, .dx8, .vulkan, .opengl, .unknown] {
        check(EngineID.ferry.stagingPath(drawing: g) == .wined3d, "ferry \(g.rawValue) through wined3d")
    }
    check(EngineID.mach9.stagingPath(drawing: .dx11) == .mach9, "other engines keep their own path")
    for e in EngineID.allCases where e != .ferry {
        check(e.stagingPath(drawing: .dx11) == e && e.stagingPath(drawing: .dx9) == e, "\(e.rawValue) path unchanged")
    }

    check(SettingContext.test(engine: .ferry, graphics: .dx9).applies("wined3dVulkan")
          == SettingContext.test(engine: .wined3d, graphics: .dx9).applies("wined3dVulkan"), "ferry dx9 shows wined3d settings")

    var notInstalled = SettingContext.test(engine: .wined3d, graphics: .dx9)
    check(notInstalled.engineNeeds(.ferry) == SettingsCatalog.ferryEngineNeedsText
          && SettingsCatalog.ferryEngineNeedsText == "Install Ferry's Wine Engine (beta) in Settings ▸ Components first.",
          "ferry engine waits on its download")
    check(EngineID.allCases.filter { $0 != .ferry }.allSatisfy { notInstalled.engineNeeds($0) == nil }, "other engines need nothing")
    let toFerry = FixStep(id: "engine-ferry", title: "t", detail: "d",
                          action: .settings([SettingChange(key: "engine", value: EngineID.ferry.rawValue)]), button: "b", inEffect: false)
    check(AppleChatLogic.refusal(toFerry, notInstalled) == SettingsCatalog.ferryEngineNeedsText, "assistant refuses ferry before it's installed")
    notInstalled.ferryEngineInstalled = true
    check(notInstalled.engineNeeds(.ferry) == nil && AppleChatLogic.refusal(toFerry, notInstalled) == nil, "ferry engine choosable once installed")

    check(Component.ferryWine.tier == .beta && Component.ferryWine.runtime == .ferry && !Component.isOn(.ferryWine), "ferry component is a beta")

    for intel in [false, true] {
        Platform.isIntel = intel
        let mac = intel ? "intel" : "apple silicon"
        check(EngineID.offered.contains(.ferry) && EngineID.ferry.offeredHere, "\(mac) offers ferry")
        check(RuntimeKind.ferry.availableHere && Component.ferryWine.availableHere, "\(mac) ferry available")

        for arch in [PEArch.x86, .x64, .arm64] {
            for g in [GraphicsAPI.dx12, .dx11, .dx10, .dx9, .dx8, .vulkan, .opengl, .unknown] {
                for framework in [nil, "Clickteam Fusion", GDKGame.framework] {
                    for isExe in [true, false] {
                        let best = EngineAdvisor.pick(arch: arch, graphics: g, framework: framework, isExe: isExe, rosetta: true).engine
                        check(best != .ferry, "\(mac) auto never picks ferry (\(arch) \(g.rawValue))")
                        let without = EngineAdvisor.fallbacks(after: best, arch: arch, graphics: g, rosetta: true, framework: framework)
                        check(!without.contains(.ferry), "\(mac) no ferry fallback when not installed (\(arch) \(g.rawValue))")
                        let with = EngineAdvisor.fallbacks(after: best, arch: arch, graphics: g, rosetta: true, framework: framework,
                                                           ferryInstalled: true)
                        check(with.first != .ferry, "\(mac) ferry never first (\(arch) \(g.rawValue))")
                        if framework != GDKGame.framework && arch != .arm64 {
                            check(with.last == .ferry && with.dropLast() == without[...], "\(mac) ferry last when installed (\(arch) \(g.rawValue))")
                        } else {
                            check(!with.contains(.ferry), "\(mac) no ferry for \(framework ?? arch.rawValue)")
                        }
                    }
                }
            }
        }
        check(!EngineAdvisor.fallbacks(after: .mach9, arch: .x64, graphics: .dx9, rosetta: false, ferryInstalled: true).contains(.ferry)
              || intel, "\(mac) no ferry without rosetta")
    }

    var x86 = SettingContext.test(engine: .ferry, graphics: .dx9)
    x86.arch = .x86
    check(SettingsCatalog.entry("fullMemory32")!.appliesTo(x86), "ferry: 4 GB setting for 32-bit programs")
    check(!SettingsCatalog.entry("fullMemory32")!.appliesTo(SettingContext.test(engine: .ferry, graphics: .dx9)), "ferry: no 4 GB setting for 64-bit")
    check(!SettingsCatalog.entry("fullMemory32")!.appliesTo(SettingContext.test(engine: .dxvk, graphics: .dx9)), "other engines keep it hidden")
    let menus = SettingsCatalog.entry("windowsMenusInMenuBar")!
    check(menus.title == "Menus in the Mac menu bar", "menus setting title")
    check(menus.appliesTo(SettingContext.test(engine: .ferry, graphics: .dx9)), "menus setting on ferry")
    for e in EngineID.allCases where e != .ferry {
        check(!menus.appliesTo(SettingContext.test(engine: e, graphics: .dx9)), "menus setting hidden on \(e.rawValue)")
    }
    check(EngineID.ferry.title == "Ferry's Wine Engine (beta) — DirectX 11 and older, OpenGL → Metal", "ferry engine's label")
    check(EngineID.ferry.shownTitle == EngineID.ferry.title, "ferry engine's shown label (English)")
    check(GameSettings().windowsMenusInMenuBar, "menus on by default")
    var off = GameSettings()
    off.windowsMenusInMenuBar = false
    check(off.registrySignature(kind: .ferry) != GameSettings().registrySignature(kind: .ferry), "menus toggle rewrites the registry")
    for k in RuntimeKind.allCases where k != .ferry {
        check(off.registrySignature(kind: k) == GameSettings().registrySignature(kind: k), "menus toggle leaves \(k.rawValue)'s registry alone")
    }
    check(GameSettings().registrySignature == "win10|false|false|false|false|false", "registry signature is 1.5.6's")
    check(GameSettings().registrySignature(kind: .staging) == "win10|false|false|false|false|false", "non-ferry signature is 1.5.6's")
    check(GameSettings().registrySignature(kind: .ferry) == "win10|false|false|false|false|false|menustrue", "ferry signature adds the menus value")
    let decoded = try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8))
    check(decoded?.windowsMenusInMenuBar == true, "older saved settings decode to menus on")

    var shared = SettingContext.test(engine: .ferry, graphics: .dx9)
    shared.sharedEnvironmentOwner = "Steam"
    check(shared.applies("windowsMenusInMenuBar"), "menus setting shown in a shared environment")
    check(shared.needs("windowsMenusInMenuBar") == "Set in Steam's settings, whose Windows environment this uses.", "menus greyed in Steam's environment")
    check(SettingContext.test(engine: .ferry, graphics: .dx9).needs("windowsMenusInMenuBar") == nil, "menus live in its own environment")
    check(menus.needsTexts.contains(where: { $0.contains("{owner}") }), "menus lists the owner rule")

    let menuLine = "\"WindowsMenusInMenuBar\"="
    check(GameSettings().macDriverLines(kind: .ferry).contains(menuLine + "\"y\""), "ferry environment: menus y")
    check(off.macDriverLines(kind: .ferry).contains(menuLine + "\"n\""), "ferry environment: menus n")
    check(GameSettings().macDriverLines(kind: .ferry).first == "[HKEY_CURRENT_USER\\Software\\Wine\\Mac Driver]", "menus line in the Mac Driver key")
    for kind in RuntimeKind.allCases.map(Optional.some) + [nil] where kind != .ferry {
        check(!off.macDriverLines(kind: kind).contains { $0.hasPrefix(menuLine) }, "no menus line for \(kind?.rawValue ?? "nil")")
    }
    var laa = GameSettings()
    laa.fullMemory32 = true
    check(laa.ferryEngineEnvironment(engine: .ferry, arch: .x86) == ["WINE_LARGE_ADDRESS_AWARE": "1"], "ferry 32-bit 4 GB env")
    check(laa.ferryEngineEnvironment(engine: .ferry, arch: .x64).isEmpty, "no 4 GB env for 64-bit")
    for e in EngineID.allCases where e != .ferry {
        check(laa.ferryEngineEnvironment(engine: e, arch: .x86).isEmpty, "no 4 GB env on \(e.rawValue)")
    }
    laa.fullMemory32 = false
    check(laa.ferryEngineEnvironment(engine: .ferry, arch: .x86).isEmpty, "no 4 GB env with the setting off")

    runMacFeatureTests()

    let savedInstalled = Platform.ferryEngineInstalled
    defer { Platform.ferryEngineInstalled = savedInstalled }
    Platform.isIntel = true
    var steamCtx = SettingContext.test(engine: .ferry, graphics: .unknown)
    steamCtx.ferryEngineInstalled = true
    var steamFix = FixContext(setting: steamCtx, fallbackOrder: [.wined3d, .dxvk, .ferry], lowPowerMode: false, rovSeen: false,
                              learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [], isSteamEntry: true)
    for symptom in Symptom.allCases {
        check(!TroubleshootFixes.steps(for: symptom, steamFix).contains { $0.id.hasPrefix("engine-") }, "intel steam: no engine change for \(symptom)")
    }
    steamFix.isSteamEntry = false
    check(TroubleshootFixes.steps(for: .blackScreen, steamFix).contains { $0.id == "engine-wined3d" }, "intel: other entries still get the engine step")
    Platform.isIntel = false
    steamFix.isSteamEntry = true
    check(TroubleshootFixes.steps(for: .blackScreen, steamFix).contains { $0.id == "engine-wined3d" }, "apple silicon steam keeps the engine step")

    Platform.isIntel = true
    Platform.ferryEngineInstalled = false
    check(Platform.intelEnginesNote.contains("Ferry's Wine Engine (beta)") && Platform.intelEnginesNote.contains("Settings ▸ Components")
          && Platform.intelEnginesNote.hasSuffix(Platform.steamOnIntel), "intel note before the engine is installed")
    Platform.ferryEngineInstalled = true
    check(!Platform.intelEnginesNote.contains(Platform.steamOnIntel) && !Platform.intelEnginesNote.contains("only Wine Staging"),
          "intel note once the engine is installed")
    Platform.isIntel = saved

    for e in RuntimeKind.allCases {
        check(!e.blurb.contains("CrossOver") && !e.blurb.contains("CodeWeavers"), "\(e.rawValue) blurb naming")
    }

    if let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] {
        for (file, stale) in [("intel-macs.md", "list only Wine Staging and DXVK."), ("about.md", "runs Wine Staging only")] {
            let text = (try? String(contentsOfFile: repo + "/Knowledge/ferry/" + file, encoding: .utf8)) ?? ""
            check(text.contains("Ferry's Wine Engine (beta)") && !text.contains(stale) && text.count < 4000, "knowledge \(file) names the engine")
        }
    } else {
        check(false, "knowledge articles readable (FERRY_REPO set?)")
    }
}

private func runMacFeatureTests() {
    let panels = SettingsCatalog.entry("macFilePanels"), notes = SettingsCatalog.entry("macNotifications")
    check(panels?.title == "Mac Open and Save panels" && notes?.title == "Notifications as Mac notifications", "mac feature titles")
    check(panels?.section == "Compatibility" && notes?.section == "Compatibility", "mac features in Compatibility")
    check(panels?.info.contains("Windows") == true, "panels info: special dialogs keep the Windows one")
    check(notes?.info.contains("System Settings ▸ Notifications ▸ Ferry Notifications") == true, "notifications info: where to allow them")

    for e in EngineID.allCases {
        let env = GameSettings().engineFeatureEnvironment(engine: e, engineVersion: nil)
        check(env["SDL_JOYSTICK_HIDAPI_PS4_RUMBLE"] == "1" && env["SDL_JOYSTICK_HIDAPI_PS5_RUMBLE"] == "1", "PS rumble on \(e.rawValue)")
    }
    var linux = GameSettings()
    check(LinuxEngine.gameVariables(linux)["SDL_JOYSTICK_HIDAPI_PS4_RUMBLE"] == "1"
          && LinuxEngine.gameVariables(linux)["SDL_JOYSTICK_HIDAPI_PS5_RUMBLE"] == "1", "PS rumble on the Linux engine")
    linux.extraEnv = "SDL_JOYSTICK_HIDAPI_PS4_RUMBLE=0\nWINEPREFIX=/x"
    linux.windowsLanguage = "ja_JP"
    let linuxVars = LinuxEngine.gameVariables(linux)
    check(linuxVars["SDL_JOYSTICK_HIDAPI_PS4_RUMBLE"] == "0" && linuxVars["WINEPREFIX"] == nil && linuxVars["LC_ALL"] == "ja_JP.UTF-8",
          "Linux engine: the game's box wins, never a reserved variable, language kept")
    func vars(_ e: EngineID, _ v: String?, _ edit: (inout GameSettings) -> Void = { _ in }) -> [String: String] {
        var s = GameSettings()
        edit(&s)
        return s.engineFeatureEnvironment(engine: e, engineVersion: v).filter { $0.key.hasPrefix("FERRY_") }
    }
    let both = ["FERRY_MAC_PANELS": "on", "FERRY_MAC_NOTIFICATIONS": "on"]
    check(vars(.ferry, "11.23-ferry2") == both, "ferry2: both on by default")
    check(vars(.ferry, "11.24-ferry1") == both, "newer engine: both on")
    check(vars(.ferry, "11.23-ferry1").isEmpty && vars(.ferry, nil).isEmpty, "ferry1 or unknown version: neither")
    for e in EngineID.allCases where e != .ferry {
        check(vars(e, "11.23-ferry2").isEmpty, "neither on \(e.rawValue)")
    }
    check(vars(.ferry, "11.23-ferry2") { $0.macFilePanels = false } == ["FERRY_MAC_NOTIFICATIONS": "on"], "panels off: omitted")
    check(vars(.ferry, "11.23-ferry2") { $0.macNotifications = false } == ["FERRY_MAC_PANELS": "on"], "notifications off: omitted")
    let decoded = try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8))
    check(decoded?.macFilePanels == true && decoded?.macNotifications == true, "older saved settings decode with both on")

    for key in ["macFilePanels", "macNotifications"] {
        for e in EngineID.allCases where e != .ferry {
            var c = SettingContext.test(engine: e, graphics: .dx9)
            c.ferryEngineVersion = "11.23-ferry2"
            check(!c.applies(key), "\(key) hidden on \(e.rawValue)")
        }
        var c = SettingContext.test(engine: .ferry, graphics: .dx9)
        c.ferryEngineVersion = "11.23-ferry1"
        check(c.applies(key) && c.needs(key) == "Needs Ferry's Wine Engine 11.23-ferry2 or later: update it in Settings ▸ Engines.", "\(key) greyed on ferry1")
        check(SettingsCatalog.entry(key)!.needsTexts.contains(SettingsCatalog.macFeaturesNeedsText), "\(key) lists its needs text")
        c.ferryEngineVersion = "11.23-ferry2"
        check(c.applies(key) && c.needs(key) == nil, "\(key) ready on ferry2")
        c.ferryEngineVersion = nil
        check(c.applies(key) && c.needs(key) == SettingsCatalog.ferryEngineNeedsText
              && SettingsCatalog.entry(key)!.needsTexts.contains(SettingsCatalog.ferryEngineNeedsText), "\(key): the engine isn't installed")
    }

    func fix(_ e: EngineID, _ v: String?, _ edit: (inout GameSettings) -> Void = { _ in }) -> FixContext {
        var s = SettingContext.test(engine: e, graphics: .dx9)
        s.ferryEngineVersion = v
        edit(&s.settings)
        return FixContext(setting: s, fallbackOrder: [.mach9, .dxvk, .ferry], lowPowerMode: false, rovSeen: false,
                          learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [])
    }
    let dialogOff = TroubleshootFixes.steps(for: .fileDialog, fix(.ferry, "11.23-ferry2") { $0.macFilePanels = false })
    let panelStep = dialogOff.first { $0.id == "macpanels" }
    check(panelStep?.action == .settings([SettingChange(key: "macFilePanels", value: "on")]) && panelStep?.inEffect == false, "file dialog: turn on Mac panels")
    check(TroubleshootFixes.steps(for: .fileDialog, fix(.ferry, "11.23-ferry2")).first { $0.id == "macpanels" }?.inEffect == true, "file dialog: in effect when on")
    check(dialogOff.contains { $0.detail.contains("macpanel: fallback") } && dialogOff.contains { $0.action == .open(.log) },
          "file dialog: why some stay Windows', and the log")
    let dialogOld = TroubleshootFixes.steps(for: .fileDialog, fix(.ferry, "11.23-ferry1"))
    check(!dialogOld.contains { $0.id == "macpanels" } && dialogOld.contains { $0.detail.contains("Needs Ferry's Wine Engine 11.23-ferry2 or later") },
          "file dialog: an older engine says what it needs")
    let dialogOther = TroubleshootFixes.steps(for: .fileDialog, fix(.dxvk, nil))
    check(!dialogOther.contains { $0.id == "macpanels" } && dialogOther.contains { $0.detail.contains("Ferry's Wine Engine") },
          "file dialog: other engines are told where Mac panels are")

    let notesOff = TroubleshootFixes.steps(for: .notifications, fix(.ferry, "11.23-ferry2") { $0.macNotifications = false })
    let noteStep = notesOff.first { $0.id == "macnotifications" }
    check(noteStep?.action == .settings([SettingChange(key: "macNotifications", value: "on")]) && noteStep?.inEffect == false, "notifications: turn on")
    let allow = notesOff.first { $0.action == .open(.notifications) }
    check(allow?.detail.contains("Ferry Notifications") == true && allow?.detail.contains("Allow") == true, "notifications: allow Ferry Notifications")
    let notesOld = TroubleshootFixes.steps(for: .notifications, fix(.ferry, "11.23-ferry1"))
    check(!notesOld.contains { $0.id == "macnotifications" } && notesOld.contains { $0.detail.contains("Needs Ferry's Wine Engine 11.23-ferry2 or later") },
          "notifications: an older engine says what it needs")
    let notesOther = TroubleshootFixes.steps(for: .notifications, fix(.mach9, nil))
    check(!notesOther.contains { $0.id == "macnotifications" || $0.action == .open(.notifications) }
          && notesOther.contains { $0.detail.contains("Ferry's Wine Engine") }, "notifications: other engines are told where they are")
    check(Symptom.fileDialog.guide.contains("Mac Open and Save panels") && Symptom.notifications.guide.contains("Ferry Notifications"),
          "the assistant's Troubleshoot guide covers both")

    let line = "macpanel: fallback: the program uses a dialog template (OFN_ENABLETEMPLATE)"
    let found = LogDoctor.diagnose("noise\n" + line + "\n", next: nil, engineHasFastSync: false).first { $0.id == "macpanel" }
    check(found?.fix == LogFinding.Fix.none && found?.evidence == line && found?.detail.contains("dialog template") == true, "log doctor: Mac panel fallback")
    let captured = LogDoctor.diagnose("macpanel: fallback: the display is captured by a fullscreen program", next: nil, engineHasFastSync: false)
    check(captured.first { $0.id == "macpanel" }?.detail.contains("Exclusive full-screen mode") == true, "log doctor: captured display")
    let hook = "macpanel: fallback: the program uses a hook (OFN_ENABLEHOOK)"
    let hookThenCaptured = LogDoctor.diagnose(hook + "\nmacpanel: fallback: the display is captured by a fullscreen program\n", next: nil, engineHasFastSync: false)
    check(hookThenCaptured.first { $0.id == "macpanel" }?.detail.contains("Exclusive full-screen mode") == true, "log doctor: captured display wins")
    let crashLog = hook + "\nwine: Unhandled page fault on read access to 0000000000000000 at address 0000000140001000\n"
    let crash = LogDoctor.diagnose(crashLog, next: .dxvk, engineHasFastSync: false)
    check(crash.first?.id == "crash" && crash.first?.fix == .engine(.dxvk), "log doctor: a crash with a dialog line still recommends the next engine")
    check(crash.last?.isNote == true && crash.filter { !$0.isNote }.map(\.id) == ["crash"], "log doctor: the dialog note comes last and isn't a cause")

    if let repo = ProcessInfo.processInfo.environment["FERRY_REPO"],
       let sources = try? FileManager.default.contentsOfDirectory(atPath: repo + "/Sources") {
        for f in sources where f.hasSuffix(".swift") {
            let text = (try? String(contentsOfFile: repo + "/Sources/" + f, encoding: .utf8)) ?? ""
            let code = text.split(separator: "\n").map { $0.components(separatedBy: "//")[0] }
            check(!code.contains { $0.contains("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS") }, "no WebView2 browser arguments in \(f)")
        }
        let k = (try? String(contentsOfFile: repo + "/Knowledge/ferry/ferry-wine-engine.md", encoding: .utf8)) ?? ""
        check(k.contains("Mac Open and Save panels") && k.contains("Notifications as Mac notifications") && k.contains("Ferry Notifications")
              && k.contains("balloon") && k.count < 4000, "knowledge: the engine article covers panels and notifications")
        let w = (try? String(contentsOfFile: repo + "/Knowledge/known-issues/blank-launcher-webview2.md", encoding: .utf8)) ?? ""
        check(w.contains("Ferry's Wine Engine") && w.count < 4000, "knowledge: the launcher article covers the engine")
    }
}

func runEngineUnpackTests() async {
    let fm = FileManager.default
    let root = tempDir(), src = root.appendingPathComponent("src"), out = root.appendingPathComponent("out")
    defer { try? fm.removeItem(at: root) }
    let notifier = "Ferry Wine.app/Contents/Helpers/Ferry Notifications.app"
    make(src, [notifier + "/Contents/Info.plist", notifier + "/Contents/MacOS/Ferry Notifications", "wine/bin/wine"])
    for p in [notifier, notifier + "/Contents/MacOS/Ferry Notifications"] {
        _ = await Shell.run("/usr/bin/xattr", ["-w", "com.apple.quarantine", "0081;00000000;Test;", src.appendingPathComponent(p).path])
    }
    let archive = root.appendingPathComponent("engine.tar.xz")
    _ = await Shell.run("/usr/bin/tar", ["-cJf", archive.path, "-C", src.path, "."])
    try? fm.createDirectory(at: out, withIntermediateDirectories: true)
    check(await RuntimeManager.unpack(archive, into: out), "engine archive unpacks")
    check(fm.fileExists(atPath: out.appendingPathComponent(notifier + "/Contents/MacOS/Ferry Notifications").path), "Contents/Helpers kept")
    for p in [notifier, notifier + "/Contents/MacOS/Ferry Notifications"] {
        check(await Shell.run("/usr/bin/xattr", ["-p", "com.apple.quarantine", out.appendingPathComponent(p).path]) != 0, "no quarantine on \(p)")
    }
    if ProcessInfo.processInfo.environment["FERRY_DATA_DIR"] == nil {
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].path
        check(Paths.runtimes.path.hasPrefix(support + "/") && !Paths.runtimes.path.hasPrefix(NSTemporaryDirectory()), "engines install under Application Support")
    }
}
