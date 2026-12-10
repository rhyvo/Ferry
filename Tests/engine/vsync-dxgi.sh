#!/bin/bash
set -uo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
[[ $# -eq 2 ]] || { sed -n '2,/^# Ends with/p' "$0" >&2; exit 2; }
WINE_ROOT=$(cd "$1" && pwd); DXVK=$(cd "$2" && pwd)
WINE=$WINE_ROOT/bin/wine; SERVER=$WINE_ROOT/bin/wineserver
for f in "$WINE" "$SERVER" "$DXVK/x64/dxgi.dll" "$DXVK/x32/dxgi.dll" "$HERE/Resources/dxgi-vsync-x64.dll"; do
    [[ -f "$f" ]] || { echo "No $f" >&2; exit 2; }
done
ZIG=${ZIG:-$HOME/.ferry-tools/zig-aarch64-macos-0.17.0/zig}
tmp=${TMPDIR:-/tmp}
work=$(mktemp -d "${tmp%/}/vsync-dxgi.XXXXXX")
export WINEPREFIX=$work/prefix WINEDEBUG=fixme-all WINEBOOT_HIDE_DIALOG=1
cleanup() { "$SERVER" -k >/dev/null 2>&1; "$SERVER" -w >/dev/null 2>&1; rm -rf "$work"; }
trap cleanup EXIT
cd "$work"   # DXVK writes its logs to the current folder
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # limit <seconds> <command…>
failures=0
pass() { echo "PASS: $1"; }; fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

for bits in 64 32; do
    target=$([[ $bits == 64 ]] && echo x86_64-windows-gnu || echo x86-windows-gnu)
    "$ZIG" cc -target $target -O2 "$HERE/Tests/windows/devicetest.c" -o "$work/devicetest$bits.exe" || exit 2
done
echo "Wine: $("$WINE" --version)"
limit 300 "$WINE" wineboot -i >/dev/null 2>&1; "$SERVER" -w
[[ -f $WINEPREFIX/system.reg ]] || { echo "wineboot made no prefix" >&2; exit 2; }
cp "$DXVK"/x64/*.dll "$WINEPREFIX/drive_c/windows/system32/"
cp "$DXVK"/x32/*.dll "$WINEPREFIX/drive_c/windows/syswow64/"
{
    printf 'REGEDIT4\r\n'
    for view in "" "\\Wow6432Node"; do
        printf '\r\n[HKEY_LOCAL_MACHINE\\Software%s\\Microsoft\\Windows NT\\CurrentVersion\\AeDebug]\r\n"Debugger"="C:\\\\no-debugger.exe"\r\n' "$view"
    done
    printf '\r\n[HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides]\r\n'
    for name in after helper vsync unset; do for bits in 64 32; do
        z="Z:${WINEPREFIX//\//\\}\\drive_c\\Program Files\\$name$bits\\dxgi"
        printf '"C:\\\\Program Files\\\\%s\\\\dxgi"="native,builtin"\r\n"%s"="native,builtin"\r\n' "$name$bits" "${z//\\/\\\\}"
    done; done
} > "$WINEPREFIX/drive_c/ferry-test.reg"
"$WINE" regedit /S 'C:\ferry-test.reg' >/dev/null 2>&1; "$SERVER" -w

PLAIN="dxgi,d3d9,d3d10core,d3d11,d3d12=b"        # Ferry's WineD3D overrides, also with the helper now
BEFORE="d3d9,d3d10core,d3d11,d3d12=b;dxgi=n,b"   # with the helper before this fix (c1463e7)
LIB="Z:${WINE_ROOT//\//\\}\\lib\\wine"
export FERRY_VSYNC=1 FERRY_FPS=60 FERRY_DXGI_LOG=1
base_ok=""
results() { tr -d '\r' <"$work/$1.out" | grep -aE '^D3D1'; }
loaded() { tr -d '\r' <"$work/$1.out" | grep -a ':loaddll:' || true; }
has() { grep "$@" >/dev/null; }   # grep -q without stopping early: with pipefail, an early stop fails the pipeline

run() {   # run <case> <bits> <helper yes|no> <overrides> <FERRY_WINE_LIB or ""> <devicetest mode or "">
    local name=$1$2 dir="$WINEPREFIX/drive_c/Program Files/$1$2"
    mkdir -p "$dir"; cp "$work/devicetest$2.exe" "$dir/"
    [[ $3 == no ]] || cp "$HERE/Resources/dxgi-vsync-x$([[ $2 == 64 ]] && echo 64 || echo 86).dll" "$dir/dxgi.dll"
    ( if [[ -n $5 ]]; then export FERRY_WINE_LIB=$5; else unset FERRY_WINE_LIB; fi
      export WINEDLLOVERRIDES=$4
      WINEDEBUG=fixme-all,+loaddll limit 120 "$WINE" "C:\\Program Files\\$name\\devicetest$2.exe" $6 ) >"$work/$name.out" 2>&1
    code=$?
    "$SERVER" -w
    echo "---- $name (exit $code; WINEDLLOVERRIDES=$4${6:+; $6})"
    tr -d '\r' <"$work/$name.out" | grep -aE '^D3D1|^Set|^Present|^DONE|unimplemented function'
    echo "---- $name: dxgi and d3d10/d3d11 files loaded"
    loaded $name | grep -aiE 'dxgi|d3d1' | sed 's/^[0-9a-f]*:trace:loaddll:build_module //'
    [[ -f $dir/dxgi-vsync.log ]] && { echo "---- $name: dxgi-vsync.log"; tr -d '\r' <"$dir/dxgi-vsync.log"; }
    log="$dir/dxgi-vsync.log"
}
finished() { [[ $code -eq 0 ]] && grep -q '^DONE' "$work/$1.out" && ! grep -q 'unimplemented function' "$work/$1.out"; }
baseline() {   # baseline <case> <bits>: Wine's own results, or SKIP for what's compared with them
    if finished $1$2; then pass "$1$2: Wine alone: exit 0 ($(results $1$2 | tr '\n' ' '))"; base_ok+=" $1$2 "
    else echo "SKIP: $1$2: Wine alone didn't finish (exit $code); results compared with it are skipped"; fi
}
flaky32() { [[ $1 == *32 ]] && ! finished $1 && ! grep -q 'unimplemented function' "$work/$1.out"; }
same_as() {   # same_as <name> <baseline name>
    if flaky32 $1; then
        echo "SKIP: $1: ended without an abort (exit $code), as 32-bit WineD3D does by itself now and then; not compared"
    elif [[ $base_ok != *" $2 "* ]]; then
        grep -q 'unimplemented function' "$work/$1.out" && fail "$1: aborted" || pass "$1: no abort (exit $code; $2 skipped)"
    else
        finished $1 && [[ "$(results $1)" == "$(results $2)" ]] && pass "$1: exit 0, the same results as $2" \
            || fail "$1: exit $code or results unlike $2's"
    fi
}
no_native() {   # no_native <name>: no native dxgi or d3d10* loaded (no DXVK)
    loaded $1 | grep -aiE '\\(dxgi|d3d10[a-z_0-9]*)\.dll" at [0-9A-Fa-f]+: native$' | has -vi 'Program Files' \
        && fail "$1: a native dxgi or d3d10 file loaded" || pass "$1: no native dxgi or d3d10* loaded"
}
helper_native() {   # helper_native <name> <bits> [where]: the helper loaded native, Wine's own dxgi builtin through it
    local folder=$([[ $2 == 64 ]] && echo x86_64 || echo i386)-windows
    loaded $1 | grep -aF "Program Files\\\\$1\\\\dxgi.dll\"" | has ': native$' && pass "$1: helper loaded native" || fail "$1: helper not loaded"
    loaded $1 | grep -aF "\\$folder\\\\dxgi.dll\"" | has ': builtin$' && pass "$1: Wine's $folder dxgi.dll builtin" || fail "$1: Wine's dxgi not loaded"
    grep -q "loaded Wine's own dxgi from ${3:-FERRY_WINE_LIB}" "$log" 2>/dev/null && pass "$1: helper says so (${3:-FERRY_WINE_LIB})" || fail "$1: helper didn't say so"
}

for bits in 64 32; do
    run plain $bits no "$PLAIN" "" "";          baseline plain $bits
    run plains $bits no "$PLAIN" "" system32;   baseline plains $bits
    run before $bits yes "$BEFORE" "$LIB" system32
    grep -q 'unimplemented function dxgi.dll.DXGID3D10CreateDevice' "$work/before$bits.out" && ! grep -q '^DONE' "$work/before$bits.out" \
        && pass "before$bits: aborts in DXGID3D10CreateDevice" || fail "before$bits: no DXGID3D10CreateDevice abort"
    loaded before$bits | has -iE 'system32\\\\dxgi.dll" at [0-9A-Fa-f]+: native$|syswow64\\\\dxgi.dll" at [0-9A-Fa-f]+: native$' \
        && pass "before$bits: DXVK's dxgi loaded native" || fail "before$bits: DXVK's dxgi not loaded"
    run after $bits yes "$PLAIN" "$LIB" system32
    same_as after$bits plains$bits; no_native after$bits
    run helper $bits yes "$PLAIN" "$LIB" ""
    same_as helper$bits plain$bits; no_native helper$bits; helper_native helper$bits $bits
    run vsync $bits yes "$PLAIN" "$LIB" present
    if flaky32 vsync$bits; then
        echo "SKIP: vsync$bits: ended without an abort (exit $code), as 32-bit WineD3D does by itself now and then"
    else
        finished vsync$bits && grep -q '^Present hr=0x00000000' "$work/vsync$bits.out" && pass "vsync$bits: 30 frames presented, exit 0" \
            || fail "vsync$bits: exit $code or Present failed"
        grep -q "the game presents without VSync; turning it on" "$log" 2>/dev/null && grep -q "finished: frames waited for the display" "$log" \
            && pass "vsync$bits: frames waited for the display (helper's log)" || fail "vsync$bits: VSync didn't engage"
    fi
    no_native vsync$bits
    run unset $bits yes "$PLAIN" "" ""
    same_as unset$bits plain$bits; no_native unset$bits
    helper_native unset$bits $bits WINEDATADIR
done
[[ $failures -eq 0 ]] && echo "ALL PASSED" || { echo "$failures FAILED"; exit 1; }
