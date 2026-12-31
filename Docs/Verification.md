# Test MianDeng

## Beta 3 coverage

| Area | What the tests cover |
| --- | --- |
| English and Simplified Chinese | Matching keys, placeholders, language selection, saved preferences, schedules, diagnostics and helper errors. The menu switch updates the window title and status while preserving rules and Focus state. |
| Control panel | The actual SwiftUI views run with simulated input. Checks cover light and dark appearances, expanding the schedule, rapid reversals, a stable top edge, releasing a closed window and reopening it. |
| `AppleTCControllerType11` | Simulated IOKit registry, plug-in and cable responses exercise the production discovery code, firmware check and both LED channels. Physical dimming on an M1 Pro running Sonoma still needs confirmation. |
| `AppleHPMInterfaceType11` | The same simulated tests cover this path. An earlier read-only hardware check also identified this port on a newer Apple silicon Mac. |
| Sleep and rules | Local XPC with a mock cable covers the lid, sleep, late Focus events, overlapping schedules, power bursts, reconnections and restoration on quit. |
| Public installer | The verification script mounts the image read-only, checks the app signature and Applications link, and compares both executable files and both language bundles with the build. |

## Run without a cable

Run these commands from the repository root. They use simulated devices and leave the system service untouched.

```sh
bash Tools/test.sh
bash Tools/integration.sh
bash Tools/preview.sh
```

The first suite verifies the adapted vendor files and license against their recorded Git blob IDs. It covers overnight windows, selected days, daylight saving changes, manual overrides, Focus overlap, the grace period after opening the lid, both LED channels, unknown firmware and error paths. The Shortcuts tests cover pairing, reset, invalid links and the 18-hour expiry.

The integration suite passes rules to the production controller through a signature-checked anonymous XPC connection. Run it in a local session that permits process communication. The preview suite needs a graphical session. It renders the panel, setup guide and settings views under `.build/previews/`.

The [build and packaging instructions](Build.md) include signature checks, native App Intents metadata verification and disk image checks.

## Check the language switch

1. Note the selected mode, rule switches, schedule, login setting and any active Focus. Open the globe menu and choose **English**.
2. Check the panel, menu bar commands, schedule days and **Status & Settings**. Switch to Simplified Chinese from the open settings sheet. Confirm both the sheet and the main window update.
3. Choose the other language from the menu bar, then quit and reopen MianDeng. Confirm the chosen language and original rules remain in place.
4. Choose **System Default**. The app uses the first supported language in the Mac’s preferred languages, falling back to English. Check that the Mac’s system language has stayed the same.
5. In a native build, check that the existing Sleep Focus filter is still listed and enabled in System Settings. System-owned screens follow macOS language preferences.

## Diagnostic codes

Connect the cable and click Refresh. Open **Status & Settings** → **Copy Diagnostics**. The local report includes the model identifier, macOS and app versions, port, cable firmware, state and diagnostic code. It excludes serial numbers, Focus state, rules, pairing links and system logs.

| Code | Meaning |
| --- | --- |
| `P01` | No matching port |
| `P02` | More than one possible port |
| `P03` | Unknown controller layout |
| `P04` | Unreliable connection state |
| `P05` | Port enumeration failed |
| `H01` | The controller plug-in could not be opened |
| `H02` | The required interface was unavailable |
| `F01` | Unsupported firmware |
| `F02` | Invalid firmware data |
| `F03` | Firmware read failed |
| `L01` | Brightness command failed |
| `L02` | Readback differed from the requested output |

## Check with a MagSafe 3 cable

Record the original rules before testing. Compare the connector with the two output readings in **Status & Settings**. Normal readings can differ by cable.

| Action | Expected result |
| --- | --- |
| Choose **Normal**, then **Keep Off**, then **Auto** outside active hours | Both outputs reach zero in Keep Off. The original charging indication returns in Auto. |
| Enable **Turn off when lid closes**, close the lid, then turn on Sleep Focus on iPhone | The light goes out at lid close. If macOS delivers the Focus signal, the Sleep Focus rule takes over. |
| Open the lid with Sleep Focus on, then end Focus | The light stays off when opened and returns after Focus ends if no other rule applies. |
| With the lid open and Focus off, schedule a one-minute window | The light turns off at the start and returns at the end. Activity shows both changes. |
| Keep Sleep Focus on past the scheduled end | The light stays off until Focus ends. |
| Close and reopen the lid with no active Focus or schedule | The light goes out at lid close. With Focus integration available and enabled, reopening allows up to six seconds for sync. Disable the lid rule to skip this behavior. |
| Quit while the light is off | The helper tries to restore normal output. Reopening the app applies the current rules. |

Restore the original settings after testing.

## Verify system sleep

A closed Mac attached to an external display can remain awake. Use the Apple menu to put it to sleep if needed, or test with the display disconnected. Leave the cable powered, turn on Sleep Focus on the iPhone after closing the lid and observe the light. Once the Mac wakes, check its recent sleep records.

```sh
pmset -g log | grep -E 'Entering Sleep|DarkWake from|Wake from' | tail -n 25
pmset -g assertions | grep -i MianDeng
pmset -g sched | grep -i MianDeng
```

The last two commands should show no MianDeng sleep assertions or wake requests. Background maintenance wakes can still appear. The activity list records readings only when macOS lets the helper run.

When [reporting an issue](https://github.com/DRikka1/MianDeng/issues), include the chip, macOS version, cable firmware, reproduction steps and observed color or output. Remove personal account details, signing identities, serial numbers and full logs.

[Back to the README](../README.md) · [How the hardware works](Hardware.md)
