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
}
