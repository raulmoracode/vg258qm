# Architecture

This repository is a small, local macOS toolkit. It fixes EDID recognition for
an ASUS TUF Gaming VG258QM connected to a MacBook Pro M5 through a USB-C to
HDMI adapter by injecting a known-good EDID into the display's DCP service at
runtime. It has no daemon, no network component and no third-party
dependencies.

For the problem statement and usage, see [README.md](README.md). For symptom
drills, see [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Context

On the reference setup (MacBook Pro M5, Mac17,9, Apple M5 Pro, macOS 27.2.1,
`cHDMIb` USB-C to HDMI adapter), the adapter trains the DisplayPort link at
HBR2 x4 but returns no EDID: `IOAVServiceCopyEDID` fails with `0xe00002c9`.
macOS then exposes the monitor as a generic `1280x720@50 Hz` display. A Philips
PHL24E1N1100A on the other USB-C port works, which isolates the fault to the
adapter/monitor path rather than the Mac or macOS.

The bundled EDID in `edid/vg258qm_edid.bin` is a real 256-byte dump (128-byte
base block plus CTA-861 extension) for vendor `0x06b3`, product `0x2582`, name
`VG258QM`, declaring 1920x1080 at 60, 120, 144 and 240 Hz.

## Components

| Component | Responsibility |
| --- | --- |
| `src/force_edid.m` → `bin/force_edid` | Applies, resets or dry-runs the runtime EDID override. |
| `src/edid_probe.m` → `bin/edid_probe` | Read-only probe of DCP display services and their current EDID. |
| `src/list_modes.m` → `bin/list_modes` | Read-only list of online displays and the modes CoreGraphics reports. |
| `edid/` | Immutable EDID data: `vg258qm_edid.bin` (256 bytes) and `vg258qm_edid.hex`. |
| `scripts/` | User LaunchAgent install and uninstall scripts. |
| `Makefile` | Build, test and run targets; `bin/` is gitignored. |
| `tests/test_edid.py` | Validates the bundled EDID and `force_edid` argument/validation behavior. |
| `.github/workflows/ci.yml` | Builds and tests for pushes to `main` and same-repository pull requests; uses GitHub-hosted `macos-latest` by default or the labels in `CI_RUNNER_LABELS` when set. Fork pull requests are skipped. |

### `force_edid`

1. Parses `<edid.bin> [--dry-run]`, `--reset [--dry-run]` or `--help`.
2. Unless resetting, reads the EDID file and validates it: exactly 128 or 256
   bytes, non-zero vendor (bytes 8–9) and product (bytes 10–11), base block
   checksum summing to 0 mod 256, and the extension checksum when 256 bytes.
3. Finds `DCPAVServiceProxy` IOKit services and keeps only those whose
   recursively searched `Location` property is `External`. The built-in
   display is never touched.
4. For each external display, reads the current EDID with
   `IOAVServiceCopyEDID` and treats it as needing an override when the call
   fails or the result fails the same validation.
5. In apply mode, calls `IOAVServiceSetVirtualEDIDMode(av, 1, edid)` only for
   displays that need an override; displays with a valid readable EDID are
   skipped. In reset mode, calls `IOAVServiceSetVirtualEDIDMode(av, 0, NULL)`
   for every external display.
6. `--dry-run` reports what would happen without calling the setter.

Exit status is 0 on success (including dry runs and help), 1 when the EDID file
cannot be read or is invalid, when DCP services cannot be found, or when
creating an `IOAVService` or applying/resetting an EDID fails, and 2 for usage
errors.

### `edid_probe` and `list_modes`

`edid_probe` walks every `DCPAVServiceProxy` service, prints its IOKit path and
`Location`, and for external displays prints the `IOAVServiceCopyEDID` result,
length, vendor, product, name and the first 32 bytes in hex. `list_modes` uses
CoreGraphics (`CGGetOnlineDisplayList`, `CGDisplayCopyAllDisplayModes`) to show
each online display's current mode and all modes macOS offers, including pixel
encoding and whether a mode lacks the safe flag. Both are diagnostic only.

### Scripts and LaunchAgent

`scripts/install_launchagent.sh` builds `bin/force_edid` if missing, writes
`~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist`, validates it with
`plutil -lint`, and loads it with `launchctl bootstrap gui/$(id -u)` (after
booting out any previous copy). The agent runs:

```sh
exec <checkout>/bin/force_edid <checkout>/edid/vg258qm_edid.bin \
  >/dev/null 2>>~/Library/Logs/com.raulmoracode.vg258qm-edid.log
```

with `RunAtLoad`, `StartInterval` 10 seconds and `ProcessType` Background.
Because the binary is skipped when a display already has a valid EDID, the
periodic run is a no-op for healthy displays. The plist embeds absolute paths
to the checkout at install time, so moving the checkout requires reinstalling
the agent.

`scripts/uninstall_launchagent.sh` boots the agent out of the GUI domain and
deletes the plist. It does not delete the log file.

## Dependency direction

```text
Makefile ──builds──▶ src/*.m ──▶ bin/*  (macOS frameworks only)
   │                    │
   │                    ├─ force_edid: Foundation, IOKit, private IOAVService symbols
   │                    ├─ edid_probe: Foundation, IOKit, private IOAVService symbols
   │                    └─ list_modes: Foundation, CoreGraphics
   │
   ├──runs──▶ tests/test_edid.py ──▶ edid/vg258qm_edid.bin, bin/force_edid
   │
   └──invokes──▶ scripts/*.sh ──▶ make, bin/force_edid, plutil, launchctl
                                    │
                                    └── LaunchAgent ──invokes──▶ bin/force_edid
```

- The three tools are independent single-file programs. They share no code;
  `force_edid` and `edid_probe` each declare the private `IOAVService`
  functions as `extern` and resolve them from the system at runtime.
- There are no third-party libraries, package managers or generated sources.
  Building needs only clang from the Xcode Command Line Tools; tests also need
  `python3` and `bash`.
- Scripts orchestrate the Makefile, the built binary, the plist and
  `launchctl`. The LaunchAgent invokes `force_edid` directly and never runs
  `make`.

## State

| State | Location | Lifetime |
| --- | --- | --- |
| Virtual EDID override | Display's DCP service in macOS, set via `IOAVServiceSetVirtualEDIDMode` | Runtime only; lost on reboot or cable reconnect unless the LaunchAgent reapplies it |
| LaunchAgent plist | `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist` | Until `make uninstall-agent` or manual removal |
| Error log | `~/Library/Logs/com.raulmoracode.vg258qm-edid.log` | Appended by the LaunchAgent; not removed by the uninstall script |
| Build output | `bin/` | Until `make clean`; gitignored |
| EDID data | `edid/vg258qm_edid.bin`, `edid/vg258qm_edid.hex` | Immutable repository data |

The tools write no configuration files, keep no caches, open no network
connections and collect no telemetry.

## Seams and constraints

- **Private Apple API.** `IOAVServiceCreateWithService`,
  `IOAVServiceCopyEDID` and `IOAVServiceSetVirtualEDIDMode` are undocumented,
  have no public headers and are called through hand-written declarations. They
  can change or disappear in any macOS update. The Makefile compiles with
  `-Wno-deprecated-declarations` because of this.
- **Unreadable-EDID selection.** Apply mode only acts on external displays
  whose EDID is unreadable or invalid. Reset mode acts on all external
  displays. Both rely on the IORegistry `Location` property being `External`.
- **EDID validation.** Validation covers length (128 or 256 bytes), non-zero
  vendor/product and per-block checksums. It does not validate the EDID header
  pattern or detailed timing data; the test suite checks those for the bundled
  file only.
- **EDID data is immutable.** Tools read EDID files and never modify them.
- **User-level only.** Nothing runs as root or writes under `/Library` or
  `/System`. The LaunchAgent is a per-user agent in `gui/$(id -u)`.
- **No network, no sudo, no telemetry.** The tools only touch local IOKit and
  CoreGraphics state.
- **CI runner selection.** `.github/workflows/ci.yml` reads the repository
  variable `CI_RUNNER_LABELS` as a JSON array of runner labels and falls back to
  `["macos-latest"]`. The main repository sets it to
  `["self-hosted","macOS","ARM64","vg258qm-mac"]` so CI runs on its self-hosted
  macOS runner; forks inherit no variable and use GitHub-hosted runners. Fork
  pull requests are skipped so untrusted code never runs on the self-hosted
  runner.
- **CI cannot exercise the fix.** GitHub-hosted `macos-latest` runners and the
  self-hosted runner have no attached VG258QM and no DCP display service for
  it, so CI runs `make build` and `make test` (bundled EDID checks,
  `force_edid` rejection of an invalid EDID, `bash -n` on the scripts). The
  real override path is verified manually on hardware.

## Why file-based overrides are ignored on Apple Silicon

On Intel Macs, custom EDID overrides were commonly installed as plists under
`/Library/Displays/Contents/Resources/Overrides`. On Apple Silicon, macOS
manages external displays through DCP services and ignores those file-based
override plists. This project therefore does not write or rely on them; it
injects the EDID directly into the display's DCP service at runtime with
`IOAVServiceSetVirtualEDIDMode`.

## LaunchAgent versus the hardware fix

The runtime override lives only in the DCP service for the current connection.
Rebooting or reconnecting the adapter drops it, and macOS falls back to the
generic display. The LaunchAgent is a workaround: it reapplies the EDID at load
and every 10 seconds so the override returns automatically.

It does not fix the underlying adapter behavior. With the `cHDMIb` adapter the
adapter only offers 50/60 Hz modes even with the correct EDID, so the
1920x1080 at 120/144/240 Hz modes declared by the EDID are not reachable
through it. The permanent fix is to avoid the adapter's EDID problem
altogether: connect the VG258QM (which has DisplayPort 1.2) through
USB-C to DisplayPort, or use a Mac with built-in HDMI. The LaunchAgent exists
for setups that must keep using the USB-C to HDMI adapter.
