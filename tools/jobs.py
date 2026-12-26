#!/usr/bin/python3 -IBS
"""Run trusted foreground commands as time-limited background user services."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import signal
import stat
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))
from health_state import save, timestamp

ID = r"[a-f0-9]{16}"
RESOURCES = ("MemoryCurrent", "MemoryPeak", "MemorySwapCurrent", "CPUUsageNSec", "TasksCurrent")
ERRORS = (OSError, ValueError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError)


def unit(folder):
    return f"deck-job-{folder.name}.service"


def private(path):
    info = path.lstat()
    if (not path.is_absolute() or path.resolve() != path or info.st_uid != os.getuid()
            or info.st_mode & 0o077 or not stat.S_ISDIR(info.st_mode)):
        raise ValueError


def manager(folder):
    props = ",".join(("InvocationID", "ActiveState", "MainPID", "ControlGroup", *RESOURCES))
    result = subprocess.check_output(
        ["/usr/bin/systemctl", "--user", "show", "--no-pager", "--property=" + props, unit(folder)],
        stderr=subprocess.DEVNULL, text=True, timeout=5)
    return dict(line.split("=", 1) for line in result.splitlines())


class Stopped(Exception):
    pass


def stop_request(signum, frame):
    raise Stopped


def worker(folder):
    # Only the requested transient service may consume this private request.
    private(folder)
    if (not re.fullmatch(ID, folder.name) or not re.fullmatch("[0-9a-f]{32}", os.environ["INVOCATION_ID"])
            or not Path("/proc/self/cgroup").read_text().strip().endswith("/" + unit(folder))):
        raise ValueError
    request = folder / "request"
    args, env, limits = json.loads(request.read_bytes())
    request.unlink()
    state = folder / "state"
    record = dict(id=folder.name, started=timestamp(), limits=limits, invocation=os.environ["INVOCATION_ID"],
                  pid=os.getpid(), status="running")
    signal.signal(signal.SIGUSR1, stop_request)
    try:
        with (folder / "output.log").open("xb") as log:
            task = subprocess.Popen(args, env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        save(state, record)
        record.update(status="finished", exit_code=task.wait(timeout=limits["seconds"]))
    except OSError:
        record["status"] = "failed"
    except Stopped:
        record["status"] = "stopped"
    except subprocess.TimeoutExpired:
        record["status"] = "expired"
    # The service's KillMode collects any remaining workers when we exit.
    save(state, dict(record, ended=timestamp()))


def start(folder, args, limits):
    folder.mkdir(mode=0o700)
    # Avoid putting the command, its arguments or the caller's environment in the unit.
    request = folder / "request"
    env = dict(HOME=str(Path.home()), PATH=os.environ["PATH"], LANG="C.UTF-8")
    request.write_text(json.dumps([args, env, limits]))
    try:
        subprocess.run([
            "/usr/bin/systemd-run", "--user", "--quiet", "--collect", "--no-ask-password",
            "--same-dir", "--slice-inherit", "--expand-environment=no", "--service-type=exec",
            "--unit=" + unit(folder), "--description=Deck background job",
            "-p", "KillMode=control-group", "-p", "TimeoutStopSec=2s", "-p", "UMask=0077",
            "-p", "StandardOutput=null", "-p", "StandardError=null",
            "-p", f'RuntimeMaxSec={limits["seconds"] + 5}',
            *(f"--property={k}={v}" for k, v in limits.items() if k != "seconds"),
            "--", "/usr/bin/python3", "-IBS", Path(__file__).resolve(), "--worker", folder
        ], stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=10)
        deadline = time.monotonic() + 5
        while not (folder / "state").exists() and time.monotonic() < deadline:
            time.sleep(.05)
    finally:
        request.unlink(missing_ok=True)
        if not (folder / "state").exists() and not any(folder.iterdir()):
            folder.rmdir()


def record(folder):
    private(folder)
    state = folder / "state"
    info = state.lstat()
    if (not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077 or info.st_nlink != 1
            or info.st_uid != os.getuid()):
        raise ValueError
    row = json.loads(state.read_bytes())
    if not isinstance(row, dict) or row["id"] != folder.name:
        raise ValueError
    return row.pop("invocation"), row.pop("pid"), row


def preview_http(group, port):
    # Check every socket before sending a request, including shared or wildcard listeners.
    def owns_port():
        rows = subprocess.check_output(
            ["/usr/bin/ss", "-H", "-ltn", "--cgroup", f"sport = :{port}"],
            stderr=subprocess.DEVNULL, text=True, timeout=2).splitlines()
        return group and rows and all(line.split()[3:] == [
            f"127.0.0.1:{port}", "0.0.0.0:*", f"cgroup:{group}"] for line in rows)

    if not owns_port():
        return "no-owned-listener"
    probe = subprocess.run([
        "/usr/bin/curl", "-q", "--silent", "--noproxy", "*", "--max-time", "3",
        "--output", "/dev/null", "--write-out", "%{http_code}", f"http://127.0.0.1:{port}/"
    ], env={}, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=4)
    return probe.stdout if not probe.returncode and owns_port() else "unavailable"


def status(folder, stop=False, port=None):
    invocation, pid, row = record(folder)
    if row["status"] != "running":
        return row
    live = manager(folder)
    # A short command can finish between the state read and the manager query.
    confirmed, worker_pid, row = record(folder)
    if row["status"] != "running":
        return row
    if (invocation, pid) != (confirmed, worker_pid):
        row["status"] = "unverified"
    elif live["ActiveState"] in ("inactive", "failed"):
        row["status"] = "interrupted"
    elif live["InvocationID"] != invocation or int(live["MainPID"]) != pid:
        row["status"] = "unverified"
    elif stop:
        # Pin the worker, then recheck its invocation. Never stop by name or by PID alone.
        fd = os.pidfd_open(pid)
        try:
            current = manager(folder)
            if current["InvocationID"] != invocation or int(current["MainPID"]) != pid:
                raise ValueError
            signal.pidfd_send_signal(fd, signal.SIGUSR1)
        finally:
            os.close(fd)
        deadline = time.monotonic() + 6
        while manager(folder)["ActiveState"] not in ("inactive", "failed"):
            if time.monotonic() >= deadline:
                raise ValueError
            time.sleep(.1)
        return status(folder)
    else:
        row["usage"] = {k: int(live[k]) for k in RESOURCES if live.get(k, "").isdigit()}
        if port is not None:
            code = preview_http(live["ControlGroup"], port)
            row = status(folder)
            row["http"] = code
    return row


def inventory(root):
    rows = []
    for folder in sorted(root.iterdir()) if root.exists() else []:
        if re.fullmatch(ID, folder.name):
            try:
                rows.append(status(folder))
            except ERRORS:
                rows.append(dict(id=folder.name, status="unavailable"))
    return dict(jobs=rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False,
        epilog="Preview or start with --high 512M --max 1G --swap 0 --seconds 600 -- COMMAND [ARG...]")
    parser.add_argument("action", choices=["preview", "start", "list", "status", "verify", "stop"])
    parser.add_argument("id", nargs="?")
    parser.add_argument("--port", type=int, help="Verify a running job's HTTP preview on 127.0.0.1")
    for flag in ("high", "max", "swap", "seconds"):
        parser.add_argument("--" + flag)
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--capacity", action="store_true", help="Check headroom and start only if the budget fits")
    argv = sys.argv[1:]
    split = argv.index("--") if "--" in argv else len(argv)
    options = parser.parse_args(argv[:split])
    if options.port is not None and (options.action != "verify" or not 1 <= options.port <= 65535):
        parser.error("Use verify ID --port 1..65535.")
    command = argv[split + 1:]
    launching = options.action in ("preview", "start")
    rc = 0
    if launching:
        from capacity import assess, exit_code, valid_limits, valid_seconds

        if (options.id or not command or not command[0]
                or not valid_limits(options.high, options.max, options.swap) or not valid_seconds(options.seconds)):
            parser.error("Choose --high SIZE --max SIZE --swap SIZE --seconds 1..86400 -- COMMAND [ARG...]")
        limits = dict(MemoryHigh=options.high, MemoryMax=options.max, MemorySwapMax=options.swap,
                      seconds=int(options.seconds))
        if options.capacity:
            report = assess(options.high, options.max, options.swap)
            rc = exit_code(report)
    elif (options.capacity or split != len(argv)
          or any(v is not None for v in (options.high, options.max, options.swap, options.seconds))
          or (options.id is not None if options.action == "list" else not re.fullmatch(ID, options.id or ""))):
        parser.error("Use list, status ID, verify ID or stop ID.")
    root = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "starbay-deck/jobs"
    try:
        if not root.is_absolute() or root.resolve() != root:
            raise ValueError
        if options.action == "start" and not rc:
            root.mkdir(mode=0o700, parents=True, exist_ok=True)
        if root.exists():
            private(root)
        if options.action == "preview":
            result = dict(status="preview", limits=limits, inherit_slice=True, same_dir=True, inherit_path=True)
        elif rc:
            result = dict(status="blocked", limits=limits)
        elif options.action == "list":
            result = inventory(root)
        else:
            folder = root / (options.id or secrets.token_hex(8))
            if launching:
                start(folder, command, limits)
            result = status(folder, options.action == "stop", options.port)
    except ERRORS:
        result = dict(status="unavailable", detail="Check the job ID, private state and systemd user manager.")
    if options.capacity:
        result["capacity"] = report
    if options.action == "verify":
        if options.port is None:
            result["ready"] = result["status"] == "finished" and result.get("exit_code") == 0
        else:
            result["ready"] = result["status"] == "running" and result.get("http", "").startswith("2")
        rc = 0 if result["ready"] else 1
    if options.json:
        print(json.dumps(result))
    else:
        for row in result.get("jobs", [result]):
            print("  ".join(f"{key}={value}" for key, value in row.items()))
    if result.get("status") in ("interrupted", "failed") or any(
            row["status"] in ("unavailable", "unverified") for row in result.get("jobs", [result])):
        return 3
    return rc


if __name__ == "__main__":
    os.umask(0o077)
    if os.geteuid() == 0:
        sys.exit("Run as an ordinary user.")
    if len(sys.argv) == 3 and sys.argv[1] == "--worker":
        worker(Path(sys.argv[2]))
    else:
        sys.exit(main())
