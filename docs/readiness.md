# Check an existing workstation

Run these optional checks from a trusted Deck checkout. Exit 0 means the selected checks passed, 1 means review, 2 means incorrect usage and 3 means at least one result was unavailable. Inspect each row even on exit 3. The tools never install software, restart apps or change login settings.

## Before an agent task

```sh
./tools/readiness.py agents --skill shared:omarchy --tool git --tool node --gui --json
```

Repeat `--skill` with `shared:NAME`, `codex:NAME`, `claude:NAME` or `pi:NAME`. The check follows links to the selected `skills/NAME/SKILL.md` and tests readability. It honors active Codex, Claude and Pi home overrides. It never reads or runs the skill. A readable file does not prove a running session loaded it. Check [shared instruction links](doctor.md#agent-instructions) separately.

`--tool` checks this process's PATH without starting the program. The report also lists missing Deck launchers. `--gui` checks the system tools, browser and user manager used by the [isolated tests](isolated-gui.md). Try the actual test to verify rendering.

On applicable hardware, `--gpu` runs the system Vulkan summary without a display and counts integrated or discrete GPUs. An application can still use software rendering. `--battery` compares full capacity with design capacity for system batteries. Below 80% suggests review. Missing hardware data is unavailable.

## Before a restart

```sh
./tools/readiness.py restart --app ghostty --app zed-editor --json
```

- Compare the running kernel with installed module trees containing a package name and kernel image. Another installed flavour alone is normal. A missing match deserves review before rebooting. This does not verify the bootloader selection.
- Check `jobs.running` with [the job list](jobs.md). Inspect [pending maintenance](doctor.md#maintenance-history) separately. These checks cover Deck's own records only.
- `--app` checks an exact Linux process name for your own processes whose executable was replaced. It cannot see unsaved work, changed libraries or every app update. A calling kit can pass a known policy observation with `--policy loaded|restart|stopped|unknown`.

Save your work and review active sessions before restarting. At the next login, check the kernel and applications again. Verify each outstanding step before marking it complete.
