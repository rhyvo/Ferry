import Foundation

enum BottleChoice {
    static let defaultsKey = "shareEnvironmentByEngine"

    struct Owner: Equatable {
        let id: UUID
        var kind: RuntimeKind
        var ready: Bool
        var members: Int = 1
        var created: Date = .distantPast
        var eligible: Bool = true
    }

    static func owner(for kind: RuntimeKind, among owners: [Owner]) -> UUID? {
        owners.filter { $0.kind == kind && $0.ready && $0.eligible }
            .min { ($1.members, $0.created, $0.id.uuidString) < ($0.members, $1.created, $1.id.uuidString) }?
            .id
    }

    static func canJoin(enabled: Bool, fileExtension: String, isInstaller: Bool, isXbox: Bool) -> Bool {
        enabled && fileExtension.lowercased() == "exe" && !isInstaller && !isXbox
    }

    static func heir(among sharers: [(id: UUID, grouped: Bool)]) -> UUID? {
        sharers.first { $0.grouped }?.id
    }

    static let perGameFolders: Set<String> = ["logs", "mod-backups", "assistant"]

    static func movesWithEnvironment(_ name: String) -> Bool {
        !name.hasPrefix(".") && !perGameFolders.contains(name)
    }

    static func moved(_ path: String, from old: String, to new: String) -> String {
        if path == old { return new }
        return path.hasPrefix(old + "/") ? new + path.dropFirst(old.count) : path
    }

    static func repointed(_ game: Game, from old: String, to new: String) -> Game {
        let enc = JSONEncoder()
        enc.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? enc.encode(game) else { return game }
        let text = String(decoding: data, as: UTF8.self)
        guard text.contains(old + "/") else { return game }
        let changed = text.replacingOccurrences(of: old + "/", with: new + "/")
        return (try? JSONDecoder().decode(Game.self, from: Data(changed.utf8))) ?? game
    }

    static func heirSettings(_ heir: GameSettings, keeping owner: GameSettings) -> GameSettings {
        var s = heir
        s.windowsVersion = owner.windowsVersion
        s.retina = owner.retina
        s.uiScale = owner.uiScale
        s.commandIsCtrl = owner.commandIsCtrl
        s.optionIsAlt = owner.optionIsAlt
        s.captureFullscreen = owner.captureFullscreen
        s.openGLBackingStore = owner.openGLBackingStore
        return s
    }

    static func savesInDocuments(ownExists: Bool) -> Bool { !ownExists }

    static func sections<T>(_ items: [T], kind: (T) -> RuntimeKind) -> [(kind: RuntimeKind, items: [T])] {
        let grouped = Dictionary(grouping: items, by: kind)
        return RuntimeKind.allCases.compactMap { k in grouped[k].map { (k, $0) } }
    }
}
