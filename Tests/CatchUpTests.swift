import Foundation

private func fix(_ engine: EngineID, _ graphics: GraphicsAPI = .dx11, arch: PEArch = .x64, fallback: [EngineID] = [.mach9, .dxvk, .wined3d],
                 _ edit: (inout FixContext) -> Void = { _ in }) -> FixContext {
    var s = SettingContext.test(engine: engine, graphics: graphics)
    s.arch = arch
    var c = FixContext(setting: s, fallbackOrder: fallback, lowPowerMode: false, rovSeen: false, learnedTessellation: nil,
                       usesUpstreamDXMT: false, componentInstalled: [])
    edit(&c)
    return c
}

func runCatchUpTests() {
    let wasIntel = Platform.isIntel
    Platform.isIntel = false
    defer { Platform.isIntel = wasIntel }

    func slow(_ c: FixContext) -> FixStep? { TroubleshootFixes.steps(for: .slow, c).first { $0.id == "fastsync" } }
    let msyncOff = slow(fix(.ferry) { $0.setting.engineHasFastSync = true; $0.setting.settings.fastSync = false })
    check(msyncOff?.action == .settings([SettingChange(key: "fastSync", value: "on")]) && msyncOff?.inEffect == false
          && msyncOff?.title == "Fast synchronization (MSync)", "slow: Fast Sync on, on Ferry's Wine Engine with MSync")
    check(slow(fix(.ferry) { $0.setting.engineHasFastSync = true }) == nil, "slow: no Fast Sync card while it's on (on by default)")
    check(slow(fix(.ferry) { $0.setting.engineHasFastSync = false }) == nil, "slow: no Fast Sync on an engine without it")
    check(slow(fix(.mach9) { $0.setting.engineHasFastSync = true; $0.setting.settings.fastSync = false }) != nil, "slow: other engines with MSync too")
    check(Symptom.slow.guide.contains("Fast synchronization (MSync)"), "slow guide: Fast Sync")

    func d3d8(_ version: String? = "v0.7.0", mac: Int = 27, engine: EngineID = .mach9, graphics: GraphicsAPI = .dx8,
              _ edit: (inout GameSettings) -> Void = { _ in }) -> FixStep? {
        let c = fix(engine, graphics, arch: .x86) { $0.setting.mach9Version = version; $0.setting.macOSMajor = mac; edit(&$0.setting.settings) }
        return TroubleshootFixes.steps(for: .slow, c).first { $0.id == "d3d8" }
    }
    let ready = d3d8()
    check(ready?.action == .settings([SettingChange(key: "mach9D3D8Metal", value: "on")]) && ready?.needs == nil && ready?.inEffect == false
          && ready?.title == "DirectX 8 through Metal", "slow: DirectX 8 through Metal on Mach9 0.7.0")
    check(d3d8 { $0.mach9D3D8Metal = true }?.inEffect == true, "slow: DirectX 8 through Metal in effect when on")
    let renderer = d3d8 { $0.mach9Direct3D = "wined3d" }
    check(renderer?.action == .settings([SettingChange(key: "mach9Direct3D", value: ""), SettingChange(key: "mach9D3D8Metal", value: "on")])
          && renderer?.needs == nil && renderer?.detail.contains("Mach9 renderer") == true, "slow: sets Mach9 renderer to Metal first when that blocks it")
    check(d3d8 { $0.mach9Direct3D = "wined3d"; $0.mach9D3D8Metal = true }?.inEffect == false, "slow: not in effect on the WineD3D renderer")
    var walk = SettingContext.test(engine: .mach9, graphics: .dx8)
    walk.arch = .x86; walk.mach9Version = "v0.7.0"; walk.macOSMajor = 27; walk.settings.mach9Direct3D = "wined3d"
    check(renderer.map { AppleChatLogic.refusal($0, walk) } == .some(nil), "slow: the assistant can make the renderer step, in order")
    check(d3d8("v0.6.2")?.needs == "Needs Mach9 0.7.0 or later (Settings ▸ Engines ▸ Update)", "slow: greyed on an older Mach9, with what it needs")
    check(d3d8("v0.6.2", mac: 26)?.needs == "Needs Mach9 0.7.0, which needs macOS 27", "slow: greyed before macOS 27")
    check(d3d8(graphics: .dx9) == nil && d3d8(engine: .wined3d) == nil, "slow: only DirectX 8 games on Mach9")
    check(Symptom.slow.guide.contains("DirectX 8 through Metal"), "slow guide: DirectX 8 through Metal")

    func blank(_ c: FixContext) -> [FixStep] { TroubleshootFixes.steps(for: .blankLauncher, c) }
    let notInstalled = blank(fix(.mach9)).first { $0.id == "engine-ferry" }
    check(notInstalled?.action == .settings([SettingChange(key: "engine", value: "ferry")]) && notInstalled?.needs == SettingsCatalog.ferryEngineNeedsText
          && notInstalled?.detail.contains("EA app") == true && notInstalled?.detail.contains("Battle.net") == true,
          "blank launcher: Ferry's Wine Engine, greyed until installed")
    let installed = blank(fix(.mach9) { $0.setting.ferryEngineInstalled = true; $0.setting.ferryEngineVersion = "11.23-ferry2" })
    check(installed.first { $0.id == "engine-ferry" }?.needs == nil, "blank launcher: Ferry's Wine Engine once installed")
    check(Set(installed.map(\.id)).count == installed.count, "blank launcher: no step twice")
    let next = blank(fix(.mach9, fallback: [.mach9, .ferry]) { $0.setting.ferryEngineInstalled = true })
    check(next.filter { $0.id == "engine-ferry" }.count == 1, "blank launcher: Ferry's Wine Engine once, also when it's the next engine")
    let old = blank(fix(.ferry) { $0.setting.ferryEngineInstalled = true; $0.setting.ferryEngineVersion = "11.23-ferry1" })
    check(!old.contains { $0.id == "engine-ferry" } && old.contains { $0.action == .note && $0.detail.contains("11.23-ferry2") && $0.detail.contains("Settings ▸ Engines") },
          "blank launcher: on an older Ferry's Wine Engine, says to update it")
    let removed = blank(fix(.ferry) { $0.setting.ferryEngineInstalled = false; $0.setting.ferryEngineVersion = nil })
    check(removed.contains { $0.action == .note && $0.detail.contains("Settings ▸ Components") } && !removed.contains { $0.detail.contains("Update it") },
          "blank launcher: set to Ferry's Wine Engine but not installed: install it, not update it")
    let current = blank(fix(.ferry) { $0.setting.ferryEngineInstalled = true; $0.setting.ferryEngineVersion = "11.23-ferry2" })
    check(!current.contains { $0.id == "engine-ferry" || $0.detail.contains("Settings ▸ Engines") }, "blank launcher: nothing more on a current one")
    let linux = blank(fix(.mullion) { $0.setting.settings.linuxEngine = true; $0.setting.linuxEngineInstalled = true })
    check(!linux.contains { $0.id == "engine-ferry" }, "blank launcher: never moves a game off the Linux engine")
    check(!blank(fix(.d3dmetal) { $0.setting.isGDK = true }).contains { $0.id == "engine-ferry" }, "blank launcher: not for Xbox PC games")
    check(Symptom.blankLauncher.guide.contains("Ferry's Wine Engine"), "blank launcher guide: Ferry's Wine Engine")
    Platform.isIntel = true
    check(blank(fix(.dxvk, fallback: [.wined3d, .dxvk])).contains { $0.id == "engine-ferry" }, "blank launcher: offered on Intel Macs too")
    Platform.isIntel = false

    check(TroubleshootFixes.steps(for: .crashes, fix(.ferry, .dx9, arch: .x86)).first?.id == "laa", "crashes: 4 GB first on Ferry's Wine Engine")
    check(Symptom.crashes.guide.contains("Ferry's Wine Engine"), "crashes guide: 4 GB on Ferry's Wine Engine")

    check(SettingsCatalog.entry("vrMetalVR")?.title == "VR (Beta)", "VR (Beta) title")
    let vr = TroubleshootFixes.steps(for: .vrHeadset, fix(.mullion) { $0.componentInstalled = ["metalVR"]; $0.setting.metalVRInstalled = true })
    check(vr.first { $0.id == "metalvr" }?.title == "VR (Beta)", "Troubleshoot's VR step is VR (Beta)")
    check(Symptom.vrHeadset.guide.contains("VR (Beta)") && Symptom.vrHeadset.guide.contains("beta"), "VR guide says beta")
    let fm = FileManager.default
    let repo = URL(fileURLWithPath: ProcessInfo.processInfo.environment["FERRY_REPO"] ?? fm.currentDirectoryPath)
    for file in (try? fm.contentsOfDirectory(atPath: repo.appendingPathComponent("Sources").path)) ?? [] where file.hasSuffix(".swift") {
        let text = (try? String(contentsOf: repo.appendingPathComponent("Sources/" + file), encoding: .utf8)) ?? ""
        check(!text.contains("VR (MetalVR)"), "\(file) names the switch VR (Beta)")
    }

    for (text, where_) in [(Component.ferryWine.detail, "Components"), (RuntimeKind.ferry.blurb, "Engines")] {
        check(["menu bar", "Open and Save panels", "Mac notifications", "Fast synchronization", "sign-in", "Vulkan driver"].allSatisfy(text.contains),
              "\(where_): Ferry's Wine Engine lists its menus, panels, notifications, Fast Sync and launcher sign-ins")
    }
    check(RuntimeKind.ferry.blurb.contains("from 11.23-ferry2"), "Engines ⓘ: says what needs 11.23-ferry2, since it shows next to an installed 11.23-ferry1")
    check(Component.metalVR.title == "MetalVR (VR headsets, beta)" && RuntimeKind.metalvr.title == Component.metalVR.title,
          "MetalVR is labelled beta in Components, Settings ▸ Engines and its update pop-up")
    check(Component.metalVR.detail.contains("A beta: it hasn't been tried with every headset.") && RuntimeKind.metalvr.blurb.contains("A beta: it hasn't been tried with every headset."), "MetalVR's descriptions say beta")
    check(Component.metalVR.rawValue == "metalVR" && RuntimeKind.metalvr.rawValue == "metalvr", "MetalVR's ids unchanged")

    let mic = LogDoctor.diagnose("0040:err:winediag:AudioClient_Initialize Microphone permission was denied. It can be turned on in System Settings, Privacy & Security, Microphone.\n",
                                 next: .dxvk, engineHasFastSync: false)
    check(mic.count == 1 && mic.first?.id == "microphone" && mic.first?.fix == LogFinding.Fix.none
          && mic.first?.detail.contains("Privacy & Security ▸ Microphone") == true, "log doctor: microphone refused")
    let micCrash = LogDoctor.diagnose("0040:err:winediag:AudioClient_Initialize Microphone permission was denied.\nwine: Unhandled page fault on read access\n",
                                      next: .dxvk, engineHasFastSync: false)
    check(micCrash.map(\.id) == ["crash", "microphone"] && micCrash.last?.isNote == true, "log doctor: the microphone is a note, never the cause")
    let vrLog = LogDoctor.diagnose("XR_ERROR_RUNTIME_UNAVAILABLE\n", next: nil, engineHasFastSync: false).first
    check(vrLog?.detail.contains("VR (Beta)") == true, "log doctor: names VR (Beta)")

    func doc(_ path: String) -> String { (try? String(contentsOf: repo.appendingPathComponent("Knowledge/" + path), encoding: .utf8)) ?? "" }
    let manifest = KnowledgeManifest.read(folder: repo.appendingPathComponent("Knowledge"))
    let vrDoc = doc("how-it-works/vr-games.md")
    check(vrDoc.contains("MetalVR (VR headsets, beta)"), "vr-games: the download's name")
    check(vrDoc.contains("VR (Beta)") && !vrDoc.contains("VR (MetalVR)") && vrDoc.contains("hasn't been tried with every headset"), "vr-games: VR (Beta)")
    let engines = doc("how-it-works/engines.md")
    check(engines.contains("Ferry's Wine Engine (beta)") && !engines.contains("Ferry doesn't use it yet"), "engines: Ferry's Wine Engine, Linux engine in use")
    check(doc("how-it-works/graphics-apis.md").contains("DirectX 8 through Metal"), "graphics-apis: DirectX 8 through Metal")
    let updates = doc("how-it-works/engine-updates.md")
    check(updates.contains("What's New") && updates.contains("11.23-ferry2") && updates.contains("Mach9 0.7.0") && updates.contains("DirectX 8 through Metal"),
          "engine-updates: What's New links, Ferry's Wine Engine and Mach9 updates")
    let fixes = doc("ferry/ferry-wine-engine-fixes.md")
    check(manifest?.files.contains("ferry/ferry-wine-engine-fixes.md") == true && fixes.contains("CodeWeavers' open-source Wine")
          && fixes.contains("microphone") && fixes.contains("Edit menu") && fixes.contains("Epic Games Launcher"),
          "ferry-wine-engine-fixes: CodeWeavers' fixes, credited")
    let intro = fixes.components(separatedBy: "\n---\n").last?.components(separatedBy: "\n\n").first ?? ""
    check(intro.contains("11.23-ferry2") && intro.contains("11.23-ferry1"), "ferry-wine-engine-fixes: the intro says they come with 11.23-ferry2")
    let pointer = doc("ferry/ferry-wine-engine.md").components(separatedBy: "\n").first { $0.contains("More fixes in Ferry's Wine Engine") } ?? ""
    check(pointer.contains("11.23-ferry2"), "ferry-wine-engine: points to the fixes doc, with their version")
    check(doc("how-it-works/engine-updates.md").hasPrefix("---\ntitle: What's new in the engines\n"), "engine-updates: neutral title")
    check(doc("how-it-works/graphics-apis.md").contains("- DirectX 1 to 7 can also use the old 3D game fix (dgVoodoo2)."), "graphics-apis: DirectX 1 to 7 line reads whole")
    check(doc("known-issues/blank-launcher-webview2.md").contains("Troubleshoot offers switching to it"), "blank launcher doc: Troubleshoot offers the engine")
    check(doc("known-issues/fast-sync-stall.md").contains("It's slow or stutters"), "fast sync doc: Troubleshoot offers it back on")
    for path in manifest?.files ?? [] {
        let text = doc(path)
        check(!text.contains("CrossOver") && !text.contains("CodeWeavers' Wine") && !text.contains("CodeWeavers bug"), "\(path): no CodeWeavers branding")
    }
}
