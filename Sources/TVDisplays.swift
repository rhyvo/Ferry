import AppKit

extension NSScreen {
    var displayID: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0 }
    /// Stays the same when the display is unplugged and plugged in again, unlike its ID.
    var displayUUID: String? {
        CGDisplayCreateUUIDFromDisplayID(displayID).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
    }
}

/// The screen Controller Mode uses. Wine opens full-screen games on the main display, so the TV is made the main one
/// while Controller Mode or a game started from it is open. The change is for this app only: macOS takes it back when
/// Ferry quits, even if it crashes.
@MainActor
final class TVDisplays {
    private var before: [CGDirectDisplayID: CGPoint]?

    /// The chosen display; on Automatic, or while the chosen one isn't connected, the first external one.
    static func screen() -> NSScreen? {
        let chosen = UserDefaults.standard.string(forKey: TVMode.displayKey) ?? ""
        return NSScreen.screens.first { !chosen.isEmpty && $0.displayUUID == chosen }
            ?? NSScreen.screens.first { CGDisplayIsBuiltin($0.displayID) == 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private static func origins() -> [CGDirectDisplayID: CGPoint] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return [:] }
        return Dictionary(uniqueKeysWithValues: ids.prefix(Int(count)).map { ($0, CGDisplayBounds($0).origin) })
    }

    func makeMain(_ id: CGDirectDisplayID) {
        let now = Self.origins()
        guard !now.keys.contains(where: { CGDisplayIsInMirrorSet($0) != 0 }), let wanted = TVMode.origins(making: id, from: now),
              Self.apply(wanted) else { return }
        if before.map({ Set($0.keys) != Set(now.keys) }) ?? true { before = now }
    }

    func restore() {
        defer { before = nil }
        // A display was plugged in or out since: macOS has arranged them again.
        guard let before, Set(before.keys) == Set(Self.origins().keys) else { return }
        _ = Self.apply(before)
    }

    private static func apply(_ origins: [CGDirectDisplayID: CGPoint]) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        for (id, at) in origins where CGConfigureDisplayOrigin(config, id, Int32(at.x), Int32(at.y)) != .success {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forAppOnly) == .success
    }
}
