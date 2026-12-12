import Foundation

func runSunshineTests() {
    check(Component.sunshine.tier == .optional, "Sunshine is an Optional component")
    UserDefaults.standard.removeObject(forKey: Component.sunshine.defaultsKey)
    check(!Component.isOn(.sunshine), "Sunshine is never ticked by default")
    check(Component.sunshine.runtime == .sunshine && Component.sunshine.withoutIt != nil, "Sunshine is the Sunshine runtime, and says what's missed without it")
    check(RuntimeKind.sunshine.repo == "LizardByte/Sunshine" && !RuntimeKind.sunshine.hasEnvironment && !RuntimeKind.sunshine.needsRosetta,
          "Sunshine: LizardByte's releases, no Windows environment, no Rosetta")
    let wasIntel = Platform.isIntel
    Platform.isIntel = false
    check(RuntimeKind.sunshine.matches("Sunshine-macOS-arm64.dmg") && !RuntimeKind.sunshine.matches("Sunshine-macOS-x86_64.dmg"),
          "Apple silicon: the arm64 disk image")
    Platform.isIntel = true
    check(RuntimeKind.sunshine.matches("Sunshine-macOS-x86_64.dmg") && !RuntimeKind.sunshine.matches("Sunshine-macOS-arm64.dmg"),
          "Intel: the x86_64 disk image")
    Platform.isIntel = wasIntel
    for other in ["Sunshine-Windows-AMD64-installer.msi", "sunshine.rb", "Sunshine_2026.914.233613_x86_64.AppImage"] {
        check(!RuntimeKind.sunshine.matches(other), "not Sunshine's macOS download: \(other)")
    }
    check(Sunshine.signingRequirement.contains("anchor apple generic") && Sunshine.signingRequirement.contains(Sunshine.teamID),
          "the app must be signed with LizardByte's Developer ID")
    check(Sunshine.signingRequirement.contains("identifier \"dev.lizardbyte.app.Sunshine\""), "the app must be Sunshine itself (bundle id)")

    func mac(_ a: Int, _ b: Int) -> OperatingSystemVersion { OperatingSystemVersion(majorVersion: a, minorVersion: b, patchVersion: 0) }
    check(Sunshine.unavailableReason(macOS: mac(14, 1)) == "Needs macOS 14.2 or later." && Sunshine.unavailableReason(macOS: mac(14, 0)) != nil,
          "macOS 14.0 and 14.1: needs 14.2")
    check(Sunshine.unavailableReason(macOS: mac(14, 2)) == nil && Sunshine.unavailableReason(macOS: mac(27, 0)) == nil, "macOS 14.2 and later: available")
    check(Component.sunshine.needs == Sunshine.unavailableReason && Component.sunshine.listedHere, "Components lists Sunshine, greyed when it can't run")
    check(Component.allCases.filter { $0 != .sunshine }.allSatisfy { $0.needs == nil }, "other components keep their own rule (hidden where they can't run)")

    check(Sunshine.installNeeds(available: false, setupComplete: true, setupRunning: false, busy: false) == "Needs macOS 14.2 or later.", "install: old macOS")
    check(Sunshine.installNeeds(available: true, setupComplete: false, setupRunning: true, busy: false)?.contains("setup") == true, "install: setup running")
    check(Sunshine.installNeeds(available: true, setupComplete: false, setupRunning: false, busy: false)?.contains("Install in the main window") == true,
          "install: setup not done")
    check(Sunshine.installNeeds(available: true, setupComplete: true, setupRunning: false, busy: true)?.contains("in progress") == true, "install: busy")
    check(Sunshine.installNeeds(available: true, setupComplete: true, setupRunning: false, busy: false) == nil, "install: ready")

    check(EngineUpdateGate.sunshineRefusal(updates: [.staging, .sunshine], sunshineOpen: true)?.hasPrefix("Quit Sunshine first") == true, "update all: Sunshine open")
    check(EngineUpdateGate.sunshineRefusal(updates: [.staging, .sunshine], sunshineOpen: false) == nil
          && EngineUpdateGate.sunshineRefusal(updates: [.staging], sunshineOpen: true) == nil, "update all: nothing to refuse")

    check(Sunshine.restrictingWebUI(conf: nil) == "origin_web_ui_allowed = pc\n", "no conf: page on this Mac only")
    check(Sunshine.restrictingWebUI(conf: "sunshine_name = Den Mac") == "sunshine_name = Den Mac\norigin_web_ui_allowed = pc\n", "their settings kept")
    check(Sunshine.restrictingWebUI(conf: "  origin_web_ui_allowed = lan # mine\n") == nil, "their choice stays")
    check(Sunshine.restrictingWebUI(conf: "# origin_web_ui_allowed = lan\n") != nil, "a commented-out line isn't a choice")
    check(Sunshine.confValue("port", in: "port=48000\n") == "48000" && Sunshine.confValue("port", in: "portx = 1") == nil, "conf values")
    check(Sunshine.restrictingWebUI(conf: "origin_web_ui_allowed =\n") == nil && Sunshine.confValue("origin_web_ui_allowed", in: "origin_web_ui_allowed =") == "",
          "an empty setting is still their choice: no second line")

    let confDir = tempDir()
    let conf = confDir.appendingPathComponent("sub/sunshine.conf")
    check(Sunshine.limitWebUI(confFile: conf) == .limited && (try? String(contentsOf: conf, encoding: .utf8)) == "origin_web_ui_allowed = pc\n",
          "no file: written")
    check(Sunshine.limitWebUI(confFile: conf) == .personsChoice && !Sunshine.webUILimitUnknown(confFile: conf), "already set: left alone")
    let latin = confDir.appendingPathComponent("latin.conf")
    let latinBytes = Data("sunshine_name = Caf".utf8) + Data([0xE9, 0x0A, 0xFF, 0xFE])
    try? latinBytes.write(to: latin)
    check(Sunshine.limitWebUI(confFile: latin) == .couldNotLimit && (try? Data(contentsOf: latin)) == latinBytes
          && Sunshine.webUILimitUnknown(confFile: latin), "not UTF-8: byte-identical, and the tab warns")
    let locked = confDir.appendingPathComponent("locked.conf")
    let lockedBytes = Data("sunshine_name = Den\nport = 48000\n".utf8)
    try? lockedBytes.write(to: locked)
    try? FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
    let lockedResult = Sunshine.limitWebUI(confFile: locked), lockedWarns = Sunshine.webUILimitUnknown(confFile: locked)
    try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
    check(lockedResult == .couldNotLimit && (try? Data(contentsOf: locked)) == lockedBytes && lockedWarns, "unreadable: byte-identical, and the tab warns")
    check(!Sunshine.webUILimitUnknown(confFile: confDir.appendingPathComponent("none.conf")), "no file: nothing to warn about")

    let folder = URL(fileURLWithPath: "/Users/me/.config/sunshine")
    check(Sunshine.certificateFile(conf: nil, folder: folder).path == "/Users/me/.config/sunshine/credentials/cacert.pem", "default certificate")
    check(Sunshine.certificateFile(conf: "cert = my/cert.pem", folder: folder).path == "/Users/me/.config/sunshine/my/cert.pem", "relative cert setting")
    check(Sunshine.certificateFile(conf: "cert = /etc/c.pem", folder: folder).path == "/etc/c.pem", "absolute cert setting")
    check(Sunshine.certificateFile(conf: "cert =", folder: folder).lastPathComponent == "cacert.pem", "an empty cert setting keeps Sunshine's default")
    let der = Data((0..<200).map { UInt8($0) })
    let pem = "-----BEGIN CERTIFICATE-----\n" + der.base64EncodedString(options: .lineLength64Characters) + "\n-----END CERTIFICATE-----\n"
    check(Sunshine.der(fromPEM: pem) == der && Sunshine.der(fromPEM: "nothing") == nil, "PEM to DER")

    let id = UUID()
    check(LaunchLink.gameID(LaunchLink.url(id)) == id, "launch link round trip")
    for bad in ["ferry://launch/\(id.uuidString)/x", "ferry://launch/x/\(id.uuidString)", "ferry://other/\(id.uuidString)",
                "http://launch/\(id.uuidString)", "ferry://launch/\(id.uuidString)?run=/bin/sh", "ferry://launch/not-an-id",
                "ferry://launch/", "ferry://launch/\(id.uuidString)#x"] {
        check(LaunchLink.gameID(URL(string: bad)!) == nil, "launch link refused: \(bad)")
    }
    check(LaunchLink.gameID(URL(string: "ferry://launch/\(id.uuidString.lowercased())")!) == id, "launch link: lower-case id")

    let a = UUID(), b = UUID()
    func parse(_ data: Data?) -> [String: Any] { data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:] }
    func apps(_ data: Data?) -> [[String: Any]] { parse(data)["apps"] as? [[String: Any]] ?? [] }
    let fresh = Sunshine.apps(merging: nil, games: [(a, "First Game"), (b, "Cost $(HOME) 100$")])
    let freshApps = apps(fresh)
    check(parse(fresh)["env"] is [String: Any], "a new file has env, which Sunshine needs to read it")
    check(freshApps.map { $0["name"] as? String } == ["Desktop", "First Game", "Cost $$(HOME) 100$$"],
          "a new file: Desktop, then each game; $ is doubled so Sunshine doesn't expand it")
    check(freshApps[1]["detached"] as? [String] == ["/usr/bin/open ferry://launch/\(a.uuidString)"] && freshApps[1]["cmd"] == nil,
          "a game's app opens its launch link, detached")
    check(freshApps.allSatisfy { app in ((app["detached"] as? [String]) ?? []).allSatisfy { $0.hasPrefix(Sunshine.launchCommand) } },
          "every command Ferry writes is its launch link")

    let theirs = """
    {"env": {"PATH": "$(PATH):/opt/bin"}, "apps": [
      {"name": "Desktop", "image-path": "desktop.png"},
      {"name": "Old Game", "detached": ["/usr/bin/open ferry://launch/\(b.uuidString)"]},
      {"name": "My Script", "cmd": "/Users/me/run.sh"}
    ], "extra": 1}
    """
    let synced = Sunshine.apps(merging: Data(theirs.utf8), games: [(a, "First Game")])
    check(apps(synced).map { $0["name"] as? String } == ["Desktop", "My Script", "First Game"], "their apps kept in order; a removed game's app goes")
    check((parse(synced)["env"] as? [String: String])?["PATH"] == "$(PATH):/opt/bin" && parse(synced)["extra"] as? Int == 1,
          "their env and other keys are kept")
    check(Sunshine.apps(merging: synced, games: [(a, "First Game")]) == nil, "nothing to change: the file is left alone")
    check(apps(Sunshine.apps(merging: synced, games: [(a, "Renamed")])).last?["name"] as? String == "Renamed", "a renamed game follows")
    check(Sunshine.apps(merging: Data("{not json".utf8), games: [(a, "First Game")]) == nil, "a file Sunshine couldn't read either is left alone")
    check(Sunshine.apps(merging: Data(#"{"apps": "x"}"#.utf8), games: [(a, "First Game")]) == nil, "an odd file is left alone")
    let removed = Sunshine.apps(merging: synced, games: [])
    check(apps(removed).map { $0["name"] as? String } == ["Desktop", "My Script"], "without Sunshine, only Ferry's apps come out")
    check(Sunshine.apps(merging: removed, games: []) == nil, "no Ferry apps and no games: left alone")
    check(Sunshine.ferryGames(in: synced) == [a], "the games Ferry listed")

    let start = Date(timeIntervalSince1970: 1000)
    check(Sunshine.restartNeeded(listChanged: start.addingTimeInterval(5), sunshineStarted: start), "list changed after Sunshine started")
    check(!Sunshine.restartNeeded(listChanged: start.addingTimeInterval(-5), sunshineStarted: start), "list older than Sunshine")
    check(!Sunshine.restartNeeded(listChanged: start, sunshineStarted: nil), "Sunshine not running")

    let waiting = #"{"pairings":[{"id":"0123456789abcdef0123456789abcdef","name":"Living room TV","address":"192.168.1.20"}]}"#
    let found = Sunshine.pairings(from: Data(waiting.utf8))
    check(found == [Sunshine.Pairing(id: "0123456789abcdef0123456789abcdef", name: "Living room TV", address: "192.168.1.20")], "waiting devices read")
    check(Sunshine.pairings(from: Data(#"{"pairings":[]}"#.utf8)) == [], "no device waiting")
    check(Sunshine.pairings(from: Data("<html>".utf8)) == nil, "not Sunshine's answer")
    check(Sunshine.isValidPIN("0042") && !Sunshine.isValidPIN("42") && !Sunshine.isValidPIN("12345") && !Sunshine.isValidPIN("12a4")
          && !Sunshine.isValidPIN("١٢٣٤"), "a PIN is 4 digits 0-9")
    let body = parse(Sunshine.pinBody(pairing: found![0], pin: "1234"))
    check(body["pairing_id"] as? String == "0123456789abcdef0123456789abcdef" && body["pin"] as? String == "1234"
          && body["name"] as? String == "Living room TV", "the PIN request Sunshine's API documents")
    let unnamed = Sunshine.Pairing(id: "0123456789abcdef0123456789abcdef", name: "", address: "")
    check(parse(Sunshine.pinBody(pairing: unnamed, pin: "1234"))["name"] as? String == "Moonlight", "a device with no name is called Moonlight")
    check(Sunshine.paired(Data(#"{"status":true}"#.utf8)) && !Sunshine.paired(Data(#"{"status":false}"#.utf8)) && !Sunshine.paired(Data()),
          "Sunshine's answer to the PIN")
    check(Sunshine.authorization(user: "me", password: "pa:ss") == "Basic " + Data("me:pa:ss".utf8).base64EncodedString(), "basic sign-in")

    let stateData = FileManager.default.contents(atPath: (ProcessInfo.processInfo.environment["FERRY_REPO"] ?? ".") + "/Tests/Fixtures/sunshine_state.json")
    let devices = Sunshine.pairedDevices(state: stateData)
    check(devices.map(\.uuid) == ["TV-ONLY", "PHONE-1", "PHONE-2", "NO-CERT", "PHONE-3", "PHONE-4", "TAB-1", "TAB-2"], "paired devices in Sunshine's order")
    check(devices.map(\.enabled) == [true, true, false, true, true, false, true, true],
          "enabled: Sunshine stores it as a string; a bool is read too, and a missing one is Sunshine's default (true)")
    check(devices.first { $0.uuid == "NO-CERT" }?.cert == "", "a record without a cert is kept, with no cert")
    let groups = Sunshine.duplicateGroups(devices)
    check(groups.map { $0.map(\.uuid) } == [["PHONE-1", "PHONE-2", "PHONE-3", "PHONE-4"], ["TAB-1", "TAB-2"]],
          "duplicates: records sharing a certificate (line endings and spacing aside); a record without a cert is never one")
    check(Sunshine.keptPairing(groups[0]).uuid == "PHONE-3" && Sunshine.keptPairing(groups[1]).uuid == "TAB-2",
          "kept: the newest enabled record of each certificate")
    check(Sunshine.keptPairing([devices[2], devices[5]]).uuid == "PHONE-4", "kept: the newest when none is enabled")
    check(Sunshine.extraPairings(devices).map(\.uuid) == ["PHONE-1", "PHONE-2", "PHONE-4", "TAB-1"],
          "Remove Extra Pairings unpairs only the extra duplicates; TV-ONLY and NO-CERT are never touched")
    check(Sunshine.deviceNames(devices) == ["Living room TV", "iPhone", "no cert here", "Moonlight"], "each device named once; no name is Moonlight")
    check(Sunshine.duplicateFindings(devices) == ["iPhone is paired more than once, so Sunshine refuses it.",
                                                  "Moonlight is paired more than once, so Sunshine refuses it."], "the finding names each device")
    check(Sunshine.pairedDevices(state: nil).isEmpty && Sunshine.extraPairings([]).isEmpty && Sunshine.duplicateFindings([]).isEmpty,
          "no sunshine_state.json: nothing paired, nothing to remove")
    for odd in ["{not json", #"{"root": {"named_devices": "x"}}"#, #"{"root": []}"#, #"{"root": {"named_devices": [1, {"name": "no uuid", "cert": "c"}]}}"#] {
        check(Sunshine.pairedDevices(state: Data(odd.utf8)).isEmpty, "an odd sunshine_state.json is read as nothing paired: \(odd)")
    }
    let single = Sunshine.pairedDevices(state: Data(#"{"root": {"named_devices": [{"name": "roth", "cert": "c", "uuid": "U", "enabled": "true"}]}}"#.utf8))
    check(single.count == 1 && Sunshine.duplicateGroups(single).isEmpty && Sunshine.extraPairings(single).isEmpty, "one pairing: no duplicates")
    let shared = Sunshine.pairedDevices(state: Data(#"""
    {"root": {"named_devices": [
      {"name": "Pad", "cert": "X", "uuid": "K", "enabled": "true"},
      {"name": "Pad", "cert": "X", "uuid": "OTHER", "enabled": "true"},
      {"name": "Pad", "cert": "X", "uuid": "OK", "enabled": "true"},
      {"name": "TV", "cert": "Y", "uuid": "OTHER", "enabled": "true"},
      {"name": "Pad", "cert": "X", "uuid": "K", "enabled": "true"}]}}
    """#.utf8))
    check(Sunshine.extraPairings(shared).map(\.uuid) == ["OK"], "shared uuid: only the extra with a uuid of its own is unpaired")
    check(Sunshine.sharedUUIDExtras(shared).map(\.uuid) == ["K", "OTHER"], "shared uuid: the kept record's and another device's uuid are skipped and named")
    check(Sunshine.sharedUUIDExtras(devices).isEmpty, "the ordinary fixture has no shared uuid")

    let mine = "/Users/me/Library/Application Support/Ferry/Runtimes/sunshine/Sunshine.app/Contents/MacOS/Sunshine"
    let procs: [(pid: Int32, path: String)] = [(80490, mine), (81265, mine), (500, "/Applications/Sunshine.app/Contents/MacOS/Sunshine"),
                                               (501, mine + "2"), (502, "/usr/local/bin/Sunshine"), (0, mine), (-1, mine), (503, "")]
    check(Sunshine.ferryProcesses(executable: mine, among: procs) == [80490, 81265],
          "quit: the parent and the child left by Sunshine's own Restart; never another copy, a similar path, or pid 0")
    check(Sunshine.ferryProcesses(executable: "", among: procs).isEmpty, "quit: no executable known, nothing chosen")

    check(parse(Sunshine.unpairBody(uuid: "PHONE-1")) as NSDictionary == ["uuid": "PHONE-1"] as NSDictionary, "POST /api/clients/unpair's body")
    let list = #"{"named_certs": [{"name": "iPhone", "uuid": "PHONE-1", "enabled": true}, {"name": "x"}], "status": true}"#
    check(Sunshine.clientUUIDs(from: Data(list.utf8)) == ["PHONE-1"] && Sunshine.clientUUIDs(from: Data("<html>".utf8)) == nil,
          "GET /api/clients/list: the uuids Sunshine has")

    let ask = "[2026-12-08 19:08:31.308]: Info: Open the Web UI to set your new username and password and getting started"
    let started = "[2026-12-08 19:08:29.930]: Info: Sunshine version: 2026.914.233613 commit: 63d35f7"
    check(Sunshine.accountMade(log: started + "\n" + ask + "\n", state: nil) == false, "the log asks for them: not made")
    check(Sunshine.accountMade(log: started + "\n" + ask + "\n" + started + "\nInfo: ok\n", state: nil) == true, "only the last start counts")
    check(Sunshine.accountMade(log: started + "\nInfo: ok\n", state: nil) == true, "the log doesn't ask: made")
    check(Sunshine.accountMade(log: started + "\n" + ask + "\n", state: stateData) == true, "made on Sunshine's page since it started: its state file has the username")
    check(Sunshine.accountMade(log: "", state: Data(#"{"root": {}}"#.utf8)) == nil, "no log yet and no username: can't tell")

    check(Sunshine.quitStep(running: false, elapsed: 0, sentSIGTERM: false) == .gone, "quit: gone")
    check(Sunshine.quitStep(running: true, elapsed: 1, sentSIGTERM: false) == .wait, "quit: waiting for it to quit")
    check(Sunshine.quitStep(running: true, elapsed: 3, sentSIGTERM: false) == .sigterm, "quit: still running after 3 s, SIGTERM")
    check(Sunshine.quitStep(running: true, elapsed: 5, sentSIGTERM: true) == .wait, "quit: SIGTERM sent once")
    check(Sunshine.quitStep(running: true, elapsed: 10, sentSIGTERM: true) == .gaveUp, "quit: still running after 10 s, says so")
    check(Sunshine.quitStep(running: false, elapsed: 12, sentSIGTERM: true) == .gone, "quit: gone wins")

    check(Sunshine.pairNeeds(installed: false, running: false) != nil && Sunshine.pairNeeds(installed: true, running: false) != nil
          && Sunshine.pairNeeds(installed: true, running: true) == nil, "Pair a Device needs Sunshine installed and open")

    let log = """
    [2026-12-08 10:00:00.000]: Error: No screen capture permission!
    [2026-12-08 10:00:00.000]: Error: Please activate it in 'System Preferences' -> 'Privacy' -> 'Screen Recording'
    [2026-12-08 10:00:01.000]: Error: Microphone access was denied. Enable Sunshine in System Settings -> Privacy & Security -> Microphone.
    [2026-12-08 10:00:02.000]: Error: Failed to setup system audio tap.
    """
    let findings = LogDoctor.sunshine(log)
    check(findings.map(\.id) == ["sunshine-screenRecording", "sunshine-systemAudio", "sunshine-microphone"], "Sunshine's log: refused permissions")
    check(findings.allSatisfy { !$0.evidence.isEmpty && !$0.detail.isEmpty }, "each finding shows its line and what to do")
    check(Sunshine.Permission.refused(in: findings) == [.screenRecording, .systemAudio, .microphone], "findings name the permissions")
    check(LogDoctor.sunshine("[x]: Info: Using macOS system audio tap for capture.\n").isEmpty, "nothing refused")
    for p in Sunshine.Permission.allCases {
        check(p.settingsURL.absoluteString.hasPrefix("x-apple.systempreferences:com.apple.preference.security?Privacy_"), "\(p) opens a Privacy pane")
        check(!p.title.isEmpty && !p.why.isEmpty, "\(p) says what it's for")
    }
    check(Sunshine.Permission.screenRecording.settingsURL.absoluteString.hasSuffix("Privacy_ScreenCapture")
          && Sunshine.Permission.accessibility.settingsURL.absoluteString.hasSuffix("Privacy_Accessibility")
          && Sunshine.Permission.localNetwork.settingsURL.absoluteString.hasSuffix("Privacy_LocalNetwork")
          && Sunshine.Permission.microphone.settingsURL.absoluteString.hasSuffix("Privacy_Microphone"), "the right panes")

    var s = SettingContext.test(engine: .mach9, graphics: .dx9)
    s.arch = .x86
    var c = FixContext(setting: s, fallbackOrder: [.mach9], lowPowerMode: false, rovSeen: false, learnedTessellation: nil,
                       usesUpstreamDXMT: false, componentInstalled: [])
    let notInstalled = TroubleshootFixes.steps(for: .streaming, c)
    check(notInstalled.first?.action == .install(component: "sunshine", then: []), "streaming: install Sunshine first")
    check(notInstalled.first?.needs == Component.sunshine.needs, "streaming: the install step is greyed with what it needs where Sunshine can't run")
    c.componentInstalled = ["sunshine"]
    let steps = TroubleshootFixes.steps(for: .streaming, c)
    check(!steps.contains { if case .install = $0.action { return true } else { return false } }, "streaming: installed, no install step")
    for p in [Sunshine.Permission.localNetwork, .screenRecording, .accessibility] {
        check(steps.contains { $0.action == .open(.macPrivacy(p.rawValue)) }, "streaming: opens \(p)")
    }
    check(steps.contains { $0.action == .open(.streamingSettings) }, "streaming: opens Settings ▸ Streaming")
    check(steps.contains { $0.action == .note && $0.detail.contains("controller") }, "streaming: says what happens to controllers")
    check(Symptom.streaming.guide.contains("Moonlight") && Symptom.streaming.guide.contains("Local Network"), "streaming: the assistant's guide")
    check(steps.contains { $0.id == "duplicates" && $0.action == .open(.streamingSettings) && $0.detail.contains("Remove Extra Pairings") },
          "streaming: a device paired more than once, fixed in Settings ▸ Streaming")
    check(steps.contains { $0.action == .note && $0.detail.contains("Personal Hotspot") }, "streaming: school, work and public Wi-Fi")
    check(steps.contains { $0.action == .note && $0.detail.contains("Restart Sunshine in Settings ▸ Streaming") }, "streaming: restart with Ferry's button")
    let everything = steps.map(\.detail).joined() + Symptom.streaming.guide + LogDoctor.sunshine("No screen capture permission!").map(\.detail).joined()
    check(!everything.contains("menu bar ▸ Restart") && !everything.contains("menu-bar icon ▸ Restart"), "no text says Sunshine's own menu ▸ Restart")
    check(Symptom.streaming.guide.contains("paired more than once") && Symptom.streaming.guide.contains("Personal Hotspot"), "streaming: the guide has both")

    streamingPageTests(log: log, findings: findings)

    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let doc = try? String(contentsOfFile: repo + "/Knowledge/how-it-works/play-on-another-screen.md", encoding: .utf8)
    check(doc?.contains("title: Play on another screen") == true && (doc?.count ?? 9999) < 4000, "Play on another screen: exists, under 4,000 characters")
    for word in ["Moonlight", "Sunshine", "PIN", "Screen Recording", "Accessibility", "Local Network", "Restart", "controller",
                 "Restart Sunshine", "Control-click", "Remove Extra Pairings", "Personal Hotspot"] {
        check(doc?.contains(word) == true, "the doc covers \(word)")
    }
    let manifest = (try? String(contentsOfFile: repo + "/Knowledge/manifest.json", encoding: .utf8)) ?? ""
    check(manifest.contains("\"how-it-works/play-on-another-screen.md\"") && manifest.contains("\"version\": 18"), "doc listed, manifest version not bumped")
}

private func streamingPageTests(log: String, findings: [LogFinding]) {
    let folder = tempDir()
    check(Sunshine.snapshot(folder: folder) == Sunshine.Snapshot(), "snapshot: nothing without Sunshine's files")
    func write(_ text: String, _ name: String) { try! Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
    write(log, "sunshine.log")
    write(#"{"username": "me", "root": {"named_devices": [{"uuid": "A", "name": "Phone", "cert": "x"}]}}"#, "sunshine_state.json")
    write(#"{"env": {}, "apps": [{"name": "Desktop"}, {"name": "G", "detached": ["/usr/bin/open ferry://launch/\#(UUID().uuidString)"]}]}"#, "apps.json")
    try! Data([0xff, 0xfe, 0xff]).write(to: folder.appendingPathComponent("sunshine.conf"))
    let snapshot = Sunshine.snapshot(folder: folder)
    check(snapshot.findings == findings && snapshot.logRead && snapshot.accountMade == true && snapshot.devices.map { $0.name } == ["Phone"]
          && snapshot.games == 1 && snapshot.listChanged != nil && snapshot.confUnreadable, "snapshot: everything the page shows")
    check(Sunshine.snapshot(folder: folder) == snapshot, "snapshot: the same while the files are")
    write("port = 50000\n", "sunshine.conf")
    check(Sunshine.snapshot(folder: folder) != snapshot, "snapshot: different once one changes")
    try? FileManager.default.removeItem(at: folder)

    check(Sunshine.videoPort(conf: nil) == 47998 && Sunshine.videoPort(conf: "port = 50000 # mine") == 50009 && Sunshine.videoPort(conf: "port =\n") == 47998,
          "streaming: the video port")
    let udp = socket(AF_INET, SOCK_DGRAM, 0), tcp = socket(AF_INET, SOCK_STREAM, 0)
    func bound(_ fd: Int32) -> UInt16 {
        var a = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafeMutablePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = bind(fd, $0, size); _ = getsockname(fd, $0, &size) }
            return UInt16(bigEndian: $0.pointee.sin_port)
        }
    }
    let port = bound(udp), tcpPort = bound(tcp), me = getpid(), portConf = "port = \(port - 9)"
    check(port > 1024 && Sunshine.udpPorts(of: me).contains(port) && Sunshine.isStreaming(pids: [me], conf: portConf), "streaming: seen by its open port")
    check(!Sunshine.udpPorts(of: me).contains(tcpPort), "streaming: not a TCP port")
    check(!Sunshine.isStreaming(pids: [], conf: portConf), "streaming: not without Sunshine open")
    close(udp); close(tcp)
    check(!Sunshine.isStreaming(pids: [me], conf: portConf), "streaming: over once the port is closed")

    let page = repoText("Sources/StreamingView.swift")
    let settings = page.components(separatedBy: "/// Remove Extra Pairings, with the sign-in").first ?? ""
    check(page.contains("queue.async {\n            let read = Sunshine.snapshot()\n            DispatchQueue.main.async { if self.snapshot != read { self.snapshot = read } }")
          && page.components(separatedBy: "Sunshine.snapshot()").count == 2 && !settings.contains("contentsOf:"), "streaming page: files read off the main thread")
    check(page.contains(".background(WindowVisibility { windowVisible = $0 })\n        .task(id: windowVisible) {\n            while windowVisible && !Task.isCancelled {"),
          "streaming page: read only while it can be seen")
    check(page.contains("let streaming = await model.sunshineIsStreaming()\n            checking = false\n            if streaming { endingStream = reopen } else { quit(reopen: reopen) }")
          && page.components(separatedBy: "model.quitSunshine(").count == 2 && page.components(separatedBy: " quit(reopen: reopen)").count == 3,
          "streaming page: asks before ending a stream")
    check(page.contains("private var busy: Bool { checking || quitting != nil }") && page.contains("guard !busy else { return }\n        checking = true")
          && page.components(separatedBy: ".disabled(busy)").count == 4 && page.contains(".disabled(!isRunning || busy)"),
          "streaming page: one click on Quit or Restart at a time")
}
