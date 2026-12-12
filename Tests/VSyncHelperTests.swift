import Foundation

func runVSyncHelperTests() {
    let wine = URL(fileURLWithPath: "/E/Wine Staging.app/Contents/Resources/wine/bin/wine")
    let lib = "Z:\\E\\Wine Staging.app\\Contents\\Resources\\wine\\lib\\wine"
    var asked: [String] = []
    let all: (URL) -> Bool = { asked.append($0.path); return true }
    check(VSyncHelper.wineLib(wine: wine, arch: .x64, exists: all) == lib
          && asked == ["/E/Wine Staging.app/Contents/Resources/wine/lib/wine/x86_64-windows/dxgi.dll"], "wine_lib_64_bit")
    asked = []
    check(VSyncHelper.wineLib(wine: wine, arch: .x86, exists: all) == lib
          && asked == ["/E/Wine Staging.app/Contents/Resources/wine/lib/wine/i386-windows/dxgi.dll"], "wine_lib_32_bit_needs_i386")
    asked = []
    check(VSyncHelper.wineLib(wine: wine, arch: .unknown, exists: all) == lib && asked.first?.contains("/x86_64-windows/") == true,
          "wine_lib_unknown_arch_gets_the_64_bit_helper's")
    check(VSyncHelper.wineLib(wine: nil, arch: .x64, exists: all) == nil, "no_wine_lib_without_wine")
    check(VSyncHelper.wineLib(wine: wine, arch: .x64, exists: { _ in false }) == nil, "no_wine_lib_without_wine's_dxgi")
    let deep = URL(fileURLWithPath: "/" + String(repeating: "d", count: 230) + "/wine/bin/wine")
    check(VSyncHelper.wineLib(wine: deep, arch: .x64, exists: all) == nil, "no_wine_lib_too_long_for_the_helper")
    check(VSyncHelper.wineLibTooLong(wine: deep) && !VSyncHelper.wineLibTooLong(wine: wine) && !VSyncHelper.wineLibTooLong(wine: nil),
          "too_long_is_its_own_reason_not_a_missing_dxgi")
    let edge = URL(fileURLWithPath: "/" + String(repeating: "d", count: 260 - 1 - VSyncHelper.maxTail - "Z:\\".count - "\\wine\\lib\\wine".count) + "/wine/bin/wine")
    check(VSyncHelper.wineLib(wine: edge, arch: .x64, exists: all).map { $0.utf16.count + VSyncHelper.maxTail } == 259,
          "wine_lib_longest_that_fits")
    check(!VSyncHelper.wineLibTooLong(wine: edge), "wine_lib_longest_that_fits_isn't_too_long")

    let root = tempDir()
    make(root, ["wine/bin/wine", "wine/lib/wine/x86_64-windows/dxgi.dll"])
    let bin = root.appendingPathComponent("wine/bin/wine")
    let exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    check(VSyncHelper.wineLib(wine: bin, arch: .x64, exists: exists)
          == "Z:" + root.appendingPathComponent("wine/lib/wine").path.replacingOccurrences(of: "/", with: "\\"), "wine_lib_found_on_disk")
    check(VSyncHelper.wineLib(wine: bin, arch: .x86, exists: exists) == nil, "no_wine_lib_without_i386_windows")
    try? FileManager.default.removeItem(at: root)

    for g in [GraphicsAPI.dx10, .dx11, .dx12, .unknown] {
        for path in [EngineID.wined3d, .auto] {
            check(VSyncHelper.names(path: path, graphics: g, dxgiReady: true) == ["dxgi"], "dxgi_helper_with_wine's_dxgi_\(path)_\(g)")
            check(VSyncHelper.names(path: path, graphics: g, dxgiReady: false).isEmpty, "no_dxgi_helper_without_wine's_dxgi_\(path)_\(g)")
        }
    }
    check(VSyncHelper.names(path: .wined3d, graphics: .dx9, dxgiReady: true).isEmpty, "no_dxgi_helper_for_dx9")
    for g in [GraphicsAPI.dx10, .dx11, .unknown] {
        var looked = false
        check(VSyncHelper.names(path: .d3dmetal, graphics: g, dxgiReady: { looked = true; return false }()) == ["d3d11"] && !looked,
              "d3d11_helper_unchanged_\(g)")
    }
    check(VSyncHelper.names(path: .d3dmetal, graphics: .dx12, dxgiReady: true).isEmpty, "no_d3d11_helper_for_dx12")
    for path in [EngineID.dxvk, .mach9, .mullion, .ferry] {
        check(VSyncHelper.names(path: path, graphics: .dx11, dxgiReady: true).isEmpty
              && VSyncHelper.names(path: path, graphics: .unknown, dxgiReady: true).isEmpty, "no_vsync_helper_on_\(path)")
    }
    let prefix = URL(fileURLWithPath: "/B/bottles/1/windows-staging")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/B/bottles/1/windows-staging/drive_c/Program Files/Notepad++"), prefix: prefix)
          == ["C:\\Program Files\\Notepad++\\dxgi", "Z:\\B\\bottles\\1\\windows-staging\\drive_c\\Program Files\\Notepad++\\dxgi"],
          "dxgi_keys_inside_drive_c")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/B/bottles/1/windows-staging/drive_c"), prefix: prefix)?.first == "C:\\dxgi",
          "dxgi_keys_drive_c_root")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me/Games/My Game, Deluxe=1;x"), prefix: prefix)
          == ["Z:\\Users\\me\\Games\\My Game, Deluxe=1;x\\dxgi"], "dxgi_keys_outside_drive_c_any_ascii")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/B/bottles/1/windows-staging/drive_cx/G"), prefix: prefix)?.count == 1,
          "dxgi_keys_drive_c_lookalike_is_z_only")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me/ゲーム"), prefix: prefix) == nil
          && VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me/a\"b"), prefix: prefix) == nil, "no_dxgi_keys_beyond_plain_ascii")
    for c in "\\*?\"<>|" {
        check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me/a\(c)b/G"), prefix: prefix) == nil, "no_dxgi_keys_with_\(c)")
    }
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me/My: Game"), prefix: prefix) == ["Z:\\Users\\me\\My: Game\\dxgi"], "dxgi_keys_with_a_colon")
    check(VSyncHelper.overrideKeys(folder: URL(fileURLWithPath: "/Users/me//Games/./Old/../G"), prefix: prefix) == ["Z:\\Users\\me\\Games\\G\\dxgi"],
          "dxgi_keys_path_shortened")
    for (path, works) in [("/Users/me/G", true), ("/Users/me/a?b/G", false), ("/Users/me/a?b/../G", true), ("/Users/me/ゲーム", false), ("/Users/me/My: G", true)] {
        let folder = URL(fileURLWithPath: path)
        check(VSyncHelper.folderNameWorks(folder, prefix: prefix) == works && (VSyncHelper.overrideKeys(folder: folder, prefix: prefix) != nil) == works,
              "folder_name_works_\(path)")
    }
    let odd = URL(fileURLWithPath: "/Volumes/ゲーム/1")
    check(VSyncHelper.overrideKeys(folder: odd.appendingPathComponent("drive_c/G"), prefix: odd) == ["C:\\G\\dxgi"]
          && !VSyncHelper.folderNameWorks(odd.appendingPathComponent("drive_c/é"), prefix: odd), "folder_name_below_drive_c_only")
    symlinkedFolderKeys()
    let keys = ["C:\\Program Files\\N\\dxgi", "Z:\\B\\N\\dxgi"]
    let header = "[HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides]"
    let set = ["\"C:\\\\Program Files\\\\N\\\\dxgi\"=\"native,builtin\"", "\"Z:\\\\B\\\\N\\\\dxgi\"=\"native,builtin\""]
    var change = VSyncHelper.registryChange(wanted: keys, others: [], userReg: "")
    check(change.lines == [header] + set + [""] && change.record == keys, "dxgi_registry_written")
    let written = "[Software\\\\Wine\\\\DllOverrides] 1765300000\n#time=1dc6a2b\n" + set.joined(separator: "\n") + "\n"
    change = VSyncHelper.registryChange(wanted: keys, others: keys, userReg: written)
    check(change.lines == nil && change.record == keys, "dxgi_registry_not_rewritten")
    change = VSyncHelper.registryChange(wanted: keys, others: [], userReg: written.replacingOccurrences(of: "\\\\N\\\\", with: "\\\\n\\\\"))
    check(change.lines == nil, "dxgi_registry_check_ignores_case")
    let elsewhere = "[Software\\\\Wine\\\\AppDefaults\\\\n.exe\\\\DllOverrides] 1765300000\n" + set.joined(separator: "\n") + "\n\n"
    let empty = "[Software\\\\Wine\\\\DllOverrides] 1765300000\n#time=1dc6a2b\n\"a\"=\"b\"\n\n"
    for reg in [elsewhere, elsewhere + empty, empty + elsewhere] {
        check(VSyncHelper.registryChange(wanted: keys, others: [], userReg: reg).lines == [header] + set + [""]
              && VSyncHelper.registryChange(wanted: [], others: keys, userReg: reg).lines == nil, "dxgi_registry_only_the_overrides_section_counts")
    }
    check(VSyncHelper.registryChange(wanted: keys, others: [], userReg: elsewhere + written + "\n" + elsewhere).lines == nil,
          "dxgi_registry_section_found_between_others")
    change = VSyncHelper.registryChange(wanted: [], others: keys, userReg: written)
    check(change.lines == [header, "\"C:\\\\Program Files\\\\N\\\\dxgi\"=-", "\"Z:\\\\B\\\\N\\\\dxgi\"=-", ""] && change.record == keys,
          "dxgi_registry_taken_away_without_the_helper")
    change = VSyncHelper.registryChange(wanted: [], others: keys, userReg: "")
    check(change.lines == nil && change.record.isEmpty, "dxgi_registry_forgotten_once_gone")
    let new = ["Z:\\B\\Bin\\dxgi"]
    change = VSyncHelper.registryChange(wanted: new, others: keys + new, userReg: written)
    check(change.lines == [header, "\"Z:\\\\B\\\\Bin\\\\dxgi\"=\"native,builtin\"", "\"C:\\\\Program Files\\\\N\\\\dxgi\"=-", "\"Z:\\\\B\\\\N\\\\dxgi\"=-", ""]
          && change.record == new + keys, "dxgi_registry_old_folder_taken_away")
    change = VSyncHelper.registryChange(wanted: [], others: keys, userReg: written.replacingOccurrences(of: "native,builtin", with: "builtin"))
    check(change.lines == nil, "dxgi_registry_users_own_value_left_alone")

    check(EngineID.ferry.runtime == .ferry && EngineID.wined3d.runtime == .staging, "wine_lib_engine_runtimes")
    check(EngineID.ferry.stagingPath(drawing: .unknown) == .wined3d && EngineID.ferry.stagingPath(drawing: .dx11) == .dxvk,
          "ferry_engine_apps_take_the_wined3d_path")

    let app = repoText("Sources/AppModel.swift")
    check(!app.isEmpty, "read AppModel.swift")
    check(unindented(app).contains(unindented(VSyncHelperPins.env)), "wine_lib_env_lines_pinned")
    check(app.components(separatedBy: "FERRY_WINE_LIB").count == 2 && !app.contains("FERRY_REAL_DXGI"), "wine_lib_set_in_one_place")
    check(app.contains("if [EngineID.wined3d, .dxvk, .auto].contains(path), let lib = wineLib(g, engine: engine) { env[\"FERRY_WINE_LIB\"] = lib }"),
          "wine_lib_on_every_staging_start")
    check(app.contains("g.dxgiRegistryKeys = live.dxgiRegistryKeys") && app.contains("for path in placed where URL(fileURLWithPath: path).deletingLastPathComponent().path != dir.path {"),
          "old_folder_helpers_and_keys_taken_away")
    check(app.contains("{ return helpersShown(g) && vsyncHelperMissing(g) == nil }")
          && app.contains("if !VSyncHelper.folderNameWorks(folder, prefix: prefixURL(g.id, engine.runtime)) { return .folderName }")
          && app.contains("if runtimes.info[engine.runtime] != nil && wineLib(g, engine: engine) == nil {\n            return VSyncHelper.wineLibTooLong(wine: runtimes.wine(for: engine.runtime, arch: g.arch)) ? .enginePath : .wineDXGI\n        }"),
          "frame_limiter_on_wined3d_needs_the_helper")
    if let start = app.range(of: "func vsyncHelperMissing(_ g: Game) -> VSyncHelper.Missing? {"),
       let end = app.range(of: "\n    }\n", range: start.upperBound..<app.endIndex) {
        let body = String(app[start.upperBound..<end.lowerBound])
        let shown = app.components(separatedBy: "func helpersShown(_ g: Game) -> Bool {").last?.components(separatedBy: "\n    }\n").first ?? ""
        check(!body.contains("dxgiKeys") && !body.contains("helpersAllowed") && body.contains("URL(fileURLWithPath: g.exePath, isDirectory: false)") && !shown.contains("hasAntiCheat(") && shown.contains("antiCheatSeen[g.exePath]")
              && app.contains("await Task.detached { Self.antiCheatFound(exePath: exePath) }.value\n        if let found, antiCheatSeen")
              && repoText("Sources/GameSettingsView.swift").contains(".task(id: draft?.exePath) { if let path = draft?.exePath { model.lookAtGameFolder(path) } }"),
              "settings_never_wait_for_the_game's_drive")
        func looksFirst(_ file: String, _ start: String, _ look: String) -> Bool {
            let body = repoText(file).components(separatedBy: start).last ?? ""
            guard let a = body.range(of: look), let b = body.range(of: "settingContext(g)") else { return false }
            return a.lowerBound < b.lowerBound
        }
        check(looksFirst("Sources/AssistantRead.swift", "func assistantGameDetails(", "await lookForAntiCheat(")
              && looksFirst("Sources/AssistantEdit.swift", "func assistantSetSetting(", "await lookForAntiCheat(")
              && looksFirst("Sources/AppleAssistant.swift", "private func turn(", "await model.lookForAntiCheat("),
              "the_assistant_looks_for_anti-cheat_first")
        let report = repoText("Sources/LinuxEngineSetup.swift").components(separatedBy: "func antiCheatReport(").last ?? ""
        if let gone = report.range(of: "!= nil else { return (found: [], steamID: \"\") }"), let kept = report.range(of: "antiCheatScans[g.exePath] = s") {
            check(gone.lowerBound < kept.lowerBound, "an_unplugged_drive's_scan_isn't_kept")
        } else { check(false, "an_unplugged_drive's_scan_isn't_kept") }
        check(body.contains("helpersShown(g), !wantsUpstreamDXMT(g, engine: engine), !usesVKD3DProton(g, engine: engine) else { return nil }")
              && body.range(of: "!wantsUpstreamDXMT")!.lowerBound < body.range(of: "return .folderName")!.lowerBound,
              "vsync_not_greyed_where_dxmt_or_vkd3d_bring_their_own")
    } else { check(false, "vsyncHelperMissing_found") }
    check(app.contains("guard frameCap(g) != nil, helpersAllowed(g), !usesUpstreamDXMT(g, engine: engine), !usesVKD3DProton(g, engine: engine) else { return [] }"),
          "vsync_helpers_same_exclusions")
    check(unindented(app).contains(unindented(VSyncHelperPins.which)), "vsync_helpers_need_wine's_dxgi_pinned")
    check(app.contains("let wanted = Set(vsyncHelpers(g, engine: p.engine) + padHelpers(g))"), "placement_follows_vsync_helpers")
    check(unindented(app).contains(unindented(VSyncHelperPins.registry)) && app.contains("applyUpstreamDXMT(p)\n            await applyDXGIHelperOverride(p)"),
          "dxgi_registry_written_after_placement")
    check(!app.contains("nativeFirst(\"dxgi\"") && !app.contains("for name in vsync + padHelpers"), "dxgi_never_native_first_by_base_name")
    check(app.contains("case .wined3d, .auto, .ferry:   // never .ferry here: its path is .dxvk or .wined3d\n            overrides = \"dxgi,d3d9,d3d10core,d3d11,d3d12=b\""),
          "wined3d_path_dxgi_builtin")

    let c = repoText("Helpers/dxgi-vsync.c")
    check(c.contains("if (!lstrcmpiW(mine + n, L\"dxgi.dll\")) {\n            real = wine_dxgi();\n        } else {")
          && c.contains("static const WCHAR tail[] = L\"\\\\\" WINE_ARCH L\"-windows\\\\dxgi.dll\";")
          && c.contains("HMODULE m = LoadLibraryW(path);\n    if (m == self) { FreeLibrary(m); m = NULL; }"), "helper_dxgi_copy_loads_wine's_only")
    check(c.contains("len = GetEnvironmentVariableW(L\"WINEDATADIR\", path, MAX_PATH);")
          && c.contains("if (len == 0 || len >= MAX_PATH || len < shareLen || lstrcmpiW(path + len - shareLen, share)) return 0;")
          && c.contains("lstrcpyW(path + len, L\"\\\\lib\\\\wine\");"), "helper_falls_back_to_winedatadir")
    check(c.components(separatedBy: "GetSystemDirectoryW").count == 2
          && c.contains("""
                } else {
                    UINT s = GetSystemDirectoryW(path, MAX_PATH);
                    path[s] = L'\\\\';
                    lstrcpyW(path + s + 1, mine + n);
                    real = LoadLibraryW(path);
                    vsync_note(real ? "loaded the real DLL from system32" : "could not load the real DLL from system32");
                }
        """), "helper_d3d11_copy_unchanged")

    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let exports = ["CreateDXGIFactory", "CreateDXGIFactory1", "CreateDXGIFactory2", "D3D11CreateDevice",
                   "D3D11CreateDeviceAndSwapChain", "D3D11On12CreateDevice", "DXGID3D10CreateDevice", "DXGID3D10RegisterLayers",
                   "DXGIDeclareAdapterRemovalSupport", "DXGIGetDebugInterface1"]
    for (dll, folder, other) in [("dxgi-vsync-x64.dll", "x86_64-windows", "i386-windows"), ("dxgi-vsync-x86.dll", "i386-windows", "x86_64-windows")] {
        let data = FileManager.default.contents(atPath: repo + "/Resources/" + dll) ?? Data()
        let pe = PEFile(data)
        check(pe?.exports.sorted() == exports, "\(dll)_exports: \(pe?.exports.sorted() ?? [])")
        check(pe?.debugDirectory == 0 && pe?.is64 == (folder == "x86_64-windows"), "\(dll)_no_debug_directory_and_right_bits")
        func has(_ text: String) -> Bool { data.range(of: text.data(using: .utf16LittleEndian)!) != nil }
        check(has("FERRY_WINE_LIB") && has("WINEDATADIR") && has("\\share\\wine") && has("\\\(folder)\\dxgi.dll") && !has(other) && !has("FERRY_REAL_DXGI"), "\(dll)_rebuilt_for_wine_lib")
    }
}

private func symlinkedFolderKeys() {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: realpath(tempDir().path, nil).map { p in defer { free(p) }; return String(cString: p) } ?? "")
    defer { try? fm.removeItem(at: root) }
    make(root, ["env/drive_c/Games/G/", "real/G/", "\u{30b2}/G/"])
    let prefix = root.appendingPathComponent("env")
    func link(_ name: String, _ to: String) { try! fm.createSymbolicLink(at: root.appendingPathComponent(name), withDestinationURL: root.appendingPathComponent(to)) }
    link("linkc", "env/drive_c"); link("linkgames", "env/drive_c/Games"); link("linkreal", "real"); link("linkname", "\u{30b2}")
    link("env/drive_c/inside", "real"); link("linkenv", "env")
    func z(_ path: String) -> String { "Z:" + root.appendingPathComponent(path).path.replacingOccurrences(of: "/", with: "\\") + "\\dxgi" }
    func keys(_ path: String, _ prefix: URL) -> Set<String>? {
        VSyncHelper.overrideKeys(folder: root.appendingPathComponent(path), prefix: prefix).map(Set.init)
    }
    check(keys("real/G", prefix) == [z("real/G")], "keys_plain_folder")
    check(keys("linkreal/G", prefix) == [z("linkreal/G"), z("real/G")], "keys_through_a_link")
    check(keys("linkc/Games/G", prefix) == ["C:\\Games\\G\\dxgi", z("linkc/Games/G"), z("env/drive_c/Games/G")], "keys_through_a_link_to_drive_c")
    check(keys("linkgames/G", prefix) == [z("linkgames/G"), "C:\\Games\\G\\dxgi", z("env/drive_c/Games/G")], "keys_through_a_link_into_drive_c")
    check(keys("env/drive_c/inside/G", prefix) == ["C:\\inside\\G\\dxgi", z("env/drive_c/inside/G"), z("real/G")], "keys_through_a_link_out_of_drive_c")
    check(keys("env/drive_c/Games/G", root.appendingPathComponent("linkenv"))?.contains("C:\\Games\\G\\dxgi") == true, "keys_environment_through_a_link")
    check(keys("linkname/G", prefix) == [z("linkname/G")] && keys("\u{30b2}/G", prefix) == nil, "keys_link_around_an_unusual_name")
}

struct PEFile {
    let is64: Bool
    let exports: [String]
    let debugDirectory: UInt64

    init?(_ data: Data) {
        let b = [UInt8](data)
        func u16(_ o: Int) -> Int { o >= 0 && o + 2 <= b.count ? Int(b[o]) | Int(b[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        let pe = u32(0x3C)
        guard b.count > 0x40, u32(pe) == 0x4550 else { return nil }
        let sections = u16(pe + 6), optional = pe + 24
        is64 = u16(optional) == 0x20B
        let dirs = optional + (is64 ? 112 : 96)
        debugDirectory = UInt64(u32(dirs + 6 * 8)) << 32 | UInt64(u32(dirs + 6 * 8 + 4))
        let table = optional + u16(pe + 20)
        func offset(_ rva: Int) -> Int? {
            for i in 0..<sections {
                let s = table + i * 40, va = u32(s + 12), size = max(u32(s + 8), u32(s + 16))
                if rva >= va && rva < va + size { return rva - va + u32(s + 20) }
            }
            return nil
        }
        guard let ed = offset(u32(dirs)), let names = offset(u32(ed + 32)) else { exports = []; return }
        exports = (0..<u32(ed + 24)).compactMap { i in
            guard let start = offset(u32(names + i * 4)), start < b.count else { return nil }
            let end = b[start...].firstIndex(of: 0) ?? b.count
            return String(decoding: b[start..<end], as: UTF8.self)
        }
    }
}

enum VSyncHelperPins {
    static let env = """
        for name in vsync.filter({ $0 != "dxgi" }) + padHelpers(g) { overrides = Self.nativeFirst(name, in: overrides) }
        """
    static let which = """
        guard frameCap(g) != nil, helpersAllowed(g), !usesUpstreamDXMT(g, engine: engine), !usesVKD3DProton(g, engine: engine) else { return [] }
        return VSyncHelper.names(path: engine.stagingPath(drawing: g.drawsWith), graphics: g.drawsWith,
        dxgiReady: wineLib(g, engine: engine) != nil && dxgiKeys(g, engine: engine) != nil)
        """
    static let registry = """
        let wanted = g.vsyncPlaced.contains(helper) ? keys : []
        let userReg = (try? Data(contentsOf: p.prefix.appendingPathComponent("user.reg"))).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let change = VSyncHelper.registryChange(wanted: wanted, others: g.dxgiRegistryKeys + keys, userReg: userReg)
        if let lines = change.lines {
        let log = logURL(p.game.id, "setup")
        do {
        try await applyRegistryLimited(lines, name: "ferry-dxgi-helper", wine: p.wine, env: p.env, prefix: p.prefix, log: log,
        """
}

func runVSyncSettingsTests() {
    func context(_ missing: VSyncHelper.Missing?, limiter: Bool = false, vsync: Bool = true) -> SettingContext {
        var c = SettingContext.test(engine: .wined3d, graphics: .dx11)
        c.hasFrameLimiter = limiter
        c.vsyncHelperMissing = missing
        c.settings.vsync = vsync
        return c
    }
    let folder = context(.folderName), dxgi = context(.wineDXGI), fine = context(nil, limiter: true), none = context(nil)
    check(folder.applies("fpsLimit") && folder.applies("vsync"), "frame_limit_and_vsync_stay_visible")
    check(folder.needs("fpsLimit") == folder.shown(SettingsCatalog.vsyncFolderNeedsText) && folder.needs("vsync") == folder.needs("fpsLimit")
          && folder.needs("vsync")?.contains("folder path") == true, "greyed_with_the_folder_reason")
    check(dxgi.needs("fpsLimit") == dxgi.shown(SettingsCatalog.vsyncWineDXGINeedsText) && dxgi.needs("vsync")?.contains("dxgi.dll") == true,
          "greyed_with_the_missing_dxgi_reason")
    check(fine.needs("fpsLimit") == nil && fine.needs("vsync") == nil && fine.applies("fpsLimit"), "nothing_greyed_when_the_helper_can_go")
    check(!none.applies("fpsLimit") && none.needs("vsync") == nil, "no_limiter_elsewhere_unchanged")
    check(!folder.info("fpsLimit").contains("anti-cheat"), "greyed_limit_info_doesnt_blame_the_engine")
    let long = context(.enginePath)
    check(long.needs("vsync") == long.shown(SettingsCatalog.vsyncEnginePathNeedsText) && long.needs("fpsLimit") == long.needs("vsync")
          && long.needs("vsync")?.contains("dxgi.dll") == false, "greyed_with_the_long_engine_path_reason")
    for key in ["fpsLimit", "vsync"] {
        check(Set(SettingsCatalog.entry(key)!.needsTexts) == [SettingsCatalog.vsyncFolderNeedsText, SettingsCatalog.vsyncWineDXGINeedsText,
                                                                          SettingsCatalog.vsyncEnginePathNeedsText],
              "\(key)_lists_every_reason")
    }
    let view = repoText("Sources/GameSettingsView.swift")
    check(view.contains("PickerRow(settingLabel(c.title(\"fpsLimit\"), needs: c.needs(\"fpsLimit\"))) {")
          && view.contains(".disabled(c.needs(\"fpsLimit\") != nil)")
          && view.contains("Toggle(isOn: $game.settings.vsync) { settingLabel(c.title(\"vsync\"), needs: c.needs(\"vsync\")) }")
          && view.contains(".disabled(c.needs(\"vsync\") != nil)"), "settings_view_greys_both")
    check(repoText("Sources/Views.swift").contains("vsyncHelperMissing: vsyncHelperMissing(g)"), "settings_context_gets_the_reason")

    func steps(_ s: SettingContext) -> [FixStep] {
        TroubleshootFixes.steps(for: .vsync, FixContext(setting: s, fallbackOrder: [.wined3d], lowPowerMode: false, rovSeen: false,
                                                        learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: []))
    }
    let blocked = steps(folder)
    check(blocked.contains { $0.action == .note && $0.detail.contains(folder.needs("vsync")!) } && !blocked.contains { $0.id == "vsync" },
          "troubleshoot_vsync_says_what_it_needs")
    check(blocked.contains { $0.detail.contains("WINEDLLOVERRIDES=dxgi=n,b") && $0.detail.contains("Mods window") }, "troubleshoot_vsync_own_dxgi_note_on_wined3d")
    let off = steps(context(nil, limiter: true, vsync: false))
    check(off.contains { $0.id == "vsync" && $0.action == .settings([SettingChange(key: "vsync", value: "on")]) }, "troubleshoot_vsync_offers_turning_it_on")
    let dxvk = TroubleshootFixes.steps(for: .vsync, FixContext(setting: .test(engine: .dxvk, graphics: .dx11), fallbackOrder: [.dxvk], lowPowerMode: false,
                                                               rovSeen: false, learnedTessellation: nil, usesUpstreamDXMT: false, componentInstalled: []))
    check(!dxvk.isEmpty && !dxvk.contains { $0.detail.contains("WINEDLLOVERRIDES") }, "troubleshoot_vsync_dxgi_note_only_on_wined3d")
    check(Symptom.vsync.title == "VSync or the frame rate limit does nothing" && Symptom.vsync.guide.contains("greyed"), "troubleshoot_vsync_listed")
}
