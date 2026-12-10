---
title: Getting Windows for free with UTM
tags: utm, virtual machine, vm, no windows pc, windows 11 arm, windows on mac, xbox app, microsoft gdk, copy game, parallels
---
No Windows PC? Run Windows in a free virtual machine on your Mac with UTM, install the game there through the Xbox app, and make the copy for Ferry. You only need it to make the copy; you play the game in Ferry.

What you need:
- UTM: free from getutm.app. The Mac App Store version costs money but is the same app.
- Windows 11 for Arm: a free download from Microsoft's website (search "Download Windows 11 Arm64"). Windows needs a licence of its own, the same as on a PC.
- Free disk space: about 64 GB for Windows, plus about twice the game's size.

Set up Windows in UTM:
1. Download Windows 11 Arm64 (the .iso file) from Microsoft.
2. Open UTM and click Create a New Virtual Machine ▸ Virtualize ▸ Windows.
3. Leave "Install drivers and SPICE tools" ticked, then choose the .iso file.
4. Keep the suggested memory and disk size, then click Save.
5. Click the play button and follow Windows' setup.

Get the game:
6. In Windows, install the Xbox app from the Microsoft Store.
   Sign in with the account that owns the game.
7. Install the game from the Xbox app.
8. Follow Part 1 of "Installing a Microsoft GDK game, step by step".
   The game opens in the virtual machine too. It only has to reach its main menu once.
9. Put the .zip in OneDrive (built into Windows) or another cloud drive, then download it on the Mac.
10. Carry on with Part 3 of that guide.

Keep the virtual machine to bring game updates across later. Otherwise, delete it in UTM to get the space back.
