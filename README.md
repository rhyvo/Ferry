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
  <a href="guide/engines.md">How it works</a>
  &nbsp;·&nbsp;
  <a href="guide/faq.md">FAQ</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/rhyvo/Ferry/issues/new/choose">🐞 Report a bug</a>
</p>

<p align="center">
  <a href="https://github.com/rhyvo/Ferry/releases/latest"><img src="https://img.shields.io/github/v/release/rhyvo/Ferry?style=for-the-badge&label=latest&color=2E86DE" alt="Latest release"></a>
  <a href="#install"><img src="https://img.shields.io/badge/macOS-14%2B-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14 or later"></a>
  <a href="#install"><img src="https://img.shields.io/badge/Apple%20silicon-M1%2B-555555?style=for-the-badge" alt="Apple silicon, M1 or later"></a>
  <a href="guide/intel-macs.md"><img src="https://img.shields.io/badge/Intel%20Macs-beta-orange?style=for-the-badge" alt="Intel Macs: beta"></a>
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
- **Five engines, one app.** Apple's D3DMetal, Wine Staging (with DXVK), Mullion, Mach9 and Ferry's own Wine Engine (beta), each used for the games it runs best. Two of them don't need Rosetta at all.
- **Everything games need.** Visual C++, DirectX, .NET, XNA, PhysX, OpenAL and video codecs are installed once and shared by every game.
- **Kept up to date.** Engines update from their own projects with one click, D3DMetal 4 (beta) included.

## Features

- 🍷 **Ferry's Wine Engine (beta):** Ferry's own build of Wine Staging ([rhyvo/ferry-wine](https://github.com/rhyvo/ferry-wine)), with MSync for faster waits between a game's threads, fixes from CodeWeavers' open-source Wine for Rosetta 2, 32-bit games and launchers, a 4 GB switch for 32-bit games, and Windows programs' menus, Open and Save dialogs and notifications shown the Mac way. Install it in **Settings ▸ Components**.
- 🎮 **Drag and drop:** `.exe`, `.msi` and `.bat` files, game folders, and `.zip`, `.rar` and `.7z` archives (multi-part too). Archives are unpacked for you.
- 🩺 **Compatibility Check:** see a game's engine, graphics (DirectX, Vulkan or OpenGL), what it needs and what might block it, without running anything.
- 🧭 **Smart program picking:** for games with several programs, Ferry finds the real game, and offers single-player and multiplayer as separate entries.
- 🚂 **One-click Steam:** installs Steam for Windows, and lets you add its games to your library (on Intel Macs once Ferry's Wine Engine (beta) is installed in Settings ▸ Components).
- ⚡ **Faster DirectX 9:** Ferry's own fix makes DirectX 9 games that copy the screen a lot several times faster on Apple GPUs.
- 🧩 **RenderWare games on Mach9:** RenderWare games (e.g. GTA San Andreas) check for a texture blend Mach9 leaves out and close right after starting. Ferry spots them and reports it, so they run on Mach9's fast DirectX 9; other games that close the same way get the same offer, with a fallback.
- 🧩 **Mods:** install mods and remove them again cleanly, with the original files put back.
- 📊 **Task Manager:** every Windows program that's running, grouped by Windows environment, with memory, CPU and GPU use and a way to end stuck ones; its **Performance** tab graphs your Mac's CPU, memory, GPU, disk and network like Windows' own Task Manager.
- 💾 **Storage:** see what Ferry keeps on disk, and clear out old environments and leftovers in one click.
- 📜 **Logs:** Window ▸ Logs shows every game's logs and Ferry's own, with a filter and a problems-only view. Ferry also warns before your Mac runs out of space, since games can't save or start without room.
- 🎯 **Per-game settings:** engine, MetalFX upscaling, Retina, the Metal FPS HUD, ⌘ as Ctrl, FEX or Rosetta 2 for Mullion, launch arguments and more.
- 🛡️ **Easy Anti-Cheat online play (beta):** games whose anti-cheat allows Linux players (as on Steam Deck) can play online on MetalSharp Wine's Linux engine. Set the game's engine to Mullion and turn on **Anti-cheat (Linux engine)**; Steam games connect to the Steam in Ferry. Not sure? **Troubleshoot ▸ Anti-cheat** names the game's anti-cheat, checks [AreWeAntiCheatYet](https://areweanticheatyet.com)'s list, and tells you whether online play can work.
- 🟩 **Xbox PC games:** games from the Xbox app or Microsoft Store on PC (made with Microsoft's GDK, e.g. Minecraft: Bedrock Edition) run with Xbox sign-in for online play, kept in a private file only your Mac account can open. **+ ▸ Add Xbox PC Game…** walks you through copying one from Windows, or from Windows in a free UTM virtual machine.
- 🗂️ **File dialogs:** on Ferry's Wine Engine, programs' Open and Save windows are the Mac's own panels; elsewhere they're Explorer-style, with large icons, sortable columns and your Mac's Downloads folder first.
- 📺 **Play on another screen:** stream a game to a TV, phone or tablet with Sunshine and Moonlight, set up from **Settings ▸ Streaming** with a checklist that ticks itself.
- ✨ **DLSS through MetalFX on Mullion**, **DirectX 8 through Metal on Mach9**, **VR (beta)** through MetalVR, and **DirectX 12 and newer Vulkan on Intel Macs** with AMD graphics, through the optional MetalVulkan download.
- 🌍 **20 languages:** Ferry follows your Mac's language (machine-translated, not yet reviewed; Arabic is right to left).
- 🕹️ **Controllers** for Xbox and PlayStation work automatically, **Controller Mode** puts your library full screen on a TV, and **Discord** shows what you're playing.
- 🎨 **Native and polished:** made for macOS, redesigned in 1.6.0 with cards, status lines and settings that say what they need when they can't be used, plus Mac shortcuts for your games and a theme color you can pick.

## Install

1. [Download **Ferry**](https://github.com/rhyvo/Ferry/releases/latest) (`Ferry-<version>.dmg`, or `Ferry-<version>-Intel.dmg` on an Intel Mac) and open it.
2. Drag **Ferry** into **Applications**.
3. The first time you open it, macOS blocks it because it isn't from the App Store or a registered developer. Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway** next to Ferry. You only need to do this once.
4. Ferry's setup screen lists what it will install. Click **Install** and let it finish. It takes a while the first time, mostly for .NET.

Or with [Homebrew](https://brew.sh): `brew install --cask rhyvo/tap/ferry` (the Intel beta on an Intel Mac), then steps 3 and 4.

**Needs:** a Mac with Apple silicon (M1 or later) and macOS 14 or later. Mach9 needs macOS 26.4 or later. D3DMetal 4 needs macOS 27; on older macOS, that download uses D3DMetal 3. **Intel Macs:** a beta, with fewer engines; see [Ferry on Intel Macs](guide/intel-macs.md).

## Learn more

| Guide | What's in it |
|---|---|
| [How Ferry picks an engine](guide/engines.md) | Which of the four engines runs each game, Rosetta and FEX, and D3DMetal 4 (beta) |
| [What can't run](guide/what-cant-run.md) | Kernel anti-cheat, some online play, drivers and other limits |
| [FAQ](guide/faq.md) | Steam, Xbox PC games, saves, uninstalling, and what to do when a game doesn't work |
| [AI assistant](guide/ai-assistant.md) | Asking Ferry for help in plain words, and the models it can use |
| [Ferry on Intel Macs](guide/intel-macs.md) | What the Intel beta runs |
| [Building from source](guide/building.md) | Build and test Ferry yourself |
| [Translating Ferry](guide/translations.md) | Fix a translation or add a language |
| [Contributing](.github/CONTRIBUTING.md) · [Code of conduct](.github/CODE_OF_CONDUCT.md) · [Security](.github/SECURITY.md) | Bug reports, pull requests and private security reports |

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
- [Wine Staging](https://gitlab.winehq.org/wine/wine-staging) and CodeWeavers' open-source Wine: the base of Ferry's Wine Engine
- [Gcenx](https://github.com/Gcenx): Game Porting Toolkit, Wine Staging and DXVK-macOS builds for Mac
- [MetalSharp Wine](https://github.com/metalsharp/MetalSharp-Wine): Mullion, and the Wine 11 build behind D3DMetal 4
- [Mach9](https://github.com/athei/mach9): mtld3d, DXMT and KosmicKrisp on an Apple-silicon Wine
- xgameruntime, WineGDK and BedrockOnLinux: the Xbox runtime parts behind Xbox PC games (LGPL; source and licences in [`Helpers/gdk`](Helpers/gdk))
- [AreWeAntiCheatYet](https://github.com/AreWeAntiCheatYet/AreWeAntiCheatYet): the list of games and their anti-cheat that Troubleshoot checks (MIT)
- [MetalVR](https://github.com/metalsharp/MetalVR) and [MetalVulkan](https://github.com/metalsharp/MetalVulkan): VR and DirectX 12 on Intel Macs, optional downloads
- [Sunshine](https://github.com/LizardByte/Sunshine): streaming to another screen, an optional download
- [DXVK](https://github.com/doitsujin/dxvk), [7-Zip](https://www.7-zip.org) and [cnc-ddraw](https://github.com/FunkyFr3sh/cnc-ddraw)

Ferry isn't affiliated with Apple, Microsoft, Xbox, Valve or CodeWeavers. Please only run games you own: Ferry doesn't download or decrypt games.

## License

Ferry is free software under the [GNU General Public License, version 3](LICENSE): you can use, change and share it, and anything you build from it must be shared under the same license, with its source. The Xbox runtime parts in [`Helpers/gdk`](Helpers/gdk) keep their own licenses (LGPL-2.1 and MIT). The engines Ferry downloads come from their own projects, under their own licenses.
