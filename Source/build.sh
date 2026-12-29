#!/bin/bash
set -eu
cd "$(dirname "$0")"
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
