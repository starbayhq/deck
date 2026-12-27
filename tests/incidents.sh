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
from pathlib import Path
import tempfile
sys.path.insert(0, "lib")
from incidents import KERNEL, OOMD, probe, previous_boot, persistent


def command(*args, no_match=False):
    calls.append(args)
    assert args[:5] == ("journalctl", "--system", "--no-pager", "--output=json", "--output-fields=_TRANSPORT")
    if args[5:] in (("-n1", KERNEL), ("-b-1", "-n1", KERNEL)):
        return "access"
    assert args[5] == window and args[7] == "--case-sensitive=no" and no_match
    assert args[6] in ("-n1", "-n101") and args[9:] in ((KERNEL,), (OOMD,), (KERNEL, "+", OOMD))
    pattern = args[8].removeprefix("--grep=")
    if fail and "blocked" in pattern:
        raise subprocess.TimeoutExpired(args, 4)
    matches = [json.dumps({"__REALTIME_TIMESTAMP": str(i), "__CURSOR": "private"})
               for i, (source, msg) in enumerate(events, 1)
               if source in args[9:] and re.search(pattern, msg, re.I)]
    return "\n".join(matches[-int(args[6][2:]):])


uid = os.getuid()
path = f"oom-kill:global_oom,task_memcg=/user.slice/user-{uid}.slice/user@{uid}.service/app.slice"
window = "--since=-7days"
fail = False
calls = []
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

# A timeout attributing one slice must not discard confirmed kills or other slices.
def partial(*args, **kwargs):
    if any("absent" in arg for arg in args):
        raise subprocess.TimeoutExpired(args, 4)
    return command(*args, **kwargs)


affected = probe(partial, "-7days", ["app.slice", "absent.slice", "build.slice"])[0]
assert affected["status"] == "unavailable" and affected["reports"] == 3
assert affected["victim_slices"] == {"app.slice": 4, "build.slice": 1}
assert affected["latest_us"] == 3 and "absent.slice" in affected["detail"]
assert "private" not in json.dumps(affected)

window = "-b"
events = [(KERNEL, "routine"), (OOMD, "routine")]
calls.clear()
assert all(row["status"] == "ok" and row["latest_us"] is None for row in probe(command, "boot", []))
assert len(calls) == 2  # Check access and search once when there are no indicators.
for source, message, index in [(KERNEL, "INFO: task x blocked for more than 60 seconds", 1),
                               (OOMD, "Killed /private due to memory pressure", 0),
                               (OOMD, "Memory pressure for /private is 5% > 4%", 2)]:
    events = [(source, message)]
    assert probe(command, "boot", [])[index]["reports"] == 1
window = "--since=@100"
events = [(KERNEL, "Out of memory: Killed process 10")] * 120
fail = True
oom, stalls, pressure = probe(command, "@100", [])
assert oom["reports"] == oom["system"] == 100 and oom["truncated"] and oom["latest_us"] == 120
assert stalls["status"] == "unavailable" and pressure["status"] == "ok"
assert all(row["status"] == "unavailable" for row in probe(lambda *args: "", "boot", []))
window = "-b-1"
events = [(KERNEL, "unrelated")]
calls.clear()
assert previous_boot(command)["status"] == "ok" and len(calls) == 2
events = [(KERNEL, msg) for msg in ("Kernel panic - not syncing: private", "GPU HANG",
          "NVRM: Xid", "[Hardware Error]: private", "NETDEV WATCHDOG", "unrelated")]
result = previous_boot(command)
assert result["latest_us"] == 5 and result["gpu"] == 2 and result["hardware"] == result["driver"] == 1
assert "private" not in json.dumps(result)
undated = previous_boot(lambda *args, **kwargs: '{"__REALTIME_TIMESTAMP":null}')
assert undated["status"] == "warning" and undated["latest_us"] is None
try:
    previous_boot(lambda *args: "")
    raise AssertionError("No previous boot must not look healthy")
except OSError:
    pass
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    assert persistent(root)["status"] == "ok"
    (root / "123").mkdir()
    (root / "123/dmesg.txt").write_text("private Oops: " + os.uname().release)
    (root / "dmesg-old").write_text("GPU reset " + os.uname().release + "-older")
    (root / "dmesg-link").symlink_to(root / "dmesg-old")
    (root / "dmesg-empty").mkdir()
    (root / "456").symlink_to(root / "123")
    result = persistent(root)
    assert result["matching_files"] == result["files"] == 2 and result["current_kernel_matches"] == 1
    assert result["status"] == "warning" and "private" not in json.dumps(result)
PY
echo 'Journal windows, pressure, blocked tasks and kernel victim attribution passed.'
