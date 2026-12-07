# How Ferry picks an engine

[← Back to the README](../README.md)

Ferry reads each program without running it, to see whether it's 32- or 64-bit and which graphics it uses:

| Game | Engine | How it draws |
|---|---|---|
| 64-bit DirectX 11 / 12 | **D3DMetal** | Apple's own translator, straight to Metal |
| DirectX 9, DirectX 10, 32-bit DirectX 11, Vulkan | **Mach9** | DirectX and Vulkan straight to Metal, no Rosetta |
| OpenGL and Clickteam games | **Mullion** | DirectX and OpenGL 4.6 to Metal, no Rosetta |
| Installers and older 32-bit games | **Wine Staging** | WineD3D or DXVK |

If a game closes right after starting, Ferry shows why and offers the next engine to try. Whichever works becomes that game's setting. You can always choose an engine yourself in a game's settings.

**Rosetta:** D3DMetal and Wine Staging run game code through Rosetta. Mullion and Mach9 use FEX instead, so they keep working on a Mac without Rosetta, and Ferry switches to them automatically.

**D3DMetal 4 (beta):** install it from **Settings ▸ Components**. It's Apple's newest D3DMetal on a modern Wine 11, from MetalSharp's x86_64 build, and every D3DMetal game uses it while it's installed. Remove it in **Settings ▸ Engines** to go back.
