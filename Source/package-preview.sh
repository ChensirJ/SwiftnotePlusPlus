#!/bin/bash
# Release packaging only. Never publishes, installs, or launches a process.
set -euo pipefail
cd "$(dirname "$0")/.."
app="Swiftnote++ Preview.app"
plist="$app/Contents/Info.plist"
cmp Source/Info.plist "$plist"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")
[[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ && "$build" =~ ^[0-9]+$ ]]
tag="$version-dev.$build"
for doc in README.md README.zh-CN.md Source/MCP.swift; do grep -Fq "$tag" "$doc"; done
arch=$(lipo -archs "$app/Contents/MacOS/Swiftnote++")
[[ "$arch" == arm64 ]]
codesign --verify "$app"
grep -q '^PASS ISOLATION ' verification.txt
grep -q '^PASS SETTINGS ' verification.txt
grep -q "^PASS PALETTE " verification.txt
grep -q "^PASS CENTERED " verification.txt
grep -q "^PASS CODEC " verification.txt
grep -q "^PASS STATS " verification.txt
grep -q "^PASS PATHS " verification.txt
grep -q "^PASS REOPEN " verification.txt
grep -q "^PASS SAVE ALL " verification.txt
grep -q "^PASS JOIN " verification.txt
grep -q "^PASS RESULTS " verification.txt
grep -q "^PASS FILTERS " verification.txt
grep -q "^PASS WORD SEARCH " verification.txt
grep -q "^PASS SIDEBAR " verification.txt
grep -q "^PASS MARKED EDIT " verification.txt
grep -q "^PASS FAST COUNTS " verification.txt
grep -q "^PASS NAMED " verification.txt
grep -q "^PASS RANGE SORT " verification.txt
grep -q '^PASS --mcp-editor replies=10 EOF exit=0 disk unchanged' verification.txt
if grep -Eq '^FAIL|preserving editor state' verification.txt; then exit 1; fi
(cd Source; grep -E '^[a-f0-9]{64}  ' ../verification.txt | shasum -a 256 -c - | tail -2)
out=Packages
mkdir -p "$out"
stage=$(mktemp -d "${TMPDIR:-/tmp}/snpack.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
prefix="SwiftnotePlusPlus-$tag"
bin="$prefix-macOS-$arch.zip"
src="$prefix-source.zip"
dir="$stage/$prefix"
mkdir "$dir"
cp -R Source "$dir/"
cp LICENSE *.md *.png *.pdf Scores.txt "$dir/"
for log in verification.txt gigabyte-test.txt paint.txt; do
    grep -E "^(Before|After|PAINT |PASS |[0-9a-f]{64}  |[0-9]+ bytes;|index )" "$log" | sed -E 's@/var/folders/[^ ]+@<temporary-path>@g;s@/Users/[^ ]+@<local-path>@g' > "$dir/$log"
done
find "$dir" -name .DS_Store -delete
if find "$dir" -type l | grep -q .; then exit 1; fi
python3 - "$dir" <<'PY'
import sys,re,pathlib
root=pathlib.Path(sys.argv[1])
for f in root.glob('README*.md'):
    for url in re.findall(r'\]\(([^)]+)\)|src="([^"]+)"',f.read_text()):
        ref=''.join(url).split('#')[0]
        if not ref or '://' in ref: continue
        if not (root/ref).exists(): sys.exit('Missing documentation asset: '+ref)
print('PASS bilingual README local assets')
PY
ditto -c -k --norsrc --keepParent "$app" "$stage/$bin"
ditto -c -k --norsrc --keepParent "$dir" "$stage/$src"
for archive in "$bin" "$src"; do
    unzip -tq "$stage/$archive"
    ditto -x -k "$stage/$archive" "$stage/check"
done
codesign --verify --strict "$stage/check/$app"
diff -qr "$app" "$stage/check/$app"
diff -qr "$dir" "$stage/check/$prefix"
(cd "$stage"; shasum -a 256 "$bin" "$src" > SHA256SUMS.txt; shasum -a 256 -c SHA256SUMS.txt)
mv "$stage/$bin" "$stage/$src" "$stage/SHA256SUMS.txt" "$out/"
