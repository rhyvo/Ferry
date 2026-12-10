import Foundation

extension AppModel {
    private static let pickerClasses = ["Microsoft.Windows.Storage.Pickers.FileOpenPicker", "Microsoft.Windows.Storage.Pickers.FileSavePicker"]
    private static let pickerServer = "C:\\\\windows\\\\system32\\\\gdkpickers.dll"
    nonisolated private static let signInService = "Ferry Xbox", signInAccount = "sign-in"
    private static let signInFiles = ["account.json", "proofkey.bin"]

    func prepareGDK(_ p: PreparedGame) async {
        guard p.game.framework == GDKGame.framework else { return }
        let log = logURL(p.game.id, "setup")
        let system32 = p.prefix.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        for name in ["xgameruntime", "gdkpickers"] {
            guard let dll = Bundle.main.url(forResource: name, withExtension: "dll"), fm.isDirectory(system32) else { continue }
            let target = system32.appendingPathComponent(name + ".dll")
            if fm.contentsEqual(atPath: dll.path, andPath: target.path) { continue }
            let fresh = system32.appendingPathComponent(name + ".dll.ferry-new")
            fm.removeIfPresent(fresh)
            do {
                try fm.copyItem(at: dll, to: fresh)
                if fm.exists(target) { _ = try fm.replaceItemAt(target, withItemAt: fresh) } else { try fm.moveItem(at: fresh, to: target) }
            } catch {
                fm.removeIfPresent(fresh)
                gdkNote("Ferry couldn't copy \(name).dll into the game's Windows environment, so the game may not start: \(error.localizedDescription)", log: log)
            }
        }

        let registry = (try? Data(contentsOf: p.prefix.appendingPathComponent("system.reg"))).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let missing = Self.pickerClasses.filter { name in
            guard let header = registry.range(of: "ActivatableClassId\\\\\(name)]") else { return true }
            let rest = registry[header.upperBound...]
            let key = rest.range(of: "\n[").map { rest[..<$0.lowerBound] } ?? rest
            return !key.contains("\"DllPath\"=\"\(Self.pickerServer)\"")
        }
        if !missing.isEmpty {
            let lines = missing.flatMap { name in [
                "[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\WindowsRuntime\\ActivatableClassId\\\(name)]",
                "\"DllPath\"=\"\(Self.pickerServer)\"",
                "\"ActivationType\"=dword:00000000",
                "\"Threading\"=dword:00000000",
                "",
            ] }
            await applyRegistry(lines, name: "ferry-gdkpickers", wine: p.wine, env: p.env, prefix: p.prefix, log: log)
        }

        let gameDir = URL(fileURLWithPath: p.game.exePath).deletingLastPathComponent()
        if !fm.exists(p.prefix.appendingPathComponent("drive_c/Program Files/Microsoft GameInput")),
           let msi = GDKGame.gameInputInstaller(in: gameDir) {
            status = String(localized: "Installing GameInput for \(p.game.name)…")
            let rc = await Shell.run(p.wine.path, ["msiexec", "/i", GDKGame.windowsPath(msi), "/qn"], env: p.env, log: log)
            if rc != 0 { gdkNote("GameInput didn't install (msiexec exit \(rc)); controllers may not work in the game.", log: log) }
            if let server = runtimes.wineserver(for: p.kind) { await Shell.run(server.path, ["-w"], env: p.env, log: log) }
        }

        await placeXboxSignIn(prefix: p.prefix, log: log)
    }

    private func xboxRuntimeFolder(_ prefix: URL) -> URL {
        let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        let names = ((try? fm.contentsOfDirectory(atPath: users.path)) ?? [])
            .filter { !["Default", "Public"].contains($0) && !$0.hasPrefix(".") && fm.isDirectory(users.appendingPathComponent($0)) }
        let user = names.contains(NSUserName()) ? NSUserName() : names.sorted().first ?? NSUserName()
        return users.appendingPathComponent("\(user)/AppData/Local/XboxRuntime", isDirectory: true)
    }

    private func signInFileURLs(_ prefix: URL) -> [URL] {
        let dir = xboxRuntimeFolder(prefix)
        return Self.signInFiles.map { dir.appendingPathComponent($0) }
    }

    private func lockSignIn(_ dir: URL) {
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        for name in Self.signInFiles where fm.exists(dir.appendingPathComponent(name)) {
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dir.appendingPathComponent(name).path)
        }
    }

    private func signInFromFiles(_ files: [URL]) -> XboxSignIn? {
        XboxSignIn.fromFiles(account: try? String(contentsOf: files[0], encoding: .utf8), proofkey: try? Data(contentsOf: files[1]))
    }

    private func placeXboxSignIn(prefix: URL, log: URL) async {
        let dir = xboxRuntimeFolder(prefix)
        let files = signInFileURLs(prefix)
        if !fm.exists(dir) {
            try? fm.createDirectory(at: dir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        lockSignIn(dir)
        let hasFiles = signInFromFiles(files) != nil
        let saved: KeyRead = hasFiles ? .missing : await Task.detached { Self.savedXboxSignIn() }.value
        if saved == .unreadable { gdkNote("Ferry couldn't read the saved Xbox sign-in, so the game starts signed out.", log: log) }
        switch GDKGame.signInAction(saved: saved, prefixHasFiles: hasFiles) {
        case .keepPrefixFiles:
            lockSignIn(dir)
        case .placeSaved(let blob):
            guard let s = XboxSignIn.decode(blob) else { return }
            for (url, data) in zip(files, [Data(s.account.utf8), s.proofkey]) {
                fm.removeIfPresent(url)
                fm.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600])
            }
        case .startSignedOut:
            break
        }
    }

    nonisolated private static func savedXboxSignIn() -> KeyRead {
        let file = XboxSignInFile.standard
        if file.exists { return file.read() }
        guard Keychain.hasKey(signInAccount, service: signInService) else { return .missing }
        let r = Keychain.read(signInAccount, service: signInService)
        if case .found(let s) = r, (try? file.write(s)) != nil { Keychain.delete(signInAccount, service: signInService) }
        return r
    }

    func storeGDKSignIn(_ g: Game, prefix: URL) async {
        guard g.framework == GDKGame.framework else { return }
        let files = signInFileURLs(prefix)
        lockSignIn(files[0].deletingLastPathComponent())
        guard files.contains(where: { fm.exists($0) }) else { return }
        if let signIn = signInFromFiles(files) {
            do { try XboxSignInFile.standard.write(signIn.encoded()) } catch {
                gdkNote("Ferry couldn't save the Xbox sign-in (\(error.localizedDescription)), so it stays in the game's Windows environment for next time.", log: logURL(g.id, "setup"))
                return
            }
        } else {
            gdkNote("The Xbox sign-in the game left was incomplete, so Ferry didn't save it.", log: logURL(g.id, "setup"))
        }
        let sharing = running.union(preparing).contains { other in
            other != g.id && game(other).map { bottleURL(environmentOwner(of: $0).id) } == prefix.deletingLastPathComponent()
        }
        if !sharing { files.forEach { fm.removeIfPresent($0) } }
    }

    private func xboxSignInFiles(_ g: Game) -> [URL] {
        let bottle = bottleURL(environmentOwner(of: g).id)
        let prefixes = ((try? fm.contentsOfDirectory(at: bottle, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("windows-") }
        return prefixes.flatMap { signInFileURLs($0) }.filter { fm.exists($0) }
    }

    func xboxSignedIn(_ id: UUID) -> Bool {
        guard let g = game(id), g.framework == GDKGame.framework else { return false }
        return XboxSignInFile.standard.exists || Keychain.hasKey(Self.signInAccount, service: Self.signInService)
            || !xboxSignInFiles(g).isEmpty
    }

    var gdkGameActive: Bool {
        games.contains { $0.framework == GDKGame.framework && (running.contains($0.id) || preparing.contains($0.id)) }
    }

    func signOutXbox(_ g: Game) async -> Bool {
        for other in games where other.framework == GDKGame.framework || other.id == g.id {
            xboxSignInFiles(other).forEach { fm.removeIfPresent($0) }
        }
        let fileGone = XboxSignInFile.standard.delete()
        let keychainGone = await Task.detached {
            if Keychain.hasKey(Self.signInAccount, service: Self.signInService) { Keychain.delete(Self.signInAccount, service: Self.signInService) }
            return !Keychain.hasKey(Self.signInAccount, service: Self.signInService)
        }.value
        return fileGone && keychainGone
    }

    private func gdkNote(_ text: String, log: URL) {
        guard let h = Shell.openLog(log, truncate: false) else { return }
        h.write(Data((text + "\n").utf8))
        try? h.close()
    }
}
