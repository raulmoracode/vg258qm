# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Runtime EDID override tool `bin/force_edid` (`src/force_edid.m`) using the
  private `IOAVServiceSetVirtualEDIDMode` API. Supports applying an EDID,
  `--reset`, `--dry-run` and `--help`, validates 128/256-byte EDIDs (block
  checksums and non-zero vendor/product), and only applies to external
  displays whose EDID is unreadable or invalid.
- Diagnostic tools `bin/edid_probe` (`src/edid_probe.m`) to inspect external
  `DCPAVServiceProxy` services and their EDIDs, and `bin/list_modes`
  (`src/list_modes.m`) to list online displays and the modes CoreGraphics
  reports for them.
- Bundled 256-byte EDID for the ASUS TUF Gaming VG258QM in
  `edid/vg258qm_edid.bin`, with a hex dump in `edid/vg258qm_edid.hex`.
- User LaunchAgent scripts `scripts/install_launchagent.sh` and
  `scripts/uninstall_launchagent.sh`, which install and remove
  `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist` and reapply
  the EDID at load and every 10 seconds.
- `Makefile` targets: `build`, `test`, `check`, `probe`, `modes`, `apply`,
  `dry-run`, `reset`, `install-agent`, `uninstall-agent` and `clean`.
- Tests in `tests/test_edid.py` validating the bundled EDID and `force_edid`
  argument handling, plus `bash -n` syntax checks for the scripts via
  `make test`.
- CI workflow `.github/workflows/ci.yml` running `make build` and `make test`
  for pushes to `main` and same-repository pull requests on `macos-latest` by
  default, or on a self-hosted runner when the `CI_RUNNER_LABELS` repository
  variable is set. Fork pull requests are skipped.
- Documentation: `README.md`, `ARCHITECTURE.md`, `CONTRIBUTING.md`,
  `SECURITY.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, `docs/DIAGNOSIS.md`,
  `docs/HOW-IT-WORKS.md`, `docs/TROUBLESHOOTING.md` and `AGENTS.md`.
- Repository meta files: MIT `LICENSE` and `.github/CODEOWNERS`.
