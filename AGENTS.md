# AGENTS.md

## What this repository is

`vg258qm` is a small macOS Apple Silicon toolkit that fixes EDID recognition
for an ASUS TUF Gaming VG258QM connected through a USB-C to HDMI adapter. It
injects the real 256-byte VG258QM EDID into the failing display's DCP service
at runtime through the private `IOAVServiceSetVirtualEDIDMode` API.

Read [README.md](README.md) for the problem and usage,
[ARCHITECTURE.md](ARCHITECTURE.md) for components and constraints,
[docs/DIAGNOSIS.md](docs/DIAGNOSIS.md) for the evidence,
[docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) for the mechanism, and
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for symptoms and fixes.

## Build and test

Run these commands from the repository root:

- `make build` — compiles `bin/force_edid`, `bin/edid_probe` and
  `bin/list_modes` with `clang` into the gitignored `bin/` directory.
- `make test` — builds, validates `edid/vg258qm_edid.bin` and CLI argument
  handling with `python3 tests/test_edid.py`, and runs `bash -n` on both
  scripts.
- `make dry-run`, `make probe`, `make modes` — safe diagnostics; they do not
  change display state.
- `make apply`, `make reset` — change live display state; they need a
  connected external display and an Apple Silicon Mac.
- `make install-agent`, `make uninstall-agent` — manage the user LaunchAgent
  `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist`.

No `sudo`, no network, no third-party dependencies. Requirements: macOS on
Apple Silicon, Xcode Command Line Tools (`clang`), `python3` and `bash`.

## Constraints

- `edid/vg258qm_edid.bin` is real monitor data. Do not edit it without
  updating `edid/vg258qm_edid.hex` and `tests/test_edid.py`. It includes the
  monitor serial string `MCLMQS111851`.
- `force_edid` applies only to external displays whose EDID is unreadable or
  invalid; valid displays are skipped. `--reset` acts on every external
  display. The monitor model is not checked.
- `IOAVServiceSetVirtualEDIDMode` is a private, undocumented Apple API. Keep
  the tools self-contained and do not add dependencies.
- The override is runtime-only and is lost on reboot, reconnect or `--reset`.
  The LaunchAgent reapplies it at load and every 10 seconds. Its plist embeds
  absolute repository paths, so reinstalling is required after moving the
  checkout.
- CI runs on GitHub-hosted `macos-latest` by default, or on the runner labels in
  the repository variable `CI_RUNNER_LABELS` when set (the main repository uses
  a self-hosted macOS runner). Fork pull requests are skipped. CI can only build
  and run the non-hardware tests; the actual override must be verified on real
  hardware and described in the pull request.
- Follow `.editorconfig`. Never commit to `main`; use the branch, commit,
  check and label rules in [CONTRIBUTING.md](CONTRIBUTING.md). Report
  vulnerabilities privately as described in [SECURITY.md](SECURITY.md).
  Community expectations are in [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
- `bin/` and `.opencode/` are gitignored. Do not commit build artifacts or
  local editor configuration.
