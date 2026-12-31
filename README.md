<p align="center">
  <img src="Docs/Icon.png" width="88" alt="">
</p>

# MianDeng

Turn off the MagSafe 3 charging light at bedtime. MianDeng lives in your Mac’s menu bar and lets you use the lid, Sleep Focus, or a weekly schedule. Your Mac can sleep normally.

**[Download 1.0 Beta 3 for Apple silicon](https://github.com/DRikka1/MianDeng/releases/download/v1.0.0-beta.3/MianDeng-1.0.0-beta.3-arm64.dmg)** · [Release notes and SHA-256](https://github.com/DRikka1/MianDeng/releases/tag/v1.0.0-beta.3) · [Report an issue](https://github.com/DRikka1/MianDeng/issues)

Requires an Apple silicon MacBook with MagSafe 3, macOS 14 or later, and **cable firmware 3.2.0**. The app checks the cable before changing its brightness. In the public beta, Sleep Focus uses Shortcuts on macOS 26 or later. Lid control, scheduling and manual modes work independently.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Dark.png">
    <img src="Docs/Light.png" width="392" alt="The English control panel with Sleep Focus on and a nightly schedule from 23:00 to 07:00">
  </picture>
  <br>
  <sub>English interface with simulated cable readings</sub>
</p>

## Choose your language

Click the **globe** at the bottom of the window, even before setup. Choose **English**, **Simplified Chinese**, or **System Default**. You can also use the menu bar icon → **Language**. MianDeng remembers your choice and updates immediately. Your Mac’s system language and lighting rules stay unchanged.

## Install or update

1. If you have an earlier beta, quit it first. Open the downloaded disk image, drag the moon icon to **Applications**, and replace the existing app if prompted. Eject the disk image and open MianDeng from Applications.
2. This beta is ad hoc signed and has not been notarized by Apple. If macOS cannot verify the developer, check the [release and checksum](https://github.com/DRikka1/MianDeng/releases/tag/v1.0.0-beta.3). If you trust the download, follow [Apple’s instructions for opening an app](https://support.apple.com/en-us/102445). Stop if macOS reports malware or damage.
3. Click **Authorize & Enable** and approve the local helper in the macOS dialog. The helper needs administrator access to talk to the cable. Updates require fresh approval because the helper verifies the exact app build. Your rules carry over.
4. Leave **Auto** selected. Close the window to keep MianDeng running in the menu bar. Click the moon to reopen it. **Open at login** is optional and off by default.

## At bedtime

| What you want | What to choose |
| --- | --- |
| Close the lid before turning on Sleep Focus on your phone | Leave **Turn off when lid closes** on. It applies whenever you close the lid, including during the day or when using an external display. |
| Turn the light off at fixed hours | Enable **Schedule**, select days and set both times. Disable the other two rules for schedule-only use. |
| Follow Sleep Focus on your iPhone | Enable **Follow Sleep Focus** and [connect Shortcuts](#connect-shortcuts). |
| Override the rules | Choose **Keep Off** or **Normal**. Choose **Auto** to resume automatic control. |

A schedule belongs to the day it starts. For example, Friday from 23:00 to 07:00 runs into Saturday morning. Equal start and end times pause the schedule. When Sleep Focus and a schedule overlap, the light stays off until both have ended.

**If you close the lid first**, MianDeng sets both LED channels to zero before the Mac goes to sleep. The powered cable retains that setting. Changes that occur during sleep may take effect when macOS next lets the app run. MianDeng never schedules a wake. After you open the lid, it can wait up to six seconds for Sleep Focus to sync.

## Connect Shortcuts

The [Mac automations](https://support.apple.com/guide/shortcuts-mac/apdfbdbd7123/mac) used by the public beta require [macOS 26 or later](https://support.apple.com/en-us/125148). Skip this section if you only want lid control or scheduling.

1. Sign in to the same Apple Account on both devices. Enable [Share Across Devices](https://support.apple.com/guide/mac-help/mchl74e8c77b/mac) in Focus settings on your iPhone and Mac.
2. In MianDeng, click **Set Up** beside **Follow Sleep Focus**, then **Copy On Link**.
3. In **Shortcuts on the Mac**, create an automation for Sleep Focus turning **on**. Add **Open URLs**, paste the link and choose **Run Immediately**.
4. Use **Copy Off Link** in MianDeng and repeat for Sleep Focus turning **off**, using the second link.
5. With the lid open and outside any scheduled hours, toggle Sleep Focus on your iPhone. Check **Status & Settings** using the information button in MianDeng.

Keep both links private. **Reset Links** invalidates the pair, so update both automations afterward. A Shortcuts session expires after 18 hours if the off signal never arrives.

## Troubleshooting and removal

- **The light is still on.** Click Refresh. Open **Status & Settings** → **Copy Diagnostics** and check the [diagnostic codes](Docs/Verification.md#diagnostic-codes). Include the report and your steps in an [issue](https://github.com/DRikka1/MianDeng/issues). Keep serial numbers, pairing links and system logs private.
- **Sleep Focus does not sync.** Check that your Mac receives the Focus change and that each automation opens the correct link.
- **Restore normal brightness.** Choose **Normal**. If the app is unavailable, disconnect both ends of the cable to remove power, then reconnect.
- **Uninstall.** Choose **Normal**, then **Status & Settings** → **Manage Helper** → **Remove**. Approve removal, delete any associated automations or Focus filter, quit MianDeng and move it to the Trash. Deleting the app alone leaves the helper installed.

The app recognizes two MagSafe controller layouts. The M1 Pro layout has passed simulated tests. Physical dimming on an M1 Pro running macOS Sonoma still needs confirmation.

[Hardware, sleep and privacy](Docs/Hardware.md) · [Testing and diagnostics](Docs/Verification.md) · [Build from source, including native Focus](Docs/Build.md)

## License and credits

MianDeng uses the [MIT license](LICENSE). The cable interface adapts [magsafe-cli v0.12.0](https://github.com/mpopv/magsafe-cli/tree/v0.12.0) by Matt Popovich under its [original MIT license](Vendor/magsafe-cli/LICENSE). The [adapted code](Vendor/magsafe-cli/README.md) uses private Apple interfaces, so support can vary with hardware and firmware.
