---
title: DirectX 12 and newer Vulkan on Intel Macs (MetalVulkan)
tags: intel, intel mac, directx 12, dx12, d3d12, vkd3d-proton, vulkan, vulkan 1.3, moltenvk, metalvulkan, amd, radeon, vega, metal 3, macos 15, ferry's wine engine
---
On an Intel Mac, DirectX 12 games run with MetalVulkan, an optional download in Settings ▸ Components. It brings MetalVulkan's vkd3d-proton (DirectX 12 → Vulkan, with the DXGI it shows the picture through) and its MoltenVK (Vulkan → Metal), a Vulkan driver with more of Vulkan 1.3 and newer than the one built into Ferry's Wine Engine. Both run on Ferry's Wine Engine (beta). It isn't offered on Apple-silicon Macs, where D3DMetal, Mach9 and Mullion already run DirectX 12.

It hasn't been tried on a real Intel Mac yet, only under Rosetta on an Apple-silicon Mac, which proves the software but not an Intel Mac's graphics. Reports from Intel Macs help.

Which Intel Macs it works on
- macOS 15 or later (MetalVulkan's driver needs it).
- AMD Radeon graphics that support Metal 3: Vega (iMac Pro, the Vega options of the 2018–2019 15-inch MacBook Pro and 2019 iMac), the 5000 series (16-inch MacBook Pro 2019, 27-inch iMac 2020, Mac Pro 2019) and the 6000 series (Mac Pro 2019), or such a card in an eGPU.
- Not Intel's own graphics, even where Apple lists them as Metal 3, and not the older Radeon Pro 555X, 560X, 570X, 575X and 580X, which don't support Metal 3.
On any other Mac the download and its settings are greyed with what's missing ("Needs macOS 15 or later", "Needs AMD graphics that support Metal 3"). Ferry looks at the graphics when it opens, so after plugging in an eGPU, quit and reopen Ferry. MacBook Pros with both Intel and AMD graphics haven't been tried: MoltenVK lists the AMD graphics first, so it should be the one used.

Using it
1. Install Ferry's Wine Engine (beta) and MetalVulkan in Settings ▸ Components. MetalVulkan is about 22 MB and never ticked in setup. Ferry installs only MetalVulkan versions it has checked, against checksums it ships; a newer one comes with a Ferry update.
2. Auto then runs 64-bit DirectX 12 games on Ferry's Wine Engine. A game set to that engine by hand gets it too.
3. In a game's settings on Ferry's Wine Engine (Graphics ▸ Advanced): DirectX 12 through vkd3d-proton, on by default, for DirectX 12 games; and Vulkan driver, MoltenVK (built in) or MetalVulkan's MoltenVK, for Vulkan games and DXVK's DirectX 10 and 11.
32-bit DirectX 12 games aren't supported: MetalVulkan has 64-bit DLLs only.

What Ferry does, per game
- At each start it puts five DLLs next to the game's program: d3d12, d3d12core, dxgi, d3d11 and d3d10core, and tells Wine to use them for that start only. Its Windows environment's system32 and registry aren't changed, so other games in it keep Wine's own.
- It keeps a list of its copies (.ferry-vkd3d-proton beside them) and takes only those away when the setting is off or MetalVulkan is removed. A DLL the game came with, or one a mod or ReShade put there, is left alone and used instead; the game's log says so.
- It keeps Wine's fixme messages off for these starts, for every channel, even if the game's own WINEDEBUG turns them on: with them on, MetalVulkan's vkd3d-proton crashes as it starts.

If it doesn't start: Troubleshoot ▸ "A DirectX 12 game won't start on an Intel Mac". The log lines starting "Ferry: DirectX 12 through vkd3d-proton" say what was set up. "Lacking support for single texel alignment" in the log means an unpatched vkd3d-proton ran (often a d3d12.dll that was copied into the game's folder by hand): remove it.

Credit: MetalVulkan is by MetalSharp (github.com/metalsharp/MetalVulkan, AGPL-3.0), built on vkd3d-proton (LGPL), DXVK and MoltenVK (Apache 2.0). Ferry only downloads its release as a separate component and doesn't include any of its code.
