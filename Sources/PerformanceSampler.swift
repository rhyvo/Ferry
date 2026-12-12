import Darwin
import Foundation
import IOKit
import Metal
import SystemConfiguration

struct MemoryReading: Equatable {
    enum Pressure: Equatable { case normal, warning, critical }
    var total: UInt64
    var app: UInt64
    var wired: UInt64
    var compressed: UInt64
    var cached: UInt64
    var free: UInt64
    var swapUsed: UInt64
    var swapTotal: UInt64
    var pressure: Pressure?

    var used: UInt64 { app + wired + compressed }
    var usedFraction: Double { total == 0 ? 0 : min(1, Double(used) / Double(total)) }
    var available: UInt64 { free + cached }
}

struct GPUReading: Equatable {
    var device: Double?
    var renderer: Double?
    var tiler: Double?
    var memoryInUse: UInt64?
}

struct DiskReading: Equatable {
    var read: Double
    var write: Double
    var active: Double
    var volumeFree: UInt64?
    var volumeTotal: UInt64?
}

struct NetworkReading: Equatable, Identifiable {
    var id: String
    var name: String
    var isWiFi: Bool
    var send: Double
    var receive: Double
    var address: String?
}

struct PerfSample: Equatable {
    var at: Date
    var processes: Int = 0
    var cpuTotal: Double
    var cpuCores: [Double]
    var memory: MemoryReading
    var gpu: GPUReading?
    var disk: DiskReading
    var network: [NetworkReading]
}

struct PerfInfo: Equatable {
    enum CoreKind: Equatable { case performance, efficiency }
    var chip: String
    var physicalCores: Int
    var logicalCores: Int
    var performanceCores: Int?
    var efficiencyCores: Int?
    var coreKinds: [CoreKind?]
    var gpuName: String?
    var gpuCores: Int?
    var gpuMemoryLimit: UInt64?
    var unifiedMemory: Bool
    var diskName: String?
    var volumeName: String?
    var bootTime: Date?
}

struct PerfMarker: Equatable, Identifiable {
    var name: String
    var secondsAgo: Double
    var id: String { "\(name)@\(secondsAgo)" }
}

enum PerfMath {
    static let window = 60

    static func cpuUsage(previous: [[UInt32]], current: [[UInt32]]) -> (total: Double, cores: [Double]) {
        guard previous.count == current.count, current.allSatisfy({ $0.count >= 4 }), previous.allSatisfy({ $0.count >= 4 }) else {
            return (0, Array(repeating: 0, count: current.count))
        }
        var busyAll = 0.0, ticksAll = 0.0
        let cores = zip(previous, current).map { before, now -> Double in
            let d = (0..<4).map { Double(now[$0] &- before[$0]) }
            let busy = d[0] + d[1] + d[3], ticks = busy + d[2]
            busyAll += busy
            ticksAll += ticks
            return ticks > 0 ? min(1, busy / ticks) : 0
        }
        return (ticksAll > 0 ? min(1, busyAll / ticksAll) : 0, cores)
    }

    static func rate(previous: UInt64, current: UInt64, seconds: Double) -> Double {
        guard current >= previous, seconds > 0 else { return 0 }
        return Double(current - previous) / seconds
    }

    static func memoryComposition(total: UInt64, pageSize: UInt64, internalPages: UInt64, purgeablePages: UInt64, wiredPages: UInt64,
                                  compressedPages: UInt64, externalPages: UInt64, swapUsed: UInt64, swapTotal: UInt64,
                                  pressureLevel: Int32?) -> MemoryReading {
        let app = (internalPages > purgeablePages ? internalPages - purgeablePages : 0) * pageSize
        let wired = wiredPages * pageSize, compressed = compressedPages * pageSize
        let used = app + wired + compressed
        let cached = min((externalPages + purgeablePages) * pageSize, total > used ? total - used : 0)
        let free = total > used + cached ? total - used - cached : 0
        let pressure: MemoryReading.Pressure? = switch pressureLevel {
        case 1: .normal
        case 2: .warning
        case 4: .critical
        default: nil
        }
        return MemoryReading(total: total, app: app, wired: wired, compressed: compressed, cached: cached, free: free,
                             swapUsed: swapUsed, swapTotal: swapTotal, pressure: pressure)
    }

    static func gpuReading(_ stats: [String: Any]) -> GPUReading? {
        func percent(_ key: String) -> Double? { (stats[key] as? NSNumber).map { min(1, max(0, $0.doubleValue / 100)) } }
        let reading = GPUReading(device: percent("Device Utilization %"), renderer: percent("Renderer Utilization %"),
                                 tiler: percent("Tiler Utilization %"), memoryInUse: (stats["In use system memory"] as? NSNumber)?.uint64Value)
        return reading == GPUReading() ? nil : reading
    }

    static func diskCounters(_ stats: [String: Any]) -> (read: UInt64, written: UInt64, busy: UInt64)? {
        guard let read = (stats["Bytes (Read)"] as? NSNumber)?.uint64Value, let written = (stats["Bytes (Write)"] as? NSNumber)?.uint64Value
        else { return nil }
        let busy = ((stats["Total Time (Read)"] as? NSNumber)?.uint64Value ?? 0) &+ ((stats["Total Time (Write)"] as? NSNumber)?.uint64Value ?? 0)
        return (read, written, busy)
    }

    static func niceTop(_ value: Double, minimum: Double) -> Double {
        guard minimum > 0 else { return max(0, value) }
        let target = max(value, minimum)
        var decade = pow(10, floor(log10(minimum)))
        while decade.isFinite {
            for m in [1.0, 2.0, 5.0] where m * decade >= target { return m * decade }
            decade *= 10
        }
        return target
    }

    static func networkScale(maxBytesPerSecond: Double) -> (top: Double, unit: String) {
        let bits = niceTop(max(0, maxBytesPerSecond) * 8, minimum: 10_000)
        let (value, unit) = bitRate(bits / 8)
        return ((value * 1000).rounded() / 1000, unit)
    }

    static func bitRate(_ bytesPerSecond: Double) -> (value: Double, unit: String) {
        let bits = max(0, bytesPerSecond) * 8
        if bits >= 1e9 { return (bits / 1e9, "Gbps") }
        if bits >= 1e6 { return (bits / 1e6, "Mbps") }
        return (bits / 1e3, "Kbps")
    }

    static func bitsPerSecond(unit: String) -> Double {
        switch unit {
        case "Gbps": return 1e9
        case "Mbps": return 1e6
        default: return 1e3
        }
    }

    static func trimmed(_ points: [(x: Double, y: Double)], window: Double) -> [(x: Double, y: Double)] {
        guard let first = points.firstIndex(where: { $0.x >= -window }) else { return [] }
        var shown = Array(points[first...])
        if first > 0, shown[0].x > -window {
            let a = points[first - 1], b = shown[0]
            if b.x - a.x <= 2.5 {
                shown.insert((x: -window, y: a.y + (b.y - a.y) * (-window - a.x) / (b.x - a.x)), at: 0)
            }
        }
        return shown
    }

    static func runs(_ readings: [(x: Double, y: Double?)]) -> [[(x: Double, y: Double)]] {
        readings.split { $0.y == nil }.map { run in run.compactMap { r in r.y.map { (x: r.x, y: $0) } } }
    }

    static func appending<T>(_ ring: [T], _ sample: T, limit: Int = window) -> [T] {
        Array((ring + [sample]).suffix(limit))
    }

    static func markers(_ starts: [(name: String, at: Date)], now: Date, window: Double = Double(PerfMath.window)) -> [PerfMarker] {
        starts.map { PerfMarker(name: $0.name, secondsAgo: now.timeIntervalSince($0.at)) }
            .filter { $0.secondsAgo >= 0 && $0.secondsAgo <= window }
            .sorted { $0.secondsAgo > $1.secondsAgo }
    }

    static func uptime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d:%02d:%02d", s / 86400, s / 3600 % 24, s / 60 % 60, s % 60)
    }

    static func coreKinds(_ cpus: [(id: Int, cluster: String?)], count: Int) -> [PerfInfo.CoreKind?] {
        var kinds = [PerfInfo.CoreKind?](repeating: nil, count: count)
        for cpu in cpus where cpu.id >= 0 && cpu.id < count {
            kinds[cpu.id] = cpu.cluster == "P" ? .performance : cpu.cluster == "E" ? .efficiency : nil
        }
        return kinds.contains(nil) ? [] : kinds
    }

    static func interfaceBytes(_ buffer: [UInt8]) -> [UInt16: (sent: UInt64, received: UInt64)] {
        var out: [UInt16: (sent: UInt64, received: UInt64)] = [:]
        var offset = 0
        buffer.withUnsafeBytes { raw in
            while offset + MemoryLayout<if_msghdr>.size <= raw.count {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                let length = Int(header.ifm_msglen)
                guard length > 0, offset + length <= raw.count else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, length >= MemoryLayout<if_msghdr2>.size {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    out[message.ifm_index] = (message.ifm_data.ifi_obytes, message.ifm_data.ifi_ibytes)
                }
                offset += length
            }
        }
        return out
    }

    static func growingList(_ read: (UnsafeMutableRawPointer?, inout Int) -> Int32) -> [UInt8]? {
        for _ in 0..<2 {
            var length = 0
            guard read(nil, &length) == 0, length > 0 else { return nil }
            var buffer = [UInt8](repeating: 0, count: length + length / 2 + 4096)
            length = buffer.count
            let error = buffer.withUnsafeMutableBytes { read($0.baseAddress, &length) }
            if error == 0 { return Array(buffer.prefix(length)) }
            guard error == ENOMEM else { return nil }
        }
        return nil
    }

    static func isLinkLocalIPv4(_ address: String) -> Bool { address.hasPrefix("169.254.") }

    static func isDue(last: Date?, now: Date, every: Double) -> Bool { last.map { now.timeIntervalSince($0) >= every } ?? true }

    static func isGap(seconds: Double) -> Bool { seconds > 3 }

    static func isShownInterface(_ name: String, flags: Int32, hasAddress: Bool) -> Bool {
        (name.hasPrefix("en") || name.hasPrefix("bridge")) && flags & IFF_UP != 0 && flags & IFF_RUNNING != 0 && hasAddress
    }
}

struct NetworkHistory {
    typealias Bytes = [String: (sent: UInt64, received: UInt64, address: String?)]
    private var last: (at: Date, bytes: Bytes)?
    private(set) var rows: [NetworkReading] = []

    mutating func reading(_ bytes: Bytes?, at: Date, name: (String) -> (name: String, isWiFi: Bool)) -> [NetworkReading] {
        guard let bytes else { return [] }
        let before = last
        last = (at, bytes)
        guard let before, !PerfMath.isGap(seconds: at.timeIntervalSince(before.at)) else { return [] }
        let seconds = at.timeIntervalSince(before.at)
        rows = bytes.sorted { $0.key < $1.key }.map { id, n in
            let b = before.bytes[id], named = name(id)
            return NetworkReading(id: id, name: named.name, isWiFi: named.isWiFi,
                                  send: b.map { PerfMath.rate(previous: $0.sent, current: n.sent, seconds: seconds) } ?? 0,
                                  receive: b.map { PerfMath.rate(previous: $0.received, current: n.received, seconds: seconds) } ?? 0,
                                  address: n.address)
        }
        return rows
    }

    mutating func pause() { last = nil }
}

struct InterfaceNames {
    private var names: [String: (name: String, isWiFi: Bool)] = [:]
    private var missed: [String: Date] = [:]

    subscript(id: String) -> (name: String, isWiFi: Bool) { names[id] ?? (id, false) }

    mutating func update(_ ids: [String], now: Date, lookUp: () -> [String: (name: String, isWiFi: Bool)]) {
        guard ids.contains(where: { names[$0] == nil && PerfMath.isDue(last: missed[$0], now: now, every: 10) }) else { return }
        names = lookUp()
        missed = [:]
        for id in ids where names[id] == nil { missed[id] = now }
    }
}

final class PerformanceSampler: ObservableObject {
    @Published private(set) var history: [PerfSample] = []
    @Published private(set) var info: PerfInfo?
    private(set) var network: [NetworkReading] = []

    private let queue = DispatchQueue(label: "app.ferry.performance", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var last: Counters?
    private var names = InterfaceNames()
    private var networkHistory = NetworkHistory()
    private var infoRead = false
    private var volume: (free: UInt64?, total: UInt64?, at: Date?) = (nil, nil, nil)
    private let host = mach_host_self()

    private struct Counters {
        var at: Date
        var ticks: [[UInt32]]
        var diskRead: UInt64, diskWritten: UInt64, diskBusy: UInt64
        var network: NetworkHistory.Bytes?
    }

    func start() {
        guard timer == nil else { return }
        history = []
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    func stop() {
        timer?.cancel()
        timer = nil
        queue.async { [weak self] in
            self?.last = nil
            self?.networkHistory.pause()
        }
    }

    deinit { timer?.cancel() }

    private func tick() {
        if !infoRead {
            infoRead = true
            let read = readInfo()
            DispatchQueue.main.async { self.info = read }
        }
        let now = counters()
        defer { last = now }
        names.update(now.network.map { Array($0.keys) } ?? [], now: now.at, lookUp: interfaceNames)
        let network = networkHistory.reading(now.network, at: now.at) { names[$0] }, rows = networkHistory.rows
        guard let before = last else { return }
        let seconds = now.at.timeIntervalSince(before.at)
        let cpu = PerfMath.cpuUsage(previous: before.ticks, current: now.ticks)
        if PerfMath.isGap(seconds: seconds) {
            DispatchQueue.main.async { self.history = [] }
            return
        }
        if PerfMath.isDue(last: volume.at, now: now.at, every: 30) {
            let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            volume = (values?.volumeAvailableCapacityForImportantUsage.map { UInt64(max(0, $0)) },
                      values?.volumeTotalCapacity.map { UInt64(max(0, $0)) }, now.at)
        }
        let disk = DiskReading(read: PerfMath.rate(previous: before.diskRead, current: now.diskRead, seconds: seconds),
                               write: PerfMath.rate(previous: before.diskWritten, current: now.diskWritten, seconds: seconds),
                               active: min(1, PerfMath.rate(previous: before.diskBusy, current: now.diskBusy, seconds: seconds) / 1e9),
                               volumeFree: volume.free, volumeTotal: volume.total)
        let sample = PerfSample(at: now.at, processes: processCount(), cpuTotal: cpu.total, cpuCores: cpu.cores, memory: memory(), gpu: gpu(), disk: disk, network: network)
        DispatchQueue.main.async {
            guard self.timer != nil else { return }
            self.network = rows
            self.history = PerfMath.appending(self.history, sample, limit: PerfMath.window + 2)
        }
    }

    private func processCount() -> Int {
        let hint = Int(proc_listallpids(nil, 0))
        guard hint > 0 else { return 0 }
        var pids = [Int32](repeating: 0, count: hint + 64)
        return max(0, Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))))
    }

    private func interfaceBytes() -> [UInt16: (sent: UInt64, received: UInt64)]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        return PerfMath.growingList { buffer, length in sysctl(&mib, 6, buffer, &length, nil, 0) == 0 ? 0 : errno }
            .map(PerfMath.interfaceBytes)
    }

    private func counters() -> Counters {
        let disk = diskCounters()
        return Counters(at: Date(), ticks: cpuTicks(), diskRead: disk.read, diskWritten: disk.written, diskBusy: disk.busy, network: networkCounters())
    }

    private func cpuTicks() -> [[UInt32]] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS, let info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        let states = Int(CPU_STATE_MAX)
        return (0..<Int(count)).map { core in (0..<states).map { UInt32(bitPattern: info[core * states + $0]) } }
    }

    private func memory() -> MemoryReading {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(host, HOST_VM_INFO64, $0, &size) }
        } == KERN_SUCCESS
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) != 0 { swap = xsw_usage() }
        var level: Int32 = 0
        var levelSize = MemoryLayout<Int32>.size
        let hasLevel = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0
        return PerfMath.memoryComposition(
            total: ProcessInfo.processInfo.physicalMemory, pageSize: UInt64(vm_kernel_page_size),
            internalPages: ok ? UInt64(stats.internal_page_count) : 0, purgeablePages: ok ? UInt64(stats.purgeable_count) : 0,
            wiredPages: ok ? UInt64(stats.wire_count) : 0, compressedPages: ok ? UInt64(stats.compressor_page_count) : 0,
            externalPages: ok ? UInt64(stats.external_page_count) : 0, swapUsed: swap.xsu_used, swapTotal: swap.xsu_total,
            pressureLevel: hasLevel ? level : nil)
    }

    private func gpu() -> GPUReading? {
        var found: GPUReading?
        forEachService("IOAccelerator") { accelerator in
            guard let stats = Self.property(accelerator, "PerformanceStatistics") as? [String: Any],
                  let r = PerfMath.gpuReading(stats) else { return }
            func most(_ a: Double?, _ b: Double?) -> Double? { a.map { max($0, b ?? 0) } ?? b }
            found = GPUReading(device: most(found?.device, r.device), renderer: most(found?.renderer, r.renderer),
                               tiler: most(found?.tiler, r.tiler),
                               memoryInUse: r.memoryInUse.map { $0 + (found?.memoryInUse ?? 0) } ?? found?.memoryInUse)
        }
        return found
    }

    private func diskCounters() -> (read: UInt64, written: UInt64, busy: UInt64) {
        var inside = (read: UInt64(0), written: UInt64(0), busy: UInt64(0)), all = inside
        var sawInternal = false
        forEachService("IOBlockStorageDriver") { driver in
            guard let stats = Self.property(driver, "Statistics") as? [String: Any], let c = PerfMath.diskCounters(stats) else { return }
            all = (all.read &+ c.read, all.written &+ c.written, all.busy &+ c.busy)
            if Self.isInternal(driver) {
                sawInternal = true
                inside = (inside.read &+ c.read, inside.written &+ c.written, inside.busy &+ c.busy)
            }
        }
        return sawInternal ? inside : all
    }

    private func networkCounters() -> NetworkHistory.Bytes? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard let counters = interfaceBytes(), getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var bytes: [String: (sent: UInt64, received: UInt64)] = [:]
        var flags: [String: Int32] = [:]
        var ipv4: [String: String] = [:]
        var addressed: Set<String> = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let name = String(cString: entry.pointee.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge"), let addr = entry.pointee.ifa_addr else { continue }
            flags[name] = Int32(entry.pointee.ifa_flags)
            switch Int32(addr.pointee.sa_family) {
            case AF_LINK:
                if let c = counters[UInt16(truncatingIfNeeded: if_nametoindex(name))] { bytes[name] = c }
            case AF_INET:
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0,
                   !PerfMath.isLinkLocalIPv4(String(cString: host)) {
                    ipv4[name] = String(cString: host)
                    addressed.insert(name)
                }
            case AF_INET6:
                let linkLocal = addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr.__u6_addr.__u6_addr8.0 == 0xfe
                    && $0.pointee.sin6_addr.__u6_addr.__u6_addr8.1 & 0xc0 == 0x80 }
                if !linkLocal { addressed.insert(name) }
            default: break
            }
        }
        var out: [String: (sent: UInt64, received: UInt64, address: String?)] = [:]
        for (name, b) in bytes where PerfMath.isShownInterface(name, flags: flags[name] ?? 0, hasAddress: addressed.contains(name)) {
            out[name] = (b.sent, b.received, ipv4[name])
        }
        return out
    }

    private func interfaceNames() -> [String: (name: String, isWiFi: Bool)] {
        var names: [String: (name: String, isWiFi: Bool)] = [:]
        for interface in (SCNetworkInterfaceCopyAll() as? [SCNetworkInterface]) ?? [] {
            guard let bsd = SCNetworkInterfaceGetBSDName(interface) as String? else { continue }
            let type = SCNetworkInterfaceGetInterfaceType(interface) as String?
            names[bsd] = ((SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?) ?? bsd, type == (kSCNetworkInterfaceTypeIEEE80211 as String))
        }
        return names
    }

    private func readInfo() -> PerfInfo {
        func int(_ name: String) -> Int? {
            var value: Int32 = 0
            var size = MemoryLayout<Int32>.size
            return sysctlbyname(name, &value, &size, nil, 0) == 0 ? Int(value) : nil
        }
        func text(_ name: String) -> String? {
            var size = 0
            guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
            var bytes = [CChar](repeating: 0, count: size)
            return sysctlbyname(name, &bytes, &size, nil, 0) == 0 ? String(cString: bytes) : nil
        }
        let logical = int("hw.logicalcpu") ?? ProcessInfo.processInfo.activeProcessorCount
        let levels = int("hw.nperflevels") ?? 1
        var reporting: [UInt64] = []
        forEachService("IOAccelerator") { accelerator in
            var id: UInt64 = 0
            if Self.property(accelerator, "PerformanceStatistics") != nil, IORegistryEntryGetRegistryEntryID(accelerator, &id) == KERN_SUCCESS {
                reporting.append(id)
            }
        }
        let devices = MTLCopyAllDevices()
        let device = devices.first { reporting.contains($0.registryID) } ?? devices.first
        var gpuCores: Int?
        forEachService("IOAccelerator") { gpuCores = gpuCores ?? (Self.property($0, "gpu-core-count") as? NSNumber)?.intValue }
        var diskName: String?
        forEachService("IOBlockStorageDriver") { driver in
            guard diskName == nil, Self.isInternal(driver) else { return }
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(driver, kIOServicePlane, &parent) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(parent) }
            let name = (Self.property(parent, "Device Characteristics") as? [String: Any])?["Product Name"] as? String
            diskName = name?.trimmingCharacters(in: .whitespaces).isEmpty == false ? name?.trimmingCharacters(in: .whitespaces) : nil
        }
        var boot = timeval()
        var bootSize = MemoryLayout<timeval>.size
        let booted = sysctlbyname("kern.boottime", &boot, &bootSize, nil, 0) == 0 && boot.tv_sec > 0
        return PerfInfo(chip: text("machdep.cpu.brand_string") ?? "",
                        physicalCores: int("hw.physicalcpu") ?? logical, logicalCores: logical,
                        performanceCores: levels >= 2 ? int("hw.perflevel0.logicalcpu") : nil,
                        efficiencyCores: levels >= 2 ? int("hw.perflevel1.logicalcpu") : nil,
                        coreKinds: levels >= 2 ? PerfMath.coreKinds(deviceTreeCPUs(), count: logical) : [],
                        gpuName: device?.name, gpuCores: gpuCores,
                        gpuMemoryLimit: device.map { $0.recommendedMaxWorkingSetSize }.flatMap { $0 > 0 ? $0 : nil },
                        unifiedMemory: device?.hasUnifiedMemory ?? false, diskName: diskName,
                        volumeName: (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeLocalizedNameKey]))?.volumeLocalizedName,
                        bootTime: booted ? Date(timeIntervalSince1970: TimeInterval(boot.tv_sec)) : nil)
    }

    private func deviceTreeCPUs() -> [(id: Int, cluster: String?)] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [] }
        defer { IOObjectRelease(cpus) }
        var children: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, kIODeviceTreePlane, &children) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(children) }
        var out: [(id: Int, cluster: String?)] = []
        var cpu = IOIteratorNext(children)
        while cpu != 0 {
            if let id = (Self.property(cpu, "logical-cpu-id") as? NSNumber)?.intValue {
                let cluster = (Self.property(cpu, "cluster-type") as? Data).flatMap { String(data: $0.prefix { $0 != 0 }, encoding: .ascii) }
                out.append((id, cluster))
            }
            IOObjectRelease(cpu)
            cpu = IOIteratorNext(children)
        }
        return out
    }

    private func forEachService(_ className: String, _ body: (io_object_t) -> Void) {
        var services: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &services) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(services) }
        var service = IOIteratorNext(services)
        while service != 0 {
            body(service)
            IOObjectRelease(service)
            service = IOIteratorNext(services)
        }
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func isInternal(_ driver: io_object_t) -> Bool {
        var parent: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(driver, kIOServicePlane, &parent) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(parent) }
        let location = (property(parent, "Protocol Characteristics") as? [String: Any])?["Physical Interconnect Location"] as? String
        return location == "Internal"
    }
}
