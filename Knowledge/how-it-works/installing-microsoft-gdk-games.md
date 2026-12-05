---
title: Installing a Microsoft GDK game, step by step
tags: install, how to install, copy from windows, xbox app, microsoft store, xboxgames, content folder, protected exe, zip, usb drive, transfer, microsoft gdk, add game, sign in, move saves, no windows pc, virtual machine, utm
---
Games from the Xbox app or the Microsoft Store on PC are "Microsoft GDK" games. Ferry runs a copy you make from Windows yourself. It doesn't download games.

What you need:
- The game, installed through the Xbox app on Windows, on an account that owns it.
- A Windows PC. No Windows PC? A free virtual machine on your Mac works too: see "Getting Windows for free with UTM".
- A way to move a big file to the Mac: a USB drive, a cloud drive or a network share.

Part 1: on Windows
1. Start the game once. Wait for its main menu, then close it.
2. Open File Explorer and go to C:\XboxGames\<game name>\Content.
   Not there? Open the Xbox app, click ⋯ next to the game, then Manage ▸ Files ▸ Browse.
   You're in the right folder when you see a file named MicrosoftGame.config.
3. Find the game's .exe file in that folder. Drag it to the Desktop.
4. Copy it from the Desktop back into the Content folder. (The original is locked to that PC. This makes a copy that runs anywhere.)
5. Go up one folder. Right-click Content ▸ Compress to ZIP file.
   On Windows 10: right-click Content ▸ Send to ▸ Compressed (zipped) folder.

Part 2: move it to the Mac
6. Copy the .zip file to your Mac's Downloads folder.
   USB drive: it must be formatted exFAT, not FAT32 (FAT32 can't hold files over 4 GB).

Part 3: on the Mac
7. In Ferry, click + ▸ Add Xbox PC Game…, then drag the .zip into the box at the top (or click Choose…).
   Dragging the .zip onto Ferry's main window works too.
8. Wait while Ferry unpacks it into your Games folder. It should say "Microsoft GDK game".
   If it says the program is still protected, step 3 or 4 didn't work. Do them again and make a new zip.
9. Click Add and Play.
10. The first start is slower: Ferry installs controller support once. Then the game's main menu opens.

Part 4: sign in to Xbox (for online play)
11. In the game, click Sign In. A small window shows a code.
12. On your phone or computer, go to microsoft.com/link, sign in to your Microsoft account and type the code.
13. Done. The game signs in by itself from now on. Ferry keeps the sign-in in a private file on your Mac that only your user account can open.
    After Ferry updates, macOS may ask for your Mac password once. Type it and click Always Allow.

Bringing your saves:
- Saves kept online come back when you sign in.
- For other saves, use the game's own export on Windows, copy the file to Downloads on the Mac, then use the game's import. A file window opens in Downloads.

Engine: leave it on Automatic. Only D3DMetal and Mullion can run these games.

If something goes wrong:
- The game doesn't reach its menu: set the engine to Automatic and start it again.
- It starts signed out: you probably clicked Deny on the password prompt. Start it again and click Always Allow.
- To sign out: quit the game, open its settings ▸ Tools & Saves ▸ Xbox ▸ Sign Out.
- Game updates: update it on Windows, do Part 1 and 2 again, then replace the files in the game's folder (right-click the game in Ferry ▸ Show Files in Finder).
