#!/usr/bin/env bash
# Exercise the actual filters against synthetic records. The journal never returns message text.
set -euo pipefail
cd "$(dirname "$0")/.."
/usr/bin/python3 -IBS - <<'PY'
import json
import os
import re
import subprocess
import sys
sys.path.insert(0, "lib")
from incidents import KERNEL, OOMD, probe


def command(*args, no_match=False):
    assert args[:5] == ("journalctl", "--system", "--no-pager", "--output=json", "--output-fields=_TRANSPORT")
    if args[5:] == ("-n1", KERNEL):
        return "access"
    assert args[5:8] == (window, "-n101", "--case-sensitive=no") and len(args) == 10 and no_match
    pattern = args[8].removeprefix("--grep=")
    if fail and "blocked" in pattern:
        raise subprocess.TimeoutExpired(args, 4)
    matches = [json.dumps({"__REALTIME_TIMESTAMP": str(i), "__CURSOR": "private"})
               for i, (source, msg) in enumerate(events, 1)
               if source == args[9] and re.search(pattern, msg, re.I)]
    return "\n".join(matches[-101:])


uid = os.getuid()
path = f"oom-kill:global_oom,task_memcg=/user.slice/user-{uid}.slice/user@{uid}.service/app.slice"
window = "--since=-7days"
fail = False
events = [
    (KERNEL, "Out of memory: Killed process 10"),
    (KERNEL, "Memory cgroup out of memory: Killed process 20"),
    (OOMD, "Killed /private due to memory pressure"),
    (OOMD, "Marked /private for killing due to memory pressure"),
    (OOMD, "Memory used (1) / total (2) and swap used (1) / total (2) is more than 49%"),
    (KERNEL, "Free swap = 0kB"),
    (KERNEL, "INFO: task private:10 blocked for more than 60 seconds."),
    (KERNEL, "Killed process 30"),
    (KERNEL, path + "/build.slice/private.scope,task=private"),
    (KERNEL, path + "/Build.slice/private.scope,task=private"),
    (KERNEL, path + "/buildXslice,task=private"),
    (KERNEL, path + "/build.slice2,task=private"),
    (KERNEL, path.replace(f"-{uid}.", "-123456.") + "/build.slice,task=private"),
]
rows = probe(command, "-7days", ["app.slice", "build.slice", "build.slice", "absent.slice"])
assert "private" not in json.dumps(rows)
oom, stalls, pressure = rows
assert all(row["status"] == "warning" for row in rows)
assert oom["reports"] == 3 and oom["system"] == oom["cgroup"] == oom["oomd"] == 1
assert oom["victim_slices"] == {"app.slice": 4, "build.slice": 1} and oom["latest_us"] == 3
assert stalls["reports"] == 1 and stalls["latest_us"] == 7
assert pressure["memory_alerts"] == pressure["swap_alerts"] == pressure["zero_swap"] == 1
assert pressure["latest_us"] == 6

window = "-b"
events = []
assert all(row["status"] == "ok" and row["latest_us"] is None for row in probe(command, "boot", []))
window = "--since=@100"
events = [(KERNEL, "Out of memory: Killed process 10")] * 120
fail = True
oom, stalls, pressure = probe(command, "@100", [])
assert oom["reports"] == oom["system"] == 100 and oom["truncated"] and oom["latest_us"] == 120
assert stalls["status"] == "unavailable" and pressure["status"] == "ok"
assert all(row["status"] == "unavailable" for row in probe(lambda *args: "", "boot", []))
PY
echo 'Journal windows, pressure, blocked tasks and kernel victim attribution passed.'
