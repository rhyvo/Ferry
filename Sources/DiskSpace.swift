import Foundation

enum DiskSpace {
    enum Level: Equatable { case ok, low, full }

    static let lowBytes: Int64 = 3_000_000_000
    static let fullBytes: Int64 = 600_000_000
    static let perEngineUpdate: Int64 = 6_000_000_000

    static func level(free: Int64?) -> Level {
        guard let free else { return .ok }
        if free < fullBytes { return .full }
        if free < lowBytes { return .low }
        return .ok
    }

    static func isFullDiskLine(_ lower: String) -> Bool {
        ["no space left on device", "isn't enough space", "not enough space on the disk", "disk is full", "disk full",
         "error_disk_full", "status_disk_full", "0x80070070", "c000007f", "enospc"].contains(where: lower.contains)
    }

    static func fullDiskLine(in log: String) -> String? {
        log.split(whereSeparator: \.isNewline).first { isFullDiskLine($0.lowercased()) }.map(String.init)
    }

    static func text(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    static func neededForUpdate(engines count: Int) -> Int64 { perEngineUpdate * Int64(max(count, 1)) }

    static func updateShortfall(free: Int64?, engines: [RuntimeKind]) -> Int64? {
        let needed = neededForUpdate(engines: engines.filter { $0.hasEnvironment }.count)
        guard let free, free < needed else { return nil }
        return needed
    }

    static func updateMessage(needed: Int64, free: Int64) -> String {
        String(localized: "Updating needs about \(text(needed)) free while it downloads and sets up, and this Mac has \(text(free)). If space runs out partway, games can stop starting until there's room again.")
    }
}
