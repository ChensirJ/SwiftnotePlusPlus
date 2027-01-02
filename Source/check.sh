#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin="../Swiftnote++.app/Contents/MacOS/Swiftnote++"
app="../Swiftnote++.app"
codesign --verify "$app"
cmp Info.plist "$app/Contents/Info.plist"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Info.plist)" == local.swiftnote.plus ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDocumentTypes:0:LSHandlerRank' Info.plist)" == Alternate ]]
echo 'PASS ISOLATION stable identifier and alternate document handler rank'
shasum -a 256 *.swift Tests/*.swift Examples/*.snmacro Info.plist Artwork/AppIcon.icns "$bin"
if strings "$bin" | grep -E 'testMCP|^--integration$|^--transport-test$|^--test$|^--large-test$|^--launch-test$'; then
    echo 'Test entry point in production binary' >&2
    exit 1
fi
echo 'PASS release binary excludes self-test entry points'
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
d="$stage/SwiftnoteTests.app/Contents"
mkdir -p "$d/MacOS"
cp Info.plist "$d/"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.swiftnote.tests' "$d/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleExecutable SwiftnoteTests' "$d/Info.plist"
testbin="$d/MacOS/SwiftnoteTests"
swiftc -D SELF_TEST -O -whole-module-optimization -target "$(uname -m)-apple-macosx13.0" -module-cache-path "${TMPDIR:-/tmp}/sn-modules" *.swift Tests/*.swift -o "$testbin"
codesign --force -s - "$stage/SwiftnoteTests.app"
if [[ "${SWIFTNOTE_GB_TEST:-0}" == "1" ]]; then
    /usr/bin/time -l "$testbin" --large-test
    exit 0
fi
"$testbin" --test
cat > "$stage/requests" <<'JSON'
{"jsonrpc":"2.0","method":"initialize","id":1,"params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"smoke","version":"1"},"capabilities":{}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","method":"tools/list","id":2}
{"jsonrpc":"2.0","method":"tools/call","id":3,"params":{"name":"read_lines","arguments":{"query":"中国"}}}
{"jsonrpc":"2.0","method":"tools/call","id":4,"params":{"name":"read_lines","arguments":{"path":"another.txt"}}}
{"jsonrpc":"2.0","method":"tools/call","id":5,"params":{"name":"document_symbols","arguments":{"query":"verifysymbol"}}}
{"jsonrpc":"2.0","method":"tools/call","id":6,"params":{"name":"read_range","arguments":{"offset":9,"length":2}}}
{"jsonrpc":"2.0","method":"tools/call","id":7,"params":{"name":"search_text","arguments":{"query":"中国","limit":1}}}
{"jsonrpc":"2.0","method":"tools/call","id":8,"params":{"name":"read_context","arguments":{"offset":9,"before":0,"after":1}}}
{"jsonrpc":"2.0","method":"tools/call","id":9,"params":{"name":"document_info","arguments":{}}}
{"jsonrpc":"2.0","method":"tools/call","id":10,"params":{"name":"resolve_position","arguments":{"line":2,"column":5}}}
{"jsonrpc":"2.0","method":"tools/call","id":11,"params":{"name":"document_statistics","arguments":{}}}
JSON
"$testbin" --integration "$bin" "$stage/requests"

open -n -W --stdout "$stage/launch.log" --stderr "$stage/launch.err" --env "SN_PALETTE=$stage/palette.png" "$stage/SwiftnoteTests.app" --args --launch-test
cat "$stage/launch.err" "$stage/launch.log"
grep -q '^PASS PALETTE ' "$stage/launch.log"
test -s "$stage/palette.png"
if [[ -n "${SN_PALETTE:-}" ]]; then cp "$stage/palette.png" "$SN_PALETTE"; fi
