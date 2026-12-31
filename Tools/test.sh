#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/qa .build/module-cache
cp -R Resources/*.lproj .build/qa/
(
  cd Vendor/magsafe-cli
  while read -r hash path; do
    test "$(git hash-object "$path")" = "$hash" || { echo "Unexpected vendor change: $path" >&2; exit 1; }
  done < shipped.txt
  echo "PASS adapted vendor source and license hashes"
)
swiftc -swift-version 5 -module-cache-path .build/module-cache Shared/Rules.swift Tests/RulesTests.swift -o .build/qa/rules
.build/qa/rules
swiftc -swift-version 5 -module-cache-path .build/module-cache App/FocusRelay.swift Tests/RelayTests.swift -o .build/qa/relay
.build/qa/relay
clang -std=c11 -Wall -Wextra -Werror -DMD_MOCK -IVendor/magsafe-cli/src -IHelper Helper/Device.c Tests/ChannelTests.c -framework IOKit -framework CoreFoundation -o .build/qa/channels
.build/qa/channels
clang -std=c11 -Wall -Wextra -Werror -IHelper -IVendor/magsafe-cli/src Tests/PortTests.c -framework CoreFoundation -framework IOKit -o .build/qa/ports
.build/qa/ports
swiftc -swift-version 5 -module-cache-path .build/module-cache Shared/Rules.swift App/Language.swift App/Diagnostics.swift Tests/DiagnosticTests.swift -o .build/qa/diagnostics
.build/qa/diagnostics
swiftc -swift-version 5 -module-cache-path .build/module-cache Shared/*.swift App/Language.swift App/Diagnostics.swift Tests/LanguageTests.swift -framework Security -o .build/qa/languages
.build/qa/languages
