---
title: Play on another screen
tags: streaming, sunshine, moonlight, phone, tablet, tv, ipad, iphone, android, apple tv, remote play, pin, pairing, unpair, not authorized, wi-fi, hotspot, restart sunshine, screen recording, accessibility, local network
---
Ferry can stream your games to a phone, tablet or TV. Sunshine on this Mac sends the picture and sound; Moonlight on the other device shows them and sends back touch, keyboard and mouse. Both are free. Ferry installs Sunshine and lists every game in your library in it.

Set it up (Settings ▸ Streaming)
The page shows Sunshine's state and ticks each step Ferry can see is done.
1. Install Sunshine: LizardByte's own app (about 40 MB), checked to be signed by LizardByte. Optional; needs macOS 14.2 or later.
2. Open Sunshine. macOS asks to let it record the screen and sound and find devices on your network: click Allow.
3. Allow Screen Recording and Accessibility (below).
4. Click Open Sunshine's Page. The browser warns the connection isn't private (Sunshine uses its own certificate): continue to localhost (Safari: Show Details, then visit this website). Make a username and password and keep them; Ferry never makes them. Ferry sets the page to open only on this Mac (Sunshine's Origin Web UI Allowed setting changes it).
5. In Moonlight, choose this Mac: it shows a 4-digit PIN. In Ferry click Pair a Device…, sign in with Sunshine's username and password, choose the device and type the PIN. The sign-in is used only while that window is open.
6. In Moonlight, choose a game. Ferry starts it.

Same network
The other device must be on the same Wi-Fi as the Mac. School, work and public Wi-Fi usually stop devices reaching each other: use a home network, or the phone's Personal Hotspot with the Mac joined to it.

Permissions (System Settings ▸ Privacy & Security)
- Screen Recording: the picture (and the Mac's sound, same pane). Without it Moonlight shows black.
- Accessibility (newer macOS: Device Control and Data Access): touch, keyboard and mouse. Ferry can't check this one.
- Local Network: Moonlight finding the Mac.
- Microphone: only when Sunshine's Audio Sink is set to a device such as BlackHole.
macOS applies a change only when Sunshine starts again: click Restart Sunshine in Settings ▸ Streaming. Sunshine's own Restart keeps its first process, so it isn't enough. Ferry names a permission Sunshine's log says was refused.

Restart and quit
Settings ▸ Streaming has both; either ends a stream, so Ferry asks first if a device is streaming. By hand: Control-click Sunshine's icon in the menu bar ▸ Quit (a plain click opens its page).

The game list
Each game is one app in Sunshine's list, next to your own (left alone). Choosing it opens a ferry://launch link, which only starts a game in your library. Sunshine reads the list when it starts: after adding or removing games, Restart Sunshine (the page says when).

Controllers
Touch, keyboard and mouse pass on. A controller held at the other device needs LizardByte's separate, paid virtual controller driver, which Ferry doesn't install. A controller on the Mac works as usual.

If it doesn't work
- Moonlight can't find the Mac: Local Network on for Sunshine, same Wi-Fi (above), Mac awake. If asked whether Sunshine may accept incoming connections, click Allow. Moonlight can add the Mac by IP address.
- Moonlight says the device isn't paired or authorized: it was paired more than once, and Sunshine refuses a device with several pairings. Settings ▸ Streaming says so and has Remove Extra Pairings (keeps the newest).
- Black picture or no sound: Screen Recording, then Restart Sunshine.
- Touch or keys do nothing: Accessibility, then Restart Sunshine.
Troubleshoot has a page: Moonlight can't find my Mac, or playing on another screen doesn't work.

Updates and removal
Sunshine is updated or removed in Settings ▸ Engines. Quit Sunshine first.
