import Foundation

func runMetalVulkanTests() async {
    let wasIntel = Platform.isIntel, wasNeeds = MetalVulkan.macNeedsHere, wasInstalled = MetalVulkan.installed
    let wasEngine = Platform.ferryEngineInstalled
    defer {
        Platform.isIntel = wasIntel; MetalVulkan.macNeedsHere = wasNeeds; MetalVulkan.installed = wasInstalled
        Platform.ferryEngineInstalled = wasEngine
    }
    typealias GPU = MetalVulkan.GPU

    let amd = GPU(name: "AMD Radeon Pro 5500M", metal3: true, argumentBuffersTier2: true)
    let vega = GPU(name: "Radeon Pro Vega 20", metal3: true, argumentBuffersTier2: true)
    let polaris = GPU(name: "AMD Radeon Pro 560X", metal3: false, argumentBuffersTier2: true)
    let uhd = GPU(name: "Intel(R) UHD Graphics 630", metal3: true, argumentBuffersTier2: true)
    check(MetalVulkan.macNeeds(macOSMajor: 15, gpus: [uhd, amd]) == nil, "AMD 5000-series with Metal 3 on macOS 15 qualifies")
    check(MetalVulkan.macNeeds(macOSMajor: 26, gpus: [vega]) == nil, "Vega qualifies")
    check(MetalVulkan.macNeeds(macOSMajor: 14, gpus: [amd]) == MetalVulkan.needsMacOS, "macOS 14: needs macOS 15")
    check(MetalVulkan.needsMacOS == "Needs macOS 15 or later" && MetalVulkan.needsAMD == "Needs AMD graphics that support Metal 3", "needs wording")
    check(MetalVulkan.macNeeds(macOSMajor: 15, gpus: [uhd]) == MetalVulkan.needsAMD, "Intel graphics don't qualify, even with Metal 3")
    check(MetalVulkan.macNeeds(macOSMajor: 15, gpus: [uhd, polaris]) == MetalVulkan.needsAMD, "Polaris (no Metal 3) doesn't qualify")
    check(MetalVulkan.macNeeds(macOSMajor: 15, gpus: [GPU(name: "AMD Radeon RX 6800", metal3: true, argumentBuffersTier2: false)]) == MetalVulkan.needsAMD,
          "tier 1 argument buffers don't qualify")
    check(MetalVulkan.macNeeds(macOSMajor: 15, gpus: []) == MetalVulkan.needsAMD, "no GPU: needs AMD")
    check(MetalVulkan.needs(installed: false, macNeeds: nil) == MetalVulkan.needsInstall, "qualifies, not installed: install")
    check(MetalVulkan.needs(installed: true, macNeeds: nil) == nil, "qualifies and installed: ready")
    check(MetalVulkan.needs(installed: true, macNeeds: MetalVulkan.needsAMD) == MetalVulkan.needsAMD, "the Mac comes first")

    check(RuntimeKind.metalvulkan.matches("vkd3d-proton-v8.1-x86_64.tar.zst") && !RuntimeKind.metalvulkan.matches("vkd3d-proton-v8.1-arm64.tar.zst")
          && !RuntimeKind.metalvulkan.matches("moltenvk-v8.1-universal.tar.zst") && !RuntimeKind.metalvulkan.matches("dxvk-v8.1-x86_64.tar.zst"),
          "matches only the x86_64 vkd3d-proton package")
    check(RuntimeKind.metalvulkan.repo == "metalsharp/MetalVulkan", "repo")
    check(!RuntimeKind.metalvulkan.hasEnvironment && !RuntimeKind.metalvulkan.needsRosetta, "not a Wine build")
    let v81 = MetalVulkan.files(tag: "v8.1")
    check(MetalVulkan.pinnedTags == ["v8.1"] && v81?.map(\.name) == ["vkd3d-proton-v8.1-x86_64.tar.zst", "moltenvk-v8.1-universal.tar.zst"]
          && v81?.map(\.sha256) == ["639c9ea71cc2edb8891a052843b7e395fac5d2e23d90563bab19d71663708628", "baae39e47712eb96b91826c9af0baf8f151bd7d25581c620aa5a71b330436f3a"]
          && v81?.map(\.size) == [4_041_958, 17_919_602], "pinned v8.1: names, sizes, SHA-256s")
    check(MetalVulkan.tagToInstall(wanted: nil) == "v8.1", "first install: the newest pinned release")
    check(MetalVulkan.tagToInstall(wanted: "v8.1") == "v8.1", "reinstall or Go Back to a pinned release")
    check(MetalVulkan.tagToInstall(wanted: "v9.0") == nil && MetalVulkan.tagToInstall(wanted: "v8.0") == nil, "an unpinned release is never installed")
    check(MetalVulkan.downloadURL(tag: "v8.1", file: "moltenvk-v8.1-universal.tar.zst")?.absoluteString
          == "https://github.com/metalsharp/MetalVulkan/releases/download/v8.1/moltenvk-v8.1-universal.tar.zst",
          "fixed address in the release, so a release missing from the list still installs")
    check(MetalVulkan.update(installed: "v8.1", newestOnGitHub: "v9.0") == (nil, "v9.0"), "update check: a newer unpinned one waits for Ferry")
    check(MetalVulkan.update(installed: "v8.1", newestOnGitHub: "v8.1") == (nil, nil), "update check: nothing newer")
    check(MetalVulkan.update(installed: "v8.0", newestOnGitHub: "v9.0") == ("v8.1", "v9.0"), "update check: offers the pinned one, the rest waits")
    check(MetalVulkan.update(installed: "v8.0", newestOnGitHub: "v8.1") == ("v8.1", nil), "update check: a pinned newer one is offered")
    check(MetalVulkan.update(installed: "v8.1", newestOnGitHub: nil) == (nil, nil), "update check: GitHub unreachable")
    check(MetalVulkan.goBackChoices(["v8.0", "v8.1", "v7.2"]) == ["v8.1"], "Go Back lists only pinned releases")
    check(MetalVulkan.waitsText("v9.0").contains("v9.0") && MetalVulkan.waitsText("v9.0").contains("Ferry update"), "says it comes with a Ferry update")
    let rm = (try? String(contentsOfFile: "Sources/RuntimeManager.swift", encoding: .utf8)) ?? ""
    check(rm.contains("MetalVulkan.tagToInstall(wanted: wanted)") && !rm.contains("digest"), "install uses only the pinned table, never a GitHub digest")
    check(rm.contains("if kind == .metalvulkan, let l = latest[kind], MetalVulkan.files(tag: l) == nil { return false }"), "updateAvailable: pinned tags only")
    check(rm.contains("MetalVulkan.goBackChoices([$0.tag])"), "Go Back's list is filtered to pinned tags")

    do {
        let dir = tempDir()
        let tree = dir.appendingPathComponent("pkg/x86_64-windows", isDirectory: true)
        try? FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        try? Data("dll".utf8).write(to: tree.appendingPathComponent("d3d12.dll"))
        let archive = dir.appendingPathComponent("vkd3d-proton-v8.1-x86_64.tar.zst")
        _ = await Shell.run("/usr/bin/tar", ["-cf", archive.path, "-C", dir.path, "pkg"])
        let fake = dir.appendingPathComponent("7zz")
        try? "#!/bin/sh\n[ \"$1\" = x ] && [ \"$2\" = -y ] || exit 7\nout=\"${3#-o}\"\ncp \"$4\" \"$out/$(basename \"$4\" .zst)\"\n".write(to: fake, atomically: true, encoding: .utf8)
        _ = await Shell.run("/bin/chmod", ["+x", fake.path])
        let staging = dir.appendingPathComponent("staging", isDirectory: true)
        try? FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let ok = await RuntimeManager.unpackZstd(archive, into: staging, sevenZip: fake)
        check(ok && FileManager.default.fileExists(atPath: staging.appendingPathComponent("pkg/x86_64-windows/d3d12.dll").path), ".tar.zst unpacks through 7zz then tar")
        check(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("staging.zst").path), "7zz's work folder is removed")
    }

    func fixme(_ v: String?) -> (String, Bool) { let r = MetalVulkan.withoutFixme(v); return (r.value, r.changed) }
    check(fixme(nil) == ("fixme-all", true) && fixme("") == ("fixme-all", true), "unset: fixme-all")
    check(fixme("fixme-all") == ("fixme-all", false) && fixme("-all") == ("-all", false), "already off: unchanged")
    check(fixme("fixme-all,err+all") == ("fixme-all,err+all", false), "err doesn't turn fixme back on")
    check(fixme("fixme+all") == ("fixme+all,fixme-all", true), "fixme+all: turned off after it")
    check(fixme("err+all,fixme+all") == ("err+all,fixme+all,fixme-all", true), "Wine's defaults: turned off")
    check(fixme("-all,+relay") == ("-all,+relay,fixme-relay", true) && fixme("-all,relay") == ("-all,relay,fixme-relay", true),
          "a channel turned on after -all: fixme off for that channel")
    check(fixme("+vulkan") == ("+vulkan,fixme-all,fixme-vulkan", true), "+vulkan: fixme off for vulkan and the default")
    check(fixme("fixme+vulkan") == ("fixme+vulkan,fixme-all,fixme-vulkan", true), "fixme+vulkan: off again")
    check(fixme("warn+heap") == ("warn+heap,fixme-all,fixme-heap", true), "warn+heap takes the default's fixme: off for heap too")
    check(fixme("-all,+vulkan,+relay,fixme-relay,warn+heap") == ("-all,+vulkan,+relay,fixme-relay,warn+heap,fixme-vulkan", true),
          "several channels: only those left with fixme on")
    check(fixme("+vulkan,+relay,+d3d12") == ("+vulkan,+relay,+d3d12,fixme-all,fixme-vulkan,fixme-relay,fixme-d3d12", true), "several channels turned on")
    check(fixme("fixme-all,+d3d12,trace+dxgi,fixme-d3d12") == ("fixme-all,+d3d12,trace+dxgi,fixme-d3d12", false), "already off everywhere: unchanged")
    check(fixme("game.exe:+vulkan") == ("game.exe:+vulkan,fixme-all,fixme-vulkan", true), "a process item counts as applying")
    check(fixme("bogus+vulkan") == ("bogus+vulkan,fixme-all", true), "an unknown class is skipped, as Wine does")

    do {
        var overrides = "dxgi,d3d9,d3d10core,d3d11,d3d12=b", env: [String: String] = ["WINEDEBUG": "fixme-all"]
        let driver = URL(fileURLWithPath: "/x/moltenvk/MoltenVK_icd.json")
        MetalVulkan.startEnvironment(overrides: &overrides, env: &env, vkd3d: true, driver: driver)
        check(overrides == "d3d9=b;d3d12,d3d12core,dxgi,d3d11,d3d10core=n,b", "overrides: the five DLLs from the game's folder first")
        check(env["VK_DRIVER_FILES"] == driver.path && env["VK_ICD_FILENAMES"] == driver.path, "VK_DRIVER_FILES and VK_ICD_FILENAMES")
        env["WINEDEBUG"] = "+vulkan"
        MetalVulkan.finishEnvironment(&env, vkd3d: true)
        check(env["WINEDEBUG"] == "+vulkan,fixme-all,fixme-vulkan", "WINEDEBUG: fixme off after the game's own")
        var plain = "dxgi,d3d9,d3d10core,d3d11,d3d12=b", plainEnv: [String: String] = ["WINEDEBUG": "+vulkan"]
        MetalVulkan.startEnvironment(overrides: &plain, env: &plainEnv, vkd3d: false, driver: nil)
        MetalVulkan.finishEnvironment(&plainEnv, vkd3d: false)
        check(plain == "dxgi,d3d9,d3d10core,d3d11,d3d12=b" && plainEnv == ["WINEDEBUG": "+vulkan"], "not used: nothing changes")
        var driverOnly = "dxgi,d3d10core,d3d11=n,b;d3d9,d3d12=b", driverEnv: [String: String] = [:]
        MetalVulkan.startEnvironment(overrides: &driverOnly, env: &driverEnv, vkd3d: false, driver: driver)
        check(driverOnly == "dxgi,d3d10core,d3d11=n,b;d3d9,d3d12=b" && driverEnv["VK_DRIVER_FILES"] == driver.path, "the driver alone, for a Vulkan game")
        check(DLLOverrides.setting(["dxgi"], to: "n,b", in: "dxgi,d3d11=b") == "d3d11=b;dxgi=n,b", "the shared load-order helper")
        let app = (try? String(contentsOfFile: "Sources/AppModel.swift", encoding: .utf8)) ?? ""
        check(app.contains("MetalVulkan.startEnvironment(") && app.contains("MetalVulkan.finishEnvironment(&env, vkd3d: vkd3d)"), "environment(for:) uses both")
    }

    do {
        let root = tempDir(), fm = FileManager.default
        let drv = root.appendingPathComponent("moltenvk-v8.1-universal", isDirectory: true), dl = root.appendingPathComponent("pkg/x86_64-windows", isDirectory: true)
        try? fm.createDirectory(at: drv, withIntermediateDirectories: true)
        try? fm.createDirectory(at: dl, withIntermediateDirectories: true)
        check(MetalVulkan.installedFiles(root: root, binDir: "moltenvk-v8.1-universal", dllDir: "pkg/x86_64-windows") == nil, "empty: not installed")
        try? Data("{}".utf8).write(to: drv.appendingPathComponent("MoltenVK_icd.json"))
        try? Data().write(to: drv.appendingPathComponent("libMoltenVK.dylib"))
        for d in MetalVulkan.dlls.dropLast() { try? Data().write(to: dl.appendingPathComponent(d + ".dll")) }
        check(MetalVulkan.installedFiles(root: root, binDir: "moltenvk-v8.1-universal", dllDir: "pkg/x86_64-windows") == nil, "a DLL missing: not installed")
        try? Data().write(to: dl.appendingPathComponent("d3d10core.dll"))
        check(MetalVulkan.installedFiles(root: root, binDir: "moltenvk-v8.1-universal", dllDir: "pkg/x86_64-windows")?.dlls.path == dl.path, "all there: installed")
        check(MetalVulkan.installedFiles(root: root, binDir: nil, dllDir: "pkg/x86_64-windows") == nil, "no record: not installed")
        check(rm.contains("MetalVulkan.installed = metalVulkanFiles() != nil"), "the analyzer's flag is the files check")
    }

    var s = GameSettings()
    check(s.ferryVKD3D && s.ferryVulkanDriver == "", "defaults: DirectX 12 on, built-in MoltenVK")
    Platform.isIntel = true
    func uses(_ s: GameSettings, _ e: EngineID = .ferry, _ g: GraphicsAPI = .dx12, _ a: PEArch = .x64, ready: Bool = true) -> Bool {
        MetalVulkan.usesVKD3D(settings: s, engine: e, drawsWith: g, arch: a, ready: ready)
    }
    check(uses(s), "64-bit DirectX 12 on Ferry's Wine Engine uses it")
    check(!uses(s, .dxvk) && !uses(s, .wined3d), "other engines don't")
    check(!uses(s, .ferry, .dx11) && !uses(s, .ferry, .vulkan) && !uses(s, .ferry, .unknown), "only DirectX 12 games")
    check(!uses(s, .ferry, .dx12, .x86), "32-bit games don't")
    check(!uses(s, ready: false), "not without MetalVulkan ready")
    s.ferryVKD3D = false
    check(!uses(s), "not with the setting off")
    check(!MetalVulkan.usesDriver(settings: s, engine: .ferry, vkd3d: false, ready: true), "built-in MoltenVK by default")
    s.ferryVulkanDriver = "metalvulkan"
    check(MetalVulkan.usesDriver(settings: s, engine: .ferry, vkd3d: false, ready: true), "MetalVulkan's MoltenVK when chosen")
    check(!MetalVulkan.usesDriver(settings: s, engine: .ferry, vkd3d: false, ready: false) && !MetalVulkan.usesDriver(settings: s, engine: .dxvk, vkd3d: false, ready: true),
          "the driver only when ready, on Ferry's Wine Engine")
    check(MetalVulkan.usesDriver(settings: GameSettings(), engine: .ferry, vkd3d: true, ready: true), "vkd3d-proton always uses MetalVulkan's MoltenVK")
    Platform.isIntel = false
    check(!uses(GameSettings()) && !MetalVulkan.usesDriver(settings: s, engine: .ferry, vkd3d: true, ready: true), "never on Apple silicon")

    let old = try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8))
    check(old?.ferryVKD3D == true && old?.ferryVulkanDriver == "", "old settings: DirectX 12 on, built-in MoltenVK")
    var changed = GameSettings(); changed.ferryVKD3D = false; changed.ferryVulkanDriver = "metalvulkan"
    let back = (try? JSONEncoder().encode(changed)).flatMap { try? JSONDecoder().decode(GameSettings.self, from: $0) }
    check(back?.ferryVKD3D == false && back?.ferryVulkanDriver == "metalvulkan", "settings round-trip")

    let driver = SettingsCatalog.entry("ferryVulkanDriver")!, dx12 = SettingsCatalog.entry("ferryVKD3D")!
    check(dx12.title == "DirectX 12 through vkd3d-proton" && driver.title == "Vulkan driver", "titles")
    check(driver.choices.map(\.label) == ["MoltenVK (built in)", "MetalVulkan's MoltenVK"], "driver choices")
    check(dx12.info.contains("d3d12, d3d12core, dxgi, d3d11 and d3d10core") && dx12.info.contains("never replaced") && dx12.info.contains("Not yet tried"),
          "DirectX 12's ⓘ says what goes where")
    func ctx(_ e: EngineID = .ferry, _ g: GraphicsAPI = .dx12, arch: PEArch = .x64, needs: String? = nil) -> SettingContext {
        var c = SettingContext.test(engine: e, graphics: g); c.arch = arch; c.metalVulkanNeeds = needs; return c
    }
    Platform.isIntel = true
    check(driver.appliesTo(ctx()) && driver.needs(ctx()) == nil && dx12.appliesTo(ctx()) && dx12.needs(ctx()) == nil, "ready on Ferry's Wine Engine")
    check(driver.appliesTo(ctx(.ferry, .vulkan)) && !dx12.appliesTo(ctx(.ferry, .vulkan)), "the driver for every game on the engine, DirectX 12 only for DirectX 12")
    check(!driver.appliesTo(ctx(.dxvk)) && !dx12.appliesTo(ctx(.wined3d)), "hidden on other engines")
    for n in [MetalVulkan.needsMacOS, MetalVulkan.needsAMD, MetalVulkan.needsInstall] {
        check(driver.appliesTo(ctx(needs: n)) && driver.needs(ctx(needs: n)) == n && dx12.needs(ctx(needs: n)) == n, "greyed: \(n)")
        check(driver.needsTexts.contains(n) && dx12.needsTexts.contains(n), "needsTexts list \(n)")
    }
    check(dx12.needs(ctx(arch: .x86)) == MetalVulkan.needs64bit && dx12.needsTexts.contains(MetalVulkan.needs64bit), "32-bit: needs a 64-bit game")
    check(ctx(arch: .x86).needs("ferryVKD3D") == "Needs a 64-bit game", "shown with the noun")
    Platform.isIntel = false
    check(!driver.appliesTo(ctx()) && !dx12.appliesTo(ctx()), "absent on Apple silicon")

    check(Component.metalVulkan.tier == .optional && Component.metalVulkan.runtime == .metalvulkan, "optional, MetalVulkan's runtime")
    check(!Component.metalVulkan.listedHere && Component.metalVulkan.needs == nil && !RuntimeKind.metalvulkan.availableHere, "not listed on Apple silicon")
    Platform.isIntel = true
    MetalVulkan.macNeedsHere = nil
    check(Component.metalVulkan.availableHere && Component.metalVulkan.listedHere && Component.metalVulkan.needs == nil, "available on an Intel Mac that qualifies")
    if UserDefaults.standard.object(forKey: Component.metalVulkan.defaultsKey) == nil {
        check(!Component.isOn(.metalVulkan), "never ticked by default")
    }
    MetalVulkan.macNeedsHere = MetalVulkan.needsAMD
    check(!Component.metalVulkan.availableHere && Component.metalVulkan.listedHere && Component.metalVulkan.needs == translated(MetalVulkan.needsAMD)
          && Component.metalVulkan.englishNeeds == MetalVulkan.needsAMD, "greyed on an Intel Mac without AMD graphics")
    check(!Component.isOn(.metalVulkan), "never installed where it can't run")
    check(Component.metalVulkan.detail.contains("checksums") && Component.metalVulkan.detail.contains("macOS 15"), "the component says where it's from and what it needs")

    func pick(_ arch: PEArch = .x64, _ g: GraphicsAPI = .dx12) -> EngineAdvisor.Pick {
        EngineAdvisor.pick(arch: arch, graphics: g, framework: nil, isExe: true, rosetta: true)
    }
    MetalVulkan.macNeedsHere = nil; MetalVulkan.installed = true; Platform.ferryEngineInstalled = true
    check(pick().engine == .ferry && pick().reason.contains("vkd3d-proton"), "Auto: Ferry's Wine Engine with vkd3d-proton")
    check(pick(.x86).engine == .dxvk, "32-bit DirectX 12 stays on DXVK")
    check(pick(.x64, .dx11).engine == .dxvk, "DirectX 11 unchanged")
    Platform.ferryEngineInstalled = false
    check(pick().engine == .dxvk, "not without Ferry's Wine Engine")
    Platform.ferryEngineInstalled = true; MetalVulkan.installed = false
    check(pick().engine == .dxvk && pick().reason.contains("MetalVulkan"), "not without MetalVulkan; says what it needs")
    MetalVulkan.installed = true; MetalVulkan.macNeedsHere = MetalVulkan.needsAMD
    check(pick().engine == .dxvk, "not on a Mac that doesn't qualify")
    MetalVulkan.macNeedsHere = nil
    Platform.isIntel = false
    check(pick().engine == .d3dmetal, "Apple silicon unchanged")

    check(!Symptom.shownHere.contains(.dx12Intel), "not listed on Apple silicon")
    Platform.isIntel = true
    check(Symptom.shownHere.contains(.dx12Intel) && Symptom.dx12Intel.title == "A DirectX 12 game won't start on an Intel Mac", "listed on Intel")
    func steps(_ e: EngineID = .dxvk, installed: Bool, needs: String? = nil, ferry: Bool = true, edit: (inout GameSettings) -> Void = { _ in }) -> [FixStep] {
        MetalVulkan.macNeedsHere = needs
        var c = ctx(e, needs: needs ?? (installed ? nil : MetalVulkan.needsInstall))
        c.ferryEngineInstalled = ferry
        edit(&c.settings)
        let fix = FixContext(setting: c, fallbackOrder: [.dxvk, .wined3d, .ferry], lowPowerMode: false, rovSeen: false, learnedTessellation: nil,
                             usesUpstreamDXMT: false, componentInstalled: installed ? ["metalVulkan"] : [])
        return TroubleshootFixes.steps(for: .dx12Intel, fix)
    }
    let install = steps(installed: false).first { $0.id == "metalvulkan" }
    check(install?.action == .install(component: "metalVulkan", then: [SettingChange(key: "engine", value: "ferry"), SettingChange(key: "ferryVKD3D", value: "on")])
          && install?.needs == nil, "install, then Ferry's Wine Engine with DirectX 12 through vkd3d-proton")
    check(steps(installed: false, needs: MetalVulkan.needsAMD).first { $0.id == "metalvulkan" }?.needs == translated(MetalVulkan.needsAMD), "install greyed with what the Mac lacks")
    check(steps(installed: false, ferry: false).first { $0.id == "metalvulkan" }?.needs != nil, "install greyed until Ferry's Wine Engine is installed")
    let toEngine = steps(installed: true).first { $0.id == "engine-ferry" }
    check(toEngine?.action == .settings([SettingChange(key: "engine", value: "ferry"), SettingChange(key: "ferryVKD3D", value: "on")]) && toEngine?.needs == nil,
          "installed: switch to Ferry's Wine Engine")
    let toggle = steps(.ferry, installed: true) { $0.ferryVKD3D = false }.first { $0.id == "vkd3d" }
    check(toggle?.action == .settings([SettingChange(key: "ferryVKD3D", value: "on")]) && toggle?.inEffect == false, "on the engine: turn the setting on")
    check(steps(.ferry, installed: true).first { $0.id == "vkd3d" }?.inEffect == true, "already on: in effect")
    check(steps(installed: false).contains { $0.id == "log" } && steps(installed: false).contains { $0.detail.contains("fixme") }, "the log, and the fixme note")
    func stepsFor(_ g: GraphicsAPI, _ arch: PEArch) -> [FixStep] {
        MetalVulkan.macNeedsHere = nil
        var c = ctx(.dxvk, g, arch: arch, needs: MetalVulkan.needsInstall)
        c.ferryEngineInstalled = true
        return TroubleshootFixes.steps(for: .dx12Intel, FixContext(setting: c, fallbackOrder: [.dxvk], lowPowerMode: false, rovSeen: false,
                                                                     learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: []))
    }
    let thirtyTwo = stepsFor(.dx12, .x86)
    check(!thirtyTwo.contains { $0.id == "metalvulkan" || $0.id == "engine-ferry" } && thirtyTwo.contains { $0.detail.contains("32-bit") }
          && thirtyTwo.contains { $0.id == "log" }, "32-bit: a note and the log, nothing to install")
    let notDX12 = stepsFor(.dx11, .x64)
    check(!notDX12.contains { $0.id == "metalvulkan" || $0.id == "engine-ferry" } && notDX12.contains { $0.detail.contains("didn't find DirectX 12") },
          "not DirectX 12: a note, nothing to install")
    Platform.isIntel = false
    check(steps(installed: false).isEmpty, "nothing on Apple silicon")
    MetalVulkan.macNeedsHere = wasNeeds

    let texel = "418.580:0020:0024:err:vkd3d-proton:vkd3d_init_device_caps: Lacking support for single texel alignment."
    let crash = "0024:err:vulkan:vkGetPhysicalDeviceProperties2 Exception 0xc0000005 in Unix call."
    let found = LogDoctor.diagnose("noise\n\(texel)\n\(crash)\nmore", next: .dxvk, engineHasFastSync: false)
    check(found.contains { $0.id == "vkd3d-driver" && $0.evidence == texel && $0.fix == .none && $0.detail.contains("MetalVulkan") }, "single texel alignment recognised")
    check(found.contains { $0.id == "vkd3d-fixme" && $0.evidence == crash && $0.detail.contains("WINEDEBUG") }, "the fixme crash recognised")
    check(LogDoctor.diagnose("err:vulkan:something else", next: nil, engineHasFastSync: false).isEmpty, "other vulkan lines aren't")

    let fm = FileManager.default
    let root = tempDir(), source = root.appendingPathComponent("pkg", isDirectory: true), game = root.appendingPathComponent("game", isDirectory: true)
    try? fm.createDirectory(at: source, withIntermediateDirectories: true)
    try? fm.createDirectory(at: game, withIntermediateDirectories: true)
    for d in MetalVulkan.dlls { try? Data("metalvulkan \(d) 1".utf8).write(to: source.appendingPathComponent(d + ".dll")) }
    try? Data("the game's own dxgi".utf8).write(to: game.appendingPathComponent("dxgi.dll"))
    func text(_ name: String) -> String? { try? String(contentsOf: game.appendingPathComponent(name), encoding: .utf8) }
    var o = MetalVulkan.apply(folder: game, source: source)
    check(o.ours == ["d3d12", "d3d12core", "d3d11", "d3d10core"] && o.skipped == ["dxgi"] && o.unwritable == nil, "places four, skips the game's dxgi")
    check(text("dxgi.dll") == "the game's own dxgi" && text("d3d12.dll") == "metalvulkan d3d12 1", "the game's own left as it was")
    check(MetalVulkan.readManifest(game).entries.keys.sorted() == ["d3d10core.dll", "d3d11.dll", "d3d12.dll", "d3d12core.dll"], "the record lists Ferry's copies")
    check(text(MetalVulkan.manifestName)?.hasPrefix(MetalVulkan.marker) == true, "the record is marked")
    o = MetalVulkan.apply(folder: game, source: source)
    check(o.ours.count == 4 && o.skipped == ["dxgi"], "again: nothing changes")
    try? Data("metalvulkan d3d12 2".utf8).write(to: source.appendingPathComponent("d3d12.dll"))
    try? Data("reshade over it".utf8).write(to: game.appendingPathComponent("d3d11.dll"))
    o = MetalVulkan.apply(folder: game, source: source)
    check(text("d3d12.dll") == "metalvulkan d3d12 2", "Ferry's older copy is replaced")
    check(text("d3d11.dll") == "reshade over it" && o.skipped.sorted() == ["d3d11", "dxgi"] && MetalVulkan.readManifest(game).entries["d3d11.dll"] == nil,
          "a copy changed since is left alone and forgotten")
    let lines = MetalVulkan.logLines(o, tag: "v8.1", winedebug: "+vulkan,fixme-all,fixme-vulkan", ownChanged: true)
    check(lines.first?.hasPrefix(MetalVulkan.logPrefix) == true && lines.contains { $0.contains("dxgi.dll") && $0.contains("isn't Ferry's") }
          && lines.contains { $0.contains("fixme messages are off") && $0.contains("WINEDEBUG=+vulkan,fixme-all,fixme-vulkan") && $0.contains("game's own") },
          "log lines: on, what was left, fixme (changed)")
    let plainLines = MetalVulkan.logLines(o, tag: "v8.1", winedebug: "fixme-all", ownChanged: false)
    check(plainLines.contains { $0.contains("fixme messages are off") && !$0.contains("game's own") }, "the fixme line is there every time")
    o = MetalVulkan.apply(folder: game, source: nil)
    check(!fm.fileExists(atPath: game.appendingPathComponent("d3d12.dll").path) && !fm.fileExists(atPath: game.appendingPathComponent("d3d12core.dll").path)
          && !fm.fileExists(atPath: game.appendingPathComponent("d3d10core.dll").path), "off: Ferry's copies go")
    check(text("dxgi.dll") == "the game's own dxgi" && text("d3d11.dll") == "reshade over it" && text(MetalVulkan.manifestName) == nil,
          "off: the game's own and changed ones stay; the record goes")
    try? Data("someone else's".utf8).write(to: game.appendingPathComponent(MetalVulkan.manifestName))
    o = MetalVulkan.apply(folder: game, source: source)
    check(o.ours.isEmpty && !fm.fileExists(atPath: game.appendingPathComponent("d3d12.dll").path) && text(MetalVulkan.manifestName) == "someone else's",
          "a record Ferry didn't write: left alone, nothing placed")
    _ = MetalVulkan.apply(folder: game, source: nil)
    check(text(MetalVulkan.manifestName) == "someone else's", "and never removed")
    try? fm.removeItem(at: game.appendingPathComponent(MetalVulkan.manifestName))
    let outside = root.appendingPathComponent("outside.txt"), notes = game.appendingPathComponent("notes.txt")
    try? Data("keep".utf8).write(to: outside)
    try? Data("keep".utf8).write(to: notes)
    let planted = [MetalVulkan.marker, "../outside.txt \(ModFiles.sha256(outside))", "notes.txt \(ModFiles.sha256(notes))",
                   "dxgi.dll \(ModFiles.sha256(game.appendingPathComponent("dxgi.dll")))"].joined(separator: "\n") + "\n"
    try? planted.write(to: game.appendingPathComponent(MetalVulkan.manifestName), atomically: true, encoding: .utf8)
    check(MetalVulkan.readManifest(game).ignored.count == 2 && MetalVulkan.readManifest(game).entries.keys.sorted() == ["dxgi.dll"], "only the five names are read")
    o = MetalVulkan.apply(folder: game, source: nil)
    check(text("notes.txt") == "keep" && (try? String(contentsOf: outside, encoding: .utf8)) == "keep", "listed paths and other names are never deleted")
    check(o.ignored.count == 2 && MetalVulkan.logLines(o, tag: nil, winedebug: "fixme-all", ownChanged: false).filter { $0.contains("ignored a line") }.count == 2,
          "and they're logged")

    let docPath = "Knowledge/how-it-works/directx-12-intel-macs.md"
    let doc = (try? String(contentsOfFile: docPath, encoding: .utf8)) ?? ""
    let manifest = (try? String(contentsOfFile: "Knowledge/manifest.json", encoding: .utf8)) ?? ""
    check(!doc.isEmpty && doc.count < 4000 && manifest.contains("how-it-works/directx-12-intel-macs.md"), "knowledge doc listed, under 4,000 characters")
    check(doc.contains("macOS 15") && doc.contains("AMD") && doc.contains("hasn't been tried") && doc.contains("per game") && doc.contains("AGPL"), "knowledge doc says what it needs")
}
