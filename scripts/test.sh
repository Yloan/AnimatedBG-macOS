#!/bin/bash
# Runs the tests. With only the Command Line Tools installed (no Xcode), SwiftPM does not
# find Swift Testing by itself, so its paths are passed explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
FLAGS=()
if [[ "$DEV" == *CommandLineTools* ]]; then
  FW="$DEV/Library/Developer/Frameworks"
  LIB="$DEV/Library/Developer/usr/lib"
  FLAGS=(-Xswiftc -F -Xswiftc "$FW" -Xlinker -F -Xlinker "$FW"
         -Xlinker -rpath -Xlinker "$FW" -Xlinker -rpath -Xlinker "$LIB"
         -Xswiftc -plugin-path -Xswiftc "$DEV/usr/lib/swift/host/plugins/testing")
fi
exec swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
