import CoreGraphics
import Foundation

/// Controller Mode's decisions, kept free of AppKit and GameController so Tests/TVModeTests.swift can check them.
/// (Its settings keys start with "tvMode": "controllerMode" is the Controller window's own.)
enum TVMode {
    static let homeKey = "tvModeHomeButton"
    static let connectKey = "tvModeOnConnect"
    static let displayKey = "tvModeDisplay"
    static let scaleKey = "tvModeScale"
    static let soundsKey = "tvModeSounds"
    static let scales = [80, 100, 125, 150]

    enum Command: Equatable { case up, down, left, right, select, back, stop, menu, previousTab, nextTab }

    /// What the PS or Xbox button does: nothing over a game that was started from Ferry's ordinary window.
    static func opensOnHome(enabled: Bool, ready: Bool, gameRunning: Bool, startedHere: Bool) -> Bool {
        startedHere || (enabled && ready && !gameRunning)
    }

    /// A controller connecting opens Controller Mode only on its own, never while a game runs or starts, and never for
    /// the ones macOS reports as Ferry starts.
    static func opensOnConnect(enabled: Bool, ready: Bool, busy: Bool, sinceStart: TimeInterval) -> Bool {
        enabled && ready && !busy && sinceStart > 3
    }

    /// The focused item after a move in a grid of `count` items, or nil when the move leaves the grid.
    static func move(_ index: Int, _ command: Command, count: Int, columns: Int) -> Int? {
        guard count > 0, columns > 0 else { return nil }
        let i = min(max(index, 0), count - 1)
        switch command {
        case .left: return i % columns > 0 ? i - 1 : nil
        case .right: return i % columns < columns - 1 && i + 1 < count ? i + 1 : nil
        case .up: return i >= columns ? i - columns : nil
        case .down:
            if i + columns < count { return i + columns }
            return i / columns < (count - 1) / columns ? count - 1 : nil   // a shorter last row: its last item
        default: return nil
        }
    }

    /// Points per design unit: the interface is laid out for 1920 × 1080 and grows with the screen and the setting.
    static func unit(screen: CGSize, percent: Int) -> CGFloat {
        let fit = min(screen.width / 1920, screen.height / 1080)
        return max(0.4, fit) * CGFloat(min(max(percent, scales[0]), scales[scales.count - 1])) / 100
    }

    /// Every display's origin once `main` is the main one: macOS's main display is the one at 0, 0.
    static func origins(making main: UInt32, from now: [UInt32: CGPoint]) -> [UInt32: CGPoint]? {
        guard let at = now[main], at != .zero else { return nil }
        return now.mapValues { CGPoint(x: $0.x - at.x, y: $0.y - at.y) }
    }

    /// The folders and Windows programs in a folder, folders first.
    static func browse(_ folder: URL, extensions: [String]) -> [(url: URL, isFolder: Bool)] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        let found = items.compactMap { url -> (url: URL, isFolder: Bool)? in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            if values?.isDirectory == true { return values?.isPackage == true ? nil : (url, true) }
            return extensions.contains(url.pathExtension.lowercased()) ? (url, false) : nil
        }
        return found.sorted {
            $0.isFolder != $1.isFolder ? $0.isFolder : $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
    }

    /// Installer wizards take no controller, so the left stick is their mouse (the binds Helpers/padkeys.c reads).
    static let installerKeys = "a:m1,b:k01,x:k0F,y:k1C,rt:m1,up:kE048,down:kE050,left:kE04B,right:kE04D,start:k1C,lstick:mouse,rstick:mouse,speed:10"
}

/// Turns what is held on the controller into commands: once per press, repeating for the directions.
struct PadRepeater {
    static let delay: TimeInterval = 0.4, interval: TimeInterval = 0.11
    static let order: [(button: String, command: TVMode.Command)] = [
        ("up", .up), ("down", .down), ("left", .left), ("right", .right), ("a", .select), ("b", .back), ("x", .stop),
        ("start", .menu), ("lb", .previousTab), ("rb", .nextTab),
    ]
    private var held: Set<String> = []
    private var nextRepeat: TimeInterval = 0

    /// Buttons already down when Controller Mode comes forward (such as the A that quit a game) don't count as pressed.
    mutating func ignoreHeld(_ now: Set<String>) { held = now; nextRepeat = .infinity }

    mutating func commands(held now: Set<String>, at time: TimeInterval) -> [TVMode.Command] {
        defer { held = now }
        let fresh = Self.order.filter { now.contains($0.button) && !held.contains($0.button) }
        if !fresh.isEmpty {
            nextRepeat = time + Self.delay
            return fresh.map(\.command)
        }
        guard time >= nextRepeat, let again = Self.order.prefix(4).first(where: { now.contains($0.button) }) else { return [] }
        nextRepeat = time + Self.interval
        return [again.command]
    }
}

/// How Windows sees a DualSense or DualShock 4: as an Xbox controller, or as itself (raw HID), which only games with
/// their own PlayStation support understand.
enum PlayStationPads {
    static let xbox = "xbox", native = "playstation"

    /// Automatic ("") is Xbox unless the game is known to support PlayStation controllers and their icons. Remapped
    /// buttons and the keyboard and mouse binds go through XInput, so they keep Automatic on Xbox too.
    static func isNative(setting: String, gameSupports: Bool?, usesXInputRemap: Bool) -> Bool {
        switch setting {
        case native: return true
        case xbox: return false
        default: return gameSupports == true && !usesXInputRemap
        }
    }

    static func registryLines(native: Bool) -> [String] {
        ["[HKEY_LOCAL_MACHINE\\System\\CurrentControlSet\\Services\\winebus]", "\"DisableHidraw\"=dword:0000000\(native ? 0 : 1)"]
    }

    /// What a Windows environment's system.reg says now; without the value, Wine shows the controllers as themselves.
    static func isNative(systemReg: String) -> Bool {
        guard let key = systemReg.range(of: "\\\\Services\\\\winebus]", options: .caseInsensitive) else { return true }
        let section = systemReg[key.upperBound...].prefix(4000)
        let end = section.range(of: "\n[")?.lowerBound ?? section.endIndex
        return section[..<end].range(of: "\"DisableHidraw\"=dword:00000001", options: .caseInsensitive) == nil
    }
}

/// Steam's own artwork for a game, by its Steam app ID.
enum GameArtwork: String {
    case hero = "library_hero", cover = "library_600x900"

    static func validID(_ id: String?) -> String? {
        guard let id, !id.isEmpty, id.count <= 10, id.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return id
    }

    func url(appID: String) -> URL? {
        URL(string: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/\(appID)/\(rawValue).jpg")
    }

    func file(appID: String) -> URL {
        Paths.cache.appendingPathComponent("Artwork", isDirectory: true).appendingPathComponent("\(appID)-\(rawValue).jpg")
    }

    /// The picture's file, downloaded once. nil without one: not every game has artwork.
    func fetch(appID: String) async -> URL? {
        let file = file(appID: appID), fm = FileManager.default
        if fm.fileExists(atPath: file.path) { return file }
        guard let url = url(appID: appID) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Ferry (macOS game launcher)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.starts(with: [0xFF, 0xD8, 0xFF]) else { return nil }
        try? fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? data.write(to: file, options: .atomic)) != nil ? file : nil
    }
}
