#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/{obj,metadata,qa,module-cache} dist
IDENTITY="${MD_SIGN_IDENTITY:--}"
if [ "$IDENTITY" != "-" ] && ! xcrun --find appintentsmetadataprocessor >/dev/null 2>&1; then
  if [ -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  elif [ -x /Applications/Xcode-beta.app/Contents/Developer/usr/bin/xcodebuild ]; then
    export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer
  else
    echo "Full Xcode is required. Set DEVELOPER_DIR to its Contents/Developer directory." >&2
    exit 1
  fi
fi
SDK="$(xcrun --sdk macosx --show-sdk-path)"
OBJ="$PWD/.build/obj"
META="$PWD/.build/metadata"
STAGE="$(mktemp -d "$PWD/.build/stage.XXXXXXXX")"
APP="$STAGE/眠灯.app"
MAC="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
mkdir -p "$MAC" "$RES"
if [ ! -f "$OBJ/MianDeng.icns" ] || [ Tools/Art.swift -nt "$OBJ/MianDeng.icns" ]; then
  swiftc -swift-version 5 -module-cache-path .build/module-cache Tools/Art.swift -o "$OBJ/art"
  "$OBJ/art" "$OBJ"
  iconutil -c icns "$OBJ/MianDeng.iconset" -o "$OBJ/MianDeng.icns"
fi
cp "$OBJ"/Sky*.png "$OBJ/MianDeng.icns" "$RES"
cat LICENSE > "$RES/LICENSE.txt"
printf '\n\nmagsafe-cli v0.12.0\nhttps://github.com/mpopv/magsafe-cli\n\n' >> "$RES/LICENSE.txt"
cat Vendor/magsafe-cli/LICENSE >> "$RES/LICENSE.txt"
cp Resources/Info.plist "$APP/Contents/Info.plist"
FLAGS=(-file-prefix-map "$PWD=.")
TIMESTAMP="--timestamp=none"
if [ "$IDENTITY" = "-" ]; then
  echo "Public test build: ad-hoc signing and local Shortcuts links."
  FLAGS+=(-DMD_SHORTCUT_FOCUS)
  plutil -insert CFBundleURLTypes -json '[{"CFBundleURLName":"org.miandeng.MianDeng.sleep","CFBundleTypeRole":"Viewer","CFBundleURLSchemes":["miandeng"]}]' "$APP/Contents/Info.plist"
else
  XCODE="$(xcodebuild -version | awk '/Build version/ {print $3}')"
  TOOLCHAIN="$(dirname "$(dirname "$(dirname "$(xcrun -f appintentsmetadataprocessor)")")")"
  FLAGS+=(-Xfrontend -const-gather-protocols-file -Xfrontend "$META/protocols.json" -emit-const-values-path "$META/MianDeng.swiftconstvalues")
  if [[ "$IDENTITY" = "Developer ID Application"* ]]; then TIMESTAMP="--timestamp"; fi
fi
plutil -lint "$APP/Contents/Info.plist"
if [ ! -f "$OBJ/MianDengHelper" ] || [ -n "$(find Shared Helper Vendor/magsafe-cli/src Tools/BuildHelper.sh -type f -newer "$OBJ/MianDengHelper" -print -quit)" ]; then
  bash Tools/BuildHelper.sh
fi
cp "$OBJ/MianDengHelper" "$MAC/"
codesign -fs "$IDENTITY" --options runtime --identifier org.miandeng.MianDeng.LightService "$TIMESTAMP" "$MAC/MianDengHelper"
printf "%s\n" "$PWD"/Shared/*.swift "$PWD"/App/*.swift > "$META/sources"
echo "$META/MianDeng.swiftconstvalues" > "$META/values"
echo '["AppIntent","AppEntity","AppEnum","SetFocusFilterIntent","AppIntentsPackage","AppShortcutsProvider"]' > "$META/protocols.json"
swiftc -target arm64-apple-macos14.0 -sdk "$SDK" -parse-as-library -swift-version 5 -O -whole-module-optimization \
  -module-cache-path .build/module-cache -module-name MianDeng "${FLAGS[@]}" Shared/*.swift App/*.swift \
  -framework AppIntents -framework AppKit -framework SwiftUI -framework ServiceManagement -framework Security -o "$MAC/MianDeng"
if [ "$IDENTITY" != "-" ]; then
  "$TOOLCHAIN/usr/bin/appintentsmetadataprocessor" --output "$RES" --toolchain-dir "$TOOLCHAIN" --module-name MianDeng \
  --sdk-root "$SDK" --xcode-version "$XCODE" --platform-family macOS --deployment-target 14.0 --target-triple arm64-apple-macos14.0 \
  --source-file-list "$META/sources" --swift-const-vals-list "$META/values" --force
  grep -q 'com.apple.link.systemProtocol.FocusConfiguration' "$RES/Metadata.appintents/extract.actionsdata"
fi
codesign -fs "$IDENTITY" "$TIMESTAMP" --options runtime "$APP"
codesign --verify --strict --deep --verbose=2 "$APP"
swiftc -swift-version 5 -module-cache-path .build/module-cache Shared/*.swift Tests/SignatureCheck.swift -o .build/qa/signature
.build/qa/signature "$APP"
if [ -e "dist/眠灯.app" ]; then
  test ! -L "dist/眠灯.app"
  test "$(plutil -extract CFBundleIdentifier raw 'dist/眠灯.app/Contents/Info.plist')" = "org.miandeng.MianDeng"
  mv "dist/眠灯.app" "$STAGE/previous.bundle"
fi
mv "$APP" "dist/眠灯.app"
echo "Ready: $PWD/dist/眠灯.app"
