import Combine
import Foundation

func runReadinessTests() {
    check(UpdateCheck.result(enginesInstalled: 0, enginesReached: false, ferryReached: true) == .nothingInstalled, "no engines: nothing to check, not a network error")
    check(UpdateCheck.result(enginesInstalled: 0, enginesReached: false, ferryReached: false) == .unreachable, "no engines and no connection: the network error")
    check(UpdateCheck.result(enginesInstalled: 2, enginesReached: false, ferryReached: true) == .unreachable, "engines that couldn't be looked up: the network error")
    check(UpdateCheck.result(enginesInstalled: 2, enginesReached: true, ferryReached: false) == .checked, "engines looked up")

    let info = CurrentValueSubject<[RuntimeKind: RuntimeInfo], Never>([:]), rosetta = CurrentValueSubject<Bool, Never>(false)
    var changes = 0
    let watching = RuntimeManager.readinessChanged(info: info, rosetta: rosetta).sink { changes += 1 }
    check(changes == 0, "what was there already isn't a change")
    rosetta.send(false)
    check(changes == 0, "Rosetta still missing: nothing redraws")
    rosetta.send(true)
    check(changes == 1, "Rosetta found")
    info.send([.ferry: RuntimeInfo(version: "11.23-ferry2")])
    info.send([:])
    check(changes == 3, "an engine installed, then removed")
    watching.cancel()
    check(repoText("Sources/AppModel.swift").contains("runtimes.readinessChanged.sink { [weak self] in self?.objectWillChange.send() }"), "the model's screens redraw with them")
    let app = repoText("Sources/FerryApp.swift")
    check(app.contains("func applicationDidBecomeActive") && app.contains("runtimes.recheckMissingRosetta()"), "Rosetta is looked for again when Ferry comes to the front")
}

func runFindingInEffectTests() {
    func inEffect(_ fix: LogFinding.Fix, _ s: GameSettings = GameSettings(), engine: EngineID = .d3dmetal, linux: Bool = false,
                  hasLinux: Bool = true, webView2: Bool = true, free: Int64? = nil) -> Bool {
        fix.inEffect(s, engine: engine, linuxEngine: linux, linuxEngineInstalled: hasLinux, webView2Installed: webView2, free: free)
    }
    check(inEffect(.engine(.dxvk), engine: .dxvk) && !inEffect(.engine(.dxvk)), "switched to the suggested engine")
    check(inEffect(.linuxEngine, linux: true) && !inEffect(.linuxEngine), "Linux engine on")
    check(!inEffect(.linuxEngine, linux: true, hasLinux: false), "on, but the installed MetalSharp Wine doesn't have it: the game still won't start")
    var s = GameSettings()
    check(!inEffect(.webView2, s) && !inEffect(.useDX9, s) && !inEffect(.reportMultiplyAdd, s) && !inEffect(.reportAllDX9Features, s), "settings still off")
    s.webView2 = true; s.useDX9 = true; s.reportMultiplyAdd = true; s.reportAllDX9Features = true
    check(inEffect(.webView2, s) && inEffect(.useDX9, s) && inEffect(.reportMultiplyAdd, s) && inEffect(.reportAllDX9Features, s), "settings on")
    check(!inEffect(.webView2, s, webView2: false), "WebView2 on but not installed still needs it")
    s.fastSync = true
    check(!inEffect(.fastSyncOff, s), "Fast Sync still on")
    s.fastSync = false
    check(inEffect(.fastSyncOff, s), "Fast Sync off")
    check(inEffect(.freeSpace, free: 20_000_000_000) && !inEffect(.freeSpace, free: 2_000_000_000) && !inEffect(.freeSpace, free: nil), "room again")
    check(!inEffect(.library(.visualCpp)) && !inEffect(.none), "a library, or no fix, isn't known to be done")
}
