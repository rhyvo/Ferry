---
title: More fixes in Ferry's Wine Engine
tags: ferry wine engine, fixes, launcher, steam, ea app, battle.net, epic games launcher, gog galaxy, rockstar, command-q, quit, microphone, display modes, resolutions, rosetta, avx, edit menu, menu bar, shortcuts, function keys, rumble, video colours
---
Besides its settings (see Ferry's Wine Engine (beta)), Ferry's Wine Engine has fixes that work by themselves, with nothing to turn on, from version 11.23-ferry2 (11.23-ferry1 has only Steam's sign-in window, 4 GB and the menu bar menus: update it in Settings ▸ Engines). Many of them come from CodeWeavers' open-source Wine, the open-source code behind their own Wine work, which this engine builds on with thanks.

Launchers
- Launchers built on Chromium (CEF) draw their sign-in window: Steam, the EA app and Battle.net. On other engines they can stay blank or black. Troubleshoot ▸ A launcher's window or login page is blank offers this engine.
- Start-up fixes for Battle.net's agent, the Epic Games Launcher and GOG Galaxy. Not all of them could be confirmed in Ferry's own tests, so they aren't promised.
- Quitting Steam or the Epic Games Launcher with Command-Q or from the Dock also quits their helper programs.
- The Rockstar Games Launcher can't be installed under Wine yet: see The Rockstar Games Launcher won't install or open.

Rosetta 2 (Apple-silicon Macs run this engine through it; on Intel Macs these don't apply)
- Programs that check for AVX with a special instruction no longer crash at start.
- 32-bit programs switch between 32- and 64-bit code safely, which fixes random crashes and hangs.
- Code that a launcher, overlay or mod loader changes in a running program is translated again, so the change takes effect.
- Windows services get longer to start, and programs that set up old-style memory segments no longer hang.

Screen, sound and video
- On Apple silicon every display mode the screen supports is listed, so games offer all resolutions, not only the ones macOS marks as safe.
- 32-bit OpenGL games reach their graphics memory faster.
- In-game videos played through Windows' Media Foundation show the right colours instead of wrong colours or black.
- A program that records sound asks for the microphone: macOS asks once whether Ferry may use it, and a full-screen game stays full screen meanwhile. If it was refused, the program hears silence and its log says so (Troubleshoot lists it under Found in the log). Turn on Ferry in System Settings ▸ Privacy & Security ▸ Microphone.
- PlayStation 4 and 5 controllers rumble over Bluetooth (Ferry turns this on for every engine).
- 32-bit programs given 4 GB also see that memory when they check how much is free.

Menus and keys
- When a program's own menus aren't in the Mac menu bar, it gets a Mac Edit menu: Undo, Cut, Copy, Paste, Delete and Select All, with Command-Z, X, C, V and A.
- With Menus in the Mac menu bar on, the program's menus behave more like Windows menus: the program is told when they open and close, shortcuts on function keys, arrows, Delete, Home, End, Esc and similar keys show their Mac key, and a program with its own Window menu gets only that one.

For troubleshooting, two environment variables (Compatibility ▸ Environment variables) help some old games on this engine: WINE_HEAP_ZERO_MEMORY = 1 for games that crash reading memory they never set, and WINENCPU = 4 (or another number) for games that crash on Macs with many processor cores.

If one of these breaks something that worked on Wine Staging, switch the program back to Wine Staging in its settings, and use Report a Bug in Troubleshoot.
