import Foundation

enum LowDiskPrompt: Equatable {
    case play(UUID)
    case update(needed: Int64, free: Int64)
}

struct LogsRequest: Equatable {
    let gameID: UUID?
    let name: String
    let at = Date()
}

extension AppModel {
    func refreshFreeSpace() {
        Task {
            let free = await Task.detached { DiskUsage.free(at: Paths.root) }.value
            if free != freeBytes { freeBytes = free }
        }
    }

    var diskLevel: DiskSpace.Level { DiskSpace.level(free: freeBytes) }

    var showsLowDiskBanner: Bool {
        let level = diskLevel
        guard level != .ok else { return false }
        return lowDiskHiddenAt == nil || (lowDiskHiddenAt == .low && level == .full)
    }

    static let macStorageSettings = URL(string: "x-apple.systempreferences:com.apple.settings.Storage")!
}
