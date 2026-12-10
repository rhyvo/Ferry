# Translating Ferry

[← Back to the README](../README.md)

Ferry's interface is in English, with each other language in `Resources/<language>.lproj/`. Ferry shows the Mac's language when it has it (System Settings ▸ General ▸ Language & Region, or a language for Ferry only under Applications there), and English otherwise. The translations other than English were made by machine; corrections from people who speak the language are welcome.

## The files

| File | What's in it |
|---|---|
| `Resources/en.lproj/Localizable.strings` | Every string Ferry's windows show, in English. Made by `./strings.sh`: don't edit it by hand. |
| `Resources/<language>.lproj/Localizable.strings` | The same keys, translated. |
| `Resources/en.lproj/Localizable.stringsdict`, `Resources/<language>.lproj/Localizable.stringsdict` | The texts that change with a number ("1 program", "5 programs"), one entry each, in English and in every language, with a text for each plural form the language has (below). |
| `Resources/<language>.lproj/InfoPlist.strings` | What macOS shows when Ferry asks for a permission (camera, microphone, folders). |
| `Info.plist` | `CFBundleLocalizations` lists every language folder; macOS only offers the ones listed. |

Each line is `"English" = "Translation";`. The key on the left is the English as Ferry's code writes it; never change it. Change only the text on the right.

## Fix a translation

1. Find the line in `Resources/<language>.lproj/Localizable.strings` (search for the English, or for the wrong text).
2. Change the text on the right, keeping every placeholder (below).
3. Run `Tests/check-lproj.sh <language>` (a second, builds nothing), then `bash Tests/run.sh`: they check the files still have every key, the same placeholders, no blank text, no percent sign printf could read as a placeholder (write Turkish "yüzde 0", not "%0'da"), the edge spaces of ", ", " · " and " " kept (all but Japanese and Chinese), and that a setting's title quoted in another text matches its translated title (`Tests/check-titles.sh`).

## Add a language

1. Copy `Resources/en.lproj` to `Resources/<code>.lproj`, with the code macOS uses (`fr`, `de`, `pt-BR`, `pt-PT`, `zh-Hans`, `zh-Hant`, `es`, `ar`…).
2. Translate the text on the right of every line in both files. Keep the keys as they are.
3. Add the code to `CFBundleLocalizations` in `Info.plist`.
4. Run `./strings.sh` (it puts the file in the same order as English and lists anything missing), then `bash Tests/run.sh`.
5. Check it on its own first, without building anything: `Tests/check-lproj.sh <code>` (see "How to translate one language").
6. Check it in Ferry with the safe copy below.

### Look at a language in Ferry without touching your real Ferry

`open build/Ferry.app --args -AppleLanguages …` is not safe: the build has Ferry's real bundle id (`app.ferry.Ferry`), so if Ferry is already running macOS only brings that one forward and ignores the language, and a build that does start uses your real library, preferences and Keychain entries. Use a copy with a bundle id of its own, its own data folder and `open -n`:

```sh
./build.sh --no-install
rm -rf /tmp/ferry-lang && mkdir -p /tmp/ferry-lang/data
cp -R build/Ferry.app /tmp/ferry-lang/Ferry.app
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.rhyvo.ferry.dev-lang" /tmp/ferry-lang/Ferry.app/Contents/Info.plist
codesign --force --deep --sign - /tmp/ferry-lang/Ferry.app
open -n /tmp/ferry-lang/Ferry.app --env FERRY_DATA_DIR=/tmp/ferry-lang/data --args -AppleLanguages "(<code>)"
```

- The new bundle id gives the copy its own preferences, so nothing in your real Ferry's settings changes; `FERRY_DATA_DIR` (development builds only) gives it an empty library in `/tmp/ferry-lang/data` instead of `~/Library/Application Support/Ferry`; changing the id breaks the signature, so it is signed again ad hoc.
- To see the library and not the first-run setup, put a `library.json` with one fake entry in the data folder. To open Settings or Troubleshoot straight away add `--env FERRY_DEV_SETTINGS=general` or `--env FERRY_DEV_TROUBLESHOOT=1`.
- Arabic: on macOS 27.0.1 a launch with only `-AppleLanguages "(ar)"` shows Arabic text but keeps the left-to-right layout (a five-line AppKit test app does the same, so it isn't Ferry). To see the mirrored layout add `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES` after it.
- Don't add AI keys, make Mac shortcuts or install engines in the copy: those go to the Keychain and to `~/Applications`, which are shared. Delete `/tmp/ferry-lang` when done.

## How to translate one language

The shortest path for one language (`<code>` is the folder name: `fr`, `pt-BR`, `zh-Hans`…). You never need to build Ferry.

1. Copy English's three files: `cp -R Resources/en.lproj Resources/<code>.lproj`. Don't touch `Info.plist`'s language list or any other language's folder; the language is added to `CFBundleLocalizations` once, when it is merged.
2. In `Localizable.strings` and `InfoPlist.strings`, translate only the text after the `=`. The key before it stays exactly as it is. In the comment lines (`/* … */`) there is where each text appears, when that helps.
3. In `Localizable.stringsdict`, translate each plural's texts and give each plural form the language has (the table below). Don't change the keys, `NSStringLocalizedFormatKey` or the `NSString…Key` lines. Every text of an entry keeps the placeholders it needs; the plural's own number may be left out where the wording doesn't need it ("it" / "them"). A key ending in `[%lld]` only chooses between forms: the number isn't shown.
4. Stays in English: Ferry, the engines' names (Wine, Wine Staging, D3DMetal, Mach9, Mullion, MetalSharp, DXVK, DXMT, WineD3D, MoltenVK, KosmicKrisp, FEX, Game Porting Toolkit, MetalVR, ALVR), component and library names (DirectX, Vulkan, OpenGL, .NET, Visual C++, Rosetta 2…), launcher names (Steam, Discord, Epic Games, Battle.net…), PCGamingWiki, AreWeAntiCheatYet, game names, file names, paths, commands and anything in quotes that a program prints. The Knowledge pack (`Knowledge/`), logs and the assistant's own instructions aren't translated at all, so there is nothing to do for them.
5. Run `Tests/check-lproj.sh <code>`. It never builds or writes anything; it takes about a second, prints every problem it finds and exits with 1, or prints `<code>: OK` and exits with 0. Fix what it lists and run it again until it says OK:
   - the same keys as English in all three files (none missing, none extra);
   - each text keeps its placeholders: `%@`, `%1$lld`… with their numbers and types, and `{noun}`-style words exactly; two or more `%` placeholders in a text must be numbered;
   - the files are valid (`plutil -lint`) and no text is empty;
   - each plural has the forms its language needs.
6. Then `bash Tests/run.sh` runs everything once (a couple of minutes).

In Russian and Ukrainian the `one` form covers 21, 31 and so on, and in French, Portuguese (Brazil) and Hindi it covers 0 too: leave the number out of a `one` text only when the count can be nothing but 1.

Plural forms each language needs (Unicode's rules for whole numbers): `other` only: Japanese, Korean, Chinese, Indonesian, Vietnamese. `one` and `other`: English, Spanish, French, German, Italian, Dutch, Portuguese, Turkish, Hindi. `one`, `few`, `many` and `other`: Russian, Ukrainian, Polish. `zero`, `one`, `two`, `few`, `many` and `other`: Arabic. `check-lproj.sh` knows these.

## Placeholders and other rules

- `%1$@` (text), `%1$lld` (a whole number) and `%1$d` stand for what Ferry fills in: a game's name, a size, a version. Keep each one, with its number. Move them to wherever the sentence needs them: `"%1$@ installed %2$@"` can become `"%2$@ … %1$@ …"`. A string with two or more must use the numbered form.
- `%%` is a percent sign. A key without any placeholder may contain a single `%` (`100%`); keep it as it is.
- `{noun}`, `{owner}`, `{hz}`, `{dxvkVersion}`, `{dxmtVersion}`, `{macFeaturesVersion}` and `{tessellationStart}` in the settings' texts are filled in later the same way: keep them. `{noun}` becomes the translation of `"game"` or `"app"` (also in this file), so a sentence should read well with either.
- The key `" "` is what goes between two sentences of one paragraph: a space in most languages, nothing (`""`) in Japanese and Chinese.
- Keep in English: the names Ferry, Wine, Wine Staging, D3DMetal, Mach9, Mullion, MetalSharp, DXVK, DXMT, WineD3D, MoltenVK, KosmicKrisp, FEX, Rosetta 2, Game Porting Toolkit, MetalVR, ALVR, Steam, Discord, PCGamingWiki and AreWeAntiCheatYet; DirectX, Vulkan, OpenGL, .NET, Visual C++ and the other library names; game names; file names, paths, commands and anything in quotes that a program prints (`macpanel: fallback:`, `"not found"`).
- Write menu paths as Ferry shows them in that language: `Settings ▸ Components` becomes the translated `Settings` and `Components`, and macOS's own panes the way macOS names them in that language (`System Settings ▸ General ▸ Language & Region`).
- Right-to-left languages (Arabic): with Arabic chosen for Ferry alone the layout stays left to right on macOS 27.0.1 (see the launch note above); a Mac set to Arabic as a whole is expected to mirror the window, but that hasn't been tried. In the text, write paths with `◂` instead of `▸` and arrows as `←` where English has `→`, so they point the way the language reads.
- Fragments: a few keys are part of a sentence, such as `"read %1$@'s logs and settings"` (it fills the `%1$@` of `"Let the assistant %1$@ for this chat?"`). Translate them so the whole sentence reads well; the comment above the key says where it goes.

## What is not translated, on purpose

- The knowledge pack in `Knowledge/` (the assistant reads it) and the assistant's instructions, tool descriptions and tool results, which the AI models read.
- Logs, and the lines Ferry looks for in logs and engine output.
- Setting keys and anything Ferry stores or compares.
- The settings' titles and ⓘ texts and Troubleshoot's problem list stay English in the code (the knowledge pack is made from them) and are translated where the window shows them: they're in `Localizable.strings` like everything else.

## For developers

- SwiftUI literals (`Text("…")`, `Button("…")`, `.help("…")`, `Label("…", …)`) look themselves up already.
- A `String` the window shows is written `String(localized: "…")`, with values interpolated: `String(localized: "Starting \(name)…")`, never `"Starting " + name`. Sentences joined in code use `sentences(…)`, which adds the language's sentence gap.
- Text with a number in it that changes with the number is written once with the number interpolated: `String(localized: "\(n) programs")`, never one string for 1 and one for the rest, and not an added `s`. Its key (`%lld programs`) gets an entry in `Resources/en.lproj/Localizable.stringsdict` with `one` and `other` texts, and in every other language's file; that key has no line in `Localizable.strings` (`./strings.sh` leaves it out). When the number isn't shown in the sentence (it/them, isn't/aren't), put it at the end of the text as `[\(n)]`; the stringsdict texts leave it out.
- Text that the knowledge pack or the assistant also reads stays English with `english("…")` and is shown with `translated(…)`.
- After adding or changing a string, run `./strings.sh`. `bash Tests/run.sh` fails when en.lproj doesn't match the strings in `Sources/`, when a language is missing a string, and when plain English is handed straight to an alert, the status line, an error or an ⓘ.
- Each new string needs a translation in every language before the tests pass again. The new keys are the ones `./strings.sh` lists as missing (it also lists plurals missing from a language's `Localizable.stringsdict`).
- `./strings.sh` reads each language file with `plutil`, so any valid `.strings` spacing, comment or line break is kept; a file that isn't valid stops it before anything is written.
