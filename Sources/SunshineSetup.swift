import AppKit

extension AppModel {
    func syncSunshineApps() {
        let installed = runtimes.info[.sunshine] != nil
        let file = Sunshine.appsFile
        let existing = try? Data(contentsOf: file)
        guard installed || existing != nil,
              let data = Sunshine.apps(merging: existing, games: installed ? games.map { ($0.id, $0.name) } : []) else { return }
        try? fm.createDirectory(at: Sunshine.configFolder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    func sunshineInstalled() {
        syncSunshineApps()
        if Sunshine.limitWebUI(confFile: Sunshine.confFile) == .couldNotLimit {
            NSLog("Ferry: left %@ as it is: couldn't read it as text or write it, so Sunshine's page isn't limited to this Mac", Sunshine.confFile.path)
        }
    }

    func quitSunshine(reopen: Bool) async -> String? {
        let first = ferrySunshinePIDs()
        if first.isEmpty {
            if Sunshine.running() != nil {
                return String(localized: "The Sunshine that's open isn't the one Ferry installed, so Ferry left it alone. Control-click its icon in the menu bar ▸ Quit, then try again.")
            }
            if reopen { openSunshine() }
            return nil
        }
        for app in NSWorkspace.shared.runningApplications where first.contains(app.processIdentifier) { _ = app.terminate() }
        var elapsed: TimeInterval = 0, sent = false
        while true {
            let left = ferrySunshinePIDs()
            switch Sunshine.quitStep(running: !left.isEmpty, elapsed: elapsed, sentSIGTERM: sent) {
            case .gone:
                if reopen { openSunshine() }
                return nil
            case .gaveUp:
                return String(localized: "Sunshine didn't quit within 10 seconds. Control-click its icon in the menu bar ▸ Quit, then click Open Sunshine.")
            case .sigterm:
                for pid in left { kill(pid, SIGTERM) }
                sent = true
            case .wait:
                try? await Task.sleep(nanoseconds: 250_000_000)
                elapsed += 0.25
            }
        }
    }

    private func ferrySunshinePIDs() -> [Int32] { Self.sunshinePIDs(app: runtimes.sunshineApp()) }

    private nonisolated static func sunshinePIDs(app: URL?) -> [Int32] {
        guard let app, let exe = Bundle(url: app)?.executableURL, let real = realpath(exe.path, nil) else { return [] }
        defer { free(real) }
        return Sunshine.ferryProcesses(executable: String(cString: real), among: processPaths())
    }

    func sunshineIsStreaming() async -> Bool {
        let app = runtimes.sunshineApp()
        return await Task.detached {
            Sunshine.isStreaming(pids: Self.sunshinePIDs(app: app), conf: try? String(contentsOf: Sunshine.confFile, encoding: .utf8))
        }.value
    }

    nonisolated static func processPaths() -> [(pid: Int32, path: String)] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return pids.prefix(Int(max(found, 0))).compactMap { pid in
            guard pid > 0, proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
            return (pid, String(cString: buffer))
        }
    }

    func openSunshine() {
        guard let app = runtimes.sunshineApp() else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { Task { @MainActor in self.errorMessage = String(localized: "Sunshine didn't open: \(error.localizedDescription)") } }
        }
    }
}

final class SunshineClient: NSObject, URLSessionDelegate {
    private let user: String
    private let password: String

    init(user: String, password: String) {
        self.user = user
        self.password = password
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              challenge.protectionSpace.host == Sunshine.webUI.host, let trust = challenge.protectionSpace.serverTrust else {
            return (.performDefaultHandling, nil)
        }
        let conf = try? String(contentsOf: Sunshine.confFile, encoding: .utf8)
        guard let pem = try? String(contentsOf: Sunshine.certificateFile(conf: conf, folder: Sunshine.configFolder), encoding: .utf8),
              let expected = Sunshine.der(fromPEM: pem),
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
              SecCertificateCopyData(leaf) as Data == expected else {
            return (.cancelAuthenticationChallenge, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }

    func pairings() async throws -> [Sunshine.Pairing] {
        let data = try await call("GET", "/api/pin", body: nil, timeout: 15)
        guard let list = Sunshine.pairings(from: data) else {
            throw FerryError(String(localized: "Sunshine answered with something Ferry didn't expect. Use Sunshine's own page to pair instead (its PIN page)."))
        }
        return list
    }

    func pair(_ pairing: Sunshine.Pairing, pin: String) async throws -> Bool {
        Sunshine.paired(try await call("POST", "/api/pin", body: Sunshine.pinBody(pairing: pairing, pin: pin), timeout: 90))
    }

    func removeExtraPairings(_ extra: [Sunshine.PairedDevice]) async throws -> [Sunshine.PairedDevice] {
        guard let listed = Sunshine.clientUUIDs(from: try await call("GET", "/api/clients/list", body: nil, timeout: 15)) else {
            throw FerryError(String(localized: "Sunshine answered with something Ferry didn't expect. Remove the extra pairings on Sunshine's own page instead."))
        }
        var removed: [Sunshine.PairedDevice] = []
        for d in extra where listed.contains(d.uuid) {
            if Sunshine.paired(try await call("POST", "/api/clients/unpair", body: Sunshine.unpairBody(uuid: d.uuid), timeout: 15)) { removed.append(d) }
        }
        return removed
    }

    private func call(_ method: String, _ path: String, body: Data?, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: Sunshine.webUI.appendingPathComponent(path), timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue(Sunshine.authorization(user: user, password: password), forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await session.data(for: request) } catch let error as URLError where error.code == .cancelled {
            throw FerryError(String(localized: "What answered on Sunshine's port didn't show Sunshine's own certificate (from its settings folder), so Ferry didn't send the sign-in. Quit and reopen Sunshine, then try again."))
        } catch {
            throw FerryError(String(localized: "Ferry couldn't reach Sunshine. Check it's open (its icon is in the menu bar), then try again."))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if response.url?.path.contains("welcome") == true {
            throw FerryError(String(localized: "Sunshine has no username and password yet. Click Open Sunshine's Page and make them there first."))
        }
        if status == 401 {
            throw FerryError(String(localized: "Sunshine didn't accept that username and password. Use the ones you made on Sunshine's page."))
        }
        guard (200..<300).contains(status) else {
            throw FerryError(String(localized: "Sunshine couldn't do that (error \(status)). Use Sunshine's own page instead."))
        }
        return data
    }
}
