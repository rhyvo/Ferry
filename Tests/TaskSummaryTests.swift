import Foundation

func runTaskSummaryTests() {
    let memory: UInt64 = 1_610_612_736
    let gb = ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory)

    let none = TaskSummary.of(programs: 0, background: 0, memoryBytes: 0, gpuPercent: nil)
    check(none.kind == .neutral && none.text == "Nothing running", "nothing running: \(none)")
    let noneGPU = TaskSummary.of(programs: 0, background: 0, memoryBytes: 0, gpuPercent: 7)
    check(noneGPU.kind == .neutral && noneGPU.text == "Nothing running · GPU 7% in use", "nothing running, GPU: \(noneGPU)")

    let some = TaskSummary.of(programs: 3, background: 1, memoryBytes: memory, gpuPercent: 12)
    check(some.kind == .ok && some.text == "3 programs (+1 background) · \(gb) · GPU 12% in use", "programs running: \(some)")
    let noBackground = TaskSummary.of(programs: 3, background: 0, memoryBytes: memory, gpuPercent: nil)
    check(noBackground.kind == .ok && noBackground.text == "3 programs · \(gb)", "no background programs: \(noBackground)")

    let background = TaskSummary.of(programs: 0, background: 4, memoryBytes: memory, gpuPercent: nil)
    check(background.kind == .neutral && background.text == "4 background programs · \(gb)", "only background: \(background)")

    check(none.symbol != some.symbol, "running and not running have different symbols")
}
