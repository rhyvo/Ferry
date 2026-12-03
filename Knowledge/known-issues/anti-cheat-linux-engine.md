---
title: Playing Easy Anti-Cheat games online (Linux engine, beta)
tags: anti-cheat, areweanticheatyet, will it work online, easy anti-cheat, easyanticheat, eac, battleye, online, multiplayer, linux engine, linuxhost, steam deck, beta, start_protected_game
---
## Symptoms
An online game with Easy Anti-Cheat won't connect, kicks you out, or says its anti-cheat isn't running. The Compatibility Check or Troubleshoot found Easy Anti-Cheat.

## Why
Easy Anti-Cheat doesn't run under Wine's normal Mac engines. It does run in games whose developers allow Linux players (as on Steam Deck), and MetalSharp Wine 11.12 added a Linux engine for them: a Linux build of Wine that runs in normal Mac processes, with no virtual machine, so the anti-cheat takes the path it takes on Linux.

## Will it work? Ask Troubleshoot first
Game ▸ Troubleshoot… ▸ "Anti-cheat stops it, or it can't play online" gives a straight answer for the game. Ferry looks through the game's folders for its anti-cheat, names it, and checks the game on AreWeAntiCheatYet's list (areweanticheatyet.com). Ferry downloads that whole list, so no game names are sent.
- Kernel-level anti-cheat: online play can't work on a Mac.
- Listed as Broken, Denied (the developer blocks Linux players) or Planned: online play won't work in Ferry, on any engine. Single-player or offline modes may still work.
- Easy Anti-Cheat, listed as Supported or Running: it should work on the Linux engine, and Troubleshoot has a Turn On button for it. Not on the list: the Linux engine is the only way it can work, so it's worth trying.
- BattlEye: not tested on the Linux engine yet.
The Compatibility Check and the assistant say the same.

## Fix in Ferry
- In the game's settings, set Graphics engine to Mullion, then turn on Anti-cheat (Linux engine, beta) under it. It needs MetalSharp Wine 11.12 or later (update Mullion in Settings ▸ Engines if it's greyed out).
- The game gets a Windows environment of its own, made by the Linux engine. Ferry never mixes it with the game's other environments. Saves made there stay there; Steam Cloud still syncs games that use it.
- Steam games: add the game inside Steam's environment as usual, start Steam from Ferry and sign in, then press Play on the game. It connects to that Steam, goes online with your account, and Steam shows it running. If Steam isn't running, Ferry says so instead of starting it.
- The first start takes a minute or two: the engine unpacks itself once (about 1.4 GB, listed in Storage) and makes the game's environment.
- Most of Ferry's other settings don't apply on this engine and are hidden while it's on. The renderer can still be changed under Graphics ▸ Advanced, and launch arguments and environment variables still work.
- After force-quitting a game, wait a minute before starting it again: some games' servers refuse a new session until the old one times out.
- The game's Last start log (Show Log) includes the engine's session log, Steam's side of the connection and Easy Anti-Cheat's own log, which says whether it loaded.

## What Ferry can't fix
- Games whose anti-cheat doesn't allow Linux players are still refused by the anti-cheat itself. Troubleshoot says which those are, from areweanticheatyet.com.
- BattlEye isn't tested on this engine yet.
- Kernel-level anti-cheat (Riot Vanguard, ACE, EA Anti-Cheat) can't run on a Mac at all.
- On a Mac with 8 GB of memory, the game and Steam together use most of it: close other apps while playing.
