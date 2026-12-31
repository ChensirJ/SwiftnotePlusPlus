#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
# Foundation only. Use the production implementation and the previous reference.
sed -n '/^struct TextCounts {/,/^}/p' Statistics.swift > "$stage/Counts.swift"
sed -i '' '1i\
import Foundation
' "$stage/Counts.swift"
cat > "$stage/main.swift" <<'SWIFT'
import Foundation
func verify(_ ok:Bool,file:StaticString = #fileID,line:UInt = #line) {
    precondition(ok,"counts differ",file:file,line:line)
}
testFastCounts()
SWIFT
swiftc -O -whole-module-optimization -module-cache-path "${TMPDIR:-/tmp}/sn-modules" "$stage/main.swift" "$stage/Counts.swift" Tests/ReferenceCounts.swift -o "$stage/measure"
"$stage/measure"
