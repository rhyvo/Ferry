---
title: Ferry's engines and which games each runs
tags: engine, d3dmetal, wine staging, dxvk, wined3d, mullion, mach9, metalsharp, ferry's wine engine, which engine, auto
---
Ferry has four main engines, plus Ferry's Wine Engine (beta). Auto picks one of the four for each game from its graphics and whether it's 32- or 64-bit, and you can choose another in the game's settings. If a game closes right after starting, Ferry offers the next engine to try.

D3DMetal
- Apple's own DirectX 11 and 12 to Metal translator, from its Game Porting Toolkit. Closed source; the only engine made by Apple.
- Runs on the Game Porting Toolkit's Wine (Wine 7.7 with changes from CodeWeavers' open-source Wine), or on MetalSharp's Wine 11 when the optional D3DMetal 4 (beta) is installed from Settings ▸ Components.
- 64-bit programs only. Uses Rosetta 2. Auto's choice for 64-bit DirectX 11 and 12 games.

Wine Staging (WineD3D or DXVK)
- WineHQ's Wine with extra patches. Runs 32- and 64-bit programs, and installers.
- WineD3D draws DirectX 9 and older through OpenGL (Apple's OpenGL stops at 4.1) or Vulkan. DXVK draws DirectX 10 and 11 through Vulkan, then MoltenVK, then Metal.
- Uses Rosetta 2. Auto's choice for installers and many older 32-bit games.

Mullion (MetalSharp Wine)
- A Wine built for Apple silicon. Runs game code with FEX instead of Rosetta (or through Rosetta with MetalSharp's Intel build).
- Draws DirectX 10, 11 and 12 with Mullion, its own version of DXMT, and OpenGL up to 4.6 on Metal. Vulkan through MoltenVK or KosmicKrisp.
- Auto's choice for OpenGL and Clickteam games.
- Runs a game's own DLSS on MetalFX (Super Resolution, and Ray Reconstruction and Frame Generation with the Mullion or VKD3D-Proton renderer) with its DLSS via MetalFX setting on; see DLSS through MetalFX on each engine. D3DMetal runs DLSS Super Resolution only.
- MetalSharp Wine 11.12 also has a Linux engine for some anti-cheat games: the Anti-cheat (Linux engine) setting, a beta. See What's new in the engines.

Mach9
- A Wine built for Apple silicon and made for launchers. Uses FEX, not Rosetta. Needs macOS 26.4 or later.
- Draws DirectX 9 with mtld3d, DirectX 10 and 11 with DXMT, DirectX 12 with vkd3d-proton, and Vulkan 1.4 with KosmicKrisp, all on Metal.
- Auto's choice for DirectX 9, DirectX 10, 32-bit DirectX 11 and Vulkan games.
- DirectX 8 games draw with WineD3D unless DirectX 8 through Metal is on (Mach9 0.7.0 and later, which needs macOS 27): mtld3d then draws them on Metal, usually faster and smoother. It needs Mach9's Direct3D on Metal, and turn it off if the game looks wrong.

Ferry's Wine Engine (beta)
- Ferry's own build of Wine Staging, on Apple silicon (through Rosetta 2) and Intel Macs. Draws like Wine Staging: DXVK for DirectX 10 and 11, WineD3D for the rest.
- Adds 4 GB for 32-bit programs, menus in the Mac menu bar, Fast Sync, Mac Open and Save panels, Mac notifications and launcher sign-in windows. Installed from Settings ▸ Components; Auto never picks it. See Ferry's Wine Engine (beta).

Only D3DMetal (and Rosetta 2) come from Apple. The other engines and their graphics layers are open source, made by independent developers and volunteers, and update from their own projects. What changed in the latest MetalSharp Wine is in What's new in the engines.

Checking for updates: Ferry ▸ Check for Updates… asks GitHub about Ferry and each installed engine. With no engine installed it says there's nothing to check; "Couldn't reach GitHub" means the connection failed.

The top of a game's settings says whether it can start and what it needs. It follows along when an engine is installed, and looks for Rosetta 2 again when you come back to Ferry.
