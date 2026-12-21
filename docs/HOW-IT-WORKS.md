# How the solution works

This document explains what [`force_edid`](../src/force_edid.m) does and how it integrates with the DCP on Apple Silicon and with the LaunchAgent. For the problem diagnosis, see [`DIAGNOSIS.md`](DIAGNOSIS.md); for practical use, see [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).

## Overview

The solution is a **runtime workaround**:

- It does not install a kext or driver.
- It does not modify system files or monitor or adapter firmware.
- It does not use override plists under `/Library/Displays` (ignored on Apple Silicon).
- It needs no `sudo`, network or telemetry.

`force_edid` finds external displays in IORegistry, checks whether their current EDID is readable and valid, and only when it is not injects the given EDID into that display's DCP service through the private `IOAVServiceSetVirtualEDIDMode` API.

## DCP and DCPAVServiceProxy on Apple Silicon

On Apple Silicon Macs, display output is managed by the DCP (Display Coprocessor). macOS talks to it through IOKit services that appear in IORegistry. Simplified:

- Each external display exposes a `DCPAVServiceProxy` service.
- That service's `Location` property (or one of its ancestors') is `External` for external displays; built-in displays are never touched.
- The service along the display's DisplayPort path (`DCPDPDeviceProxy`) describes the link and, when an adapter is present, the branch device (in this case `BranchDeviceID = "cHDMIb"`, `BranchIEEEOUI = 0xAD6000`).

`force_edid` does not talk to the hardware directly: it gets the `DCPAVServiceProxy` service of the external display and asks the DCP to use a virtual EDID.

### Why `/Library/Displays` plists are ignored

On Intel Macs it was common to fix EDID problems by placing override plists under `/Library/Displays/Contents/Resources/Overrides/`. On Apple Silicon, macOS **ignores** that file-based mechanism: the DCP does not take it into account. That is why this repository writes nothing to `/Library/Displays` and uses the runtime path that did work on the tested machine.

## The private `IOAVServiceSetVirtualEDIDMode` API

`src/force_edid.m` declares three IOKit functions that are not in a public Apple header:

```objc
typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service);
extern IOReturn IOAVServiceCopyEDID(IOAVServiceRef service, CFDataRef *edidData);
extern IOReturn IOAVServiceSetVirtualEDIDMode(IOAVServiceRef service, uint32_t mode, CFDataRef edidData);
```

How the tool uses them:

| Function | What it is used for |
| --- | --- |
| `IOAVServiceCreateWithService` | Creates an `IOAVServiceRef` from the external display's `DCPAVServiceProxy` service. |
| `IOAVServiceCopyEDID` | Reads the EDID the display currently exposes. Returns `0` on success or a `IOReturn` error (on the VG258QM with the `cHDMIb` adapter: `0xe00002c9`). |
| `IOAVServiceSetVirtualEDIDMode(av, 1, edid)` | Mode 1: sets the given virtual EDID on the display's DCP. |
| `IOAVServiceSetVirtualEDIDMode(av, 0, NULL)` | Mode 0: restores the display's original EDID. |

These functions are private and undocumented by Apple: they may change or disappear in future macOS versions.

## How `force_edid` selects displays

The flow in [`src/force_edid.m`](../src/force_edid.m) is:

1. Parse the arguments (`<edid.bin>`, `--dry-run`, `--reset`, `--help`/`-h`).
2. Unless `--reset` was given, load the EDID file and validate it. If it cannot be read or is invalid, exit with code `1`.
3. Enumerate the `DCPAVServiceProxy` services with `IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator)`.
4. For each service, search for the `Location` property recursively with `IORegistryEntrySearchCFProperty(..., kIOServicePlane, CFSTR("Location"), ..., kIORegistryIterateRecursively)`. If it is missing or not exactly `External`, ignore the service.
5. Create the `IOAVServiceRef` and read the current EDID with `IOAVServiceCopyEDID`.
6. Decide:

```text
needsOverride = (readResult != kIOReturnSuccess) || !validEDID(currentEDID)

if reset:
    IOAVServiceSetVirtualEDIDMode(av, 0, NULL)        // on every external display
if not reset and needsOverride:
    IOAVServiceSetVirtualEDIDMode(av, 1, edidData)    // only on displays without a valid EDID
if not reset and not needsOverride:
    skip (already has a valid EDID)
```

Practical consequences:

- **External displays only.** Built-in displays are ignored.
- **Displays with a valid EDID are not touched on apply.** The condition is "EDID unreadable **or** invalid", so a display whose EDID read succeeds but fails validation is overridden too. The Philips is skipped; the VG258QM, whose EDID cannot be read, receives the EDID from the file.
- **The monitor model is not checked.** If several external displays have an unreadable or invalid EDID, the same EDID is applied to all of them.
- **`--reset` acts on every external display**, whether or not it has a valid EDID, by calling mode 0. On the Philips it restores its original EDID; on the VG258QM it clears the virtual EDID.
- **`--dry-run` does not call `IOAVServiceSetVirtualEDIDMode`.** It only prints what it would do and ends with `Dry run: nothing changed.`
- **`--reset` does not take an EDID file** (usage error, code `2`). `--reset --dry-run` is valid and shows which displays would be reset.

At the end, without `--dry-run`, it prints `Displays updated: N`, where `N` is the number of `IOAVServiceSetVirtualEDIDMode` calls that returned success.

### Reading back the virtual EDID

Once mode 1 has been applied, the DCP exposes the injected 256-byte EDID and `IOAVServiceCopyEDID` returns it with success. Since that EDID passes `validEDID`, every later run sees the display as already valid and skips it. This is why, while the override is active:

- `force_edid --dry-run` and `make apply` report the display as readable and end with `Displays updated: 0`.
- `edid_probe` shows the 256-byte VG258QM EDID (vendor `0x06b3`, product `0x2582`) instead of `0xe00002c9` and zeros.
- The LaunchAgent's periodic run is a no-op.

The raw failure (`IOAVServiceCopyEDID` returning `0xe00002c9` and an all-zero EDID) reappears after `--reset` (mode 0), after unplugging and reconnecting the monitor, or after a reboot.

### Exit codes

| Code | When |
| --- | --- |
| `0` | Finished without errors (includes `--dry-run`, `--reset` and `Displays updated: 0`). |
| `1` | The EDID file could not be read, the EDID is invalid, `IOServiceGetMatchingServices` for `DCPAVServiceProxy` failed, or creating an `IOAVService` / applying or resetting an EDID failed. |
| `2` | Usage error: unknown option, missing EDID file, extra arguments, or `--reset` with a file. |

## EDID validation

The `validEDID` function in `src/force_edid.m` accepts an EDID only if all of the following hold:

- It is exactly 128 or 256 bytes long.
- The vendor (bytes 8–9, big-endian) is non-zero.
- The product (bytes 10–11, little-endian) is non-zero.
- The sum of the 128 bytes in the base block is a multiple of 256 (valid checksum).
- If it is 256 bytes, the sum of the 128 bytes in the extension is also a multiple of 256.

It does not check the 8-byte header or that the extension is CTA-861; those are verified for the bundled EDID by [`tests/test_edid.py`](../tests/test_edid.py), which also checks vendor `0x06b3`, product `0x2582`, name `VG258QM` and the 60, 120, 144 and 240 Hz timings.

The same validation decides whether a display's current EDID is usable: if `IOAVServiceCopyEDID` fails or returns something that does not pass `validEDID`, the display needs an override.

## `--reset` and `--dry-run`

```bash
./bin/force_edid edid/vg258qm_edid.bin --dry-run   # preview the apply
./bin/force_edid edid/vg258qm_edid.bin             # apply the EDID
./bin/force_edid --reset --dry-run                 # preview the reset
./bin/force_edid --reset                           # restore the original EDID
```

- The override is **runtime-only**: it lives in the DCP until it is reset, the display is disconnected or the Mac reboots.
- `--reset` does not delete any file or the LaunchAgent; it only calls mode 0 on external displays.
- If the LaunchAgent is installed, it will reapply the EDID on the next 10-second tick. To undo the workaround permanently, run `make uninstall-agent` first.

## The LaunchAgent

Because the override is lost on reboot or reconnect, [`scripts/install_launchagent.sh`](../scripts/install_launchagent.sh) installs a user LaunchAgent (`make install-agent`).

### What it creates

- Label: `com.raulmoracode.vg258qm-edid`.
- Plist: `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist`.
- launchd domain: `gui/$(id -u)` (the current user, no `sudo`).
- Error log: `~/Library/Logs/com.raulmoracode.vg258qm-edid.log`.

The script resolves the repository's absolute path and writes into the plist:

- `ProgramArguments`: `/bin/sh`, `-c`, and the command `exec "<repo>/bin/force_edid" "<repo>/edid/vg258qm_edid.bin" >/dev/null 2>>"$HOME/Library/Logs/com.raulmoracode.vg258qm-edid.log"` (with the paths expanded to absolute paths).
- `RunAtLoad = true`: runs when the agent is loaded (for example, at login).
- `StartInterval = 10`: runs every 10 seconds.
- `ProcessType = Background`: low priority for the process.

Before loading it, the script validates the plist with `plutil -lint`. Then it runs `launchctl bootout` for the previous job (ignoring errors), `launchctl bootstrap` in `gui/$(id -u)` and `launchctl enable`.

### Why every 10 seconds

- After a reboot or a monitor reconnect, the DCP exposes the unreadable EDID again.
- The agent runs when loaded and then every 10 seconds; as soon as it detects that the external display needs an override again, it applies it.
- It is idempotent and cheap: when the display already has a valid EDID, `force_edid` prints `Skipping (already has a valid EDID)` and does not call the write API.
- Normal output goes to `/dev/null` and only errors (`stderr`) are appended to the log, so an empty log is normal.

### Agent limitations

- The plist stores absolute paths: if you move the repository, run `make install-agent` again.
- It is a per-user agent in the GUI domain: without a logged-in graphical session it does not run.
- If a macOS update changes the private API, the agent will fail when running `force_edid`; errors will be recorded in the log.

### Uninstalling

[`scripts/uninstall_launchagent.sh`](../scripts/uninstall_launchagent.sh) runs `launchctl bootout` for the job in `gui/$(id -u)` (ignoring errors if it was not loaded) and deletes the plist. It does not touch the active override: use `make reset` for that.

## What the EDID contains

[`edid/vg258qm_edid.bin`](../edid/vg258qm_edid.bin) is 256 bytes:

- **Base block (128 bytes):**
  - Header `00 ff ff ff ff ff ff 00`.
  - Vendor `0x06b3` (ASUSTek) and product `0x2582` (9602).
  - Week 51 of 2021.
  - Name `VG258QM` and serial string `MCLMQS111851`.
  - Preferred timing: 1920x1080@60 Hz with a 148.5 MHz clock.
  - Range limits: 48–240 Hz vertical, 30–255 kHz horizontal, 600 MHz maximum clock.
  - Valid checksum.
- **CTA-861 extension (128 bytes):**
  - Three additional detailed timings: 1920x1080@120 Hz (285.5 MHz), 1920x1080@240 Hz (594.86 MHz) and 1920x1080@144 Hz (325.08 MHz).
  - Valid checksum.

`force_edid` does not interpret those fields: it only validates size, vendor/product and checksums, and hands the bytes to the DCP. macOS is what parses the EDID to identify the display and build the mode list.

## Why it is a temporary workaround

- The override is runtime-only: without the LaunchAgent it is lost on reboot or reconnect.
- It does not fix the adapter: with the `cHDMIb` USB-C to HDMI adapter, CoreGraphics still offers only 1920x1080@50/60 Hz even though the EDID advertises 120, 144 and 240 Hz.
- It relies on private Apple APIs that can change in any macOS update.
- It has only been tested on a MacBook Pro M5 Pro with macOS 27.2.1 (26B131) and that adapter.

For a permanent fix and for the high refresh-rate modes, connect the monitor through USB-C to DisplayPort (DisplayPort 1.2) or through the built-in HDMI port; in that setup macOS reads the real EDID directly and the override is not needed.
