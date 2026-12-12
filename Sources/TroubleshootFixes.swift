import Foundation

enum Symptom: String, CaseIterable, Identifiable {
    case blackScreen, blackObjects, vanishingObjects, blurryTextures, crashes, missingFile, lowSpace, slow, vsync, sound, noMusic, garbledText, multiplayer, blankLauncher,
         mouseStuck, pointerShows, clicksTooLow, antiCheat, vrHeadset, fileDialog, notifications, noDLSS, streaming, dx12Intel
    var id: String { rawValue }
    static var shownHere: [Symptom] { allCases.filter { $0 != .dx12Intel || Platform.isIntel } }
    var title: String {
        switch self {
        case .blackScreen: return english("The screen is black, but there's sound")
        case .blackObjects: return english("Objects or effects are black, or take ages to appear")
        case .vanishingObjects: return english("Objects, walls or floors flicker or vanish from some angles")
        case .blurryTextures: return english("Textures are blurry, grey or low-detail")
        case .crashes: return english("It crashes or closes")
        case .missingFile: return english("It says a DLL or other file is missing")
        case .lowSpace: return english("It stopped starting or saving, and my Mac is low on space")
        case .slow: return english("It's slow or stutters")
        case .vsync: return english("VSync or the frame rate limit does nothing")
        case .sound: return english("The sound crackles")
        case .noMusic: return english("Music or sound effects are missing")
        case .garbledText: return english("Text is garbled or shows question marks")
        case .multiplayer: return english("Multiplayer (LAN or online) doesn't work")
        case .blankLauncher: return english("A launcher's window or login page is blank")
        case .mouseStuck: return english("The mouse is stuck inside the window")
        case .pointerShows: return english("The Mac's mouse pointer shows while I play")
        case .clicksTooLow: return english("In full screen, clicks land too low or the picture looks stretched")
        case .antiCheat: return english("Anti-cheat stops it, or it can't play online")
        case .vrHeadset: return english("My VR headset shows nothing, or the game doesn't see it")
        case .fileDialog: return english("An Open or Save dialog looks like Windows, not the Mac's")
        case .notifications: return english("A program's notifications don't show on the Mac")
        case .noDLSS: return english("DLSS isn't offered in the game")
        case .streaming: return english("Moonlight can't find my Mac, or playing on another screen doesn't work")
        case .dx12Intel: return english("A DirectX 12 game won't start on an Intel Mac")
        }
    }
    var guide: String {
        switch self {
        case .blackScreen:
            return "Offers, in order: Hide ROV support (D3DMetal engine only; some DirectX 12 games use a drawing method called ROV that D3DMetal can show as black), Report graphics card as NVIDIA (D3DMetal only), Try DXMT (beta) for DirectX 10 and 11 games (needs Rosetta), Old 3D game fix (dgVoodoo2) for old 32-bit games, then switching to the next engine. If it is still black, show the log and check it for errors."
        case .blackObjects:
            return "The first time a game needs a material or effect, its shader has to be translated for Metal and built; until it is ready many games draw nothing there. It gets faster every session: quit from the game's own menu so the built shaders are saved. Offers Hide ROV support (D3DMetal only), switching a DirectX 11 or 12 game from Mach9 to D3DMetal when Rosetta is installed, and a 30 frames per second limit that leaves the processor and graphics room to build shaders."
        case .vanishingObjects:
            return "Things that blink, vanish or only show from certain angles usually mean the Mac's graphics chip refuses to draw them, often because the game asks for more DirectX 11 tessellation than Apple's chips can draw at once. Offers the Tessellation detail setting (Mach9 engine, DirectX 11 games), Use DirectX 9 for games that have an older renderer without tessellation, and switching engine. Also try turning tessellation, geometry or detail down or off in the game's own graphics settings."
        case .blurryTextures:
            return "Many games load sharp textures while you play; when they stay blurry the loading part is stuck or the game thinks there is too little video memory. Offers turning Fast Sync off, only on engines that have it (a busy part of the game can keep a shared lock so textures never load; engines without MSync or esync have no Fast Sync setting), telling DXVK the game has 2 GB of video memory (DirectX 9 via DXVK, not Mach9), and switching engine. Also check the game's own texture quality setting: changing its DirectX version or graphics card can reset it to low."
        case .crashes:
            return "Offers, in order: Large address aware for 32-bit games on Mach9 or Ferry's Wine Engine (out-of-memory crashes), Report graphics card as NVIDIA (D3DMetal only), Use DirectX 9 for DirectX 10 and 11 games that have an older renderer (turn it off again if the game will not start), Try DXMT (beta) for DirectX 10 and 11 games, Old 3D game fix (dgVoodoo2) for old 32-bit games, switching engine, and showing the log, whose last lines usually say what went wrong."
        case .missingFile:
            return "After each run Ferry reads the log; a missing file that comes with a library Ferry installs (Visual C++, DirectX, .NET, XNA, PhysX, OpenAL and others) is listed under Found in the log with an Install button. Offers Reinstall Windows Libraries, which puts back everything Ferry installs into the program's own Windows environment (a few minutes), and showing the log, whose \"not found\" line names the file. Since Ferry 1.6.0, at each start of Ferry and after each engine update, Ferry also checks the ready-made Windows environments new programs are copied from: a Visual C++ runtime that is still Wine's own stand-in there (its installer failed, also in environments made before 1.5.6) is installed again, once per engine version. Programs added afterwards get it; ones already in Ferry need Reinstall Windows Libraries. A file that isn't part of Windows or of a library Ferry installs normally comes with the program: check its whole folder was copied or extracted."
        case .lowSpace:
            return "Windows programs write saves, logs, shader caches and settings as they run. With too little free space they crash, close right after starting, fail to save, or lose progress, and Wine may not even manage to write the log that would say why; an engine update that runs out of space partway can stop every game from starting until there is room. Troubleshoot shows the free space now, then offers Ferry's Storage (old Windows environments and leftovers it can delete without losing saves) and macOS's Storage settings (System Settings ▸ General ▸ Storage, which also empties the Trash). Keep at least 3 GB free for playing, and about 6 GB per engine while an engine updates. Then start the game again; the next start puts back anything Ferry couldn't copy."
        case .slow:
            return "Offers turning off Low Power Mode if it is on, a 30 frames per second limit for steadier pacing and less heat and battery use (if Ferry can limit the engine; otherwise set it in the game's own settings), MetalFX upscaling for DirectX 9 games on Mach9 (renders at 75% resolution), DirectX 8 through Metal for DirectX 8 games on Mach9 (Mach9 0.7.0 or later, which needs macOS 27; it also sets Mach9 renderer to Metal when that is what it waits on, and is greyed with what it needs otherwise), turning Fast synchronization (MSync) back on where the engine has it and it is off (if it was turned off for blurry textures or a hang, leave it off), and Try DXMT (beta) on DXVK or WineD3D. Close other apps while playing, especially on a Mac with 8 GB of memory: when memory runs short macOS moves data to disk and games stutter. To see what holds the Mac back, Task Manager ▸ Performance (Window ▸ Task Manager) shows the processor, memory with its pressure, the graphics chip, the disk and the network over the last 60 seconds, with a line where the game started."
        case .vsync:
            return "Where Ferry's VSync and frame rate limit need a helper next to the game (D3DMetal, and WineD3D: Wine Staging's WineD3D path and Ferry's Wine Engine for games that aren't DirectX 10 or 11, with DirectX 10–12 or apps), Ferry leaves it out for games with anti-cheat, and on WineD3D also when the game's folder path has letters other than plain English ones (or one of \\ * ? \" < > |), or the engine's own dxgi.dll is missing or at a path too long for Windows: VSync and Frame rate limit are then greyed in the settings with what they need; use the game's own settings, move the game, or reinstall the engine. Offers turning VSync on when it's off and can apply. On WineD3D, a dxgi.dll in the game's folder isn't loaded unless it's Ferry's helper, with VSync on or off: Wine's own is used; a mod installed with Ferry's Mods window, or WINEDLLOVERRIDES=dxgi=n,b in the game's Environment variables, loads the game's own. Then a reminder that some games sync or cap frames themselves: check the game's own VSync and frame rate settings."
        case .sound:
            return "Crackling usually means the processor is fully busy and the sound misses its deadline. Offers a 30 frames per second limit to give it room and turning off Low Power Mode if it is on. Close other apps while playing: in testing, crackling lined up with the processor being fully loaded and memory being moved to disk."
        case .noMusic:
            return "For 32-bit games, offers Microsoft's DirectMusic (installs Microsoft's own copy, since Wine's is incomplete; many games from about 1998 to 2005 play music through it), then switching engine. Also check the game's own sound settings: some games turn music off or pick a missing sound device after their first start."
        case .garbledText:
            return "Offers the Windows language setting: set Windows to the language the game was made for, which fixes garbled text, crashes or failure to start in many games from Japan, China, Korea or Russia. It does not change the language the game itself uses; that is in the game's own settings."
        case .multiplayer:
            return "For 32-bit games, offers Microsoft's DirectPlay (installs Microsoft's own copy, since Wine's is incomplete; many older games run LAN and online multiplayer through it). If the Mac asks whether to allow incoming connections, click Allow, or other players cannot reach the game. Online games with Easy Anti-Cheat can play online only if the game allows Linux players, with the game's engine set to Mullion and Anti-cheat (Linux engine) turned on in its settings (a beta, tested with Easy Anti-Cheat but not BattlEye). Kernel-level anti-cheat cannot run on a Mac at all."
        case .blankLauncher:
            return "Many newer launchers draw their window or login page with Microsoft's WebView2. Offers installing WebView2 once (about 215 MB, shared between games), then turning on WebView2 for launchers. Launchers that draw with Chromium (CEF) instead stay blank or black on other engines: Troubleshoot offers switching to Ferry's Wine Engine (beta), which draws the sign-in windows of Steam and, from version 11.23-ferry2, the EA app and Battle.net (greyed until it is installed from Settings ▸ Components; on an older version it says to update it in Settings ▸ Engines). Then switching engine. It does not work for every launcher under Wine: look for the launcher's offline mode, or add the game's own .exe to Ferry to start it without the launcher."
        case .mouseStuck:
            return "To get out now press Esc or click once. Windows keeps the mouse inside a program's window while you drag it, and if the Mac snaps the window into place mid-drag Wine can miss the release. Offers opening Desktop & Dock settings to turn off window tiling (it affects every app), and turning off Exclusive full-screen mode if it is on for the program, since that holds the mouse and suits games, not apps."
        case .antiCheat:
            return "Ferry looks through the game's folders for its anti-cheat (Easy Anti-Cheat, BattlEye, or kernel-level ones like Riot Vanguard, nProtect GameGuard, XIGNCODE, EA Anti-Cheat or ACE) and checks the game on AreWeAntiCheatYet's list (areweanticheatyet.com), which Ferry downloads, so no game names are sent. Then it says plainly whether online play can work. Kernel-level anti-cheat runs inside Windows itself and can't run on a Mac at all. If the list says the anti-cheat doesn't work on Linux, or the developer blocks Linux players, it won't work in Ferry either. Easy Anti-Cheat in a game that allows Linux players (as on Steam Deck) can work on MetalSharp Wine's Linux engine: Troubleshoot offers Anti-cheat (Linux engine), a beta that sets the engine to Mullion and runs the game in a Windows environment of its own; a Steam game then connects to the Steam in Ferry, which must be running and signed in. Once it's on and Easy Anti-Cheat still stops it, the reason is in its own log at the end of the game's log, and after a force quit wait a minute before starting again. BattlEye isn't tested on the Linux engine yet. Single-player or offline modes may still work."
        case .vrHeadset:
            return "VR games reach a headset through MetalVR (an optional download, Apple-silicon Macs only) and only on the Mullion engine. Offers, in order: switching the game's engine to Mullion if it isn't on it, installing MetalVR (Settings ▸ Components) and turning on the game's VR (Beta) switch. VR is a beta in Ferry: it hasn't been tried with every headset. Then it needs the headset set in the game's settings (VR headset, and for a Quest or another ALVR headset its Headset name, as the ALVR app on the headset shows it) and the headset ready before the game starts: the ALVR app open on the headset, or a headset plugged into the Mac. Ferry starts MetalVR's server with the game and stops it when the last VR game closes. See the doc on VR games."
        case .fileDialog:
            return "Mac Open and Save panels come with Ferry's Wine Engine (beta), version 11.23-ferry2 or later; on other engines Windows programs get Windows dialogs. On that engine Troubleshoot offers turning on Mac Open and Save panels (on by default), or says to update the engine in Settings ▸ Engines. Some dialogs stay Windows' on purpose: the program asks for something the Mac panel can't do (its own hook or layout, extra buttons or text boxes, a name that doesn't exist yet in an Open dialog), or a full-screen game has taken over the display. The game's log then has a line starting macpanel: fallback: with the reason, and Ferry lists it under Found in the log. Those dialogs are Explorer-style when Explorer file dialogs is on and that window can show them (also for the full-screen case); dialogs with extra buttons, lists or text boxes, and folder pickers, get Wine's simpler one."
        case .notifications:
            return "Mac notifications for Windows programs come with Ferry's Wine Engine (beta), version 11.23-ferry2 or later; on other engines Windows programs' notifications don't show. On that engine Troubleshoot offers turning on Notifications as Mac notifications (on by default), or says to update the engine. The first notification makes macOS ask once whether Ferry Notifications may send notifications: click Allow. If it was refused or turned off, turn it on in System Settings ▸ Notifications ▸ Ferry Notifications; Troubleshoot has a button that opens it. Until it's allowed, and with the setting off, notifications show as Wine's small balloon at the top right of the screen. Focus modes can hide banners too."
        case .noDLSS:
            return "DLSS runs on Apple's MetalFX on two engines, with DLSS via MetalFX on in the game's settings (off by default), for games that come with DLSS: then choose DLSS in the game's own graphics settings. D3DMetal gives Super Resolution only. Mullion (MetalSharp Wine) runs Super Resolution with its Mullion, DXVK or VKD3D-Proton renderer, and Ray Reconstruction and Frame Generation, when the game offers them, with Mullion or VKD3D-Proton; not with WineD3D. On Mullion, Ferry sets the game up only when nvngx_dlss.dll, nvngx_dlssd.dll or sl.interposer.dll is in the game's folders where MetalSharp Wine looks (the program's folder, a Steam game's folder, or an Unreal Engine game's folder): at each start it puts a .metalsharp/launch.env file next to the program, so MetalSharp Wine shows the game an NVIDIA graphics card. Ferry removes it at the next start after the setting is turned off; a game removed from Ferry or pointed at another program keeps it. It never changes a launch.env it didn't write (MetalSharp's own app writes one too). Offers turning on DLSS via MetalFX on D3DMetal, Mullion's renderer when it is set to WineD3D, and switching to Mullion from other engines (and from D3DMetal for Ray Reconstruction or Frame Generation). On Mullion it only says where the switch is: turning it on writes a file into the game's folder, so only the person does that. Not on the Linux engine. The log says when Ferry set a game up, or why it couldn't."
        case .streaming:
            return "Playing on a phone, tablet or TV uses Sunshine on the Mac (an optional download in Settings ▸ Components, LizardByte's own signed app) and Moonlight on the other device. Offers installing Sunshine if it isn't, then the System Settings panes Sunshine needs, each with a button: Privacy & Security ▸ Local Network (Moonlight can't find or reach the Mac without it; the other device must be on the same Wi-Fi and the Mac awake; school, work and public Wi-Fi usually stop devices reaching each other, so use a home network or the phone's Personal Hotspot with the Mac joined to it; Moonlight can add the Mac by its IP address), Moonlight saying the device isn't paired or authorized (it was paired more than once and Sunshine refuses a device with several pairings: Settings ▸ Streaming says so and Remove Extra Pairings keeps the newest), Screen Recording (black picture; the Mac's sound is allowed in the same pane) and Accessibility (touch, keyboard and mouse do nothing; newer macOS may call it Device Control and Data Access). After a change, Restart Sunshine in Settings ▸ Streaming (macOS applies a permission only to a fresh start; Sunshine's own Restart keeps its first process; by hand, Control-click its menu-bar icon ▸ Quit and open it again). Settings ▸ Streaming also has the setup checklist, pairing with the PIN Moonlight shows, and what Sunshine's log says macOS refused. Sunshine on a Mac passes on touch, keyboard and mouse; a controller at the other device needs LizardByte's separate, paid virtual controller driver, which Ferry doesn't install. Sunshine reads the game list when it starts, so after adding or removing games, Restart Sunshine."
        case .dx12Intel:
            return "Intel Macs only. DirectX 12 games run there with MetalVulkan, an optional download (Settings ▸ Components) with MetalVulkan's vkd3d-proton and its MoltenVK, on Ferry's Wine Engine (beta), on Macs with AMD graphics that support Metal 3 and macOS 15 or later; it's greyed with what it needs on other Macs, and Intel's own graphics don't qualify. 64-bit games only. Offers, in order: installing MetalVulkan (greyed with what the Mac lacks), switching the game to Ferry's Wine Engine with DirectX 12 through vkd3d-proton on (greyed until that engine is installed), or turning that setting on when the game is already on the engine. Ferry puts d3d12, d3d12core, dxgi, d3d11 and d3d10core next to the game's program at each start and keeps Wine's fixme messages off (with them on, MetalVulkan's vkd3d-proton crashes); a DLL the game came with is left alone and used instead, and the log says so. Then showing the log. It hasn't been tried on a real Intel Mac yet."
        case .pointerShows:
            return "On the Mach9 engine, offers Exclusive full-screen mode: Mach9 normally shows full screen at a scaled, virtual resolution, keeping the mouse in the game but leaving the Mac's pointer drawn; exclusive full screen lets the game hide it, and the screen switches resolution while it runs. Otherwise click once inside the window so it is the active app (macOS only lets the app in front hide the pointer; the pointer returns while the game's own menus are open), or switch engine."
        case .clicksTooLow:
            return "Also for a mouse that is offset or misaligned, or a picture at the wrong size, in full screen: clicks land lower than the pointer, often more so further down the screen. Offers, in order: for an Xbox PC game (Microsoft GDK), a note that Ferry corrects the size by itself about 3 seconds after the game goes full screen while it starts, and once more about 10 seconds after (new in Ferry 1.6.1); leaving full screen and going into it again, which gets the size right on any engine, with the game's own full-screen key or setting, or the green window button; on Ferry's Wine Engine older than \(GameSettings.fullScreenClicksVersion), updating it in Settings ▸ Engines, since programs that start in full screen with a smaller resolution could sit too low there; then, except for Xbox PC games, switching engine."
        }
    }
    var icon: String {
        switch self {
        case .blackScreen: return "rectangle.fill"
        case .blackObjects: return "cube.transparent"
        case .vanishingObjects: return "eye.slash"
        case .blurryTextures: return "photo"
        case .crashes: return "xmark.octagon"
        case .missingFile: return "doc.questionmark"
        case .lowSpace: return "externaldrive.badge.exclamationmark"
        case .slow: return "tortoise"
        case .vsync: return "rectangle.split.3x1"
        case .sound: return "speaker.wave.2"
        case .noMusic: return "music.note"
        case .garbledText: return "character.bubble"
        case .multiplayer: return "person.2"
        case .blankLauncher: return "macwindow"
        case .mouseStuck: return "cursorarrow.rays"
        case .pointerShows: return "cursorarrow"
        case .clicksTooLow: return "cursorarrow.click"
        case .antiCheat: return "checkmark.shield"
        case .vrHeadset: return "visionpro"
        case .fileDialog: return "folder"
        case .notifications: return "bell.badge"
        case .noDLSS: return "wand.and.stars"
        case .streaming: return "tv"
        case .dx12Intel: return "cpu"
        }
    }
}

struct SettingChange: Equatable { let key: String; let value: String }
struct PickerChoice: Equatable { let value: String; let label: String }
enum OpenTarget: Equatable {
    case desktopAndDock, battery, log, ferryStorage, macStorage, notifications, streamingSettings
    case macPrivacy(String)
}

struct FixStep: Equatable {
    enum Action: Equatable {
        case settings([SettingChange])
        case picker(key: String, choices: [PickerChoice])
        case install(component: String, then: [SettingChange])
        case library(component: String)
        case open(OpenTarget)
        case note
    }
    let id: String
    let title: String
    let detail: String
    let action: Action
    let button: String
    let inEffect: Bool
    var afterInstall = FixStep.turnOn
    var needs: String? = nil

    static let turnOn = String(localized: "Turn On")
    static let turnOff = String(localized: "Turn Off")
}

struct FixContext {
    var setting: SettingContext
    var fallbackOrder: [EngineID]
    var lowPowerMode: Bool
    var rovSeen: Bool
    var learnedTessellation: Int?
    var usesUpstreamDXMT: Bool
    var componentInstalled: Set<String>
    var freeBytes: Int64? = nil
    var antiCheat = AntiCheat.Report()
    var isSteamEntry = false
    var shipsDLSS: Bool? = nil
    var rockstarLauncher = false

    var hasEasyAntiCheat: Bool {
        get { antiCheat.hasEasyAntiCheat }
        set {
            antiCheat.found.removeAll { $0 == AntiCheat.easyAntiCheat }
            if newValue { antiCheat.found.append(AntiCheat.easyAntiCheat) }
        }
    }
}

enum TroubleshootFixes {
    static func steps(for symptom: Symptom, _ c: FixContext) -> [FixStep] {
        var b = Builder(c)
        let s = c.setting.settings, engine = c.setting.engine, noun = localizedNoun(c.setting.noun)
        switch symptom {
        case .blackScreen:
            if engine == .d3dmetal { b.hideROV(first: true); b.nvidia() }
            b.dxmt()
            b.dgVoodoo()
            b.switchEngine()
            b.note(String(localized: "Still black? Show the log from its settings and check for errors, or ask for help with the log."))
        case .blackObjects:
            b.note(String(localized: "The first time a game needs a material or effect, its shader has to be translated for Metal and built. Until it's ready, many games draw nothing there. It gets faster every session: quit from the game's own menu so the built shaders are saved."))
            if engine == .d3dmetal { b.hideROV(first: false) }
            if engine == .mach9 && c.setting.arch != .x86 && [.dx11, .dx12].contains(c.setting.drawsWith) && c.setting.rosettaAvailable {
                b.engineStep(.d3dmetal, why: String(localized: "D3DMetal turns DirectX 11 and 12 shaders straight into Metal with Apple's own converter, much faster than Mach9's route through Vulkan."))
            }
            b.frameLimit(why: String(localized: "Leaves the processor and graphics room to build shaders while you play."))
        case .vanishingObjects:
            b.note(String(localized: "When things blink, disappear, or only show from certain angles or spots, the Mac's graphics chip is usually refusing to draw them: often because the \(noun) asks for more shape detail (DirectX 11 tessellation) than Apple's graphics chips can draw at once."))
            b.tessellation()
            if c.setting.graphics.hasDX9Fallback {
                b.toggle("usedx9", String(localized: "Use DirectX 9"),
                         String(localized: "The \(noun)'s older DirectX 9 renderer has no tessellation, so nothing gets refused, at the cost of the DirectX 10 and 11 extras."),
                         key: "useDX9", isOn: s.useDX9)
            }
            b.switchEngine()
            b.note(String(localized: "Also try turning tessellation, or the \(noun)'s geometry or detail level, down or off in its own graphics settings."))
        case .blurryTextures:
            b.note(String(localized: "Many games start with low-detail textures and swap in sharp ones while you play. When they stay blurry, the part of the game that loads them is stuck, or the game thinks there's too little video memory."))
            if c.setting.applies("fastSync") && c.setting.needs("fastSync") == nil {
                b.toggle("fastsync", String(localized: "Fast Sync"),
                         String(localized: "With Fast Sync on, a busy part of the \(noun) can keep a shared lock to itself, so the part that loads sharp textures never gets its turn. Turning it off fixed textures that stayed blurry in testing; it can cost a little speed."),
                         key: "fastSync", isOn: s.fastSync, suggest: false)
            }
            if s.dxvkD3D9 && engine != .mach9 && s.dxvkVideoMemory != 2048 {
                b.add("dxvkmem", String(localized: "Video memory (DXVK)"), String(localized: "Games told they have little video memory pick low-detail textures. This tells it there's 2 GB."),
                      .settings([SettingChange(key: "dxvkVideoMemory", value: "2048")]), button: String(localized: "Use 2 GB"))
            }
            b.note(String(localized: "Check the \(noun)'s own texture quality setting too: changing its DirectX version or graphics card can reset it to low."))
            b.switchEngine()
        case .crashes:
            if c.setting.applies("fullMemory32") {
                b.toggle("laa", c.setting.title("fullMemory32"), c.setting.info("fullMemory32"), key: "fullMemory32", isOn: s.fullMemory32)
            }
            if c.setting.applies("reportMultiplyAdd"), c.setting.needs("reportMultiplyAdd") == nil {
                b.toggle("dx9caps", c.setting.title("reportMultiplyAdd"), c.setting.info("reportMultiplyAdd"), key: "reportMultiplyAdd", isOn: s.reportMultiplyAdd)
            }
            if c.setting.applies("reportAllDX9Features"), c.setting.needs("reportAllDX9Features") == nil {
                b.toggle("dx9caps-all", c.setting.title("reportAllDX9Features"), c.setting.info("reportAllDX9Features"), key: "reportAllDX9Features",
                         isOn: s.reportAllDX9Features)
            }
            if engine == .d3dmetal { b.nvidia() }
            if c.setting.graphics.hasDX9Fallback {
                b.toggle("usedx9", String(localized: "Use DirectX 9"),
                         String(localized: "Many \(c.setting.graphics.label) games from around 2006–2010 also have a DirectX 9 renderer, which every engine runs more reliably. This hides DirectX 10 and 11 so the \(noun) uses it. Turn it off again if the \(noun) won't start, since not every game still has one."),
                         key: "useDX9", isOn: s.useDX9)
            }
            b.dxmt()
            b.dgVoodoo()
            b.switchEngine()
            b.add("log", String(localized: "Show the log"), String(localized: "The last lines usually say what went wrong."), .open(.log), button: String(localized: "Show Log"))
        case .missingFile:
            b.note(String(localized: "After each run, Ferry reads the \(noun)'s log. When it names a missing file that comes with a library Ferry installs, it's listed under Found in the log, with a button that installs it."))
            b.add("libraries", String(localized: "Reinstall Windows Libraries"),
                  String(localized: "Puts back everything Ferry installs into the \(noun)'s Windows environment: Visual C++, DirectX, .NET and the rest. It can take a few minutes."),
                  .library(component: "visualCpp"), button: String(localized: "Reinstall"))
            b.note(String(localized: "Visual C++: at each start of Ferry and after each engine update, Ferry checks the ready-made Windows environments new programs are copied from, and installs again any Visual C++ runtime that's still Wine's own stand-in there, once per engine version. Programs added afterwards get it; one already in Ferry needs Reinstall Windows Libraries."))
            b.add("log", String(localized: "Show the log"), String(localized: "A line ending in \"not found\" names the missing file."), .open(.log), button: String(localized: "Show Log"))
            b.note(String(localized: "If the file isn't part of Windows or of a library Ferry installs, it normally comes with the \(noun): check its whole folder was copied or extracted."))
        case .lowSpace:
            let free: String
            switch (c.freeBytes, DiskSpace.level(free: c.freeBytes)) {
            case (nil, _): free = String(localized: "Ferry couldn't read how much space is free.")
            case (let bytes?, .ok): free = String(localized: "This Mac has \(DiskSpace.text(bytes)) free, which is enough now.")
            case (let bytes?, .low): free = String(localized: "This Mac has \(DiskSpace.text(bytes)) free, which is low.")
            case (let bytes?, _): free = String(localized: "This Mac has \(DiskSpace.text(bytes)) free, which is almost none.")
            }
            b.note(sentences(free, String(localized: "Windows programs write saves, logs, shader caches and settings as they run; without room they crash, close right after starting, or lose progress, and may not manage to write the log that says why.")))
            b.add("ferrystorage", String(localized: "Free up space in Ferry"),
                  String(localized: "Old Windows environments from engines games no longer use, and leftovers from removed programs. Deleting them never touches saves."),
                  .open(.ferryStorage), button: String(localized: "Review Storage"))
            b.add("macstorage", String(localized: "Free up space on your Mac"),
                  String(localized: "macOS lists what takes the most room, and empties the Trash: files you deleted still use space until it's emptied."),
                  .open(.macStorage), button: String(localized: "Storage Settings"))
            b.note(String(localized: "Keep at least 3 GB free to play, and about 6 GB per engine while an engine updates. Then start the \(noun) again: the next start puts back anything Ferry couldn't copy while the disk was full."))
            b.add("log", String(localized: "Still not starting?"), String(localized: "With room again, the log shows what goes wrong."), .open(.log), button: String(localized: "Show Log"))
        case .slow:
            b.lowPower()
            b.frameLimit(why: String(localized: "Steadier frame pacing, and less heat and battery use."))
            if engine == .mach9 && c.setting.drawsWith == .dx9 {
                b.toggle("metalfx", String(localized: "MetalFX upscaling"), String(localized: "Renders at 75% resolution and upscales with MetalFX."), key: "metalFX", isOn: s.metalFX)
            }
            b.d3d8Metal()
            b.fastSyncOn()
            if [EngineID.dxvk, .wined3d].contains(c.setting.path) { b.dxmt() }
            b.note(String(localized: "Close other apps while playing, especially on a Mac with 8 GB of memory: when memory runs short, macOS moves data to disk and games stutter."))
            b.note(String(localized: "To see what holds the Mac back, open Task Manager ▸ Performance while the \(noun) runs: whichever of the processor, memory pressure or graphics chip sits at its limit is the one to ease. A line on the graphs marks when it started."))
        case .vsync:
            if let needs = c.setting.needs("vsync") {
                b.note(String(localized: "\(c.setting.title("vsync")): \(needs)", comment: "A setting, and what it needs before it can be turned on"))
            } else if c.setting.applies("vsync") && !s.vsync {
                b.toggle("vsync", c.setting.title("vsync"), c.setting.info("vsync"), key: "vsync", isOn: s.vsync)
            }
            if [EngineID.wined3d, .auto].contains(c.setting.path) {
                b.note(String(localized: "On WineD3D, a dxgi.dll in the \(noun)'s folder isn't loaded unless it's Ferry's VSync helper, with VSync on or off: Wine's own is used. A \(noun) that needs its own (ReShade or a mod) gets it when the mod is installed with Ferry's Mods window, or with WINEDLLOVERRIDES=dxgi=n,b in its Environment variables."))
            }
            b.note(String(localized: "Some games sync or cap their frames themselves and override Ferry's: check the \(noun)'s own VSync and frame rate settings too."))
        case .sound:
            b.frameLimit(why: String(localized: "Crackling usually means the processor is fully busy and the sound misses its deadline. A frame limit gives it room."))
            b.lowPower()
            b.note(String(localized: "Close other apps while playing. In our testing, crackling lined up with the processor being fully loaded and memory being moved to disk."))
        case .noMusic:
            if c.setting.arch == .x86 {
                b.component(ComponentName.legacyDirectX, "dmusic", String(localized: "Microsoft's DirectMusic"),
                            String(localized: "Many games from around 1998–2005 play their music with DirectMusic, and Wine's version is incomplete, so the music is silent or the \(noun) crashes when it starts. This uses Microsoft's instead."),
                            changes: [SettingChange(key: "nativeDirectMusic", value: "on")], isOn: s.nativeDirectMusic)
            }
            b.switchEngine()
            b.note(String(localized: "Also check the \(noun)'s own sound settings: some games turn music off, or pick a sound device that isn't there, after their first start."))
        case .garbledText:
            b.language()
            b.note(String(localized: "This is for games made for one language, often Japanese, Chinese, Korean or Russian, that write text in its old character set. It doesn't change the language the \(noun) itself uses; that's in its own settings, if it has one."))
        case .multiplayer:
            if c.setting.arch == .x86 {
                b.component(ComponentName.legacyDirectX, "dplay", String(localized: "Microsoft's DirectPlay"),
                            String(localized: "Many older games run their LAN and online multiplayer through DirectPlay, and Wine's version is incomplete: the multiplayer menu fails, crashes or finds no games. This uses Microsoft's instead."),
                            changes: [SettingChange(key: "nativeDirectPlay", value: "on")], isOn: s.nativeDirectPlay)
            }
            if c.antiCheat.labels.isEmpty {
                b.note(sentences(String(localized: "If the Mac asks whether to allow incoming connections, click Allow, or other players can't reach your game."), AntiCheat.multiplayerNote))
            } else {
                b.note(String(localized: "If the Mac asks whether to allow incoming connections, click Allow, or other players can't reach your game."))
                b.antiCheatVerdict()
            }
        case .antiCheat:
            b.antiCheatVerdict()
        case .vrHeadset:
            b.note(String(localized: "PC VR games reach a headset through MetalVR, an optional download that works on Apple-silicon Macs and the Mullion engine only."))
            if engine != .mullion {
                b.engineStep(.mullion, why: String(localized: "MetalVR works with games on the Mullion engine only."))
            }
            b.component(ComponentName.metalVR, "metalvr", c.setting.title("vrMetalVR"), c.setting.info("vrMetalVR"),
                        changes: (engine == .mullion ? [] : [SettingChange(key: "engine", value: EngineID.mullion.rawValue)]) + [SettingChange(key: "vrMetalVR", value: "on")], isOn: s.vrMetalVR)
            b.note(String(localized: "Then pick the headset in the \(noun)'s settings (VR headset). For a Quest or another ALVR headset, type the name its ALVR app shows into Headset name, and open the app before you start the \(noun). A headset plugged into the Mac must be connected first."))
        case .mouseStuck:
            b.note(String(localized: "To get out now: press Esc, or click once. While you drag a Windows program's window, Windows keeps the mouse inside it until the button is released; if the Mac snaps the window into place mid-drag, Wine can miss the release."))
            b.add("tiling", String(localized: "Turn off window tiling"), String(localized: "Stops the Mac snapping windows when they're dragged to a screen edge, which is what usually causes this. It affects every app; you can still tile from the green button's menu."),
                  .open(.desktopAndDock), button: String(localized: "Desktop & Dock"))
            if s.captureFullscreen {
                b.toggle("exclusive", String(localized: "Exclusive full-screen mode"), String(localized: "It's on for this program. It lets Wine take over the display and hold the mouse whenever a window covers the screen, which suits games but traps the mouse in apps."),
                         key: "captureFullscreen", isOn: s.captureFullscreen, suggest: false)
            }
        case .pointerShows:
            if engine == .mach9 {
                b.toggle("exclusive", String(localized: "Exclusive full-screen mode"),
                         s.captureFullscreen
                            ? String(localized: "It's on for this \(noun), which lets it hide the Mac's pointer. If the pointer still shows, try the steps below.")
                            : String(localized: "Mach9 normally shows full-screen programs at a scaled, virtual resolution. In that mode it keeps the mouse in the \(noun) but can leave the Mac's pointer on screen. Exclusive full-screen lets the \(noun) hide it; the screen switches resolution when the \(noun) starts and quits."),
                         key: "captureFullscreen", isOn: s.captureFullscreen)
            }
            if engine != .mach9 || s.captureFullscreen {
                b.note(String(localized: "Click once inside its window so it's the active app: macOS only lets the app in front hide the pointer. If its own menus use the mouse, the pointer comes back while they're open."))
                b.switchEngine()
            }
        case .clicksTooLow:
            if c.setting.isGDK {
                b.note(String(localized: "When an Xbox PC game goes full screen while it starts, Ferry corrects its size by itself about 3 seconds later, and once more after about 10 seconds. If it's still wrong then, do this:"))
            }
            b.note(String(localized: "Leave full screen, then go into it again: that gets the size right. Use the full-screen key or setting of the game or app itself, or the green window button if its window has one."))
            if engine == .ferry, let version = c.setting.ferryEngineVersion, EngineReleases.isNewer(GameSettings.fullScreenClicksVersion, than: version) {
                b.note(String(localized: "Before version \(GameSettings.fullScreenClicksVersion) of Ferry's Wine Engine, a program that starts in full screen with a smaller resolution can sit too low, so some clicks land lower than the pointer. Update it in Settings ▸ Engines."))
            }
            if !c.setting.isGDK { b.switchEngine() }
        case .blankLauncher:
            if c.setting.webView2Installed {
                b.toggle("webview2", String(localized: "WebView2 for launchers"),
                         sentences(webView2Why, String(localized: "This points it at Ferry's shared copy.")),
                         key: "webView2", isOn: s.webView2)
            } else {
                b.add("webview2", String(localized: "Install WebView2"),
                      sentences(webView2Why, String(localized: "Ferry installs it once (about 215 MB) and shares it between games; afterwards, turn on WebView2 for launchers here or in the game's settings.")),
                      .install(component: ComponentName.webView2, then: []), button: String(localized: "Install"))
            }
            b.ferryEngineForLaunchers()
            b.switchEngine()
            b.note(String(localized: "WebView2 doesn't work for every launcher under Wine. If it stays blank, look for the launcher's offline mode, or add the game's own .exe to Ferry to start it without the launcher."))
        case .fileDialog:
            guard b.macFeature("macFilePanels", "macpanels", what: String(localized: "Mac Open and Save panels")) else { break }
            b.note(sentences(String(localized: "Some dialogs stay Windows' on purpose: the \(noun) asks for something the Mac panel can't do, such as its own hook or layout, extra buttons or text boxes, or typing the name of a file that doesn't exist yet in an Open dialog. A full-screen \(noun) that has taken over the display gets the Windows dialog too, since a Mac panel would be hidden behind it. The log then has a line starting \"macpanel: fallback:\" with the reason."),
                             s.explorerFileDialogs ? "" : String(localized: "Turning on Explorer file dialogs makes those easier to use.")))
            b.add("log", String(localized: "Show the log"), String(localized: "Look for \"macpanel: fallback:\" to see why a dialog stayed Windows'."), .open(.log), button: String(localized: "Show Log"))
        case .notifications:
            guard b.macFeature("macNotifications", "macnotifications", what: String(localized: "Notifications as Mac notifications")) else { break }
            b.add("allow", String(localized: "Allow Ferry Notifications"),
                  String(localized: "The first notification makes macOS ask once: \"“Ferry Notifications” Notifications\". Click Allow. If you didn't, or turned it off later, turn on Allow Notifications in System Settings ▸ Notifications ▸ Ferry Notifications. Until then, the \(noun)'s notifications show as Wine's small balloon at the top right of the screen."),
                  .open(.notifications), button: String(localized: "Notification Settings"))
            b.note(String(localized: "A Focus mode, such as Do Not Disturb, can hide the banners too; they're still in Notification Center."))
        case .noDLSS:
            b.dlss()
        case .streaming:
            b.streaming()
        case .dx12Intel:
            b.dx12Intel()
        }
        if c.rockstarLauncher {
            b.steps.insert(FixStep(id: "rockstar", title: "", detail: rockstarNote, action: .note, button: "", inEffect: false), at: 0)
        }
        return b.steps
    }

    static func isRockstarLauncher(_ exePath: String) -> Bool {
        let path = exePath.lowercased().replacingOccurrences(of: "\\", with: "/")
        return path.hasSuffix("/rockstar-games-launcher.exe") || path == "rockstar-games-launcher.exe"
            || path.contains("/rockstar games/launcher/")
    }

    static var rockstarNote: String {
        String(localized: "Rockstar's installer stops at Preparing to Install under Wine, and the launcher can't open without the Social Club it would install. Rockstar games bought on Steam install the launcher through Steam instead; that hasn't been tested in Ferry yet.")
    }

    static let webView2Why = String(localized: "Many newer launchers draw their window or login page as a web page with Microsoft's WebView2.")

    static func apply(_ changes: [SettingChange], to settings: inout GameSettings) {
        for change in changes {
            guard let entry = SettingsCatalog.entry(change.key),
                  let value = SettingValue(text: change.value, like: entry.get(settings)) else { continue }
            entry.set(&settings, value)
        }
    }

    private enum ComponentName {
        static let dxmt = "dxmt", legacyDirectX = "legacyDirectX", dgVoodoo = "dgVoodoo", webView2 = "webView2", metalVR = "metalVR", sunshine = "sunshine"
        static let metalVulkan = "metalVulkan"
    }

    private struct Builder {
        let c: FixContext
        var steps: [FixStep] = []
        private var notes = 0
        init(_ c: FixContext) { self.c = c }
        private var s: GameSettings { c.setting.settings }
        private var noun: String { localizedNoun(c.setting.noun) }
        private var engine: EngineID { c.setting.engine }

        mutating func add(_ id: String, _ title: String, _ detail: String, _ action: FixStep.Action, button: String, inEffect: Bool = false,
                          afterInstall: String = FixStep.turnOn, needs: String? = nil) {
            if c.setting.onLinuxEngine {
                let keys: [String]
                switch action {
                case .settings(let changes), .install(_, let changes): keys = changes.map(\.key)
                case .picker(let key, _): keys = [key]
                default: keys = []
                }
                if keys.contains(where: { !SettingsCatalog.linuxEngineKeys.contains($0) }) { return }
                if case .library = action { return }
            }
            if Platform.isIntel {
                switch action {
                case .settings(let changes), .install(_, let changes):
                    if changes.contains(where: { $0.key == "engine" && EngineID(rawValue: $0.value)?.offeredHere == false }) { return }
                default: break
                }
                if case .install(let component, _) = action, Component(rawValue: component)?.listedHere == false { return }
            }
            steps.append(FixStep(id: id, title: title, detail: detail, action: action, button: button, inEffect: inEffect, afterInstall: afterInstall,
                                 needs: needs))
        }

        mutating func note(_ text: String) {
            notes += 1
            add("note\(notes)", "", text, .note, button: "")
        }

        mutating func toggle(_ id: String, _ title: String, _ detail: String, key: String, isOn: Bool, suggest: Bool = true) {
            add(id, title, detail, .settings([SettingChange(key: key, value: suggest ? "on" : "off")]),
                button: suggest ? FixStep.turnOn : FixStep.turnOff, inEffect: isOn == suggest)
        }

        mutating func component(_ component: String, _ id: String, _ title: String, _ detail: String, changes: [SettingChange], isOn: Bool) {
            if c.componentInstalled.contains(component) {
                add(id, title, detail, .settings(changes), button: FixStep.turnOn, inEffect: isOn)
            } else {
                add(id, title, detail, .install(component: component, then: changes), button: String(localized: "Install"))
            }
        }

        mutating func streaming() {
            if !c.componentInstalled.contains(ComponentName.sunshine) {
                add("sunshine", String(localized: "Install Sunshine"),
                    String(localized: "Moonlight on a phone, tablet or TV plays from Sunshine on this Mac. Ferry installs LizardByte's own app (about 40 MB) and lists your games in it."),
                    .install(component: ComponentName.sunshine, then: []), button: String(localized: "Install"),
                    needs: Component(rawValue: ComponentName.sunshine)?.needs)
            }
            func permission(_ id: String, _ p: Sunshine.Permission, _ title: String, _ detail: String, button: String) {
                add(id, title, detail, .open(.macPrivacy(p.rawValue)), button: button)
            }
            permission("network", .localNetwork, String(localized: "Let Moonlight find this Mac"),
                       String(localized: "Turn on Sunshine in Privacy & Security ▸ Local Network. Keep the other device on the same Wi-Fi as the Mac, and the Mac awake. If the Mac asks whether Sunshine may accept incoming connections, click Allow. Moonlight can also add the Mac by its IP address."),
                       button: String(localized: "Local Network Settings"))
            note(String(localized: "The device must be on the same Wi-Fi as this Mac. School, work and public Wi-Fi usually stop devices reaching each other: use a home network, or the phone's Personal Hotspot with the Mac joined to it."))
            add("duplicates", String(localized: "Moonlight says the device isn't paired or authorized"),
                String(localized: "The same device was paired more than once (for example after a pairing that looked like it failed), and Sunshine refuses a device with several pairings. Settings ▸ Streaming says so and has Remove Extra Pairings, which keeps the newest."),
                .open(.streamingSettings), button: String(localized: "Open Streaming Settings"))
            permission("screen", .screenRecording, String(localized: "Black picture, or no sound"),
                       String(localized: "Turn on Sunshine in Privacy & Security ▸ Screen Recording. On newer macOS the same pane also lists it for the Mac's sound."),
                       button: String(localized: "Screen Recording Settings"))
            permission("input", .accessibility, String(localized: "Touch, keyboard or mouse do nothing"),
                       String(localized: "Turn on Sunshine in Privacy & Security ▸ Accessibility (on newer macOS it may be called Device Control and Data Access)."),
                       button: String(localized: "Accessibility Settings"))
            note(String(localized: "After changing any of these, click Restart Sunshine in Settings ▸ Streaming: macOS applies them only when Sunshine starts again, and Sunshine's own Restart keeps its first process. Do the same after adding or removing games: Sunshine reads the list when it starts."))
            add("streamingsettings", String(localized: "Settings ▸ Streaming"),
                String(localized: "Sunshine's steps, pairing a device with the PIN Moonlight shows, and what Sunshine's log says macOS refused."),
                .open(.streamingSettings), button: String(localized: "Open Streaming Settings"))
            note(String(localized: "Sunshine on a Mac passes on the other device's touch, keyboard and mouse. A controller held at the other device needs LizardByte's separate, paid virtual controller driver, which Ferry doesn't install. A controller connected to the Mac itself works as usual."))
        }

        mutating func hideROV(first: Bool) {
            add("rov", String(localized: "Hide ROV support"),
                sentences(c.rovSeen ? String(localized: "Ferry saw this \(noun) draw with ROV.") : "",
                          String(localized: "Some DirectX 12 games use a drawing method called ROV, which D3DMetal says it supports but can show as black. This tells the game it isn't available (and reports an NVIDIA card), so it uses its ordinary method."),
                          first ? String(localized: "Fixed a black screen in testing.") : ""),
                .settings([SettingChange(key: "reportNVIDIA", value: "on"), SettingChange(key: "hideROV", value: "on")]),
                button: FixStep.turnOn, inEffect: s.hideROV)
        }

        mutating func nvidia() {
            toggle("nvidia", String(localized: "Report graphics card as NVIDIA"),
                   sentences(String(localized: "D3DMetal tells games the Mac has an AMD card. Some games take AMD-only paths or workarounds that crash or draw wrong on a Mac; this makes them see an NVIDIA card instead."),
                             s.hideROV ? String(localized: "Hide ROV support needs it, so turning it off turns that off too.") : ""),
                   key: "reportNVIDIA", isOn: s.reportNVIDIA)
        }

        mutating func dxmt() {
            guard [GraphicsAPI.dx10, .dx11].contains(c.setting.graphics) && c.setting.rosettaAvailable && c.setting.sharedEnvironmentOwner == nil
                    && !c.setting.isGDK else { return }
            let path = c.setting.path
            let keepsEngine = [EngineID.dxvk, .wined3d].contains(path)
            let instead = path == .mullion ? String(localized: "Mullion's own DXMT, so it can work where that crashes")
                : path == .mach9 ? String(localized: "Mach9's own DXMT, so it can work where that crashes")
                : path == .wined3d ? String(localized: "WineD3D, which draws DirectX 10 and 11 through OpenGL")
                : path == .dxvk ? String(localized: "DXVK, which draws them through Vulkan") : String(localized: "D3DMetal, so it can work where that crashes")
            let does = keepsEngine
                ? (s.useDX9 ? String(localized: "This turns it on, and turns Use DirectX 9 off.") : String(localized: "This turns it on."))
                : (s.useDX9 ? String(localized: "This moves the \(noun) to the DXVK engine (Wine Staging, through Rosetta) with DXMT drawing, and turns Use DirectX 9 off.")
                    : String(localized: "This moves the \(noun) to the DXVK engine (Wine Staging, through Rosetta) with DXMT drawing."))
            let detail = sentences(String(localized: "The newest DXMT, from its own project, draws DirectX 10 and 11 straight to Metal, instead of \(instead)."),
                                   does, String(localized: "Experimental."))
            let changes = (keepsEngine ? [] : [SettingChange(key: "engine", value: EngineID.dxvk.rawValue)])
                + [SettingChange(key: "useDX9", value: "off"), SettingChange(key: "dxmtUpstream", value: "on")]
            if c.componentInstalled.contains(ComponentName.dxmt) {
                add("dxmt", String(localized: "Try DXMT (beta)"), detail, .settings(changes), button: String(localized: "Try It"), inEffect: c.usesUpstreamDXMT)
            } else {
                add("dxmt", String(localized: "Try DXMT (beta)"), detail, .install(component: ComponentName.dxmt, then: changes), button: String(localized: "Install"),
                    afterInstall: String(localized: "Try It"))
            }
        }

        mutating func dgVoodoo() {
            guard c.setting.arch == .x86 && (c.setting.graphics == .unknown || s.cncDdraw || s.dgVoodoo) else { return }
            component(ComponentName.dgVoodoo, "dgvoodoo", String(localized: "Old 3D game fix (dgVoodoo2)"),
                      sentences(String(localized: "For 3D games from the late 1990s that use 3dfx Glide or DirectX 1–7: draws them through DirectX 11 instead. Experimental under Wine: turn it off if it makes things worse."),
                                s.cncDdraw ? String(localized: "Turns cnc-ddraw off, since both replace the same file.") : ""),
                      changes: [SettingChange(key: "dgVoodoo", value: "on"), SettingChange(key: "cncDdraw", value: "off")], isOn: s.dgVoodoo)
        }

        mutating func tessellation() {
            guard engine == .mach9 && c.setting.drawsWith == .dx11 && s.mach9Direct3D != "wined3d" else { return }
            let learned = c.learnedTessellation ?? SettingsCatalog.autoTessellationStart
            let levels = SettingsCatalog.tessellationLevels
            let choices = [PickerChoice(value: "0", label: String(localized: "Automatic (\(learned))"))]
                + levels.filter { $0 < 64 }.map { PickerChoice(value: String($0), label: $0 == levels[0] ? String(localized: "\($0) (lowest)") : "\($0)") }
            add("tess", String(localized: "Tessellation detail"),
                String(localized: "Caps the extra shape detail, so every object fits what the Mac can draw. Automatic starts at \(SettingsCatalog.autoTessellationStart) and uses less after a run where objects were still skipped; pick a lower number if they still blink. Lower numbers look a little less smooth up close."),
                .picker(key: "maxTessellation", choices: choices), button: String(localized: "Set"))
        }

        mutating func language() {
            let choices = [PickerChoice(value: "", label: String(localized: "Same as this Mac"))]
                + GameSettings.windowsLanguages.map { PickerChoice(value: $0.code, label: translated($0.name)) }
            add("lang", String(localized: "Windows language"),
                String(localized: "Set Windows to the language the \(noun) was made for, so its text shows properly. Many games from Japan, China, Korea or Russia show garbled text, crash or won't start otherwise."),
                .picker(key: "windowsLanguage", choices: choices), button: String(localized: "Set"))
        }

        mutating func antiCheatVerdict() {
            let r = c.antiCheat, labels = r.labels
            let uses = labels.isEmpty ? "" : String(localized: "This \(noun) uses \(AntiCheat.listed(labels)).")
            let says = r.listed.map { e in
                e.updated.map { String(localized: "AreWeAntiCheatYet says \(e.status.meaning) (updated \($0)).") } ?? String(localized: "AreWeAntiCheatYet says \(e.status.meaning).")
            } ?? ""
            if let k = r.kernel {
                note(sentences(String(localized: "This \(noun) uses \(k), \(AntiCheat.kernelWhy)"), AntiCheat.offline))
                return
            }
            if let e = r.listed, !e.status.works {
                let next = e.status == .planned ? String(localized: "Online play won't work in Ferry until it does.") : String(localized: "So online play won't work in Ferry, on any engine.")
                note(sentences(uses, says, next, AntiCheat.offline,
                               c.setting.onLinuxEngine ? String(localized: "Anti-cheat (Linux engine) can be turned off again in its settings.") : ""))
                return
            }
            if r.hasEasyAntiCheat {
                if Platform.isIntel || c.setting.isGDK { linuxEngine(); return }
                if c.setting.onLinuxEngine {
                    note(sentences(uses, says, String(localized: "It's on the Linux engine already. If Easy Anti-Cheat still stops it, the reason is in the log: Ferry lists what it recognises under Found in the log, at the top of this window. A Steam \(noun) needs Steam running and signed in, in Ferry. After a force quit, wait a minute before starting it again: some games' servers refuse a new session until the old one times out.")))
                    add("log", String(localized: "Easy Anti-Cheat's own log"), String(localized: "The last start's log ends with Easy Anti-Cheat's own, which says whether it loaded or why it stopped."),
                        .open(.log), button: String(localized: "Show Log"))
                } else {
                    let unknown = r.listChecked
                        ? String(localized: "AreWeAntiCheatYet doesn't list it, so Ferry can't tell whether its developer allows Linux players (as on Steam Deck). The Linux engine is the only way it can work: try it.")
                        : String(localized: "Ferry couldn't download AreWeAntiCheatYet's list to check it, so Ferry can't tell whether its developer allows Linux players (as on Steam Deck). The Linux engine is the only way it can work: try it.")
                    note(says.isEmpty ? sentences(uses, unknown) : sentences(uses, says, String(localized: "So it should work on the Linux engine.")))
                    linuxEngine()
                }
                return
            }
            if labels.contains(where: { AntiCheat.kind(of: $0) == .linuxCapable }) {
                note(sentences(uses, says, Platform.isIntel ? AntiCheat.linuxWhy : String(localized: "Ferry's Linux engine runs Easy Anti-Cheat, but it hasn't been tested with BattlEye yet, so online play won't work in Ferry for now."),
                               AntiCheat.offline))
                return
            }
            if !labels.isEmpty {
                note(sentences(uses, says, says.isEmpty ? String(localized: "Ferry doesn't know whether it runs under Wine.") : "",
                               String(localized: "If it stops the \(noun), online play won't work in Ferry."), AntiCheat.offline))
                return
            }
            let found = r.listChecked ? String(localized: "Ferry found no anti-cheat in this \(noun)'s folders, and it isn't on AreWeAntiCheatYet's list of anti-cheat games.")
                : String(localized: "Ferry found no anti-cheat in this \(noun)'s folders.")
            note(sentences(found, String(localized: "If an anti-cheat message still stops it, it's probably installed by a launcher or a separate service, which Ferry can't run: check the \(noun)'s store page. When anti-cheat shows in the log, Ferry lists it under Found in the log, at the top of this window.")))
        }

        mutating func linuxEngine() {
            guard c.hasEasyAntiCheat, !c.setting.isGDK, c.antiCheat.worksOnLinux != false, c.antiCheat.kernel == nil else { return }
            if Platform.isIntel {
                note(String(localized: "This \(noun) uses Easy Anti-Cheat, which only runs on MetalSharp Wine's Linux engine. That engine only runs on Apple-silicon Macs, so online play that needs it isn't possible on this Mac."))
                return
            }
            let detail = String(localized: "This \(noun) uses Easy Anti-Cheat, which only runs on MetalSharp Wine's Linux engine, and only if the \(noun) allows Linux players. Sets the engine to Mullion and turns on Anti-cheat (Linux engine), a beta: the \(noun) gets a Windows environment of its own, and a Steam \(noun) connects to the Steam in Ferry.")
            if c.setting.linuxEngineInstalled {
                add("linuxengine", String(localized: "Anti-cheat (Linux engine, beta)"),
                    String(localized: "Sets the engine to Mullion and turns on Anti-cheat (Linux engine), a beta: the \(noun) gets a Windows environment of its own, and a Steam \(noun) connects to the Steam in Ferry, which must be running and signed in. Turn it off again in its settings."),
                    .settings([SettingChange(key: "engine", value: EngineID.mullion.rawValue), SettingChange(key: "linuxEngine", value: "on")]),
                    button: String(localized: "Turn On"), inEffect: c.setting.onLinuxEngine)
            } else {
                note(sentences(detail, c.setting.shown(SettingsCatalog.linuxEngineNeedsText)))
            }
        }

        mutating func switchEngine() {
            if Platform.isIntel && c.isSteamEntry { return }
            let why = String(localized: "Each engine translates graphics differently; a program that fails on one often works on another.")
            if let i = c.fallbackOrder.firstIndex(of: engine), i + 1 < c.fallbackOrder.count {
                self.engineStep(c.fallbackOrder[i + 1], why: why)
            } else if let other = c.fallbackOrder.first(where: { $0 != engine }) {
                self.engineStep(other, why: why)
            }
        }

        mutating func engineStep(_ e: EngineID, why: String) {
            guard !steps.contains(where: { $0.id == "engine-\(e.rawValue)" }) else { return }
            add("engine-\(e.rawValue)", String(localized: "Try \(e.short)"), why, .settings([SettingChange(key: "engine", value: e.rawValue)]), button: String(localized: "Switch"))
        }

        mutating func frameLimit(why: String) {
            if c.setting.hasFrameLimiter {
                add("fps", String(localized: "Limit the frame rate to 30"), why, .settings([SettingChange(key: "fpsLimit", value: "30")]),
                    button: String(localized: "Set"), inEffect: s.fpsLimit == 30)
            } else {
                note(String(localized: "Limit the frame rate to 30 in the \(noun)'s own graphics settings. \(why) (Ferry can't limit it on \(engine.short).)"))
            }
        }

        mutating func macFeature(_ key: String, _ id: String, what: String) -> Bool {
            guard c.setting.applies(key) else {
                note(key == "macFilePanels"
                     ? String(localized: "Mac Open and Save panels come with Ferry's Wine Engine (beta), version \(GameSettings.macFeaturesVersion) or later; on other engines Windows programs get Windows' own dialogs. To try it, install Ferry's Wine Engine in Settings ▸ Components and pick it in the \(noun)'s settings.")
                     : String(localized: "Notifications as Mac notifications come with Ferry's Wine Engine (beta), version \(GameSettings.macFeaturesVersion) or later; on other engines Windows programs' notifications don't show. To try it, install Ferry's Wine Engine in Settings ▸ Components and pick it in the \(noun)'s settings."))
                return false
            }
            if let needs = c.setting.needs(key) {
                note(String(localized: "\(what): \(needs)", comment: "A setting, and what it needs before it can be turned on"))
                return false
            }
            toggle(id, c.setting.title(key), c.setting.info(key), key: key, isOn: SettingsCatalog.entry(key)?.get(s) == .bool(true))
            return true
        }

        mutating func dlss() {
            let why = String(localized: "Mullion (MetalSharp Wine) runs a game's DLSS on MetalFX: Super Resolution, and Ray Reconstruction and Frame Generation when the game offers them.")
            if c.setting.onLinuxEngine {
                note(String(localized: "DLSS via MetalFX isn't available on the Linux engine. Turn off Anti-cheat (Linux engine) to use it, if the \(noun) can play without it."))
                return
            }
            switch engine {
            case .mullion:
                if s.metalSharpBackend == "wine" {
                    add("dlss-renderer", String(localized: "Use Mullion's renderer"),
                        String(localized: "MetalSharp Wine runs DLSS with its Mullion, DXVK or VKD3D-Proton renderer, not WineD3D."),
                        .settings([SettingChange(key: "metalSharpBackend", value: "")]), button: String(localized: "Switch"))
                }
                if !s.mullionDLSS {
                    note(String(localized: "Turn on DLSS via MetalFX in the \(noun)'s settings (Graphics). Ferry then puts a small file, .metalsharp/launch.env, next to the \(noun)'s program at each start, so MetalSharp Wine shows it an NVIDIA graphics card and it can offer DLSS."))
                }
                if c.shipsDLSS == false {
                    note(String(localized: "Ferry found none of DLSS's files (nvngx_dlss.dll, nvngx_dlssd.dll or sl.interposer.dll) in the \(noun)'s folders, where MetalSharp Wine looks for them, so it doesn't set it up for DLSS. Games without DLSS can't offer it."))
                }
            case .d3dmetal:
                if c.setting.applies("metalFX") {
                    toggle("dlss", c.setting.title("metalFX"), c.setting.info("metalFX"), key: "metalFX", isOn: s.metalFX)
                }
                engineStep(.mullion, why: sentences(String(localized: "D3DMetal gives Super Resolution only."), why))
            default:
                engineStep(.mullion, why: why)
            }
            note(String(localized: "With DLSS via MetalFX on, start the \(noun) and choose DLSS in its own graphics settings: Ferry can't turn DLSS on inside the \(noun)."))
        }

        mutating func d3d8Metal() {
            guard engine == .mach9 && c.setting.graphics == .dx8 && c.setting.applies("mach9D3D8Metal") else { return }
            var metal = c.setting
            metal.settings.mach9Direct3D = ""
            let onWineD3D = s.mach9Direct3D == "wined3d"
            let why = String(localized: "Mach9 draws DirectX 8 with WineD3D unless this is on; with it, mtld3d draws the \(noun) straight to Metal, usually faster and smoother. It's new in Mach9, so turn it off if the \(noun) looks wrong.")
            add("d3d8", c.setting.title("mach9D3D8Metal"),
                sentences(why, onWineD3D ? String(localized: "This also sets Mach9 renderer to Metal, which it needs.") : ""),
                .settings((onWineD3D ? [SettingChange(key: "mach9Direct3D", value: "")] : []) + [SettingChange(key: "mach9D3D8Metal", value: "on")]),
                button: FixStep.turnOn, inEffect: s.mach9D3D8Metal && !onWineD3D, needs: metal.needs("mach9D3D8Metal"))
        }

        mutating func fastSyncOn() {
            guard !s.fastSync && c.setting.applies("fastSync") && c.setting.needs("fastSync") == nil else { return }
            toggle("fastsync", c.setting.title("fastSync"),
                   String(localized: "Lets the \(noun)'s parts take turns without asking Wine's server each time, which is faster. It's on by default. If it was turned off because textures stayed blurry or loading hung, leave it off."),
                   key: "fastSync", isOn: s.fastSync)
        }

        mutating func ferryEngineForLaunchers() {
            guard !c.setting.onLinuxEngine, c.setting.engineChoices.contains(.ferry) else { return }
            if engine == .ferry {
                if c.setting.ferryEngineVersion == nil {
                    note(String(localized: "Ferry's Wine Engine isn't installed. Install it in Settings ▸ Components: it draws the sign-in windows of Steam, the EA app and Battle.net."))
                } else if !GameSettings.hasMacFeatures(c.setting.ferryEngineVersion) {
                    note(String(localized: "Ferry's Wine Engine draws the EA app's and Battle.net's sign-in windows from version \(GameSettings.macFeaturesVersion). Update it in Settings ▸ Engines."))
                }
                return
            }
            add("engine-ferry", String(localized: "Try Ferry's Wine Engine (beta)"),
                String(localized: "Some launchers draw their window with Chromium (CEF) instead, and stay blank or black on other engines. Ferry's Wine Engine draws the sign-in windows of Steam, the EA app and Battle.net, and has start-up fixes for other launchers."),
                .settings([SettingChange(key: "engine", value: EngineID.ferry.rawValue)]), button: String(localized: "Switch"),
                needs: c.setting.engineNeeds(.ferry).map(c.setting.shown))
        }

        mutating func dx12Intel() {
            guard Platform.isIntel else { return }
            note(String(localized: "DirectX 12 games run on an Intel Mac with MetalVulkan's vkd3d-proton on Ferry's Wine Engine: 64-bit games only, on Macs with AMD graphics that support Metal 3 and macOS 15 or later. It hasn't been tried on a real Intel Mac yet."))
            let log = { (b: inout Builder) in
                b.add("log", String(localized: "Show the log"), String(localized: "Its lines starting \"Ferry: DirectX 12\" say what Ferry set up for this start."), .open(.log), button: String(localized: "Show Log"))
            }
            guard c.setting.drawsWith == .dx12 else {
                note(String(localized: "Ferry didn't find DirectX 12 in this \(noun)'s program. If a launcher starts the DirectX 12 part, add that program to Ferry too."))
                log(&self)
                return
            }
            guard c.setting.arch != .x86 else {
                note(String(localized: "This is a 32-bit program, and MetalVulkan's DirectX 12 is 64-bit only, so it can't run it."))
                log(&self)
                return
            }
            let macNeeds = MetalVulkan.macNeedsHere.map(c.setting.shown)
            let onFerry = engine == .ferry
            let turnOn = (onFerry ? [] : [SettingChange(key: "engine", value: EngineID.ferry.rawValue)]) + [SettingChange(key: "ferryVKD3D", value: "on")]
            if !c.componentInstalled.contains(ComponentName.metalVulkan) {
                add("metalvulkan", String(localized: "Install MetalVulkan"),
                    String(localized: "Ferry downloads MetalVulkan (about 22 MB) and checks it against its checksums, then runs the \(noun) on Ferry's Wine Engine with DirectX 12 through vkd3d-proton on."),
                    .install(component: ComponentName.metalVulkan, then: turnOn), button: String(localized: "Install"),
                    needs: macNeeds ?? (c.setting.ferryEngineInstalled ? nil : c.setting.shown(SettingsCatalog.ferryEngineNeedsText)))
            } else if !onFerry {
                add("engine-ferry", String(localized: "Use Ferry's Wine Engine (beta)"),
                    String(localized: "Only Ferry's Wine Engine runs DirectX 12 on an Intel Mac. This switches the \(noun) to it, with DirectX 12 through vkd3d-proton on."),
                    .settings(turnOn), button: String(localized: "Switch"),
                    needs: macNeeds ?? c.setting.engineNeeds(.ferry).map(c.setting.shown))
            } else {
                add("vkd3d", c.setting.title("ferryVKD3D"), c.setting.info("ferryVKD3D"), .settings([SettingChange(key: "ferryVKD3D", value: "on")]),
                    button: FixStep.turnOn, inEffect: s.ferryVKD3D, needs: c.setting.needs("ferryVKD3D"))
            }
            note(String(localized: "Ferry keeps Wine's fixme messages off for these starts, since MetalVulkan's vkd3d-proton crashes with them on. A DLL of the same name that came with the \(noun) is left alone and used instead; the log says so."))
            log(&self)
        }

        mutating func lowPower() {
            guard c.lowPowerMode else { return }
            add("lpm", String(localized: "Turn off Low Power Mode"), String(localized: "It slows the processor and graphics a lot."), .open(.battery), button: String(localized: "Battery Settings"))
        }
    }
}
