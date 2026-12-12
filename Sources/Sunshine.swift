import AppKit

enum Sunshine {
    static let repo = "LizardByte/Sunshine"
    static let bundleID = "dev.lizardbyte.app.Sunshine"
    static let teamID = "F8XQ7XCN2R"
    static let signingRequirement = "=identifier \"\(bundleID)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\""
    static let minimumMacOS = OperatingSystemVersion(majorVersion: 14, minorVersion: 2, patchVersion: 0)
    static var availableHere: Bool { unavailableReason(macOS: ProcessInfo.processInfo.operatingSystemVersion) == nil }
    static var unavailableReason: String? { unavailableReason(macOS: ProcessInfo.processInfo.operatingSystemVersion) }
    static func unavailableReason(macOS v: OperatingSystemVersion) -> String? {
        let m = minimumMacOS
        let atLeast = (v.majorVersion, v.minorVersion, v.patchVersion) >= (m.majorVersion, m.minorVersion, m.patchVersion)
        return atLeast ? nil : String(localized: "Needs macOS 14.2 or later.")
    }
    static let webUI = URL(string: "https://localhost:47990")!
    static var configFolder: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/sunshine", isDirectory: true) }
    static var appsFile: URL { configFolder.appendingPathComponent("apps.json") }
    static var logFile: URL { configFolder.appendingPathComponent("sunshine.log") }
    static var confFile: URL { configFolder.appendingPathComponent("sunshine.conf") }

    static func running() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
    }

    struct Snapshot: Equatable {
        var findings: [LogFinding] = []
        var logRead = false
        var accountMade: Bool?
        var devices: [PairedDevice] = []
        var confUnreadable = false
        var games = 0
        var listChanged: Date?
    }

    static func snapshot(folder: URL = configFolder) -> Snapshot {
        let log = LogDoctor.read(folder.appendingPathComponent(logFile.lastPathComponent))
        let state = try? Data(contentsOf: folder.appendingPathComponent(stateFile.lastPathComponent))
        let apps = folder.appendingPathComponent(appsFile.lastPathComponent)
        return Snapshot(findings: LogDoctor.sunshine(log), logRead: !log.isEmpty, accountMade: accountMade(log: log, state: state),
                        devices: pairedDevices(state: state),
                        confUnreadable: webUILimitUnknown(confFile: folder.appendingPathComponent(confFile.lastPathComponent)),
                        games: ferryGames(in: try? Data(contentsOf: apps)).count,
                        listChanged: (try? apps.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate)
    }

    static func videoPort(conf: String?) -> UInt16 {
        let base = confValue("port", in: conf).flatMap { UInt16($0) } ?? 47989
        return base &+ 9
    }

    static func isStreaming(pids: [Int32], conf: String?) -> Bool {
        let port = videoPort(conf: conf)
        return pids.contains { udpPorts(of: $0).contains(port) }
    }

    static func udpPorts(of pid: Int32) -> Set<UInt16> {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / MemoryLayout<proc_fdinfo>.stride + 16)
        let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(files.count * MemoryLayout<proc_fdinfo>.stride))
        var ports: Set<UInt16> = []
        for file in files.prefix(max(0, Int(got)) / MemoryLayout<proc_fdinfo>.stride) where file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let length = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &info, length) == length,
                  info.psi.soi_kind == Int32(SOCKINFO_IN), info.psi.soi_protocol == IPPROTO_UDP else { continue }
            ports.insert(UInt16(truncatingIfNeeded: info.psi.soi_proto.pri_in.insi_lport).byteSwapped)
        }
        return ports
    }

    static let launchCommand = "/usr/bin/open ferry://launch/"

    private static func isFerrys(_ app: [String: Any]) -> Bool {
        (app["detached"] as? [String] ?? []).contains { $0.hasPrefix(launchCommand) }
    }

    private static func escaped(_ name: String) -> String { name.replacingOccurrences(of: "$", with: "$$") }

    private static func app(_ id: UUID, _ name: String) -> [String: Any] {
        ["name": escaped(name), "detached": [launchCommand + id.uuidString]]
    }

    static func apps(merging existing: Data?, games: [(id: UUID, name: String)]) -> Data? {
        var root: [String: Any]
        if let existing {
            guard let parsed = (try? JSONSerialization.jsonObject(with: existing)) as? [String: Any],
                  parsed["apps"] is [[String: Any]] else { return nil }
            root = parsed
        } else {
            root = ["env": [String: Any](), "apps": [["name": "Desktop", "image-path": "desktop.png"]]]
        }
        let current = root["apps"] as? [[String: Any]] ?? []
        let wanted = games.map { app($0.id, $0.name) }
        let ferrys = current.filter(isFerrys)
        if existing != nil, NSArray(array: ferrys).isEqual(to: wanted) { return nil }
        root["apps"] = current.filter { !isFerrys($0) } + wanted
        if root["env"] == nil { root["env"] = [String: Any]() }
        return try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    static func ferryGames(in data: Data?) -> [UUID] {
        guard let data, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["apps"] as? [[String: Any]] else { return [] }
        return list.flatMap { ($0["detached"] as? [String] ?? []).filter { $0.hasPrefix(launchCommand) } }
            .compactMap { UUID(uuidString: String($0.dropFirst(launchCommand.count))) }
    }

    static func restartNeeded(listChanged: Date?, sunshineStarted: Date?) -> Bool {
        guard let listChanged, let sunshineStarted else { return false }
        return listChanged > sunshineStarted
    }

    struct Pairing: Equatable, Identifiable {
        let id: String
        let name: String
        let address: String
    }

    static func pairings(from data: Data) -> [Pairing]? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["pairings"] as? [[String: Any]] else { return nil }
        return list.compactMap { p in
            guard let id = p["id"] as? String else { return nil }
            return Pairing(id: id, name: p["name"] as? String ?? "", address: p["address"] as? String ?? "")
        }
    }

    static func isValidPIN(_ pin: String) -> Bool { pin.count == 4 && pin.allSatisfy { ("0"..."9").contains($0) } }

    static func pinBody(pairing: Pairing, pin: String) -> Data {
        let name = pairing.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Moonlight" : String(pairing.name.prefix(128))
        return (try? JSONSerialization.data(withJSONObject: ["pairing_id": pairing.id, "pin": pin, "name": name])) ?? Data()
    }

    static func paired(_ data: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["status"] as? Bool == true
    }

    static func authorization(user: String, password: String) -> String {
        "Basic " + Data("\(user):\(password)".utf8).base64EncodedString()
    }

    static func installNeeds(available: Bool, setupComplete: Bool, setupRunning: Bool, busy: Bool) -> String? {
        if !available { return String(localized: "Needs macOS 14.2 or later.") }
        if setupRunning { return String(localized: "Waiting for Ferry's setup to finish.") }
        if !setupComplete { return String(localized: "Needs Ferry set up first: click Install in the main window.") }
        if busy { return String(localized: "Waiting for the install or update in progress to finish.") }
        return nil
    }

    static func pairNeeds(installed: Bool, running: Bool) -> String? {
        if !installed { return String(localized: "Needs Sunshine: install it above.") }
        if !running { return String(localized: "Needs Sunshine open: click Open Sunshine.") }
        return nil
    }

    static var stateFile: URL { configFolder.appendingPathComponent("sunshine_state.json") }

    struct PairedDevice: Equatable {
        let uuid: String
        let name: String
        let cert: String
        let enabled: Bool
    }

    static func pairedDevices(state data: Data?) -> [PairedDevice] {
        guard let data, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = (root["root"] as? [String: Any])?["named_devices"] as? [Any] else { return [] }
        return list.compactMap { item in
            guard let d = item as? [String: Any], let uuid = d["uuid"] as? String, !uuid.isEmpty else { return nil }
            let enabled: Bool
            switch d["enabled"] {
            case let b as Bool: enabled = b
            case let t as String: enabled = t.lowercased() != "false"
            default: enabled = true
            }
            let cert = (d["cert"] as? String ?? "").filter { !$0.isWhitespace }
            return PairedDevice(uuid: uuid, name: d["name"] as? String ?? "", cert: cert, enabled: enabled)
        }
    }

    static func duplicateGroups(_ devices: [PairedDevice]) -> [[PairedDevice]] {
        var order: [String] = []
        var byCert: [String: [PairedDevice]] = [:]
        for d in devices where !d.cert.isEmpty {
            if byCert[d.cert] == nil { order.append(d.cert) }
            byCert[d.cert, default: []].append(d)
        }
        return order.compactMap { byCert[$0]!.count > 1 ? byCert[$0] : nil }
    }

    static func keptPairing(_ group: [PairedDevice]) -> PairedDevice {
        group.last(where: \.enabled) ?? group[group.count - 1]
    }

    static func extraPairings(_ devices: [PairedDevice]) -> [PairedDevice] {
        let shared = sharedUUIDs(devices)
        return allExtras(devices).filter { !shared.contains($0.uuid) }
    }

    static func sharedUUIDExtras(_ devices: [PairedDevice]) -> [PairedDevice] {
        let shared = sharedUUIDs(devices)
        return allExtras(devices).filter { shared.contains($0.uuid) }
    }

    private static func allExtras(_ devices: [PairedDevice]) -> [PairedDevice] {
        duplicateGroups(devices).flatMap { group in
            let kept = group.lastIndex(where: \.enabled) ?? group.count - 1
            return group.indices.filter { $0 != kept }.map { group[$0] }
        }
    }

    private static func sharedUUIDs(_ devices: [PairedDevice]) -> Set<String> {
        Set(Dictionary(grouping: devices, by: \.uuid).filter { $0.value.count > 1 }.keys)
    }

    static func deviceNames(_ devices: [PairedDevice]) -> [String] {
        var seen = Set<String>()
        return devices.compactMap { d in
            if !d.cert.isEmpty && !seen.insert(d.cert).inserted { return nil }
            return shownName(d)
        }
    }

    private static func shownName(_ d: PairedDevice) -> String {
        d.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Moonlight" : d.name
    }

    static func duplicateFindings(_ devices: [PairedDevice]) -> [String] {
        duplicateGroups(devices).map { String(localized: "\(shownName(keptPairing($0))) is paired more than once, so Sunshine refuses it.") }
    }

    static func unpairBody(uuid: String) -> Data {
        (try? JSONSerialization.data(withJSONObject: ["uuid": uuid])) ?? Data()
    }

    static func clientUUIDs(from data: Data) -> Set<String>? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["named_certs"] as? [[String: Any]] else { return nil }
        return Set(list.compactMap { $0["uuid"] as? String })
    }

    static let noAccountLine = "Open the Web UI to set your new username and password"

    static func accountMade(log: String, state: Data?) -> Bool? {
        if let data = state, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let user = root["username"] as? String, !user.isEmpty { return true }
        let sinceStart = log.components(separatedBy: "Info: Sunshine version:").last ?? ""
        if sinceStart.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return !sinceStart.contains(noAccountLine)
    }

    enum QuitStep: Equatable { case wait, sigterm, gone, gaveUp }
    static let quitAskFor: TimeInterval = 3
    static let quitLimit: TimeInterval = 10

    static func ferryProcesses(executable: String, among processes: [(pid: Int32, path: String)]) -> [Int32] {
        guard !executable.isEmpty else { return [] }
        return processes.filter { $0.pid > 0 && $0.path == executable }.map(\.pid)
    }

    static func quitStep(running: Bool, elapsed: TimeInterval, sentSIGTERM: Bool) -> QuitStep {
        if !running { return .gone }
        if elapsed >= quitLimit { return .gaveUp }
        if elapsed >= quitAskFor && !sentSIGTERM { return .sigterm }
        return .wait
    }

    static func confValue(_ key: String, in text: String?) -> String? {
        for raw in (text ?? "").split(whereSeparator: \.isNewline) {
            let line = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            guard let eq = line.firstIndex(of: "=") else { continue }
            if line[..<eq].trimmingCharacters(in: .whitespaces) == key {
                return line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    static func restrictingWebUI(conf: String?) -> String? {
        guard confValue("origin_web_ui_allowed", in: conf) == nil else { return nil }
        var text = conf ?? ""
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        return text + "origin_web_ui_allowed = pc\n"
    }

    enum WebUILimit: Equatable {
        case limited
        case personsChoice
        case couldNotLimit
    }

    static func limitWebUI(confFile: URL) -> WebUILimit {
        let fm = FileManager.default
        var current: String? = nil
        if fm.fileExists(atPath: confFile.path) {
            guard let data = try? Data(contentsOf: confFile), let text = String(data: data, encoding: .utf8) else { return .couldNotLimit }
            current = text
        }
        guard let limited = restrictingWebUI(conf: current) else { return .personsChoice }
        try? fm.createDirectory(at: confFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? limited.write(to: confFile, atomically: true, encoding: .utf8)) != nil ? .limited : .couldNotLimit
    }

    static func webUILimitUnknown(confFile: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: confFile.path) else { return false }
        guard let data = try? Data(contentsOf: confFile) else { return true }
        return String(data: data, encoding: .utf8) == nil
    }

    static func certificateFile(conf: String?, folder: URL) -> URL {
        let set = confValue("cert", in: conf) ?? ""
        let path = set.isEmpty ? "credentials/cacert.pem" : set
        return path.hasPrefix("/") ? URL(fileURLWithPath: path) : folder.appendingPathComponent(path)
    }

    static func der(fromPEM pem: String) -> Data? {
        guard let start = pem.range(of: "-----BEGIN CERTIFICATE-----"),
              let end = pem.range(of: "-----END CERTIFICATE-----", range: start.upperBound..<pem.endIndex) else { return nil }
        return Data(base64Encoded: String(pem[start.upperBound..<end.lowerBound]), options: .ignoreUnknownCharacters)
    }

    enum Permission: String, CaseIterable {
        case screenRecording, systemAudio, accessibility, localNetwork, microphone

        var title: String {
            switch self {
            case .screenRecording: return String(localized: "Screen Recording")
            case .systemAudio: return String(localized: "System audio recording")
            case .accessibility: return String(localized: "Accessibility")
            case .localNetwork: return String(localized: "Local Network")
            case .microphone: return String(localized: "Microphone")
            }
        }

        var why: String {
            switch self {
            case .screenRecording: return String(localized: "So Sunshine can send the picture. Without it, Moonlight shows a black screen or can't start.")
            case .systemAudio: return String(localized: "So Sunshine can send the Mac's sound (macOS 14 and later). It's in the same pane as Screen Recording.")
            case .accessibility: return String(localized: "So the other device's touch, keyboard and mouse reach the game. On newer macOS this pane may be called Device Control and Data Access.")
            case .localNetwork: return String(localized: "So Moonlight on your phone, tablet or TV can find this Mac and connect.")
            case .microphone: return String(localized: "Only when Sunshine's Audio Sink is set to a sound device (such as BlackHole) instead of left blank.")
            }
        }

        private var pane: String {
            switch self {
            case .screenRecording, .systemAudio: return "Privacy_ScreenCapture"
            case .accessibility: return "Privacy_Accessibility"
            case .localNetwork: return "Privacy_LocalNetwork"
            case .microphone: return "Privacy_Microphone"
            }
        }

        var settingsURL: URL { URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane)! }

        var logLines: [String]? {
            switch self {
            case .screenRecording: return ["No screen capture permission!"]
            case .systemAudio: return ["Failed to setup system audio tap."]
            case .microphone: return ["Microphone access was denied", "Microphone access is restricted by macOS"]
            case .accessibility, .localNetwork: return nil
            }
        }

        static func refused(in findings: [LogFinding]) -> [Permission] {
            findings.compactMap { $0.id.hasPrefix("sunshine-") ? Permission(rawValue: String($0.id.dropFirst("sunshine-".count))) : nil }
        }
    }
}

enum LaunchLink {
    static func url(_ id: UUID) -> URL { URL(string: "ferry://launch/\(id.uuidString)")! }

    static func gameID(_ url: URL) -> UUID? {
        guard url.scheme == "ferry", url.host == "launch", url.query == nil, url.fragment == nil,
              url.pathComponents.count == 2, url.pathComponents[0] == "/" else { return nil }
        return UUID(uuidString: url.pathComponents[1])
    }
}
