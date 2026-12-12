---
title: The game crashes or closes right after starting
tags: crashes, closes immediately, won't start, doesn't open, black screen, try another engine, engine, graphics couldn't start, closes by itself, no error, mach9, mtld3d, directx 9, renderware, multiplyadd, report multiplyadd blending, report all directx 9 features, fallback
---
## Symptoms
The game closes within seconds of starting, or shows a black screen and quits. Sometimes it shows its first screen and then closes by itself without any error.

## Why
Each engine translates Windows and its graphics in a different way, so one engine may fail where another works. The log usually says which: a missing file, graphics that couldn't start, or a crash.

## Fix in Ferry
- When a game closes right after starting, Ferry shows why and offers the next engine to try. Whichever works becomes that game's setting. If you closed it yourself, ignore the message.
- Troubleshoot (right-click the game) reads the log. "This engine's graphics couldn't start" and "It crashed" both offer another engine. A missing library offers to install it. An orange finding still needs its fix; a green tick means the fix is in effect, so start the game again to try it.
- A DirectX 9 game on Mach9 that shows its first screen and then closes by itself, with no error: games built on the RenderWare engine check that the graphics can blend textures with MULTIPLYADD, which Mach9 can't draw yet, and quit without it. Report MULTIPLYADD blending (the game's settings, Advanced) lists it; wherever the game uses that blend it gets a simpler one, so a reflection or shine may look plainer. The Compatibility Check turns it on for RenderWare games, and when another game closes like this Ferry offers it, with the message's first button turning it on and starting again. If it still closes, that game checks for something else: Ferry then offers the fallback, Report all DirectX 9 features, which lists every DirectX 9 feature, including ones Mach9 can't draw, so parts of the game may look wrong. If that fails too, or looks wrong, set Mach9 renderer to WineD3D (slower).
- For a DirectX 10 or 11 game, Use DirectX 9 avoids the newer graphics translation if the game has a DirectX 9 renderer.
- Show Log, in the game's settings: the last lines usually say what went wrong.
- A Steam game started from its own .exe may quit at once, with no error, to have Steam start it again. When it quits cleanly within 10 seconds while Steam runs in Ferry, Ferry looks for it for 30 seconds before saying it closed; if it comes back, nothing is shown. If the message still comes, start the game from Steam's library instead.
- Unreal Engine and Unity DirectX 12 games that crash on start: add the launch argument -dx11 (Unreal) or -force-d3d11 (Unity) so they use DirectX 11.

## What Ferry can't fix
A program that shares another entry's environment, such as a game inside Steam's, can't switch engine on its own; change the engine on the entry that owns the environment. Some games don't run on any engine; anti-cheat is the most common reason.
