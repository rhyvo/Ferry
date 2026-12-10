import Foundation

enum TaskSummary {
    static func of(programs: Int, background: Int, memoryBytes: UInt64, gpuPercent: Int?) -> FerryStatus {
        let gpu = gpuPercent.map { String(localized: " · GPU \($0)% in use") } ?? ""
        if programs == 0 && background == 0 {
            return FerryStatus(kind: .neutral, symbol: "checkmark.circle", text: String(localized: "Nothing running") + gpu)
        }
        let memory = " · " + ByteCountFormatter.string(fromByteCount: Int64(memoryBytes), countStyle: .memory)
        if programs == 0 {
            return FerryStatus(kind: .neutral, symbol: "gearshape.2", text: String(localized: "\(background) background programs") + memory + gpu)
        }
        let text = String(localized: "\(programs) programs") + (background > 0 ? String(localized: " (+\(background) background)") : "")
        return FerryStatus(kind: .ok, symbol: "play.circle.fill", text: text + memory + gpu)
    }
}
