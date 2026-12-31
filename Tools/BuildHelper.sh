#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCES=Vendor/magsafe-cli/src
mkdir -p .build/obj .build/module-cache
for file in "$SOURCES/hpm.c" "$SOURCES/firmware.c" Helper/MagSafePort.c Helper/Device.c; do
  clang -target arm64-apple-macos14.0 -std=c11 -Wall -Wextra -Werror -O2 -I"$SOURCES" -IHelper -c "$file" -o ".build/obj/$(basename "$file" .c).o"
done
swiftc -target arm64-apple-macos14.0 -swift-version 5 -O -whole-module-optimization -module-cache-path .build/module-cache \
  -file-prefix-map "$PWD=." -import-objc-header Helper/Device.h -module-name MianDengHelper Shared/*.swift Helper/*.swift \
  .build/obj/MagSafePort.o .build/obj/Device.o .build/obj/firmware.o .build/obj/hpm.o -framework CoreFoundation -framework IOKit -framework Security \
  -o .build/obj/MianDengHelper
codesign -fs - --identifier org.miandeng.MianDeng.LightService --timestamp=none .build/obj/MianDengHelper
codesign --verify --strict .build/obj/MianDengHelper
