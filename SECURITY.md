# Security Policy

## Supported Versions

This project has not shipped a release yet. Only the latest commit on `main` is
supported. Security fixes target `main`.

Reports are reviewed on a best-effort basis by the maintainer. There is no
guaranteed response time.

## Reporting a Vulnerability

Do not report security vulnerabilities in a public issue, pull request,
discussion or review comment.

Report them privately through GitHub Security Advisories:

<https://github.com/raulmoracode/vg258qm/security/advisories/new>

If you are unsure whether something is a security issue, report it privately
first.

### What to include

- macOS version and build number, and Mac model (for example, MacBook Pro
  M5 Pro, Mac17,9).
- The display connection: adapter and monitor make/model, and which port each
  is connected to.
- Steps to reproduce, expected behavior and actual behavior.
- Relevant command output and exit codes from `make probe`, `make modes`,
  `make dry-run` or `make apply`.
- Whether the LaunchAgent is installed (`make install-agent`), and relevant
  lines from `~/Library/Logs/com.raulmoracode.vg258qm-edid.log`.
- Any other context that helps explain the impact.

### What not to include

- Secrets, passwords, API keys, tokens or other credentials.
- Personal data such as your name, address, email address, username, hostname
  or account identifiers.
- Serial numbers or other identifying details you do not want to share. Remove
  or redact them from logs and EDID dumps before posting.

## Scope

In scope:

- The local command-line tools built from this repository (`src/force_edid.m`,
  `src/edid_probe.m`, `src/list_modes.m`), including EDID file parsing and
  validation.
- The LaunchAgent scripts (`scripts/install_launchagent.sh`,
  `scripts/uninstall_launchagent.sh`) and the generated user LaunchAgent.
- The bundled EDID data and test suite.

Security-relevant properties of the project:

- Everything runs as the logged-in user. There is no privileged helper and no
  `sudo` requirement.
- The tools call private Apple `IOAVService` APIs and inspect IOKit services
  local to the machine. These APIs may change or break with future macOS
  versions.
- There is no network service, no listening port, no telemetry and no
  credential storage.

Out of scope:

- Vulnerabilities in macOS, Apple frameworks or the private `IOAVService` API
  itself. Report those to Apple.
- Bugs in third-party adapters, monitors or their firmware. Report those to the
  manufacturer.
- Display detection problems that have no security impact. Open a regular
  issue for those instead.

See [CONTRIBUTING.md](CONTRIBUTING.md) for how the project is developed.
