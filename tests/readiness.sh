#!/usr/bin/env bash
# Synthetic agent homes, hardware and private maintenance results. No user services.
set -euo pipefail
cd -P -- "$(dirname -- "$0")/.."
/usr/bin/python3 -IBS - <<'PY'
import json, os, sys, tempfile
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0, "tools")
import readiness as r

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    os.environ.update(HOME=tmp, CODEX_HOME=tmp+"/alternate", PATH=tmp)
    skills = root / "alternate/skills"
    (skills / "linked").mkdir(parents=True)
    (skills / "linked/SKILL.md").symlink_to(root / "guide")
    (skills / "broken").symlink_to(root / "absent")
    (root / "guide").write_text("private")
    row = r.capabilities(SimpleNamespace(skill=["codex:linked", "codex:broken"], tool=["missing"]))
    assert row["status"] == "review" and row["skills"] == {"codex:linked":"readable","codex:broken":"broken"}
    assert row["missing_tools"] == ["missing"] and tmp not in str(row)

    # A PATH hit can fail, and a checkout can shadow a system command.
    installs = root / ".local/share/mise/installs"
    node, go = installs / "node/24/bin/node", installs / "go/1.25/bin/go"
    for exe in (node, go, root / "ruby"):
        exe.parent.mkdir(parents=True, exist_ok=True)
        exe.touch(mode=0o700)
    os.environ["PATH"] = f"{root}:{node.parent}:{go.parent}"
    def version(exe, arg, env):
        assert exe in (node, go) or exe.parent == Path("/usr/bin")
        assert env["MISE_OFFLINE"] == "1" and env["PATH"] == "/usr/bin"
        return "go version go1.25.1 linux/amd64" if arg == "version" else "private"
    r.output = version
    result = r.versions(["node"])
    assert result["agent"]["ruby"] == "untrusted" and "private" not in str(result)
    assert result["status"] == "review" and result["agent"]["node"] == "unusable"
    assert result["agent"]["go"] == "1.25.1" and r.versions(["go"])["status"] == "ok"
    path, default = os.environ.pop("PATH"), os.defpath
    os.defpath = str(go.parent)
    assert r.versions(["go"])["agent"]["go"] == "1.25.1"
    os.environ["PATH"] = ""
    assert r.versions(["go"])["agent"]["go"] == "missing"
    os.environ["PATH"], os.defpath = path, default

    # A second kernel is harmless. Losing the running kernel's files is significant.
    for release in (os.uname().release, "alternate-kernel"):
        (root / release).mkdir()
        for file in ("pkgbase", "vmlinuz"):
            (root / release / file).touch()
    assert r.kernel(root)["status"] == "ok"
    (root / os.uname().release / "vmlinuz").unlink()
    (root / "123").mkdir()
    (root / "123/comm").write_text("editor\n")
    (root / "123/exe").symlink_to("/private/editor (deleted)")
    assert r.kernel(root)["status"] == "review" and r.applications(["editor"], root)["replaced"] == ["editor"]

    def output(command, *args, **kwargs):
        if command == "/usr/bin/vulkaninfo":
            return "deviceType = PHYSICAL_DEVICE_TYPE_CPU"
        if command.name == "jobs.py":
            data = json.dumps({"jobs":[{"status":s} for s in ("running","finished","unverified")]})
            raise r.subprocess.CalledProcessError(3, command, output=data)
        return json.dumps({"pending":{"private":"pending-reboot"}})
    r.output = output
    assert r.jobs() == dict(status="unavailable",running=1,unknown=1)
    assert r.maintenance() == dict(status="review",pending=1,reboot=1,restart=0)
    assert r.gpu()["status"] == "review"
    bat = root / "power/BAT0"
    bat.mkdir(parents=True)
    for name, value in [("type","Battery"),("charge_full","750"),("charge_full_design","1000")]:
        (bat / name).write_text(value)
    assert r.battery(bat.parent) == dict(status="review", minimum_full_percent_of_design=75)
PY
echo 'Agent paths, restart impact and hardware checks passed.'
