#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/AppIcon.iconset"
swift -module-cache-path "${TMPDIR:-/tmp}/sn-modules" Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o AppIcon.icns
cp "$stage/AppIcon.iconset/icon_512x512@2x.png" ../../AppIcon.png
cp "$stage/AppIcon.iconset/icon_256x256.png" ../../IconPreview.png
