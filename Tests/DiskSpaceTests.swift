import Foundation

func runDiskSpaceTests() {
    check(DiskSpace.level(free: 10_000_000_000) == .ok, "plenty of space is ok")
    check(DiskSpace.level(free: 2_000_000_000) == .low, "2 GB is low")
    check(DiskSpace.level(free: 119_000_000) == .full, "119 MB is full")
    check(DiskSpace.level(free: nil) == .ok, "unreadable free space doesn't warn")
    check(DiskSpace.neededForUpdate(engines: 2) == 12_000_000_000, "two engine updates need twice the room")

    for line in ["Error: No space left on device", "The file couldn't be saved because there isn't enough space.",
                 "0024:err:file: NtWriteFile returned c000007f", "hr 0x80070070", "write failed: ENOSPC"] {
        check(DiskSpace.isFullDiskLine(line.lowercased()), "full disk recognised: \(line)")
    }
    check(!DiskSpace.isFullDiskLine("0024:fixme:d3d: something unrelated"), "unrelated line isn't a full disk")
    check(DiskSpace.fullDiskLine(in: "a\nb: No space left on device\nc") == "b: No space left on device", "first full-disk line found")

    check(LogFiles.title("game") == "Last start" && LogFiles.title("setup") == "Setup", "log titles")
    check(LogFiles.title("fill-x64") == "Ready-made environment (x64)", "fill log title")
    check(LogFiles.title("install-dotNet48") == "Library install: dotNet48", "install log title")
    let now = Date()
    func file(_ n: String, _ age: TimeInterval) -> LogFile {
        LogFile(url: URL(fileURLWithPath: "/l/\(n).log"), size: 1, modified: now.addingTimeInterval(-age))
    }
    let order = LogFiles.sorted([file("mod-installer", 1), file("setup", 50), file("rov", 5), file("game", 100)]).map(\.name)
    check(order == ["game", "setup", "mod-installer", "rov"], "logs: last start, setup, then newest first")

    let log = "0024:fixme:ntdll:x\n0024:err:module:import_dll Library a.dll not found\nnormal line\nFerry couldn't copy x.dll"
    check(LogFiles.filter(log, search: "", problemsOnly: true) == "0024:err:module:import_dll Library a.dll not found\nFerry couldn't copy x.dll",
          "problems only keeps errors, drops fixme")
    check(LogFiles.filter(log, search: "NORMAL", problemsOnly: false) == "normal line", "search ignores case")
    check(LogFiles.filter(log, search: "", problemsOnly: false) == log, "no filter shows everything")

    let dir = tempDir()
    let big = dir.appendingPathComponent("game.log")
    try? Data(("first line\n" + String(repeating: "x", count: 100) + "\nlast line\n").utf8).write(to: big)
    let t = LogFiles.tail(big, limit: 30)
    check(t.text == "last line\n" && t.skipped > 0, "tail starts on a whole line and says what it skipped")
    check(LogFiles.list(in: dir).map(\.name) == ["game"], "lists .log files")
    let crlf = dir.appendingPathComponent("setup.log")
    try? Data("one\r\ntwo\r\n".utf8).write(to: crlf)
    check(LogFiles.tail(crlf).text == "one\ntwo\n", "Windows line endings become plain ones")
}

func runAntiCheatTests() {
    check(AntiCheat.kind(of: "Easy Anti-Cheat") == .linuxCapable && AntiCheat.kind(of: "BattlEye") == .linuxCapable, "EAC and BattlEye can run with Linux support")
    check(AntiCheat.kind(of: "Riot Vanguard") == .kernel && AntiCheat.kind(of: "ACE anti-cheat") == .kernel && AntiCheat.kind(of: "EA Anti-Cheat") == .kernel, "kernel anti-cheat")
    check(AntiCheat.kind(of: "PunkBuster") == .unknown, "unknown anti-cheat")
    check(AntiCheat.warning("Easy Anti-Cheat").contains("Linux engine"), "EAC warning mentions the Linux engine")
    check(AntiCheat.warning("Riot Vanguard").contains("can't run on a Mac at all"), "kernel warning says it can't run")
    check(!AntiCheat.warning("Easy Anti-Cheat").contains("can't run on a Mac at all"), "EAC isn't called impossible")
}

func runAntiCheatScanTests() {
    check(AntiCheat.detect(["EasyAntiCheat", "start_protected_game.exe", "BEService_x64.exe"]) == ["Easy Anti-Cheat", "BattlEye"], "names each anti-cheat once")
    check(AntiCheat.detect(["vgk.sys", "Vanguard Saga.exe"]) == ["Riot Vanguard"], "Vanguard by its driver, not a game called Vanguard")
    check(AntiCheat.listed(["A", "B", "C"]) == "A, B and C" && AntiCheat.listed(["A"]) == "A", "joins names")

    let fm = FileManager.default
    let root = tempDir().appendingPathComponent("Some Game")
    let win64 = root.appendingPathComponent("SomeGame/Binaries/Win64")
    for d in [win64, root.appendingPathComponent("Engine"), root.appendingPathComponent("EasyAntiCheat")] {
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
    }
    let exe = win64.appendingPathComponent("SomeGame-Win64-Shipping.exe")
    fm.createFile(atPath: exe.path, contents: Data())
    check(AntiCheat.searchRoot(exeFolder: win64).lastPathComponent == "Some Game", "Unreal: the folder beside Engine")
    check(AntiCheat.scan(exe: exe, home: "/nonexistent") == ["Easy Anti-Cheat"], "finds Easy Anti-Cheat three folders up")
    try? fm.createDirectory(at: win64.appendingPathComponent("BattlEye"), withIntermediateDirectories: true)
    check(AntiCheat.scan(exe: exe, home: "/nonexistent") == ["Easy Anti-Cheat", "BattlEye"], "and BattlEye beside the program")
    let steam = tempDir().appendingPathComponent("Steam")
    try? fm.createDirectory(at: steam.appendingPathComponent("steamapps/common/G/EasyAntiCheat"), withIntermediateDirectories: true)
    fm.createFile(atPath: steam.appendingPathComponent("steam.exe").path, contents: Data())
    check(AntiCheat.scan(exe: steam.appendingPathComponent("steam.exe"), home: "/nonexistent").isEmpty, "Steam's library isn't searched")

    let json = """
    [{"name":"Elden Ring™","status":"Supported","anticheats":["Easy Anti-Cheat"],"storeIds":{"steam":"1245620"},"dateChanged":"2024-01-19T04:40:56.000Z"},
     {"name":"Blocked Game","status":"Denied","anticheats":["Easy Anti-Cheat","VAC"],"storeIds":{"epic":{"slug":"x"}}},
     {"name":"Odd","status":"Nonsense"}]
    """
    let list = AntiCheatList.parse(Data(json.utf8))
    check(list.count == 2 && list[0].updated == "2024-01-19" && list[1].steamID == nil, "parses the list, skips unknown statuses")
    check(AntiCheatList.match(list, steamID: "1245620", names: [])?.name == "Elden Ring™", "matches by Steam app id")
    check(AntiCheatList.match(list, steamID: nil, names: ["ELDEN RING"])?.status == .supported, "matches by name, ignoring case and ™")
    check(AntiCheatList.match(list, steamID: nil, names: ["Elden"]) == nil, "no partial name matches")
    let denied = AntiCheat.Report(found: [], listed: list[1], listChecked: true)
    check(denied.labels == ["Easy Anti-Cheat"] && denied.worksOnLinux == false, "list's anti-cheat counts, VAC doesn't")
    check(AntiCheat.Report(listed: AntiCheatList.parse(Data(#"[{"name":"K","status":"Broken","anticheats":["Anti-Cheat Expert"]}]"#.utf8)).first).kernel == "ACE anti-cheat", "ACE from the list is kernel-level")
    check(AntiCheat.warning("Easy Anti-Cheat", listed: list[1]).contains("won't work in Ferry"), "denied: won't work")
    check(AntiCheat.warning("Easy Anti-Cheat", listed: list[0]).contains("Anti-cheat (Linux engine)"), "supported: the setting")

    check(AntiCheat.summary(AntiCheat.Report(found: ["Easy Anti-Cheat"], listed: list[0]))?.hasPrefix("Uses Easy Anti-Cheat. AreWeAntiCheatYet says") == true, "assistant summary")
    check(AntiCheat.summary(AntiCheat.Report()) == nil, "no anti-cheat, no summary line")
    check(AppleChatLogic.asksAboutAntiCheat("Can I play this online?") && AppleChatLogic.asksAboutAntiCheat("easy anti cheat error"), "anti-cheat questions")
    check(!AppleChatLogic.asksAboutAntiCheat("the screen is black"), "other questions aren't")

    var s = SettingContext.test(engine: .d3dmetal, graphics: .dx11)
    s.linuxEngineInstalled = true
    func page(_ r: AntiCheat.Report) -> [FixStep] {
        TroubleshootFixes.steps(for: .antiCheat, FixContext(setting: s, fallbackOrder: [.d3dmetal], lowPowerMode: false, rovSeen: false,
                                                            learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: [], antiCheat: r))
    }
    let kernel = page(AntiCheat.Report(found: ["Riot Vanguard", "Easy Anti-Cheat"]))
    check(kernel.count == 1 && kernel[0].detail.contains("Riot Vanguard") && kernel[0].detail.contains("can't run on a Mac at all"), "kernel: a plain no")
    let blocked = page(denied)
    check(blocked.count == 1 && blocked[0].detail.contains("block Linux players") && !blocked.contains { $0.id == "linuxengine" }, "denied: says why, no switch")
    let ok = page(AntiCheat.Report(found: ["Easy Anti-Cheat"], listed: list[0], listChecked: true))
    check(ok.map(\.id) == ["note1", "linuxengine"] && ok[0].detail.contains("should work"), "supported: the switch")
    let be = page(AntiCheat.Report(found: ["BattlEye"]))
    check(be.count == 1 && be[0].detail.contains("BattlEye"), "BattlEye: named, not tested yet")
    let none = page(AntiCheat.Report(listChecked: true))
    check(none.count == 1 && none[0].detail.contains("found no anti-cheat") && !none.contains { $0.id == "log" }, "none found: says so, no log")
}
