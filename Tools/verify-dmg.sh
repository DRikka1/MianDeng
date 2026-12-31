#!/bin/bash
# Check the actual image, including Finder metadata introduced by the packager.
set -euo pipefail
cd "$(dirname "$0")/.."
image="${1:-dist/MianDeng-1.0.0-beta.3-arm64.dmg}"
hdiutil verify "$image"
mkdir -p .build
volume="$(mktemp -d "$PWD/.build/verify-image.XXXXXXXX")"
hdiutil attach -readonly -noautoopen -nobrowse -mountpoint "$volume" "$image" >/dev/null
detach_image() {
    hdiutil detach "$volume" >/dev/null
    if [ -d "$volume" ]; then rmdir "$volume"; fi
}
trap detach_image EXIT
test "$(readlink "$volume/Applications")" = /Applications
app="$volume/眠灯.app"
codesign --verify --strict --deep "$app"
for tool in MianDeng MianDengHelper; do
    test -x "$app/Contents/MacOS/$tool"
    cmp "$app/Contents/MacOS/$tool" "dist/眠灯.app/Contents/MacOS/$tool"
done
for language in en zh-Hans; do
    for strings in Localizable InfoPlist; do
        path="$language.lproj/$strings.strings"
        cmp "Resources/$path" "$app/Contents/Resources/$path"
    done
done
echo "Verified app, helper, English and Chinese resources, and Applications link in disk image."
