"""Keep journal messages, kernel dumps, command lines and process names out of reports."""
import json
import os
from pathlib import Path
import re
import stat
import subprocess

KERNEL = "_TRANSPORT=kernel"
OOMD = "_SYSTEMD_UNIT=systemd-oomd.service"
LIMIT = 100
JOURNAL = ("journalctl", "--system", "--no-pager", "--output=json", "--output-fields=_TRANSPORT")

# Indicators, not diagnoses. Count journal records and saved dumps separately.
INCIDENTS = {
    "system": ("^Out of memory: Killed process", KERNEL),
    "cgroup": ("^Memory cgroup out of memory: Killed process", KERNEL),
    "oomd": ("^Killed ", OOMD),
    "blocked": (r"^INFO: task .* blocked for more than \d+ seconds", KERNEL),
    "memory_alerts": ("^Memory pressure for .* >|^Marked .* for killing due to memory pressure", OOMD),
    "swap_alerts": ("^Memory used .* and swap used |^Marked .* for killing due to .* and swap used ", OOMD),
    "zero_swap": (r"^Free swap\s*=\s*0kB\b", KERNEL),
}
CRASHES = {
    "kernel": r"\b(Kernel panic|Oops:|BUG: (unable to handle|kernel NULL)|general protection fault:)",
    "gpu": r"GPU (hang|reset|fault)|NVRM: Xid|amdgpu.*ring .*timeout|i915.*timed out",
    "hardware": r"\[Hardware Error\]|Machine check events logged|AER: Uncorrected|EDAC.*uncorrected",
    "driver": r"NETDEV WATCHDOG|watchdog: BUG: (soft|hard) lockup|failed to load firmware",
}


def crash_report(counts, **fields):
    hits = [f"{name} {display(n)}" for name, n in counts.items() if n]
    return dict(status="warning" if hits else "ok", issues=[k for k, n in counts.items() if n],
                detail="Crash indicators, " + ", ".join(hits) if hits else "No matching crash indicators.",
                **{k: min(n, LIMIT) for k, n in counts.items()}, **fields)


def search(command, window, pattern, *sources, limit=LIMIT + 1):
    return command(*JOURNAL, window, f"-n{limit}", "--case-sensitive=no",
                   "--grep=" + pattern, *sources, no_match=True)


def no_matches(command, window, patterns, *sources):
    # A single empty search rules out every category without reading message text.
    try:
        return not search(command, window, "|".join(patterns), *sources, limit=1)
    except (OSError, subprocess.TimeoutExpired):
        return False  # Try the individual filters so a slow search cannot hide other readings.


def journal_count(command, window, times, pattern, source=KERNEL):
    entries = search(command, window, pattern, source).splitlines()
    for entry in entries:
        try:
            timestamp = json.loads(entry)["__REALTIME_TIMESTAMP"]
            if str(timestamp).isdecimal():
                times.append(int(timestamp))
        except (ValueError, KeyError, TypeError):
            continue  # Count the match even if its timestamp is missing.
    return len(entries)


def previous_boot(command):
    if not command(*JOURNAL, "-b-1", "-n1", KERNEL):
        raise OSError
    if no_matches(command, "-b-1", CRASHES.values(), KERNEL):
        return crash_report(dict.fromkeys(CRASHES, 0), latest_us=None)
    times = []
    counts = {name: journal_count(command, "-b-1", times, pattern) for name, pattern in CRASHES.items()}
    return crash_report(counts, latest_us=max(times, default=None) or None)


def persistent(root=Path("/var/lib/systemd/pstore")):
    # systemd-pstore stores dmesg.txt in timestamp directories. Some versions
    # keep individual dmesg-* records instead. Never follow links into other files.
    counts = dict.fromkeys(CRASHES, 0)
    files = matched = same = 0
    kernel = re.compile(r"(?<![\w.-])" + re.escape(os.uname().release) + r"(?![\w.-])")
    if root.resolve(strict=True) != root:
        raise OSError
    for entry in root.iterdir():
        mode = entry.lstat().st_mode
        if stat.S_ISDIR(mode):
            entry = entry / "dmesg.txt"
            try:
                mode = entry.lstat().st_mode
            except FileNotFoundError:
                continue
        elif not entry.name.startswith("dmesg-"):
            continue
        if not stat.S_ISREG(mode):
            continue
        files += 1
        if files > LIMIT:
            raise OSError
        with entry.open("rb") as stream:
            data = stream.read(2**20 + 1)
        if len(data) > 2**20:
            raise OSError
        text = data.decode(errors="replace")
        hits = [key for key, pattern in CRASHES.items() if re.search(pattern, text, re.I)]
        for key in hits:
            counts[key] += 1
        if hits:
            matched += 1
            same += bool(kernel.search(text))
    row = crash_report(counts, files=files, matching_files=matched, current_kernel_matches=same)
    row["detail"] += f" {files} saved records, {same} with indicators mention the running kernel."
    return row


def display(n):
    return f"{LIMIT}+" if n > LIMIT else str(n)


def probe(command, since, units):
    window = "-b" if since == "boot" else f"--since={since}"
    period = {"boot": "since boot", "-7days": "in the last 7 days"}.get(since, "since baseline")

    def count(name):
        return 0 if empty else journal_count(command, window, times, *INCIDENTS[name])

    def report(label, **counts):
        total = sum(counts.values())
        return dict(status="warning" if total else "ok", detail=f"{display(total)} {label} {period}",
                    reports=min(total, LIMIT), truncated=total > LIMIT, latest_us=max(times, default=None),
                    **{key: min(n, LIMIT) for key, n in counts.items()})

    def oom():
        system, cgroup, oomd = count("system"), count("cgroup"), count("oomd")
        result = report("OOM kill reports", system=system, cgroup=cgroup, oomd=oomd)
        result["detail"] += f" ({display(system)} system, {display(cgroup)} cgroup, {display(oomd)} oomd)"
        # The kernel logs the victim's group separately. It may be a descendant of multiple
        # requested slices. These counts overlap and say nothing about who caused the pressure.
        victims = {}
        if system or cgroup:
            uid = os.getuid()
            path = rf"^oom-kill:.*task_memcg=/user\.slice/user-{uid}\.slice/user@{uid}\.service/"
            for unit in dict.fromkeys(units):
                pattern = path + rf"(?:[^,]*/)?(?-i:{re.escape(unit)})(?:/|,|$)"
                try:
                    hits = len(search(command, window, pattern, KERNEL).splitlines())
                except (OSError, subprocess.TimeoutExpired):
                    result["status"] = "unavailable"
                    result["detail"] += f". Kernel victim count unavailable for {unit}"
                    continue
                if hits:
                    victims[unit] = min(hits, LIMIT)
                    result["detail"] += f". Kernel victims under {unit} ({display(hits)})"
        result["victim_slices"] = victims
        return result

    def stalls():
        return report("blocked task reports", blocked=count("blocked"))

    def pressure():
        alerts, swap, zero = count("memory_alerts"), count("swap_alerts"), count("zero_swap")
        result = report("pressure reports", memory_alerts=alerts, swap_alerts=swap, zero_swap=zero)
        if result["reports"]:
            result["detail"] += (f" ({display(alerts)} memory, {display(swap)} swap, "
                                 f"{display(zero)} zero free swap including disabled swap)")
        return result

    try:
        accessible = command(*JOURNAL, "-n1", KERNEL)
    except (OSError, subprocess.TimeoutExpired):
        accessible = False
    empty = accessible and no_matches(command, window, (p for p, _ in INCIDENTS.values()), KERNEL, "+", OOMD)
    rows = []
    for check in (oom, stalls, pressure):
        times = []
        try:
            if not accessible:
                raise OSError
            rows.append(dict(name=check.__name__, **check()))
        except (OSError, subprocess.TimeoutExpired):
            rows.append(dict(name=check.__name__, status="unavailable", detail="Check system journal access."))
    return rows
