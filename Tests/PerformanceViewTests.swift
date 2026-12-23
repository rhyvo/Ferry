import Foundation

func runPerformanceViewTests() {
    let view = repoText("Sources/PerformanceView.swift")
    let code = unindented(view)
    let sampler = repoText("Sources/PerformanceSampler.swift")
    check(!view.isEmpty && !sampler.isEmpty, "read PerformanceView.swift and PerformanceSampler.swift")

    let sidebar = view.components(separatedBy: "private func sidebar(").dropFirst().first?.components(separatedBy: "private func header(").first ?? ""
    check(!sidebar.isEmpty && !["Chart", "PerfGraph", "points", "Path", "Canvas", "Shape", "history", "sampler."].contains { sidebar.contains($0) }
          && unindented(sidebar).contains("IconTile(symbol: r.symbol, tint: r.color, size: 28)")
          && unindented(sidebar).contains("Text(r.title).font(.headline).lineLimit(1)\nText(r.value)"),
          "sidebar rows: icon, name and value, no mini graphs")
    check(code.components(separatedBy: "page(selected)").count == 2 && code.contains("switch r.kind {\ncase .cpu: cpuPage(r.color)"),
          "only the selected resource's graphs are drawn")

    check(code.contains(".background(WindowVisibility { windowVisible = $0 })\n.onAppear { tabShown = true; updateSampling() }\n.onDisappear { tabShown = false; updateSampling() }\n.onChange(of: windowVisible) { updateSampling() }")
          && code.contains("if tabShown && windowVisible { sampler.start() } else { sampler.stop() }")
          && view.components(separatedBy: "sampler.start()").count == 2 && code.contains("@StateObject private var sampler = PerformanceSampler()")
          && code.contains("NSWindow.didChangeOcclusionStateNotification") && code.contains("changed?(window.occlusionState.contains(.visible))"),
          "the sampler runs only while the tab can be seen")
    check(sampler.contains("func start() {\n        guard timer == nil else { return }\n        history = []")
          && sampler.contains("if PerfMath.isGap(seconds: seconds) {"), "readings start afresh after a pause or sleep")
    check(code.contains("for known in sampler.network {") && code.contains("let now = s?.network.first { $0.id == known.id }") && code.contains("value: now.map { String(localized: \"S: ")
          && code.contains("let known = sampler.network.first { $0.id == id }, n = latest?.network.first { $0.id == id }")
          && unindented(sampler).contains("self.network = rows\nself.history = ") && sampler.contains("self?.networkHistory.pause()")
          && !sampler.contains("network = []\n        history"), "network rows kept until the first new reading")
    check(code.contains("let runs = PerfMath.runs(sampler.history.map { (x: $0.at.timeIntervalSince(now), y: value($0)) })")
          && code.contains("PerfMath.trimmed(run, window: Double(PerfMath.window)).map { PerfGraph.Point(x: $0.x, y: $0.y, run: i) }")
          && code.components(separatedBy: "series: .value(title, \"\\(line.id) \\(p.run)\")").count == 3
          && sampler.contains("func most(_ a: Double?, _ b: Double?) -> Double? { a.map { max($0, b ?? 0) } ?? b }"),
          "graphs: only the last 60 seconds, missing readings left out")
    check(code.contains(".accessibilityElement(children: .ignore)\n.accessibilityLabel(title)\n.accessibilityValue(now)")
          && code.components(separatedBy: "PerfGraph(title:").dropFirst().allSatisfy { $0.prefix(300).contains("now: ") },
          "graphs speak their reading now")
    check(sampler.contains("NET_RT_IFLIST2") && !sampler.contains("if_data.self") && sampler.contains("isDue(last: volume.at, now: now.at, every: 30)")
          && sampler.contains("names.update(now.network.map { Array($0.keys) } ?? [], now: now.at, lookUp: interfaceNames)")
          && sampler.contains("!PerfMath.isLinkLocalIPv4(") && sampler.contains("MTLCopyAllDevices()") && !sampler.contains("MTLCreateSystemDefaultDevice"),
          "sampler: 64-bit network, free space every 30 s, names cached, no self-assigned address, no GPU switch")
    check(sampler.contains("DispatchSource.makeTimerSource(queue: queue)") && sampler.contains("repeating: 1,")
          && sampler.contains("DispatchQueue.main.async {") && sampler.contains("PerfMath.appending(self.history, sample, limit: PerfMath.window + 2)"),
          "once a second off the main thread, published on the main thread, 60 kept")

    check(code.contains("PerfGraph(title: String(localized: \"% Utilization\"), top: Self.percent(1), now: Self.percent(latest?.cpuTotal), lines: [.init(id: \"cpu\", points: points { $0.cpuTotal })],\ndomain: 1,"),
          "CPU: % Utilization on a fixed 0–100% scale")
    check(code.contains("if eachCore {\ncoreGrid(color)\n} else {") && code.contains("i < kinds.count && kinds[i] == .efficiency ? .cyan : color"),
          "CPU: a graph per core only when chosen, tinted by core kind")
    check(code.contains("domain: Double(m?.total ?? ProcessInfo.processInfo.physicalMemory)") && code.contains("if let m { MemoryComposition(memory: m, color: color) }")
          && code.contains("case .critical: Badge(String(localized: \"High\"), kind: .problem)"),
          "Memory: a scale of the whole memory, the composition bar and the pressure's colour")
    check(code.contains("].filter { g?[keyPath: $0.value] != nil }") && code.contains("HStack(spacing: FerryUI.controlSpacing) {\nForEach(parts, id: \\.id) { part in")
          && code.contains("if g?.memoryInUse != nil {\nPerfGraph(title: String(localized: \"GPU memory\")")
          && code.contains("if parts.isEmpty {\nif latest != nil {\nEmptyState(symbol: \"cube.transparent\"")
          && code.contains("let memoryTop = Double(info?.unifiedMemory == true ? info?.gpuMemoryLimit ?? ProcessInfo.processInfo.physicalMemory"),
          "GPU: small graphs side by side for the parts macOS reports (none: a note, not an empty row), then GPU memory")
    check(code.contains("PerfGraph(title: String(localized: \"Active time\"), top: Self.percent(1)")
          && code.contains(".help(\"Active time adds up the time the disk spent on each request")
          && code.contains(".init(id: \"write\", points: points { $0.disk.write }, dashed: true, filled: false)"),
          "Disk: Active time 0–100%, transfer rate with write dashed")
    check(code.contains("let scale = PerfMath.networkScale(maxBytesPerSecond: fastest)")
          && code.contains(".init(id: \"send\", points: reading(\\.send), dashed: true, filled: false)") && code.contains("smooth: true)"),
          "Network: throughput with send dashed on an axis that grows with the traffic")
    check(code.contains(".chartXScale(domain: -Double(PerfMath.window)...0)") && code.contains("Text(\"60 seconds\")\nSpacer()\nText(verbatim: \"0\")")
          && code.contains("RuleMark(x: .value(time, -m.secondsAgo))") && code.contains("return PerfMath.markers(starts, now: now)")
          && code.contains("guard let at = model.startedAt[id], let game = model.game(id) else { return nil }"),
          "graphs: 60 seconds right to left, time labels, the game marker from AppModel.startedAt")

    for text in [view, sampler] {
        for word in ["SMC", "IOReport", "powermetrics", "sudo", "Authorization", "dlopen", "PrivateFrameworks", "hw.cpufrequency", "Temperature"] {
            check(!text.contains(word), "Performance reads nothing that needs administrator rights or a private framework: \(word)")
        }
    }
}
