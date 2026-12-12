#!/bin/bash
set -uo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
screen=; [[ ${1:-} == --screen ]] && { screen=1; shift; }
[[ $# -ge 1 ]] || { sed -n '2,/^# Ends with/p' "$0" >&2; exit 2; }
BIN=$1/MacOS; [[ -x "$BIN/wine" ]] || BIN=$1/bin
DLL=${2:-$HERE/Resources/xgameruntime.dll}
for f in "$BIN/wine" "$BIN/wineserver" "$DLL"; do [[ -f "$f" ]] || { echo "No $f" >&2; exit 2; }; done
ZIG=${ZIG:-$HOME/.ferry-tools/zig-aarch64-macos-0.17.0/zig}
tmp=${TMPDIR:-/tmp}
work=$(mktemp -d "${tmp%/}/fullscreen-nudge.XXXXXX")
export WINEPREFIX=$work/prefix WINEDEBUG=-all WINEBOOT_HIDE_DIALOG=1 WINEDLLOVERRIDES="mscoree,mshtml="
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # limit <seconds> <command…>
stop_wine() {
    limit 10 "$BIN/wineserver" -k >/dev/null 2>&1; limit 10 "$BIN/wineserver" -w >/dev/null 2>&1
    lsof -n -u "$(id -u)" -Fpn 2>/dev/null | awk -v w="${work##*/}/" '/^p/ { p = substr($0, 2) } /^n/ && index($0, w) { print p }' | sort -u |
        while read -r pid; do [[ $pid == $$ ]] || kill -9 "$pid" 2>/dev/null; done
}
trap 'cd /; stop_wine; rm -rf "$work"' EXIT
failures=0

"$ZIG" c++ -target x86_64-windows-gnu -std=c++23 -O2 "$HERE/Helpers/gdk/source/tests/fullscreentest.cpp" \
    -o "$work/fullscreentest.exe" -luser32 -lgdi32 || exit 2
cp "$DLL" "$work/xgameruntime.dll"
echo "Wine: $("$BIN/wine" --version)"
limit 90 "$BIN/wine" wineboot -i >/dev/null 2>&1; limit 30 "$BIN/wineserver" -w
[[ -f $WINEPREFIX/system.reg ]] || { echo "wineboot made no prefix: run this again" >&2; exit 2; }
cd "$work" || exit 2

display() {   # display <dpi> <Retina mode y|n>: for the programs started next
    printf 'REGEDIT4\r\n\r\n[HKEY_CURRENT_USER\\Control Panel\\Desktop]\r\n"LogPixels"=dword:%08x\r\n\r\n[HKEY_CURRENT_USER\\Software\\Wine\\Mac Driver]\r\n"RetinaMode"="%s"\r\n\r\n[HKEY_CURRENT_USER\\Software\\Wine\\Drivers]\r\n"Graphics"="%s"\r\n' \
        "$1" "$2" "$([[ $screen ]] && echo mac || echo null)" > display.reg
    limit 60 "$BIN/wine" regedit /S display.reg >/dev/null 2>&1; limit 30 "$BIN/wineserver" -w
}
run() {       # run [case]: adds its failures
    limit 60 "$BIN/wine" fullscreentest.exe xgameruntime.dll "$@" >out.txt 2>/dev/null   # no pipe: a program that hangs holds it open
    local code=$?
    tr -d '\r' <out.txt
    [[ $code -lt 99 ]] || { echo "FAILED it didn't end, or crashed ($code)"; code=1; }
    failures=$((failures + code)); stop_wine
}
if [[ $screen ]]; then
    display 96 n; run pair; run busy-before
    display 192 y; run dpi-aware
else
    for dpi in 96 192; do echo "== $dpi dpi"; display $dpi n; run; done
fi
[[ $failures -eq 0 ]] && echo "ALL PASSED" || { echo "$failures FAILED"; exit 1; }
