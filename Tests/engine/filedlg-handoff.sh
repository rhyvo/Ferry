#!/bin/bash
set -euo pipefail
T=${FERRY_WINE_REPO:-$HOME/Downloads/ferry-wine}/tests
[[ -f "$T/lib.sh" ]] || { echo "No ferry-wine clone at ${FERRY_WINE_REPO:-$HOME/Downloads/ferry-wine} (set FERRY_WINE_REPO)" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")/../.." && pwd)
[[ $# -ge 3 ]] || { sed -n 2,19p "$0" >&2; exit 2; }
set -- "$1" "$2" "$3" "${4:-$HERE/Resources/ferry-filedlg-x64.dll}" "${5:-$HERE/Resources/ferry-filedlg-x86.dll}"
for f in "$2" "$3" "$4" "$5"; do [[ -f "$f" ]] || { echo "No $f" >&2; exit 2; }; done
export FERRY_WINE_TMP=$HOME/Library/Caches/ferry-wine-tests
mkdir -p "$FERRY_WINE_TMP"
. "$T/lib.sh"
use_engine "$1"
tools=$(mktemp -d "$TEST_TMP/handoff-tools.XXXXXX"); _cleanup_dirs+=("$tools")
swiftc -O -o "$tools/menubar" "$T/menubar.swift"; swiftc -O -o "$tools/panels" "$T/panels.swift"
mb() { "$tools/menubar" "$@"; }; pn() { "$tools/panels" "$@"; }
mb trusted || { echo "This shell has no Accessibility permission" >&2; exit 2; }
mb unlocked || { echo "The screen is locked: unlock it and run again" >&2; exit 2; }
failures=0
pass() { echo "PASS: $1"; }; fail() { echo "FAIL: $1"; failures=$((failures + 1)); }
wait_until() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do (( SECONDS < end )) || return 1; sleep 0.5; done; }
files=$tools/files; mkdir -p "$files"; echo a >"$files/a.txt"
W="Z:${files//\//\\}"
new_prefix prefix
WINE_TIMEOUT=300 run_wine "$prefix" wineboot -u >/dev/null 2>&1 && wait_wineserver "$prefix"
cp "$2" "$prefix/drive_c/filedlgtest64.exe"; cp "$3" "$prefix/drive_c/filedlgtest32.exe"
cp "$4" "$prefix/drive_c/windows/system32/ferry-filedlg.dll"; cp "$5" "$prefix/drive_c/windows/syswow64/ferry-filedlg.dll"
{
    echo REGEDIT4
    for view in "" "Wow6432Node\\"; do for id in "{DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7}" "{C0B4E2F3-BA21-4773-8DBA-335EC946EB8B}"; do
        printf '\n[HKEY_LOCAL_MACHINE\\Software\\Classes\\%sCLSID\\%s\\InprocServer32]\n@="C:\\\\windows\\\\system32\\\\ferry-filedlg.dll"\n"ThreadingModel"="Apartment"\n' "$view" "$id"
    done; done
} > "$prefix/drive_c/ferry-filedlg.reg"
WINE_TIMEOUT=120 run_wine "$prefix" regedit /S 'C:\ferry-filedlg.reg' >/dev/null 2>&1; wait_wineserver "$prefix"
log="$prefix/drive_c/filedlg.log"; hlog="$prefix/drive_c/helper.log"; wine_log="$prefix.wine.log"; _cleanup_dirs+=("$wine_log")
pid=
find_window() { pid=$(mb find "Ferry file dialog test" $(pids_of_prefix "$prefix")); }
start() {   # start <exe> <mode> [on]
    rm -f "$log" "$hlog"; : >"$wine_log"
    ( if [[ "${3:-}" == on ]]; then export FERRY_MAC_PANELS=on; else unset FERRY_MAC_PANELS; fi
      export FERRY_FILEDLG_LOG='C:\helper.log'
      WINE_TIMEOUT=300 run_wine "$prefix" "C:\\$1" "$2" 'C:\filedlg.log' "$W" ) >>"$wine_log" 2>&1 &
    wait_until 120 find_window || { fail "$1 $2: no window"; return 1; }; find_window
}
logged_re() { [[ -f "$log" ]] && tr -d '\r' <"$log" | grep -qE -- "$1"; }
value_of() { tr -d '\r' <"$log" | sed -n "s/^$1=//p" | head -n 1; }
expect() { local got; got=$(value_of "$1"); [[ "$got" == "$2" ]] && pass "$what: $1=$2" || fail "$what: $1 is \"$got\", not \"$2\""; }
done_() { wait_until "${1:-30}" logged_re '^DONE$' || { fail "$what: didn't end"; stop_prefix_processes "$prefix" >/dev/null; }; }
has_panel() { pn find "$pid" >/dev/null; }
helper() { [[ -f "$hlog" ]] && grep -qF -- "$1" "$hlog"; }
check_helper() { helper "$1" && pass "$what: helper: $1" || fail "$what: helper log has no \"$1\" ($(tr '\n' '/' <"$hlog" 2>/dev/null))"; }
wine_has() { grep -qF -- "$1" "$wine_log"; }
no_hook_line() { wine_has "uses a hook" && fail "$what: the helper's hook was logged" || pass "$what: no hook line"; }
for bits in 64 32; do
    exe=filedlgtest$bits.exe
    what="$exe item-open (helper, Mac panel)"
    if start "$exe" item-open on && wait_until 20 has_panel; then
        pass "$what: a Mac panel"
        pn checkbox "$pid" "Read only" on || true
        pn goto "$pid" "$files/a.txt"; pn press "$pid" OK || true
        done_; expect hr 0x00000000; expect path "$W\\a.txt"; expect check 1; check_helper "Show: the Mac panel (0x0)"
    else fail "$what: no Mac panel"; done_ 40; fi

    what="$exe item-createprompt (helper, static fallback)"
    if start "$exe" item-createprompt on; then
        wait_until 20 logged_re '^WINDOWS_DIALOG' && pass "$what: a Windows dialog" || fail "$what: no Windows dialog"
        has_panel && fail "$what: a Mac panel too" || true
        done_; check_helper "Explorer-style"; wine_has "macpanel: fallback: the program lets the user type a new name (FOS_CREATEPROMPT)" && pass "$what: real reason logged" || fail "$what: no reason"; no_hook_line
    fi

    what="$exe item-second (helper, late fallback: another Mac panel open)"
    if start "$exe" item-second on && wait_until 20 has_panel; then
        wait_until 20 logged_re '^WINDOWS_DIALOG' && pass "$what: the second is a Windows dialog" || fail "$what: no Windows dialog for the second"
        wait_until 15 logged_re '^hr=' || true
        check_helper "Explorer-style"; wine_has "macpanel: fallback: another Mac panel is open" && pass "$what: real reason logged" || fail "$what: no reason"; no_hook_line
        pn press "$pid" Cancel || true; done_
    else fail "$what: no first Mac panel"; done_ 40; fi

    what="$exe customize-edit (helper: Wine's item dialog, its Mac panel falls back)"
    if start "$exe" customize-edit on; then
        wait_until 20 logged_re '^WINDOWS_DIALOG' && pass "$what: a Windows dialog" || fail "$what: no Windows dialog"
        done_; check_helper "Show: Wine's item dialog"; wine_has "unsupported customize control (edit box)" && pass "$what: reason logged" || fail "$what: no reason"
    fi

    what="$exe item-open, FERRY_MAC_PANELS unset (helper as in 1.5)"
    if start "$exe" item-open; then
        wait_until 20 logged_re '^WINDOWS_DIALOG' && pass "$what: a Windows dialog" || fail "$what: no Windows dialog"
        done_; check_helper "Show: Explorer-style"; wine_has "macpanel:" && fail "$what: something logged" || pass "$what: nothing logged"
    fi
done
stop_prefix_processes "$prefix"
[[ $failures -eq 0 ]] && echo "ALL PASSED" || { echo "$failures FAILED"; exit 1; }
