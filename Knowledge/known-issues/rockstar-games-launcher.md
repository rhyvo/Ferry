---
title: The Rockstar Games Launcher won't install or open
tags: rockstar, rockstar games launcher, social club, preparing to install, installer stuck, installer hangs, launcher closes, launcher error, visit rockstar.com, steam
---
## Symptoms
- Rockstar's installer (Rockstar-Games-Launcher.exe) stays on "Preparing to Install" and never finishes.
- Or the launcher starts, shows Rockstar's error asking you to visit rockstar.com, and closes.

## Why
The installer puts in the launcher's files, Visual C++ and Rockstar's background service, then has to install Social Club, which the launcher needs to show its window. Under Wine it never gets that far: it stops at "Preparing to Install" for good. Without Social Club the launcher shows its error and closes.

It happens on every Wine: Ferry's Wine Engine (beta) and plain Wine Staging alike. It isn't a setting, and no engine or Troubleshoot fix gets past it yet.

## What to do
- Quit the stuck installer from Ferry's Task Manager. It has already done everything it can, and waiting longer doesn't help.
- For a Rockstar game bought on Steam: install and start it from Steam in Ferry. Steam installs the Rockstar Games Launcher and Social Club its own way, without that installer window. This route hasn't been tested in Ferry yet, so it may not work either.
- Troubleshoot shows a note about this on every page for Rockstar's installer or launcher.
