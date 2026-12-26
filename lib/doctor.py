"""Local observations only. A failed probe leaves the other results usable."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import agents
import health_state
import incidents

PROC = Path("/proc")
CGROUP = Path("/sys/fs/cgroup")


def command(*args, timeout=4, no_match=False):
    # Avoid shims, project tools and shell hooks, even when checking a broken PATH.
    env = {key: os.environ[key] for key in ("HOME", "XDG_RUNTIME_DIR", "WAYLAND_DISPLAY",
                                            "DBUS_SESSION_BUS_ADDRESS", "HYPRLAND_INSTANCE_SIGNATURE") if key in os.environ}
    env.update(PATH="/usr/bin", LC_ALL="C", OMARCHY_PATH="/usr/share/omarchy")
    result = subprocess.run(args, cwd="/", env=env, timeout=timeout, stdin=subprocess.DEVNULL,
                            capture_output=True, encoding="utf-8", errors="replace")
    # journalctl returns 1 for an empty --grep result. Never treat a diagnostic as a clean journal.
    if no_match and result.returncode == 1 and not (result.stderr or result.stdout):
        return ""
    if result.returncode:
        raise OSError
    return result.stdout.strip()


def row(detail, warn=False, **fields):
    return dict(status="warning" if warn else "ok", detail=detail, **fields)


def gib(size):
    return "unlimited" if size is None else f"{size / 2**30:.1f} GiB"


def memory():
    info = dict(re.findall(r"^(\w+):\s+([0-9]+) kB$", (PROC / "meminfo").read_text(), re.M))
    total, available, swap, free = (int(info[k]) * 1024 for k in
                                    ("MemTotal", "MemAvailable", "SwapTotal", "SwapFree"))
    some = next(line for line in (PROC / "pressure/memory").read_text().splitlines()
                if line.startswith("some "))
    pressure = float(dict(item.split("=") for item in some.split()[1:])["avg60"])
    if not 0 <= pressure <= 100 or not 0 <= available <= total or not 0 <= free <= swap or total == 0:
        raise ValueError
    issues = [name for name, active in (("low-memory", available * 10 < total),
              ("low-swap", free * 10 < swap), ("pressure", pressure >= 10)) if active]
    return row(f"{gib(available)} available of {gib(total)}, {gib(free)} swap free of {gib(swap)}, "
               f"{pressure:.2f}% memory pressure over 60s",
               bool(issues), issues=issues,
               available_bytes=available, total_bytes=total, swap_free_bytes=free, swap_total_bytes=swap,
               pressure_percent=pressure)


def storage(path, usage=False):
    target = str(path) + "/."  # Require a directory, including for the optional size scan.
    kind, block, total, free = command("stat", "-f", "-c", "%T %S %b %a", "--", target).split()
    total, free = int(block) * int(total), int(block) * int(free)
    if not 0 <= free <= total or not total:
        raise ValueError
    ram = kind in ("tmpfs", "ramfs")
    detail = f"{gib(free)} free of {gib(total)}" + (" (RAM-backed)" if ram else "")
    result = row(detail, free * 10 < total, free_bytes=free, total_bytes=total, ram_backed=ram)
    if usage:
        try:
            used = int(command("du", "-sx", "-B1", "--", target, timeout=10).split("\t", 1)[0])
            result["used_bytes"] = used
            result["detail"] += f", {gib(used)} in directory"
        except (OSError, ValueError, subprocess.TimeoutExpired):
            result.update(status="unavailable", detail=detail + ", directory size unavailable")
    return result


def working_set(group, current):
    # The cgroup and systemd readings are separate samples. Ignore inconsistent counters.
    try:
        stats = (group / "memory.stat").read_text()
        match = re.search(r"^inactive_file ([0-9]+)$", stats, re.M)
        if match:
            inactive = int(match[1])
            if inactive <= current:
                return current - inactive
    except (OSError, ValueError):
        pass
    return None


def slice_history(group):
    # Both counters and PSI totals belong to this cgroup's lifetime, not to its name.
    try:
        boot = (PROC / "sys/kernel/random/boot_id").read_text().strip()
        generation = hashlib.sha256(f"{boot}/{group.stat().st_ino}".encode()).hexdigest() if boot else None
    except OSError:
        generation = None
    counters = {}
    for filename, pattern, suffix in (
        ("memory.events", r"^(high|max|oom|oom_kill) ([0-9]+)$", ""),
        ("memory.pressure", r"^(some|full) .*total=([0-9]+)$", "_us"),
    ):
        try:
            text = (group / filename).read_text()
            counters.update({name + suffix: int(value) for name, value in re.findall(pattern, text, re.M)})
        except (OSError, ValueError):
            continue
    return generation, counters


def slice_limits(unit):
    props = ("ActiveState,NeedDaemonReload,ControlGroup,MemoryCurrent,MemoryPeak,"
             "EffectiveMemoryHigh,EffectiveMemoryMax,MemorySwapCurrent")
    out = command("systemctl", "--user", "show", "-p", props, unit)
    fields = dict(line.split("=", 1) for line in out.splitlines())
    if fields["ActiveState"] != "active":
        return {"status": "unavailable", "detail": "Slice is inactive. Check while the app is running."}
    current, peak, high, maximum, swap = (int(fields[key]) for key in (
        "MemoryCurrent", "MemoryPeak", "EffectiveMemoryHigh", "EffectiveMemoryMax", "MemorySwapCurrent"))
    if not all(0 <= size < 2**64 - 1 for size in (current, peak, high, maximum, swap)):
        raise ValueError
    # systemd's MemorySwapMax describes just this unit. A parent can impose a lower limit.
    group = Path(fields["ControlGroup"])
    if not group.is_absolute() or ".." in group.parts or group.name != unit:
        raise ValueError
    group = CGROUP / group.relative_to("/")
    generation, counters = slice_history(group)
    working = working_set(group, current)
    usage = current if working is None else working
    limits = []
    while group != CGROUP:
        value = (group / "memory.swap.max").read_text().strip()
        if value != "max":
            limits.append(int(value))
        group = group.parent
    swap_max = min(limits, default=None)
    reload = {"yes": True, "no": False}[fields["NeedDaemonReload"]]
    detail = (f"{gib(current)} in use, peak {gib(peak)}, high {gib(high)}, max {gib(maximum)}, "
              f"swap {gib(swap)} of {gib(swap_max)}")
    if working is None:
        detail += ". Checking limits against raw usage."
    else:
        detail += f", estimated working set {gib(working)}."
    if high > maximum:
        detail += " Throttling threshold exceeds the hard limit."
    if reload:
        detail += " Unit files changed since the last reload."
    if "high" in counters:
        detail += f" {counters['high']} high events since slice creation."
    issues = [name for name, active in (("high-above-max", high > maximum), ("needs-reload", reload),
              ("near-cap", usage * 10 >= maximum * 9), ("throttling", usage >= high)) if active]
    return row(detail, bool(issues), issues=issues, current_bytes=current, peak_bytes=peak,
               _identity=generation, counters=counters,
               working_set_bytes=working, high_bytes=high, max_bytes=maximum,
               swap_bytes=swap, swap_max_bytes=swap_max, needs_reload=reload)


def jobs():
    # Inspect only this user's old, reparented processes, without reading arguments or environments.
    now = float((PROC / "uptime").read_text().split()[0])
    ticks = os.sysconf("SC_CLK_TCK")
    count = 0
    for pid in PROC.iterdir():
        if not pid.name.isdigit():
            continue
        try:
            if pid.stat().st_uid != os.getuid():
                continue
            # comm can contain spaces and parentheses. Field 3 is the state and field 22 is starttime.
            fields = (pid / "stat").read_text().rsplit(") ", 1)[1].split()
            if fields[0] == "Z" or now - int(fields[19]) / ticks < 86400:
                continue
            if fields[1] != "1" and (PROC / fields[1] / "comm").read_text().strip() != "systemd":
                continue
            if (pid / "cgroup").read_text().strip().endswith(".service"):
                continue
            name = (pid / "comm").read_text().strip()
            if re.fullmatch(r"vite|next-server.*|webpack|rails|puma|ruby|node|node-MainThread|MainThread|"
                            r"pnpm|npm run .*|make|ninja|cargo|rustc", name):
                count += 1
        except (OSError, ValueError, IndexError):
            continue  # Process exited or is hidden.
    return row(f"{count} possible orphan builds or servers older than 24h", count > 0, candidates=count)


def services():
    output = command("systemctl", "--user", "list-units", "--type=service", "--state=failed",
                     "--plain", "--no-legend", "--no-pager")
    count = len(output.splitlines())
    return row(f"{count} failed user services", count > 0, failed=count)


def shell():
    try:
        if command("omarchy", "shell", "shell", "ping") == "ok":
            return row("Omarchy shell answered.")
    except FileNotFoundError:
        raise
    except (OSError, subprocess.TimeoutExpired):
        pass
    return row("No reply from Omarchy shell. Check the signed-in session.", True)


def volume():
    # Use the installer's read-only check of both effective bindings, never apply_keys.
    script = Path(__file__).resolve().with_name("shortcuts.sh")
    code = command("bash", "-p", "-c", """
        set -eo pipefail
        source "$1"
        choices=volume operation=check
        hyprctl configerrors >/dev/null
        if keys_active; then echo yes; else echo no; fi
    """, "bash", script)
    if code == "yes":
        return row("Both Deck volume bindings are active.")
    return row("Review effective volume bindings and Hyprland errors.", True)


GUIDES = {
    "crashes": "crashes-after-reboot",
    "memory": "memory-and-freezes", "oom": "memory-and-freezes", "pressure": "memory-and-freezes",
    "stalls": "memory-and-freezes", "slice": "memory-and-freezes", "jobs": "jobs-and-storage",
    "storage": "jobs-and-storage", "services": "desktop-session", "volume": "desktop-session", "shell": "desktop-session",
    "agents": "agent-instructions", "tool": "missing-tools", "baseline": "compare-checks",
}


def guide(topic):
    text = (Path(__file__).resolve().parents[1] / "docs/doctor.md").read_text()
    for section in text.split("\n## ")[1:]:
        if section.splitlines()[0].lower().replace(" ", "-") == GUIDES[topic]:
            print(section.rstrip())
            return 0
    return 3


def inspect(args, before):
    checks = []

    def check(name, probe, *values, subject=None):
        try:
            result = probe(*values)
        except (OSError, ValueError, KeyError, StopIteration, subprocess.TimeoutExpired):
            result = {"status": "unavailable", "detail": "No reliable reading. Check access and retry."}
        checks.append(dict(name=name, **result))
        if subject:
            checks[-1]["subject"] = subject

    check("memory", memory)
    since = "boot" if args.since_boot else "-7days"
    if args.since_baseline and not before:
        since = None
    elif args.since_baseline:
        seconds, micros = divmod(before["started_us"], 1000000)
        since = f"@{seconds}.{micros:06d}"
    if since:
        checks.extend(incidents.probe(command, since, args.slice))
    else:
        checks.extend(dict(name=name, status="unavailable", detail="No baseline for this selection.")
                      for name in ("oom", "stalls", "pressure"))
    if args.crashes:
        check("crashes", incidents.previous_boot, command, subject="previous-boot")
        check("crashes", incidents.persistent, subject="pstore")
    for unit in args.slice:
        check("slice", slice_limits, unit, subject=unit)
    check("storage", storage, "/", subject="root")
    check("storage", storage, Path.home(), subject="home")
    check("storage", storage, "/tmp", subject="tmp")
    for i, directory in enumerate(args.storage, 1):
        check("storage", storage, directory, args.usage, subject=f"storage-{i}")
    check("jobs", jobs)
    check("services", services)
    check("shell", shell)
    if args.volume:
        check("volume", volume)
    if args.agents:
        checks.extend(agents.rules(args.agent_rules, before.get("agents", [])))
    for name in dict.fromkeys(["git", "jq", "python3", *args.tool]):
        check("tool", agents.tool, name, subject=name)
    # A calling kit can include its own status codes without passing executable code or raw reports.
    for name, status in sorted(args.observation.items()):
        checks.append(dict(name="observation", subject=name, status=status, detail="Reported by caller."))
    for item in checks:
        if before:
            health_state.activity(item, before, args.compare)
        if item["status"] != "ok" and item["name"] in GUIDES:
            item["guide"] = "docs/doctor.md#" + GUIDES[item["name"]]

    statuses = {item["status"] for item in checks}
    status = "partial" if "unavailable" in statuses else "warning" if "warning" in statuses else "ok"
    if args.share:
        checks = [{"name": item["name"], "status": item["status"]} for item in checks]
    return {"status": status, "checks": checks}


class Parser(argparse.ArgumentParser):
    def error(self, message):
        # Bad options may also contain private text.
        self.print_usage(sys.stderr)
        raise SystemExit(2)


def main():
    parser = Parser(prog="./doctor.sh", allow_abbrev=False, description=__doc__)
    parser.add_argument("--guide", choices=list(GUIDES), help="Print a troubleshooting section without running probes")
    parser.add_argument("--json", action="store_true", help="Print local measurements as JSON")
    parser.add_argument("--share", action="store_true", help="Print check types and statuses only, as JSON")
    parser.add_argument("--slice", action="append", default=[], metavar="NAME.slice", help="Inspect a user slice")
    parser.add_argument("--storage", action="append", default=[], metavar="DIRECTORY", help="Inspect an absolute path")
    parser.add_argument("--usage", action="store_true", help="Also estimate sizes of --storage directories")
    parser.add_argument("--tool", action="append", default=[], metavar="NAME", help="Look for a tool on PATH")
    parser.add_argument("--volume", action="store_true", help="Check effective Deck volume bindings")
    parser.add_argument("--agents", action="store_true", help="Check Omarchy agent instruction links")
    parser.add_argument("--agent-rules", metavar="FILE", help="Check links against this absolute source path")
    parser.add_argument("--observation", action="append", default=[], metavar="NAME=STATUS",
                        help="Include an external status from the calling kit")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--save-baseline", action="store_true", help="Replace this selection's local baseline")
    mode.add_argument("--compare", action="store_true", help="Compare with the saved baseline")
    mode.add_argument("--since-baseline", action="store_true", help="Show journal incidents and slice activity since baseline")
    parser.add_argument("--since-boot", action="store_true", help="Limit journal checks to this boot")
    parser.add_argument("--crashes", action="store_true", help="Also check the previous boot and saved kernel records")
    args = parser.parse_args()
    if args.guide:
        if len(sys.argv) != (2 if sys.argv[1].startswith("--guide=") else 3):
            parser.error("Use --guide on its own")
        try:
            return guide(args.guide)
        except OSError:
            print("Check docs/doctor.md in this checkout.", file=sys.stderr)
            return 3
    if (args.share and (args.compare or args.save_baseline)
            or args.since_baseline and args.since_boot
            or args.agent_rules is not None and not args.agent_rules.startswith("/")
            or any(not re.fullmatch(r"[a-z][a-z0-9-]{0,47}=(ok|warning|unavailable)", item)
                   for item in args.observation)):
        parser.error("Invalid options")
    args.agents = args.agents or bool(args.agent_rules)
    observations = dict(item.split("=") for item in args.observation)
    if len(observations) != len(args.observation):
        parser.error("Duplicate observation")
    args.observation = observations
    if (any(not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,247}\.slice", unit) for unit in args.slice)
            or any(not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.+-]*", tool) for tool in args.tool)
            or any(not path.startswith("/") for path in args.storage) or (args.usage and not args.storage)):
        parser.error("Invalid selection")
    started = time.time_ns() // 1000
    before = {}
    state_errors = (OSError, ValueError, TypeError, KeyError, RuntimeError)
    if args.compare or args.since_baseline:
        try:
            before = health_state.load(args)
        except state_errors:
            pass
    result = inspect(args, before)
    try:
        if args.save_baseline:
            if result["status"] == "partial":
                raise ValueError
            result["saved"] = health_state.snapshot(args, result["checks"], started)
        if args.compare or args.since_baseline:
            if not before:
                raise ValueError
            if args.compare:
                health_state.compare(result["checks"], before)
            if not args.share:
                result["baseline"] = before["time"]
    except state_errors:
        result["status"] = "partial"
        issue = dict(name="baseline", status="unavailable")
        if not args.share:
            issue.update(detail="No baseline saved. Check incomplete readings and local state." if args.save_baseline
                         else "No usable baseline for this selection. Review the options and local state.",
                         guide="docs/doctor.md#compare-checks")
        result["checks"].append(issue)
    for item in result["checks"]:
        item.pop("_identity", None)
    if args.json or args.share:
        print(json.dumps(result, indent=2))
    else:
        print("Workstation", result["status"])
        if "saved" in result:
            print("Saved baseline", result["saved"])
        if "baseline" in result:
            print("Baseline", result["baseline"])
        rows = result["checks"]
        if args.compare and "baseline" in result:
            healthy = sum(c["change"] == "unchanged" and c["status"] == "ok" for c in rows)
            print(f"{healthy} healthy checks unchanged")
            rows = sorted((c for c in rows if c["change"] != "unchanged" or c["status"] != "ok"),
                          key=lambda c: c["change"] == "unchanged")
        for item in rows:
            label = item["name"] + " " + item.get("subject", "")
            change = f'{item["change"]:<11} ' if "change" in item else ""
            hint = f'  --guide {item["name"]}' if "guide" in item else ""
            print(f'{change}{item["status"]:<12} {label:<22} {item["detail"]}{hint}')
    return {"ok": 0, "warning": 1, "partial": 3}[result["status"]]


if __name__ == "__main__":
    raise SystemExit(main())
