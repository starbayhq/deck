"""Optional private state for the doctor and the maintenance log."""
from contextlib import contextmanager
import datetime
import fcntl
import hashlib
import json
import os
import re
from pathlib import Path
import stat
import tempfile


def timestamp():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")


@contextmanager
def state_file(name, write=False):
    root = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "starbay-deck/doctor"
    if not root.is_absolute() or root.resolve() != root:
        raise ValueError
    if write:
        root.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = root.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError
    # Serialize read/modify/replace, including first creation. Never lock the old inode.
    fd = os.open(root, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX if write else fcntl.LOCK_SH)
        path = root / name
        try:
            info = path.lstat()
        except FileNotFoundError:
            if not write:
                raise
        else:
            if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                    or info.st_nlink != 1 or info.st_mode & 0o077):
                raise ValueError
        yield path
    finally:
        os.close(fd)


def save(path, data):
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        new = Path(tmp) / "new"
        new.touch(mode=0o600)
        with new.open("w") as stream:
            json.dump(data, stream)
            stream.flush()
            os.fsync(stream.fileno())
        new.replace(path)


def baseline_name(args):
    # Keep a different baseline for each selection without storing the paths or tool names.
    selection = [args.slice, args.storage, args.usage, args.volume, args.tool, args.agents, args.agent_rules,
                 sorted(args.observation), args.since_boot]
    return hashlib.sha256(json.dumps(selection).encode()).hexdigest() + ".json"


def snapshot(args, checks, started_us):
    # Remember which optional harnesses to recheck even if their directories disappear.
    data = dict(time=timestamp(), started_us=started_us,
                agents=[c["subject"] for c in checks if c["name"] == "agents"],
                rows={key(c): [c["status"], c.get("issues", [])] for c in checks})
    with state_file(baseline_name(args), write=True) as path:
        save(path, data)
    return data["time"]


def key(item):
    return hashlib.sha256(json.dumps([item["name"], item.get("subject")]).encode()).hexdigest()


def load(args):
    with state_file(baseline_name(args)) as path:
        data = json.loads(path.read_text())
    if (not isinstance(data["agents"], list) or not re.fullmatch(r"[0-9T:+-]{25}", data["time"])
            or type(data["started_us"]) is not int or data["started_us"] <= 0
            or not isinstance(data["rows"], dict) or not data["rows"]):
        raise ValueError
    for status, issues in data["rows"].values():
        if status not in ("ok", "warning") or not isinstance(issues, list) or not all(isinstance(i, str) for i in issues):
            raise ValueError
    return data


def compare(checks, before):
    previous = before["rows"]
    if previous.keys() - {key(item) for item in checks}:
        raise ValueError
    for item in checks:
        then, issues = previous.get(key(item), (None, []))
        added = set(item.get("issues", [])) - set(issues)
        now = item["status"]
        if then is None:
            change = "added"
        elif now == "unavailable":
            change = "unverified"
        elif now == "warning" and (then == "ok" or added or (item.get("latest_us") or 0) >= before["started_us"]):
            change = "new"
        elif now == "ok" and then == "warning":
            change = "resolved"
        elif set(issues) - set(item.get("issues", [])):
            change = "improved"
        else:
            change = "unchanged"
        item.update(change=change, previous=then)
