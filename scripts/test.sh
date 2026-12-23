#!/bin/bash
# Runs the tests. Also works with only the Command Line Tools installed (no Xcode).
set -euo pipefail
cd "$(dirname "$0")/.."

developer="$(xcode-select -p)"
options=()
if [[ "$developer" == */CommandLineTools ]]; then
  frameworks="$developer/Library/Developer/Frameworks"
  # The tools ship Testing without its Foundation overlay module, so turn the overlay off.
  options=(-Xswiftc -F -Xswiftc "$frameworks" -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays
           -Xlinker -F -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$frameworks")
fi
swift test ${options[@]+"${options[@]}"} "$@"
