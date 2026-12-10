# Ferry on Intel Macs (beta)

[← Back to the README](../README.md)

Download `Ferry-<version>-Intel.dmg` from the [latest release](https://github.com/rhyvo/Ferry/releases/latest); install it the same way as on Apple silicon.

The `-Intel.dmg` runs Wine Staging only (DXVK for DirectX 10/11, WineD3D for older games); D3DMetal, Mullion, Mach9, Xbox PC games and anti-cheat need Apple silicon, and Steam needs Ferry's Wine Engine (beta), installed in Settings ▸ Components (its window stays black under Wine Staging alone). 64-bit DirectX 12 games run on Ferry's Wine Engine with MetalVulkan, an optional Intel-only download in Settings ▸ Components, on Macs with AMD graphics that support Metal 3 (Vega, Radeon 5000 and 6000 series) and macOS 15 or later; Ferry only downloads [MetalVulkan](https://github.com/metalsharp/MetalVulkan)'s release and puts its DLLs next to each game that uses it. It hasn't been tested on a real Intel Mac yet.
