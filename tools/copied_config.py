"""Review a single user-owned copy against two trusted templates."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import tempfile
from typing import NamedTuple


class Identity(NamedTuple):
    path: Path
    inode: int
    modified: int
    mode: int
    group: int
    checksum: str


def digest(*parts):
    return hashlib.sha256(json.dumps(parts, default=str).encode()).hexdigest()


def report(status, reason, detail, plan=None):
    if args.apply and status in ("preserved", "current"):
        status, detail = "stale", "The copy changed. Preview it again."
    row = dict(status=status, reason=reason, detail=detail, plan_id=plan, undo=args.undo,
               ready=status in ("pending", "current", "applied"), verified=status in ("current", "applied"))
    if args.json:
        print(json.dumps(row))
    else:
        print(status, detail)
        if plan:
            print("Plan", plan)
    raise SystemExit({"preserved": 3, "blocked": 3, "stale": 4, "failed": 1}.get(status, 0))


def check_path(path):
    if ".." in path.parts or path.resolve() != path or path.is_symlink():
        report("preserved", "linked", "Keep links and redirected paths. Review the copy and recovery folder.")


def read(path, *, owned=False):
    check_path(path)
    try:
        info = path.lstat()
    except FileNotFoundError:
        if path == target:
            report("preserved", "missing", "Leave the missing copy absent.")
        report("blocked", "unknown", "Provide the original and proposed templates or check recovery data.")
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        report("preserved", "linked", "Keep shared and non-regular files.")
    if owned and (info.st_uid != os.getuid() or info.st_mode & 0o7111 or os.listxattr(path)):
        report("preserved", "metadata", "Review ownership, special permissions or extended attributes.")
    with path.open("rb") as stream:
        data = stream.read()
    identity = Identity(path, info.st_ino, info.st_mtime_ns, stat.S_IMODE(info.st_mode),
                        info.st_gid, hashlib.sha256(data).hexdigest())
    return data, identity


def check_state():
    check_path(state)
    parent = state
    while not parent.exists():
        parent = parent.parent
    if (not parent.is_dir() or parent.stat().st_uid != os.getuid()
            or parent.stat().st_mode & (0o077 if parent == state else 0o022)):
        report("blocked", "state", "Use a private recovery directory under your home.")


def record_for(identity):
    # An inode can be reused after another upgrade. Include the timestamp,
    # and never overwrite an existing recovery record.
    return state / digest(target, identity.inode, identity.modified)


def backup(data, identity):
    signature = digest(target, *identity[1:], hashlib.sha256(data).hexdigest())
    return signature.encode() + b"\n" + data


def inspect():
    check_state()
    data, identity = read(target, owned=True)
    inputs = []
    if args.old:
        old, first = read(args.old.absolute())
        new, second = read(args.new.absolute())
        if target in (first.path, second.path):
            report("blocked", "unknown", "Choose independent templates. Never use the copy as its own baseline.")
        inputs.extend([first, second])
    if args.undo:
        if args.new and data != new:
            report("preserved", "edited", "The installed version changed. Keep your copy.")
        record = record_for(identity)
        if not os.path.lexists(record):
            report("preserved", "unknown", "No recorded upgrade owns this copy.")
        saved, previous = read(record, owned=True)
        inputs.append(previous)
        restore = saved.partition(b"\n")[2]
        if previous.mode != 0o600 or saved != backup(restore, identity) or (args.old and restore != old):
            report("preserved", "edited", "The copy, templates or saved upgrade changed. Keep them for review.")
        replacement = restore
    elif data == new:
        report("current", "current", "The copy already matches the proposed template.")
    elif data != old:
        report("preserved", "edited", "The copy differs from both templates. Keep the local edits.")
    else:
        replacement = new

    tool = Path(__file__)
    plan = digest(args.undo, state, identity, inputs, read(tool)[1], read(tool.with_name("copied-config.sh"))[1])
    return plan, identity, data, replacement


def apply(plan, identity, data, replacement):
    # Create the replacement alongside the copy. Publish a private, checksummed
    # backup before a single rename, even if the caller is interrupted.
    with tempfile.TemporaryDirectory(prefix=".deck-copy-", dir=target.parent) as folder:
        stage = Path(folder) / "new"
        stage.write_bytes(replacement)
        os.chown(stage, -1, identity.group)
        stage.chmod(identity.mode)
        staged, after = read(stage, owned=True)
        if staged != replacement or after.mode != identity.mode or after.group != identity.group:
            report("failed", "stage", "Review the staged copy's content and permissions.")
        if not args.undo:
            state.mkdir(mode=0o700, parents=True, exist_ok=True)
            check_state()
            record = record_for(after)
            with record.open("xb") as out:
                out.write(backup(data, after))
                out.flush()
                os.fsync(out.fileno())
            saved, info = read(record, owned=True)
            if info.mode != 0o600 or saved != backup(data, after):
                report("failed", "state", "The backup did not verify. Keep the current copy.")
        if inspect()[0] != plan:
            report("stale", "changed", "Inputs changed while staging. Preview again.")
        stage.replace(target)
        if read(target, owned=True)[1][1:] != after[1:]:
            report("failed", "verification", "The installed copy did not verify. Inspect the saved upgrade.")
        if args.undo:
            record_for(identity).unlink()
    report("applied", "restored" if args.undo else "updated", "Verified the copy.")


def main():
    check_path(home)
    if (os.getuid() == 0 or not home.is_absolute() or home.stat().st_uid != os.getuid()
            or home not in target.parents or home not in state.parents or state in target.parents):
        report("blocked", "scope", "Use your own home for both copy and state, without sudo.")
    if args.apply:
        lock = os.open(home, os.O_RDONLY | os.O_DIRECTORY)
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    plan, identity, data, replacement = inspect()
    if not args.apply:
        if args.undo:
            report("pending", "recorded", "Restore the recorded bytes and remove their recovery record.", plan)
        report("pending", "unchanged", "Back up the unchanged copy and replace it with the proposed template.", plan)
    if plan != args.expect_plan:
        report("stale", "changed", "The plan changed. Preview again.")
    apply(plan, identity, data, replacement)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for key in ("old", "new", "target"):
        parser.add_argument("--" + key, type=Path, required=key == "target")
    for key in ("apply", "json", "undo"):
        parser.add_argument("--" + key, action="store_true")
    parser.add_argument("--expect-plan")
    args = parser.parse_args()
    if not ((args.old and args.new) or (args.undo and not args.old and not args.new)):
        parser.error("Provide --old and --new together. Only --undo can omit them.")
    if args.apply != (args.expect_plan is not None) or (args.apply and not re.fullmatch("[0-9a-f]{64}", args.expect_plan)):
        parser.error("--apply needs --expect-plan and a reviewed plan ID.")
    os.umask(0o077)
    home = Path(os.getenv("HOME", ""))
    state = Path(os.getenv("XDG_STATE_HOME") or home / ".local/state") / "starbay-deck/copied-config"
    target = args.target.absolute()
    try:
        main()
    except (OSError, RuntimeError):
        report("failed" if args.apply else "blocked", "unavailable", "Check files, permissions and other setup activity.")
