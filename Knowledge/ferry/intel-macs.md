---
title: Ferry on Intel Macs (beta)
tags: intel, intel mac, steam, black window, x86_64, x86, amd, radeon, intel graphics, older mac, beta, which download, intel dmg
---
Ferry has a separate version for Intel Macs: Ferry-<version>-Intel.dmg on Ferry's GitHub releases page. The other .dmg is for Apple silicon (M1 and later). It's a beta: it hasn't been tested on a real Intel Mac yet, only on Apple silicon through Rosetta. Reports from Intel Macs help.

What works on Intel Macs:
- Wine Staging, with two engines: DXVK for DirectX 10 and 11 games, and WineD3D for DirectX 9 and older, OpenGL and Vulkan. Auto picks between them.
- Installers, the Windows libraries (Visual C++, DirectX, .NET, XNA, PhysX, OpenAL, video codecs), mods, controllers, Troubleshoot, the log check and the AI assistant with your own Claude, ChatGPT or Gemini key or a model on your Mac.
- Steam, once Ferry's Wine Engine (beta) is installed in Settings ▸ Components. Stock Wine Staging can't show Steam's window (it stays black), but Ferry's own Wine build has patches that make it draw, so Install Steam on an Intel Mac is greyed out until that engine is installed, and the Steam entry it creates uses that engine. A Steam entry added before the engine was installed keeps its old engine: pick Ferry's Wine Engine (beta) for it in its settings. This has only been tried under Rosetta so far, not on a real Intel Mac, so reports help.
- No Rosetta is needed: an Intel Mac runs Windows' Intel code directly.
- 64-bit DirectX 12 games, with MetalVulkan (an optional download) on Ferry's Wine Engine, on Macs with AMD graphics that support Metal 3 and macOS 15 or later; see "DirectX 12 and newer Vulkan on Intel Macs". Elsewhere Ferry tries DXVK, which only works if the game can also use DirectX 11 (some have a launch option such as -dx11).

What doesn't, and why:
- D3DMetal and D3DMetal 4 (Apple's Game Porting Toolkit): Apple made them for Apple silicon only.
- Mullion (MetalSharp Wine) and Mach9: these are Apple-silicon programs.
- Xbox PC games (Microsoft GDK): they need Mullion or D3DMetal 4, so Ferry doesn't add them on Intel Macs.
- Anti-cheat (Linux engine): it runs on MetalSharp Wine, which is Apple silicon only.
- Apple's on-device model for the assistant needs Apple Intelligence, which is Apple silicon only.
- DXMT and DXVK 3 on KosmicKrisp (betas in Components): Apple silicon only.

Options that can't exist on an Intel Mac aren't shown there. Settings ▸ Components and Settings ▸ Engines list only Wine Staging, DXVK, Ferry's Wine Engine (beta), Ferry's own Wine Staging build, which is an option once it's installed from Settings ▸ Components, and the Intel-only MetalVulkan.

Updating: Ferry tells you when a new version is out. On an Intel Mac, download the -Intel.dmg from the releases page.

Needs: an Intel Mac with macOS 14 or later. Graphics go through Apple's OpenGL (WineD3D) or MoltenVK (DXVK and Vulkan), so older or integrated Intel graphics can be slow or draw wrong in newer games.
