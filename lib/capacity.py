"""Estimate room for one new unit in the caller's systemd user slice."""
import json
import os
from pathlib import Path
import re
import sys


def size(value):
    # The job front ends accept whole M/G sizes or zero swap.
    return 0 if value == "0" else int(value[:-1]) * {"M": 2**20, "G": 2**30}[value[-1]]


def valid_seconds(value):
    return bool(re.fullmatch("[1-9][0-9]{0,4}", value or "")) and int(value) <= 86400


def valid_limits(high, maximum, swap):
    values = (high, maximum) if swap == "0" else (high, maximum, swap)
    return all(re.fullmatch("[1-9][0-9]{0,5}[MG]", v or "") for v in values) and size(high) < size(maximum)


def remaining(folder, key, limit, available):
    cap = (folder / f"{key}.{limit}").read_text().strip()
    if cap == "max":
        return available
    used = int((folder / f"{key}.current").read_text())
    if used < 0 or int(cap) < 0:
        raise ValueError
    return min(available, max(0, int(cap) - used))


def headroom():
    import doctor

    host = doctor.memory()
    # Leave the doctor's low-memory margin for the rest of the desktop.
    maximum = high = max(0, host["available_bytes"] - host["total_bytes"] // 10)
    swap = max(0, host["swap_free_bytes"] - host["swap_total_bytes"] // 10)
    pressure = host["pressure_percent"]
    path = (doctor.PROC / "self/cgroup").read_text().strip()
    if not path.startswith("0::/") or "\n" in path or ".." in Path(path[3:]).parts:
        raise ValueError
    # --slice-inherit creates a sibling of the caller's scope. Never count
    # that scope's own cap, or guess a slice outside a user manager.
    parts = Path(path[3:]).parts[1:]
    manager = parts.index(f"user@{os.getuid()}.service")
    last = max(i for i, name in enumerate(parts) if i > manager and name.endswith(".slice"))
    folder = doctor.CGROUP
    for part in parts[:last + 1]:
        folder = folder / part
        # Each parent already counts all descendants. Take the tightest
        # remaining margin instead of adding the memory used by each group.
        maximum = remaining(folder, "memory", "max", maximum)
        high = remaining(folder, "memory", "high", min(high, maximum))
        if swap:
            swap = remaining(folder, "memory.swap", "max", swap)
        match = re.search(r"^some .*?\bavg60=([\d.]+)\b", (folder / "memory.pressure").read_text(), re.M)
        if not match or not 0 <= float(match[1]) <= 100:
            raise ValueError
        pressure = max(pressure, float(match[1]))
    return high, maximum, swap, pressure


def assess(high, maximum, swap):
    from doctor import gib

    try:
        soft, hard, free, pressure = headroom()
    except (OSError, ValueError, KeyError, StopIteration):
        return dict(status="unavailable", advice="Check system memory, pressure and inherited user slice limits.")
    issues = [key for key, short in (("high", size(high) > soft), ("max", size(maximum) > hard),
                                    ("swap", size(swap) > free), ("pressure", pressure >= 10)) if short]
    advice = (f"Room to high {gib(soft)}, max {gib(hard)}, swap {gib(free)}. "
              f"Memory pressure {pressure:.2f}% over 60s. ")
    if issues:
        advice += f"Review {', '.join(issues)}. Wait or use fewer workers and a smaller budget."
    else:
        advice += "Budget fits the current readings."
    return dict(status="review" if issues else "ok", issues=issues, advice=advice,
                high_headroom_bytes=soft, max_headroom_bytes=hard, swap_headroom_bytes=free,
                pressure_percent=pressure)


def exit_code(report):
    return {"ok": 0, "review": 1, "unavailable": 3}[report["status"]]


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    result = assess(*sys.argv[1:])
    print(json.dumps(result))
    sys.exit(exit_code(result))
