import Foundation

func runEngineSafetyTests() {
    check(EngineUpdateGate.refusal(running: false, preparing: false) == nil, "update_allowed_when_idle")
    check(EngineUpdateGate.refusal(running: true, preparing: false)?.contains("Quit") == true, "update_refused_while_running")
    check(EngineUpdateGate.refusal(running: false, preparing: true)?.contains("getting ready") == true,
          "update_refused_while_preparing")
    check(EngineUpdateGate.startRefusal(updating: true) != nil && EngineUpdateGate.startRefusal(updating: false) == nil,
          "start_refused_while_updating")
}

func runSwapTests() {
    let root = tempDir()
    make(root, ["dest/old.txt", "new/new.txt"])
    let dest = root.appendingPathComponent("dest"), new = root.appendingPathComponent("new")
    try? FileManager.default.swapIn(new, for: dest)
    check(FileManager.default.exists(dest.appendingPathComponent("new.txt")) && !FileManager.default.exists(dest.appendingPathComponent("old.txt"))
          && !FileManager.default.exists(new) && !FileManager.default.exists(root.appendingPathComponent("dest.old")),
          "swap_replaces_and_cleans_up")

    let missing = root.appendingPathComponent("not-there")
    var threw = false
    do { try FileManager.default.swapIn(missing, for: dest) } catch { threw = true }
    check(threw && FileManager.default.exists(dest.appendingPathComponent("new.txt")), "swap_failure_puts_old_back")

    make(root, ["fresh/a.txt"])
    let empty = root.appendingPathComponent("empty-dest")
    try? FileManager.default.swapIn(root.appendingPathComponent("fresh"), for: empty)
    check(FileManager.default.exists(empty.appendingPathComponent("a.txt")), "swap_into_nothing")
}

func runSwapRestoreTests() {
    let root = tempDir()
    make(root, ["arm64.old/wine", "gptk/wine", "gptk.old/wine"])
    FileManager.default.restoreInterruptedSwaps(in: root)
    check(FileManager.default.exists(root.appendingPathComponent("arm64/wine")) && !FileManager.default.exists(root.appendingPathComponent("arm64.old"))
          && FileManager.default.exists(root.appendingPathComponent("gptk.old")), "interrupted_swap_restored")
    make(root, ["mach9.deleting/.ferry.json"])
    let leftovers = FileManager.default.restoreInterruptedSwaps(in: root)
    check(!FileManager.default.exists(root.appendingPathComponent("mach9"))
          && leftovers.map(\.lastPathComponent) == ["mach9.deleting"], "deleting_copy_never_restored")
    let swapRoot = tempDir()
    make(swapRoot, ["d/a", "n/b"])
    try? FileManager.default.swapIn(swapRoot.appendingPathComponent("n"), for: swapRoot.appendingPathComponent("d"))
    check(((try? FileManager.default.contentsOfDirectory(atPath: swapRoot.path)) ?? []) == ["d"], "swap_leaves_no_old_or_deleting")
}

func runTimeLimitTests() async {
    final class Flag: @unchecked Sendable { var stopped = false }
    let flag = Flag()
    let started = Date()
    let hung = await Shell.run("/bin/sleep", ["30"], limit: 0.5, stop: { flag.stopped = true })
    check(hung == nil && flag.stopped && Date().timeIntervalSince(started) < 10, "time_limit_stops_a_hung_step")
    let quick = Flag()
    let done = await Shell.run("/usr/bin/true", [], limit: 5, stop: { quick.stopped = true })
    check(done == 0 && !quick.stopped, "time_limit_leaves_a_quick_step")

    let started2 = Date()
    let stuck = await Shell.run("/bin/sleep", ["30"], limit: 0.3, stopLimit: 0.5, stop: { try? await Task.sleep(nanoseconds: 60_000_000_000) })
    check(stuck == nil && Date().timeIntervalSince(started2) < 10, "time_limit_survives_a_stuck_stop")

    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let compat = (try? String(contentsOfFile: repo + "/Sources/Compatibility.swift", encoding: .utf8)) ?? ""
    if let start = compat.range(of: "func applyWindowsSettings("), let end = compat.range(of: "// MARK: Fonts", range: start.upperBound..<compat.endIndex) {
        let body = compat[start.lowerBound..<end.lowerBound]
        check(body.contains("try await runLimited(wine.path, [\"winecfg\"") && !body.contains("Shell.run("),
              "apply_settings_winecfg_has_a_time_limit")
        check(body.contains("try await applyRegistryLimited("), "apply_settings_regedit_has_a_time_limit")
    } else { check(false, "apply_settings_found") }
    let appModel = (try? String(contentsOfFile: repo + "/Sources/AppModel.swift", encoding: .utf8)) ?? ""
    if let call = appModel.range(of: "try await applyWindowsSettings(g.settings"),
       let recorded = appModel.range(of: "g.applied[kind.rawValue] = signature", range: call.upperBound..<appModel.endIndex) {
        check(appModel[call.upperBound..<recorded.lowerBound].contains("catch"), "apply_settings_timeout_not_recorded_as_applied")
        check(appModel[call.upperBound..<recorded.lowerBound].contains("[\"-k\"], env: env, log: setupLog, limit: Self.wineKillLimit"),
              "apply_settings_session_end_has_a_time_limit")
    } else { check(false, "apply_settings_call_found") }

    var stored: String? = nil
    check(RefreshAttempts.mayRetry(stored, version: "v14.0"), "refresh_first_try")
    stored = RefreshAttempts.started(stored, version: "v14.0")
    check(RefreshAttempts.mayRetry(stored, version: "v14.0"), "refresh_one_retry")
    stored = RefreshAttempts.started(stored, version: "v14.0")
    check(!RefreshAttempts.mayRetry(stored, version: "v14.0"), "refresh_not_rerun_at_every_launch")
    check(RefreshAttempts.isLastTry(stored, version: "v14.0"), "refresh_last_try_says_so")
    check(RefreshAttempts.mayRetry(stored, version: "v15.0"), "refresh_new_version_tries_again")
    check(RefreshAttempts.started(stored, version: "v14.0", byUser: true) == "v14.0 1", "refresh_user_action_starts_over")
}

func runMullion32Tests() {
    let fm = FileManager.default
    let current = "v14.0 MetalSharp-Wine-14.0-arm64.zip libs2"
    check(TemplateUpdate.isCurrent(marker: current, asset: "MetalSharp-Wine-14.0-arm64.zip", librarySet: 2), "marker_current")
    check(!TemplateUpdate.isCurrent(marker: current, asset: "MetalSharp-Wine-15.0-arm64.zip", librarySet: 2)
          && !TemplateUpdate.isCurrent(marker: current, asset: "MetalSharp-Wine-14.0-arm64.zip", librarySet: 3)
          && !TemplateUpdate.isCurrent(marker: nil, asset: "MetalSharp-Wine-14.0-arm64.zip", librarySet: 2), "marker_stale")

    let root = tempDir()
    let day = ISO8601DateFormatter().date(from: "2026-12-07T12:00:00Z")!
    make(root, ["full/windows-arm64/system.reg", "full/windows-arm64/drive_c/windows/syswow64/", "full/windows-arm64/drive_c/users/save.dat"])
    let full = root.appendingPathComponent("full/windows-arm64")
    check((try? Mullion32.moveAsideIfLacks32Bit(full, now: day)) == .some(nil)
          && fm.exists(full.appendingPathComponent("drive_c/users/save.dat")), "prefix_with_syswow64_never_touched")

    make(root, ["old/windows-arm64/system.reg", "old/windows-arm64/drive_c/windows/system32/", "old/windows-arm64/drive_c/users/save.dat"])
    let old = root.appendingPathComponent("old/windows-arm64")
    let aside = (try? Mullion32.moveAsideIfLacks32Bit(old, now: day)) ?? nil
    check(aside?.deletingLastPathComponent().lastPathComponent == "old" && aside?.lastPathComponent.contains("2026-12-07") == true
          && fm.exists(aside!.appendingPathComponent("drive_c/users/save.dat")) && !fm.exists(old)
          && aside?.lastPathComponent.hasPrefix("windows-") == false, "prefix_without_syswow64_moved_aside_dated")

    make(root, ["old/windows-arm64/system.reg"])
    let second = (try? Mullion32.moveAsideIfLacks32Bit(old, now: day)) ?? nil
    check(second != nil && second != aside && fm.exists(aside!), "second_move_aside_same_day_keeps_first")

    check((try? Mullion32.moveAsideIfLacks32Bit(root.appendingPathComponent("none/windows-arm64"), now: day)) == .some(nil),
          "no_prefix_nothing_moved")
}

func runLibraryGapTests() {
    check(LibraryGaps.updated(nil, tried: ["visualCpp", "directX"], failed: ["visualCpp"]) == "visualCpp", "gap_recorded")
    check(LibraryGaps.updated("visualCpp xna", tried: ["visualCpp"], failed: []) == "xna", "gap_cleared_when_it_works")
    check(LibraryGaps.updated("xna", tried: ["directX"], failed: ["directX"]) == "directX xna", "gaps_kept_and_added")
    check(LibraryGaps.updated("visualCpp", tried: ["visualCpp"], failed: ["visualCpp"]) == "visualCpp", "gap_failing_again_stays")
    check(LibraryGaps.parse(" visualCpp  directX ") == ["visualCpp", "directX"] && LibraryGaps.parse(nil).isEmpty, "gaps_parsed")
    let a = "vc_redist_2015-2022.x86.exe", b = "vcredist_2013.x86.exe", c = "directx_Jun2010_redist.exe"
    let first = LibraryGaps.retryPlan(gaps: [a, b], retried: nil, version: "v14.0")
    check(first.toTry == [a, b] && LibraryGaps.retried(first.record, version: "v14.0") == [a, b], "gap_retry_planned_and_recorded_first")
    check(LibraryGaps.retryPlan(gaps: [a, b], retried: first.record, version: "v14.0").toTry.isEmpty, "gap_retried_once_per_version")
    check(LibraryGaps.retryPlan(gaps: [a, b], retried: first.record, version: "v15.0").toTry == [a, b], "gap_retried_again_on_new_version")
    let partial = LibraryGaps.retryPlan(gaps: [a, b, c], retried: "v14.0 \(a)", version: "v14.0")
    check(partial.toTry == [b, c] && LibraryGaps.retried(partial.record, version: "v14.0") == [a, b, c], "gap_retry_adds_to_record")
    let built = LibraryGaps.markTried([a, c], retried: nil, version: "v14.0")
    check(LibraryGaps.retryPlan(gaps: [a, c], retried: built, version: "v14.0").toTry.isEmpty, "gap_not_retried_right_after_build")
    check(LibraryGaps.retried("v13.0 \(a)", version: "v14.0").isEmpty && LibraryGaps.retried(nil, version: "v14.0").isEmpty,
          "gap_record_of_other_version_ignored")
    check(Component.visualCpp.installerLimit == 3 * 60, "vcpp_installer_limit_3_minutes")
    check(Component.dotNetModern.installerLimit == 10 * 60, "dotnet_modern_installer_limit_10_minutes")
    check(Component.dotNet48.installerLimit == 30 * 60, "dotnet48_installer_limit_30_minutes")
    check(Component.directX.installerLimit == 10 * 60 && Component.xna.installerLimit == 10 * 60
          && Component.physX.installerLimit == 10 * 60, "other_installer_limits_10_minutes")
    runVisualCppDetectionTests()
}

func runVisualCppDetectionTests() {
    let fm = FileManager.default
    guard let repo = ProcessInfo.processInfo.environment["FERRY_REPO"],
          let builtin = fm.contents(atPath: repo + "/Tests/Fixtures/wine-builtin-dll-header.bin") else {
        check(false, "wine_builtin_fixture_found"); return
    }
    var microsoft = Data("MZ".utf8) + Data(count: 62)
    microsoft += Data([0x0E, 0x1F, 0xBA, 0x0E, 0x00, 0xB4, 0x09, 0xCD, 0x21, 0xB8, 0x01, 0x4C, 0xCD, 0x21])
    microsoft += Data("This program cannot be run in DOS mode.\r\r\n$".utf8) + Data(count: 32)
    let placeholder = Data("MZ".utf8) + Data(count: 62) + Data("Wine placeholder DLL".utf8) + Data(count: 16)

    let root = tempDir()
    func put(_ path: String, _ data: Data) {
        let u = root.appendingPathComponent(path)
        try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: u)
    }
    put("builtin.dll", builtin); put("microsoft.dll", microsoft); put("placeholder.dll", placeholder); put("tiny.dll", Data("MZ".utf8))
    check(LibraryGaps.isWineBuiltin(root.appendingPathComponent("builtin.dll")), "wine_builtin_dll_recognised")
    check(LibraryGaps.isWineBuiltin(root.appendingPathComponent("placeholder.dll")), "wine_placeholder_dll_recognised")
    check(!LibraryGaps.isWineBuiltin(root.appendingPathComponent("microsoft.dll")), "microsoft_dll_not_builtin")
    check(!LibraryGaps.isWineBuiltin(root.appendingPathComponent("tiny.dll")), "short_file_not_builtin")

    let windows = root.appendingPathComponent("drive_c/windows")
    for dir in ["system32", "syswow64"] {
        for dll in ["msvcp100", "msvcr100", "msvcp110", "msvcr110", "msvcp120", "msvcr120", "msvcp140", "vcruntime140", "vcruntime140_1"] {
            put("drive_c/windows/\(dir)/\(dll).dll", microsoft)
        }
    }
    check(LibraryGaps.visualCppGaps(windows: windows, ticked: true).isEmpty, "microsoft_vcpp_present")
    put("drive_c/windows/system32/msvcp140.dll", builtin)
    put("drive_c/windows/system32/vcruntime140_1.dll", builtin)
    put("drive_c/windows/system32/msvcr120.dll", builtin)
    put("drive_c/windows/syswow64/msvcp140.dll", builtin)
    check(LibraryGaps.visualCppGaps(windows: windows, ticked: true).isEmpty, "wine_msvcp140_next_to_microsoft_vcruntime140_present")
    put("drive_c/windows/syswow64/vcruntime140.dll", builtin)
    check(LibraryGaps.visualCppGaps(windows: windows, ticked: true) == ["vc_redist_2015-2022.x86.exe"], "builtin_vcruntime140_32bit_missing")
    put("drive_c/windows/system32/vcruntime140.dll", builtin)
    put("drive_c/windows/system32/msvcp120.dll", builtin)
    check(Set(LibraryGaps.visualCppGaps(windows: windows, ticked: true))
          == ["vc_redist_2015-2022.x86.exe", "vc_redist_2015-2022.x64.exe", "vcredist_2013.x64.exe"], "builtin_64bit_runtimes_missing")
    try? fm.removeItem(at: windows.appendingPathComponent("syswow64/msvcp110.dll"))
    put("drive_c/windows/syswow64/msvcr110.dll", builtin)
    try? fm.removeItem(at: windows.appendingPathComponent("system32/msvcp110.dll"))
    let gaps = LibraryGaps.visualCppGaps(windows: windows, ticked: true)
    check(gaps.contains("vcredist_2012.x86.exe") && !gaps.contains("vcredist_2012.x64.exe"), "absent_runtime_missing_only_with_the_rest_wines")
    for (runtime, dll) in zip(LibraryGaps.visualCppRuntimes, ["msvcp100", "msvcp100", "msvcp110", "msvcp110", "msvcp120", "msvcp120", "vcruntime140", "vcruntime140"]) {
        check(runtime.dlls.contains(dll), "\(runtime.installer)_lists_unversioned_\(dll)")
    }
    check(LibraryGaps.visualCppGaps(windows: windows, ticked: false).isEmpty, "unticked_vcpp_nothing_missing")
    try? fm.removeItem(at: windows.appendingPathComponent("syswow64"))
    check(!LibraryGaps.visualCppGaps(windows: windows, ticked: true).contains { $0.hasSuffix(".x86.exe") }, "no_syswow64_no_32bit_gaps")
    try? fm.removeItem(at: root)
}

func runEngineSpaceTests() {
    check(DiskSpace.updateShortfall(free: 2_000_000_000, engines: [.arm64]) == DiskSpace.neededForUpdate(engines: 1), "one_engine_short")
    check(DiskSpace.updateShortfall(free: 20_000_000_000, engines: [.arm64]) == nil, "one_engine_enough")
    check(DiskSpace.updateShortfall(free: nil, engines: [.arm64]) == nil, "unknown_space_doesnt_ask")
    check(DiskSpace.updateShortfall(free: 7_000_000_000, engines: [.arm64, .x64, .dxvk]) == DiskSpace.neededForUpdate(engines: 2), "dxvk_not_counted")
    check(DiskSpace.updateMessage(needed: 6_000_000_000, free: 2_000_000_000).contains("Updating needs about"), "space_message")
}

func runEngineSwapGuardTests() {
    check(EngineUpdateGate.swapRefusal(othersUsingEngine: 0) == nil, "swap_allowed_when_engine_idle")
    check(EngineUpdateGate.swapRefusal(othersUsingEngine: 1)?.contains("Quit") == true, "swap_refused_while_engine_in_use")
}

func runSteamRestartTests() {
    let ps = "  101 Z:\\\\Users\\\\me\\\\Steam\\\\steam.exe -silent\n  102 /Applications/Other.app/Contents/MacOS/other"
    check(AssistantRuns.steamClientRunning(psOutput: ps.lowercased()) && !AssistantRuns.steamClientRunning(psOutput: "  5 c:\\\\game\\\\game.exe"),
          "steam_client_seen_in_ps")
    check(AssistantRuns.mayRestartThroughSteam(status: 0, seconds: 1, steamRunning: true), "clean_quick_quit_with_steam_waits")
    check(!AssistantRuns.mayRestartThroughSteam(status: 0, seconds: 1, steamRunning: false), "no_steam_no_wait")
    check(!AssistantRuns.mayRestartThroughSteam(status: 3, seconds: 1, steamRunning: true), "error_code_no_wait")
    check(!AssistantRuns.mayRestartThroughSteam(status: 0, seconds: 30, steamRunning: true), "long_run_no_wait")
    runSteamRestartTimingTests()
}

func runSteamRestartTimingTests() {
    let quit = Date(timeIntervalSince1970: 1_000_000)
    check(AssistantRuns.steamRestartWait == 30, "steam_restart_wait_still_30_seconds")
    check(AssistantRuns.restartLookDeadline(status: 0, seconds: 3, steamRunning: true, now: quit) == quit.addingTimeInterval(30),
          "deadline_30_seconds_after_the_quit")
    check(AssistantRuns.restartLookDeadline(status: 0, seconds: 3, steamRunning: false, now: quit) == nil, "no_steam_no_deadline")
    check(AssistantRuns.restartLookDeadline(status: 1, seconds: 3, steamRunning: true, now: quit) == nil, "error_code_no_deadline")

    func simulate(steam: Bool, back: (at: Double, for: Double)?, stoppedByFerry: Bool = false) -> (handedOff: Bool, endedAfter: Double) {
        let until = AssistantRuns.restartLookDeadline(status: 0, seconds: 3, steamRunning: steam, now: quit)
        var t = 0.0, handedOff = false
        while true {
            let found = back.map { t >= $0.at && t < $0.at + $0.for } ?? false
            guard AssistantRuns.keepLooking(found: found, handedOff: &handedOff, now: quit.addingTimeInterval(t), until: until,
                                            stoppedByFerry: stoppedByFerry) else { break }
            t += 2
            if t > 600 { break }
        }
        return (handedOff, t)
    }
    let quick = simulate(steam: true, back: (at: 6, for: 100))
    check(quick.handedOff && quick.endedAfter == 106, "steam_restart_after_6s_counts_and_is_followed_until_it_closes")
    check(simulate(steam: true, back: (at: 28, for: 10)).handedOff, "steam_restart_at_28s_still_found")
    let late = simulate(steam: true, back: (at: 32, for: 10))
    check(!late.handedOff && late.endedAfter == 30, "steam_restart_after_30s_missed_and_the_look_ends_at_30s")
    check(!simulate(steam: false, back: (at: 6, for: 10)).handedOff && simulate(steam: false, back: nil).endedAfter == 0,
          "no_steam_no_look")
    check(simulate(steam: true, back: nil).endedAfter == 30, "nothing_back_look_ends_at_30s")
    check(simulate(steam: true, back: nil, stoppedByFerry: true).endedAfter == 0, "stopped_by_ferry_no_look")
    let twice = simulate(steam: true, back: (at: 4, for: 6))
    check(twice.handedOff && twice.endedAfter == 10, "after_the_restart_closes_no_second_wait")
}
