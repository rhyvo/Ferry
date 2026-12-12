---
title: VR games and headsets (MetalVR, beta)
tags: vr, vr beta, beta, virtual reality, headset, quest, rift, vive, index, psvr2, openxr, steamvr, alvr, metalvr, mullion
---
Ferry can show PC VR games in a headset through MetalVR, a free, open-source VR runtime for Apple-silicon Macs. It is an optional download: Settings ▸ Components ▸ MetalVR (VR headsets, beta), about 20 MB, downloaded from MetalVR's own releases and checked against its checksum. It is updated with the engines, and removed in Settings ▸ Engines. It isn't offered on Intel Macs.

VR is a beta in Ferry: the switch is called VR (Beta). It hasn't been tried with every headset, so some may not work yet, and reports help.

What a game needs. The game runs on the Mullion engine, MetalVR is installed, and VR (Beta) is turned on in the game's settings. Until then that switch is greyed out and says what it needs; it is never hidden on Apple silicon. Games that use OpenXR talk to MetalVR directly. Games that need SteamVR run through SteamVR inside the game's Windows environment, which MetalVR gives its own driver; start SteamVR once in that environment first.

Headsets. MetalVR says these have been tried on real hardware so far (its release notes for 0.3.0, December 2026; that exact build was tested with a simulated headset only):
- Oculus Rift CV1, Meta Quest headsets (through ALVR) and PlayStation VR2.
- HTC Vive Pro, in part: the picture and head turning work, positions from the base stations don't yet. Its wands connect, but their buttons haven't been tried in a game.
Not tried by MetalVR yet: Valve Steam Frame, Valve Index, Oculus Rift S, HTC Vive and Vive Pro 2. Expect rough edges. Ferry itself hasn't been tried with a headset yet.

New in MetalVR 0.3.0. MetalVR says SteamVR games on a Quest stutter less. It can also show VR games that draw with OpenGL, but those need WineMetalGL 4.8.0, and MetalSharp Wine 14.0 (the newest) has 4.6.0, so they don't work in Ferry yet. Update MetalVR in Settings ▸ Engines; no setting changes.

Setting it up per game. In the game's settings, under Compatibility, turn on VR (Beta) and pick VR headset.
- Meta Quest or another headset streamed with ALVR: open ALVR (version 20) on the headset, which shows a name such as 1234.client. Type it in Headset name. The Mac and headset need the same network, or a USB cable (name it client.wired and install Android's platform tools).
- Oculus Rift, Vive, Valve Index, PlayStation VR2: plug the headset's cables into the Mac first. For the Rift and Vive family macOS hides the headset's screen until you allow it once; MetalVR's guide for that headset explains the one step, which asks for your Mac's password.

What Ferry does. When the game starts, Ferry tells its Windows environment that MetalVR is the OpenXR runtime, sets MULLION_METALVR to 1 so Mullion can share pictures with it, and starts MetalVR's server for your headset. When the last VR game closes, Ferry stops that server. A server you started yourself is left alone, and one left running by an earlier Ferry is stopped. Turning VR off, or removing MetalVR, undoes what Ferry set up in the game's Windows environment the next time a game in that environment starts, unless another game there still has VR on.

Limits. One game can show in the headset at a time. MetalVR has no audio to the headset, and without a Rift's sensors the headset tracks turning only, not walking. A game with a flat mode starts flat if no headset answers. Games that use DirectX 12 may not work.

If the headset shows nothing: check the engine is Mullion, MetalVR is installed, the headset is on and its name matches, then start the game again. Troubleshoot has a page for this, and MetalVR's server log is in Ferry's Logs folder.
