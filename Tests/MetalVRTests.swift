import Foundation

private func release(_ tag: String, pre: Bool = false, body: String? = nil,
                     asset: String = "metalvr-0.2.5-macos-arm64.tar.gz") -> GHRelease {
    GHRelease(tagName: tag, draft: false, prerelease: pre,
              assets: [GHAsset(name: asset + ".sha256", browserDownloadUrl: "https://example.invalid/\(tag).sha256", size: 99),
                       GHAsset(name: asset, browserDownloadUrl: "https://example.invalid/\(tag)", size: 1)],
              body: body, publishedAt: "2026-12-01T10:00:00Z")
}

private func vrContext(engine: EngineID = .mullion, installed: Bool = true, _ edit: (inout GameSettings) -> Void = { _ in }) -> SettingContext {
    var c = SettingContext.test(engine: engine, graphics: .dx11)
    c.metalVRInstalled = installed
    edit(&c.settings)
    return c
}

func runMetalVRTests() {
    check(Component.metalVR.tier == .optional && Component.metalVR.runtime == .metalvr, "metalvr is an optional component")
    check(!Component.isOn(.metalVR), "metalvr is not ticked by default")
    check(Component.metalVR.title.contains("MetalVR") && Component.metalVR.tier != .beta && Component.metalVR.detail.contains("VR (Beta)"),
          "metalvr is an optional download that names the VR (Beta) switch")
    check(RuntimeKind.metalvr.repo == "metalsharp/MetalVR", "metalvr comes from its own repo")
    check(RuntimeKind.metalvr.matches("metalvr-0.2.5-macos-arm64.tar.gz")
          && !RuntimeKind.metalvr.matches("metalvr-0.2.5-macos-arm64.tar.gz.sha256")
          && !RuntimeKind.metalvr.matches("wine-staging-11.15-osx64.tar.xz"), "metalvr picks its tarball, not the checksum")
    _ = SettingsCatalog.all
    let wasIntel = Platform.isIntel
    Platform.isIntel = true
    check(!Component.metalVR.availableHere && !RuntimeKind.metalvr.availableHere && !Component.isOn(.metalVR), "no metalvr on Intel")
    var intel = vrContext(); intel.engine = .mullion
    check(!SettingsCatalog.entry("vrMetalVR")!.appliesTo(intel), "the switch is not offered on Intel")
    Platform.isIntel = false
    check(Component.metalVR.availableHere && RuntimeKind.metalvr.availableHere, "metalvr on Apple silicon")
    Platform.isIntel = wasIntel

    let list = [release("v0.4.0", pre: true), release("v0.3.0", body: "Needs macOS 99"), release("v0.2.6"), release("v0.2.5")]
    let tags = EngineReleases.usable(list, mac: 27, matching: RuntimeKind.metalvr.matches).map(\.release.tagName)
    check(tags == ["v0.2.6", "v0.2.5"], "metalvr usable releases")
    let offered = EngineReleases.offered(tags, installed: "v0.2.5", skipped: [])
    check(EngineReleases.isUpdate(installed: "v0.2.5", latest: offered, skipped: []), "a newer metalvr release is offered")
    check(!EngineReleases.isUpdate(installed: "v0.2.6", latest: EngineReleases.offered(["v0.2.5"], installed: "v0.2.6", skipped: []), skipped: []),
          "never a backwards metalvr update")
    check(!EngineReleases.isUpdate(installed: "v0.2.5", latest: "v0.2.5", skipped: []), "same version is no update")
    let rows = ReleaseNotes.items(kinds: [.metalvr], installed: [.metalvr: "v0.2.5"], latest: [.metalvr: "v0.2.6"])
    check(rows.count == 1 && rows[0].change == "v0.2.5 → v0.2.6" && rows[0].title == RuntimeKind.metalvr.title
          && rows[0].url?.absoluteString == "https://github.com/metalsharp/MetalVR/releases/tag/v0.2.6", "metalvr update row links its notes")

    let dir = tempDir()
    let archive = dir.appendingPathComponent("metalvr-0.2.5-macos-arm64.tar.gz")
    try? Data("tarball".utf8).write(to: archive)
    let good = ModFiles.sha256(archive)
    check(MetalVR.checksumMatches(archive: archive, checksumFile: "\(good)  metalvr-0.2.5-macos-arm64.tar.gz\n"), "matching checksum accepted")
    check(MetalVR.checksumMatches(archive: archive, checksumFile: good.uppercased()), "a bare hash is accepted, in any case")
    check(!MetalVR.checksumMatches(archive: archive, checksumFile: String(repeating: "0", count: 64) + "  metalvr-0.2.5-macos-arm64.tar.gz"),
          "checksum mismatch refused")
    check(!MetalVR.checksumMatches(archive: archive, checksumFile: "\(good)  something-else.tar.gz"), "a checksum for another file refused")
    check(!MetalVR.checksumMatches(archive: archive, checksumFile: "") && !MetalVR.checksumMatches(archive: archive, checksumFile: "not a hash"),
          "an empty or unreadable checksum file refused")
    check(!MetalVR.checksumMatches(archive: dir.appendingPathComponent("missing.tar.gz"), checksumFile: good), "a missing download refused")

    let e = SettingsCatalog.entry("vrMetalVR")!
    check(e.title == "VR (Beta)" && e.key == "vrMetalVR" && !e.info.isEmpty && GameSettings().vrMetalVR == false, "switch is off by default")
    check(e.appliesTo(vrContext()) && e.needs(vrContext()) == nil, "ready on Mullion with MetalVR installed")
    check(e.needs(vrContext(engine: .d3dmetal)) == "Needs the Mullion engine" && e.appliesTo(vrContext(engine: .d3dmetal)), "greyed, not hidden, off Mullion")
    check(e.needs(vrContext(installed: false)) == "Install MetalVR in Settings ▸ Components" && e.appliesTo(vrContext(installed: false)), "greyed until installed")
    check(e.needs(vrContext(engine: .dxvk, installed: false)) == "Needs the Mullion engine", "the engine is named first")
    for t in [e.needs(vrContext(engine: .d3dmetal)), e.needs(vrContext(installed: false))] { check(e.needsTexts.contains(t ?? ""), "needsTexts lists \(t ?? "")") }
    check(offWhileGreyedHasVR(), "VR can be turned off while greyed")
    let headset = SettingsCatalog.entry("vrHeadset")!, name = SettingsCatalog.entry("vrHeadsetName")!
    check(headset.choices.map(\.value) == MetalVR.Headset.allCases.map { .string($0.rawValue) } && GameSettings().vrHeadset == "alvr", "headset choices")
    check(headset.needs(vrContext { $0.vrMetalVR = true }) == nil && headset.needs(vrContext()) == "Turn on VR (Beta) first.", "headset waits on the switch")
    check(name.needs(vrContext { $0.vrMetalVR = true }) == nil
          && name.needs(vrContext { $0.vrMetalVR = true; $0.vrHeadset = "rift" }) == "Only for headsets streamed with ALVR."
          && name.needs(vrContext()) == "Turn on VR (Beta) first.", "name waits on the switch and an ALVR headset")
    for x in [headset, name] { for t in [x.needs(vrContext()), x.needs(vrContext { $0.vrMetalVR = true; $0.vrHeadset = "rift" })].compactMap({ $0 }) { check(x.needsTexts.contains(t), "needsTexts \(x.key)") } }
    let old = try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8))
    check(old?.vrMetalVR == false && old?.vrHeadset == "alvr" && old?.vrHeadsetName == "", "old settings files load with VR off")
    var on = GameSettings(); on.vrMetalVR = true; on.vrHeadset = "psvr2"; on.vrHeadsetName = "1234.client"
    let back = (try? JSONEncoder().encode(on)).flatMap { try? JSONDecoder().decode(GameSettings.self, from: $0) }
    check(back?.vrMetalVR == true && back?.vrHeadset == "psvr2" && back?.vrHeadsetName == "1234.client", "VR settings round-trip")

    var s = GameSettings(); s.vrMetalVR = true
    check(MetalVR.environment(settings: s, engine: .mullion, installed: true) == ["MULLION_METALVR": "1", "METALVR_LOG": "1"], "on: exactly what MetalVR documents, plus its log for the log doctor")
    check(MetalVR.environment(settings: GameSettings(), engine: .mullion, installed: true).isEmpty, "off: nothing changes")
    check(MetalVR.environment(settings: s, engine: .d3dmetal, installed: true).isEmpty && MetalVR.environment(settings: s, engine: .mullion, installed: false).isEmpty,
          "not on another engine, nor before it is installed")
    Platform.isIntel = true
    check(MetalVR.environment(settings: s, engine: .mullion, installed: true).isEmpty, "not on Intel")
    Platform.isIntel = wasIntel

    let json = URL(fileURLWithPath: "/Users/x/Library/Application Support/Ferry/Runtimes/metalvr/metalvr-0.2.5-macos-arm64/lib/metalvr/x86_64-windows/metalvr_openxr.json")
    let lines = MetalVR.registryLines(runtimeJSON: json)
    check(lines == ["[HKEY_LOCAL_MACHINE\\Software\\Khronos\\OpenXR\\1]",
                    "\"ActiveRuntime\"=\"Z:\\\\Users\\\\x\\\\Library\\\\Application Support\\\\Ferry\\\\Runtimes\\\\metalvr\\\\metalvr-0.2.5-macos-arm64\\\\lib\\\\metalvr\\\\x86_64-windows\\\\metalvr_openxr.json\""],
          "OpenXR ActiveRuntime registry lines")
    let registered = "WINE REGISTRY Version 2\n\n[Software\\\\Khronos\\\\OpenXR\\\\1] 1700000000\n#time=1\n\"ActiveRuntime\"=\"Z:\\\\Users\\\\x\\\\Library\\\\Application Support\\\\Ferry\\\\Runtimes\\\\metalvr\\\\metalvr-0.2.5-macos-arm64\\\\lib\\\\metalvr\\\\x86_64-windows\\\\metalvr_openxr.json\"\n\n[Software\\\\Other] 1\n"
    check(MetalVR.isRegistered(registry: registered, runtimeJSON: json), "an environment that already has it is left alone")
    check(!MetalVR.isRegistered(registry: "WINE REGISTRY Version 2\n", runtimeJSON: json), "an environment without it is registered")
    check(!MetalVR.isRegistered(registry: registered, runtimeJSON: URL(fileURLWithPath: "/Users/x/old/metalvr_openxr.json")), "an older MetalVR's path is replaced")

    let cfg = "/Users/x/Library/Application Support/Ferry/MetalVR"
    check((try? MetalVR.serverArguments(headset: .alvr, name: " 1234.client ", configDir: cfg)) == ["--driver", "alvr", "--config-dir", cfg, "--trust", "1234.client"], "ALVR headsets are trusted by name, with the ALVR driver named")
    check((try? MetalVR.serverArguments(headset: .rift, name: "ignored", configDir: cfg)) == ["--driver", "rift"], "Rift")
    check((try? MetalVR.serverArguments(headset: .lighthouse, name: "", configDir: cfg)) == ["--driver", "lighthouse"], "Vive and Index")
    check((try? MetalVR.serverArguments(headset: .psvr2, name: "", configDir: cfg)) == ["--driver", "psvr2"], "PlayStation VR2")
    check((try? MetalVR.serverArguments(headset: .alvr, name: "", configDir: cfg)) == nil, "an ALVR headset needs its name")
    check((try? MetalVR.serverArguments(headset: .alvr, name: "--driver sim", configDir: cfg)) == nil
          && (try? MetalVR.serverArguments(headset: .alvr, name: "-x", configDir: cfg)) == nil, "a name can't smuggle in an option")
    var share = MetalVR.ServerShare()
    check(share.acquire(1) && !share.acquire(2) && !share.acquire(2), "the first game starts the server, later ones share it")
    check(!share.release(1) && share.release(2) && !share.release(2), "the last game out stops it, once")

    let driver = URL(fileURLWithPath: "/Users/x/Ferry/Runtimes/metalvr/r/lib/metalvr/steamvr/metalvr")
    check(MetalVR.windowsPath(driver) == "Z:\\Users\\x\\Ferry\\Runtimes\\metalvr\\r\\lib\\metalvr\\steamvr\\metalvr", "Windows path of the driver")
    let paths = Data(#"{"config":["C:\\Steam\\config"],"external_drivers":null,"version":1}"#.utf8)
    let registeredPaths = MetalVR.registeringDriver(in: paths, driver: MetalVR.windowsPath(driver))
    let obj = registeredPaths.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    check((obj?["external_drivers"] as? [String]) == [MetalVR.windowsPath(driver)] && (obj?["version"] as? Int) == 1, "driver added to openvrpaths")
    let again = registeredPaths.flatMap { MetalVR.registeringDriver(in: $0, driver: MetalVR.windowsPath(driver).lowercased()) }
    check((again.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["external_drivers"] as? [String])?.count == 1, "registered once")
    check(MetalVR.registeringDriver(in: Data("nope".utf8), driver: "Z:\\x") == nil, "unreadable openvrpaths left alone")
    let settings = Data(#"{"driver_metalvr":{"blocked_by_safe_mode":true},"steamvr":{"doNotFadeToGrid":false}}"#.utf8)
    let fixed = MetalVR.adjustingSteamVRSettings(settings).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    let sv = fixed?["steamvr"] as? [String: Any], dash = fixed?["dashboard"] as? [String: Any]
    check(fixed?["driver_metalvr"] == nil && (sv?["doNotFadeToGrid"] as? Bool) == true && (sv?["forceFadeOnBadTracking"] as? Bool) == false
          && (dash?["showDesktop"] as? Bool) == false && (dash?["enableWindowView"] as? Bool) == false && (dash?["useNewDesktop"] as? Bool) == false,
          "SteamVR set up for MetalVR")
    check(MetalVR.adjustingSteamVRSettings(MetalVR.adjustingSteamVRSettings(settings)!) == nil, "settings already set up need no write")
    check(MetalVR.steamVRRegistryLines.contains("\"MULLION_METALVR\"=\"1\"") && MetalVR.steamVRRegistryLines.contains("\"openvr_api\"=\"\""),
          "the Steam prefix's environment and Steam's own openvr_api override")

    func vrFix(engine: EngineID, installed: Bool, on: Bool = false) -> [FixStep] {
        var s = SettingContext.test(engine: engine, graphics: .dx11)
        s.settings.vrMetalVR = on
        s.metalVRInstalled = installed
        let fc = FixContext(setting: s, fallbackOrder: [], lowPowerMode: false, rovSeen: false, learnedTessellation: nil,
                            usesUpstreamDXMT: false, componentInstalled: installed ? ["metalVR"] : [])
        return TroubleshootFixes.steps(for: .vrHeadset, fc)
    }
    let notReady = vrFix(engine: .mullion, installed: false)
    check(notReady.contains { $0.action == .install(component: "metalVR", then: [SettingChange(key: "vrMetalVR", value: "on")]) && $0.button == "Install" },
          "VR on Mullion without MetalVR: install it, then turn VR on")
    check(!notReady.contains { $0.id == "engine-mullion" }, "no engine switch when already on Mullion")
    let ready = vrFix(engine: .mullion, installed: true)
    check(ready.contains { $0.action == .settings([SettingChange(key: "vrMetalVR", value: "on")]) && !$0.inEffect }, "VR with MetalVR installed: turn the switch on")
    check(vrFix(engine: .mullion, installed: true, on: true).contains { $0.action == .settings([SettingChange(key: "vrMetalVR", value: "on")]) && $0.inEffect },
          "VR already on is shown as in effect")
    let other = vrFix(engine: .d3dmetal, installed: true)
    check(other.first { $0.id == "engine-mullion" }?.action == .settings([SettingChange(key: "engine", value: "mullion")]), "another engine: switch to Mullion first")
    let vrStep = other.first { $0.id == "metalvr" }
    check(vrStep?.action == .settings([SettingChange(key: "engine", value: "mullion"), SettingChange(key: "vrMetalVR", value: "on")])
          && other.firstIndex { $0.id == "engine-mullion" }! < other.firstIndex { $0.id == "metalvr" }!, "another engine: the VR step moves it to Mullion first, so it isn't refused")
    Platform.isIntel = true
    check(vrFix(engine: .dxvk, installed: false).allSatisfy { $0.action == .note }, "Intel: only notes, no install or engine step")
    Platform.isIntel = wasIntel
    check(Symptom.vrHeadset.guide.contains("MetalVR") && Symptom.vrHeadset.title == "My VR headset shows nothing, or the game doesn't see it", "symptom text")

    let old1 = "Z:\\Users\\x\\Ferry\\Runtimes\\metalvr\\metalvr-0.2.4-macos-arm64\\lib\\metalvr\\steamvr\\metalvr"
    let cur = MetalVR.windowsPath(driver)
    check(MetalVR.isMetalVRDriver(old1) && MetalVR.isMetalVRDriver(cur) && !MetalVR.isMetalVRDriver("C:\\Other\\driver"), "MetalVR driver entries recognised in any version")
    let stale = Data("{\"external_drivers\":[\"C:\\\\Other\\\\driver\",\"\(old1.replacingOccurrences(of: "\\", with: "\\\\"))\"]}".utf8)
    let updated = MetalVR.registeringDriver(in: stale, driver: cur).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    check((updated?["external_drivers"] as? [String]) == ["C:\\Other\\driver", cur], "an update drops the older version's driver path")
    let gone = MetalVR.removingDriver(in: stale).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    check((gone?["external_drivers"] as? [String]) == ["C:\\Other\\driver"], "off removes MetalVR's driver only")
    let only = MetalVR.registeringDriver(in: Data("{}".utf8), driver: cur)!
    check((MetalVR.removingDriver(in: only).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })?["external_drivers"] is NSNull, "none left reads as null")
    check(MetalVR.removingDriver(in: Data("{}".utf8)) == nil, "nothing to remove needs no write")
    check(MetalVR.runtimeOffRegistryLines.contains("\"ActiveRuntime\"=-") && MetalVR.steamVROffRegistryLines.contains("\"MULLION_METALVR\"=-")
          && MetalVR.steamVROffRegistryLines.contains("\"openvr_api\"=-"), "off deletes each value VR wrote")
    check(MetalVR.parsePidRecord(MetalVR.pidRecord(pid: 4242, executable: "/x/bin/metalvrd"))?.pid == 4242
          && MetalVR.parsePidRecord(MetalVR.pidRecord(pid: 4242, executable: "/x/bin/metalvrd"))?.executable == "/x/bin/metalvrd"
          && MetalVR.parsePidRecord("junk") == nil && MetalVR.parsePidRecord("1\n/x\n") == nil, "pid record round-trips")
    let ctxLinux = vrContext { $0.linuxEngine = true }
    var linuxCtx = ctxLinux; linuxCtx.ownEngine = .mullion; linuxCtx.linuxEngineInstalled = true
    check(linuxCtx.onLinuxEngine && !linuxCtx.applies("vrMetalVR") && e.needs(linuxCtx) == "Turn off Anti-cheat (Linux engine) first"
          && e.needsTexts.contains("Turn off Anti-cheat (Linux engine) first"), "no VR on the Linux engine")
    let doc = LogDoctor.diagnose("noise\n[alvr] headset '1234.client' wants to connect and is not trusted; start metalvrd with --trust 1234.client\n", next: nil, engineHasFastSync: true)
    check(doc.first?.id == "metalvr-untrusted" && doc.first?.detail.contains("Headset name") == true, "log doctor: headset name mismatch")
    check(LogDoctor.diagnose("xrCreateInstance failed: XR_ERROR_RUNTIME_UNAVAILABLE\n", next: nil, engineHasFastSync: true).first?.id == "metalvr-no-server", "log doctor: no server")
    check(LogDoctor.diagnose("metalvr: Mullion is needed for shared swapchains\n", next: nil, engineHasFastSync: true).first?.fix == .engine(.mullion), "log doctor: not on Mullion")

    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let article = try? String(contentsOfFile: repo + "/Knowledge/how-it-works/vr-games.md", encoding: .utf8)
    check(article != nil && (article?.count ?? 9999) < 4000, "vr-games.md exists, under 4,000 characters")
    let manifest = (try? String(contentsOfFile: repo + "/Knowledge/manifest.json", encoding: .utf8)) ?? ""
    check(manifest.contains("\"how-it-works/vr-games.md\"") && manifest.contains("\"version\": 17"), "article listed, manifest version not bumped")
    for game in ["Subnautica", "ABE VR", "Raw Data", "BONELAB", "Blade & Sorcery", "BeamNG", "Half-Life", "Beat Saber"] {
        check(article?.contains(game) == false, "the article names no game: \(game)")
    }
    for headsetName in ["Quest", "Rift CV1", "PlayStation VR2", "Vive Pro"] { check(article?.contains(headsetName) == true, "the article names \(headsetName)") }
}

private func offWhileGreyedHasVR() -> Bool { AssistantEdits.offWhileGreyed.contains("vrMetalVR") }
