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
