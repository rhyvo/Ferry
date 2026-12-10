import Foundation

enum AntiCheatList {
    enum Status: String {
        case supported = "Supported", running = "Running", planned = "Planned", broken = "Broken", denied = "Denied"

        var works: Bool { self == .supported || self == .running }

        var meaning: String {
            switch self {
            case .supported: return String(localized: "its developer allows Linux players (as on Steam Deck)")
            case .running: return String(localized: "its anti-cheat works on Linux (as on Steam Deck), though its developer hasn't said it's supported")
            case .planned: return String(localized: "its developer plans to allow Linux players but hasn't yet")
            case .broken: return String(localized: "its anti-cheat doesn't work on Linux (as on Steam Deck)")
            case .denied: return String(localized: "its developer has chosen to block Linux players")
            }
        }
    }

    struct Entry: Equatable {
        let name: String
        let status: Status
        let anticheats: [String]
        let steamID: String?
        let updated: String?
        let key: String
    }

    static let harmless: Set<String> = ["VAC"]

    static let url = URL(string: "https://raw.githubusercontent.com/AreWeAntiCheatYet/AreWeAntiCheatYet/HEAD/games.json")!
    static let cacheFile = Paths.cache.appendingPathComponent("areweanticheatyet.json")
    static let maxAge: TimeInterval = 3 * 86_400

    static func parse(_ data: Data) -> [Entry] {
        guard let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return raw.compactMap { g in
            guard let name = g["name"] as? String, let status = (g["status"] as? String).flatMap(Status.init) else { return nil }
            let ids = g["storeIds"] as? [String: Any]
            let steam = (ids?["steam"] as? String) ?? (ids?["steam"] as? Int).map(String.init)
            return Entry(name: name, status: status, anticheats: g["anticheats"] as? [String] ?? [], steamID: steam,
                         updated: (g["dateChanged"] as? String).map { String($0.prefix(10)) }, key: key(name))
        }
    }

    static func key(_ name: String) -> String {
        String(name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }.map(Character.init))
    }

    static func match(_ entries: [Entry], steamID: String?, names: [String]) -> Entry? {
        if let id = steamID, let e = entries.first(where: { $0.steamID == id }) { return e }
        let wanted = Set(names.map(key).filter { $0.count >= 3 })
        return entries.first { wanted.contains($0.key) }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var memory: (modified: Date, entries: [Entry])?

    static func cached() -> [Entry] {
        let modified = (try? FileManager.default.attributesOfItem(atPath: cacheFile.path)[.modificationDate]) as? Date
        lock.lock(); defer { lock.unlock() }
        guard let modified else { return [] }
        if let m = memory, m.modified == modified { return m.entries }
        let entries = (try? Data(contentsOf: cacheFile)).map(parse) ?? []
        memory = (modified, entries)
        return entries
    }

    static var isStale: Bool {
        let modified = (try? FileManager.default.attributesOfItem(atPath: cacheFile.path)[.modificationDate]) as? Date
        return modified.map { Date().timeIntervalSince($0) > maxAge } ?? true
    }

    @discardableResult
    static func refreshIfStale() async -> Bool {
        guard isStale else { return true }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Ferry", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, parse(data).count > 100 else { return false }
        try? FileManager.default.createDirectory(at: Paths.cache, withIntermediateDirectories: true)
        return (try? data.write(to: cacheFile, options: .atomic)) != nil
    }
}
