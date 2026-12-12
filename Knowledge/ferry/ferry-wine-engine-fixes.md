---
title: More fixes in Ferry's Wine Engine
tags: ferry wine engine, fixes, launcher, steam, ea app, battle.net, epic games launcher, gog galaxy, rockstar, command-q, quit, microphone, display modes, resolutions, rosetta, avx, edit menu, menu bar, shortcuts, function keys, rumble, video colours
---
Besides its settings (see Ferry's Wine Engine (beta)), Ferry's Wine Engine has fixes that work by themselves from version 11.23-ferry2 (11.23-ferry1 has only Steam's sign-in window, 4 GB and the menu bar menus). Update in Settings ▸ Engines. Many come from CodeWeavers' open-source Wine, which this engine builds on, with thanks.

Launchers
- Launchers built on Chromium (CEF) draw their sign-in window: Steam, the EA app and Battle.net. On other engines they can stay blank or black. Troubleshoot ▸ A launcher's window or login page is blank offers this engine.
- Start-up fixes for Battle.net's agent, the Epic Games Launcher and GOG Galaxy; not all confirmed in Ferry's tests, so none is promised.
- Quitting Steam or the Epic Games Launcher with Command-Q or from the Dock also quits their helper programs.
- The Rockstar Games Launcher can't be installed under Wine yet: see The Rockstar Games Launcher won't install or open.

Rosetta 2 (only Apple-silicon Macs, which run this engine through it)
- Programs that check for AVX with a special instruction don't crash at start.
- 32-bit programs switch between 32- and 64-bit code safely, which fixes random crashes and hangs.
- Code that a launcher, overlay or mod loader changes in a running program is translated again.
- Windows services get longer to start, and programs that set up old-style memory segments no longer hang.

Screen, sound and video
- On Apple silicon every display mode the screen supports is listed, so games offer all resolutions, not only those macOS marks as safe.
- (11.23-ferry3) Programs that switch to a smaller resolution while they have a resizable window open no longer hang.
- (11.23-ferry3) On this engine, a program that starts in full screen with a smaller resolution stays at the top of the screen. Before, it could sit a menu bar's height too low, and some clicks landed below the pointer. Not tried with a real game yet. Xbox PC games have their own fix.
- 32-bit OpenGL games reach their graphics memory faster.
- In-game videos played through Media Foundation show the right colours, not wrong ones or black.
- A program that records sound asks for the microphone: macOS asks once whether Ferry may use it, and a full-screen game stays full screen meanwhile. If refused, the program hears silence and its log says so (Troubleshoot: Found in the log); turn on Ferry in System Settings ▸ Privacy & Security ▸ Microphone.
- PlayStation 4 and 5 controllers rumble over Bluetooth (on for every engine).
- 32-bit programs given 4 GB also see it when they check free memory.

Menus and keys
- (11.23-ferry3) Command-Q closes a program as its close button does, so it can ask about unsaved work. If nothing happens, press it again after 3 seconds to force-quit. With Command set to act as Ctrl, use Option-Command-Q.
- When a program's own menus aren't in the Mac menu bar, it gets a Mac Edit menu: Undo, Cut, Copy, Paste, Delete and Select All, with Command-Z, X, C, V and A.
- With Menus in the Mac menu bar on, the program's menus behave more like Windows menus: the program is told when they open and close, shortcuts on function keys, arrows, Delete, Home, End, Esc and the like show their Mac key, and a program's own Window menu is the only one.

For troubleshooting, two environment variables (Compatibility ▸ Environment variables) help some old games on this engine: WINE_HEAP_ZERO_MEMORY = 1 for games that crash reading memory they never set, and WINENCPU = 4 (or another number) for games that crash on Macs with many processor cores.

If one of these breaks something that worked on Wine Staging, switch the program back to it in its settings, and use Report a Bug in Troubleshoot.
