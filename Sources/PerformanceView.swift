import AppKit
import Charts
import SwiftUI

struct PerformanceView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var sampler = PerformanceSampler()
    @AppStorage("performanceSelection") private var selection = "cpu"
    @AppStorage("performanceEachCore") private var eachCore = false
    @State private var tabShown = false
    @State private var windowVisible = true

    enum Kind { case cpu, memory, gpu, disk, network }

    struct Resource: Identifiable {
        let id: String
        let kind: Kind
        let title: String
        let symbol: String
        let color: Color
        let value: String
    }

    var body: some View {
        let resources = self.resources
        let selected = resources.first { $0.id == selection }
            ?? resources.first { selection.hasPrefix("net") && $0.kind == .network } ?? resources[0]
        HStack(spacing: 0) {
            sidebar(resources, selected: selected)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
                    header(selected)
                    page(selected)
                }
                .padding(FerryUI.pagePadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 560, minHeight: 360)
        .background(WindowVisibility { windowVisible = $0 })
        .onAppear { tabShown = true; updateSampling() }
        .onDisappear { tabShown = false; updateSampling() }
        .onChange(of: windowVisible) { updateSampling() }
    }

    private func updateSampling() {
        if tabShown && windowVisible { sampler.start() } else { sampler.stop() }
    }

    private var latest: PerfSample? { sampler.history.last }

    private var resources: [Resource] {
        let s = latest
        var list = [
            Resource(id: "cpu", kind: .cpu, title: String(localized: "CPU"), symbol: "cpu", color: .blue, value: Self.percent(s?.cpuTotal)),
            Resource(id: "memory", kind: .memory, title: String(localized: "Memory"), symbol: "memorychip", color: .purple,
                     value: s.map { Self.memoryLine($0.memory) } ?? "–"),
        ]
        if s == nil || s?.gpu != nil {
            list.append(Resource(id: "gpu", kind: .gpu, title: String(localized: "GPU"), symbol: "cube.transparent", color: .teal,
                                 value: Self.percent(s?.gpu?.device)))
        }
        list.append(Resource(id: "disk", kind: .disk, title: String(localized: "Disk"), symbol: "internaldrive", color: .green,
                             value: Self.percent(s?.disk.active)))
        for known in sampler.network {
            let now = s?.network.first { $0.id == known.id }
            list.append(Resource(id: "net:" + known.id, kind: .network, title: known.name, symbol: known.isWiFi ? "wifi" : "network", color: .orange,
                                 value: now.map { String(localized: "S: \(Self.bits($0.send))  R: \(Self.bits($0.receive))") } ?? "–"))
        }
        return list
    }

    private func sidebar(_ resources: [Resource], selected: Resource) -> some View {
        List(selection: Binding<String?>(get: { selected.id }, set: { if let id = $0 { selection = id } })) {
            ForEach(resources) { r in
                HStack(spacing: FerryUI.spacing) {
                    IconTile(symbol: r.symbol, tint: r.color, size: 28)
                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                        Text(r.title).font(.headline).lineLimit(1)
                        Text(r.value).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
                .tag(r.id)
            }
        }
        .listStyle(.sidebar)
        .frame(width: 220)
    }

    private func header(_ r: Resource) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: FerryUI.spacing) {
            Text(r.title).font(.largeTitle.weight(.semibold)).lineLimit(1)
            Spacer(minLength: FerryUI.spacing)
            Text(hardware(r)).font(.title3).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
    }

    private func hardware(_ r: Resource) -> String {
        let info = sampler.info
        switch r.kind {
        case .cpu: return info?.chip ?? ""
        case .memory: return latest.map { Self.bytes($0.memory.total) } ?? ""
        case .gpu: return info?.gpuName ?? ""
        case .disk: return info?.diskName ?? ""
        case .network: return String(r.id.dropFirst(4))
        }
    }

    @ViewBuilder
    private func page(_ r: Resource) -> some View {
        switch r.kind {
        case .cpu: cpuPage(r.color)
        case .memory: memoryPage(r.color)
        case .gpu: gpuPage(r.color)
        case .disk: diskPage(r.color)
        case .network: networkPage(String(r.id.dropFirst(4)), r.color)
        }
    }

    private var markers: [PerfMarker] {
        guard let now = latest?.at else { return [] }
        let starts = model.running.compactMap { id -> (name: String, at: Date)? in
            guard let at = model.startedAt[id], let game = model.game(id) else { return nil }
            return (game.name, at)
        }
        return PerfMath.markers(starts, now: now)
    }

    private func points(_ value: (PerfSample) -> Double?) -> [PerfGraph.Point] {
        guard let now = latest?.at else { return [] }
        let runs = PerfMath.runs(sampler.history.map { (x: $0.at.timeIntervalSince(now), y: value($0)) })
        return runs.enumerated().flatMap { i, run in
            PerfMath.trimmed(run, window: Double(PerfMath.window)).map { PerfGraph.Point(x: $0.x, y: $0.y, run: i) }
        }
    }

    private func cpuPage(_ color: Color) -> some View {
        let info = sampler.info
        var details: [(String, String)] = [(String(localized: "Chip"), info?.chip ?? "–")]
        if let p = info?.performanceCores, let e = info?.efficiencyCores {
            details += [(String(localized: "Performance cores"), "\(p)"), (String(localized: "Efficiency cores"), "\(e)")]
        } else {
            details += [(String(localized: "Cores"), info.map { "\($0.physicalCores)" } ?? "–")]
        }
        details += [(String(localized: "Logical processors"), info.map { "\($0.logicalCores)" } ?? "–")]
        return VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
            HStack {
                Spacer()
                Picker("Graph", selection: $eachCore) {
                    Text("Overall").tag(false)
                    Text("Each core").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("One graph for the whole processor, or one for each of its cores")
            }
            if eachCore {
                coreGrid(color)
            } else {
                PerfGraph(title: String(localized: "% Utilization"), top: Self.percent(1), now: Self.percent(latest?.cpuTotal), lines: [.init(id: "cpu", points: points { $0.cpuTotal })],
                          domain: 1, color: color, markers: markers)
            }
            PerfStats(live: [(String(localized: "Utilization"), Self.percent(latest?.cpuTotal)),
                             (String(localized: "Processes"), latest.map { "\($0.processes)" } ?? "–"),
                             (String(localized: "Up time"), info?.bootTime.map { PerfMath.uptime(Date().timeIntervalSince($0)) } ?? "–")],
                      details: details)
        }
    }

    private func coreGrid(_ color: Color) -> some View {
        let kinds = sampler.info?.coreKinds ?? []
        let count = latest?.cpuCores.count ?? sampler.info?.logicalCores ?? 0
        func tint(_ i: Int) -> Color { i < kinds.count && kinds[i] == .efficiency ? .cyan : color }
        return VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
            HStack {
                Text("% Utilization of each core")
                Spacer()
                Text(Self.percent(1))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: FerryUI.controlSpacing)], spacing: FerryUI.controlSpacing) {
                ForEach(0..<count, id: \.self) { i in
                    PerfGraph(title: String(localized: "Core \(i + 1)"), top: Self.percent(latest?.cpuCores[safe: i]), now: Self.percent(latest?.cpuCores[safe: i]),
                              lines: [.init(id: "core\(i)", points: points { $0.cpuCores[safe: i] })], domain: 1, color: tint(i),
                              markers: markers, height: 56, compact: true)
                }
            }
            if !kinds.isEmpty {
                HStack(spacing: FerryUI.headerSpacing) {
                    PerfKey(color: color, text: String(localized: "Performance cores"))
                    PerfKey(color: .cyan, text: String(localized: "Efficiency cores"))
                }
            }
            PerfTimeLabels()
        }
    }

    private func memoryPage(_ color: Color) -> some View {
        let m = latest?.memory
        let gpuMemory = sampler.info?.unifiedMemory == true ? latest?.gpu?.memoryInUse : nil
        func size(_ value: (MemoryReading) -> UInt64) -> String { m.map { Self.bytes(value($0)) } ?? "–" }
        let swap: String = m.map { String(localized: "\(Self.bytes($0.swapUsed)) of \(Self.bytes($0.swapTotal))") } ?? "–"
        var details: [(String, String)] = [(String(localized: "Total"), size(\.total)), (String(localized: "App memory"), size(\.app)),
                                           (String(localized: "Wired"), size(\.wired)), (String(localized: "Swap used"), swap)]
        if let gpuMemory { details.append((String(localized: "Used by graphics"), Self.bytes(gpuMemory))) }
        return VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
            PerfGraph(title: String(localized: "Memory usage"), top: m.map { Self.bytes($0.total) } ?? "", now: size(\.used),
                      lines: [.init(id: "memory", points: points { Double($0.memory.used) })],
                      domain: Double(m?.total ?? ProcessInfo.processInfo.physicalMemory), color: color, markers: markers)
            if let m { MemoryComposition(memory: m, color: color) }
            if let gpuMemory {
                Text("The graphics chip is using \(Self.bytes(gpuMemory)) of this memory. On this Mac the processor and graphics share one memory (unified memory), so games' textures count here too.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PerfStats(live: [(String(localized: "In use"), size(\.used)), (String(localized: "Available"), size(\.available)),
                             (String(localized: "Compressed"), size(\.compressed)), (String(localized: "Cached"), size(\.cached))],
                      details: details)
        }
    }

    private func gpuPage(_ color: Color) -> some View {
        let g = latest?.gpu
        let info = sampler.info
        let parts: [(id: String, title: String, help: String, value: KeyPath<GPUReading, Double?>)] = [
            ("device", String(localized: "Overall"), String(localized: "How much of the time the graphics chip was busy with anything"), \.device),
            ("renderer", String(localized: "Renderer"), String(localized: "Drawing: colouring the pixels of each frame"), \.renderer),
            ("tiler", String(localized: "Tiler"), String(localized: "Shapes: placing each frame's geometry before it's drawn"), \.tiler),
        ].filter { g?[keyPath: $0.value] != nil }
        let memoryTop = Double(info?.unifiedMemory == true ? info?.gpuMemoryLimit ?? ProcessInfo.processInfo.physicalMemory
                                                           : ProcessInfo.processInfo.physicalMemory)
        return VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
            if parts.isEmpty {
                if latest != nil {
                    EmptyState(symbol: "cube.transparent", title: String(localized: "No Figures From the Graphics Chip"),
                               caption: String(localized: "macOS doesn't report how busy this graphics chip is."))
                        .frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
                    HStack(spacing: FerryUI.controlSpacing) {
                        ForEach(parts, id: \.id) { part in
                            PerfGraph(title: part.title, top: Self.percent(g?[keyPath: part.value]), now: Self.percent(g?[keyPath: part.value]),
                                      lines: [.init(id: part.id, points: points { $0.gpu?[keyPath: part.value] })], domain: 1, color: color,
                                      markers: markers, height: 110, compact: true)
                                .help(part.help)
                        }
                    }
                    PerfTimeLabels()
                }
            }
            if g?.memoryInUse != nil {
                PerfGraph(title: String(localized: "GPU memory"), top: Self.bytes(UInt64(memoryTop)), now: g?.memoryInUse.map(Self.bytes) ?? "–",
                          lines: [.init(id: "gpuMemory", points: points { $0.gpu?.memoryInUse.map(Double.init) })],
                          domain: memoryTop, color: color, markers: markers, height: 110)
            }
            PerfStats(live: [(String(localized: "Utilization"), Self.percent(g?.device)),
                             (String(localized: "GPU memory"), g?.memoryInUse.map(Self.bytes) ?? "–")],
                      details: [(String(localized: "Graphics chip"), info?.gpuName ?? "–"),
                                (String(localized: "Cores"), info?.gpuCores.map { "\($0)" } ?? "–"),
                                (String(localized: "Memory it can use"), info?.gpuMemoryLimit.map(Self.bytes) ?? "–"),
                                (String(localized: "Memory"), info?.unifiedMemory == true ? String(localized: "Shared with the processor")
                                                                                         : String(localized: "Its own"))])
        }
    }

    private func diskPage(_ color: Color) -> some View {
        let d = latest?.disk
        let fastest = sampler.history.map { max($0.disk.read, $0.disk.write) }.max() ?? 0
        let top = PerfMath.niceTop(fastest, minimum: 1_000_000)
        return VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
            PerfGraph(title: String(localized: "Active time"), top: Self.percent(1), now: Self.percent(d?.active),
                      lines: [.init(id: "active", points: points { $0.disk.active })], domain: 1, color: color, markers: markers, height: 130)
                .help("Active time adds up the time the disk spent on each request, so several at once can read 100% while the disk still has room.")
            PerfGraph(title: String(localized: "Transfer rate"), top: Self.speed(top),
                      now: d.map { String(localized: "\(String(localized: "Read")): \(Self.speed($0.read))") + ", "
                          + String(localized: "\(String(localized: "Write")): \(Self.speed($0.write))") } ?? "–",
                      lines: [.init(id: "read", points: points { $0.disk.read }),
                              .init(id: "write", points: points { $0.disk.write }, dashed: true, filled: false)],
                      domain: top, color: color, markers: markers, height: 130)
            HStack(spacing: FerryUI.headerSpacing) {
                PerfKey(color: color, text: String(localized: "Read"))
                PerfKey(color: color, text: String(localized: "Write"), dashed: true)
            }
            PerfStats(live: [(String(localized: "Active time"), Self.percent(d?.active)),
                             (String(localized: "Read speed"), d.map { Self.speed($0.read) } ?? "–"),
                             (String(localized: "Write speed"), d.map { Self.speed($0.write) } ?? "–")],
                      details: [(String(localized: "Disk"), sampler.info?.diskName ?? "–"),
                                (String(localized: "Startup volume"), sampler.info?.volumeName ?? "–"),
                                (String(localized: "Capacity"), d?.volumeTotal.map(Self.bytes) ?? "–"),
                                (String(localized: "Available"), d?.volumeFree.map(Self.bytes) ?? "–")])
        }
    }

    private func networkPage(_ id: String, _ color: Color) -> some View {
        let known = sampler.network.first { $0.id == id }, n = latest?.network.first { $0.id == id }
        let fastest = sampler.history.flatMap { $0.network.filter { $0.id == id }.map { max($0.send, $0.receive) } }.max() ?? 0
        let scale = PerfMath.networkScale(maxBytesPerSecond: fastest)
        let top = scale.top * PerfMath.bitsPerSecond(unit: scale.unit) / 8
        func reading(_ value: KeyPath<NetworkReading, Double>) -> [PerfGraph.Point] {
            points { $0.network.first { $0.id == id }?[keyPath: value] }
        }
        return VStack(alignment: .leading, spacing: FerryUI.headerSpacing) {
            PerfGraph(title: String(localized: "Throughput"), top: Self.bits(top),
                      now: n.map { String(localized: "\(String(localized: "Receive")): \(Self.bits($0.receive))") + ", "
                          + String(localized: "\(String(localized: "Send")): \(Self.bits($0.send))") } ?? "–",
                      lines: [.init(id: "receive", points: reading(\.receive)),
                              .init(id: "send", points: reading(\.send), dashed: true, filled: false)],
                      domain: top, color: color, markers: markers, smooth: true)
            HStack(spacing: FerryUI.headerSpacing) {
                PerfKey(color: color, text: String(localized: "Receive"))
                PerfKey(color: color, text: String(localized: "Send"), dashed: true)
            }
            PerfStats(live: [(String(localized: "Send"), n.map { Self.bits($0.send) } ?? "–"),
                             (String(localized: "Receive"), n.map { Self.bits($0.receive) } ?? "–")],
                      details: [(String(localized: "Connection"), known?.name ?? "–"),
                                (String(localized: "Device"), id),
                                (String(localized: "IPv4 address"), known?.address ?? "–")])
        }
    }

    static func percent(_ value: Double?) -> String { value.map { String(format: "%.0f%%", $0 * 100) } ?? "–" }

    static func bytes(_ value: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .memory) }

    static func speed(_ bytesPerSecond: Double) -> String {
        String(localized: "\(ByteCountFormatter.string(fromByteCount: Int64(max(0, bytesPerSecond)), countStyle: .file))/s")
    }

    static func bits(_ bytesPerSecond: Double) -> String {
        let rate = PerfMath.bitRate(bytesPerSecond)
        let n = rate.value.formatted(.number.precision(.fractionLength(rate.value < 10 && rate.value > 0 ? 1 : 0)))
        switch rate.unit {
        case "Gbps": return String(localized: "\(n) Gbps")
        case "Mbps": return String(localized: "\(n) Mbps")
        default: return String(localized: "\(n) Kbps")
        }
    }

    static func memoryLine(_ m: MemoryReading) -> String {
        func gb(_ v: UInt64) -> String { (Double(v) / 1_073_741_824).formatted(.number.precision(.fractionLength(1))) }
        return String(localized: "\(gb(m.used))/\(gb(m.total)) GB (\(percent(m.usedFraction)))")
    }
}

struct PerfGraph: View {
    struct Point: Identifiable {
        let x: Double
        let y: Double
        var run = 0
        var id: Double { x }
    }
    struct Line: Identifiable {
        let id: String
        let points: [Point]
        var dashed = false
        var filled = true
    }

    let title: String
    let top: String
    let now: String
    let lines: [Line]
    let domain: Double
    let color: Color
    var markers: [PerfMarker] = []
    var height: CGFloat = 170
    var compact = false
    var smooth = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: FerryUI.smallSpacing) {
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                Text(top).monospacedDigit().lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .environment(\.layoutDirection, .leftToRight)
            Group {
                chart.frame(height: height)
                if !compact { PerfTimeLabels() }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var chart: some View {
        let time = String(localized: "Seconds")
        let grid = compact ? 4 : 10
        let fill = LinearGradient(colors: [color.opacity(0.4), color.opacity(0.05)], startPoint: .top, endPoint: .bottom)
        return Chart {
            ForEach(lines) { line in
                ForEach(line.points) { p in
                    if line.filled {
                        AreaMark(x: .value(time, p.x), y: .value(title, p.y), series: .value(title, "\(line.id) \(p.run)"), stacking: .unstacked)
                            .foregroundStyle(fill)
                            .interpolationMethod(smooth ? .monotone : .linear)
                    }
                    LineMark(x: .value(time, p.x), y: .value(title, p.y), series: .value(title, "\(line.id) \(p.run)"))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: compact ? 1 : 1.5, dash: line.dashed ? [5, 3] : []))
                        .interpolationMethod(smooth ? .monotone : .linear)
                }
            }
            ForEach(markers) { m in
                RuleMark(x: .value(time, -m.secondsAgo))
                    .foregroundStyle(Color.primary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .trailing, alignment: .top, spacing: 4,
                                overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))) {
                        if !compact {
                            Label(m.name, systemImage: "gamecontroller").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
            }
        }
        .chartXScale(domain: -Double(PerfMath.window)...0)
        .chartYScale(domain: 0...max(domain, 1e-9))
        .chartXAxis {
            AxisMarks(values: stride(from: -Double(PerfMath.window), through: 0, by: Double(PerfMath.window) / Double(grid)).map { $0 }) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(color.opacity(0.2))
            }
        }
        .chartYAxis {
            AxisMarks(values: (0...grid).map { domain * Double($0) / Double(grid) }) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(color.opacity(0.2))
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot.background(color.opacity(0.04)).border(color.opacity(0.6), width: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(now)
    }
}

struct PerfTimeLabels: View {
    var body: some View {
        HStack {
            Text("60 seconds")
            Spacer()
            Text(verbatim: "0")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

struct PerfKey: View {
    let color: Color
    let text: String
    var dashed = false

    var body: some View {
        HStack(spacing: FerryUI.smallSpacing) {
            Path { p in
                p.move(to: CGPoint(x: 0, y: 1.5))
                p.addLine(to: CGPoint(x: 18, y: 1.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: dashed ? 1.5 : 3, dash: dashed ? [4, 2] : []))
            .frame(width: 18, height: 3)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PerfStats: View {
    let live: [(String, String)]
    let details: [(String, String)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: FerryUI.spacing) {
                liveCard
                detailCard
            }
            VStack(alignment: .leading, spacing: FerryUI.spacing) {
                liveCard
                detailCard
            }
        }
    }

    private var liveCard: some View {
        Card {
            Grid(alignment: .leading, horizontalSpacing: FerryUI.pagePadding, verticalSpacing: FerryUI.spacing) {
                ForEach(Array(stride(from: 0, to: live.count, by: 2)), id: \.self) { i in
                    GridRow {
                        value(live[i])
                        if i + 1 < live.count { value(live[i + 1]) }
                    }
                }
            }
            .padding(FerryUI.padding)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func value(_ pair: (String, String)) -> some View {
        VStack(alignment: .leading, spacing: FerryUI.textGap) {
            Text(pair.0).font(.caption).foregroundStyle(.secondary)
            Text(pair.1).font(.title2.weight(.medium)).monospacedDigit().lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var detailCard: some View {
        Card {
            ForEach(Array(details.enumerated()), id: \.offset) { i, pair in
                if i > 0 { CardDivider(inset: FerryUI.rowHorizontal) }
                CardRow {
                    Text(pair.0).foregroundStyle(.secondary)
                    Spacer(minLength: FerryUI.controlSpacing)
                    Text(pair.1).multilineTextAlignment(.trailing).textSelection(.enabled)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct MemoryComposition: View {
    let memory: MemoryReading
    let color: Color

    private var parts: [(String, UInt64, Double)] {
        [(String(localized: "Apps and macOS"), memory.app + memory.wired, 0.85),
         (String(localized: "Compressed"), memory.compressed, 0.55),
         (String(localized: "Cached"), memory.cached, 0.28),
         (String(localized: "Free"), memory.free, 0)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FerryUI.smallSpacing) {
            HStack(spacing: FerryUI.smallSpacing) {
                Text("Memory composition").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: FerryUI.controlSpacing)
                if let pressure = memory.pressure {
                    Text("Memory pressure").font(.caption).foregroundStyle(.secondary)
                    switch pressure {
                    case .normal: Badge(String(localized: "Normal"), kind: .ok)
                    case .warning: Badge(String(localized: "Elevated"), kind: .attention)
                    case .critical: Badge(String(localized: "High"), kind: .problem)
                    }
                }
            }
            .help("Memory pressure is how hard macOS is working to find room: green is fine; orange or red means games will stutter as memory is compressed or moved to disk.")
            GeometryReader { geo in
                HStack(spacing: 1) {
                    ForEach(parts, id: \.0) { part in
                        Rectangle()
                            .fill(part.2 > 0 ? color.opacity(part.2) : Color.clear)
                            .frame(width: max(0, geo.size.width * Double(part.1) / Double(max(1, memory.total)) - 1))
                    }
                }
            }
            .frame(height: 22)
            .background(color.opacity(0.04))
            .border(color.opacity(0.6), width: 1)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            FlowRow(spacing: FerryUI.headerSpacing) {
                ForEach(parts, id: \.0) { part in
                    HStack(spacing: FerryUI.smallSpacing) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(part.2 > 0 ? color.opacity(part.2) : Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(color.opacity(0.6), lineWidth: part.2 > 0 ? 0 : 1))
                            .frame(width: 10, height: 10)
                        Text("\(part.0) \(PerformanceView.bytes(part.1))").font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

struct WindowVisibility: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> VisibilityView {
        let view = VisibilityView()
        view.changed = changed
        return view
    }

    func updateNSView(_ view: VisibilityView, context: Context) { view.changed = changed }

    final class VisibilityView: NSView {
        var changed: ((Bool) -> Void)?
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard let window else { return }
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window,
                                                              queue: .main) { [weak self] _ in self?.report() }
            DispatchQueue.main.async { [weak self] in self?.report() }
        }

        private func report() {
            guard let window else { return }
            changed?(window.occlusionState.contains(.visible))
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}
