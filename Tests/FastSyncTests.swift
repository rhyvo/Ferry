import Foundation

func runFastSyncTests() {
    let fm = FileManager.default
    let stall = "0024:err:sync:RtlpWaitForCriticalSection section 0x1234 \"?\" wait timed out in thread 0024, blocked by 0028, retrying (60 sec)"

    let root = tempDir()
    func engine(_ name: String, _ lib: String, _ text: String?) -> URL {
        let u = root.appendingPathComponent(name)
        try? fm.createDirectory(at: u.appendingPathComponent(lib), withIntermediateDirectories: true)
        if let text { try? Data(text.utf8).write(to: u.appendingPathComponent(lib).appendingPathComponent("ntdll.so")) }
        return u
    }
    let msync = engine("msync", "lib/wine/x86_64-unix", "\u{7f}ELF...getenv(\"WINEMSYNC\")...")
    let esync = engine("esync", "wine/lib/wine/x86_32on64-unix", "\u{7f}ELF...getenv(\"WINEESYNC\")...")
    let none = engine("none", "lib/wine/x86_64-unix", "\u{7f}ELF...WINEFSYNC...WINEDEBUG...")
    let app = engine("app", "Wine.app/Contents/lib/wine/aarch64-unix", "WINEMSYNC")
    let empty = engine("empty", "bin", nil)
    let elsewhere = engine("elsewhere", "Wine.app/Contents/Resources/wine/lib/wine/x86_64-unix", "WINEMSYNC")
    check(RuntimeManager.probeFastSync(runtimeFolder: msync, binDir: "bin"), "MSync found in lib/wine/x86_64-unix/ntdll.so")
    check(RuntimeManager.probeFastSync(runtimeFolder: msync, binDir: nil), "MSync found with no bin folder recorded")
    check(RuntimeManager.probeFastSync(runtimeFolder: esync, binDir: "wine/bin"), "esync only (Game Porting Toolkit) counts as Fast Sync")
    check(!RuntimeManager.probeFastSync(runtimeFolder: none, binDir: "bin"), "neither switch: no Fast Sync (Wine Staging)")
    check(RuntimeManager.probeFastSync(runtimeFolder: app, binDir: "Wine.app/Contents/MacOS"), "MSync found next to an app build's bin folder (arm64)")
    check(!RuntimeManager.probeFastSync(runtimeFolder: empty, binDir: "bin"), "no ntdll.so: no Fast Sync")
    check(!RuntimeManager.probeFastSync(runtimeFolder: elsewhere, binDir: "Wine.app/Contents/MacOS"),
          "only where Wine itself looks: next to the bin folder (no folder-wide search)")

    let old = try? JSONDecoder().decode(RuntimeInfo.self, from: Data(#"{"version":"11.23-ferry1","binDir":"bin"}"#.utf8))
    check(old != nil && old?.hasFastSync == nil && old?.binDir == "bin", "an old .ferry.json without hasFastSync decodes")
    check(RuntimeManager.probedIfNeeded(old!, kind: .ferry, folder: msync)?.hasFastSync == true, "an unprobed engine with MSync is probed")
    check(RuntimeManager.probedIfNeeded(old!, kind: .staging, folder: none)?.hasFastSync == false, "an unprobed engine without it is probed")
    let stale = try? JSONDecoder().decode(RuntimeInfo.self, from: Data(#"{"version":"3.0-3","binDir":"wine/bin","hasMSync":false}"#.utf8))
    check(stale?.hasFastSync == nil && RuntimeManager.probedIfNeeded(stale!, kind: .gptk, folder: esync)?.hasFastSync == true,
          "an MSync-only probe result is redone")
    var known = old!; known.hasFastSync = false
    check(RuntimeManager.probedIfNeeded(known, kind: .ferry, folder: msync) == nil, "a probed engine isn't probed again")
    check(RuntimeManager.probedIfNeeded(old!, kind: .dxvk, folder: msync) == nil, "DXVK isn't a Wine build")
    check(RuntimeManager.probedIfNeeded(old!, kind: .metalvr, folder: msync) == nil, "MetalVR isn't a Wine build")
    let saved = try? JSONDecoder().decode(RuntimeInfo.self, from: JSONEncoder().encode(known))
    check(saved?.hasFastSync == false, "hasFastSync is saved")

    let installed: [RuntimeKind: RuntimeInfo] = [.ferry: old!, .staging: known, .dxvk: old!, .gptk: stale!]
    let results = RuntimeManager.probeUnknown(installed, folders: [.ferry: msync, .staging: none, .dxvk: msync, .gptk: esync])
    check(Set(results.keys) == [.ferry, .gptk] && results[.ferry]?.hasFastSync == true && results[.gptk]?.hasFastSync == true,
          "the background probe probes only unprobed Wine builds: \(results.keys.map(\.rawValue).sorted())")
    check(Set(RuntimeManager.acceptedProbes(results, current: installed).keys) == [.ferry, .gptk],
          "results for engines still there unprobed are taken")
    var replaced = installed
    replaced[.ferry] = try? JSONDecoder().decode(RuntimeInfo.self, from: Data(#"{"version":"11.23-ferry2","binDir":"bin"}"#.utf8))
    check(RuntimeManager.acceptedProbes(results, current: replaced)[.ferry] == nil, "an engine updated meanwhile isn't given the old one's result")
    var removed = installed
    removed[.ferry] = nil
    check(RuntimeManager.acceptedProbes(results, current: removed)[.ferry] == nil, "an engine removed meanwhile isn't brought back")
    var reprobed = installed
    var reinstalled = old!
    reinstalled.hasFastSync = false
    reprobed[.ferry] = reinstalled
    check(RuntimeManager.acceptedProbes(results, current: reprobed)[.ferry] == nil, "an install's own probe result is kept")
    check(old!.hasFastSync != true, "unprobed reads as no Fast Sync")
    let repoDir = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let rm = (try? String(contentsOfFile: repoDir + "/Sources/RuntimeManager.swift", encoding: .utf8)) ?? ""
    if let start = rm.range(of: "    func reload() {"), let end = rm.range(of: "\n    }\n", range: start.upperBound..<rm.endIndex) {
        let body = rm[start.lowerBound..<end.lowerBound]
        check(!body.contains("probedIfNeeded") && !body.contains("probeFastSync(") && body.contains("probeFastSyncInBackground("),
              "reload() doesn't scan ntdll.so on the main thread")
    } else { check(false, "reload() found") }
    check(rm.contains("Task.detached(priority: .utility) { Self.probeUnknown("), "the probe runs detached")
    try? fm.removeItem(at: root)

    var on = GameSettings(); on.fastSync = true
    var offSettings = GameSettings(); offSettings.fastSync = false
    check(on.fastSyncEnvironment == ["WINEMSYNC": "1", "WINEESYNC": "1"], "Fast Sync on sends 1 for MSync and esync")
    check(offSettings.fastSyncEnvironment == ["WINEMSYNC": "0", "WINEESYNC": "0"], "Fast Sync off sends 0, not nothing")

    var fresh = SettingContext.test(engine: .d3dmetal, graphics: .dx11)
    fresh.engineInstalled = false
    check(fresh.applies("fastSync") && fresh.needs("fastSync") == SettingsCatalog.fastSyncNeedsText, "greyed until the engine is installed")
    check(SettingsCatalog.entry("fastSync")!.needsTexts.contains(SettingsCatalog.fastSyncNeedsText), "needsTexts lists it")

    var c = SettingContext.test(engine: .dxvk, graphics: .dx11)
    c.engineHasFastSync = true
    check(c.applies("fastSync") && c.needs("fastSync") == nil, "Fast Sync shows on an engine with MSync")
    c.engineHasFastSync = false
    check(!c.applies("fastSync"), "Fast Sync hidden on an engine without MSync")
    check(c.info("fastSync").contains("engine"), "its info text says it depends on the engine")
    check(AppleChatLogic.refusal(FixStep(id: "x", title: "", detail: "", action: .settings([SettingChange(key: "fastSync", value: "off")]),
                                         button: "", inEffect: false), c) != nil, "the assistant can't change it there")

    let withMSync = LogDoctor.diagnose("noise\n" + stall + "\n", next: nil, engineHasFastSync: true)
    check(withMSync.first { $0.id == "stall" }?.fix == .fastSyncOff, "stall offers turning Fast Sync off with MSync")
    let without = LogDoctor.diagnose("noise\n" + stall + "\n", next: .mach9, engineHasFastSync: false)
    check(!without.contains { $0.fix == .fastSyncOff }, "no Fast Sync fix without MSync")
    let found = without.first { $0.id == "stall" }
    check(found != nil && found?.detail.contains("Turning off Fast Sync") == false && found?.fix == .engine(.mach9),
          "without MSync the stall is reported with another engine to try")
    check(LogDoctor.diagnose(stall, next: nil, engineHasFastSync: false).first { $0.id == "stall" }?.fix == LogFinding.Fix.none,
          "without MSync and no other engine, nothing to click")

    func blurry(_ has: Bool, installed: Bool = true) -> [FixStep] {
        var s = SettingContext.test(engine: .d3dmetal, graphics: .dx11)
        s.engineHasFastSync = has; s.engineInstalled = installed
        return TroubleshootFixes.steps(for: .blurryTextures, FixContext(setting: s, fallbackOrder: [.d3dmetal, .mach9], lowPowerMode: false,
                                                                         rovSeen: false, learnedTessellation: nil, usesUpstreamDXMT: false,
                                                                         componentInstalled: []))
    }
    check(blurry(true).contains { $0.id == "fastsync" }, "blurry textures offers Fast Sync with MSync")
    check(!blurry(false).contains { $0.id == "fastsync" }, "blurry textures doesn't offer Fast Sync without MSync")
    check(!blurry(false, installed: false).contains { $0.id == "fastsync" }, "nor before the engine is installed")
    check(Symptom.blurryTextures.guide.contains("engines that have it"), "the assistant's Troubleshoot guide says so")

    let savedRuntimes = Platform.fastSyncRuntimes
    defer { Platform.fastSyncRuntimes = savedRuntimes }
    var off = GameSettings(); off.fastSync = false
    var reasons: [String] = []
    Platform.fastSyncRuntimes = [.mach9]
    check(EngineAdvisor.tune(off, engine: .mach9, arch: .x64, graphics: .dx11, reasons: &reasons).fastSync
          && reasons.contains { $0.contains("MSync") }, "analyzer: Fast Sync on for a Mach9 with MSync")
    reasons = []
    Platform.fastSyncRuntimes = []
    check(!EngineAdvisor.tune(off, engine: .mach9, arch: .x64, graphics: .dx11, reasons: &reasons).fastSync
          && !reasons.contains { $0.contains("MSync") }, "analyzer: no Fast Sync advice for a Mach9 without MSync")

    let repo = URL(fileURLWithPath: ProcessInfo.processInfo.environment["FERRY_REPO"] ?? fm.currentDirectoryPath)
    let article = (try? String(contentsOf: repo.appendingPathComponent("Knowledge/known-issues/fast-sync-stall.md"), encoding: .utf8)) ?? ""
    check(article.contains("esync") && article.contains("Game Porting Toolkit") && article.count < 4000, "fast-sync-stall article says which engines have it")
    let engineDoc = (try? String(contentsOf: repo.appendingPathComponent("Knowledge/ferry/ferry-wine-engine.md"), encoding: .utf8)) ?? ""
    check(engineDoc.contains("Fast synchronization (MSync)") && engineDoc.count < 4000, "Ferry's Wine Engine article mentions Fast Sync")
}
