---
title: Games made with Microsoft's GDK
tags: microsoft gdk, xbox, microsoft store, xbox app, sign in, microsoftgame.config, protected exe, zip, import, export, full screen, clicks too low, stretched picture
---
Ferry recognises games made with Microsoft's GDK, such as games from the Xbox app or Microsoft Store on PC. They are a folder, or a .zip of one, with a file called MicrosoftGame.config next to the game's .exe. They show as "Microsoft GDK" games. Ferry only runs a copy you made from your own PC. It doesn't download or decrypt games.

Copying the game from Windows (the full walkthrough, from the Windows PC to signing in, is "Installing a Microsoft GDK game, step by step"):
The .exe in the Xbox app's folder is protected, so a plain copy won't start on a Mac. Do this on your Windows PC:
1. Start the game once on Windows.
2. Open C:\XboxGames\<game name>\Content.
3. Move the .exe to the Desktop, then copy it back.
4. Compress Content to a ZIP.
5. Bring the zip to the Mac and drop it on Ferry.
If a copy still has the protected .exe, Ferry shows these steps and doesn't add the game.
No Windows PC? See "Getting Windows for free with UTM".

Adding it:
- A copied folder is used where it is.
- A zip is unpacked by Ferry. A zipped folder named "Content" takes the zip's name.

Engines:
- Only Auto, D3DMetal and Mullion are offered for these games.
- Auto picks D3DMetal on MetalSharp Wine x86_64 (it needs Rosetta), otherwise Mullion.
- Mullion's backend setting can choose DXMT.

At every start Ferry puts its Xbox runtime and file-picker helpers into the game's Windows environment, installs the game's GameInput (controller support) once, and places the Xbox sign-in.

Signing in to Xbox:
- The game's own Sign In button shows a small window with a code. Enter it at microsoft.com/link. After that the game signs in by itself.
- Ferry keeps the sign-in in a private file on your Mac that only your user account can open, so the Mac never asks for your password for it. It is put into the game's environment only while the game runs.
- The game's settings ▸ Tools & Saves ▸ Xbox ▸ Sign Out removes it. It's greyed out while a GDK game is running.
- Online play works (online servers and friends), and so does offline play with no network.

Full screen:
- When such a game went full screen while starting, it could go on drawing at its window's size. The picture was slightly stretched, and clicks landed lower than the pointer, more so further down the screen.
- From Ferry 1.6.1, Ferry corrects this by itself at start, on every engine these games run on: about 3 seconds after the game goes full screen, and once more after about 10 seconds. It was tried on one Mac, with one game on D3DMetal, and cured it there.
- If it still happens, leave full screen and go into it again, with the game's own full-screen key or setting. That gets the size right. Troubleshoot ▸ "In full screen, clicks land too low or the picture looks stretched" says the same.

Importing and exporting:
When a game imports or exports a file (a save, a world, a mod), it opens Wine's own Explorer-style file dialog, starting in your Mac's Downloads folder. With Explorer file dialogs off in the game's Compatibility settings, they open Wine's plainer one instead.

Not supported:
- Buying in the game's store.
- Add-ons opened by double-clicking a file.
