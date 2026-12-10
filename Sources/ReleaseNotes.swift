import Foundation

enum ReleaseNotes {
    struct Item: Equatable {
        let title: String
        let change: String
        let url: URL?
    }

    enum FerryAnnouncement: Equatable { case nothing, storeOnly, announce }

    static func releaseNotesURL(repo: String, tag: String) -> URL? {
        let parts = repo.split(separator: "/", omittingEmptySubsequences: false)
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.unicodeScalars.allSatisfy(plain.contains) }) else { return nil }
        var piece = CharacterSet.urlPathAllowed
        piece.remove("/")
        let encoded = tag.addingPercentEncoding(withAllowedCharacters: piece) ?? tag
        return URL(string: "https://github.com/\(repo)/releases/tag/\(encoded)")
    }

    static func url(repo: String, tag: String) -> URL? {
        guard !tag.isEmpty else { return nil }
        return releaseNotesURL(repo: repo, tag: tag)
    }

    static func ferryURL(version: String) -> URL? {
        releaseNotesURL(repo: "rhyvo/Ferry", tag: "v\(version)")
    }

    static func items(kinds: [RuntimeKind], installed: [RuntimeKind: String], latest: [RuntimeKind: String]) -> [Item] {
        kinds.map { kind in
            Item(title: kind.title, change: "\(installed[kind] ?? "?") → \(latest[kind] ?? "?")",
                 url: latest[kind].flatMap { kind.notesURL(tag: $0) })
        }
    }

    static func ferryAnnouncement(seen: String?, running: String, setupDone: Bool) -> FerryAnnouncement {
        guard let seen else { return setupDone ? .announce : .storeOnly }
        return EngineReleases.isNewer(running, than: seen) ? .announce : .nothing
    }
}

extension RuntimeKind {
    func notesURL(tag: String) -> URL? { ReleaseNotes.url(repo: repo, tag: tag) }
}

struct NoticeLink {
    let title: String
    let url: URL
}
