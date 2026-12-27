"""Private state for workstation checks and background jobs."""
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


def check_private(path, *, directory=False):
    info = path.lstat()
    if info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError
    if directory:
        if not stat.S_ISDIR(info.st_mode) or not path.is_absolute() or path.resolve() != path:
            raise ValueError
    elif not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        raise ValueError


def state_root(name, write=False, *, missing_ok=False):
    root = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "starbay-deck" / name
    if not root.is_absolute() or root.resolve() != root:
        raise ValueError
    if write:
        root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if not missing_ok or root.exists():
        check_private(root, directory=True)
    return root


@contextmanager
def state_file(name, write=False):
    root = state_root("doctor", write)
    # Serialize read/modify/replace, including first creation. Never lock the old inode.
    fd = os.open(root, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX if write else fcntl.LOCK_SH)
        path = root / name
        try:
            check_private(path)
        except FileNotFoundError:
            if not write:
                raise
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
    if args.crashes:
        selection.append("crashes")
    return hashlib.sha256(json.dumps(selection).encode()).hexdigest() + ".json"


def snapshot(args, checks, started_us):
    # Remember which optional harnesses to recheck even if their directories disappear.
    data = dict(time=timestamp(), started_us=started_us,
                agents=[c["subject"] for c in checks if c["name"] == "agents"],
                samples={key(c): [c["_identity"], c.get("counters", {})] for c in checks if c.get("_identity")},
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
    samples = data.get("samples", {})
    if not isinstance(samples, dict):
        raise ValueError
    for identity, values in samples.values():
        if (not re.fullmatch("[0-9a-f]{64}", identity) or not isinstance(values, dict)
                or not all(type(v) is int and v >= 0 for v in values.values())):
            raise ValueError
    return data


def activity(item, before, comparing):
    if item["name"] not in ("slice", "tool"):
        return
    sample = before.get("samples", {}).get(key(item))
    if not sample or item["status"] == "unavailable":
        return
    identity, old = sample
    if item["name"] == "tool":
        if comparing and item.get("on_path") and identity != item["_identity"]:
            item.update(status="warning", issues=["executable-changed"])
            item["detail"] += " PATH selects a different executable than the baseline."
        return
    current = item["counters"]
    common = old.keys() & current.keys()
    if identity != item["_identity"] or any(current[k] < old[k] for k in common):
        item.update(counter_delta=None, counter_state="reset")
        item["detail"] += " Slice changed or counters reset. Take a new baseline."
        return
    delta = {k: current[k] - old[k] for k in sorted(common)}
    complete = common == {"high", "max", "oom", "oom_kill", "some_us", "full_us"}
    item.update(counter_delta=delta, counter_state="complete" if complete else "partial")
    parts = [f"{delta[k]} {k}" for k in ("high", "max", "oom", "oom_kill") if k in delta]
    parts += [f"{delta[k] / 1000:.1f} ms {k[:-3]}" for k in ("some_us", "full_us") if k in delta]
    if parts:
        item["detail"] += " Since baseline, " + ", ".join(parts) + "."
    if not complete:
        item["detail"] += " Some counters could not be compared."
    for k in ("max", "oom", "oom_kill"):
        if delta.get(k):
            item["status"] = "warning"
            item["issues"].append("events-" + k)


def compare(checks, before):
    previous = before["rows"]
    keyed = [(key(item), item) for item in checks]
    if previous.keys() - {k for k, _ in keyed}:
        raise ValueError
    for k, item in keyed:
        then, issues = previous.get(k, (None, []))
        sample = before.get("samples", {}).get(k)
        added = set(item.get("issues", [])) - set(issues)
        now = item["status"]
        if then is None:
            change = "added"
        elif now == "unavailable":
            change = "unverified"
        elif item["name"] == "agents" and sample and sample[0] != item.get("_identity"):
            change = "unverified"
            item["detail"] += " The baseline used a different alternate home."
        elif now == "warning" and (then == "ok" or added or (item.get("latest_us") or 0) >= before["started_us"]):
            change = "new"
        elif now == "ok" and then == "warning":
            change = "resolved"
        elif set(issues) - set(item.get("issues", [])):
            change = "improved"
        elif item.get("counter_state") == "reset" or any((item.get("counter_delta") or {}).values()):
            change = "activity"
        else:
            change = "unchanged"
        item.update(change=change, previous=then)
