---
title: Getting Windows for free with UTM
tags: utm, virtual machine, vm, no windows pc, windows 11 arm, windows on mac, xbox app, microsoft gdk, copy game, parallels
---
No Windows PC? You can run Windows inside a free virtual machine on your Mac with UTM, install the game there through the Xbox app, and make the copy for Ferry. You only need it to make the copy; you play the game in Ferry.

What you need:
- UTM: free from getutm.app (the Mac App Store version costs money but is the same app).
- Windows 11 for Arm: free download from Microsoft's website (search "Download Windows 11 Arm64"). Windows needs a licence of its own, the same as on a PC.
- Free disk space: about 64 GB for Windows, plus about twice the game's size.

Set up Windows in UTM:
1. Download Windows 11 Arm64 (the .iso file) from Microsoft.
2. Open UTM and click Create a New Virtual Machine ▸ Virtualize ▸ Windows.
3. Leave "Install drivers and SPICE tools" ticked. Choose the .iso file you downloaded.
4. Keep the suggested memory and disk size, then click Save.
5. Click the play button and follow Windows' setup.

Get the game:
6. In Windows, open the Microsoft Store, install the Xbox app, and sign in with the account that owns the game.
7. Install the game from the Xbox app.
8. Follow Part 1 of "Installing a Microsoft GDK game, step by step".
   The game opens in the virtual machine too. It only has to reach its main menu once.
9. Move the .zip to the Mac: in Windows, put it in OneDrive (built in) or another cloud drive, then download it on the Mac.
10. Carry on with Part 3 of that guide.

Keep the virtual machine if you want to bring game updates across later. Otherwise you can delete it in UTM to get the space back.
