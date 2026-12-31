#!/bin/bash
# Render the actual SwiftUI panel offline, in a separate test process. No
# launch daemon, sleep notifications, personal settings or cable are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/.build/previews"
mkdir -p "$out" .build/module-cache
swiftc -target arm64-apple-macos14.0 -parse-as-library -swift-version 5 -DMD_SHORTCUT_FOCUS -DMD_PREVIEW \
  -module-cache-path .build/module-cache -module-name MianDengPreview Shared/*.swift App/*.swift Tests/PanelTests.swift \
  -framework AppIntents -framework AppKit -framework SwiftUI -framework ServiceManagement -framework Security \
  -o "$out/Preview"
cd "$out"
render() {
    name="$1"; shift
    mkdir -p "$name"
    (cd "$name" && ../Preview --render-test "$@" && ../Preview --render-test --night "$@")
}
./Preview --test-transitions --compact
render default
render compact --compact --illuminated
render legacy --legacy --compact --amber
render welcome --first-run --compact
render error --port-error --compact
render absent --absent --compact
