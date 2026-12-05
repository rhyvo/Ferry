<p align="center">
  <img src="media/banner.png" alt="Ferry: Windows games on your Mac, made simple" width="100%">
</p>

<h1 align="center">Ferry: play Windows games on your Mac (Apple silicon)</h1>

<p align="center">
  <a href="https://github.com/rhyvo/Ferry/releases/latest"><b>⬇️ Download Ferry</b></a>
  &nbsp;·&nbsp;
  <a href="https://rhyvo.github.io/Ferry/">🌐 Website</a>
  &nbsp;·&nbsp;
  <a href="#install">Install</a>
  &nbsp;·&nbsp;
  <a href="#how-ferry-picks-an-engine">How it works</a>
  &nbsp;·&nbsp;
  <a href="#faq">FAQ</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/rhyvo/Ferry/issues/new/choose">🐞 Report a bug</a>
</p>

<p align="center">
  <a href="https://github.com/rhyvo/Ferry/releases"><img src="https://raw.githubusercontent.com/rhyvo/Ferry/refs/heads/badges/downloads.svg" alt="Total downloads"></a>
  <a href="https://github.com/rhyvo/Ferry/stargazers"><img src="https://raw.githubusercontent.com/rhyvo/Ferry/refs/heads/badges/stars.svg" alt="GitHub stars"></a>
  <a href="https://www.youtube.com/@rhyvo_ferry"><img src="https://img.shields.io/badge/YouTube-rhyvo__ferry-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="YouTube: rhyvo_ferry"></a>
  <a href="https://ko-fi.com/rhyvo"><img src="https://img.shields.io/badge/Ko--fi-Support%20Ferry-FF5E5B?style=for-the-badge&logo=kofi&logoColor=white" alt="Support Ferry on Ko-fi"></a>
</p>

<p align="center">
  <img src="media/ferry-demo.gif" alt="Ferry's library, Compatibility Check, game settings, Troubleshoot, mods, controller mapping, Task Manager, engines, components, Storage and General settings" width="100%">
</p>

**Ferry runs Windows games and programs on Apple silicon Macs (M1 and later).** Drop in a game, or install Steam, and press Play. Ferry reads the game, picks the best way to run it, installs what it needs, and gets out of the way. It's free, needs no Windows licence, and it's a small native Mac app: a free alternative to CrossOver and Whisky. See it all on [Ferry's website](https://rhyvo.github.io/Ferry/).

## Watch it run

Call of Duty: Modern Warfare 2 on the same Mac, same settings and same moment: Ferry against CrossOver.

<p align="center">
  <a href="https://www.youtube.com/watch?v=YwlEyGBTF3o"><img src="https://i.ytimg.com/vi/YwlEyGBTF3o/maxresdefault.jpg" height="300" alt="Video: Ferry vs CrossOver, MW2 on Mac (60 FPS vs 12 FPS)"></a>
  &nbsp;
  <a href="https://www.youtube.com/shorts/4Uxhn2WzaZ4"><img src="https://i.ytimg.com/vi/4Uxhn2WzaZ4/oardefault.jpg" height="300" alt="Short: MW2 on Mac, 60 FPS vs 15 FPS"></a>
</p>

More on the [Rhyvo YouTube channel](https://www.youtube.com/@rhyvo_ferry).

## Why Ferry

- **No setup to figure out.** No bottles, prefixes or config files. Ferry checks each game before it runs and chooses the engine and settings for you.
- **Four engines, one app.** Apple's D3DMetal, Wine Staging (with DXVK), Mullion and Mach9, each used for the games it runs best. Two of them don't need Rosetta at all.
- **Everything games need.** Visual C++, DirectX, .NET, XNA, PhysX, OpenAL and video codecs are installed once and shared by every game.
- **Kept up to date.** Engines update from their own projects with one click, D3DMetal 4 (beta) included.

## Features

- 🎮 **Drag and drop:** `.exe`, `.msi` and `.bat` files, game folders, and `.zip`, `.rar` and `.7z` archives (multi-part too). Archives are unpacked for you.
- 🩺 **Compatibility Check:** see a game's engine, graphics (DirectX, Vulkan or OpenGL), what it needs and what might block it, without running anything.
- 🧭 **Smart program picking:** for games with several programs, Ferry finds the real game, and offers single-player and multiplayer as separate entries.
- 🚂 **One-click Steam:** installs Steam for Windows, and lets you add its games to your library (Apple silicon; not yet on Intel Macs).
- ⚡ **Faster DirectX 9:** Ferry's own fix makes DirectX 9 games that copy the screen a lot several times faster on Apple GPUs.
- 🧩 **RenderWare games on Mach9:** RenderWare games (e.g. GTA San Andreas) check for a texture blend Mach9 leaves out and close right after starting. Ferry spots them and reports it, so they run on Mach9's fast DirectX 9; other games that close the same way get the same offer, with a fallback.
- 🧩 **Mods:** install mods and remove them again cleanly, with the original files put back.
- 📊 **Task Manager:** every Windows program that's running, with memory, CPU and GPU use, and a way to end stuck ones.
- 💾 **Storage:** see what Ferry keeps on disk, and clear out old environments and leftovers in one click.
- 📜 **Logs:** Window ▸ Logs shows every game's logs and Ferry's own, with a filter and a problems-only view. Ferry also warns before your Mac runs out of space, since games can't save or start without room.
- 🎯 **Per-game settings:** engine, MetalFX upscaling, Retina, the Metal FPS HUD, ⌘ as Ctrl, FEX or Rosetta 2 for Mullion, launch arguments and more.
- 🛡️ **Easy Anti-Cheat online play (beta):** games whose anti-cheat allows Linux players (as on Steam Deck) can play online on MetalSharp Wine's Linux engine. Set the game's engine to Mullion and turn on **Anti-cheat (Linux engine)**; Steam games connect to the Steam in Ferry. Not sure? **Troubleshoot ▸ Anti-cheat** names the game's anti-cheat, checks [AreWeAntiCheatYet](https://areweanticheatyet.com)'s list, and tells you whether online play can work.
- 🟩 **Xbox PC games:** games from the Xbox app or Microsoft Store on PC (made with Microsoft's GDK, e.g. Minecraft: Bedrock Edition) run with Xbox sign-in for online play, kept in a private file only your Mac account can open. **+ ▸ Add Xbox PC Game…** walks you through copying one from Windows, or from Windows in a free UTM virtual machine.
- 🗂️ **Explorer file dialogs:** programs' Open and Save windows get large icons, sortable columns and your Mac's Downloads folder first.
- 🕹️ **Controllers** for Xbox and PlayStation work automatically, and **Discord** shows what you're playing.
- 🎨 **Native and polished:** made for macOS, with Mac shortcuts for your games and a theme color you can pick.

## AI assistant

- **Ask in plain words.** Type in the assistant bar at the bottom of Ferry's window, or right-click a game and choose **Ask the Assistant…**, to find out why it won't start or how to run it better. It can read the game's log and settings, and every change it makes shows as a card with **Undo**.
- **Your choice of model.** Apple's model runs on your Mac for free (macOS 26.4 or later with Apple Intelligence on). It chats, remembers the conversation, and offers Ferry's own fixes from Troubleshoot as cards you apply, so nothing changes until you press a button. Or add your own Claude, ChatGPT or Gemini key, or point it at a model on your Mac, and it digs deeper: it reads logs and settings itself and can change settings and test games for you (with Undo), asking first. Set it up in **Settings ▸ AI**.
- **Use Ferry from other AI apps.** Turn on **Use Ferry from other AI apps** in the same place to let Claude Code or Claude Desktop use Ferry too.

## Install

1. [Download **Ferry**](https://github.com/rhyvo/Ferry/releases/latest) (`Ferry-<version>.dmg`, or `Ferry-<version>-Intel.dmg` on an Intel Mac) and open it.
2. Drag **Ferry** into **Applications**.
3. The first time you open it, macOS blocks it because it isn't from the App Store or a registered developer. Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway** next to Ferry. You only need to do this once.
4. Ferry's setup screen lists what it will install. Click **Install** and let it finish. It takes a while the first time, mostly for .NET.

**Needs:** a Mac with Apple silicon (M1 or later) and macOS 14 or later. Mach9 needs macOS 26.4 or later. D3DMetal 4 needs macOS 27; on older macOS, that download uses D3DMetal 3. **Intel Macs (beta):** the `-Intel.dmg` runs Wine Staging only (DXVK for DirectX 10/11, WineD3D for older games); D3DMetal, Mullion, Mach9, DirectX 12, Xbox PC games and anti-cheat need Apple silicon, and Steam isn't supported there yet (its window stays black under Wine Staging). It hasn't been tested on a real Intel Mac yet.

## How Ferry picks an engine

Ferry reads each program without running it, to see whether it's 32- or 64-bit and which graphics it uses:

| Game | Engine | How it draws |
|---|---|---|
| 64-bit DirectX 11 / 12 | **D3DMetal** | Apple's own translator, straight to Metal |
| DirectX 9, DirectX 10, 32-bit DirectX 11, Vulkan | **Mach9** | DirectX and Vulkan straight to Metal, no Rosetta |
| OpenGL and Clickteam games | **Mullion** | DirectX and OpenGL 4.6 to Metal, no Rosetta |
| Installers and older 32-bit games | **Wine Staging** | WineD3D or DXVK |

If a game closes right after starting, Ferry shows why and offers the next engine to try. Whichever works becomes that game's setting. You can always choose an engine yourself in a game's settings.

**Rosetta:** D3DMetal and Wine Staging run game code through Rosetta. Mullion and Mach9 use FEX instead, so they keep working on a Mac without Rosetta, and Ferry switches to them automatically.

**D3DMetal 4 (beta):** install it from **Settings ▸ Components**. It's Apple's newest D3DMetal on a modern Wine 11, from MetalSharp's x86_64 build, and every D3DMetal game uses it while it's installed. Remove it in **Settings ▸ Engines** to go back.

## What can't run

- **Games with kernel anti-cheat** (Valorant and many competitive shooters). No Mac translation layer can run them.
- **Online play in games with Easy Anti-Cheat or BattlEye that don't allow Linux players.** Games that do allow them can try **Anti-cheat (Linux engine)**, a beta tested with Easy Anti-Cheat but not yet BattlEye.
- **Windows drivers**, and programs that need them.
- **16-bit programs**, and **Microsoft Store apps packaged as UWP**. Xbox PC games made with Microsoft's GDK do run (see the [FAQ](#faq)).

Ferry's Compatibility Check tells you about these before you add a game.

## FAQ

**How do I play Windows games on a Mac?** [Download Ferry](https://github.com/rhyvo/Ferry/releases/latest), drag the game's `.exe`, folder or archive onto its window (or install Steam from Ferry), and press **Play**. Ferry picks the engine and installs what the game needs.

**Is Ferry a free alternative to CrossOver or Whisky?** Yes. Like them it runs Windows games through Wine and Apple's D3DMetal, but it's free, picks the engine and settings per game for you, and keeps its engines up to date with one click.

**Does it work with Steam games?** Yes. Ferry installs Steam for Windows in one click and lets you add its games to your library. Games with kernel anti-cheat can't run on any Mac translation layer, and online play with Easy Anti-Cheat needs a game that allows Linux players and the **Anti-cheat (Linux engine)** setting, a beta (see [What can't run](#what-cant-run)).

**Can it run Xbox app or Microsoft Store games?** Yes, games made with Microsoft's GDK (e.g. Minecraft: Bedrock Edition), online play included. Copy the game from Windows once, then add it with **+ ▸ Add Xbox PC Game…**, which walks you through every step. No Windows PC? Windows in a free [UTM](https://mac.getutm.app) virtual machine works for making the copy. Your Xbox sign-in stays on your Mac, in a private file only your account can open.

**Is it really free?** Yes. Ferry costs nothing, and so do all the engines and libraries it downloads.

**Do I need to know about Wine?** No. That's the point of Ferry. If you do, every engine and setting is there for you to change.

**Where are my games and saves?** Games run from wherever you keep them. Ferry's engines and Windows environments live in `~/Library/Application Support/Ferry`. Each game's saves are kept apart from its environments, so switching engines never loses them. **Back Up Saves** in a game's settings zips them to Documents.

**How do I uninstall it?** Delete `Ferry.app` from Applications, and `~/Library/Application Support/Ferry` if you want its engines and environments gone too.

**A game doesn't work. What now?** Right-click it and choose **Troubleshoot…**. Ferry reads the game's log, suggests fixes, and can try another engine.

## Building from source

You need Xcode or the Xcode Command Line Tools.

```bash
git clone https://github.com/rhyvo/Ferry.git
cd Ferry
./build.sh
```

`build.sh` compiles Ferry and copies it to `/Applications`. Use `./build.sh --no-install` to only build it into `./build`, or `./make-release.sh` to make a `.dmg`.

## Support Ferry

Ferry is free and always will be. If it got one of your games running, you can help keep it going with a tip on Ko-fi. Tips go toward testing more games, adding new engines as they come out, and an Apple Developer membership so Ferry opens without the "Open Anyway" step.

<p align="center">
  <a href="https://ko-fi.com/rhyvo"><img src="https://img.shields.io/badge/Ko--fi-Support%20Ferry-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Support Ferry on Ko-fi"></a>
</p>

You can also open this page from Ferry's menu: **Ferry ▸ Support Ferry…**. Starring the repository and telling friends helps too.

## Credits

Ferry stands on the work of these projects, which it downloads from their own releases:

- [Wine](https://www.winehq.org): the Windows compatibility layer under every engine
- [Apple's Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/): D3DMetal
- [Gcenx](https://github.com/Gcenx): Game Porting Toolkit, Wine Staging and DXVK-macOS builds for Mac
- [MetalSharp Wine](https://github.com/metalsharp/MetalSharp-Wine): Mullion, and the Wine 11 build behind D3DMetal 4
- [Mach9](https://github.com/athei/mach9): mtld3d, DXMT and KosmicKrisp on an Apple-silicon Wine
- xgameruntime, WineGDK and BedrockOnLinux: the Xbox runtime parts behind Xbox PC games (LGPL; source and licences in [`Helpers/gdk`](Helpers/gdk))
- [AreWeAntiCheatYet](https://github.com/AreWeAntiCheatYet/AreWeAntiCheatYet): the list of games and their anti-cheat that Troubleshoot checks (MIT)
- [DXVK](https://github.com/doitsujin/dxvk), [7-Zip](https://www.7-zip.org) and [cnc-ddraw](https://github.com/FunkyFr3sh/cnc-ddraw)

Ferry isn't affiliated with Apple, Microsoft, Xbox, Valve or CodeWeavers. Please only run games you own: Ferry doesn't download or decrypt games.
