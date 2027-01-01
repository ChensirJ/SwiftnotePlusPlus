#!/bin/bash
set -eu
cd "$(dirname "$0")"
preview="../Swiftnote++ Preview.app"
if [[ -L "$preview" || -e "$preview" ]]; then
    [[ ! -L "$preview" && "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$preview/Contents/Info.plist")" == local.swiftnote.plus.preview ]] || { echo 'Refusing to overwrite another app' >&2; exit 1; }
fi
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
d="$stage/Swiftnote++ Preview.app/Contents"
mkdir -p "$d/MacOS"
mkdir -p "$d/Resources"
cp Artwork/AppIcon.icns "$d/Resources/"
cp Info.plist "$d/"
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macosx13.0" -module-cache-path "${TMPDIR:-/tmp}/sn-modules" *.swift -o "$d/MacOS/Swiftnote++"
codesign --force -s - "$stage/Swiftnote++ Preview.app"
ditto "$stage/Swiftnote++ Preview.app" "../Swiftnote++ Preview.app"
codesign --verify "../Swiftnote++ Preview.app"
