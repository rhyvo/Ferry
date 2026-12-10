---
title: Ferry's Wine Engine (beta)
tags: ferry wine engine, ferry engine, fast sync, msync, own engine, beta, wine staging, 4 gb, large address aware, menus, menu bar, mac menu bar, switch back, components, open dialog, save dialog, file dialog, mac panel, folder picker, notifications, ferry notifications, balloon
---
Ferry's Wine Engine is Ferry's own Wine Staging build, a beta to try when a game or program doesn't work well on the other engines, and Auto never picks it.

How it draws: it works like Wine Staging. DirectX 10 and 11 go through DXVK, and everything older goes through WineD3D. The same graphics settings apply.

What it adds:
- 4 GB for 32-bit programs. The setting "Large address aware (4 GB)" gives a 32-bit program 4 GB of memory space instead of 2 GB, for programs that run out of memory and crash. On by default. Turn it off if the program won't start.
- Menus in the Mac menu bar. While the program's window is in front, its File, Edit and other menus also show at the top of the screen, like a Mac app. They stay in the window too. The setting "Menus in the Mac menu bar" is on by default; turn it off if the menus act strangely.
- Shortcut labels in those menus show Ctrl as the Control symbol, or the Command symbol if "Command as Ctrl" is on for the program.
- Fast Sync (from version 11.23-ferry2). The setting "Fast synchronization (MSync)" lets the program's parts take turns without asking Wine's server each time, which is faster. On by default, in Compatibility. On 11.23-ferry1 the setting is hidden. If textures stay blurry or loading hangs, see the article about Fast Sync stalls.
- Mac Open and Save panels (from 11.23-ferry2). The setting "Mac Open and Save panels" shows Open and Save dialogs and folder pickers as the Mac's own panel, with its sidebar, iCloud Drive, recents, tags and search. On by default. A dialog the panel can't do (its own layout or hook, extra buttons or text boxes, a name that doesn't exist yet), or one opened while a full-screen game holds the display, stays a Windows one: Explorer-style where that window can show it and Explorer file dialogs is on, otherwise Wine's simpler one. The log says why in a line starting "macpanel: fallback:".
- Notifications as Mac notifications (from 11.23-ferry2). Windows notifications (tray balloons) show as Mac notifications from Ferry Notifications; clicking one brings the program forward. On by default. The first one makes macOS ask once: "Ferry Notifications" Notifications, Allow. To change it later: System Settings ▸ Notifications ▸ Ferry Notifications. When the setting is off, or not allowed, the program shows Wine's own small balloon at the top right of the screen.

The 4 GB and menu settings are under Advanced; panels and notifications under Compatibility. They only show on Ferry's Wine Engine (beta). On an older engine version, panels and notifications are greyed out with what they need: update it in Settings ▸ Engines. For a program in another's Windows environment, the menu setting is greyed: set it in that program's settings.

From 11.23-ferry2 it also fixes launchers' sign-in windows, Rosetta crashes, display modes, the microphone and more by itself: see More fixes in Ferry's Wine Engine.

Installing it: it is not downloaded when a game starts. Open Settings, then Components, and install Ferry's Wine Engine (beta). Until then, it is greyed out in the engine picker and says what it needs. It runs in a Windows environment of its own, so the first start takes a little longer while that is set up. It works on Apple silicon and on Intel Macs.

Switching back: open the program's settings and pick another engine, such as Wine Staging with DXVK, or Auto. Nothing else changes, and the program's files and saves stay where they are.

If something goes wrong: use Troubleshoot (right-click the program) to read its log and try another engine, and Report a Bug if the engine itself is the problem. As a beta, it may have rough edges.
