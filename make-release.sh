#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)

OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT

pack() {
  FERRY_RELEASE=1 FERRY_ARCH="$1" ./build.sh --no-install
  local stage="build/dmg"
  rm -rf "$stage"
  mkdir -p "$stage"
  ditto build/Ferry.app "$stage/Ferry.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -volname "Ferry $VERSION" -srcfolder "$stage" -format UDZO -ov "$OUT/$2" >/dev/null
  rm -rf "$stage"
}

pack x86_64 "Ferry-$VERSION-Intel.dmg"
pack arm64 "Ferry-$VERSION.dmg"
mv "$OUT"/*.dmg build/
echo "Done: $(pwd)/build/Ferry-$VERSION.dmg (Apple silicon) and $(pwd)/build/Ferry-$VERSION-Intel.dmg (Intel, beta)"
