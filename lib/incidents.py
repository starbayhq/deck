"""Count matching journal records. Never request message text, command lines or process names."""
import json
import os
import re
import subprocess

KERNEL = "_TRANSPORT=kernel"
OOMD = "_SYSTEMD_UNIT=systemd-oomd.service"
LIMIT = 100


def display(n):
    return f"{LIMIT}+" if n > LIMIT else str(n)


def probe(command, since, units):
    args = ("journalctl", "--system", "--no-pager", "--output=json", "--output-fields=_TRANSPORT")
    window = "-b" if since == "boot" else f"--since={since}"
    period = {"boot": "since boot", "-7days": "in the last 7 days"}.get(since, "since baseline")

    def count(pattern, source=KERNEL):
        lines = command(*args, window, f"-n{LIMIT + 1}", "--case-sensitive=no",
                        "--grep=" + pattern, source, no_match=True)
        entries = lines.splitlines()
        for entry in entries:
            try:
                timestamp = json.loads(entry)["__REALTIME_TIMESTAMP"]
                if str(timestamp).isdecimal():
                    times.append(int(timestamp))
            except (ValueError, KeyError, TypeError):
                continue  # A matching record can still be counted without a timestamp.
        return len(entries)

    def report(label, **counts):
        total = sum(counts.values())
        return dict(status="warning" if total else "ok", detail=f"{display(total)} {label} {period}",
                    reports=min(total, LIMIT), truncated=total > LIMIT, latest_us=max(times, default=None),
                    **{key: min(n, LIMIT) for key, n in counts.items()})

    def oom():
        system = count("^Out of memory: Killed process")
        cgroup = count("^Memory cgroup out of memory: Killed process")
        oomd = count("^Killed ", OOMD)
        result = report("OOM kill reports", system=system, cgroup=cgroup, oomd=oomd)
        result["detail"] += f" ({display(system)} system, {display(cgroup)} cgroup, {display(oomd)} oomd)"
        # The kernel logs the victim's group separately. It may be a descendant of multiple
        # requested slices. These counts overlap and say nothing about who caused the pressure.
        victims = {}
        if system or cgroup:
            uid = os.getuid()
            path = rf"^oom-kill:.*task_memcg=/user\.slice/user-{uid}\.slice/user@{uid}\.service/"
            for unit in dict.fromkeys(units):
                hits = count(path + rf"(?:[^,]*/)?(?-i:{re.escape(unit)})(?:/|,|$)")
                if hits:
                    victims[unit] = min(hits, LIMIT)
                    result["detail"] += f". Kernel victims under {unit} ({display(hits)})"
        result["victim_slices"] = victims
        return result

    def stalls():
        return report("blocked task reports", blocked=count(r"^INFO: task .* blocked for more than \d+ seconds"))

    def pressure():
        alerts = count("^Memory pressure for .* >|^Marked .* for killing due to memory pressure", OOMD)
        swap = count("^Memory used .* and swap used |^Marked .* for killing due to .* and swap used ", OOMD)
        empty = count(r"^Free swap\s*=\s*0kB\b")
        result = report("pressure reports", memory_alerts=alerts, swap_alerts=swap, zero_swap=empty)
        if result["reports"]:
            result["detail"] += (f" ({display(alerts)} memory, {display(swap)} swap, "
                                 f"{display(empty)} zero free swap including disabled swap)")
        return result

    try:
        accessible = command(*args, "-n1", KERNEL)
    except (OSError, subprocess.TimeoutExpired):
        accessible = False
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
