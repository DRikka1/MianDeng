# Build MianDeng

MianDeng targets Apple silicon and macOS 14 or later. For a ready-to-use build, [download the public beta](https://github.com/DRikka1/MianDeng/releases/download/v1.0.0-beta.3/MianDeng-1.0.0-beta.3-arm64.dmg). Both builds include English and Simplified Chinese.

## Public build with Shortcuts

Use recent Xcode Command Line Tools or full Xcode with Swift 5 language mode. From the repository root, run

```sh
bash Tools/test.sh
bash Tools/integration.sh
bash build.sh
```

The tests use simulated cables and an anonymous local XPC listener. They do not install a service. With `MD_SIGN_IDENTITY` unset, the build uses an ad hoc signature and includes the two local Shortcuts links. The resulting app is the `.app` bundle in `dist/`. Move it to Applications before launching it. Installing the helper or updating it for a new signature requires administrator approval.

For a visual review, run `bash Tools/preview.sh` in a Mac desktop session. It tests menu selection, window resizing, rapid reversals, closing and reopening. Light and dark screenshots go in `.build/previews/`. The public screenshots in [the README](../README.md) come from the English preview. The production app excludes the preview entry points. [Art.swift](../Tools/Art.swift) and [Emblem.swift](../App/Emblem.swift) generate the icon and installation artwork.

## Local build with a native Focus filter

Use full Xcode and a valid signing identity with a team identifier. Make sure `xcrun --find appintentsmetadataprocessor` succeeds. If needed, set `DEVELOPER_DIR` to the Xcode installation’s `Contents/Developer` directory. Select the intended identity if you have more than one.

```sh
MD_SIGN_IDENTITY="Apple Development" bash build.sh
```

This builds an [Apple Focus filter](https://developer.apple.com/documentation/appintents/defining-your-app-s-focus-filter). In **System Settings → Focus → Sleep → Add Filter**, select **MianDeng**, enable **Turn Off Indicator** and click **Add**. The filter follows the Focus to which you add it. Disable any old MianDeng Shortcuts automations when you switch to this build.

Use Apple Development for local testing. For direct distribution with a verified developer identity, see [Apple’s Developer ID and notarization guidance](https://developer.apple.com/macos/distribution/).

## Maintain the translations

- Keep matching `Localizable.strings` and `InfoPlist.strings` files in [en.lproj](../Resources/en.lproj) and [zh-Hans.lproj](../Resources/zh-Hans.lproj). Preserve the original native Focus keys and the parameter identifier so existing filters continue to work.
- [AppStrings](../App/Language.swift) resolves the app’s choice independently of the lighting rules. The app preference affects the control panel, menus, app-provided prompts and diagnostics. Finder and System Settings use the system’s localization.
- The helper sends stable diagnostic codes. Translate their descriptions in both resource tables. Run [the language tests](../Tests/LanguageTests.swift) with `bash Tools/test.sh` and review both languages in the previews.

## Package a public disk image

The Finder layout requires Python 3 and the following build-time dependencies. The installed app runs without Python.

```sh
python3 -m venv .build/dmg-venv
.build/dmg-venv/bin/python -m pip install -r Tools/requirements-dmg.txt
MD_PYTHON="$PWD/.build/dmg-venv/bin/python" bash Tools/package.sh
```

The script forces ad hoc signing for the public beta, rebuilds the app and checks both signatures. It creates a compressed image, mounts it read-only and verifies the Applications link, executables and localization files. Look for the DMG and `SHA256SUMS.txt` in `dist/`. Rebuilding the image can change its timestamps and filesystem identifiers. Publish the checksum generated with that exact image.

Publish the source, public DMG and matching checksum. Keep developer-signed copies, certificates, signing keys, pairing links, personal logs and preferences private.

[Back to the README](../README.md) · [Verification checklist](Verification.md)
