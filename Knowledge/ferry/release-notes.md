---
title: What changed in each Ferry version
tags: release notes, changelog, what's new, update, version, new features, fixed
---
Newest first. Every version includes the changes before it.

1.6.1: Setup shows its download and the disk space it needs, and warns first if there isn't enough. VSync's greyed line gives the real reason. Task Manager ▸ Performance keeps connections after the Mac wakes. Settings ▸ Streaming asks before ending a stream. A game's settings update as soon as an engine is installed. Xbox PC games draw at the right size when they go full screen while starting. Ferry's Wine Engine 11.23-ferry3: Command-Q always works and still asks about unsaved work, clicks land right in programs that start full screen with a smaller resolution, and no hang when the resolution changes.

1.6.0: Every screen redesigned; settings stay visible, greyed with what they need. Ferry's Wine Engine (beta): MSync, fixes from CodeWeavers' open-source Wine, a 4 GB switch for 32-bit games, Windows menus in the Mac menu bar, Mac Open and Save panels and notifications; on Intel Macs it brings Steam, and MetalVulkan (optional) adds DirectX 12 on AMD graphics. 20 languages. Play on another screen with Sunshine. Task Manager's Performance tab. DLSS through MetalFX on Mullion, DirectX 8 through Metal on Mach9, VR through MetalVR (beta). Troubleshoot pages for missing DLLs and VSync.

1.5.6: Settings ▸ Engines has Go Back to an Earlier Version…, for when an engine update breaks games; versions you leave aren't offered again, and Reinstall keeps your version. Updates never delete a game's Windows environment, wait for games still getting ready, can't hang for good, and reinstall libraries that failed.

1.5.5: Faster engine updates: Windows environments are updated in about a minute instead of rebuilt, and a DXVK update only swaps its files. Storage has Open Games Folder; Tools & Saves has the game's folder and Show in Finder.

1.5.4: The Xbox sign-in is kept in a private file only your Mac account can open, not the Keychain, which asked for your password after every Ferry update. Engine updates skip versions made for a newer macOS than yours (Mach9 0.5.0 needs macOS 27); they're offered once you upgrade.

1.5.3: DirectX 9 games that close right after starting on Mach9 get the crash message and a fix: Report MULTIPLYADD blending (turned on for RenderWare games by the Compatibility Check), with Report all DirectX 9 features as a fallback.

1.5.2: Troubleshoot's anti-cheat page gives a straight answer. Ferry searches the game's folders, checks AreWeAntiCheatYet's list of games (refreshed every few days) and says whether online play can work and what to turn on. The Compatibility Check and the assistant say the same. On Intel Macs, Install Steam is hidden for now: its window stays black under Wine Staging.

1.5.1: A beta for Intel Macs: Ferry-1.5.1-Intel.dmg. It runs Wine Staging, with DXVK for DirectX 10/11 and WineD3D for older games. D3DMetal, Mullion, Mach9, Xbox PC games and the Linux engine need Apple silicon. "Ferry on Intel Macs" lists what works.

1.5.0: Online play in games with Easy Anti-Cheat that allow Linux players (beta): set the engine to Mullion and turn on Anti-cheat (Linux engine). It runs on MetalSharp's Linux engine in a Windows environment of its own; Steam games connect to the Steam in Ferry.

1.4.0–1.4.2: Xbox PC games (made with Microsoft's GDK), added with + ▸ Add Xbox PC Game…; low-space warnings; Window ▸ Logs; clearer anti-cheat messages.

1.3.0–1.3.1: An AI assistant in the main window (Apple's model free; your own Claude, ChatGPT or Gemini key to read logs, change settings and start games); Explorer-style Open and Save dialogs.

1.0–1.2.5: First release; VSync and a frame rate limit, PlayStation controllers and rebinding, Ferry's own update check, Report a Bug…, real game names, play time, shortcuts, Windows language per game, .NET, Visual Basic 6, DirectMusic, DirectPlay, dgVoodoo2 and DXMT (beta).
