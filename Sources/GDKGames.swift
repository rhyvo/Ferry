import Foundation

struct GDKConfig {
    let titleId: String?
    let msaAppId: String?
    let executable: String?

    static func parse(_ text: String) -> GDKConfig {
        func first(_ pattern: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
            let v = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? nil : v
        }
        return GDKConfig(titleId: first("<TitleId>([^<]*)</TitleId>"),
                         msaAppId: first("<MSAAppId>([^<]*)</MSAAppId>"),
                         executable: first("<Executable\\b[^>]*?\\bName\\s*=\\s*\"([^\"]*)\""))
    }
}

enum GDKGame {
    static let framework = "Microsoft GDK"

    static let copySteps = String(localized: """
    1. On the Windows PC, start the game once until its main menu, then close it.
    2. Open C:\\XboxGames\\<game name>\\Content.
    3. Move the game's .exe to the Desktop, then copy it back into Content. This leaves a normal copy that can run on another computer.
    4. Right-click Content ▸ Compress to ZIP file.
    5. Bring the zip to your Mac and drop it on Ferry.
    """)

    static func engineChoices(x64Installed: Bool, rosetta: Bool) -> [EngineID] {
        if Platform.isIntel { return [.auto] }
        return x64Installed && rosetta ? [.auto, .d3dmetal, .mullion] : [.auto, .mullion]
    }

    static let intelMessage = String(localized: "Xbox PC games don't run on Intel Macs: they need Mullion or D3DMetal 4, which only run on Apple silicon.")

    static func storedEngine(_ stored: EngineID, x64Installed: Bool, rosetta: Bool) -> EngineID {
        engineChoices(x64Installed: x64Installed, rosetta: rosetta).contains(stored) ? stored : .auto
    }

    static func gdkFolder(in root: URL) -> URL? {
        if isGDKFolder(root) { return root }
        let children = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                                      options: .skipsHiddenFiles)) ?? []
        let found = children.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true && isGDKFolder($0) }
        return found.count == 1 ? found[0] : nil
    }

    static func unpackedName(folder: String, archive: String) -> String {
        folder.lowercased() == "content" && !archive.isEmpty ? archive : folder
    }

    static func engine(x64Installed: Bool, rosetta: Bool) -> EngineID {
        x64Installed && rosetta ? .d3dmetal : .mullion
    }

    private static func configFile(in dir: URL) -> URL? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.first { $0.lowercased() == "microsoftgame.config" }.map { dir.appendingPathComponent($0) }
    }

    static func isGDKFolder(_ dir: URL) -> Bool { configFile(in: dir) != nil }

    static func mainExe(in dir: URL) -> URL? {
        let fm = FileManager.default
        if let cf = configFile(in: dir), let text = try? String(contentsOf: cf, encoding: .utf8),
           let name = GDKConfig.parse(text).executable,
           !name.contains(".."), !name.hasPrefix("/"), !name.hasPrefix("\\") {
            let u = dir.appendingPathComponent(name)
            if fm.fileExists(atPath: u.path) { return u }
        }
        guard let en = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { return nil }
        var best: (URL, Int)?
        for case let u as URL in en where u.pathExtension.lowercased() == "exe" {
            let name = u.lastPathComponent.lowercased()
            if name.contains("helper") || u.pathComponents.contains(where: { $0.lowercased() == "installers" }) { continue }
            let size = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if best == nil || size > best!.1 { best = (u, size) }
        }
        return best?.0
    }

    enum SignInAction: Equatable { case placeSaved(String), keepPrefixFiles, startSignedOut }

    static func signInAction(saved: KeyRead, prefixHasFiles: Bool) -> SignInAction {
        if prefixHasFiles { return .keepPrefixFiles }
        if case .found(let s) = saved, XboxSignIn.decode(s) != nil { return .placeSaved(s) }
        return .startSignedOut
    }

    static func gameInputInstaller(in gameDir: URL) -> URL? {
        let dir = gameDir.appendingPathComponent("Installers", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.sorted().first { $0.lowercased().hasPrefix("gameinputredist") && $0.lowercased().hasSuffix(".msi") }
            .map { dir.appendingPathComponent($0) }
    }

    static func windowsPath(_ url: URL) -> String { "Z:" + url.path.replacingOccurrences(of: "/", with: "\\") }

    static func isProtected(_ exe: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: exe) else { return true }
        defer { try? h.close() }
        guard let d = try? h.read(upToCount: 4096), d.count >= 0x40, d[d.startIndex] == 0x4D, d[d.startIndex + 1] == 0x5A else { return true }
        let o = d.startIndex + 0x3C
        let off = Int(d[o]) | Int(d[o + 1]) << 8 | Int(d[o + 2]) << 16 | Int(d[o + 3]) << 24
        guard off >= 0, off + 4 <= d.count else { return true }
        return Array(d[(d.startIndex + off)..<(d.startIndex + off + 4)]) != [0x50, 0x45, 0, 0]
    }
}

struct XboxSignIn: Codable, Equatable {
    var account: String
    var proofkey: Data

    func encoded() -> String {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    static func fromFiles(account: String?, proofkey: Data?) -> XboxSignIn? {
        guard let account, let proofkey, !proofkey.isEmpty,
              (try? JSONSerialization.jsonObject(with: Data(account.utf8))) != nil else { return nil }
        return XboxSignIn(account: account, proofkey: proofkey)
    }

    static func decode(_ s: String) -> XboxSignIn? {
        guard let v = try? JSONDecoder().decode(XboxSignIn.self, from: Data(s.utf8)),
              !v.account.isEmpty, !v.proofkey.isEmpty else { return nil }
        return v
    }
}

struct XboxSignInFile {
    let url: URL
    static let standard = XboxSignInFile(url: Paths.root.appendingPathComponent("Xbox/sign-in.json"))

    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    func read() -> KeyRead {
        guard exists else { return .missing }
        guard let d = try? Data(contentsOf: url) else { return .unreadable }
        guard let s = String(data: d, encoding: .utf8), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .missing }
        return .found(s)
    }

    func write(_ value: String) throws {
        let fm = FileManager.default, dir = url.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        let fresh = dir.appendingPathComponent(url.lastPathComponent + ".new")
        try? fm.removeItem(at: fresh)
        guard fm.createFile(atPath: fresh.path, contents: Data(value.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw FerryError(String(localized: "Couldn't write \(fresh.path)"))
        }
        guard rename(fresh.path, url.path) == 0 else {
            try? fm.removeItem(at: fresh)
            throw FerryError(String(localized: "Couldn't replace \(url.path)"))
        }
    }

    @discardableResult func delete() -> Bool {
        try? FileManager.default.removeItem(at: url)
        return !exists
    }
}
