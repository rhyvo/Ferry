import Foundation

private func ctx(version: String? = "v0.7.0", mac: Int = 27, engine: EngineID = .mach9, _ edit: (inout GameSettings) -> Void = { _ in }) -> SettingContext {
    var c = SettingContext.test(engine: engine, graphics: .dx9)
    c.mach9Version = version
    c.macOSMajor = mac
    edit(&c.settings)
    return c
}

func runMach9D3D8Tests() {
    let ownRows: Set<String> = ["fpsLimit", "vsync", "arguments", "extraEnv"]
    if let views = try? String(contentsOfFile: "Sources/GameSettingsView.swift", encoding: .utf8) {
        for entry in SettingsCatalog.all {
            let row = ownRows.contains(entry.key) ? "\"\(entry.key)\"" : "SettingRow(\"\(entry.key)\", context: c"
            check(views.contains(row), "the settings window draws \(entry.key) (\(row))")
        }
    } else {
        check(false, "read Sources/GameSettingsView.swift")
    }

    let e = SettingsCatalog.entry("mach9D3D8Metal")!
    check(e.title == "DirectX 8 through Metal", "d3d8 title")
    check(e.info.contains("32-bit") && e.info.contains("turn it off"), "d3d8 info says what it is and how to back out")

    func fields(_ c: SettingContext) -> [String] {
        (SettingsCatalog.mach9D3D8Rule(c.settings, mach9Version: c.mach9Version, macOSMajor: c.macOSMajor).map { [$0] } ?? [])
    }
    check(fields(ctx { $0.mach9D3D8Metal = true }) == ["d3d8=mtld3d"], "on, 0.7.0, Metal: d3d8=mtld3d")
    check(fields(ctx(version: "0.7.1") { $0.mach9D3D8Metal = true }) == ["d3d8=mtld3d"], "newer Mach9 still adds it")
    check(fields(ctx()) == [], "off adds no d3d8 field")
    check(fields(ctx { $0.mach9D3D8Metal = true; $0.mach9Direct3D = "wined3d" }) == [], "WineD3D renderer: no field")
    check(fields(ctx(version: "v0.6.2") { $0.mach9D3D8Metal = true }) == [], "older Mach9: no field")
    check(fields(ctx(version: nil) { $0.mach9D3D8Metal = true }) == [], "unknown Mach9 version: no field")
    check(fields(ctx(version: "v0.6.2", mac: 26) { $0.mach9D3D8Metal = true }) == [], "macOS 26: no field")

    check(e.appliesTo(ctx()) && e.needs(ctx()) == nil, "ready on Mach9 0.7.0 Metal")
    check(e.needs(ctx { $0.mach9Direct3D = "wined3d" }) == "Needs Mach9 renderer set to Metal", "needs Metal")
    check(e.needs(ctx(version: "v0.6.2")) == "Needs Mach9 0.7.0 or later (Settings ▸ Engines ▸ Update)", "needs 0.7.0")
    check(e.needs(ctx(version: nil)) == "Needs Mach9 0.7.0 or later (Settings ▸ Engines ▸ Update)", "needs 0.7.0 when unknown")
    check(e.needs(ctx(version: "v0.6.2", mac: 26)) == "Needs Mach9 0.7.0, which needs macOS 27", "needs macOS 27")
    check(e.appliesTo(ctx(version: "v0.6.2", mac: 26) { $0.mach9Direct3D = "wined3d" }), "never hidden on Mach9")
    check(!e.appliesTo(ctx(engine: .wined3d)) && !e.appliesTo(ctx(engine: .d3dmetal)), "hidden on other engines")
    let reasons: [String?] = [e.needs(ctx { $0.mach9Direct3D = "wined3d" }), e.needs(ctx(version: "v0.6.2")), e.needs(ctx(version: "v0.6.2", mac: 26))]
    for t in reasons {
        check(e.needsTexts.contains(t ?? ""), "needsTexts lists every reason")
    }

    let old = try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8))
    check(old?.mach9D3D8Metal == false, "old settings load as off")
    var on = GameSettings(); on.mach9D3D8Metal = true
    let back = (try? JSONEncoder().encode(on)).flatMap { try? JSONDecoder().decode(GameSettings.self, from: $0) }
    check(back?.mach9D3D8Metal == true, "setting round-trips")

    let line = "d3d8 = wined3d (from /Users/x/mach9/compatdb), env: mtld3d needs d3d9 = mtld3d, using wined3d"
    let found = LogDoctor.diagnose("noise\n" + line + "\nmore", next: nil, engineHasFastSync: true)
    check(found.count == 1 && found[0].id == "d3d8-wined3d" && found[0].fix == .none && found[0].evidence == line, "d3d8 fall-back line recognised")
    check(found.first?.detail.contains("Mach9 renderer set to Metal") == true, "finding explains the need in plain words")
    check(LogDoctor.diagnose("d3d8 = mtld3d (from /x), rule", next: nil, engineHasFastSync: true).isEmpty, "working d3d8 line is no finding")
}
