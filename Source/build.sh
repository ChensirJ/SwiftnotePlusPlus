#!/bin/bash
set -eu
cd "$(dirname "$0")"
destination="../Swiftnote++.app"
if [[ -L "$destination" || -e "$destination" ]]; then
    [[ ! -L "$destination" && "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$destination/Contents/Info.plist")" == local.swiftnote.plus ]] || { echo 'Refusing to overwrite another app' >&2; exit 1; }
fi
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
d="$stage/Swiftnote++.app/Contents"
mkdir -p "$d/MacOS"
mkdir -p "$d/Resources"
cp Artwork/AppIcon.icns "$d/Resources/"
cp Info.plist "$d/"
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macosx13.0" -module-cache-path "${TMPDIR:-/tmp}/sn-modules" *.swift -o "$d/MacOS/Swiftnote++"
codesign --force -s - "$stage/Swiftnote++.app"
ditto "$stage/Swiftnote++.app" "../Swiftnote++.app"
codesign --verify "../Swiftnote++.app"
