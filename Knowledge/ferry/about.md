---
title: What Ferry is and what it needs
tags: ferry, about, what is ferry, requirements, intel, install, uninstall, free, open anyway, support, report a bug
---
Ferry is a free, native Mac app that runs Windows games and programs on Apple silicon Macs. You drop in a game and press Play: Ferry reads the game, picks the best way to run it, installs what it needs, and gets out of the way. There are no bottles, prefixes or config files to set up.

What it does:
- Four engines (D3DMetal, Wine Staging with DXVK, Mullion and Mach9), each used for the games it runs best, plus Ferry's own Wine Engine (beta) to try. Mullion and Mach9 don't need Rosetta.
- Windows libraries games need (Visual C++, DirectX, .NET, XNA, PhysX, OpenAL, video codecs) are installed once and shared.
- Adds .exe, .msi and .bat files, game folders, and .zip, .rar and .7z archives (archives are unpacked for you).
- Compatibility Check: shows a game's engine, graphics, what it needs and what might block it, without running it.
- One-click Steam, mods that can be removed cleanly, a Task Manager with live graphs of the Mac's performance, a Storage page, per-game settings, controller support and Discord status.
- Troubleshoot (right-click a game): reads the game's log, suggests fixes and can try another engine. Report a Bug… in it opens a bug report with the details filled in, without file paths or your user name.

Needs: a Mac with Apple silicon (M1 or later) and macOS 14 or later. Mach9 needs macOS 26.4 or later. D3DMetal 4 needs macOS 27; on older macOS that download uses D3DMetal 3. Intel Macs have a separate beta version that runs Wine Staging, plus Ferry's Wine Engine (beta) once it's installed from Settings ▸ Components (see Ferry on Intel Macs).

Installing: download the .dmg from Ferry's GitHub releases and drag Ferry into Applications. The first time, macOS blocks it because it isn't from the App Store or a registered developer: open System Settings ▸ Privacy & Security and click Open Anyway next to Ferry. Then Ferry's setup screen lists what it will install; the first time takes a while, mostly for .NET.

Disk space: setup shows how much it downloads and how much room it takes. With everything recommended on Apple silicon that's about 2.8 GB to download and 18 GB on disk, because the engines are unpacked and each gets a ready-made Windows environment; unticking MetalSharp Wine or Mach9 needs less. If there isn't enough room, setup and Install Now (Settings ▸ Components) say how much is needed and how much is free before anything is downloaded, and Free Up Space… there opens Ferry's Storage (during setup, the Mac's own). Without a connection, setup shows only the room on disk. An engine added with Install Now builds its ready-made environment the first time a game starts on it: about 3 to 4 GB more than Install Now asks for.

Updating: Ferry tells you when a new version is out. Updating keeps your games, settings and engines, which live outside Ferry.app.

Where things are: games run from wherever you keep them. Engines and Windows environments are in ~/Library/Application Support/Ferry. To uninstall, delete Ferry.app, and that folder too if you want everything gone.

What can't run: games with kernel anti-cheat, Windows drivers, 16-bit programs and Microsoft Store packages.

Ferry costs nothing, and so do the engines and libraries it downloads. It isn't affiliated with Apple, Microsoft, Valve or CodeWeavers. Tips on Ko-fi (Ferry ▸ Support Ferry…) help keep it going. Only run games you own.
