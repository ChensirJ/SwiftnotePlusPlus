#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin="../Swiftnote++.app/Contents/MacOS/Swiftnote++"
codesign --verify ../Swiftnote++.app
shasum -a 256 *.swift Tests/*.swift Examples/*.snmacro Info.plist Artwork/AppIcon.icns "$bin"
if strings "$bin" | grep -E 'testMCP|^--test$|^--large-test$|^--launch-test$'; then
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
"$testbin" --launch-test
printf 'one\r\ntwo 中国\r\nthree\nfunc VerifySymbol() {}\n' > "$stage/shared.txt"
cp "$stage/shared.txt" "$stage/expected"
for mode in --mcp --mcp-editor; do
    "$bin" "$mode" "$stage/shared.txt" <<'JSON' > "$stage/out"
{"jsonrpc":"2.0","method":"initialize","id":1,"params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"smoke","version":"1"},"capabilities":{}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","method":"tools/list","id":2}
{"jsonrpc":"2.0","method":"tools/call","id":3,"params":{"name":"read_lines","arguments":{"query":"中国"}}}
{"jsonrpc":"2.0","method":"tools/call","id":4,"params":{"name":"read_lines","arguments":{"path":"another.txt"}}}
{"jsonrpc":"2.0","method":"tools/call","id":5,"params":{"name":"document_symbols","arguments":{"query":"verifysymbol"}}}
{"jsonrpc":"2.0","method":"tools/call","id":6,"params":{"name":"read_range","arguments":{"offset":9,"length":2}}}
JSON
    cat "$stage/out"
    test "$(wc -l < "$stage/out")" -eq 6
    sed -n '5p' "$stage/out" | grep -q 'VerifySymbol'
    sed -n '6p' "$stage/out" | grep -q '中国' 
    grep -q '2: two 中国' "$stage/out"
    grep -q -- '-32602' "$stage/out"
    if [[ "$mode" == "--mcp" ]]; then
        if grep -q replace_selection "$stage/out"; then exit 1; fi
    else
        grep -q replace_selection "$stage/out"
    fi
    cmp "$stage/shared.txt" "$stage/expected"
    echo "PASS $mode stdio, symbols + exact range + lines, scope, source unchanged"
done
