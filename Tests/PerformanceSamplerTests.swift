import Foundation

func runPerformanceSamplerTests() {
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }
    let recorded = (try? JSONSerialization.jsonObject(with: Data(repoText("Tests/Fixtures/perf-samples.json").utf8))) as? [String: Any] ?? [:]
    check(!recorded.isEmpty, "read Tests/Fixtures/perf-samples.json")

    let cpu = recorded["cpu"] as? [String: [[UInt32]]] ?? [:]
    let usage = PerfMath.cpuUsage(previous: cpu["previous"] ?? [], current: cpu["current"] ?? [])
    check(usage.cores.count == 6 && near(usage.cores[0], 11.0 / 102) && near(usage.cores[1], 6.0 / 99) && near(usage.cores[3], 1.0 / 101)
          && usage.cores[4] == 0 && usage.cores[5] == 0, "cpu: each core from recorded ticks")
    check(near(usage.total, 21.0 / 604), "cpu: the whole processor, weighted by ticks")
    let wrapped = PerfMath.cpuUsage(previous: [[UInt32.max - 1, 0, 0, 0]], current: [[3, 0, 2, 0]])
    check(near(wrapped.total, 5.0 / 7), "cpu: a tick counter that wrapped around still counts")
    let changed = PerfMath.cpuUsage(previous: [[1, 1, 1, 0]], current: [[2, 2, 2, 0], [1, 1, 1, 0]])
    check(changed.total == 0 && changed.cores == [0, 0], "cpu: a different number of cores gives 0, not nonsense")
    check(PerfMath.cpuUsage(previous: [[5, 5, 5, 0]], current: [[5, 5, 5, 0]]).total == 0, "cpu: no ticks gives 0")

    check(PerfMath.rate(previous: 100, current: 300, seconds: 2) == 100, "rate: bytes a second")
    check(PerfMath.rate(previous: 300, current: 100, seconds: 1) == 0, "rate: counter went back → 0")
    check(PerfMath.rate(previous: 0, current: 100, seconds: 0) == 0, "rate: no time → 0")

    let page: UInt64 = 16384
    let m = PerfMath.memoryComposition(total: 524_288 * page, pageSize: page, internalPages: 200_000, purgeablePages: 10_000, wiredPages: 80_000,
                                       compressedPages: 50_000, externalPages: 90_000, swapUsed: 1 << 30, swapTotal: 3 << 30, pressureLevel: 2)
    check(m.app == 190_000 * page && m.wired == 80_000 * page && m.compressed == 50_000 * page && m.used == 320_000 * page,
          "memory: app (anonymous less purgeable), wired and compressed make up used")
    check(m.cached == 100_000 * page && m.free == 104_288 * page && m.available == 204_288 * page, "memory: cached and free")
    check(m.pressure == .warning && m.swapUsed == 1 << 30 && near(m.usedFraction, 320_000.0 / 524_288), "memory: pressure, swap, share used")
    check(PerfMath.memoryComposition(total: 10 * page, pageSize: page, internalPages: 9, purgeablePages: 0, wiredPages: 3, compressedPages: 0,
                                     externalPages: 5, swapUsed: 0, swapTotal: 0, pressureLevel: nil).free == 0,
          "memory: free never goes below 0")
    check(PerfMath.memoryComposition(total: 0, pageSize: page, internalPages: 0, purgeablePages: 0, wiredPages: 0, compressedPages: 0,
                                     externalPages: 0, swapUsed: 0, swapTotal: 0, pressureLevel: 4).pressure == .critical, "memory: critical pressure")

    let gpu = PerfMath.gpuReading(recorded["gpu"] as? [String: Any] ?? [:])
    check(gpu == GPUReading(device: 0, renderer: 0, tiler: 0, memoryInUse: 398_540_800), "gpu: the recorded Apple-silicon dictionary")
    let intel = PerfMath.gpuReading(["Device Utilization %": 37, "vramFreeBytes": 1])
    check(intel?.device == 0.37 && intel?.renderer == nil && intel?.tiler == nil && intel?.memoryInUse == nil,
          "gpu: only what's reported (an Intel Mac's chip without renderer or tiler)")
    check(PerfMath.gpuReading(["Device Utilization %": 140])?.device == 1, "gpu: never above 100%")
    check(PerfMath.gpuReading(["recoveryCount": 0]) == nil, "gpu: no figures → no reading")

    func message<T>(_ value: T) -> [UInt8] { withUnsafeBytes(of: value) { Array($0) } }
    var info = if_msghdr2()
    info.ifm_msglen = UInt16(MemoryLayout<if_msghdr2>.size)
    info.ifm_type = UInt8(RTM_IFINFO2)
    info.ifm_index = 7
    info.ifm_data.ifi_ibytes = 6_000_000_000
    info.ifm_data.ifi_obytes = 4_294_967_296 + 1_000
    var other = if_msghdr()
    other.ifm_msglen = UInt16(MemoryLayout<if_msghdr>.size)
    other.ifm_type = UInt8(RTM_IFINFO)
    other.ifm_index = 3
    var second = info
    second.ifm_index = 9
    second.ifm_data.ifi_ibytes = 12
    let counters = PerfMath.interfaceBytes(message(other) + message(info) + message(second))
    check(counters.count == 2 && counters[7]?.received == 6_000_000_000 && counters[7]?.sent == 4_294_968_296 && counters[9]?.received == 12,
          "network: 64-bit counters by interface, past 4 GiB, other messages skipped")
    check(PerfMath.interfaceBytes(Array(message(info).prefix(40))).isEmpty && PerfMath.interfaceBytes([]).isEmpty,
          "network: a short buffer reads nothing")
    func list(_ sizes: [Int], failing error: Int32 = ENOMEM) -> (result: [UInt8]?, calls: Int, room: [Int]) {
        var calls = 0, room: [Int] = []
        let result = PerfMath.growingList { buffer, length in
            let real = sizes[min(calls, sizes.count - 1)]
            calls += 1
            guard let buffer else { length = real; return 0 }
            room.append(length)
            guard length >= real else { return error }
            buffer.storeBytes(of: 7, as: UInt8.self)
            length = real
            return 0
        }
        return (result, calls, room)
    }
    let grown = list([1000, 4000])
    check(grown.result?.count == 4000 && grown.result?.first == 7 && grown.calls == 2 && grown.room[0] >= 4096, "network: room for a list that grows")
    let again = list([1000, 100_000])
    check(again.result?.count == 100_000 && again.calls == 4, "network: one more try when the list outgrew its room")
    check(list([1000, 100_000, 1000, 100_000]).calls == 4 && list([1000, 100_000, 1000, 100_000]).result == nil, "network: one more try only")
    check(list([1000, 100_000], failing: EPERM).calls == 2 && list([0]).result == nil, "network: another error isn't tried again")

    let start = Date(timeIntervalSince1970: 1000)
    func en0(_ sent: UInt64, _ received: UInt64) -> NetworkHistory.Bytes { ["en0": (sent, received, "10.0.0.2")] }
    let plain: (String) -> (name: String, isWiFi: Bool) = { ($0 == "en0" ? "Wi-Fi" : $0, $0 == "en0") }
    var net = NetworkHistory()
    check(net.reading(en0(100, 100), at: start, name: plain).isEmpty, "network: no rows without two readings")
    let first = net.reading(en0(300, 1100), at: start + 1, name: plain)
    check(first == [NetworkReading(id: "en0", name: "Wi-Fi", isWiFi: true, send: 200, receive: 1000, address: "10.0.0.2")], "network: speeds between readings")
    check(net.reading(nil, at: start + 2, name: plain).isEmpty && net.rows == first, "network: a failed reading has no speeds, the rows stay")
    check(net.reading(en0(700, 3100), at: start + 3, name: plain).map(\.receive) == [1000], "network: the speed since the last reading there was")
    let before = net.rows
    net.pause()
    check(net.reading(en0(9000, 9000), at: start + 4, name: plain).isEmpty && net.rows == before, "network: rows kept after a pause, no old speeds")
    check(net.reading(en0(9100, 9200), at: start + 5, name: plain).map(\.receive) == [200], "network: new speeds from the second reading")
    check(net.reading(en0(99_100, 99_200), at: start + 500, name: plain).isEmpty && net.rows.map(\.id) == ["en0"], "network: rows kept after sleep, no old speeds")
    check(net.reading([:], at: start + 501, name: plain).isEmpty && net.rows.isEmpty, "network: rows gone once the connection is")
    _ = net.reading(en0(0, 0), at: start + 502, name: plain); _ = net.reading(en0(0, 500), at: start + 503, name: plain)
    check((4...30).allSatisfy { net.reading(nil, at: start + 500 + Double($0), name: plain).isEmpty } && net.rows.map(\.id) == ["en0"],
          "network: no flat line while readings keep failing")
    let runs = PerfMath.runs([(x: -5, y: 1), (x: -4, y: 2), (x: -3, y: nil), (x: -2, y: nil), (x: -1, y: 3), (x: 0, y: nil)])
    check(runs.map { $0.map(\.x) } == [[-5, -4], [-1]] && PerfMath.runs([(x: 0, y: nil)]).isEmpty, "graph: a gap where readings are missing")

    var known: [String: (name: String, isWiFi: Bool)] = ["en0": ("Wi-Fi", true)], asked = 0
    var names = InterfaceNames()
    func update(_ ids: [String], _ after: Double) { names.update(ids, now: start + after) { asked += 1; return known } }
    update(["en0"], 0); update(["en0"], 1)
    check(asked == 1 && names["en0"].name == "Wi-Fi" && names["en0"].isWiFi, "network: names asked for once")
    update(["en0", "en7"], 2); update(["en0", "en7"], 3)
    check(asked == 2 && names["en7"].name == "en7", "network: an unnamed one keeps its BSD name")
    known["en7"] = ("USB LAN", false)
    update(["en0", "en7"], 12); update(["en0", "en7"], 13)
    check(asked == 3 && names["en7"].name == "USB LAN", "network: and gets its name on a later reading")
    update(["en0", "bridge100"], 14)
    check(asked == 4, "network: a new connection is asked for at once")

    check(PerfMath.rate(previous: 4_294_000_000, current: 4_332_000_000, seconds: 1) == 38_000_000, "rate: past 4 GiB is a speed")
    check(PerfMath.isLinkLocalIPv4("169.254.12.3") && !PerfMath.isLinkLocalIPv4("10.0.0.2") && !PerfMath.isLinkLocalIPv4("192.169.254.1"),
          "network: a self-assigned address isn't a connection")

    let t0 = Date()
    check(PerfMath.isDue(last: nil, now: t0, every: 30) && !PerfMath.isDue(last: t0, now: t0.addingTimeInterval(29), every: 30)
          && PerfMath.isDue(last: t0, now: t0.addingTimeInterval(30), every: 30), "free space read every 30 seconds")
    check(!PerfMath.isGap(seconds: 1.1) && PerfMath.isGap(seconds: 3.5) && PerfMath.isGap(seconds: 3_600), "a gap after sleep")

    let disk = PerfMath.diskCounters(recorded["disk"] as? [String: Any] ?? [:])
    check(disk?.read == 7_726_523_916_288 && disk?.written == 1_897_527_271_424 && disk?.busy == 96_794_873_334_642 + 8_075_921_398_421,
          "disk: the recorded Statistics")
    check(PerfMath.diskCounters(["Operations (Read)": 1]) == nil, "disk: no byte counts → nothing")

    func scale(_ bytes: Double) -> String { let s = PerfMath.networkScale(maxBytesPerSecond: bytes); return "\(s.top) \(s.unit)" }
    check(scale(0) == "10.0 Kbps" && scale(1_000) == "10.0 Kbps", "network: at least 10 Kbps")
    check(scale(15_000) == "200.0 Kbps" && scale(50_000) == "500.0 Kbps", "network: Kbps steps")
    check(scale(125_000) == "1.0 Mbps" && scale(300_000) == "5.0 Mbps", "network: Mbps once it's faster")
    check(scale(100_000_000) == "1.0 Gbps" && scale(300_000_000) == "5.0 Gbps", "network: Gbps")
    check(PerfMath.bitsPerSecond(unit: "Mbps") == 1e6 && PerfMath.bitRate(300_000).unit == "Mbps" && near(PerfMath.bitRate(300_000).value, 2.4),
          "network: speeds in bits")
    check(PerfMath.niceTop(3.2e6, minimum: 1e6) == 5e6 && PerfMath.niceTop(0, minimum: 1e6) == 1e6 && PerfMath.niceTop(2e7, minimum: 1e6) == 2e7,
          "the 1, 2, 5 ladder")

    var ring: [Int] = []
    for i in 1...61 { ring = PerfMath.appending(ring, i) }
    check(ring.count == 60 && ring.first == 2 && ring.last == 61, "ring: the last 60 readings")

    let edge = PerfMath.trimmed([(x: -60.6, y: 0.2), (x: -59.6, y: 0.4), (x: 0, y: 0.5)], window: 60)
    check(edge.count == 3 && near(edge[0].x, -60) && near(edge[0].y, 0.32) && near(edge[1].x, -59.6), "graph: starts at the left edge")
    let paused = PerfMath.trimmed([(x: -70, y: 0.2), (x: -59.6, y: 0.4), (x: 0, y: 0.5)], window: 60)
    check(paused.count == 2 && near(paused[0].x, -59.6), "graph: no made-up value across a pause")
    check(PerfMath.trimmed([(x: -61, y: 1)], window: 60).isEmpty, "graph: nothing inside the window, nothing shown")

    let now = Date()
    let marks = PerfMath.markers([("A", now.addingTimeInterval(-30)), ("Old", now.addingTimeInterval(-90)), ("Later", now.addingTimeInterval(5)),
                                  ("B", now.addingTimeInterval(-5))], now: now)
    check(marks.map(\.name) == ["A", "B"] && near(marks[0].secondsAgo, 30) && near(marks[1].secondsAgo, 5), "markers: inside the window only")

    check(PerfMath.uptime(93_784) == "1:02:03:04" && PerfMath.uptime(-5) == "0:00:00:00", "up time as days:hours:minutes:seconds")
    check(PerfMath.coreKinds([(0, "E"), (1, "E"), (2, "P"), (3, "P")], count: 4) == [.efficiency, .efficiency, .performance, .performance],
          "core kinds from the device tree")
    check(PerfMath.coreKinds([(0, "E"), (1, nil)], count: 2).isEmpty && PerfMath.coreKinds([(0, "P")], count: 2).isEmpty,
          "core kinds: none unless every core says")
    let up = Int32(IFF_UP | IFF_RUNNING)
    check(PerfMath.isShownInterface("en0", flags: up, hasAddress: true) && PerfMath.isShownInterface("bridge0", flags: up, hasAddress: true),
          "network: Wi-Fi, Ethernet and bridges with an address")
    check(!PerfMath.isShownInterface("en1", flags: up, hasAddress: false) && !PerfMath.isShownInterface("en5", flags: Int32(IFF_UP), hasAddress: true)
          && !PerfMath.isShownInterface("lo0", flags: up, hasAddress: true) && !PerfMath.isShownInterface("awdl0", flags: up, hasAddress: true),
          "network: not unplugged ports, loopback or AirDrop's link")
}
