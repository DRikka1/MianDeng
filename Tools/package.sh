#!/bin/bash
# Package a public preview. Never pick up a private Apple Development identity.
set -euo pipefail
cd "$(dirname "$0")/.."
PYTHON="${MD_PYTHON:-python3}"
"$PYTHON" -c 'import dmgbuild, mac_alias, ds_store' || {
  echo "Install Tools/requirements-dmg.txt in a local virtual environment first." >&2
  exit 1
}
export MD_SIGN_IDENTITY=-
bash build.sh
app="dist/眠灯.app"
for target in "$app" "$app/Contents/MacOS/MianDengHelper"; do
  codesign --verify --strict "$target"
  codesign -dvvv "$target" 2>&1 | grep '^Signature=adhoc$'
done
if LC_ALL=C grep -aRFl -e '/Users/' -e 'BEGIN PRIVATE KEY' -e 'Apple Development:' "$app"; then
  echo "User-specific data in the build. Stopping." >&2
  exit 1
fi
test "$(plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes.0 raw "$app/Contents/Info.plist")" = miandeng
name="MianDeng-1.0.0-beta.3-arm64.dmg"
temp="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
"$PYTHON" -m dmgbuild -s Tools/DiskImage.py "MianDeng" "$temp/$name"
bash Tools/verify-dmg.sh "$temp/$name"
mv "$temp/$name" "dist/$name"
(
  cd dist
  shasum -a 256 "$name" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt
)
