#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $# -lt 1 ]]; then echo "Usage: Tests/ui/dev-copy.sh <folder> [NAME=value…] [-- app arguments…]"; exit 1; fi
dir="$1"; shift
[[ "$dir" = /* ]] || dir="$PWD/$dir"
case "$dir" in
  "$HOME/Library/Application Support/Ferry"*|/Applications*) echo "Not there: that's the real Ferry's."; exit 1 ;;
esac

[[ "${FERRY_DEV_NO_BUILD:-}" == "1" ]] || ./build.sh --no-install
app="$dir/Ferry Dev.app"
rm -rf "$app"
mkdir -p "$dir/data" "$dir/home"
cp -R build/Ferry.app "$app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.ferry.Ferry.dev" "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app" 2>/dev/null

envs=(--env "FERRY_DATA_DIR=$dir/data" --env "CFFIXED_USER_HOME=$dir/home")
while [[ $# -gt 0 && "$1" != "--" ]]; do envs+=(--env "$1"); shift; done
[[ "${1:-}" == "--" ]] && shift
open -n "${envs[@]}" "$app" --args "$@"
echo "Opened $app"
