import SwiftUI

/// A question Ferry's main window asks as an alert, for Controller Mode to show where a controller can answer it.
/// The last choice is the one that Back means.
struct TVPrompt: Identifiable {
    struct Choice { let title: String; var run: () -> Void = {} }
    let id: String
    let title: String
    let message: String
    let choices: [Choice]
    let dismiss: () -> Void
}

extension AppModel {
    var tvPrompt: TVPrompt? {
        let notNow = TVPrompt.Choice(title: String(localized: "Not Now"))
        let thisGame = String(localized: "This game")
        if let text = errorMessage {
            return TVPrompt(id: "error" + text, title: String(localized: "Something went wrong"), message: text,
                            choices: [.init(title: String(localized: "OK"))]) { self.errorMessage = nil }
        }
        if let id = lowPowerPrompt {
            return TVPrompt(id: "power", title: String(localized: "Low Power Mode is on"),
                            message: String(localized: "macOS slows the processor and graphics in Low Power Mode, so games run noticeably slower and their sound can crackle. Turn it off in System Settings ▸ Battery, or Control Center, for the best performance."),
                            choices: [.init(title: String(localized: "Play Anyway")) { self.lowPowerAcknowledged = true; self.play(id) },
                                      .init(title: String(localized: "Cancel"))]) { self.lowPowerPrompt = nil }
        }
        if case .play(let id) = lowDiskPrompt {
            return TVPrompt(id: "disk", title: String(localized: "Your Mac is almost out of space"),
                            message: String(localized: "Only \(DiskSpace.text(freeBytes ?? 0)) is free. Games write saves, logs and settings as they run: with this little room they can crash, fail to start or lose progress, and Ferry may not get a log to say why. Free up a few GB first."),
                            choices: [.init(title: String(localized: "Play Anyway")) { self.play(id, spaceChecked: true) },
                                      .init(title: String(localized: "Cancel"))]) { self.lowDiskPrompt = nil }
        }
        if let f = launchFailure {
            let cantRun = String(localized: "If it closed on its own, or you closed it because it wasn't working (a black screen, an error, a freeze), \(f.failed.short) probably can't run it.")
            let next = f.next.map { String(localized: "Try \($0.short): it becomes its engine if it works.") } ?? String(localized: "There's no other engine left to try automatically.")
            let retry = f.next.map { engine in [TVPrompt.Choice(title: String(localized: "Try \(engine.short)")) { self.retry(f) }] } ?? []
            return TVPrompt(id: "failure" + f.id.uuidString, title: String(localized: "\(f.name) closed right after starting"),
                            message: String(localized: "If you closed it yourself, you can ignore this.") + "\n\n" + sentences(cantRun, next),
                            choices: retry + [.init(title: String(localized: "I Closed It"))]) { self.launchFailure = nil }
        }
        if let o = linuxEngineOffer {
            let play = { if o.play { self.play(o.gameID) } }
            return TVPrompt(id: "linux", title: String(localized: "Turn on Anti-cheat (Linux engine) for \(o.gameName)?"),
                            message: String(localized: "\(o.gameName) uses Easy Anti-Cheat. Its online play can only work on MetalSharp Wine's Linux engine, a beta, and only if the game allows Linux players (as on Steam Deck). Turn On sets its engine to Mullion with Anti-cheat (Linux engine) on, in a Windows environment of its own. You can change this in its settings."),
                            choices: [.init(title: String(localized: "Turn On")) { self.turnOnLinuxEngine(o.gameID); play() },
                                      .init(title: String(localized: "Not Now"), run: play)]) { self.linuxEngineOffer = nil }
        }
        if let o = installedOffer, !o.programs.isEmpty {
            return TVPrompt(id: "installed" + o.gameID.uuidString, title: String(localized: "\(o.installer) installed \(o.programs[0].name)"),
                            message: String(localized: "Play still runs the installer. Choose the program this entry should start instead; it keeps the engine the installer used. You can also choose later with Change Executable."),
                            choices: o.programs.prefix(6).map { p in .init(title: String(localized: "Use \(p.name)")) { self.useInstalledProgram(p, from: o) } } + [notNow]) { self.installedOffer = nil }
        }
        if let o = pairOffer {
            let role = o.role.label ?? String(localized: "It")
            return TVPrompt(id: "pair", title: String(localized: "Also add \(o.role.label?.lowercased() ?? String(localized: "the other program"))?"),
                            message: String(localized: "\(o.gameName) has a separate \(o.role.label?.lowercased() ?? "") program, \(o.program.lastPathComponent). Ferry can add it as its own entry, sharing this game's Windows environment and saves, so you can start either one directly instead of switching inside the game."),
                            choices: [.init(title: String(localized: "Add \(role)")) { self.addPartnerProgram(o) }, notNow]) { self.pairOffer = nil }
        }
        if let id = rovPrompt {
            return TVPrompt(id: "rov", title: String(localized: "\(game(id)?.name ?? thisGame) draws with ROV"),
                            message: String(localized: "Ferry noticed it uses rasterizer-ordered views (ROV), a drawing method D3DMetal says it supports but can show as a black screen or black objects. Hide ROV support makes the game use its ordinary method. If the game already looks right, you can leave it off."),
                            choices: [.init(title: String(localized: "Turn On Hide ROV Support")) { if var g = self.game(id) { g.settings.hideROV = true; self.update(g) } }, notNow]) { self.rovPrompt = nil }
        }
        if let id = stallPrompt {
            return TVPrompt(id: "stall", title: String(localized: "\(game(id)?.name ?? thisGame) got stuck waiting"),
                            message: String(localized: "Part of it waited more than a minute for another part. With Fast Sync on, that can leave textures blurry, loading screens stuck or sounds missing. Turning Fast Sync off for this game usually fixes it; you can turn it back on in its settings, and Troubleshoot keeps this suggestion."),
                            choices: [.init(title: String(localized: "Turn Off Fast Sync")) { self.apply(.fastSyncOff, to: id) }, notNow]) { self.stallPrompt = nil }
        }
        if let text = noticeMessage {
            return TVPrompt(id: "notice" + text, title: "Ferry", message: text, choices: [.init(title: String(localized: "OK"))]) { self.noticeMessage = nil }
        }
        return nil
    }
}

/// The main window's alerts, left to Controller Mode while it is open so one question isn't asked on two screens.
struct MainWindowAlerts: View {
    @ObservedObject private var tv = TVModeController.shared

    var body: some View {
        if !tv.isOpen {
            Color.clear
                .modifier(ErrorAlert())
                .modifier(LowDiskAlert())
        }
    }
}
