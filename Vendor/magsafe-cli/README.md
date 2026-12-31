# magsafe-cli

The source is adapted from [mpopv/magsafe-cli v0.12.0](https://github.com/mpopv/magsafe-cli/tree/v0.12.0), by Matt Popovich, under the MIT license in this directory.

- `origin.txt` records the upstream Git blob IDs. `shipped.txt` records the corresponding local file IDs for the build check.
- The local versions of `hpm.c` and `hpm.h` use the two verified registry shapes implemented in [MagSafePort.c](../../Helper/MagSafePort.c). They also check the plug-in pointers before use. The local `firmware.c` and `firmware.h` pass the discovery result back to the caller.
- The command set, port number, firmware gate and brightness protocol are unchanged. The test driver in [PortTests.c](../../Tests/PortTests.c) uses a fake registry and plug-in. The legacy path still needs confirmation on physical hardware.
