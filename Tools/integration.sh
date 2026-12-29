#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/qa .build/module-cache
clang -std=c11 -Wall -Wextra -Werror -IHelper -c Tests/MockCable.c -o .build/qa/MockCable.o
swiftc -swift-version 5 -module-cache-path .build/module-cache -Xcc -IHelper -import-objc-header Tests/MockCable.h \
  Shared/*.swift Helper/Engine.swift Helper/Service.swift Tests/IntegrationTests.swift \
  .build/qa/MockCable.o -framework Security -framework IOKit -o .build/qa/integration
codesign -fs - --identifier org.miandeng.Tests --timestamp=none .build/qa/integration
.build/qa/integration
