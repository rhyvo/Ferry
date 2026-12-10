---
title: Textures stay blurry, loading hangs or sounds go missing
tags: blurry textures, low detail, grey textures, loading screen stuck, hangs, missing sounds, fast sync, msync, stall
---
## Symptoms
Textures stay blurry, grey or low-detail and never sharpen. A loading screen hangs. Some sounds go missing. Troubleshoot may show "Part of it was stuck waiting for over a minute".

## Why
Ferry's Fast Sync (MSync) handles how a game's parts take turns, and is faster than Wine's usual way. But with it on, a busy part of a game can keep a shared lock to itself, so a waiting part never gets its turn. If that part loads sharp textures or sounds, they never arrive. Wine writes a line in the log for each minute a part waits.

## Which engines have Fast Sync
Fast Sync works only on engines that have it built in: MSync, or on the Game Porting Toolkit's Wine an older form of it called esync. Ferry checks each engine's files when it is installed or updated, and shows the "Fast synchronization (MSync)" setting only on engines that have one of them.
- D3DMetal has it (esync on the Game Porting Toolkit's Wine, MSync on MetalSharp's x86_64 Wine), and so do Mullion and Mach9 (MSync).
- Ferry's Wine Engine has it from version 11.23-ferry2; older versions don't.
- Wine Staging (the DXVK and WineD3D engines) doesn't.

Where an engine doesn't have it, the setting is hidden for games on it and turning it off isn't offered there. Your choice is kept: if the game moves to an engine with Fast Sync, it applies again. A new game's engine is installed at its first start, so until then the setting is greyed out.

## Fix in Ferry
- After a run where the log shows that wait, Ferry offers once, when you quit, to turn off Fast Sync for that game. Troubleshoot keeps offering it after that. Both only happen on engines that have Fast Sync.
- Or turn off Fast synchronization (MSync) yourself in the game's Compatibility settings. Turning it off can cost a little speed, and Mach9 is built around it, so turn it back on if it doesn't help.
- If you turned it off and the game is now slow, Troubleshoot ▸ It's slow or stutters offers turning it back on, only on engines that have it.
- On an engine without Fast Sync, the wait isn't caused by it. Troubleshoot offers another engine to try instead, since engines handle this waiting differently.
- Blurry textures can also mean the game thinks it has too little video memory. For DirectX 9 via DXVK, Troubleshoot can tell it there's 2 GB. Check the game's own texture setting too: changing its DirectX version or graphics card can reset it to low.

## What Ferry can't fix
If the log shows a crash, waits in the log come from the crash, not from Fast Sync, and turning Fast Sync off won't help.
