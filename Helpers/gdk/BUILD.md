# xgameruntime.dll and gdkpickers.dll

The Xbox runtime and WinRT file pickers that Microsoft GDK games use under Wine (Sources/GDKSetup.swift).

## Source and licences

`Helpers/gdk/source`: a fork of xodus-gaming/xgameruntime (LGPL-2.1), with portions from BedrockOnLinux (MIT) and
WineGDK (LGPL). The licence texts are in `source/LICENSE` and `source/LICENSES/`, and ship inside Ferry.app in
`Contents/Resources/Licenses/gdk` with `NOTICE.txt`. This folder keeps its comments in the public repository.

## Build

x86_64 Windows DLLs, built on a Mac with zig and a Wine build's `widl` and headers (`toolchain/`). Release, from the
repository root:

```
export ZIG=/path/to/zig                 # zig 0.17
export WINE=/path/to/Wine.app/Contents  # has MacOS/widl (or bin/widl) and include/wine/windows
SRC=$PWD/Helpers/gdk/source; B=/tmp/gdk-build
MAP="-fmacro-prefix-map=$SRC/= -ffile-prefix-map=$SRC/="
cmake -S "$SRC" -B "$B" -DCMAKE_TOOLCHAIN_FILE=$PWD/Helpers/gdk/toolchain/toolchain.cmake -DCMAKE_BUILD_TYPE=Release \
  "-DCMAKE_C_FLAGS=-std=gnu23 -idirafter \"$WINE/include/wine/windows\" $MAP" \
  "-DCMAKE_CXX_FLAGS=-idirafter \"$WINE/include/wine/windows\" $MAP"
cmake --build "$B" -j 4
cp "$B/bin/xgameruntime.dll" "$B/bin/gdkpickers.dll" Resources/
```

Tests (`-DENABLE_TESTS=ON`) also need googletest in `source/external/googletest`. The full-screen nudge has its
own, which needs only zig and Wine: `Tests/engine/fullscreen-nudge.sh "$WINE"`.

## Strip

```
python3 Helpers/strip-debug-directory.py Resources/xgameruntime.dll Resources/gdkpickers.dll
```

The prefix maps keep the build machine's paths (from `__FILE__` in the logging) out of the DLLs. Check that none are
left; this must print nothing:

```
strings -a Resources/xgameruntime.dll Resources/gdkpickers.dll | grep -iE "/Users/|$(id -un)"
```

Built this way, the DLLs match the ones in `Resources/` except for their build timestamps. Don't copy any `.lib` or
`.pdb` into Resources.
