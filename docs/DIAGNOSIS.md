# Technical diagnosis: unrecognized ASUS VG258QM EDID on MacBook Pro M5

This document describes the problem, the evidence collected and how the monitor's real EDID was recovered. For the solution, see [`HOW-IT-WORKS.md`](HOW-IT-WORKS.md); for troubleshooting, see [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).

## Summary

On a MacBook Pro M5 running macOS 27.2.1, an ASUS TUF Gaming VG258QM connected through a USB-C to HDMI adapter trains the DisplayPort link (HBR2 x4), but the adapter does not deliver the monitor EDID. As a result:

- `IOAVServiceCopyEDID` returns `0xe00002c9` (`kIOReturnInternalError`).
- The DCP sees an all-zero EDID.
- macOS exposes a generic "Display" at 1280x720@50 Hz instead of the VG258QM.

The adapter appears in IORegistry as a DP→HDMI branch device (`BranchDeviceID = "cHDMIb"`, `BranchIEEEOUI = 0xAD6000`). A second monitor connected directly through USB-C (a Philips PHL24E1N1100A, a direct DP sink) delivers its EDID correctly, which rules out a general Mac or macOS failure and places the problem on the ASUS adapter path.

The real 256-byte EDID was recovered from the identifiers BetterDisplay had saved from when the monitor was recognized, and stored in [`edid/vg258qm_edid.bin`](../edid/vg258qm_edid.bin) (with its hex dump in [`edid/vg258qm_edid.hex`](../edid/vg258qm_edid.hex)).

## Environment

| Item | Detail |
| --- | --- |
| Machine | MacBook Pro M5 (`Mac17,9`, Apple M5 Pro) |
| OS | macOS 27.2.1 (build `26B131`) |
| Affected monitor | ASUS TUF Gaming VG258QM, through a USB-C to HDMI adapter (`cHDMIb`) |
| Control monitor | Philips PHL24E1N1100A, on the other USB-C port (direct DP sink) |
| Built-in HDMI port | `Port-HDMI@1`, inactive during diagnosis |
| USB-C ports | Both monitors connected on USB-C ports 1 and 2 |

## Symptom

- The VG258QM DisplayPort link trains at HBR2 x4, so there is a signal and the adapter negotiates the link.
- The adapter does not deliver the monitor EDID.
- `IOAVServiceCopyEDID` returns `0xe00002c9` (`kIOReturnInternalError`).
- The DCP sees an all-zero EDID.
- `system_profiler SPDisplaysDataType` shows a generic "Display" at 1280x720@50 Hz.
- The same monitor worked on the previous laptop.

## Evidence chain

### 1. The VG258QM in IORegistry (`dcpext1`)

The affected monitor appears as external display `dcpext1`. Along its IORegistry path, the following was observed:

| Observation | Value |
| --- | --- |
| External display | `dcpext1` |
| Branch device (`DCPDPDeviceProxy`) | `BranchDeviceID = "cHDMIb"` |
| Branch manufacturer ID | `BranchIEEEOUI = 0xAD6000` |
| `IOAVServiceCopyEDID` result | `0xe00002c9` (`kIOReturnInternalError`) |
| DCP `DisplayHints` | `ProductName = ""`, `MaxW = 1280`, `MaxH = 720` |
| EDID seen by the DCP | All zeros |
| Display exposed by macOS | Generic "Display", 1280x720@50 Hz |

`cHDMIb` is a branch device that converts DisplayPort to HDMI. The DP link exists (HBR2 x4), but the EDID never reaches the DCP: that is why macOS cannot identify the monitor and falls back to a generic display limited to 1280x720.

### 2. The Philips as a control (`dcpext0`)

On the other USB-C port, the Philips PHL24E1N1100A appears as `dcpext0`. It is a direct DP sink (no DP→HDMI adapter in between) and its EDID reads correctly:

- Valid 128-byte EDID.
- Vendor `0x410c`.
- Product `0xc324`.
- `IOAVServiceCopyEDID` succeeds.

This shows that the Mac's and macOS's EDID read path works. The failure is not in the system or the API; it is specific to the ASUS path.

### 3. Ports

- The MacBook's built-in HDMI port (`Port-HDMI@1`) was inactive.
- Both monitors were connected to USB-C ports 1 and 2.
- The built-in HDMI port therefore played no part in the failure.

## What was ruled out

| Hypothesis | Evidence | Conclusion |
| --- | --- | --- |
| The monitor is broken or its EDID is invalid | It worked on the previous laptop, and the recovered EDID is valid (correct checksums, 256 bytes). | Ruled out. |
| The Mac or macOS cannot read EDIDs in general | The Philips, a direct DP sink on the other USB-C port, delivers its EDID correctly. | Ruled out. |
| The DisplayPort link is not established | The link trains at HBR2 x4. | Ruled out; the link exists, what fails is EDID delivery. |
| The failure comes from the built-in HDMI port | `Port-HDMI@1` is inactive; both monitors use USB-C. | Ruled out. |
| A file-based override under `/Library/Displays` would fix it | On Apple Silicon, EDID override plists under `/Library/Displays` are ignored. | Ruled out; the runtime path (`IOAVServiceSetVirtualEDIDMode`) is required. |

### Why the previous laptop worked

The same VG258QM was recognized correctly on the previous laptop. This repository does not document the exact cabling of that machine, but the evidence from this Mac narrows down the cause: here the only difference on the ASUS path is the USB-C to HDMI adapter, which presents itself as a `cHDMIb` DP→HDMI branch device and does not deliver the EDID, while a direct DP sink connected to the same Mac does deliver it.

The most coherent explanation given that evidence is that on the previous machine the EDID arrived over a direct path (native HDMI or DisplayPort) or through an adapter that forwarded it. That is a reasoned inference, not a measurement of that machine.

## Recovering the real EDID

The monitor's original EDID could not be read through the adapter path, but the monitor had already been recognized on the previous machine. BetterDisplay stores the identifiers of recognized displays in its preferences; the key `storedIdentifiers@Display:4` held the real VG258QM EDID from when it worked.

From there the 256-byte EDID was reconstructed and saved as:

- [`edid/vg258qm_edid.bin`](../edid/vg258qm_edid.bin): 256-byte binary EDID.
- [`edid/vg258qm_edid.hex`](../edid/vg258qm_edid.hex): the same content in hexadecimal (16 lines of 16 bytes).

### EDID summary

| Field | Value |
| --- | --- |
| Size | 256 bytes: 128-byte base block + 128-byte CTA-861 extension |
| Checksums | Valid in both the base block and the CTA-861 extension |
| Vendor | `0x06b3` (ASUSTek) |
| Product | `0x2582` (9602) |
| Name | `VG258QM` |
| Monitor serial string | `MCLMQS111851` |
| Manufacture week / year | Week 51 of 2021 |
| Vertical range | 48–240 Hz |
| Horizontal range | 30–255 kHz |
| Maximum pixel clock | 600 MHz |

### Detailed timings

| Timing | Resolution | Refresh rate | Pixel clock | Where it lives |
| --- | --- | --- | --- | --- |
| Preferred | 1920x1080 | 60 Hz | 148.5 MHz | Base block (DTD) |
| CTA | 1920x1080 | 120 Hz | 285.5 MHz | CTA-861 extension |
| CTA | 1920x1080 | 240 Hz | 594.86 MHz | CTA-861 extension |
| CTA | 1920x1080 | 144 Hz | 325.08 MHz | CTA-861 extension |

### Why the real EDID matters

The EDID tells macOS what the monitor is:

- Identity: vendor (`0x06b3`), product (`0x2582`), name (`VG258QM`) and serial string.
- Preferred timing: 1920x1080@60 Hz (148.5 MHz).
- Modes and limits: 120, 144 and 240 Hz timings, a 48–240 Hz vertical range, a 30–255 kHz horizontal range and a 600 MHz maximum pixel clock.

With the real EDID, macOS identifies the display as `VG258QM` and shows 1920x1080@60 Hz. Without it, the DCP only has an all-zero EDID and macOS exposes the generic 1280x720@50 Hz display.

## Diagnostic commands and what they showed

All commands are run from the repository root.

### `./bin/edid_probe` (or `make probe`)

Walks the `DCPAVServiceProxy` services, prints their path and `Location` property, and for external ones creates an `IOAVService`, calls `IOAVServiceCopyEDID` and prints the result, size, vendor, product, name and the first 32 bytes of the EDID in hex.

What it showed in this case:

- For the VG258QM service (`dcpext1`): `IOAVServiceCopyEDID: 0xe00002c9` and an all-zero EDID (no valid vendor or product).
- For the Philips service (`dcpext0`): `IOAVServiceCopyEDID: 0x0` and a valid 128-byte EDID with `vendor=0x410c product=0xc324`.

After the override is applied, the VG258QM service reads back the injected virtual 256-byte EDID (vendor `0x06b3`, product `0x2582`, name `VG258QM`) and `IOAVServiceCopyEDID` returns success. After `--reset`, a reconnect or a reboot, the raw failure (`0xe00002c9`, all-zero EDID) is visible again.

### `./bin/list_modes` (or `make modes`)

Lists online displays and, for each one, vendor, model, serial, whether it is built-in, whether it is main, the current mode and every mode returned by `CGDisplayCopyAllDisplayModes`.

What it showed:

- Before applying the EDID: the generic display with a current mode of 1280x720@50 Hz.
- After applying the EDID: the monitor identified as VG258QM with a current mode of 1920x1080@60 Hz; with the current USB-C to HDMI adapter, CoreGraphics only offers 1920x1080@50/60 Hz, even though the EDID advertises 120, 144 and 240 Hz.

### `system_profiler SPDisplaysDataType`

- Before: generic "Display", 1280x720@50 Hz.
- After applying the EDID: `VG258QM`, `1920 x 1080`, `60.00Hz`.

### `ioreg`

Useful commands to inspect the relevant services:

```bash
ioreg -l -w0 -r -c DCPAVServiceProxy | grep -E '"Location"|"EDID"'
ioreg -l -w0 -r -c DCPDPDeviceProxy | grep -E 'BranchDeviceID|BranchIEEEOUI|ProductName|MaxW|MaxH'
```

What they showed:

- `Location = External` for `dcpext0` and `dcpext1`.
- On the ASUS path: `BranchDeviceID = "cHDMIb"` and `BranchIEEEOUI = 0xAD6000`.
- In the DCP `DisplayHints` for the ASUS: empty `ProductName`, `MaxW = 1280`, `MaxH = 720`.
- All-zero EDID on the ASUS path; valid EDID on the Philips path.

### `make dry-run`

```bash
./bin/force_edid edid/vg258qm_edid.bin --dry-run
```

Before the override, it selected only the failing external display (`dcpext1`) and skipped the Philips because it had a valid EDID. Nothing was changed.

Once the override is active, `IOAVServiceCopyEDID` reads back the injected 256-byte virtual EDID, which is valid, so `force_edid --dry-run` reports the display as readable and skips it (and `make apply` ends with `Displays updated: 0`). This is expected: it reflects the override being in effect, not the raw hardware state. After `--reset`, a reconnect or a reboot, `make dry-run` selects the display again.

### `make apply`, verification and `--reset`

- `./bin/force_edid edid/vg258qm_edid.bin` applied the EDID only to `dcpext1` (`Displays updated: 1`).
- Afterwards, `system_profiler SPDisplaysDataType` reported `VG258QM`, `1920 x 1080`, `60.00Hz`.
- `IOAVServiceCopyEDID` then returned the 256-byte EDID.
- The display UUID changed to `EBA6055A-EC70-4539-B041-5ADC2C087E54`.
- `./bin/force_edid --reset` restored the generic 1280x720@50 Hz display.
- Applying again restored `VG258QM 1920x1080@60`.

### Reconnect

The override is applied at runtime to the DCP service, not persistently. Unplugging and reconnecting the monitor clears the override and the display goes back to the generic 1280x720@50 Hz. That is why the repository includes a LaunchAgent that reapplies it every 10 seconds (see [`HOW-IT-WORKS.md`](HOW-IT-WORKS.md)).

## Conclusion

The VG258QM and its EDID are fine. The failure is in the `cHDMIb` USB-C to HDMI adapter, which trains the DP link but does not deliver the EDID to the DCP. Because macOS on Apple Silicon ignores file-based overrides under `/Library/Displays`, the solution is to inject the real EDID at runtime with `IOAVServiceSetVirtualEDIDMode`. The permanent fix is to avoid the DP→HDMI adapter by using USB-C to DisplayPort or the built-in HDMI port.
