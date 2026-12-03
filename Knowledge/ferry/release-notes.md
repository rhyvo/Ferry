---
title: What changed in each Ferry version
tags: release notes, changelog, what's new, update, version, new features, fixed
---
Newest first. Every version includes the changes before it.

1.5.0: Online play in games with Easy Anti-Cheat that allow Linux players (as on Steam Deck), as a beta: set the game's engine to Mullion and turn on Anti-cheat (Linux engine). The game runs on MetalSharp Wine 11.12's Linux engine in a Windows environment of its own; Steam games connect to the Steam in Ferry. Ferry offers it for games with Easy Anti-Cheat, and Troubleshoot has a page for anti-cheat. Programs added to an environment get their icon.

1.4.2: Clearer anti-cheat messages: Easy Anti-Cheat and BattlEye games that allow Linux players need an engine mode Ferry doesn't have yet; kernel anti-cheat can't run on a Mac.

1.4.1: Warnings when the Mac is low on space (games can crash or lose progress without room), a check before playing or updating with almost none, and a Troubleshoot page for it. Window ▸ Logs shows every game's logs and Ferry's own, with a filter. Xbox PC games log far less.

1.4.0: Xbox PC games (Xbox app or Microsoft Store, made with Microsoft's GDK): copy one from Windows, or a free UTM virtual machine, and add it with + ▸ Add Xbox PC Game…, which shows every step. Ferry sets them up at each start and keeps the Xbox sign-in in your Keychain. Settings ▸ AI is reorganised; the per-game setting is now Explorer file dialogs.

1.3.1: Open and Save dialogs: programs that use Windows' newer file dialog get Wine's Explorer-style one, with large icons, list and details views, sortable columns and a Desktop/Documents bar, starting in your Mac's Downloads folder. Per game in Compatibility, on by default.

1.3.0: An AI assistant built into Ferry, at the bottom of the main window: type a question about a game, and open the bar into a chat or collapse it back to one line. Apple's model on your Mac chats for free, and offers Ferry's own fixes from Troubleshoot and the log check as buttons you press. With your own Claude, ChatGPT or Gemini key it can read logs and settings, change settings (each with Undo) and start games, and MCP servers can add more tools. Other AI apps can use Ferry too (Settings ▸ AI). Large address aware is offered for crashes of older 32-bit games.

1.2.5: .NET programs start: Ferry adds Microsoft's .NET loader and the settings Windows normally sets, and runs programs made for .NET 2.0–3.5 on 4.8. Adds Managed DirectX for older .NET launchers. Auto picks the engine for the game a launcher starts. New Tessellation detail setting for DirectX 11 games on Mach9, and a Troubleshoot page for objects that flicker or vanish.

1.2.4: Windows language per game. Visual Basic 6 runtime in every engine. Optional Microsoft DirectMusic and DirectPlay, old 3D game fix (dgVoodoo2), and DirectX 10/11 via DXMT (beta). Troubleshoot pages for missing music, garbled text and multiplayer. Settings that wait on another setting are greyed out with what they need. Files Ferry puts next to a game are only replaced or removed while they're still Ferry's copy.

1.2.3: Use DirectX 9 for DirectX 10/11 games with a DirectX 9 renderer. Ferry spots a game stuck waiting on itself and offers to turn off Fast Sync. Troubleshoot page for blurry textures; the log check recognises crashes inside DirectX 10/11.

1.2.1–1.2.2: Faster downloads that resume, with progress; a clearer Storage page; search always shown (⌘F).

1.2.0: A cleaner Ferry: slimmer drop bar, real game names, last played and play time, a ⋯ menu per game, keyboard shortcuts, sorting, game settings in four pages with Advanced options and ⓘ explanations.

1.1.0–1.1.1: Ferry checks for its own updates, daily or when it opens; Report a Bug… in Troubleshoot.

1.0.1–1.0.9: VSync and a frame rate limit on every engine, PlayStation controllers as Xbox controllers, the Controller window with rebinding, cleanup after crashes, and Mullion fixes on Rosetta 2.

1.0: First release.
