---
title: Anti-cheat, online play, and programs that can't run
tags: anti-cheat, easyanticheat, battleye, vanguard, online, multiplayer, kernel, linux engine, steam deck, 16-bit, dos, microsoft store, drivers, java, denuvo
---
## Symptoms
An online game won't connect or closes, or the Compatibility Check says something will block it.

## Why
- Kernel-level anti-cheat (for example Riot Vanguard, ACE, EA Anti-Cheat) can't run on a Mac at all.
- Easy Anti-Cheat and BattlEye can run outside Windows only in games whose developers allow Linux players, as on Steam Deck. On a Mac that needs MetalSharp Wine's Linux engine (added in MetalSharp Wine 11.12), which Ferry offers as a beta setting: Anti-cheat (Linux engine). Without it, online play in these games doesn't work.
- 16-bit DOS and Windows 3.x programs can't run on modern Wine.
- Microsoft Store packages need the Store and Xbox services, which don't exist outside Windows.
- Windows drivers, and programs that need them, can't run.

## Fix in Ferry
- The Compatibility Check warns about these before you add a game. Troubleshoot's anti-cheat page names the game's anti-cheat and says whether online play can work, using AreWeAntiCheatYet's list of which games allow Linux players.
- Easy Anti-Cheat games that allow Linux players: set the game's engine to Mullion and turn on Anti-cheat (Linux engine, beta). See the doc on playing Easy Anti-Cheat games online.
- Single-player or offline modes of anti-cheat games may still work.
- 16-bit programs: DOSBox can run them.
- An .exe that wraps a Java program needs Java for Windows inside its environment; or run its .jar with Java for Mac.
- Denuvo copy protection often works under Wine but can be slow to start the first time.
- On some engines (D3DMetal and WineD3D with DirectX 10 to 12), Ferry's VSync and frame rate limit work through helper files next to the game. Ferry leaves those out for games with anti-cheat; use the game's own settings there. On WineD3D they also need the game's folder path to use only English letters, digits, spaces and common punctuation (a folder opened through a link counts by the link's path): a game in a folder with other letters (accents, Japanese, Chinese and so on) runs without Ferry's VSync and frame rate limit there, so use the game's own settings or move it to such a folder. A folder name with \ * ? " < > | can't be used by Windows programs at all: rename it. The settings grey VSync and the limit with the reason, also when the engine's own dxgi.dll is missing (reinstall the engine) or its path is longer than Windows allows. Engines' own frame rate limits still apply. Controller remapping isn't used for anti-cheat games either.

## What Ferry can't fix
Kernel-level anti-cheat, drivers and Store packages are limits of Wine on a Mac. No engine or setting changes them. Easy Anti-Cheat and BattlEye games that don't allow Linux players can't play online on any Mac engine.
