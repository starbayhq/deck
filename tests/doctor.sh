#!/usr/bin/env bash
# No real user bus, journal, processes or tool execution.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
./doctor.sh --help >/dev/null
for topic in memory oom stalls pressure crashes slice services jobs storage shell tool volume agents baseline; do
    [[ -n $(./doctor.sh --guide "$topic") ]]
done
for arg in --apply --compare --save-baseline '--observation=secret' '--agent-rules=secret' '--tool=./secret' '--storage=secret' '--slice=secret.service' '--usage'; do
    rc=0
    err=$(./doctor.sh --share "$arg" 2>&1) || rc=$?
    [[ $rc == 2 && $err != *secret* ]]
done

/usr/bin/python3 -IBS - <<'PY'
from contextlib import chdir, redirect_stdout
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path("lib").resolve()))
import doctor

def run(code, *args):
    sys.argv = ["doctor.sh", "--tool", "secret", "--slice", "secret.slice", "--storage", "/secret folder", *args]
    output = io.StringIO()
    with redirect_stdout(output):
        assert doctor.main() == code
    text = output.getvalue()
    assert "secret folder" not in text and "private" not in text
    result = json.loads(text) if "--json" in args or "--share" in args else text
    if "--share" in args:
        assert "secret" not in text
        assert all(set(c) == {"name", "status"} for c in result["checks"])
    return result


def get(report, name, subject=None):
    return next(c for c in report["checks"] if c["name"] == name and c.get("subject") == subject)


def fake(args, **kw):
    assert kw["cwd"] == "/" and kw["timeout"] <= 10 and kw["stdin"] == subprocess.DEVNULL
    assert kw["env"]["PATH"] == "/usr/bin" and "BASH_ENV" not in kw["env"]
    rc, out, err = 0, "", ""
    if args[0] == "journalctl":
        assert "--output-fields=_TRANSPORT" in args and "--system" in args
        if not any(a.startswith("--grep=") for a in args):
            out = "access"
        elif state == "broken":
            rc, err = 1, "private journal"
        elif state == "pressure":
            out = "private OOM message\n" * 101
        else:
            rc = 1
    elif args[0] == "bash":
        assert args[-1].name == "shortcuts.sh" and "if keys_active" in args[3]
        out = "yes" if state == "clean" else "no"
    elif args[0] == "stat":
        assert args[-1] in ("//.", "/tmp/.", "/secret folder/.", str(root) + "/.")
        out = ("tmpfs" if args[-1] == "/tmp/." else "btrfs") + " 4096 1000 "
        out += "20" if state == "pressure" else "800"
    elif args[0] == "du":
        assert args[-1] == "/secret folder/." and "--usage" in sys.argv
        if state == "broken":
            raise subprocess.TimeoutExpired(args, 10)
        out = "3000\tprivate folder"
    elif args[:3] == ("systemctl", "--user", "show"):
        assert args[-1] == "secret.slice" and "EffectiveMemoryHigh" in args[4]
        out = """ActiveState=active
NeedDaemonReload=no
ControlGroup=/user.slice/secret.slice
MemoryCurrent=100
MemoryPeak=240
EffectiveMemoryHigh=300
EffectiveMemoryMax=500
MemorySwapCurrent=0"""
        if state == "near-cap":
            out = out.replace("Current=100", "Current=480").replace("Peak=240", "Peak=490")
        if state == "pressure":
            out = out.replace("=300", "=600").replace("Reload=no", "Reload=yes")
        if state == "broken":
            out = "ActiveState=inactive"
    elif args[:3] == ("systemctl", "--user", "list-units"):
        assert "--state=failed" in args
        if state == "pressure":
            out = "private service name"
        elif state == "broken":
            rc, err = 1, "private bus error"
    elif args == ("omarchy", "shell", "shell", "ping"):
        if state == "pressure":
            raise subprocess.TimeoutExpired(args, 4)
        out = "ok"
    else:
        raise AssertionError(args)
    return subprocess.CompletedProcess(args, rc, out, err)


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    os.environ.clear()
    os.environ.update(HOME=tmp, PATH=tmp, BASH_ENV="private shell hook",
                      XDG_STATE_HOME=str(root / "state"), XDG_CONFIG_HOME=str(root / "config"),
                      MISE_DATA_DIR=str(root / "mise"), PNPM_HOME=str(root / "pnpm"))
    for name in ("git", "jq", "python3", "secret"):
        (root / name).touch(mode=0o700)
    doctor.PROC, doctor.CGROUP = root, root
    (root / "pressure").mkdir()
    (root / "meminfo").write_text("MemTotal: 100 kB\nMemAvailable: 80 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n")
    (root / "pressure/memory").write_text("some avg60=0.01\n")
    (root / "uptime").write_text("186400 0")
    group = root / "user.slice/secret.slice"
    group.mkdir(parents=True)
    (group / "memory.swap.max").write_text("max")
    (group.parent / "memory.swap.max").write_text("200")
    subprocess.run = fake
    state = "clean"
    assert "Workstation ok" in run(0)
    report = run(0, "--json", "--usage")
    assert report["status"] == "ok" and get(report, "memory")["available_bytes"] == 81920
    assert get(report, "slice", "secret.slice")["swap_max_bytes"] == 200
    assert get(report, "storage", "tmp")["ram_backed"]
    assert get(report, "storage", "storage-1")["used_bytes"] == 3000
    assert get(report, "tool", "secret")["status"] == "ok"
    # An unset PATH uses the system search path. An empty PATH searches the working directory.
    default = os.defpath
    os.defpath = tmp
    del os.environ["PATH"]
    with chdir(group):
        assert doctor.agents.tool("secret")["on_path"]
        os.environ["PATH"] = ""
        assert not doctor.agents.tool("secret")["on_path"]
    os.defpath = default
    os.environ["PATH"] = tmp
    # Inactive file cache can take raw usage over both thresholds without a large working set.
    state = "near-cap"
    stats = group / "memory.stat"
    warnings = ["near-cap", "throttling"]
    assert doctor.slice_limits("secret.slice")["issues"] == warnings
    for inactive, estimate, issues in [("400", 80, []), ("20", 460, warnings), ("480", 0, []),
                                       ("481", None, warnings), ("invalid", None, warnings)]:
        stats.write_text(f"anon 0\ninactive_file {inactive}\nactive_file 0\n")
        result = doctor.slice_limits("secret.slice")
        assert result["current_bytes"] == 480 and result["peak_bytes"] == 490
        assert result["working_set_bytes"] == estimate and result["issues"] == issues
    stats.unlink()
    state = "clean"
    # The terminal and an agent can see different executables. Never execute a fixture.
    rules = root / "secret rules"
    rules.write_text("private")
    common = root / ".agents/AGENTS.md"
    codex = root / ".codex/AGENTS.md"
    for path, target in [(common, rules), (codex, common)]:
        path.parent.mkdir()
        path.symlink_to(target)
    scope = ("--json", "--volume", "--agent-rules", str(rules), "--observation")
    selection = (*scope, "custom=ok")
    assert run(3, *selection, "--compare")["checks"][-1]["name"] == "baseline"
    assert get(run(3, *selection, "--since-baseline"), "oom")["status"] == "unavailable"
    assert not (root / "state").exists()
    boot = root / "sys/kernel/random/boot_id"
    boot.parent.mkdir(parents=True)
    boot.write_text("private-boot")
    events, pressure = group / "memory.events", group / "memory.pressure"
    events.write_text("high 956\nmax 8\noom 2\noom_kill 1\n")
    pressure.write_text("some avg10=0.00 total=50\nfull avg10=0.00 total=25\n")
    baseline = run(0, *selection, "--save-baseline")
    assert get(baseline, "agents", "codex")["state"] == "linked"
    assert get(baseline, "volume")["status"] == "ok"
    assert run(0, *selection, "--since-baseline")["baseline"] == baseline["saved"]
    assert all(c["change"] == "unchanged" for c in run(0, *selection, "--compare")["checks"])
    stored, = (root / "state/starbay-deck/doctor").glob("*.json")
    assert stored.stat().st_mode & 0o777 == 0o600 and stored.parent.stat().st_mode & 0o777 == 0o700
    assert all(value not in stored.read_text() for value in ("private", "secret", tmp, "custom", "detail"))
    assert "_identity" not in json.dumps(baseline)
    # High events and PSI are informational. A new hard-cap hit or OOM warrants inspection.
    events.write_text("high 959\nmax 8\noom 2\noom_kill 1\n")
    pressure.write_text("some avg10=0.00 total=1500\nfull avg10=0.00 total=60\n")
    sample = get(run(0, *selection, "--compare"), "slice", "secret.slice")
    assert sample["change"] == "activity" and sample["counter_state"] == "complete"
    assert sample["counter_delta"] == dict(high=3, max=0, oom=0, oom_kill=0, some_us=1450, full_us=35)
    events.write_text("high 959\nmax 10\noom 3\noom_kill 2\n")
    sample = get(run(1, *selection, "--compare"), "slice", "secret.slice")
    assert sample["change"] == "new" and sample["issues"] == ["events-max", "events-oom", "events-oom_kill"]
    run(1, *selection, "--since-baseline", "--share")
    boot.write_text("next-boot")
    assert get(run(0, *selection, "--compare"), "slice", "secret.slice")["counter_delta"] is None
    boot.write_text("private-boot")
    events.write_text("high 8\n")
    assert get(run(0, *selection, "--compare"), "slice", "secret.slice")["counter_state"] == "reset"
    events.write_text("high 956\n")
    pressure.unlink()
    assert get(run(0, *selection, "--compare"), "slice", "secret.slice")["counter_state"] == "partial"
    run(0, *selection, "--save-baseline")
    assert get(run(0, *selection, "--compare"), "slice", "secret.slice")["counter_state"] == "partial"
    # A second source on PATH is harmless until it takes precedence. Never execute the file.
    alt = root / "mise/installs/node/42/bin"
    alt.mkdir(parents=True)
    (alt / "secret").write_text(f'#!/bin/sh\n/usr/bin/touch "{root}/private"\n')
    (alt / "secret").chmod(0o700)
    alias = root / "alias"
    alias.mkdir()
    (alias / "secret").symlink_to(root / "secret")
    os.environ["PATH"] = os.pathsep.join([tmp, str(alias), str(alt)])
    tool = get(run(0, *selection, "--compare"), "tool", "secret")
    assert tool["sources"] == ["user","mise"] and tool["change"] == "unchanged"
    os.environ["PATH"] = os.pathsep.join([str(alt), tmp])
    tool = get(run(1, *selection, "--compare"), "tool", "secret")
    assert tool["sources"] == ["mise","user"] and tool["issues"] == ["executable-changed"]
    assert tool["change"] == "new" and not (root / "private").exists()
    os.environ["PATH"] = tmp
    # A pre-upgrade baseline still compares all existing checks without inventing activity.
    old = json.loads(stored.read_bytes())
    del old["samples"]
    stored.write_text(json.dumps(old))
    assert all(c["change"] == "unchanged" for c in run(0, *selection, "--compare")["checks"])
    # A baseline taken in an agent still compares unrelated checks from a normal terminal.
    account = root / "private-account"
    account.mkdir()
    (account / "AGENTS.md").symlink_to(common)
    # Switching accounts cannot resolve a broken link in the original account.
    os.environ["CODEX_HOME"] = str(root / "private-missing")
    assert "saved" in run(1, *selection, "--save-baseline")
    assert all(value not in stored.read_text() for value in ("private", tmp))
    assert get(run(1, *selection, "--compare"), "agents", "codex-active")["change"] == "unchanged"
    os.environ["CODEX_HOME"] = str(account)
    changed = run(0, *selection, "--compare")
    active = get(changed, "agents", "codex-active")
    assert active["change"] == "unverified" and active["state"] == "linked" and active["previous"] == "warning"
    assert get(changed, "agents", "codex")["change"] == "unchanged"
    assert "_identity" not in json.dumps(changed)
    assert "saved" in run(0, *selection, "--save-baseline")
    del os.environ["CODEX_HOME"]
    changed = run(3, *scope, "custom=warning", "--compare")
    assert get(changed, "agents", "codex-active")["change"] == "unverified"
    assert get(changed, "observation", "custom")["change"] == "new"
    assert "saved" in run(0, *selection, "--save-baseline")
    codex.unlink()
    codex.write_text("private")
    (root / ".claude").mkdir()
    (root / ".claude/CLAUDE.md").symlink_to("absent")
    os.environ["CODEX_HOME"] = str(root / "private-missing")
    assert get(run(1, *selection), "agents", "codex-active")["state"] == "missing"
    del os.environ["CODEX_HOME"]
    (root / ".local/bin").mkdir(parents=True)
    (root / "secret").rename(root / ".local/bin/secret")
    changed = run(1, *scope, "custom=warning", "--compare")
    assert get(changed, "agents", "codex")["state"] == "separate"
    assert get(changed, "agents", "claude")["change"] == "added"
    assert get(changed, "agents", "claude")["state"] == "broken"
    assert get(changed, "tool", "secret")["found_elsewhere"]
    assert get(changed, "tool", "secret")["change"] == "new"
    assert get(changed, "observation", "custom")["change"] == "new"
    assert get(changed, "tool", "secret")["guide"] == "docs/doctor.md#missing-tools"
    assert "saved" in run(1, *scope, "custom=warning", "--save-baseline")
    codex.unlink()
    codex.parent.rmdir()
    (root / ".local/bin/secret").rename(root / "secret")
    changed = run(1, *selection, "--compare")
    assert get(changed, "agents", "codex")["state"] == "missing"
    assert get(changed, "agents", "codex")["change"] == "new"
    assert get(changed, "observation", "custom")["change"] == "resolved"
    assert get(changed, "tool", "secret")["change"] == "resolved"
    saved = stored.read_bytes()
    assert "saved" not in run(3, *scope, "custom=unavailable", "--save-baseline")
    assert stored.read_bytes() == saved
    assert get(run(3, *scope, "custom=unavailable", "--compare"), "observation", "custom")["change"] == "unverified"
    assert "baseline" not in run(3, *selection, "--compare", "--usage")
    stored.unlink()
    stored.symlink_to(rules)
    assert "saved" not in run(3, *selection, "--save-baseline") and rules.read_text() == "private"
    run(1, *selection, "--share")
    # A new incident during a previous warning is still new.
    old = dict(name="oom", status="warning", latest_us=11)
    doctor.health_state.compare([old], {"started_us": 10, "rows":{doctor.health_state.key(old): ["warning", []]}})
    assert old["change"] == "new"
    # An existing threshold warning must not mask an additional problem.
    original = dict(name="slice", subject="secret.slice", status="warning", issues=["high-above-max"])
    later = dict(original, issues=[*original["issues"], "needs-reload"])
    doctor.health_state.compare([later], {"started_us": 10, "rows":{doctor.health_state.key(original):
                                ["warning", original["issues"]]}})
    assert later["change"] == "new"
    for pid, started, parent, group_name, name in [
            (10, 0, 1, "app.scope", "vite"), (11, 1000, 1, "managed.service", "ruby"),
            (12, 120000, 1, "recent.scope", "node-MainThread"), (13, 100, 10, "child.scope", "MainThread"),
            (14, 100, 1, "app.scope", "node-MainThread"), (15, 100, 1, "app.scope", "MainThread"),
            (16, 100, 1, "app.scope", "ruby"), (17, 100, 1, "app.scope", "other")]:
        folder = root / str(pid)
        folder.mkdir()
        (folder / "comm").write_text(name)
        start = started * os.sysconf("SC_CLK_TCK")
        (folder / "stat").write_text(f"{pid} (a ) b) S {parent} " + "0 " * 17 + str(start))
        (folder / "cgroup").write_text("0::/" + group_name)
    state = "pressure"
    (root / "pressure/memory").write_text("some avg60=12.34\n")
    (root / "secret").unlink()
    report = run(1, "--json")
    assert report["status"] == "warning"
    assert all(get(report, key)["status"] == "warning" for key in ("jobs", "shell", "oom", "services", "memory"))
    assert get(report, "jobs")["candidates"] == 4
    assert get(report, "oom")["truncated"] and get(report, "services")["failed"] == 1
    assert get(report, "slice", "secret.slice")["needs_reload"]
    assert get(report, "storage", "root")["status"] == get(report, "tool", "secret")["status"] == "warning"
    assert "used_bytes" not in get(report, "storage", "storage-1")
    shared = run(1, "--json", "--share")
    assert shared == dict(status="warning", checks=[dict(name=c["name"], status=c["status"]) for c in report["checks"]])
    state = "broken"
    (root / "meminfo").unlink()
    report = run(3, "--json", "--usage")
    assert report["status"] == "partial"
    for key in ("oom", "memory", "services"):
        assert get(report, key)["status"] == "unavailable"
    assert get(report, "slice", "secret.slice")["status"] == "unavailable"
    assert get(report, "storage", "storage-1")["free_bytes"] > 0
    assert get(report, "storage", "storage-1")["status"] == "unavailable"
    assert get(report, "shell")["status"] == "ok"
    assert run(3, "--share")["status"] == "partial"
PY
echo "Workstation doctor, resource limits, partial reports and sharing passed."
