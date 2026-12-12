import Foundation

func runSetupSpaceTests() {
    let gb: Int64 = 1_000_000_000
    let libraries: [Component] = [.visualCpp, .directX, .dotNet48, .dotNetModern, .xna, .vb6, .openAL, .physX, .lav, .shaderCompiler]
    func covers(_ estimate: Int64, _ measured: Double, _ what: String) {
        let gib = Int64(measured * 1_073_741_824)
        check(estimate >= gib && estimate < gib + 400_000_000, "\(what): \(estimate) for \(measured) GB measured")
    }
    for (kind, measured) in [(RuntimeKind.arm64, 3.2), (.mach9, 2.9), (.staging, 2.6), (.ferry, 2.7), (.gptk, 0.41)] {
        covers(SetupSpace.environment(kind, libraries: libraries), measured, "\(kind.rawValue)'s environment")
    }
    for (c, measured) in [(Component.metalSharp, 3.4), (.mach9, 1.1), (.staging, 0.86), (.gptk, 0.78), (.ferryWine, 0.99)] {
        covers(SetupSpace.size(c).kept, measured, "\(c.rawValue), unpacked")
    }
    covers(libraries.reduce(0) { $0 + SetupSpace.size($1).installers }, 0.85, "the cache after setup")

    let engines: [Component] = [.gptk, .staging, .metalSharp, .mach9, .dxvk, .gstreamer]
    let kinds: [RuntimeKind] = [.gptk, .staging, .arm64, .mach9]
    let full = SetupSpace.setupPeak(adding: engines + libraries, environments: kinds, libraries: libraries)
    let small = SetupSpace.setupPeak(adding: [.gptk, .staging] + libraries, environments: [.gptk, .staging], libraries: libraries)
    check(full > 17 * gb && small > 5 * gb && small < full, "unticking engines needs less (\(small), \(full))")
    check(SetupSpace.setupPeak(adding: [], environments: kinds, libraries: libraries) < full, "what's already installed isn't counted")
    check(SetupSpace.environment(.gptk, libraries: [.dotNet48]) == SetupSpace.emptyEnvironment(.gptk), "a 32-bit installer adds nothing to D3DMetal's")

    for c in Component.allCases where c != .rosetta {
        let s = SetupSpace.size(c)
        check(s.kept + s.installers > 0 && SetupSpace.componentPeak(c, missingFrom: 1, cached: false) > Int64(c.approxBytes), "\(c.rawValue) needs more than its download")
    }
    check(SetupSpace.componentPeak(.metalSharp, missingFrom: 0, cached: false) == 5_250_000_000, "an engine's download and its unpacked copy are there together")
    check(SetupSpace.componentPeak(.dotNet48, missingFrom: 3, cached: false) == 255_000_000 + 3 * 350_000_000, "a library goes into each environment that lacks it")
    check(SetupSpace.componentPeak(.dotNetModern, missingFrom: 1, cached: true) == 800_000_000, "missing from one environment, already downloaded: only that one")
    check(SetupSpace.componentPeak(.webView2, missingFrom: 0, cached: true) == 900_000_000, "a cached installer still has to unpack")

    check(SetupSpace.shortfall(free: 6 * gb, peak: 5 * gb) == nil, "enough with the margin")
    check(SetupSpace.shortfall(free: 6 * gb - 1, peak: 5 * gb) == 6 * gb, "short: what has to be free, margin included")
    check(SetupSpace.shortfall(free: nil, peak: 5 * gb) == nil, "unknown free space doesn't stop it")
    check(SetupSpace.text(4_910_000_000) == DiskSpace.text(5 * gb), "an estimate is rounded up")
    let m = SetupSpace.message(needed: 6 * gb, free: 2 * gb)
    check(m.contains(DiskSpace.text(6 * gb)) && m.contains(DiskSpace.text(2 * gb)), "says what's needed and what's free")

    check(SetupSpace.download([.rosetta, .staging, .visualCpp, .dotNet48], measured: [.staging: 240, .dotNet48: 0]) == 95_000_240, "the download's total")
    check(SetupSpace.download([.staging, .gptk, .visualCpp], measured: [.staging: 240]) == nil
          && SetupSpace.download([.gstreamer], measured: [:]) == nil, "no total when a size isn't known")
    let views = repoText("Sources/Views.swift")
    check(views.contains(".task(id: model.setupRunning) { measured = model.setupRunning ? nil : await model.downloadEstimates() }"), "measured again after a run")

    let setup = repoText("Sources/Setup.swift"), status = repoText("Sources/ComponentStatus.swift")
    check(setup.contains("guard spaceChecked || hasRoom(for: setupPeak()), !installBusy else { return }   // again: one can start while the question is open\n        setupRunning = true"), "setup checks the room before it starts, then again that nothing else is installing")
    check(setup.contains("env[\"FERRY_DEV_SETUP\"] == \"1\" && !setupComplete { runSetup(spaceChecked: true) }"), "an unattended test setup isn't asked")
    check(setup.contains("missingFrom: environments(for: c).filter { !libraryInstalled(c, in: $0) }.count, cached: isCached(c))"), "Install Now counts what it will really add")
    check(status.contains("guard spaceChecked || hasRoom(for: peak(of: c)), !installBusy else { return }   // again: one can start while the question is open\n        installingComponent = c"), "Install Now checks the room before it starts, then again that nothing else is installing")
    let run = repoText("Sources/AssistantRun.swift")
    check(run.contains("installComponentNow(comp, spaceChecked: true)") && run.contains("or use Install Now in Settings ▸ Components"),
          "the assistant's install asks about space once, and its refusal says the way on")
    check(views.components(separatedBy: "model.runSetup()").count == 5 && views.components(separatedBy: " InstallWaitLine()").count == 5, "greyed setup buttons say what they wait for")
    check(setup.contains("AppDelegate.isSettings(window) {\n            UserDefaults.standard.set(\"storage\", forKey: SettingsView.tabKey)")
          && setup.contains("troubleshootGame = nil\n            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showStorage = true }"),
          "Free Up Space… shows Storage over the window it was asked from")
    check(views.contains(#"presenting: spaceAsk) { ask in\n            Button("Free Up Space…") { UserDefaults.standard.set("storage", forKey: SettingsView.tabKey) }"#.replacingOccurrences(of: "\\n", with: "\n")),
          "and so does Settings ▸ Engines' question")
}
