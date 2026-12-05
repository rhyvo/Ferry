---
title: What's new in the engines (MetalSharp Wine 11.12)
tags: update, engine update, new version, metalsharp, metalsharp wine, 11.12, mullion, d3dmetal 4, linux engine, anti-cheat, easy anti-cheat, battleye, opengl, winemetalgl, vr, crash report
---
Ferry's Mullion engine (MetalSharp Wine for Apple silicon) and its D3DMetal 4 engine (MetalSharp Wine x86_64, the optional beta) both update from MetalSharp's releases. When a new version is out, Ferry shows Updates available at the top of the library. Installing it needs a few GB free per engine; quit running games first. Each game picks up the new version the next time it starts, and that first start can be slower while its Windows environment is brought up to date. Since Ferry 1.5.5, the ready-made environments new games copy are updated the same way, in about a minute, keeping their installed libraries (Visual C++, DirectX, .NET) instead of installing them all again.

MetalSharp Wine 11.12 (December 2026):

New: a Linux engine for anti-cheat games
- MetalSharp Wine 11.12 adds a Linux engine to its Apple-silicon build. It runs a Linux build of Wine inside normal Mac processes, with no virtual machine, so Easy Anti-Cheat takes the path it takes on Steam Deck.
- It only helps games whose developers allow Linux players. Games whose anti-cheat has no Linux version are still refused, and kernel-level anti-cheat still can't run on a Mac.
- In Ferry it's the Anti-cheat (Linux engine) setting, a beta, on Mullion. The game gets a Windows environment of its own, since the Linux engine refuses one the normal engine made; Steam games connect to the Steam in Ferry. Turning the engine on with an environment variable doesn't work, so use the setting. See the doc on playing Easy Anti-Cheat games online.

Fixes that apply in Ferry
- Mullion: some games that hung at startup while generating code now start, and a crash some games hit shortly after starting, caused by how FEX translates memory ordering, is fixed for the game it affected.
- Both engines: when a game crashes on a thread Windows didn't create (graphics, audio or Metal), the game now ends with one line naming the real error, instead of a second crash report that hid the first. Logs are easier to read.
- OpenGL games on Mullion (WineMetalGL 4.2): some older OpenGL games load and play faster, and particle effects such as rain, smoke and waterfalls draw.
- VR games are smoother, with no flashes of an old view.
- The Apple-silicon download is smaller: Wine's Windows parts no longer carry debug information. Crash backtraces in the log name fewer functions as a result.
- The D3DMetal 4 build changes little: mostly the same as 11.0, with Wine's core and Mullion rebuilt.

Earlier versions this month: 11.0 stopped whole-game freezes when a game starts another program, and 10.5 made games that Steam starts get their graphics settings on the D3DMetal 4 engine.
