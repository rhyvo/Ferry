import Foundation

func runSettingsStatusTests() {
    let none = EngineCardStatus.of(installed: nil, latest: nil, inUse: false, tracksUsage: true)
    check(none.kind == .neutral && none.text == "Not installed", "engine not installed: \(none)")
    let update = EngineCardStatus.of(installed: "1.0", latest: "1.1", inUse: true, tracksUsage: true)
    check(update.kind == .attention && update.text == "1.0 → 1.1 available", "engine update: \(update)")
    let same = EngineCardStatus.of(installed: "1.0", latest: "1.0", inUse: true, tracksUsage: true)
    check(same.kind == .ok, "same version is no update: \(same)")
    let inUse = EngineCardStatus.of(installed: "1.0", latest: nil, inUse: true, tracksUsage: true)
    check(inUse.kind == .ok && inUse.text == "Installed · In use", "engine in use: \(inUse)")
    let unused = EngineCardStatus.of(installed: "1.0", latest: nil, inUse: false, tracksUsage: true)
    check(unused.kind == .neutral && unused.text == "Installed · Not in use", "engine not used: \(unused)")
    let untracked = EngineCardStatus.of(installed: "1.0", latest: nil, inUse: false, tracksUsage: false)
    check(untracked.kind == .ok && untracked.text == "Installed", "engine use not tracked: \(untracked)")
    let x64 = EngineCardStatus.of(installed: "1.0", latest: nil, inUse: true, tracksUsage: true, usageShownElsewhere: true)
    check(x64.kind == .ok && x64.text == "Installed", "usage on the version line, in use: \(x64)")
    let gptk = EngineCardStatus.of(installed: "1.0", latest: nil, inUse: false, tracksUsage: true, usageShownElsewhere: true)
    check(gptk.kind == .neutral && gptk.text == "Installed", "usage on the version line, not in use: \(gptk)")
    let gptkUpdate = EngineCardStatus.of(installed: "1.0", latest: "1.1", inUse: false, tracksUsage: true, usageShownElsewhere: true)
    check(gptkUpdate.kind == .attention, "an update still shows: \(gptkUpdate)")

    let upToDate = UpdatesStatus.of(updates: 0, checking: false)
    check(upToDate.kind == .ok && upToDate.text == "Everything is up to date", "no updates: \(upToDate)")
    let two = UpdatesStatus.of(updates: 2, checking: false)
    check(two.kind == .attention && two.text == "2 updates available", "two updates: \(two)")
    let checking = UpdatesStatus.of(updates: 2, checking: true)
    check(checking.kind == .working, "checking shows the spinner: \(checking)")

    let all = ComponentsSummary.of(missing: [], notInstalledRecommended: 0)
    check(all.kind == .ok, "all components installed: \(all)")
    let missing = ComponentsSummary.of(missing: ["Mach9"], notInstalledRecommended: 1)
    check(missing.kind == .attention && missing.text.contains("Mach9"), "a missing component is named: \(missing)")
    let many = ComponentsSummary.of(missing: ["A", "B", "C", "D", "E"], notInstalledRecommended: 5)
    check(many.kind == .attention && many.text.contains("A") && many.text.contains("B") && many.text.contains("3 more")
          && !many.text.contains("C") && !many.text.contains("E"), "a long list names the first ones and counts the rest: \(many)")
    let joined = ListFormatter.localizedString(byJoining: ["A", "B", "3 more"])
    check(many.text == "Not installed yet: \(joined)", "the long list is one localized list: \(many) vs \(joined)")
    let notLoaded = ComponentsSummary.of(missing: [], notInstalledRecommended: 0, loaded: false)
    check(notLoaded.kind == .working, "before the install states are read: \(notLoaded)")
    let unticked = ComponentsSummary.of(missing: [], notInstalledRecommended: 2)
    check(unticked.kind != .attention && unticked.kind != .problem, "unticked recommended ones aren't a warning: \(unticked)")

    check(AssistantStatus.of(blocker: nil).kind == .ok, "assistant ready")
    let needsKey = AssistantStatus.of(blocker: "Add your API key.")
    check(needsKey.kind == .attention && needsKey.text == "Add your API key.", "assistant needs a key: \(needsKey)")

    let starting = GameSheetStatus.of(name: "Doom", starting: true, runningFor: nil, engineInstalled: false, blocker: nil)
    check(starting.kind == .working && starting.text == "Starting Doom…", "game starting: \(starting)")
    let running = GameSheetStatus.of(name: "Doom", starting: false, runningFor: "12 min", engineInstalled: true, blocker: nil)
    check(running.kind == .ok && running.text == "Running · 12 min", "game running: \(running)")
    let download = GameSheetStatus.of(name: "Doom", starting: false, runningFor: nil, engineInstalled: false,
                                      blocker: StartBlocker.of(name: "Doom", engine: .dxvk, kind: .staging, installed: false, canRun: true, rosetta: true, mach9Available: true, linuxEngine: false, hasLinuxEngine: false))
    check(download.kind == .neutral && download.text == "Ready · its engine downloads at the first start", "engine to download: \(download)")
    let ready = GameSheetStatus.of(name: "Doom", starting: false, runningFor: nil, engineInstalled: true, blocker: nil)
    check(ready.kind == .ok && ready.text == "Ready", "game ready: \(ready)")

    let ferryWords = "Ferry's Wine Engine (beta) isn't installed. Install it in Settings ▸ Components, or set Translation to another engine."
    check(StartBlocker.ferryEngineMissing == ferryWords, "Play's refusal for Ferry's Wine Engine keeps its words")
    let ferryBlocker = StartBlocker.of(name: "Doom", engine: .ferry, kind: .ferry, installed: false, canRun: true, rosetta: true, mach9Available: true, linuxEngine: false, hasLinuxEngine: false)
    check(ferryBlocker == ferryWords, "ferry engine missing blocks Play: \(ferryBlocker ?? "nil")")
    let ferry = GameSheetStatus.of(name: "Doom", starting: false, runningFor: nil, engineInstalled: false, blocker: ferryBlocker)
    check(ferry.kind == .attention && ferry.text == ferryWords, "ferry engine missing isn't Ready: \(ferry)")
    check(StartBlocker.of(name: "Doom", engine: .ferry, kind: .ferry, installed: true, canRun: true, rosetta: true, mach9Available: true, linuxEngine: false, hasLinuxEngine: false) == nil, "ferry engine installed: no blocker")
    let linuxWords = "Doom is set to Anti-cheat (Linux engine), which needs MetalSharp Wine 11.12 or later. Update Mullion in Settings ▸ Engines, or turn the setting off in Doom's settings."
    check(StartBlocker.linuxEngineMissing("Doom") == linuxWords, "Play's refusal for the Linux engine keeps its words")
    let linuxBlocker = StartBlocker.of(name: "Doom", engine: .mullion, kind: .arm64, installed: true, canRun: true, rosetta: true, mach9Available: true, linuxEngine: true, hasLinuxEngine: false)
    check(linuxBlocker == linuxWords, "Linux engine missing blocks Play: \(linuxBlocker ?? "nil")")
    let linux = GameSheetStatus.of(name: "Doom", starting: false, runningFor: nil, engineInstalled: true, blocker: linuxBlocker)
    check(linux.kind == .attention && linux.text == linuxWords, "Linux engine missing isn't Ready: \(linux)")
    check(StartBlocker.of(name: "Doom", engine: .mullion, kind: .arm64, installed: true, canRun: true, rosetta: true, mach9Available: true, linuxEngine: true, hasLinuxEngine: true) == nil, "Linux engine there: no blocker")
    check(StartBlocker.of(name: "Doom", engine: .mullion, kind: .arm64, installed: false, canRun: true, rosetta: true, mach9Available: true, linuxEngine: true, hasLinuxEngine: false) == nil, "Linux engine downloads at the start")
    check(GameSheetStatus.of(name: "Doom", starting: true, runningFor: nil, engineInstalled: false, blocker: ferryWords).kind == .working, "starting wins")

    func blocker(engine: EngineID, kind: RuntimeKind, installed: Bool = true, canRun: Bool = true, rosetta: Bool = true,
                 mach9Available: Bool = true, linuxEngine: Bool = false) -> String? {
        StartBlocker.of(name: "Doom", engine: engine, kind: kind, installed: installed, canRun: canRun, rosetta: rosetta,
                        mach9Available: mach9Available, linuxEngine: linuxEngine, hasLinuxEngine: true)
    }
    let rosettaWords = "Rosetta 2 isn't installed, and D3DMetal needs it. Open Ferry ▸ Settings ▸ System and click Install Rosetta, or set Translation to Mullion, which doesn't need Rosetta."
    let d3dmetalWords = "D3DMetal only runs 64-bit programs, and Doom is 32-bit. In its settings, set Translation to DXVK, WineD3D or Mullion."
    let mach9Words = "Mach9 needs macOS 26.4 or later. In Doom's settings, set Translation to Auto."
    let mullionWords = "MetalSharp Wine runs 32-bit programs only on macOS 26.4 or later. Set Translation to DXVK or WineD3D."
    check(blocker(engine: .d3dmetal, kind: .gptk, rosetta: false) == rosettaWords, "Rosetta missing blocks Play")
    check(blocker(engine: .dxvk, kind: .staging, rosetta: false)
          == "Rosetta 2 isn't installed, and DXVK needs it. Open Ferry ▸ Settings ▸ System and click Install Rosetta, or set Translation to Mullion, which doesn't need Rosetta.",
          "Rosetta refusal names the engine")
    check(blocker(engine: .mullion, kind: .arm64, rosetta: false) == nil, "Mullion on FEX doesn't need Rosetta")
    check(blocker(engine: .d3dmetal, kind: .gptk, canRun: false) == d3dmetalWords, "32-bit on D3DMetal blocks Play")
    check(blocker(engine: .mach9, kind: .mach9, mach9Available: false) == mach9Words, "Mach9 before macOS 26.4 blocks Play")
    check(blocker(engine: .mullion, kind: .arm64, canRun: false) == mullionWords, "32-bit on Mullion before macOS 26.4 blocks Play")
    check(blocker(engine: .d3dmetal, kind: .gptk) == nil, "64-bit on D3DMetal: no blocker")
    check(blocker(engine: .dxvk, kind: .staging) == nil && blocker(engine: .wined3d, kind: .staging) == nil,
          "32-bit on DXVK or WineD3D (canRun true): no blocker")
    check(blocker(engine: .mach9, kind: .mach9) == nil, "Mach9 where it's available: no blocker")
    check(blocker(engine: .mullion, kind: .arm64) == nil, "Mullion that runs the program: no blocker")
    check(blocker(engine: .d3dmetal, kind: .gptk, canRun: false, rosetta: false) == rosettaWords, "Rosetta wins over 32-bit")
    check(blocker(engine: .ferry, kind: .ferry, installed: false, rosetta: false)
          == "Rosetta 2 isn't installed, and Ferry's Wine needs it. Open Ferry ▸ Settings ▸ System and click Install Rosetta, or set Translation to Mullion, which doesn't need Rosetta.",
          "Rosetta wins over the Ferry engine missing")
    check(blocker(engine: .d3dmetal, kind: .gptk, canRun: false, rosetta: false, mach9Available: false, linuxEngine: true) == nil,
          "Linux engine: the other checks don't apply")
    let d3dmetal32 = GameSheetStatus.of(name: "Doom", starting: false, runningFor: nil, engineInstalled: true,
                                        blocker: blocker(engine: .d3dmetal, kind: .gptk, canRun: false))
    check(d3dmetal32.kind == .attention && d3dmetal32.text == d3dmetalWords, "32-bit on D3DMetal isn't Ready: \(d3dmetal32)")

    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let app = (try? String(contentsOfFile: repo + "/Sources/AppModel.swift", encoding: .utf8)) ?? ""
    let linuxSetup = (try? String(contentsOfFile: repo + "/Sources/LinuxEngineSetup.swift", encoding: .utf8)) ?? ""
    let sheet = (try? String(contentsOfFile: repo + "/Sources/GameSettingsView.swift", encoding: .utf8)) ?? ""
    check(app.contains("if let refusal = startBlocker(g) { throw FerryError(refusal) }"), "prepare refuses with startBlocker")
    for gone in ["throw FerryError(String(localized: \"Rosetta 2 isn't installed", "throw FerryError(String(localized: \"D3DMetal only runs",
                 "throw FerryError(String(localized: \"Mach9 needs macOS 26.4", "throw FerryError(String(localized: \"MetalSharp Wine runs 32-bit"] {
        check(!app.contains(gone), "prepare's refusal is StartBlocker's now: \(gone)")
    }
    check(app.contains("if kind.needsRosetta && !runtimes.rosetta { await runtimes.checkRosetta() }"), "prepare still checks Rosetta before the blocker")
    check(linuxSetup.contains("throw FerryError(StartBlocker.linuxEngineMissing(g.name))"), "the Linux engine's start refuses with StartBlocker's words")
    check(sheet.components(separatedBy: "blocker: model.startBlocker(g)").count - 1 == 1, "the sheet's header shows startBlocker")

    let back = "Ferry doesn't download it again by itself: to use it again, reinstall it from Settings ▸ Components."
    let reinstall = "Deletes it; to use it again, reinstall it from Settings ▸ Components."
    let unusedNote = "Not used by any program in your library. To remove it, use Settings ▸ Engines."
    let redownload = "Deletes this engine; Ferry downloads it again if a game needs it."
    check(RuntimeKind.sunshine.storageNote(users: []) == "Used by Settings ▸ Streaming. " + back, "Sunshine serves Streaming")
    check(RuntimeKind.metalvr.storageNote(users: []) == "Used by games with VR (Beta) turned on. " + back, "MetalVR serves VR games")
    check(RuntimeKind.metalvulkan.storageNote(users: [])
          == "Used by DirectX 12 games, and Vulkan games set to MetalVulkan's MoltenVK, on Ferry's Wine Engine. " + back, "MetalVulkan serves DirectX 12 games")
    for k in [RuntimeKind.sunshine, .metalvr, .metalvulkan, .ferry, .x64] {
        let note = k.storageNote(users: [])
        check(!note.contains("downloads it again") && note.hasSuffix(back), "\(k.rawValue): Storage sends it back to Components: \(note)")
        check(k.removeHelp == reinstall, "\(k.rawValue): Remove says to reinstall from Components: \(k.removeHelp)")
    }
    for k in [RuntimeKind.sunshine, .metalvr, .metalvulkan] {
        check(!k.storageNote(users: []).contains("Not used by any program"), "\(k.rawValue): never 'not used by any program'")
    }
    check(RuntimeKind.ferry.storageNote(users: ["Steam", "Notepad++"]) == "Used by Steam, Notepad++.", "ferry engine lists its programs")
    check(RuntimeKind.ferry.storageNote(users: []) == unusedNote + " " + back, "unused ferry engine comes back from Components")
    for k in [RuntimeKind.gptk, .staging, .dxvk, .arm64, .mach9] {
        check(k.storageNote(users: []) == unusedNote, "\(k.rawValue): unused note as before")
        check(k.storageNote(users: ["Steam", "Notepad++"]) == "Used by Steam, Notepad++.", "\(k.rawValue): users as before")
        check(k.removeHelp == redownload, "\(k.rawValue): Remove help as before")
    }
    let storage = (try? String(contentsOfFile: repo + "/Sources/Storage.swift", encoding: .utf8)) ?? ""
    let views = (try? String(contentsOfFile: repo + "/Sources/Views.swift", encoding: .utf8)) ?? ""
    check(storage.contains("note: kind.storageNote(users: users.map(\\.name))"), "Storage's engine rows use storageNote")
    check(views.contains("String(localized: \"It isn't installed.\") : kind.removeHelp)"), "Remove's help uses removeHelp")
}
