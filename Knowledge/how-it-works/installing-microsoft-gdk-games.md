---
title: Installing a Microsoft GDK game, step by step
tags: install, how to install, copy from windows, xbox app, microsoft store, xboxgames, content folder, protected exe, zip, usb drive, transfer, microsoft gdk, add game, sign in, move saves, no windows pc, virtual machine, utm
---
Games from the Xbox app or the Microsoft Store on PC are "Microsoft GDK" games. Ferry runs a copy you make on Windows; it doesn't download games.

What you need:
- The game: installed through the Xbox app on Windows, on an account that owns it.
- A Windows PC: or a free virtual machine on your Mac (see "Getting Windows for free with UTM").
- A way to move a big file: a USB drive, a cloud drive or a network share.

Part 1: on Windows
1. Start the game once and wait for its main menu, then close it.
2. Open File Explorer and go to C:\XboxGames\<game name>\Content.
   Not there? In the Xbox app, click ⋯ next to the game, then Manage ▸ Files ▸ Browse.
   It's the right folder when it has a file named MicrosoftGame.config.
3. Drag the game's .exe file from that folder to the Desktop.
4. Copy the .exe from the Desktop back into the Content folder.
   The original is locked to that PC. The copy runs anywhere.
5. Go up one folder, then right-click Content ▸ Compress to ZIP file.
   On Windows 10: right-click Content ▸ Send to ▸ Compressed (zipped) folder.

Part 2: move it to the Mac
6. Copy the .zip file to your Mac's Downloads folder.
   A USB drive must be formatted exFAT, not FAT32 (FAT32 can't hold files over 4 GB).

Part 3: on the Mac
7. In Ferry, click + ▸ Add Xbox PC Game…
8. Drag the .zip into the box at the top, or click Choose…
   Dragging the .zip onto Ferry's main window works too.
9. Wait while Ferry unpacks it into your Games folder.
   It should say "Microsoft GDK game".
   If it says the program is still protected, steps 3 and 4 didn't work. Do them again and make a new zip.
10. Click Add and Play.
    The first start is slower: Ferry installs controller support once. Then the game's main menu opens.

Part 4: sign in to Xbox (for online play)
11. In the game, click Sign In. A small window shows a code.
12. On your phone or computer, go to microsoft.com/link and sign in to your Microsoft account.
13. Type the code there. The game signs in by itself from now on.
    Ferry keeps the sign-in in a private file on your Mac that only your user account can open.

Bringing your saves:
- Saves kept online: they come back when you sign in.
- Other saves: use the game's own export on Windows, copy the file to Downloads on the Mac, then use the game's import. A file window opens in Downloads.

Engine: leave it on Automatic. Only D3DMetal and Mullion can run these games.

If something goes wrong:
- The game doesn't reach its menu: set the engine to Automatic and start it again.
- To sign out: quit the game, then open its settings ▸ Tools & Saves ▸ Xbox ▸ Sign Out.
- Game updates: update it on Windows and do Parts 1 and 2 again. Then replace the files in the game's folder (right-click the game in Ferry ▸ Show Files in Finder).
