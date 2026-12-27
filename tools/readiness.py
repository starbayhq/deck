#!/usr/bin/python3 -IBS
"""Check local prerequisites or review the impact of restarting. Never restart anything."""
import argparse
from functools import cache
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS.parent / "lib"))
import agents


def row(review=False, **data):
    return dict(status="review" if review else "ok", **data)


def kernel(root=Path("/usr/lib/modules")):
    # Another kernel flavour does not mean the running one needs a reboot.
    running = os.uname().release
    installed = sorted(p.parent.name for p in root.glob("*/pkgbase")
                       if p.is_file() and (p.parent / "vmlinuz").is_file())
    if not installed:
        raise OSError
    return row(running not in installed, running=running, installed=installed)


def applications(names, proc=Path("/proc")):
    # Only inspect the user's selected executable links, never arguments or environment.
    replaced, unreadable = set(), set()
    for folder in proc.iterdir():
        if not folder.name.isdecimal():
            continue
        try:
            if folder.stat().st_uid != os.getuid():
                continue
            name = (folder / "comm").read_text().rstrip("\n")
            if name not in names:
                continue
            try:
                if os.readlink(folder / "exe").endswith(" (deleted)"):
                    replaced.add(name)
            except PermissionError:
                unreadable.add(name)
        except (FileNotFoundError, ProcessLookupError):
            continue
    return dict(status="unavailable" if unreadable else "review" if replaced else "ok",
                replaced=sorted(replaced), unreadable=sorted(unreadable))


def output(*cmd, **kwargs):
    return subprocess.check_output(cmd, cwd="/", timeout=8, stdin=subprocess.DEVNULL,
                                   stderr=subprocess.DEVNULL, text=True, **kwargs)


def jobs():
    try:
        data = output(TOOLS / "jobs.py", "list", "--json")
    except subprocess.CalledProcessError as error:
        if error.returncode != 3:
            raise
        data = error.output  # Unverified records must not hide known active jobs.
    rows = json.loads(data)["jobs"]
    if not isinstance(rows, list):
        raise ValueError
    states = [r["status"] for r in rows]
    count = states.count("running")
    unknown = sum(s not in ("running", "finished", "failed", "expired", "interrupted", "stopped") for s in states)
    return dict(status="unavailable" if unknown else "review" if count else "ok", running=count, unknown=unknown)


def maintenance():
    pending = json.loads(output(TOOLS / "maintenance.py", "--json"))["pending"]
    # The user's step labels are private.
    states = list(pending.values())
    return row(bool(states), pending=len(states), reboot=states.count("pending-reboot"),
               restart=states.count("pending-restart"))


def skill(spec):
    target, name = spec.split(":")
    home = Path.home()
    roots = {"shared": home / ".agents", "codex": os.getenv("CODEX_HOME") or home / ".codex",
             "claude": os.getenv("CLAUDE_CONFIG_DIR") or home / ".claude",
             "pi": os.getenv("PI_CODING_AGENT_DIR") or home / ".pi/agent"}
    folder = Path(roots[target]) / "skills" / name
    if not folder.is_absolute():
        raise ValueError
    path = folder / "SKILL.md"
    try:
        path.resolve(strict=True)
    except FileNotFoundError:
        return "broken" if path.is_symlink() or (folder.is_symlink() and not folder.exists()) else "missing"
    return "readable" if path.is_file() and os.access(path, os.R_OK) else "unreadable"


def capabilities(args):
    skills = {s: skill(s) for s in args.skill}
    missing = [name for name in args.tool if not agents.tool(name)["on_path"]]
    helpers = [name for name in ("jobs.py", "run-limited.sh", "run-scratch.py", "run-gui.py", "workspace.py")
               if not (TOOLS / name).is_file() or not os.access(TOOLS / name, os.X_OK)]
    return row(missing or helpers or any(s != "readable" for s in skills.values()),
               skills=skills, missing_tools=missing, missing_helpers=helpers)


def versions(required):
    # Probe only known runtimes, from / with a disposable home. Never run arbitrary --tool values.
    names = ("ruby", "bundle", "node", "pnpm", "go", "bun")
    mise = Path.home() / ".local/share/mise"

    @cache  # The agent and GUI often select the same executable in this check.
    def probe(name, found):
        if not found:
            return "missing"
        exe = Path(found)
        if exe.parent == Path("/bin") and exe.parent.resolve() == Path("/usr/bin"):
            exe = Path("/usr/bin") / name
        target = exe.resolve(strict=True)
        runtime = "ruby" if name == "bundle" else name
        if exe == mise / "shims" / name and target == Path("/usr/bin/mise"):
            pass  # mise selects the tool by the shim's name.
        elif (target.parent.parent.parent == mise / "installs" / runtime
              and target.parent.name == "bin" and target.name == name):
            exe = target
        elif exe != Path("/usr/bin") / name:
            return "untrusted"
        try:
            text = output(exe, "version" if name == "go" else "--version", env=env)
        except (OSError, ValueError, subprocess.SubprocessError):
            return "unusable"
        match = re.match(r"(?:ruby |go version go|Bundler version |v)?(\d+\.\d+(?:\.\d+)?)(?:\s|$)", text)
        return match[1] if match else "unusable"

    with tempfile.TemporaryDirectory() as tmp:
        env = dict(HOME=tmp, PATH="/usr/bin", LANG="C.UTF-8", GOTOOLCHAIN="local",
                   BUNDLE_IGNORE_CONFIG="1", BUNDLE_DISABLE_VERSION_CHECK="true",
                   COREPACK_ENABLE_NETWORK="0", npm_config_offline="true",
                   MISE_SAFE="1", MISE_OFFLINE="1", MISE_AUTO_INSTALL="false", MISE_EXEC_AUTO_INSTALL="false",
                   MISE_DATA_DIR=str(mise), MISE_CONFIG_DIR=str(Path.home() / ".config/mise"))
        path = os.environ.get("PATH", os.defpath)
        agent = {n: probe(n, shutil.which(n, path=path)) for n in names}
        gui = {n: probe(n, shutil.which(n, path="/usr/bin")) for n in names}
    return row(any(agent[n] in ("missing", "unusable", "untrusted") for n in names if n in required),
               agent=agent, gui=gui)


def gui():
    # Match the isolated runner's fixed PATH. Never launch the browser or compositor.
    missing = [name for name in ("systemd-run", "systemctl", "dbus-daemon", "sway", "grim")
               if not shutil.which(name, path="/usr/bin")]
    if not any(shutil.which(name, path="/usr/bin") for name in ("chromium", "google-chrome-stable", "google-chrome")):
        missing.append("chromium-browser")
    if "systemctl" not in missing:
        try:
            output("/usr/bin/systemctl", "--user", "show", "-p", "Version")
        except (OSError, subprocess.SubprocessError):
            missing.append("user-manager")
    return row(missing, missing=missing)


def gpu():
    data = output("/usr/bin/vulkaninfo", "--summary", env=dict(
        PATH="/usr/bin", HOME="/nonexistent", LC_ALL="C", MESA_SHADER_CACHE_DISABLE="true",
        __GL_SHADER_DISK_CACHE="0"))
    devices = re.findall(r"deviceType\s*=\s*(?:VK_)?PHYSICAL_DEVICE_TYPE_(\w+)", data)
    if not devices:
        raise ValueError
    hardware = sum(d in ("INTEGRATED_GPU", "DISCRETE_GPU") for d in devices)
    return row(not hardware, hardware_devices=hardware)


def battery(root=Path("/sys/class/power_supply")):
    levels = []
    for device in root.iterdir():
        if (device / "type").read_text().strip() != "Battery":
            continue
        if (device / "scope").exists() and (device / "scope").read_text().strip() == "Device":
            continue
        unit = "energy" if (device / "energy_full_design").exists() else "charge"
        full = int((device / (unit + "_full")).read_text())
        design = int((device / (unit + "_full_design")).read_text())
        if design <= 0 or full <= 0:
            raise ValueError
        levels.append(100 * full // design)
    if not levels:
        raise OSError
    return row(min(levels) < 80, minimum_full_percent_of_design=min(levels))


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    modes = parser.add_subparsers(dest="mode", required=True)
    restart = modes.add_parser("restart", allow_abbrev=False)
    restart.add_argument("--app", action="append", default=[], help="Exact process name, up to 15 characters")
    restart.add_argument("--policy", choices=("loaded", "restart", "stopped", "unknown"))
    agent = modes.add_parser("agents", allow_abbrev=False)
    agent.add_argument("--skill", action="append", default=[], help="shared, codex, claude or pi followed by :name")
    agent.add_argument("--tool", action="append", default=[])
    agent.add_argument("--versions", action="store_true", help="Probe known runtime versions on PATH and in /usr/bin")
    for option in ("gui", "gpu", "battery"):
        agent.add_argument("--" + option, action="store_true")
    for mode in (agent, restart):
        mode.add_argument("--json", action="store_true")
    args = parser.parse_args()
    checks = {}

    def check(name, probe, *params):
        try:
            checks[name] = probe(*params)
        except (OSError, ValueError, RuntimeError, TypeError, KeyError, AttributeError, subprocess.SubprocessError):
            checks[name] = dict(status="unavailable")

    if args.mode == "restart":
        if any(not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.+-]{0,14}", a) for a in args.app):
            parser.error("Use a short executable name.")
        check("kernel", kernel)
        check("jobs", jobs)
        check("maintenance", maintenance)
        if args.app:
            check("applications", applications, args.app)
        if args.policy:
            checks["policy"] = dict(state=args.policy, status={"loaded": "ok", "restart": "review",
                                    "stopped": "ok", "unknown": "unavailable"}[args.policy])
    else:
        if (any(not re.fullmatch(r"(shared|codex|claude|pi):[\w-][\w.-]*", s) for s in args.skill)
                or any(not re.fullmatch(r"[\w][\w.+-]*", t) for t in args.tool)):
            parser.error("Use a skill target and name, or a tool name without a path.")
        check("agents", capabilities, args)
        if args.versions:
            check("versions", versions, args.tool)
        for name, probe in (("gui", gui), ("gpu", gpu), ("battery", battery)):
            if getattr(args, name):
                check(name, probe)
    states = {item["status"] for item in checks.values()}
    status = "partial" if "unavailable" in states else "review" if "review" in states else "ok"
    print(json.dumps(dict(status=status, checks=checks), indent=None if args.json else 2))
    return {"ok": 0, "review": 1, "partial": 3}[status]


if __name__ == "__main__":
    sys.exit(main())
