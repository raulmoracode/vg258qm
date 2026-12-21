# vg258qm

On a MacBook Pro M5, macOS did not recognize the EDID of the **ASUS TUF Gaming VG258QM** connected through a USB-C to HDMI adapter: it showed up as a generic "Display" at 1280x720@50 Hz. This repository fixes it by recovering the monitor's real EDID and injecting it at runtime, so macOS identifies the monitor as `VG258QM` and uses it at 1920x1080@60 Hz.

[Technical diagnosis](docs/DIAGNOSIS.md) · [How it works](docs/HOW-IT-WORKS.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)

## What is this?

`vg258qm` is a small tool for macOS on Apple Silicon. It contains:

- The real 256-byte VG258QM EDID in [`edid/vg258qm_edid.bin`](edid/vg258qm_edid.bin) and its hex dump in [`edid/vg258qm_edid.hex`](edid/vg258qm_edid.hex).
- `force_edid`, a utility that injects that EDID into the DCP service of external displays whose EDID cannot be read or is invalid, using the private `IOAVServiceSetVirtualEDIDMode` API.
- `edid_probe` and `list_modes`, two diagnostic utilities that show which EDID each external display exposes and which modes CoreGraphics offers.
- Scripts to install a user LaunchAgent that reapplies the EDID automatically.
- Tests and technical documentation.

This is a **runtime workaround**, not a driver or a firmware change. The recommended permanent fix is to connect the monitor through USB-C to DisplayPort or through the MacBook's built-in HDMI port (see [Recommended permanent fix](#recommended-permanent-fix)).

## The problem

Environment where it was reproduced:

- MacBook Pro M5 (`Mac17,9`, Apple M5 Pro) running macOS 27.2.1 (build `26B131`).
- ASUS TUF Gaming VG258QM connected through a USB-C to HDMI adapter.
- Philips PHL24E1N1100A connected to the other USB-C port.

Symptoms:

- The DisplayPort link trains at HBR2 x4, but the USB-C to HDMI adapter does not deliver the monitor EDID.
- `IOAVServiceCopyEDID` returns `0xe00002c9` (`kIOReturnInternalError`).
- The DCP sees an all-zero EDID.
- macOS exposes a generic "Display" at 1280x720@50 Hz instead of the VG258QM.
- The same monitor worked on the previous laptop.

Evidence placing the failure on the adapter path rather than on the Mac or macOS:

| Evidence | What it shows |
| --- | --- |
| The adapter appears in IORegistry as a DP→HDMI branch device: `BranchDeviceID = "cHDMIb"`, `BranchIEEEOUI = 0xAD6000`. | The VG258QM hangs off an adapter that converts DP to HDMI. |
| The Philips PHL24E1N1100A, on the other USB-C port, is a direct DP sink and its EDID reads fine (`vendor 0x410c`, `product 0xc324`). | The Mac's and macOS's EDID read path works; the failure is specific to the ASUS path. |
| The MacBook's built-in HDMI port (`Port-HDMI@1`) is inactive; both monitors are on USB-C ports 1 and 2. | The failure does not come from the built-in HDMI port. |
| The real 256-byte EDID was recovered from the identifiers saved by BetterDisplay (`storedIdentifiers@Display:4`) from when the monitor was recognized. | The monitor is fine and its EDID is valid; the adapter simply does not deliver it. |

The full diagnosis, with the evidence chain and the commands used, is in [`docs/DIAGNOSIS.md`](docs/DIAGNOSIS.md).

## Quick start

### Requirements

- Apple Silicon Mac (M1–M5).
- macOS Ventura or later (tested on macOS 27.2.1, build `26B131`).
- Xcode Command Line Tools (`clang`): `xcode-select --install`.
- `python3` for the tests (included with the Command Line Tools).
- No `sudo` needed.

### Steps

Clone the repository and, from its root, run:

```bash
git clone https://github.com/raulmoracode/vg258qm.git
cd vg258qm
make build
make probe
make dry-run
make apply
system_profiler SPDisplaysDataType
```

What you should see:

- `make probe`: the VG258QM display shows `IOAVServiceCopyEDID: 0xe00002c9` and an all-zero EDID; the Philips shows its valid EDID.
- `make dry-run`: only the VG258QM display (`dcpext1`) is selected and the Philips is skipped because it already has a valid EDID. It ends with `Dry run: nothing changed.`
- `make apply`: applies the EDID to the VG258QM display, skips the Philips and ends with `Displays updated: 1`.
- `system_profiler SPDisplaysDataType`: should report `VG258QM`, `1920 x 1080` and `60.00Hz`.

Expected output of `make apply` (example; IORegistry paths are longer):

```text
Loaded EDID: 256 bytes from edid/vg258qm_edid.bin
External display: IOService:/.../dcpext0/...
  Current EDID readable: yes (result=0x0)
  Skipping (already has a valid EDID)
External display: IOService:/.../dcpext1/...
  Current EDID readable: no (result=0xe00002c9)
  Applying custom EDID
  Result: 0x0
Displays updated: 1
```

`force_edid` applies the EDID to external displays whose EDID is **unreadable or invalid**, not only to unreadable ones.

Once the override is active, the DCP exposes the injected 256-byte virtual EDID and `IOAVServiceCopyEDID` reads it back as a valid EDID. As a result, `make probe`, `make dry-run` and `make apply` report the display as readable and skip it, and the output ends with `Displays updated: 0`. That is expected while the override is in effect. After `make reset`, a reconnect or a reboot, the raw failure is back (`IOAVServiceCopyEDID: 0xe00002c9`, all-zero EDID) and `make apply` selects the display again.

Applying the override changes the display UUID (observed: `EBA6055A-EC70-4539-B041-5ADC2C087E54`), which is worth keeping in mind if you use per-display settings.

If `make probe` does not show the display or `make apply` ends with `Displays updated: 0`, see [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md).

## Persistence after unplugging or rebooting

The override is **runtime-only**. It is lost when the Mac reboots, when the monitor or adapter is unplugged and plugged back in, and when `make reset` is run. Verification confirmed that reconnecting the monitor clears the override and the display goes back to the generic 1280x720@50 Hz.

To have it reapplied automatically:

```bash
make install-agent
```

`make install-agent` runs [`scripts/install_launchagent.sh`](scripts/install_launchagent.sh), which:

- Creates `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist`.
- Loads it in the current user's `gui/$(id -u)` domain (no `sudo`).
- Runs `bin/force_edid edid/vg258qm_edid.bin` when loaded (`RunAtLoad`) and every 10 seconds (`StartInterval = 10`).
- Discards normal output (`stdout`) and appends errors (`stderr`) to `~/Library/Logs/com.raulmoracode.vg258qm-edid.log`.

So after a reboot or a reconnect, the EDID is reapplied within about 10 seconds at most. While the display already has a valid EDID (including the virtual EDID injected by the override), `force_edid` does nothing.

The plist stores the repository's absolute path: if you move the repository, run `make install-agent` again.

To remove persistence:

```bash
make uninstall-agent
```

`make uninstall-agent` stops the LaunchAgent and deletes the plist. If you also want to undo the current override, run `make reset` (do it after `make uninstall-agent`; otherwise the LaunchAgent would reapply it within a few seconds).

## Using other monitors or another EDID

`force_edid` is generic: it accepts any 128- or 256-byte binary EDID with valid checksums and non-zero vendor/product.

```bash
./bin/force_edid /path/to/my_edid.bin --dry-run
./bin/force_edid /path/to/my_edid.bin
```

- It only acts on external displays (`Location = External`) whose current EDID cannot be read or is not valid. Displays that already have a valid EDID are skipped.
- It does not check the monitor model: if several external displays have an unreadable or invalid EDID, the same EDID is applied to all of them.
- The EDID bundled in `edid/` is specific to the VG258QM. Do not use it for other monitors.
- The LaunchAgent installed by `make install-agent` always uses `edid/vg258qm_edid.bin`.

## How it works

On Apple Silicon, EDID override plists under `/Library/Displays` are ignored. `force_edid`:

1. Walks the `DCPAVServiceProxy` services in IORegistry and keeps only those with `Location = External`.
2. Reads the current EDID with `IOAVServiceCopyEDID`.
3. If the EDID cannot be read or is not valid, it injects the given EDID into the display's DCP service using the private `IOAVServiceSetVirtualEDIDMode` API (mode 1). If the display already has a valid EDID, it is left untouched.
4. With `--reset`, it calls the same API in mode 0 to restore the original EDID.

After mode 1 is applied, `IOAVServiceCopyEDID` returns the virtual 256-byte EDID, which is valid; later runs (including `--dry-run` and the LaunchAgent loop) therefore treat the display as already valid and skip it. Mode 0 (`--reset`), a reconnect or a reboot clears the virtual EDID, and the raw unreadable-EDID failure returns.

Technical details: [`docs/HOW-IT-WORKS.md`](docs/HOW-IT-WORKS.md).

## Commands and Make targets

All targets are run from the repository root.

| Target | What it does | Command it runs |
| --- | --- | --- |
| `make build` | Builds the three utilities into `bin/` (also the default target). | `clang` on `src/force_edid.m`, `src/edid_probe.m` and `src/list_modes.m` |
| `make test` | Builds and runs the tests. | `python3 tests/test_edid.py` and `bash -n scripts/install_launchagent.sh scripts/uninstall_launchagent.sh` |
| `make check` | Alias of `make test`. | `make test` |
| `make probe` | Lists external displays and the EDID each one exposes. | `./bin/edid_probe` |
| `make modes` | Lists connected displays and every mode CoreGraphics reports for each one. | `./bin/list_modes` |
| `make apply` | Applies the VG258QM EDID to external displays with an unreadable or invalid EDID. | `./bin/force_edid edid/vg258qm_edid.bin` |
| `make dry-run` | Shows what `make apply` would do without changing anything. | `./bin/force_edid edid/vg258qm_edid.bin --dry-run` |
| `make reset` | Restores the original EDID on external displays. | `./bin/force_edid --reset` |
| `make install-agent` | Installs and loads the user LaunchAgent. | `./scripts/install_launchagent.sh` |
| `make uninstall-agent` | Stops and removes the LaunchAgent. | `./scripts/uninstall_launchagent.sh` |
| `make clean` | Removes `bin/`. | `rm -rf bin` |

Using `force_edid` directly:

```text
Usage:
  force_edid <edid.bin> [--dry-run]  apply EDID to external displays with unreadable or invalid EDID
  force_edid --reset [--dry-run]     restore the original EDID on external displays
  force_edid --help                  show this help
```

`--help` and `-h` print that same help. `--reset` does not accept an EDID file.

`force_edid` exit codes:

- `0`: finished without errors (including `--dry-run`, `--reset` and the 0 displays updated case when every external display already has a valid EDID).
- `1`: the EDID file could not be read, the EDID is invalid, enumerating `DCPAVServiceProxy` services failed, or creating an `IOAVService` / applying or resetting an EDID failed.
- `2`: usage error (unknown option, missing EDID, extra arguments, or `--reset` with a file).

## Repository structure

```text
.
├── Makefile                         # Build, test, apply and LaunchAgent targets
├── README.md                        # Primary documentation
├── edid/
│   ├── vg258qm_edid.bin             # Real VG258QM EDID (256 bytes)
│   └── vg258qm_edid.hex             # The same EDID in hexadecimal
├── src/
│   ├── force_edid.m                 # Applies or restores the EDID via IOAVServiceSetVirtualEDIDMode
│   ├── edid_probe.m                 # Lists external displays and their current EDID
│   └── list_modes.m                 # Lists CoreGraphics modes per display
├── scripts/
│   ├── install_launchagent.sh       # Installs and loads the user LaunchAgent
│   └── uninstall_launchagent.sh     # Stops and removes it
├── tests/
│   └── test_edid.py                 # Validates the bundled EDID and argument handling
├── docs/
│   ├── DIAGNOSIS.md                 # Technical diagnosis
│   ├── HOW-IT-WORKS.md              # How the solution works
│   └── TROUBLESHOOTING.md           # Troubleshooting
├── AGENTS.md                        # Agent/contributor quick reference
├── ARCHITECTURE.md                  # Components, state and constraints
├── CHANGELOG.md                     # Keep a Changelog (Unreleased)
├── CODE_OF_CONDUCT.md               # Contributor Covenant v2.1
├── CONTRIBUTING.md                  # Contribution workflow and checks
├── LICENSE                          # MIT license
├── SECURITY.md                      # Private vulnerability reporting
├── .github/workflows/ci.yml         # CI: make build and make test (hosted or self-hosted runner)
├── .github/CODEOWNERS               # Repository ownership
├── .editorconfig
└── .gitignore
```

`bin/` is generated by `make build`, is listed in `.gitignore` and holds the three compiled executables.

## Limitations and important notice

- **Runtime-only override.** Without the LaunchAgent it is lost on reboot, when the monitor or adapter is reconnected, and on `make reset`. With `make install-agent` it is reapplied every 10 seconds. Once the override is active, `force_edid --dry-run` reports the virtual EDID as readable because the override is in effect; `--reset`, a reconnect or a reboot brings back the raw failure (`0xe00002c9`, all-zero EDID).
- **With the current USB-C to HDMI adapter, only 50/60 Hz are available.** Although the real EDID advertises 120, 144 and 240 Hz, CoreGraphics only reports 1920x1080@50/60 Hz; this is likely an adapter limitation. For 240 Hz gaming or the permanent fix, use USB-C to DisplayPort or the built-in HDMI port.
- **Private, undocumented API.** `force_edid` uses `IOAVServiceCreateWithService`, `IOAVServiceCopyEDID` and `IOAVServiceSetVirtualEDIDMode`, which are not part of a public Apple API. It has only been tested on a MacBook Pro M5 Pro with macOS 27.2.1 (26B131) and a `cHDMIb` adapter; it may break in future macOS versions and is not verified on other Macs or adapters.
- **`/Library/Displays` plists are ignored on Apple Silicon.** That is why this tool does not use that mechanism.
- **The tool is generic, but the bundled EDID is not.** `force_edid` accepts any 128- or 256-byte EDID; the one in `edid/` is only valid for the VG258QM.
- **No root, no network, no telemetry.** It does not use `sudo`, makes no network connections, collects no data and does not modify monitor or adapter firmware.
- **How to undo it.** `make uninstall-agent` removes persistence, and `make reset` (or `./bin/force_edid --reset`) restores the current EDID. Unplugging and reconnecting or rebooting also clears the runtime override.

## Recommended permanent fix

Connect the VG258QM through **USB-C to DisplayPort** (the monitor has DisplayPort 1.2) or through the MacBook's **built-in HDMI port**. In that setup macOS reads the real EDID directly, with no DP→HDMI adapter in between, and no override is needed. It is also the recommended way to use the 120, 144 and 240 Hz modes advertised by the EDID.

If you switch to that connection, you can undo the workaround:

```bash
make uninstall-agent
make reset
```

## Troubleshooting

The practical guide is [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md). It covers, among other things:

- `make build` failing because `clang` is missing.
- `Invalid EDID file` or `Cannot read EDID file`.
- `Displays updated: 0` or the display not showing up in `make probe`.
- The display staying at 1280x720@50 Hz.
- Only 50/60 Hz showing up.
- The problem coming back after unplugging or rebooting.
- The LaunchAgent not starting or not being active.
- How to undo it or use it with another display.

## Verification and tests

Automated tests:

```bash
make test
```

`make test` builds the utilities, runs [`tests/test_edid.py`](tests/test_edid.py) and checks the syntax of both scripts with `bash -n`. The test validates:

- That the bundled EDID is 256 bytes, has the correct header and valid checksums in the base block and in the CTA-861 extension.
- Vendor `0x06b3`, product `0x2582` and name `VG258QM`.
- That the detailed timings are 1920x1080 at 60, 120, 144 and 240 Hz.
- That `force_edid` rejects an invalid EDID (128 zero bytes) with a non-zero exit code.

Results observed while developing this repository:

- `make test` passed: `EDID OK: VG258QM, vendor=0x06b3, product=0x2582, modes=[60, 120, 144, 240] Hz`, `force_edid CLI validation OK` and `bash -n` clean on both scripts.
- `./bin/force_edid edid/vg258qm_edid.bin --dry-run` selected only the failing external display (`dcpext1`) and skipped the Philips.
- After applying the EDID (`make apply`), `system_profiler SPDisplaysDataType` reported `VG258QM`, `1920 x 1080`, `60.00Hz`; `IOAVServiceCopyEDID` then returned the 256-byte EDID, and the display UUID changed to `EBA6055A-EC70-4539-B041-5ADC2C087E54`.
- `./bin/force_edid --reset` restored the generic `1280x720@50 Hz`; applying again restored `VG258QM 1920x1080@60`.
- Reconnecting the monitor cleared the override (it is runtime-only), which is the reason the LaunchAgent exists.

Continuous integration: [`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs `make build` and `make test` for pushes to `main` and same-repository pull requests, with `contents: read` permission. It uses GitHub-hosted `macos-latest` by default, or the runner labels in the repository variable `CI_RUNNER_LABELS` when set (the main repository uses a self-hosted macOS runner). Fork pull requests are skipped. The actual override cannot be exercised in CI because it needs the physical display and the DCP service.

## Contributing, security and conduct

- How to contribute: [`CONTRIBUTING.md`](CONTRIBUTING.md).
- How to report vulnerabilities: [`SECURITY.md`](SECURITY.md). For vulnerabilities, use GitHub's private security advisories at <https://github.com/raulmoracode/vg258qm/security/advisories/new> instead of opening a public issue.
- Code of conduct: [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
- Issues and questions: <https://github.com/raulmoracode/vg258qm/issues>.

## License

MIT. Copyright (c) 2026 Raúl Mora ([@raulmoracode](https://github.com/raulmoracode)). See [`LICENSE`](LICENSE).
