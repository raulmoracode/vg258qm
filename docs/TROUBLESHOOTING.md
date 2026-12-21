# Troubleshooting

A practical guide to the most common problems. All commands are run from the repository root. To understand the mechanism, see [`HOW-IT-WORKS.md`](HOW-IT-WORKS.md); for the diagnosis of the original case, see [`DIAGNOSIS.md`](DIAGNOSIS.md).

## Build fails / clang missing

**Symptom:** `make build` fails with `clang: command not found` or an `xcrun` error such as `invalid active developer path`.

**Cause:** the Xcode Command Line Tools are missing; they provide `clang` and the required frameworks (`Foundation`, `IOKit`, `CoreGraphics`).

**Fix:**

```bash
xcode-select --install
clang --version
make build
```

If `clang --version` still fails after installing, check the active path with `xcode-select -p`. `make build` should create `bin/force_edid`, `bin/edid_probe` and `bin/list_modes`.

## Invalid EDID file

**Symptom:** `force_edid` exits with code `1` and prints one of these messages:

```text
Cannot read EDID file: <path>
Invalid EDID file (need 128/256 bytes with valid checksums and non-zero vendor/product)
```

**Cause:**

- `Cannot read EDID file`: the path does not exist, is a directory or cannot be read.
- `Invalid EDID file`: the file is not 128 or 256 bytes long, its checksums are invalid, or vendor/product are zero. A common mistake is passing a `.hex` or text file instead of the binary.

**Fix:**

- Use the bundled binary: `edid/vg258qm_edid.bin` (it must be 256 bytes; check with `wc -c edid/vg258qm_edid.bin`).
- Run `make test`, which validates the bundled EDID and the rejection of an invalid EDID.
- If you use your own EDID, pass the 128- or 256-byte binary file, not its hexadecimal representation.

## "Displays updated: 0" / Display not detected

**Symptom:** `make apply` ends with `Displays updated: 0`, or `make probe` does not show the display you expect.

**Cause:** `force_edid` only acts on `DCPAVServiceProxy` services with `Location = External` whose current EDID is unreadable **or** invalid. If the display does not appear, already has a valid EDID, or the service is not being exposed, there is nothing to update. `force_edid` exits with code `0` when it updates 0 displays because every external display already has a valid EDID; it exits with code `1` if creating an `IOAVService` or applying the EDID fails. Read the output text as well as the exit code.

**What to check:**

1. Run `make probe` and look at the `DCPAVServiceProxy` services and their `Location`:

   ```bash
   make probe
   ```

   - If the display appears as `Location=External` with `IOAVServiceCopyEDID: 0x0` and a valid EDID, it is skipped on purpose. Either the override is already active (in that case the returned EDID is the 256-byte VG258QM EDID; `force_edid --dry-run` also reports the display as readable because the virtual EDID is in effect) or the monitor is connected through a direct path (DisplayPort or HDMI) where the EDID reads fine.
   - If it appears with `IOAVServiceCopyEDID: 0xe00002c9` or an all-zero EDID, `make apply` should select it.

2. Preview without changing anything:

   ```bash
   make dry-run
   ```

   With the raw failure present, it should show the affected external display, `Applying custom EDID (dry-run)` and `Dry run: nothing changed.` If the override is already active, it shows `Current EDID readable: yes` and `Skipping (already has a valid EDID)`. Run `make reset` or reconnect the monitor to see the raw failure again.

3. If the display does not appear in `make probe` as `External`:

   - Check the cable and adapter; unplug and reconnect them.
   - Try another USB-C port.
   - Try the MacBook's built-in HDMI port.
   - If you have a USB-C to DisplayPort cable or adapter, try it: it is the recommended connection.
   - Run `make probe` and `make apply` again.

4. If `make probe` prints `Cannot find DCPAVServiceProxy services (kr=0x...)`, enumerating IOKit services failed; `force_edid` exits with code `1`.

5. `force_edid` does not overwrite an EDID that reads successfully even if it is wrong: it only acts when the EDID is unreadable or invalid.

## Display still at 1280x720@50

**Symptom:** after `make apply`, the display still appears as a generic "Display" at 1280x720@50 Hz.

**What to check:**

1. Look at the `make apply` output: it must include the monitor's display, `Applying custom EDID`, `Result: 0x0` and `Displays updated: 1`. If `Result` is not `0x0` (the command exits with code `1`) or `Displays updated` is `0`, check the previous section.
2. Run `make apply` again from the repository root and wait a few seconds.
3. Check what macOS and CoreGraphics see:

   ```bash
   system_profiler SPDisplaysDataType
   make modes
   ```

   If `system_profiler` still shows the generic display, unplug and reconnect the monitor and run `make apply` again.
4. Check that you have not run `make reset` or `./bin/force_edid --reset` after applying.
5. If the monitor is connected through USB-C to DisplayPort or through the built-in HDMI port and macOS already reads its EDID, you do not need the override: `Displays updated: 0` is expected.

If none of the above works, connect the monitor through USB-C to DisplayPort or through the built-in HDMI port and, if you want to report it, open an issue with the details listed in [Where to get help](#where-to-get-help).

## Only 50/60 Hz available

**Symptom:** the monitor is now identified as `VG258QM` at 1920x1080, but `make modes` or the display settings only show 50 and 60 Hz, even though the EDID advertises 120, 144 and 240 Hz.

**Cause:** this is an expected limitation with the current USB-C to HDMI adapter (`cHDMIb`). Even though the real EDID is injected correctly, CoreGraphics only reports 1920x1080@50/60 Hz with that adapter. The override does not change that.

**Fix:** to use 120, 144 or 240 Hz (for example, for gaming) and as a permanent solution, connect the VG258QM through **USB-C to DisplayPort** (the monitor has DisplayPort 1.2) or through the MacBook's **built-in HDMI port**. In that setup macOS reads the EDID directly and the override is not needed; you can undo it with:

```bash
make uninstall-agent
make reset
```

## Fails again after unplugging/rebooting

**Symptom:** after rebooting the Mac or unplugging and reconnecting the monitor or adapter, the display goes back to the generic 1280x720@50 Hz.

**Cause:** the override is runtime-only. It is lost on reboot, on reconnect and on `make reset`. This is expected behavior.

**Fix:**

- To reapply it once: `make apply`.
- To have it reapplied automatically: `make install-agent`.
- After reconnecting the monitor, wait about 10 seconds (the LaunchAgent interval) before assuming the agent failed.

To check the LaunchAgent:

```bash
launchctl print "gui/$(id -u)/com.raulmoracode.vg258qm-edid"
cat ~/Library/Logs/com.raulmoracode.vg258qm-edid.log
```

The log only receives errors (`stderr`); normal output is discarded, so an empty log is normal. If the agent does not appear in `launchctl print`, see the next section.

## LaunchAgent does not start

**Symptom:** the agent does not reapply the EDID, `launchctl print` does not find it, or the log shows errors.

**Fix:**

1. Reinstall it; the script regenerates the plist with the repository's current path and runs `bootout`/`bootstrap` again:

   ```bash
   make install-agent
   ```

2. Check that the plist exists and is valid:

   ```bash
   ls -l ~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist
   plutil -lint ~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist
   ```

3. Check that the repository has not moved. The plist stores absolute paths to `bin/force_edid` and `edid/vg258qm_edid.bin`; if you moved the repository, run `make install-agent` again.

4. Reload the agent manually in your GUI domain:

   ```bash
   launchctl bootout "gui/$(id -u)/com.raulmoracode.vg258qm-edid" 2>/dev/null || true
   launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist"
   launchctl enable "gui/$(id -u)/com.raulmoracode.vg258qm-edid"
   ```

5. Check the status and the log:

   ```bash
   launchctl print "gui/$(id -u)/com.raulmoracode.vg258qm-edid"
   cat ~/Library/Logs/com.raulmoracode.vg258qm-edid.log
   ```

6. Run the binary by hand to see whether the failure is in `force_edid` rather than in the agent:

   ```bash
   ./bin/force_edid edid/vg258qm_edid.bin
   ```

   If this works but the agent does not, check that the plist points to the right path and that `bin/force_edid` is executable.

7. The agent lives in `gui/$(id -u)`: it needs a logged-in graphical session. If you installed it from a session without a GUI, `bootstrap` may fail; run `make install-agent` from your desktop session.

## I want to undo it

To remove persistence and restore the original EDID:

```bash
make uninstall-agent
make reset
```

- `make uninstall-agent` stops the LaunchAgent and deletes `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist`.
- `make reset` (or `./bin/force_edid --reset`) restores the original EDID on external displays.
- Do it in that order: if you run `make reset` while the agent is still active, the agent will reapply the EDID within a few seconds.
- To preview the reset without changing anything: `./bin/force_edid --reset --dry-run`.
- Unplugging and reconnecting the monitor or rebooting the Mac also clears the runtime override.
- `make clean` only deletes `bin/`; it does not touch the LaunchAgent or the active override.

## Another display with the same problem

`force_edid` works for any monitor that shows the same failure (EDID unreadable or invalid on an external display), but it needs **that monitor's** EDID:

```bash
./bin/force_edid /path/to/my_edid.bin --dry-run
./bin/force_edid /path/to/my_edid.bin
```

- The file must be a 128- or 256-byte binary EDID with valid checksums and non-zero vendor/product.
- Do not use `edid/vg258qm_edid.bin` for other monitors.
- The tool does not check the model: it applies the given EDID to **all** external displays with an unreadable or invalid EDID. If several external displays are in that state, disconnect the ones you do not want to touch before applying.
- The LaunchAgent installed by `make install-agent` is hardcoded to `edid/vg258qm_edid.bin`. For another monitor you would have to run `force_edid` manually or create your own LaunchAgent; there is no `make` target for that.
- To return to the original EDID: `./bin/force_edid --reset`.

## After a macOS update

**Symptom:** after a macOS update, `force_edid` fails or `make apply` ends with a `Result` other than `0x0` / `Displays updated: 0`.

**Cause:** `force_edid` uses private, undocumented Apple functions (`IOAVServiceSetVirtualEDIDMode` and friends). A macOS update may change them or change DCP behavior. It has only been tested on macOS 27.2.1 (26B131).

**What to do:**

```bash
make clean
make build
make test
make probe
make dry-run
make apply
```

- If `make apply` fails, check the repository issues to see whether someone has reported the change.
- The alternative that does not depend on the private API is to connect the monitor through USB-C to DisplayPort or through the built-in HDMI port.
- If you had the LaunchAgent installed, reapply the EDID manually to confirm it works before relying on the agent; the agent log will capture errors if it stops working.

## Security/permissions

- **No `sudo` or administrator permissions.** Everything runs as your user.
- **Where it writes:** the LaunchAgent only creates `~/Library/LaunchAgents/com.raulmoracode.vg258qm-edid.plist` and the log `~/Library/Logs/com.raulmoracode.vg258qm-edid.log`. `make build` writes to `bin/` inside the repository.
- **Private API:** `force_edid` uses private IOKit functions (`IOAVServiceSetVirtualEDIDMode`) to talk to the DCP. That is why it works, and also its main compatibility risk.
- **No network, no telemetry:** the tools make no network connections, collect no data and do not modify monitor or adapter firmware.
- **Auditable code:** `force_edid` is in [`src/force_edid.m`](../src/force_edid.m) (under 200 lines).
- **To undo it:** `make uninstall-agent` and `make reset`.

## Where to get help

- **Bugs and questions:** open an issue at <https://github.com/raulmoracode/vg258qm/issues>.
- **Security vulnerabilities:** do not open a public issue; use GitHub's private security advisories at <https://github.com/raulmoracode/vg258qm/security/advisories/new>.

When opening an issue, include:

- Mac model (for example, MacBook Pro M5) and exact macOS version.
- Adapter or cable used and port (USB-C, built-in HDMI, USB-C to DisplayPort).
- Output of `make probe`, `make dry-run` and `make modes`.
- Which step fails and what message appears.

Review the text before posting: do not include the Mac's hardware serial number, tokens or other personal data. The output of `make probe` may show the monitor EDID (which includes its serial string) and data from other connected displays; remove anything you do not want to share.
