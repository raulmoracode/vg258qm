# Contributing

Thanks for your interest in improving this project. Bug reports, documentation
fixes, code changes and validated EDIDs for other monitors are all welcome.

## Where to discuss

- Use [GitHub issues](https://github.com/raulmoracode/vg258qm/issues) for bug
  reports, questions and ideas. Search existing issues first.
- For non-trivial changes, open an issue before writing code so the approach
  can be agreed on first. Small fixes and documentation corrections can go
  straight to a pull request.
- Do not report security vulnerabilities in public issues. Follow
  [SECURITY.md](SECURITY.md) instead.
- All participation is covered by [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## Development setup

You need macOS on Apple Silicon, the Xcode Command Line Tools (`clang` and the
macOS SDK frameworks), `python3` and `bash` for the tests. There are no
third-party dependencies, no package install step and no network access.

```sh
make build   # builds bin/force_edid, bin/edid_probe and bin/list_modes
make test    # runs tests/test_edid.py and bash -n on the scripts
```

`bin/` is gitignored; build it locally whenever you need it.

Other Makefile targets:

| Target | What it does |
| --- | --- |
| `make check` | Alias for `make test`. |
| `make probe` | Runs `bin/edid_probe` to show DCP services and their EDIDs. |
| `make modes` | Runs `bin/list_modes` to list displays and reported modes. |
| `make apply` | Applies `edid/vg258qm_edid.bin` to external displays with an unreadable or invalid EDID. |
| `make dry-run` | Shows what `make apply` would do without changing anything. |
| `make reset` | Resets external displays to their original EDID. |
| `make install-agent` | Installs and loads the user LaunchAgent. |
| `make uninstall-agent` | Unloads and removes the user LaunchAgent. |
| `make clean` | Removes `bin/`. |

None of these targets need `sudo`. `apply`, `reset`, `probe`, `modes` and the
LaunchAgent targets act on the displays currently connected to your Mac.

## Branches and commits

Do not commit directly to `main`. Work on a branch and open a pull request
against `main`.

Branch names use a prefix followed by a short slug:

- In the full flow (issue first): `<prefix>/<number>-<slug>`, for example
  `fix/12-reject-bad-checksum`.
- Without an issue: `<prefix>/<slug>`, for example `docs/launchagent-notes`.

Keep one logical change per branch.

| Prefix | Use for |
| --- | --- |
| `feat/` | New functionality. |
| `fix/` | Bug fixes. |
| `bugfix/` | Bug fixes when distinguished from `fix/`. |
| `hotfix/` | Urgent fixes to released work. |
| `chore/` | Maintenance that is not a feature or fix. |
| `refactor/` | Code restructuring with no intended behavior change. |
| `docs/` | Documentation only. |
| `test/` | Tests only. |
| `style/` | Formatting or style changes with no behavior change. |
| `perf/` | Performance improvements. |
| `build/` | Build system or Makefile changes. |
| `ci/` | CI workflow changes. |
| `revert/` | Reverting earlier work. |
| `release/` | Release preparation. |
| `spike/` | Time-boxed investigation. |
| `experiment/` | Experimental work not intended to merge as-is. |

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/)
using the same prefix as the branch, for example:

```text
fix(force_edid): reject EDID with a bad extension checksum
docs: describe LaunchAgent log location
```

Use an imperative subject, keep the first line short, and explain what changed
and why in the body when it is not obvious. Reference the issue when one
exists.

## Checks before opening a pull request

Run these locally before proposing a pull request:

```sh
make build
make test
```

CI (`.github/workflows/ci.yml`) runs the same two commands for pushes to `main`
and for same-repository pull requests. It uses GitHub-hosted `macos-latest` by
default, or the labels in the repository variable `CI_RUNNER_LABELS` when set
(the main repository uses a self-hosted macOS runner). Fork pull requests are
skipped. A pull request should pass CI before it is merged.

### Hardware limitations in CI

CI cannot run the actual EDID override. Applying or resetting an EDID requires
a physical external display and the macOS DCP display service, which GitHub's
runners do not have. CI only builds the tools and runs the bundled EDID checks,
the `force_edid` invalid-input check and shell syntax checks.

If your change affects the override, the probe, mode listing or the
LaunchAgent, test it on real hardware and describe what you ran in the pull
request:

- macOS version and build, Mac model.
- Monitor make/model and adapter or cable path.
- Output of `make probe`, `make modes` and `make dry-run` before and after, and
  `make apply` or `make reset` where relevant.
- Whether the LaunchAgent was installed.

Only claim hardware results you actually observed. If you could not test a
combination, say so.

## Labels

Issues and pull requests use the catalog labels, with three prefixes:

- `type:` — exactly one type: `type:feat`, `type:fix`, `type:bugfix`,
  `type:hotfix`, `type:refactor`, `type:chore`, `type:docs`, `type:test`,
  `type:style`, `type:perf`, `type:build`, `type:ci`, `type:revert`,
  `type:release`, `type:spike` or `type:experiment`. The issue title prefix
  after the colon matches it (`feat:` becomes `type:feat`).
- `area:` — zero to two areas. This repository currently uses `area:api` for
  the CLI and Makefile contract and `area:configuration` for the LaunchAgent
  and EDID configuration.
- `risk:` — pull requests only: `risk:consequential` for level 2 and
  `risk:sensitive` for level 3 (for example changes that affect display state
  or private Apple APIs).

Marks (`breaking-change`, `needs-migration`, `ai-assisted`) are applied only
when their evidence rules apply. The maintainer applies and adjusts labels
during triage. You do not need label permissions to contribute.

## Contributing EDIDs for other monitors

The repository currently bundles only the VG258QM EDID
(`edid/vg258qm_edid.bin`). EDIDs for other monitors are welcome, provided
they meet the same bar as the bundled one:

- **Format:** a 128-byte base EDID or a 256-byte EDID (base block plus one
  extension), as a binary `.bin` file. A matching `.hex` dump alongside it is
  preferred.
- **Valid:** the base block checksum and, for 256-byte files, the extension
  checksum must sum to 0 mod 256. Vendor and product IDs must be non-zero.
  `force_edid` rejects files that fail these checks.
- **Provenance:** state where the EDID came from: monitor model, connection
  path and adapter, macOS version, and how it was dumped (for example from a
  working connection or from the manufacturer's documentation). Say whether it
  is a raw dump or was edited, and what was edited.
- **No personal data:** real EDID dumps often contain a serial-number
  descriptor (the bundled VG258QM file includes the monitor's serial number).
  Check your dump for serial numbers or anything else you do not want
  published. If you redact or change bytes, recompute the affected block
  checksum and say so.
- **Tests:** add or extend checks in `tests/test_edid.py` for the vendor,
  product, name and expected timings of the new EDID.

Open an issue first if you want to discuss an EDID before preparing a pull
request. Do not include an EDID dump from a monitor you do not own or have
permission to share.

## Documentation

Update the documentation in the same pull request as the change it describes:

- [README.md](README.md) for user-facing behavior, targets and limitations.
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for symptoms and fixes.
- [ARCHITECTURE.md](ARCHITECTURE.md) for components, state and constraints.
- [CHANGELOG.md](CHANGELOG.md) under `## [Unreleased]` for notable changes.

Keep facts consistent across files. If a behavior, default, path or limitation
changes, update every place that states it.

## Code style

- The tools are Objective-C using C, Foundation, IOKit and CoreGraphics, built
  with ARC, `-Wall -Wextra` and `-Wno-deprecated-declarations`. Keep the build
  free of new warnings.
- Follow `.editorconfig`: UTF-8, LF line endings, final newline, no trailing
  whitespace, 4-space indentation for source files, 2-space indentation for
  Markdown, YAML and shell scripts, and tabs in the Makefile.
- Match the existing style of each file. Each tool is a standalone `.m` file
  with `main` and static helpers; keep them self-contained unless sharing code
  is clearly warranted.
- Do not add third-party dependencies, network access, telemetry, `sudo` or
  writes outside the user's home directory and the runtime display state.
- Keep changes focused. Do not reformat or refactor unrelated code in the same
  pull request.

## Review

The maintainer reviews pull requests on a best-effort basis. Expect questions
about motivation, hardware testing and edge cases. Address review comments or
explain why you disagree; the maintainer merges accepted changes.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).
