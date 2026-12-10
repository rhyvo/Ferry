---
title: DLSS through MetalFX on each engine
tags: dlss, metalfx, nvidia, upscaling, super resolution, ray reconstruction, frame generation, nvngx, streamline, launch.env, metalsharp, mullion, d3dmetal
---
Many newer games come with NVIDIA DLSS. A Mac has no NVIDIA graphics, but two of Ferry's engines can run a game's DLSS on Apple's MetalFX instead. Turn on DLSS via MetalFX in the game's settings (Graphics). Then start the game and choose DLSS in the game's own graphics settings: Ferry can't turn it on inside the game. Games that don't come with DLSS can't offer it.

What each engine runs
- D3DMetal: DLSS Super Resolution (upscaling) only. Ferry's compatibility check may turn this on for games it sends to D3DMetal.
- Mullion (MetalSharp Wine): Super Resolution with the Mullion, DXVK or VKD3D-Proton renderer, and Ray Reconstruction and Frame Generation, when the game offers them, with Mullion or VKD3D-Proton. Not with WineD3D: the switch is greyed until the renderer is changed (Graphics ▸ Advanced). On Mullion the switch is separate and always starts off; only you turn it on, because it adds a file to the game's folder.
- Mach9: the same place has MetalFX upscaling. It isn't DLSS: the game renders at 75% resolution and MetalFX upscales it.
- Wine Staging, Ferry's Wine Engine and the Linux engine: no DLSS. The setting is hidden there.

How it works on Mullion
MetalSharp Wine sets a game up for DLSS only when a small file, .metalsharp/launch.env, is next to the program that starts. MetalSharp's own app writes that file for the games it starts. In Ferry, with DLSS via MetalFX on, Ferry writes it at each start when it finds DLSS's files (nvngx_dlss.dll, nvngx_dlssd.dll or sl.interposer.dll) where MetalSharp Wine looks: the program's folder, a Steam game's whole folder, or an Unreal Engine game's folder. MetalSharp Wine then shows the game an NVIDIA graphics card, so it offers DLSS. The file holds only Ferry's note and the renderer Ferry already uses. It works when Steam restarts the game too.

Ferry removes its file at the next start after you turn the setting off or switch engine. A game removed from Ferry, or pointed at another program, keeps the file: delete the .metalsharp folder next to its program by hand if you like. Every program in that folder reads the same file, so two Ferry entries started from one folder share it.

Ferry never changes or deletes a launch.env it didn't write, or a .metalsharp folder it didn't make. If the folder already has one (for example from MetalSharp's own app), Ferry leaves it alone and says so in the game's log; that file then decides the renderer and DLSS. If the folder can't be written to (read-only, or on a locked drive), the game still starts, without DLSS, and the log says why.

If DLSS isn't offered
- Check that DLSS via MetalFX is on and the engine is D3DMetal or Mullion.
- On Mullion, check the renderer isn't WineD3D.
- Troubleshoot has a page for this: DLSS isn't offered in the game.
