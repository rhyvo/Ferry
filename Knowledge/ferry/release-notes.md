---
title: What changed in each Ferry version
tags: release notes, changelog, what's new, update, version, new features, fixed
---
Newest first. Every version includes the changes before it.

1.5.5: Faster engine updates: Windows environments are updated to the new Wine in about a minute instead of rebuilt, and a DXVK update only swaps its files. Storage has Open Games Folder; Tools & Saves has the game's folder and Show in Finder.

1.5.4: The Xbox sign-in is kept in a private file only your Mac account can open, not the Keychain, which asked for your password after every Ferry update. Engine updates skip versions made for a newer macOS than yours (Mach9 0.5.0 needs macOS 27); they're offered once you upgrade.

1.5.3: DirectX 9 games that close right after starting on Mach9 get the crash message and a fix: Report MULTIPLYADD blending (turned on for RenderWare games by the Compatibility Check), with Report all DirectX 9 features as a fallback.

1.5.2: Troubleshoot's anti-cheat page gives a straight answer. Ferry searches the game's folders for anti-cheat, checks AreWeAntiCheatYet's list of games (refreshed every few days), and says whether online play can work and what to turn on. The Compatibility Check and the assistant say the same. On Intel Macs, Install Steam is hidden for now: its window stays black under Wine Staging.

1.5.1: A version for Intel Macs, as a beta: Ferry-1.5.1-Intel.dmg. It runs Wine Staging, with DXVK for DirectX 10/11 and WineD3D for older games. D3DMetal, Mullion, Mach9, Xbox PC games and the Linux engine need Apple silicon. "Ferry on Intel Macs" lists what works.

1.5.0: Online play in games with Easy Anti-Cheat that allow Linux players (as on Steam Deck), as a beta: set the game's engine to Mullion and turn on Anti-cheat (Linux engine). The game runs on MetalSharp Wine 11.12's Linux engine in a Windows environment of its own; Steam games connect to the Steam in Ferry. Ferry offers it for games with Easy Anti-Cheat, and Troubleshoot has a page for anti-cheat. Programs added to an environment get their icon.

1.4.2: Clearer anti-cheat messages.

1.4.1: Warnings when the Mac is low on space (games can crash or lose progress without room), a check before playing or updating with almost none, and a Troubleshoot page for it. Window ▸ Logs shows every game's logs and Ferry's own, with a filter. Xbox PC games log far less.

1.4.0: Xbox PC games (made with Microsoft's GDK): copy one from Windows and add it with + ▸ Add Xbox PC Game…, which shows every step. The Xbox sign-in stays in your Keychain.

1.3.1: Explorer-style Open and Save dialogs, with large icons, sortable columns and your Mac's Downloads folder first.

1.3.0: An AI assistant at the bottom of the main window. Apple's model on your Mac chats for free and offers Troubleshoot's fixes as buttons; with your own Claude, ChatGPT or Gemini key it reads logs and settings, changes settings (with Undo) and starts games. Other AI apps can use Ferry too (Settings ▸ AI). Large address aware is offered for crashes of older 32-bit games.

1.2.5: .NET programs start, with Managed DirectX for older .NET launchers. Auto picks the engine for the game a launcher starts. Tessellation detail setting for DirectX 11 games on Mach9.

1.2.4: Windows language per game. Visual Basic 6 runtime in every engine. Optional DirectMusic and DirectPlay, dgVoodoo2 for old 3D games, and DXMT (beta). Troubleshoot pages for music, garbled text and multiplayer.

1.2.3: Use DirectX 9 for DirectX 10/11 games with a DirectX 9 renderer; Ferry offers to turn off Fast Sync for a game stuck waiting on itself.

1.2.0–1.2.2: Real game names, play time, a ⋯ menu per game, shortcuts, settings pages with ⓘ explanations, and downloads that resume.

1.1.0–1.1.1: Ferry checks for its own updates, daily or when it opens; Report a Bug… in Troubleshoot.

1.0.1–1.0.9: VSync and a frame rate limit, PlayStation controllers, controller rebinding, and cleanup after crashes.

1.0: First release.
