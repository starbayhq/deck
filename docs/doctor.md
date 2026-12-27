# Check a running workstation

If the desktop feels slow or an agent lost a build, run the doctor as the signed-in user. It works without a Flight Kit and never needs sudo. For setup, use [the install check](installation.md) separately.

```sh
./doctor.sh
./doctor.sh --slice app.slice --tool node --tool pnpm --json
./doctor.sh --storage "$HOME/.cache" --usage
./doctor.sh --share
```

By default this checks local state once. It sends a ping to the Omarchy shell and leaves processes, services, files and settings alone. It never uploads a report. It uses the system Python 3 and the standard utilities on Omarchy.

## Read the results

| Check | What to look for |
| --- | --- |
| Memory | Below 10% available RAM or free swap, or at least 10% of the last minute with some work stalled for memory. Reduce build parallelism and check again. |
| OOM | Matching kernel and systemd-oomd kill reports in the last seven days of available system logs. A historical event can keep this yellow after recovery. The count stops at 100 and can include jobs with their own limits. |
| Storage | Less than 10% available to you on the filesystem containing the root, home, temporary or requested directory. Several rows can share a filesystem. A RAM-backed temporary directory uses memory as it fills. |
| Jobs | Possible leftover builds or development servers. The doctor checks process names for jobs you own that are at least a day old, with PID 1 or systemd as parent, outside an ordinary service. Generic names such as `ruby` and `MainThread` can match unrelated work. Check the job before stopping anything. |
| Services | Failed user services. Inspect `systemctl --user --failed` locally. |
| Shell | The running shell should answer `omarchy shell shell ping` with `ok`. Check the active session first. |
| Tool | The current PATH should contain Git, jq, Python 3 and any requested tools. A shell and an agent can have different paths. The check never launches these tools to test them. A shim alone cannot confirm a working runtime. |
| Slice | A requested user slice warns when its estimated working set reaches 90% of its hard cap or crosses its throttle threshold. It also warns when the threshold exceeds the cap or when unit files need a reload. |

Each of these options can be repeated.

- `--tool NAME` checks another executable by name.
- `--slice NAME.slice` reads an active systemd user slice. The effective high and maximum values include parent limits and are capped by physical RAM. The swap cap is the lowest cgroup limit along the path, or `null` if unlimited. An inactive slice gives a partial report. Run again while the app is open.
- `--storage /absolute/directory` adds a local directory under the label `storage-1`, then `storage-2` and so on. Use `--usage` to estimate disk use within those directories as well. This reads directory entries on the same filesystem, with a ten-second timeout per scan. Compare `used_bytes` across runs to check cache growth. Shared blocks can count more than once and the scan may miss separate mounts.

## Keep reports private

Use `--json` for local measurements. The report includes the requested tool and unit names. **Use `--share` for a reduced JSON report.** It keeps only the overall status and each check's type and status, in order. Review it before sharing. Neither mode includes command lines, journal text, private paths or failed service names. Local warnings include a `guide` pointing to an offline section below. For example, `./doctor.sh --guide oom` prints the relevant section without running any checks.

| Exit | Status | Meaning |
| --- | --- | --- |
| 0 | `ok` | All requested checks passed. |
| 1 | `warning` | Review the affected rows. |
| 2 | Usage | Correct the options. |
| 3 | `partial` | At least one row is `unavailable`. Review the remaining rows, including any warnings. |

The JSON fields are `status` and `checks`. Each row has a `name` and `status`. Local rows also include `detail`, an optional `subject` and available measurements. Memory, filesystem and slice sizes are in bytes. Only an explicit `--save-baseline` writes doctor state.

## Compare checks

Run once and inspect warnings first. To keep the current state for comparison, repeat the command with `--save-baseline`. This replaces the baseline for that selection, including any known warnings. A partial report leaves the old baseline alone. After the update, login or reboot, use the same options with `--compare`.

```sh
./doctor.sh --save-baseline
./doctor.sh --compare
./doctor.sh --since-baseline --json
./doctor.sh --since-boot
```

Look at `change` and `previous`. A fresh warning or another incident in an already yellow journal row is `new`. A warning that cleared is `resolved`. Memory and slice checks also flag a new threshold crossing and report `improved` if only some issues clear. A slice can show `activity` when counters increased or reset without a change in health. Other rows are `unchanged`, `added` or `unverified`. The exit code reflects current health, including existing warnings. Routine fluctuations in free RAM and disk usage are ignored.

Both `--compare` and `--since-baseline` show [slice counter changes](#memory-and-freezes). Use `--compare` for changes across all checks, including [the selected executables](#missing-tools). Use `--since-baseline` to limit journal checks to incidents since the start of the saved default-window check. Keep the selection identical, including the order of tools, slices and directories, `--usage` and any agent options. A `--since-boot` baseline is separate. Missing or unusable state reports a partial check. Save and compare are local and cannot be combined with `--share`.

Baselines live in the private `$XDG_STATE_HOME/starbay-deck/doctor` directory (normally under `~/.local/state`). Each contains timestamps, hashed check identifiers, statuses, warning categories, agent types to recheck, available slice counters and fingerprints of slices, selected executables and alternate agent homes. Paths, file contents and command output stay out. Older baselines still work. Save a new one to start comparing any missing counters or fingerprints. Removing a baseline loses only that comparison point.

A caller can add a result with `--observation NAME=STATUS` for each short, public label. Use `ok`, `warning` or `unavailable`. Deck records the status on trust and never runs kit code.

## Maintenance history

Keep a local log for changes you review. Use a short, non-sensitive step name. For example, around a theme change run the first command before applying. Use the second after checking the result. The last two commands only read.

```sh
./tools/maintenance.py theme started
./tools/maintenance.py theme verified
./tools/maintenance.py
./tools/maintenance.py --json
```

Each entry contains UTC time, step and state in `maintenance.json` beside the baselines. Review `pending` before doing more work. A `started` entry without a result can mean an active or interrupted step. Check first. A second start for the same open step is refused. Record `applied` while verification is outstanding, `pending-restart` or `pending-reboot` when needed, or `failed` or `stopped` after a problem. Mark a completed decision `verified`, `kept`, `skipped` or `undone` to clear it from pending. Order in the file determines the latest state.

This is a manual log. It never applies, restarts, resumes or authorizes anything. Use the relevant [recovery record](installation.md#interruptions-and-removal) and a fresh preview before undo. Deleting the log loses your notes and leaves those records intact.

## Memory and freezes

For each slice, `current_bytes` and `peak_bytes` include file cache. The doctor subtracts inactive file cache from current use to estimate `working_set_bytes`. If the cache reading is missing or inconsistent, the estimate is `null` and warnings use raw usage. The kernel still counts cache toward limits. Check for actual stalls and kills separately.

To measure a job, save a baseline with `--slice NAME.slice` before starting it. Repeat with `--compare` afterwards. `counters` holds lifetime totals for the slice and its descendants. `counter_delta` shows the increase since the baseline. Avoid adding a parent and child together.

- `high` counts throttling events. `some_us` and `full_us` measure time in microseconds when some or all runnable work stalled for memory. These increases are informational.
- New `max` events (hitting the hard limit), `oom` events or `oom_kill` events trigger a warning. Hitting a limit can cause reclaim without a kill.
- `counter_state` is `partial` when readings are missing. A reboot, recreated slice or decreasing counter gives `reset` and no delta. Save a new baseline for that slice.

Check `./doctor.sh --since-boot` first. For a seven-day view use the default. `oom` separates system-wide kernel kills, limits on a group of processes (cgroup) and systemd-oomd kills. Check the affected group’s budget before changing a machine-wide limit. A kernel victim under a requested slice can appear under its parents too. If a slice lookup fails, the row shows `unavailable` and keeps the confirmed kill counts and any other slice results.

`stalls` counts kernel blocked-task reports, which can involve storage or drivers. `pressure` counts logged memory and swap alerts and zero-free-swap messages, including systems with swap disabled. Compare with the live `memory` row. Multiple records can refer to one freeze. Retention, access and message wording limit coverage. Counts cap at 100. `latest_us` is the latest matching Unix timestamp in microseconds when available. For heavy builds, lower the worker count or [set a budget](#limit-a-foreground-job).

## Crashes after reboot

Use `./doctor.sh --crashes --json` to include the previous boot's kernel journal and saved kernel records in systemd's pstore directory. These two extra checks have their own time ranges, independent of the journal window. Include the same flag when saving and comparing a baseline.

The first row counts matching records per category (up to 100), the second counts saved files. A single event can appear several times. Look for kernel failures, GPU hangs, hardware error reports and driver or watchdog messages. `current_kernel_matches` counts affected files mentioning the running kernel version. Old records can survive several reboots. A match is a lead to investigate. An empty search cannot rule out a crash. Missing access or an absent previous journal gives an unavailable row. No raw messages, filenames or machine identifiers appear in the report.

## Workspace storage

From Deck, specify trusted Git checkout roots in the order you want to inspect them. Include a worktree directory to measure it as a whole. Select an individual linked worktree as another root to measure it separately.

```sh
./tools/workspace.py --cache "$HOME/.cache" --worktrees "$worktrees" --large-gib 10 --json . "$kit"
```

The helper measures allocated bytes with a ten-second limit per directory. It flags sizes at or above the chosen GiB threshold, temporary Git packs older than a day, and different devices from the cache. It counts shared Git object directories once. A pack may still be in use. Directory sizes can overlap and shared data can count more than once. This command never removes project files.

The `limits` row checks the calling process's open-file soft limit and the user's inotify caps. The review thresholds are 65536 files, 524288 watches and 1024 instances. The helper never raises limits. Matching devices alone cannot prove that files can be shared. To try actual hard links and copy-on-write clones, add `--probe-links`. This creates and removes temporary samples in each selected directory, so use it only when writes there are appropriate.

Add `--cache-details` to see available filesystem space and allocated bytes by category. The helper groups unknown directory names into `other`. A large cache can trigger `review` with plenty of free space. `low_space` means less than 10% remains. Read the advice for a category before considering cleanup. It never runs the suggested commands or removes cache entries.

To track growth, run `./tools/workspace.py --save-cache --json .` once from Deck. This explicitly saves or replaces a private reading for that cache path in the [doctor state directory](#compare-checks). Run `./tools/workspace.py --cache-details --json .` later. Growth can be negative. A null baseline means no earlier reading exists. A scan of a busy cache is an estimate.

Exit 0 means no findings, 1 means review, 2 means invalid options and 3 means the report is partial. No paths or filenames are printed. Compare the numbered checkouts in argument order.

## Jobs and storage

Inspect the job and its owner locally before stopping anything. Compare `--storage "$HOME/.cache" --usage` with available disk space. On a RAM-backed temporary filesystem, try [private scratch space](#disk-backed-scratch-space) for large builds. Leave existing files and running jobs alone.

For work that should survive closing a terminal, [start a background job](jobs.md) with a memory budget and a deadline.

## Desktop session

In the signed-in desktop, inspect `systemctl --user --failed` and `omarchy shell shell ping`. For the optional `--volume` check, inspect `hyprctl configerrors` and [the expected shortcuts](../config/README.md) if either binding is missing or duplicated. Keep existing overrides until reviewed.

## Agent instructions

Use `./doctor.sh --agents` for the shared Omarchy file and recognized harness directories. Active overrides for the Codex, Claude and Grok homes get a separate check. Use `--agent-rules /absolute/path/to/AGENTS.md` to check every destination against a particular source. The check follows file identity without reading instructions. It cannot establish what a running conversation loaded. A previously seen directory that disappears is still checked during comparison.

If you stop using an alternate home, its comparison becomes `unverified`. Switching to a different alternate home also shows `unverified` alongside the current link’s status. This requires a baseline with the alternate home’s fingerprint. Other checks still compare normally. Repeat in the original environment to check that account.

Look for missing files, broken links or separately owned instructions. Check each destination before using `omarchy agent instructions`, which can create links and move existing rules. An unused agent directory can be left alone.

## Missing tools

From a fresh terminal run `./doctor.sh --tool node --save-baseline`. Run `./doctor.sh --tool node --compare` from the agent. `sources` lists distinct executable files in PATH order by location (`mise-shim`, `mise`, `system`, `user` or `other`). Another copy later on PATH is informational. `executable-changed` warns if the first file's source, resolved location, identity or modification time changed. An upgrade can also trigger this warning. A shared shim can select different versions behind the same file.

If missing, the doctor looks for executable files in common system, user, pnpm and mise install directories. A true `found_elsewhere` indicates an executable exists. Confirm which runtime is active separately. Check the existing selection before installing anything. No profile is sourced.

## Limit a foreground job

For a large build or test, choose a budget within the available memory of the workstation and the calling slice. Review the limits first. This example starts slowing the job at 4 GiB, caps it at 6 GiB and allows up to 1 GiB of swap.

```bash
budget=(--high 4G --max 6G --swap 1G)
./tools/run-limited.sh "${budget[@]}" --json
./tools/run-limited.sh "${budget[@]}" -- make -j2
```

Only the form with `-- COMMAND` starts work. Use a trusted command with a normal foreground lifetime. The tool uses a transient systemd user scope that inherits the caller's slice. It passes arguments literally, keeps the current directory and environment, and returns the command's exit status. There is no fallback to running without limits. Use whole positive numbers in M or G, with the high threshold below the maximum. Swap also accepts zero.

Add `--capacity` to check the budget against other work. Preview with `./tools/run-limited.sh "${budget[@]}" --capacity --json`. Add the same flag before `-- COMMAND` to check again immediately before launching. The [background job helper](jobs.md) accepts it too.

Read `capacity.advice` and `capacity.issues`. The check leaves 10% of total RAM and swap free in its estimate. For each requested limit it uses the tightest remaining margin across the host, inherited user slice and its ancestors. Each group's raw usage includes file cache and all descendants. The estimate can be conservative. The caller's own scope is a sibling of the new unit.

If a budget exceeds those margins or memory pressure reaches 10% over the last minute, the check exits 1 (`review`). Wait or choose fewer workers and a smaller budget. Missing readings or an unknown user slice give exit 3 (`unavailable`). Both prevent launch when `--capacity` is set. An `ok` reading reserves nothing. Stagger simultaneous starts and check again.

A job above its hard limit can be killed. Other work sharing a tighter parent limit can still hit that limit first. A separately launched service has its own scope and needs its own budget. This controls memory only. It leaves existing processes and persistent settings alone.

## Disk-backed scratch space

If a large foreground job uses temporary files, check the user cache first. The second command starts a trusted build in the current directory.

```sh
./tools/run-scratch.py --min-gib 8 --json
./tools/run-scratch.py --min-gib 8 -- make -j2
```

The preview checks available space without reserving it. The default minimum is 1 GiB. The helper requires a writable, user-owned `$XDG_CACHE_HOME` (normally `~/.cache`) on a recognized local filesystem. It refuses linked paths, shared writes and RAM filesystems. Exit 2 means incorrect arguments. Exit 3 means setup, launch or cleanup failed. Otherwise it returns the job’s status.

Only the child gets `TMPDIR`, `TMP` and `TEMP` pointing to the new private directory. Tools that hardcode `/tmp` will ignore these. Keep outputs outside scratch and use foreground jobs only. To also limit memory, put the scratch command after the `--` in [the budget example](#limit-a-foreground-job).

The helper removes its directory on exit and handles ordinary interruptions. It retries read-only directory cleanup without changing linked files or following symlinks. If cleanup fails after the job exits, it prints the job’s status separately. Review any leftover `deck-scratch-*` directories after a failure, forced kill or move.
