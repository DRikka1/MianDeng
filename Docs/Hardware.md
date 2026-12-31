# Cable control and sleep

MianDeng changes the brightness of a MagSafe 3 cable running **firmware 3.2.0**. The version shown in the panel comes from the cable. The Mac and the USB-C power adapter each have their own versions.

## Port discovery

MianDeng checks the full IOKit path before opening the controller interface.

| Port | Parent | Controller |
| --- | --- | --- |
| `AppleHPMInterfaceType11` | `AppleHPMDeviceHALType3` | `AppleHPM` |
| `AppleTCControllerType11` | `AppleHPMDevice` | `AppleHPM` or `AppleHPMARMI2C` |

The older layout matches the registry examples in the whatcable project for a [connected cable](https://github.com/darrylmorley/whatcable/issues/154) and a [disconnected cable](https://github.com/darrylmorley/whatcable/issues/580). [Simulated port tests](../Tests/PortTests.c) exercise discovery, plug-in access and brightness control on both layouts. The M1 Pro and macOS Sonoma combination still needs a physical cable test.

[MagSafePort.c](../Helper/MagSafePort.c) requires one unambiguous match with description `MagSafe 3`, port type 17 and port number 1. Connection state must be a Boolean or an integer equal to 0 or 1. The panel shows **Waiting for MagSafe** when the port reports a disconnected cable. An unknown layout, conflicting matches or a read failure stops brightness commands and produces a [diagnostic code](Verification.md#diagnostic-codes).

## Brightness control

[Device.c](../Helper/Device.c) uses the [adapted magsafe-cli interface](../Vendor/magsafe-cli/README.md) to read cable firmware and output. The helper skips dimming when the version is unsupported or malformed. This private interface can change across devices and software releases. Keep the firmware check in place.

The helper sets the temporary brightness of both green and amber LEDs to 0% to turn the light off and 100% to restore normal operation. macOS controls the color and timing. A color can remain selected even when both pulse-width modulation (PWM) readings are zero.

These commands use volatile cable memory. Firmware, permanent calibration and charging limits stay unchanged. Disconnecting both ends removes power and resets the brightness. On reconnection, the next power event lets the helper apply the current rules.

## When the lid closes

1. In **Auto** with **Turn off when lid closes** enabled, the helper responds to the lid event before sleep. The powered cable can hold the light off while the Mac sleeps.
2. If Sleep Focus or the schedule becomes active, that rule takes over for the current lid closure. After both rules end, normal brightness can return even with the lid closed. If neither takes over, the initial setting lasts until the lid opens.
3. When the lid opens after a lid-only shutdown of the light, the helper allows up to six seconds for a delayed Sleep Focus signal if that integration is enabled. An active Focus or schedule keeps the light off.
4. While macOS suspends the app, time boundaries and incoming events can be delayed. The helper recalculates the schedule from local time when execution resumes. A power interruption during sleep can temporarily bring the light back on.

The helper coalesces bursts of power notifications and keeps a final check to catch quick reconnections. An unchanged reading skips three additional checks. Lid events take their own path. The app releases the window when it closes and reuses static menu bar images.

MianDeng leaves power plans unchanged, holds no sleep-prevention assertion and requests no scheduled wake. A separate queue calls `IOAllowPowerChange` promptly. Schedule timers use the system wall clock. An external display can keep a closed Mac awake. Use the [sleep log checks](Verification.md#verify-system-sleep) to distinguish the two cases.

## Sleep Focus

The public beta uses [Mac Shortcuts automations](https://support.apple.com/en-us/125148) on macOS 26 or later. Copying a link for the first time creates a private pair of local URLs. [FocusRelay](../App/FocusRelay.swift) accepts only the two exact URLs. They signal the start or end of Sleep Focus. They cannot supply commands, install the helper, change permissions or override a manual mode.

A missed event cannot be reconstructed from the phone. If the off event is lost, the Shortcuts session expires after 18 hours. The pairing identifier lives in the current user’s preferences. Shortcuts and the clipboard may sync between devices according to the user’s Apple settings. **Reset Links** invalidates both URLs.

The [developer-signed build](Build.md#local-build-with-a-native-focus-filter) receives events from Apple’s Focus filter. It also checks the current filter when the app starts or the Mac wakes.

## Permissions and privacy

- Administrator approval installs the local helper and its launch configuration. Only the account bound during installation and the matching app build can submit rules. The app also verifies the helper.
- The two installed paths are `/Library/PrivilegedHelperTools/org.miandeng.MianDeng.LightService` and `/Library/LaunchDaemons/org.miandeng.MianDeng.LightService.plist`.
- The service accepts configuration or a request to restore and release control. It validates input sizes and ranges, tries to restore brightness on quit or an unexpected disconnect, and exits after about 20 seconds idle without a client.
- The app stores your language, rules and the last received Focus state and time in the current account’s local preferences. Recent activity stays in memory. MianDeng neither reads the Focus database nor uploads logs. It does not request Full Disk Access.
- Choose **Normal** before removing the helper. If the app cannot run, disconnect both ends of the cable to reset its brightness.

[Back to the README](../README.md) · [Verification checklist](Verification.md)
