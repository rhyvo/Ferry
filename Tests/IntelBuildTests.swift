import Foundation

func runIntelBuildTests() {
    do {
        let was = Platform.isIntel, engine = Platform.ferryEngineInstalled
        defer { Platform.isIntel = was; Platform.ferryEngineInstalled = engine }
        Platform.isIntel = true
        Platform.ferryEngineInstalled = false; check(!Platform.steamWorks, "no Steam on Intel without the engine")
        Platform.ferryEngineInstalled = true; check(Platform.steamWorks, "Steam on Intel with the engine")
        Platform.isIntel = false
        Platform.ferryEngineInstalled = false; check(Platform.steamWorks, "Steam on Apple silicon without the engine")
        Platform.ferryEngineInstalled = true; check(Platform.steamWorks, "Steam on Apple silicon with the engine")
        check(Platform.steamOnIntel.contains("Ferry's Wine Engine (beta)") && Platform.steamOnIntel.contains("Settings ▸ Components"), "steamOnIntel names the engine")
        check(Platform.steamEntryEngine(intel: true) == .ferry && Platform.steamEntryEngine(intel: false) == .d3dmetal, "steam entry engine")
    }
    let saved = Platform.isIntel
    defer { Platform.isIntel = saved }

    check(RuntimeKind.staging.matches("wine-staging-11.15-osx64.tar.xz") && RuntimeKind.staging.matches("wine-staging-11.21-macos-x64.tar.xz")
          && !RuntimeKind.staging.matches("wine-devel-11.21-macos-x64.tar.xz"), "wine staging download names")

    Platform.isIntel = false
    check(EngineID.offered == EngineID.allCases, "apple silicon offers every engine")
    check(RuntimeKind.gptk.availableHere && RuntimeKind.arm64.availableHere && RuntimeKind.x64.availableHere, "apple silicon runtimes")
    check(Component.gptk.availableHere && Component.rosetta.availableHere && Component.metalSharp.availableHere, "apple silicon components")
    check(SetupStep.rosetta.availableHere && SetupStep.gptk.availableHere && SetupStep.gptkTemplate.availableHere, "apple silicon setup steps")
    check(EngineAdvisor.pick(arch: .x64, graphics: .dx12, framework: nil, isExe: true, rosetta: true).engine == .d3dmetal, "apple silicon dx12 on d3dmetal")
    check(GDKGame.engineChoices(x64Installed: false, rosetta: true) == [.auto, .mullion], "apple silicon gdk choices")

    Platform.isIntel = true
    check(RuntimeKind.allCases.filter(\.availableHere) == [.staging, .dxvk, .ferry, .sunshine, .metalvulkan],
          "intel runtimes: staging, dxvk, ferry's wine engine, Sunshine (its own Intel build) and MetalVulkan (Intel only)")
    check(EngineID.offered == [.auto, .dxvk, .wined3d, .ferry], "intel engines: auto, dxvk, wined3d, ferry")
    check(!EngineID.d3dmetal.offeredHere && !EngineID.mullion.offeredHere && !EngineID.mach9.offeredHere, "intel hides apple engines")
    check(!Platform.mach9Available, "intel has no mach9")
    for c in [Component.rosetta, .gptk, .metalSharp, .mach9, .dxvk3, .d3dmetal4, .dxmt] {
        check(!c.availableHere && !Component.isOn(c), "intel component \(c.rawValue) unavailable and off")
    }
    check(Component.staging.availableHere && Component.dxvk.availableHere && Component.visualCpp.availableHere, "intel keeps staging, dxvk, libraries")
    check(SetupStep.allCases.filter(\.availableHere)
          == [.gstreamer, .sevenZip, .staging, .dxvk, .libraries, .stagingTemplate], "intel setup steps")

    func pick(_ arch: PEArch, _ g: GraphicsAPI, framework: String? = nil, isExe: Bool = true) -> EngineID {
        EngineAdvisor.pick(arch: arch, graphics: g, framework: framework, isExe: isExe, rosetta: true).engine
    }
    for g in [GraphicsAPI.dx10, .dx11] {
        check(pick(.x64, g) == .dxvk && pick(.x86, g) == .dxvk, "intel \(g.rawValue) on dxvk")
    }
    for g in [GraphicsAPI.dx9, .dx8, .opengl, .vulkan, .unknown] {
        check(pick(.x64, g) == .wined3d && pick(.x86, g) == .wined3d, "intel \(g.rawValue) on wined3d")
    }
    check(pick(.x64, .dx12) == .dxvk, "intel dx12 tries dxvk without MetalVulkan")
    check(EngineAdvisor.pick(arch: .x64, graphics: .dx12, framework: nil, isExe: true, rosetta: true).reason.contains("MetalVulkan"), "intel dx12 says what it needs")
    check(pick(.x86, .dx9, isExe: false) == .wined3d, "intel installers on wined3d")
    for arch in [PEArch.x86, .x64, .arm64] {
        for g in [GraphicsAPI.dx12, .dx11, .dx10, .dx9, .dx8, .vulkan, .opengl, .unknown] {
            for framework in [nil, "Clickteam Fusion", GDKGame.framework] {
                let best = pick(arch, g, framework: framework)
                check(best.offeredHere, "intel never picks \(best.rawValue) (\(arch) \(g.rawValue))")
                let order = EngineAdvisor.fallbacks(after: best, arch: arch, graphics: g, rosetta: true, framework: framework)
                check(order.allSatisfy { [.dxvk, .wined3d].contains($0) }, "intel fallbacks \(order) (\(arch) \(g.rawValue))")
            }
        }
    }

    check(GDKGame.engineChoices(x64Installed: true, rosetta: true) == [.auto], "intel offers no gdk engine")
    check(EngineAdvisor.pick(arch: .x64, graphics: .dx12, framework: GDKGame.framework, isExe: true, rosetta: true).reason == GDKGame.intelMessage,
          "intel gdk pick explains")
    let gdk = tempDir()
    try? Data("<Game><ExecutableList><Executable Name=\"Game.exe\" Id=\"Game\"/></ExecutableList></Game>".utf8)
        .write(to: gdk.appendingPathComponent("MicrosoftGame.config"))
    try? Data(count: 4096).write(to: gdk.appendingPathComponent("Game.exe"))
    let report = Analyzer.analyze(exe: gdk.appendingPathComponent("Game.exe"), root: gdk, candidates: [], rosetta: true)
    check(report.verdict == .wontWork && report.findings.contains { $0.level == .blocker && $0.text == GDKGame.intelMessage },
          "intel refuses gdk games")

    var c = SettingContext(settings: GameSettings(), engine: .dxvk, graphics: .dx11, arch: .x64, dgVoodooInstalled: false,
                           kosmicKrispAvailable: false, intelMullionInstalled: false, mach9Available: false,
                           sharedEnvironmentOwner: nil, noun: "game", rosettaAvailable: true, betaDXVKInstalled: false,
                           dxmtInstalled: false, legacyDirectXInstalled: false, webView2Installed: false, usesSDKXAudio2: false,
                           hasFrameLimiter: true, displayHz: 60, betaDXVKVersion: nil, upstreamDXMTVersion: nil)
    check(c.engineChoices == [.auto, .dxvk, .wined3d, .ferry], "intel engine picker")
    for key in ["dxmtUpstream", "advertiseAVX", "metalFX"] { check(!c.applies(key), "intel hides \(key)") }
    c.engine = .wined3d
    check(!c.applies("dxmtUpstream"), "intel hides dxmt on wined3d")

    let fix = FixContext(setting: c, fallbackOrder: [.wined3d, .dxvk], lowPowerMode: false, rovSeen: false,
                         learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [], antiCheat: AntiCheat.Report(found: ["Easy Anti-Cheat"]))
    for symptom in Symptom.allCases {
        for step in TroubleshootFixes.steps(for: symptom, fix) {
            switch step.action {
            case .settings(let changes), .install(_, let changes):
                check(!changes.contains { $0.key == "engine" && !(EngineID(rawValue: $0.value)?.offeredHere ?? false) }, "intel troubleshoot \(step.id) engine")
                check(!changes.contains { $0.key == "linuxEngine" || $0.key == "dxmtUpstream" }, "intel troubleshoot \(step.id) apple-only setting")
            default: break
            }
            if case .install(let component, _) = step.action {
                let listed = Component(rawValue: component)
                check(listed?.listedHere != false && (listed?.availableHere != false || step.needs != nil), "intel troubleshoot \(step.id) installs \(component)")
            }
            check(!step.detail.contains("set the game's engine to Mullion"), "intel troubleshoot \(step.id) text")
        }
    }
    check(!AntiCheat.linuxWhy.contains("Mullion") && !AntiCheat.multiplayerNote.contains("Mullion"), "intel anti-cheat text")
}
