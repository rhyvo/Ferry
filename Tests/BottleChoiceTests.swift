import Foundation

func runBottleChoiceTests() {
    let a = UUID(), b = UUID(), c = UUID()
    let old = Date(timeIntervalSince1970: 100), new = Date(timeIntervalSince1970: 200)
    typealias Owner = BottleChoice.Owner

    check(BottleChoice.owner(for: .gptk, among: []) == nil, "no games yet: a new environment")
    check(BottleChoice.owner(for: .gptk, among: [Owner(id: a, kind: .gptk, ready: true)]) == a, "same engine with an environment: reuse it")
    check(BottleChoice.owner(for: .staging, among: [Owner(id: a, kind: .gptk, ready: true)]) == nil, "another engine: not reused")
    check(BottleChoice.owner(for: .gptk, among: [Owner(id: a, kind: .gptk, ready: false)]) == nil, "environment not created yet: not reused")
    check(BottleChoice.owner(for: .gptk, among: [Owner(id: a, kind: .gptk, ready: true, eligible: false)]) == nil,
          "a launcher's or Xbox game's environment: not reused")
    check(BottleChoice.owner(for: .staging, among: [
        Owner(id: a, kind: .gptk, ready: true), Owner(id: b, kind: .staging, ready: true), Owner(id: c, kind: .staging, ready: false),
    ]) == b, "picks the one on the same engine that is ready")
    check(BottleChoice.owner(for: .gptk, among: [
        Owner(id: a, kind: .gptk, ready: true, members: 1, created: old), Owner(id: b, kind: .gptk, ready: true, members: 3, created: new),
    ]) == b, "several: the one more games already share")
    check(BottleChoice.owner(for: .gptk, among: [
        Owner(id: a, kind: .gptk, ready: true, created: new), Owner(id: b, kind: .gptk, ready: true, created: old),
    ]) == b, "a tie: the oldest")
    check(BottleChoice.owner(for: .gptk, among: [
        Owner(id: b, kind: .gptk, ready: true, created: old), Owner(id: a, kind: .gptk, ready: true, created: new),
    ]) == b, "the order of the library doesn't matter")

    check(BottleChoice.canJoin(enabled: true, fileExtension: "EXE", isInstaller: false, isXbox: false), "a plain game joins")
    check(!BottleChoice.canJoin(enabled: false, fileExtension: "exe", isInstaller: false, isXbox: false), "turned off in Settings")
    check(!BottleChoice.canJoin(enabled: true, fileExtension: "exe", isInstaller: true, isXbox: false), "installers keep their own")
    check(!BottleChoice.canJoin(enabled: true, fileExtension: "msi", isInstaller: false, isXbox: false), "msi keeps its own")
    check(!BottleChoice.canJoin(enabled: true, fileExtension: "exe", isInstaller: false, isXbox: true), "Xbox games keep their own")

    check(BottleChoice.heir(among: []) == nil, "nobody shares: no heir")
    check(BottleChoice.heir(among: [(a, false)]) == nil, "only programs installed inside it: no heir")
    check(BottleChoice.heir(among: [(a, false), (b, true), (c, true)]) == b, "the first game grouped by engine inherits")

    check(BottleChoice.movesWithEnvironment("windows-gptk") && BottleChoice.movesWithEnvironment("saves")
          && BottleChoice.movesWithEnvironment("shader-cache") && BottleChoice.movesWithEnvironment("dxvk.conf"), "the environment moves")
    check(!BottleChoice.movesWithEnvironment("logs") && !BottleChoice.movesWithEnvironment("mod-backups")
          && !BottleChoice.movesWithEnvironment("assistant") && !BottleChoice.movesWithEnvironment(".DS_Store"), "the removed game's own folders stay")

    check(BottleChoice.moved("/b/OLD/saves/AppData", from: "/b/OLD", to: "/b/NEW") == "/b/NEW/saves/AppData", "path inside moves")
    check(BottleChoice.moved("/b/OLD", from: "/b/OLD", to: "/b/NEW") == "/b/NEW", "the folder itself moves")
    check(BottleChoice.moved("/b/OLDER/x", from: "/b/OLD", to: "/b/NEW") == "/b/OLDER/x", "a folder that only starts the same stays")
    check(BottleChoice.moved("/games/x.exe", from: "/b/OLD", to: "/b/NEW") == "/games/x.exe", "path outside stays")

    var inside = Game(name: "Inside", exePath: "/b/OLD/windows-gptk/drive_c/Game/game.exe")
    inside.sharedWith = a
    inside.placedFiles = ["fix": ["/b/OLD/windows-gptk/drive_c/Game/d3d9.dll"]]
    inside.cncDdrawPlaced = "/b/OLD/windows-gptk/drive_c/Game"
    let pointed = BottleChoice.repointed(inside, from: "/b/OLD", to: "/b/NEW")
    check(pointed.exePath == "/b/NEW/windows-gptk/drive_c/Game/game.exe", "a program installed inside follows the environment")
    check(pointed.placedFiles == ["fix": ["/b/NEW/windows-gptk/drive_c/Game/d3d9.dll"]] && pointed.cncDdrawPlaced == "/b/NEW/windows-gptk/drive_c/Game",
          "so do the files Ferry placed for it")
    check(pointed.id == inside.id && pointed.sharedWith == a && pointed.name == "Inside" && pointed.createdAt == inside.createdAt, "nothing else changes")
    let outside = Game(name: "Outside", exePath: "/games/x.exe")
    check(BottleChoice.repointed(outside, from: "/b/OLD", to: "/b/NEW") == outside, "a game outside is untouched")

    var owner = GameSettings(), heir = GameSettings()
    owner.windowsVersion = "win7"; owner.retina = true; owner.commandIsCtrl = true
    heir.engine = .dxvk; heir.arguments = "-windowed"
    let kept = BottleChoice.heirSettings(heir, keeping: owner)
    check(kept.registrySignature == owner.registrySignature && kept.uiScale == owner.uiScale, "the heir keeps the environment's Windows settings")
    check(kept.engine == .dxvk && kept.arguments == "-windowed", "and its own engine and arguments")

    check(BottleChoice.savesInDocuments(ownExists: false), "a new environment keeps saves in Documents")
    check(!BottleChoice.savesInDocuments(ownExists: true), "an environment that already has its own saves folder keeps using it")

    let groups = BottleChoice.sections([("a", RuntimeKind.staging), ("b", .gptk), ("c", .staging)]) { $0.1 }
    check(groups.map(\.kind) == [.gptk, .staging], "one section per engine in use, in a fixed order")
    check(groups.map { $0.items.map(\.0) } == [["b"], ["a", "c"]], "games keep their order inside a section")

    let legacy = try? JSONDecoder().decode(Game.self, from: Data(#"{"id":"\#(a.uuidString)","name":"Old","exePath":"/x.exe"}"#.utf8))
    check(legacy?.groupedByRuntime == false && legacy?.sharedWith == nil, "a library saved before this feature loads with its own environment")
}
