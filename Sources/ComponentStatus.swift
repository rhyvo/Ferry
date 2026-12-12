import AppKit
import UniformTypeIdentifiers

struct ComponentStatus: Equatable {
    var installed: Bool
    var missingFrom: [RuntimeKind] = []
}

extension AppModel {
    func environments(for c: Component) -> [RuntimeKind] {
        let libs = Self.windowsLibraries.filter { $0.component == c }
        return [RuntimeKind.staging, .gptk, .mach9, .arm64, .x64, .ferry].filter { kind in
            fm.isDirectory(templateURL(kind)) && libs.contains { !($0.needs32bitWine && !kind.supports32bit) }
        }
    }

    func libraryInstalled(_ c: Component, in kind: RuntimeKind) -> Bool {
        let c_ = templateURL(kind).appendingPathComponent("drive_c", isDirectory: true)
        func has(_ path: String) -> Bool { fm.exists(c_.appendingPathComponent(path)) }
        switch c {
        case .dotNet48: return has("windows/Microsoft.NET/Framework64/v4.0.30319/clr.dll") || has("windows/Microsoft.NET/Framework/v4.0.30319/clr.dll")
        case .dotNetModern: return has("Program Files/dotnet/shared/Microsoft.WindowsDesktop.App") || has("Program Files (x86)/dotnet/shared/Microsoft.WindowsDesktop.App")
        case .xna: return has("Program Files (x86)/Common Files/Microsoft Shared/XNA/Framework")
        case .openAL: return has("windows/syswow64/OpenAL32.dll") || has("windows/system32/OpenAL32.dll")
        case .physX: return has("Program Files (x86)/NVIDIA Corporation/PhysX")
        case .lav: return has("Program Files (x86)/LAV Filters/x64/LAVVideo.ax") && (!kind.supports32bit || has("Program Files (x86)/LAV Filters/x86/LAVVideo.ax"))
        case .vb6: return has("windows/syswow64/msvbvm60.dll") || has("windows/system32/msvbvm60.dll")
        case .shaderCompiler:
            return fm.byteSize(c_.appendingPathComponent("windows/system32/d3dcompiler_47.dll")) > 1_000_000
        default: return false
        }
    }

    func computeComponentStatus(_ c: Component) -> ComponentStatus {
        switch c {
        case .metalSharp: return ComponentStatus(installed: runtimes.info[.arm64] != nil)
        case .mach9: return ComponentStatus(installed: runtimes.info[.mach9] != nil)
        case .dxvk: return ComponentStatus(installed: runtimes.info[.dxvk] != nil)
        case .gstreamer: return ComponentStatus(installed: runtimes.gstreamerInstalled)
        case .sevenZip: return ComponentStatus(installed: runtimes.sevenZipInstalled)
        case .cncDdraw: return ComponentStatus(installed: fm.firstItem(under: Paths.cache.appendingPathComponent("cnc-ddraw"),
                                                                      where: { $0.lastPathComponent.lowercased() == "ddraw.dll" }) != nil)
        case .webView2: return ComponentStatus(installed: webView2Folder() != nil)
        case .dxvk3: return ComponentStatus(installed: betaDXVK32() != nil)
        case .d3dmetal4: return ComponentStatus(installed: runtimes.info[.x64] != nil)
        case .ferryWine: return ComponentStatus(installed: runtimes.info[.ferry] != nil)
        case .metalVR: return ComponentStatus(installed: runtimes.info[.metalvr] != nil)
        case .sunshine: return ComponentStatus(installed: runtimes.info[.sunshine] != nil)
        case .metalVulkan: return ComponentStatus(installed: runtimes.info[.metalvulkan] != nil)
        case .legacyDirectX: return ComponentStatus(installed: cachedLegacyDirectX() != nil)
        case .dgVoodoo: return ComponentStatus(installed: dgVoodooFiles() != nil)
        case .dxmt: return ComponentStatus(installed: upstreamDXMTInstalled())
        case .dotNet48, .dotNetModern, .xna, .vb6, .openAL, .physX, .lav, .shaderCompiler:
            let kinds = environments(for: c)
            let missing = kinds.filter { !libraryInstalled(c, in: $0) }
            return ComponentStatus(installed: !kinds.isEmpty && missing.isEmpty, missingFrom: missing.count < kinds.count ? missing : [])
        default: return ComponentStatus(installed: true)
        }
    }

    static let checkableLibraries: [Component] = [.dotNet48, .dotNetModern, .xna, .vb6, .openAL, .physX, .lav, .shaderCompiler]

    func missingLibraries(in kind: RuntimeKind) -> [Component] {
        guard fm.exists(templateURL(kind).appendingPathComponent("system.reg")) else { return [] }
        let kept = ((try? String(contentsOf: templateURL(kind).appendingPathComponent(".ferry-keep"), encoding: .utf8)) ?? "")
            .split(separator: " ").map(String.init)
        return Self.checkableLibraries.filter { c in
            let places = environments(for: c)
            guard places.contains(kind), !libraryInstalled(c, in: kind) else { return false }
            return Component.isOn(c) || kept.contains(c.rawValue) || places.contains { $0 != kind && libraryInstalled(c, in: $0) }
        }
    }

    func libraryGaps(in prefix: URL) -> [String] {
        let recorded = LibraryGaps.parse(try? String(contentsOf: prefix.appendingPathComponent(LibraryGaps.fileName), encoding: .utf8))
        let found = LibraryGaps.visualCppGaps(windows: prefix.appendingPathComponent("drive_c/windows"), ticked: Component.isOn(.visualCpp))
        return recorded + found.filter { !recorded.contains($0) }
    }

    func retryableGaps(in kind: RuntimeKind) -> [String] {
        let prefix = templateURL(kind)
        guard fm.exists(prefix.appendingPathComponent("system.reg")), let version = runtimes.info[kind]?.version else { return [] }
        let gaps = libraryGaps(in: prefix)
        let record = try? String(contentsOf: prefix.appendingPathComponent(LibraryGaps.retriedFileName), encoding: .utf8)
        let ordered = Self.windowsLibraries.filter { lib in
            gaps.contains(lib.file) && !Self.checkableLibraries.contains(lib.component) && !(lib.needs32bitWine && !kind.supports32bit)
        }.map(\.file)
        return LibraryGaps.retryPlan(gaps: ordered, retried: record, version: version).toTry
    }

    private func untriedLibraries(in kind: RuntimeKind) -> [Component] {
        let marker = templateURL(kind).appendingPathComponent(".ferry-filled")
        guard let text = try? String(contentsOf: marker, encoding: .utf8) else { return missingLibraries(in: kind) }
        let tried = text.isEmpty ? Self.checkableLibraries.filter { $0 != .vb6 }.map(\.rawValue)
                                 : text.split(separator: " ").map(String.init)
        return missingLibraries(in: kind).filter { !tried.contains($0.rawValue) }
    }

    func needsFilling(_ kind: RuntimeKind) -> Bool { !untriedLibraries(in: kind).isEmpty || !retryableGaps(in: kind).isEmpty }

    func fillMissingLibraries(_ kind: RuntimeKind) async {
        guard needsFilling(kind), let wine = runtimes.wine(for: kind, arch: .x64) else { return }
        let prefix = templateURL(kind)
        let marker = prefix.appendingPathComponent(".ferry-filled")
        let triedBefore = LibraryGaps.parse(try? String(contentsOf: marker, encoding: .utf8))
        let trying = untriedLibraries(in: kind).map(\.rawValue)
        let log = Paths.logs.appendingPathComponent("fill-\(kind.rawValue).log")
        _ = Shell.openLog(log, truncate: true).map { try? $0.close() }
        var stopped = false
        for c in untriedLibraries(in: kind) where !stopped {
            installingComponent = c
            stopped = await installWindowsLibraries(wine: wine, env: baseEnvironment(prefix: prefix), prefix: prefix, kind: kind,
                                                    log: log, only: c, onlyFiles: nil, stopAfterTimeout: true).timedOut
            installingComponent = nil
            refreshComponentStatus()
        }
        let gaps = retryableGaps(in: kind)
        if !gaps.isEmpty, let version = runtimes.info[kind]?.version {
            let recordFile = prefix.appendingPathComponent(LibraryGaps.retriedFileName)
            let plan = LibraryGaps.retryPlan(gaps: gaps, retried: try? String(contentsOf: recordFile, encoding: .utf8), version: version)
            try? plan.record.write(to: recordFile, atomically: true, encoding: .utf8)
            for file in plan.toTry where !stopped {
                installingComponent = Self.windowsLibraries.first { $0.file == file }?.component
                stopped = await installWindowsLibraries(wine: wine, env: baseEnvironment(prefix: prefix), prefix: prefix, kind: kind,
                                                        log: log, only: nil, onlyFiles: [file], stopAfterTimeout: true).timedOut
                installingComponent = nil
            }
        }
        if let server = runtimes.wineserver(for: kind) {
            _ = try? await runLimited(server.path, ["-w"], env: baseEnvironment(prefix: prefix), log: log, kind: kind,
                                      limit: Self.wineWaitLimit, what: String(localized: "finishing the library installs"))
        }
        try? Array(Set(Self.checkableLibraries.map(\.rawValue) + triedBefore + trying)).sorted().joined(separator: " ")
            .write(to: marker, atomically: true, encoding: .utf8)
        report(nil, for: kind)
    }

    func refreshComponentStatus() {
        var all: [Component: ComponentStatus] = [:]
        for c in Component.allCases where c.tier != .required { all[c] = computeComponentStatus(c) }
        #if !FERRY_RELEASE
        if let dev = ProcessInfo.processInfo.environment["FERRY_DEV_COMPONENTS_MISSING"] {
            for c in all.keys { all[c] = ComponentStatus(installed: true) }
            if dev == "1" { for c in Self.checkableLibraries.prefix(2) { all[c] = ComponentStatus(installed: false, missingFrom: [.gptk, .staging]) } }
        }
        #endif
        componentStatus = all
        webView2Installed = all[.webView2]?.installed ?? false
    }

    var installBusy: Bool { installingComponent != nil || setupRunning || updating }

    var installWait: String? {
        if setupRunning { return String(localized: "Waiting for Ferry's setup to finish.") }
        return installBusy ? String(localized: "Waiting for the install or update in progress to finish.") : nil
    }

    func installComponentNow(_ c: Component, spaceChecked: Bool = false) {
        guard !installBusy else { return }
        if let needs = c.needs { errorMessage = needs; return }
        guard spaceChecked || hasRoom(for: peak(of: c)), !installBusy else { return }
        installingComponent = c
        if c.tier != .beta { UserDefaults.standard.set(true, forKey: c.defaultsKey) }
        Task {
            defer { installingComponent = nil; status = nil; refreshComponentStatus() }
            do {
                try await install(c)
                refreshComponentStatus()
                if componentStatus[c]?.installed == false {
                    errorMessage = String(localized: "\(c.title) didn't install completely. Details are in Ferry's Logs folder (\(Paths.logs.path)).")
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func install(_ c: Component) async throws {
        switch c {
        case .metalSharp: try await runtimes.ensure(.arm64)
        case .mach9: try await runtimes.ensure(.mach9)
        case .dxvk:
            try await runtimes.ensure(.dxvk)
            updateDXVKInTemplate()
        case .gstreamer: try await runtimes.installGStreamer()
        case .sevenZip: try await runtimes.installSevenZip()
        case .cncDdraw:
            if await cncDdrawDLL() == nil { throw FerryError(String(localized: "cnc-ddraw couldn't be downloaded. Check your connection and try again.")) }
        case .webView2: try await installWebView2()
        case .dxvk3: try await installBetaDXVK()
        case .d3dmetal4: try await runtimes.ensure(.x64)
        case .ferryWine: try await runtimes.ensure(.ferry)
        case .metalVR: try await runtimes.ensure(.metalvr)
        case .sunshine:
            try await runtimes.ensure(.sunshine)
            sunshineInstalled()
        case .metalVulkan: try await runtimes.ensure(.metalvulkan)
        case .legacyDirectX: try await installLegacyDirectX()
        case .dgVoodoo: try await installDgVoodoo()
        case .dxmt: try await installUpstreamDXMT()
        case .dotNet48:
            try await installLibrary(c)
            try await installDotNetLoader()
            try await installManagedDirectX()
        default:
            try await installLibrary(c)
        }
    }

    private func installLibrary(_ c: Component) async throws {
        let log = Paths.logs.appendingPathComponent("install-\(c.rawValue).log")
        _ = Shell.openLog(log, truncate: true).map { try? $0.close() }
        for kind in environments(for: c) where !libraryInstalled(c, in: kind) {
            guard let wine = runtimes.wine(for: kind, arch: .x64) else { continue }
            let prefix = templateURL(kind)
            let skipped = await installWindowsLibraries(wine: wine, env: baseEnvironment(prefix: prefix), prefix: prefix,
                                                        kind: kind, log: log, only: c)
            if !skipped.isEmpty {
                throw FerryError(String(localized: "\(skipped.joined(separator: ", ")) couldn't be downloaded. Check your connection and try again."))
            }
        }
    }
}
