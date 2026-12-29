#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/qa .build/module-cache
(
  cd Vendor/magsafe-cli
  tail -n +2 origin.txt | while read -r hash path; do
    test "$(git hash-object "$path")" = "$hash" || { echo "Modified upstream source: $path" >&2; exit 1; }
  done
  echo "PASS third-party source and license hashes"
)
swiftc -swift-version 5 -module-cache-path .build/module-cache Shared/Rules.swift Tests/RulesTests.swift -o .build/qa/rules
.build/qa/rules
swiftc -swift-version 5 -module-cache-path .build/module-cache App/FocusRelay.swift Tests/RelayTests.swift -o .build/qa/relay
.build/qa/relay
clang -std=c11 -Wall -Wextra -Werror -DMD_MOCK -IVendor/magsafe-cli/src -IHelper Helper/Device.c Tests/ChannelTests.c -framework IOKit -framework CoreFoundation -o .build/qa/channels
.build/qa/channels
