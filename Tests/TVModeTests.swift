import Foundation

func runTVModeTests() {
    // Moving in a 3-wide grid of 8: 0 1 2 / 3 4 5 / 6 7
    let move = { TVMode.move($0, $1, count: 8, columns: 3) }
    check(move(0, .left) == nil && move(2, .right) == nil && move(1, .up) == nil, "moves stop at the grid's edges")
    check(move(1, .right) == 2 && move(4, .up) == 1 && move(1, .down) == 4, "moves inside the grid")
    check(move(5, .down) == 7, "down into a shorter last row lands on its last item")
    check(move(7, .down) == nil && move(7, .right) == nil, "nothing after the last item")
    check(TVMode.move(0, .down, count: 0, columns: 3) == nil && move(99, .left) == 6, "an empty grid and a stale index are safe")

    var pad = PadRepeater()
    check(pad.commands(held: ["a", "down"], at: 0) == [.down, .select], "a press counts once")
    check(pad.commands(held: ["a", "down"], at: 0.2) == [], "held: nothing yet")
    check(pad.commands(held: ["a", "down"], at: 0.41) == [.down], "a held direction repeats, a held button doesn't")
    check(pad.commands(held: ["a", "down"], at: 0.45) == [] && pad.commands(held: ["down"], at: 0.53) == [.down], "repeats at its pace")
    pad.ignoreHeld(["a", "up"])
    check(pad.commands(held: ["a", "up"], at: 9) == [], "buttons held as Controller Mode comes forward are ignored")
    check(pad.commands(held: [], at: 10) == [] && pad.commands(held: ["a"], at: 11) == [.select], "until pressed again")

    check(TVMode.opensOnHome(enabled: true, ready: true, gameRunning: false, startedHere: false), "the button opens it")
    check(!TVMode.opensOnHome(enabled: true, ready: true, gameRunning: true, startedHere: false), "not over a game started elsewhere")
    check(TVMode.opensOnHome(enabled: false, ready: true, gameRunning: true, startedHere: true), "always back from its own game")
    check(!TVMode.opensOnHome(enabled: false, ready: true, gameRunning: false, startedHere: false)
          && !TVMode.opensOnHome(enabled: true, ready: false, gameRunning: false, startedHere: false), "not turned off or before setup")
    check(TVMode.opensOnConnect(enabled: true, ready: true, busy: false, sinceStart: 10), "a controller connecting opens it")
    check(!TVMode.opensOnConnect(enabled: true, ready: true, busy: true, sinceStart: 10)
          && !TVMode.opensOnConnect(enabled: true, ready: true, busy: false, sinceStart: 1)
          && !TVMode.opensOnConnect(enabled: false, ready: true, busy: false, sinceStart: 10), "not during a game, at start or turned off")

    check(TVMode.unit(screen: CGSize(width: 1920, height: 1080), percent: 100) == 1, "one point per unit at 1080p")
    check(TVMode.unit(screen: CGSize(width: 3840, height: 2160), percent: 150) == 3, "grows with the screen and the setting")
    check(TVMode.unit(screen: CGSize(width: 1920, height: 1080), percent: 0) == 0.8, "a bad setting is kept in range")

    let desk: [UInt32: CGPoint] = [1: .zero, 2: CGPoint(x: 1470, y: -200)]
    check(TVMode.origins(making: 2, from: desk) == [1: CGPoint(x: -1470, y: 200), 2: .zero], "the TV becomes the main display, the rest keep their place")
    check(TVMode.origins(making: 1, from: desk) == nil && TVMode.origins(making: 9, from: desk) == nil, "nothing to do for the main or a missing display")

    let folder = tempDir()
    make(folder, ["b 10.exe", "b 2.EXE", "notes.txt", "setup.msi", "Zoo/", "App.app/Contents/x", ".hidden.exe"])
    check(TVMode.browse(folder, extensions: ["exe", "msi", "bat"]).map(\.url.lastPathComponent) == ["Zoo", "b 2.EXE", "b 10.exe", "setup.msi"],
          "browse: folders, then Windows programs, in Finder's order")
    check(TVMode.browse(folder.appendingPathComponent("gone"), extensions: ["exe"]).isEmpty, "browse: a folder that is gone is empty")

    let native = PlayStationPads.isNative(setting:gameSupports:usesXInputRemap:)
    check(!native("", nil, false) && !native("", false, false), "PlayStation controllers are Xbox ones by default")
    check(native("", true, false) && !native("", true, true), "themselves when the game supports them, unless buttons are remapped")
    check(!native("xbox", true, false) && native("playstation", false, true), "the game's setting wins")
    let reg = { (value: String) in "WINE REGISTRY Version 2\n\n[System\\\\ControlSet001\\\\Services\\\\winebus] 17\n#time=1\n\(value)\n[Other]\n\"DisableHidraw\"=dword:00000001\n" }
    check(!PlayStationPads.isNative(systemReg: reg("\"DisableHidraw\"=dword:00000001\n")), "reads Xbox from system.reg")
    check(PlayStationPads.isNative(systemReg: reg("\"DisableHidraw\"=dword:00000000\n")) && PlayStationPads.isNative(systemReg: reg("")), "reads PlayStation from system.reg, and only from its own key")
    check(PlayStationPads.registryLines(native: false)[1] == "\"DisableHidraw\"=dword:00000001"
          && PlayStationPads.registryLines(native: true)[1] == "\"DisableHidraw\"=dword:00000000", "writes the switch")

    let wiki = { (pads: String, prompts: String) in "{{Input\n|playstation controllers = \(pads)\n|playstation prompts = \(prompts)\n}}" }
    check(GameWiki.playStation(from: wiki("true", "true")) == true, "wiki: controllers and icons")
    check(GameWiki.playStation(from: wiki("true", "false")) == false && GameWiki.playStation(from: wiki("false", "unknown")) == false, "wiki: both are needed")
    check(GameWiki.playStation(from: "{{Input\n|dualshock 4 = true\n|dualshock prompts = true\n}}") == true, "wiki: the older field names")
    check(GameWiki.steamAppID(from: "{{Infobox game\n|steam appid  = 1145360\n|steam appid side = 1\n}}") == "1145360", "wiki: the Steam app ID")
    check(GameArtwork.validID("1145360") == "1145360" && GameArtwork.validID("../x") == nil && GameArtwork.validID("") == nil && GameArtwork.validID(nil) == nil,
          "only a number becomes part of an artwork address")

    var old = GameSettings()
    check(old.playStationPads.isEmpty, "Automatic by default")
    old.playStationPads = PlayStationPads.xbox
    let back = try? JSONDecoder().decode(GameSettings.self, from: JSONEncoder().encode(old))
    check(back?.playStationPads == "xbox", "the setting is saved")
    check((try? JSONDecoder().decode(GameSettings.self, from: Data("{}".utf8)))?.playStationPads == "", "settings saved before it existed load as Automatic")

    check(TVSound.after(.right, changed: true, launched: false) == .move && TVSound.after(.right, changed: false, launched: false) == nil,
          "sounds: a move sounds, the edge of the grid is silent")
    check(TVSound.after(.select, changed: false, launched: true) == .launch && TVSound.after(.select, changed: true, launched: false) == .select,
          "sounds: starting a game has its own")
    check(TVSound.after(.back, changed: true, launched: false) == .back && TVSound.after(.nextTab, changed: true, launched: false) == .tab
          && TVSound.after(.stop, changed: false, launched: false) == nil, "sounds: back, tabs, and Stop with nothing to stop")
    for sound in TVSound.allCases {
        let s = sound.samples(), peak = s.map(abs).max() ?? 0
        check(peak > 0.05 && peak < 0.6, "sounds: \(sound) is audible and never distorts (\(peak))")
        check(abs(s[0]) < 0.001 && abs(s[s.count - 1]) < 0.001, "sounds: \(sound) starts and ends at silence")
        check(sound.wav().count == 44 + s.count * 2, "sounds: \(sound) is a whole WAV file")
    }
}
