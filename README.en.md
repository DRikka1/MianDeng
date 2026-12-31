<img src="Docs/Icon.png" width="84" alt="">

# MianDeng · 眠灯

A macOS menu bar app that dims the MagSafe 3 connector LED when you close the lid, turn on Sleep Focus, or enter a scheduled time window. The cable keeps its brightness setting while powered. MianDeng does not prevent system sleep or request scheduled wakes.

**[Download 1.0 Beta 2 for Apple silicon](https://github.com/DRikka1/MianDeng/releases/download/v1.0.0-beta.2/MianDeng-1.0.0-beta.2-arm64.dmg)** · [Release notes and SHA-256](https://github.com/DRikka1/MianDeng/releases/tag/v1.0.0-beta.2) · [简体中文](README.md)

**Compatibility** — Apple silicon MacBook with MagSafe 3, macOS 14 or later, and **cable firmware 3.2.0**. Other firmware versions are left untouched. The current UI is in Simplified Chinese. Sleep Focus integration in this public build requires Shortcuts on macOS 26 or later.

Beta 2 recognizes the controller layout reported on the M1 Pro and adds a new menu bar icon, a compact control panel, and short transitions that respect Reduce Motion. Both port layouts have been tested with a mock registry and cable. Actual dimming on an M1 Pro running Sonoma is awaiting hardware confirmation.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Dark.png">
    <img src="Docs/Light.png" width="400" alt="MianDeng control panel with simulated Sleep Focus and weekly schedule">
  </picture>
</p>

## Install

**Upgrading from an earlier beta** — Quit the previous version, replace the app in Applications, launch it and click **授权并启用** to update its helper. Your rules are preserved.

1. Open the DMG, drag 眠灯 to Applications, eject the disk image, then launch the app from Applications. No Xcode or compilation is needed.
2. This public beta uses an ad hoc signature and has not been notarized by Apple. Verify the source and checksum before installing. If macOS cannot verify the developer, review [Apple’s guidance](https://support.apple.com/102445) before deciding whether to approve this particular app in Privacy & Security. Stop if macOS reports damage or malware.
3. Click **授权并启用** and approve the local helper using the macOS administrator prompt. The helper communicates with the cable. The main panel displays its firmware and LED status. Click the moon icon in the menu bar to reopen the panel.
4. Keep **自动** (Automatic) and **合盖熄灯** (Dim on lid close) enabled to turn the LED off before the Mac falls asleep. This also applies in daylight and when using an external display.

## Controls

- **定时熄灯** enables a weekly schedule. Overnight intervals belong to the weekday on which they start. The default 23:00–07:00 window is disabled initially. Setting identical times pauses the schedule.
- **保持熄灭** keeps the LED dark. **正常显示** restores normal brightness. Both suspend automatic rules until you select **自动** again.
- **跟随睡眠专注** follows Sleep Focus. Enable Share Across Devices on your Mac and iPhone. In MianDeng, choose **设置** next to this rule. Copy the start URL with **复制开启链接**. On the Mac, create a Shortcuts automation that opens this URL when Sleep Focus turns on. Repeat with **复制关闭链接** for when Sleep Focus turns off. Set each to run immediately. [Apple’s automation guide](https://support.apple.com/guide/shortcuts-mac/add-automations-apdfbdbd7123/mac) covers Mac triggers.
- Keep both links private. **重置链接** invalidates the pair. A missing stop signal expires after 18 hours. During overlapping schedules and Sleep Focus, the LED stays dark until both clear.

If the Mac is already asleep, it may receive a Focus change or handle a time boundary only when it next runs. Keep the lid-close option enabled if you normally close your laptop before turning on Sleep Focus on your phone. Removing power from the cable resets its brightness.

## Troubleshooting

If the LED is on but the app does not detect your cable, click Refresh, then ⓘ → **复制诊断信息** to copy a local diagnostic report. Include it in a [GitHub issue](https://github.com/DRikka1/MianDeng/issues) with your steps. The report contains the model identifier, OS and app versions, port class, cable firmware, state and diagnostic code. Please keep serial numbers, pairing links and full system logs private.

## Remove

Choose **正常显示**. Open ⓘ → **管理组件** → **移除组件** to remove the helper, then remove the related Shortcuts automations, quit the app, and move it to the Trash. If the app is unavailable, disconnect both ends of the cable to reset its brightness.

## Source

Run `bash Tools/test.sh`, `bash Tools/integration.sh`, and `bash build.sh` on an Apple silicon Mac with a current Swift toolchain. The app is built at `dist/眠灯.app`. A developer-signed build with full Xcode supports Apple's native Focus filter instead of Shortcuts. See [build instructions](Docs/Build.md) and the [MIT license](LICENSE).

The cable interface [adapts code](Vendor/magsafe-cli/README.md) from [magsafe-cli](https://github.com/mpopv/magsafe-cli) v0.12.0 by Matt Popovich under its [original MIT license](Vendor/magsafe-cli/LICENSE). It relies on private Apple interfaces.
