# Frequently asked questions

[← Back to the README](../README.md)

**How do I play Windows games on a Mac?** [Download Ferry](https://github.com/rhyvo/Ferry/releases/latest), drag the game's `.exe`, folder or archive onto its window (or install Steam from Ferry), and press **Play**. Ferry picks the engine and installs what the game needs.

**Is Ferry a free alternative to CrossOver or Whisky?** Yes. Like them it runs Windows games through Wine and Apple's D3DMetal, but it's free, picks the engine and settings per game for you, and keeps its engines up to date with one click.

**Does it work with Steam games?** Yes. Ferry installs Steam for Windows in one click and lets you add its games to your library. Games with kernel anti-cheat can't run on any Mac translation layer, and online play with Easy Anti-Cheat needs a game that allows Linux players and the **Anti-cheat (Linux engine)** setting, a beta (see [What can't run](what-cant-run.md)).

**Can it run Xbox app or Microsoft Store games?** Yes, games made with Microsoft's GDK (e.g. Minecraft: Bedrock Edition), online play included. Copy the game from Windows once, then add it with **+ ▸ Add Xbox PC Game…**, which walks you through every step. No Windows PC? Windows in a free [UTM](https://mac.getutm.app) virtual machine works for making the copy. Your Xbox sign-in stays on your Mac, in a private file only your account can open.

**Is it really free?** Yes. Ferry costs nothing, and so do all the engines and libraries it downloads.

**Do I need to know about Wine?** No. That's the point of Ferry. If you do, every engine and setting is there for you to change.

**Where are my games and saves?** Games run from wherever you keep them. Ferry's engines and Windows environments live in `~/Library/Application Support/Ferry`. Each game's saves are kept apart from its environments, so switching engines never loses them. **Back Up Saves** in a game's settings zips them to Documents.

**How do I uninstall it?** Delete `Ferry.app` from Applications, and `~/Library/Application Support/Ferry` if you want its engines and environments gone too.

**A game doesn't work. What now?** Right-click it and choose **Troubleshoot…**. Ferry reads the game's log, suggests fixes, and can try another engine.
