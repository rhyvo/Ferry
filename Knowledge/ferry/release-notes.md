---
title: What changed in each Ferry version
tags: release notes, changelog, what's new, update, version, new features, fixed
---
Newest first. Every version includes the changes before it.

1.5.3: DirectX 9 games that close by themselves right after starting on Mach9. The "closed right after starting" message now also shows when a game quits without an error. RenderWare games need the MULTIPLYADD texture blend, which Mach9 leaves out: Report MULTIPLYADD blending adds it, and the Compatibility Check turns it on for them. Ferry offers it for other games that close this way, with Report all DirectX 9 features as a fallback.

1.5.2: Troubleshoot's anti-cheat page gives a straight answer. Ferry searches the game's folders for anti-cheat, checks AreWeAntiCheatYet's list of games (refreshed every few days), and says whether online play can work and what to turn on. The Compatibility Check and the assistant say the same. On Intel Macs, Install Steam is hidden for now: its window stays black under Wine Staging.

1.5.1: A version for Intel Macs, as a beta: Ferry-1.5.1-Intel.dmg. It runs Wine Staging, with DXVK for DirectX 10/11 and WineD3D for older games. D3DMetal, Mullion, Mach9, Xbox PC games and the Linux engine need Apple silicon. "Ferry on Intel Macs" lists what works.

1.5.0: Online play in games with Easy Anti-Cheat that allow Linux players (as on Steam Deck), as a beta: set the game's engine to Mullion and turn on Anti-cheat (Linux engine). The game runs on MetalSharp Wine 11.12's Linux engine in a Windows environment of its own; Steam games connect to the Steam in Ferry. Ferry offers it for games with Easy Anti-Cheat, and Troubleshoot has a page for anti-cheat. Programs added to an environment get their icon.

1.4.2: Clearer anti-cheat messages.

1.4.1: Warnings when the Mac is low on space (games can crash or lose progress without room), a check before playing or updating with almost none, and a Troubleshoot page for it. Window ▸ Logs shows every game's logs and Ferry's own, with a filter. Xbox PC games log far less.

1.4.0: Xbox PC games (made with Microsoft's GDK): copy one from Windows and add it with + ▸ Add Xbox PC Game…, which shows every step. The Xbox sign-in stays in your Keychain.

1.3.1: Explorer-style Open and Save dialogs, with large icons, sortable columns and your Mac's Downloads folder first.

1.3.0: An AI assistant at the bottom of the main window. Apple's model on your Mac chats for free and offers Troubleshoot's fixes as buttons; with your own Claude, ChatGPT or Gemini key it reads logs and settings, changes settings (with Undo) and starts games. Other AI apps can use Ferry too (Settings ▸ AI). Large address aware is offered for crashes of older 32-bit games.

1.2.5: .NET programs start, with Managed DirectX for older .NET launchers. Auto picks the engine for the game a launcher starts. Tessellation detail setting for DirectX 11 games on Mach9.

1.2.4: Windows language per game. Visual Basic 6 runtime in every engine. Optional Microsoft DirectMusic and DirectPlay, old 3D game fix (dgVoodoo2), and DirectX 10/11 via DXMT (beta). Troubleshoot pages for missing music, garbled text and multiplayer. Settings that wait on another setting are greyed out with what they need.

1.2.3: Use DirectX 9 for DirectX 10/11 games with a DirectX 9 renderer; Ferry offers to turn off Fast Sync for a game stuck waiting on itself.

1.2.1–1.2.2: Faster downloads that resume, with progress; a clearer Storage page; search always shown (⌘F).

1.2.0: A cleaner Ferry: real game names, play time, a ⋯ menu per game, keyboard shortcuts, and game settings in four pages with ⓘ explanations.

1.1.0–1.1.1: Ferry checks for its own updates, daily or when it opens; Report a Bug… in Troubleshoot.

1.0.1–1.0.9: VSync and a frame rate limit on every engine, PlayStation controllers as Xbox controllers, the Controller window with rebinding, cleanup after crashes, and Mullion fixes on Rosetta 2.

1.0: First release.
