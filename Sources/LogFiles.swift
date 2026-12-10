import Foundation

struct LogFile: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let modified: Date
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var title: String { LogFiles.title(name) }
}

enum LogFiles {
    static let shownBytes = 2_000_000

    static func title(_ name: String) -> String {
        switch name {
        case "game": return String(localized: "Last start")
        case "setup": return String(localized: "Setup")
        case "mod-installer": return String(localized: "Mod installs")
        default:
            if name.hasPrefix("fill-") { return String(localized: "Ready-made environment (\(name.dropFirst(5)))") }
            if name.hasPrefix("install-") { return String(localized: "Library install: \(name.dropFirst(8))") }
            return name.replacingOccurrences(of: "-", with: " ").capitalized
        }
    }

    static func list(in folder: URL) -> [LogFile] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        let files = urls.filter { $0.pathExtension == "log" }.compactMap { u -> LogFile? in
            let v = try? u.resourceValues(forKeys: Set(keys))
            guard v?.isRegularFile == true else { return nil }
            return LogFile(url: u, size: Int64(v?.fileSize ?? 0), modified: v?.contentModificationDate ?? .distantPast)
        }
        return sorted(files)
    }

    static func sorted(_ files: [LogFile]) -> [LogFile] {
        let first = ["game", "setup"]
        return files.sorted { a, b in
            let ia = first.firstIndex(of: a.name) ?? first.count, ib = first.firstIndex(of: b.name) ?? first.count
            return ia != ib ? ia < ib : a.modified > b.modified
        }
    }

    static func tail(_ url: URL, limit: Int = shownBytes) -> (text: String, skipped: Int64) {
        guard let h = try? FileHandle(forReadingFrom: url) else { return ("", 0) }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        let start = size > UInt64(limit) ? size - UInt64(limit) : 0
        try? h.seek(toOffset: start)
        var text = String(decoding: h.readDataToEndOfFile(), as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if start > 0, let newline = text.firstIndex(of: "\n") { text = String(text[text.index(after: newline)...]) }
        return (text, Int64(start))
    }

    static func isProblem(_ line: Substring) -> Bool {
        let lower = line.lowercased()
        if lower.contains("fixme:") { return false }
        return ["err:", "error", "exception", "crash", "fail", "couldn't", "can't", "not found", "unhandled", "denied"]
            .contains(where: lower.contains) || DiskSpace.isFullDiskLine(lower)
    }

    static func filter(_ text: String, search: String, problemsOnly: Bool) -> String {
        let query = search.trimmingCharacters(in: .whitespaces)
        if query.isEmpty && !problemsOnly { return text }
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { (query.isEmpty || $0.range(of: query, options: .caseInsensitive) != nil) && (!problemsOnly || isProblem($0)) }
            .joined(separator: "\n")
    }
}
