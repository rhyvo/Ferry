import Foundation
import Metal

enum MetalVulkan {
    static let repo = "metalsharp/MetalVulkan"

    struct File: Equatable { let name: String; let size: Int; let sha256: String }
    static let pinned: [(tag: String, files: [File])] = [
        ("v8.1", [File(name: "vkd3d-proton-v8.1-x86_64.tar.zst", size: 4_041_958,
                       sha256: "639c9ea71cc2edb8891a052843b7e395fac5d2e23d90563bab19d71663708628"),
                  File(name: "moltenvk-v8.1-universal.tar.zst", size: 17_919_602,
                       sha256: "baae39e47712eb96b91826c9af0baf8f151bd7d25581c620aa5a71b330436f3a")]),
    ]
    static var pinnedTags: [String] { pinned.map(\.tag) }
    static func files(tag: String) -> [File]? { pinned.first { $0.tag == tag }?.files }

    static func downloadURL(tag: String, file: String) -> URL? {
        URL(string: "https://github.com/\(repo)/releases/download/\(tag)/\(file)")
    }

    static func tagToInstall(wanted: String?) -> String? {
        let tag = wanted ?? pinnedTags.first
        return tag.flatMap { files(tag: $0) != nil ? $0 : nil }
    }

    static func update(installed: String?, newestOnGitHub: String?) -> (offer: String?, waitsForFerry: String?) {
        let offer = pinnedTags.first { t in installed.map { EngineReleases.isNewer(t, than: $0) } ?? false }
        let newest = offer ?? installed ?? pinnedTags.first ?? ""
        let waits = newestOnGitHub.flatMap { n in files(tag: n) == nil && EngineReleases.isNewer(n, than: newest) ? n : nil }
        return (offer, waits)
    }

    static func waitsText(_ tag: String) -> String {
        String(localized: "MetalVulkan \(tag) is out. Ferry installs only MetalVulkan versions it has checked, so it comes with a Ferry update.")
    }

    static func goBackChoices(_ tags: [String]) -> [String] { tags.filter { files(tag: $0) != nil } }

    static func isPackage(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasPrefix("vkd3d-proton-") && n.hasSuffix("-x86_64.tar.zst")
    }

    static let dlls = ["d3d12", "d3d12core", "dxgi", "d3d11", "d3d10core"]
    static let dllFolder = "x86_64-windows"
    static let driverFile = "MoltenVK_icd.json"
    static let minimumMacOS = 15

    static let needsMacOS = english("Needs macOS 15 or later")
    static let needsAMD = english("Needs AMD graphics that support Metal 3")
    static let needsInstall = english("Install MetalVulkan in Settings ▸ Components first.")
    static let needs64bit = english("Needs a 64-bit {noun}")

    struct GPU: Equatable {
        var name: String
        var metal3: Bool
        var argumentBuffersTier2: Bool
        var isAMD: Bool { name.localizedCaseInsensitiveContains("AMD") || name.localizedCaseInsensitiveContains("Radeon") }
    }

    static func macNeeds(macOSMajor: Int, gpus: [GPU]) -> String? {
        if macOSMajor < minimumMacOS { return needsMacOS }
        return gpus.contains { $0.isAMD && $0.metal3 && $0.argumentBuffersTier2 } ? nil : needsAMD
    }

    static func gpusHere() -> [GPU] {
        MTLCopyAllDevices().map { d in
            GPU(name: d.name, metal3: d.supportsFamily(.metal3), argumentBuffersTier2: d.argumentBuffersSupport == .tier2)
        }
    }

    nonisolated(unsafe) static var macNeedsHere: String? = macNeeds(macOSMajor: GitHub.macOSMajor, gpus: gpusHere())
    nonisolated(unsafe) static var installed = false

    static func installedFiles(root: URL, binDir: String?, dllDir: String?) -> (driver: URL, dlls: URL)? {
        let fm = FileManager.default
        guard let binDir, let dllDir else { return nil }
        let driver = root.appendingPathComponent(binDir, isDirectory: true).appendingPathComponent(driverFile)
        let folder = root.appendingPathComponent(dllDir, isDirectory: true)
        guard fm.fileExists(atPath: driver.path),
              fm.fileExists(atPath: driver.deletingLastPathComponent().appendingPathComponent("libMoltenVK.dylib").path),
              dlls.allSatisfy({ fm.fileExists(atPath: folder.appendingPathComponent($0 + ".dll").path) }) else { return nil }
        return (driver, folder)
    }

    static func needs(installed: Bool, macNeeds: String?) -> String? { macNeeds ?? (installed ? nil : needsInstall) }

    static var readyForAuto: Bool { Platform.isIntel && installed && Platform.ferryEngineInstalled && macNeedsHere == nil }

    static func usesVKD3D(settings s: GameSettings, engine: EngineID, drawsWith: GraphicsAPI, arch: PEArch, ready: Bool) -> Bool {
        Platform.isIntel && ready && engine == .ferry && drawsWith == .dx12 && arch != .x86 && s.ferryVKD3D
    }

    static func usesDriver(settings s: GameSettings, engine: EngineID, vkd3d: Bool, ready: Bool) -> Bool {
        Platform.isIntel && ready && engine == .ferry && (vkd3d || s.ferryVulkanDriver == "metalvulkan")
    }

    static func withoutFixme(_ winedebug: String?) -> (value: String, changed: Bool) {
        let value = winedebug ?? ""
        let classes = ["err", "warn", "fixme", "trace"]
        var defaultFixme = true
        var named: [String] = [], fixme: [String: Bool] = [:]
        for raw in value.split(separator: ",") {
            var item = Substring(raw)
            if let colon = item.firstIndex(of: ":") { item = item[item.index(after: colon)...] }
            guard !item.isEmpty else { continue }
            let signAt = item.firstIndex { $0 == "+" || $0 == "-" }
            var cls: String? = nil, on = true, name = item
            if let at = signAt {
                if at > item.startIndex {
                    cls = String(item[..<at])
                    guard classes.contains(cls!) else { continue }
                }
                on = item[at] == "+"
                name = item[item.index(after: at)...]
            }
            guard !name.isEmpty else { continue }
            let channel = String(name)
            let touchesFixme = cls == nil || cls == "fixme"
            if channel == "all" {
                if touchesFixme { defaultFixme = on }
                continue
            }
            if fixme[channel] == nil { named.append(channel); fixme[channel] = defaultFixme }
            if touchesFixme { fixme[channel] = on }
        }
        let added = (defaultFixme ? ["fixme-all"] : []) + named.filter { fixme[$0] == true }.map { "fixme-" + $0 }
        guard !added.isEmpty else { return (value, false) }
        return (((value.isEmpty ? [] : [value]) + added).joined(separator: ","), true)
    }

    static func startEnvironment(overrides: inout String, env: inout [String: String], vkd3d: Bool, driver: URL?) {
        if vkd3d { overrides = DLLOverrides.setting(dlls, to: "n,b", in: overrides) }
        if let driver {
            env["VK_DRIVER_FILES"] = driver.path
            env["VK_ICD_FILENAMES"] = driver.path
        }
    }

    static func finishEnvironment(_ env: inout [String: String], vkd3d: Bool) {
        if vkd3d { env["WINEDEBUG"] = withoutFixme(env["WINEDEBUG"]).value }
    }

    static let manifestName = ".ferry-vkd3d-proton"
    static let marker = "# Written by Ferry for DirectX 12 through vkd3d-proton; Ferry removes the files listed here when that setting is off."

    struct Outcome: Equatable {
        var ours: [String] = []
        var skipped: [String] = []
        var unwritable: String? = nil
        var ignored: [String] = []
    }

    private static func fileName(_ dll: String) -> String { dll + ".dll" }

    static let manifestNames = Set(dlls.map { $0 + ".dll" })

    static func readManifest(_ folder: URL) -> (entries: [String: String], ignored: [String]) {
        guard let text = try? String(contentsOf: folder.appendingPathComponent(manifestName), encoding: .utf8) else { return ([:], []) }
        let lines = text.split(separator: "\n").map(String.init)
        guard lines.first == marker else { return ([:], []) }
        var out: [String: String] = [:], ignored: [String] = []
        for line in lines.dropFirst() {
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            if parts.count == 2, manifestNames.contains(parts[0]) { out[parts[0]] = parts[1] } else { ignored.append(line) }
        }
        return (out, ignored)
    }

    static func apply(folder: URL, source: URL?) -> Outcome {
        let fm = FileManager.default
        let manifest = folder.appendingPathComponent(manifestName)
        let read = readManifest(folder)
        var recorded = read.entries
        let foreignManifest = recorded.isEmpty && read.ignored.isEmpty && fm.fileExists(atPath: manifest.path)
        var out = Outcome(ignored: read.ignored)
        func hash(_ url: URL) -> String { ModFiles.sha256(url) }

        guard let source else {
            for (name, h) in recorded {
                let target = folder.appendingPathComponent(name)
                if fm.fileExists(atPath: target.path), hash(target) == h { try? fm.removeItem(at: target) }
            }
            if !recorded.isEmpty || !read.ignored.isEmpty { try? fm.removeItem(at: manifest) }
            return out
        }
        if foreignManifest {
            out.skipped = dlls
            out.unwritable = "\(manifestName) isn't Ferry's"
            return out
        }
        for dll in dlls {
            let name = fileName(dll)
            let from = source.appendingPathComponent(name), to = folder.appendingPathComponent(name)
            guard fm.fileExists(atPath: from.path) else { continue }
            if fm.fileExists(atPath: to.path) {
                guard let h = recorded[name], hash(to) == h else {
                    recorded[name] = nil
                    out.skipped.append(dll)
                    continue
                }
                let wanted = hash(from)
                if wanted == h { out.ours.append(dll); continue }
                try? fm.removeItem(at: to)
                recorded[name] = nil
            }
            do {
                try fm.copyItem(at: from, to: to)
                recorded[name] = hash(to)
                out.ours.append(dll)
            } catch {
                out.unwritable = error.localizedDescription
                break
            }
        }
        if recorded.isEmpty {
            try? fm.removeItem(at: manifest)
        } else {
            let text = ([marker] + recorded.keys.sorted().map { "\($0) \(recorded[$0]!)" }).joined(separator: "\n") + "\n"
            do { try text.write(to: manifest, atomically: true, encoding: .utf8) } catch {
                for (name, h) in recorded {
                    let file = folder.appendingPathComponent(name)
                    if fm.fileExists(atPath: file.path), hash(file) == h { try? fm.removeItem(at: file) }
                }
                return Outcome(ours: [], skipped: out.skipped, unwritable: error.localizedDescription, ignored: read.ignored)
            }
        }
        return out
    }

    static let logPrefix = "Ferry: DirectX 12 through vkd3d-proton"

    static func logLines(_ o: Outcome, tag: String?, winedebug: String, ownChanged: Bool) -> [String] {
        var lines: [String] = []
        if let why = o.unwritable {
            lines.append("\(logPrefix): couldn't put MetalVulkan's DLLs next to the program (\(why)), so DirectX 12 may not start.")
        } else {
            lines.append("\(logPrefix): on, with MetalVulkan \(tag ?? "") (\(o.ours.map { $0 + ".dll" }.joined(separator: ", "))) next to the program and MetalVulkan's Vulkan driver.")
        }
        for dll in o.skipped {
            lines.append("\(logPrefix): left the \(dll).dll already next to the program alone (it isn't Ferry's copy), so that one is used instead of MetalVulkan's.")
        }
        for line in o.ignored {
            lines.append("\(logPrefix): ignored a line in \(manifestName) that isn't one of its five DLLs: \(line)")
        }
        lines.append("\(logPrefix): Wine's fixme messages are off for this start (WINEDEBUG=\(winedebug))"
                     + (ownChanged ? ", changed from the game's own WINEDEBUG" : "")
                     + ": with them on, MetalVulkan's vkd3d-proton crashes as it starts.")
        return lines
    }
}
