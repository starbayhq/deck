#!/usr/bin/python3 -IBS
"""Inspect selected local Git worktrees and storage. Never remove Git files."""
import argparse
import json
import os
from pathlib import Path
import resource
import stat
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))
from local_git import git

ERRORS = (ValueError, OSError, RuntimeError, subprocess.SubprocessError)


def directory(path):
    if path.resolve(strict=True) != path or not path.is_dir():
        raise ValueError
    return path


def limits():
    soft = resource.getrlimit(resource.RLIMIT_NOFILE)[0]
    watches, instances = (int(Path("/proc/sys/fs/inotify", "max_user_" + key).read_text())
                          for key in ("watches", "instances"))
    low = (soft != resource.RLIM_INFINITY and soft < 65536) or watches < 524288 or instances < 1024
    return dict(status="review" if low else "ok", open_files=soft, watches=watches, instances=instances)


def packs(root, seen):
    if ((root / ".git").is_symlink() or not (root / ".git").exists()
            or git(root, "rev-parse", "--show-prefix", "--is-inside-work-tree") != b"\ntrue\n"):
        raise ValueError
    path = git(root, "rev-parse", "--path-format=absolute", "--git-common-dir").removesuffix(b"\n")
    folder = directory(Path(os.fsdecode(path)) / "objects/pack")
    if folder in seen:
        return dict(shared_object_store=True)
    count = size = old = old_size = 0
    cutoff = time.time() - 86400
    for entry in folder.iterdir():
        if entry.name.startswith("tmp_pack_"):
            info = entry.lstat()
            if stat.S_ISREG(info.st_mode):
                count += 1
                size += info.st_size
                if info.st_mtime < cutoff:
                    old += 1
                    old_size += info.st_size
    seen.add(folder)
    return dict(temporary_packs=count, temporary_bytes=size, older_than_day=old, older_bytes=old_size)


def sharing(cache, root):
    # Probe only disposable bytes, never link an existing cache entry or project file.
    with tempfile.TemporaryDirectory(dir=cache) as a, tempfile.TemporaryDirectory(dir=root) as b:
        source = Path(a) / "sample"
        source.write_bytes(b"x" * 4096)
        try:
            os.link(source, Path(b) / "link")
            links = True
        except OSError:
            links = False
        trial = subprocess.run(["/usr/bin/cp", "--reflink=always", source, Path(b) / "copy"],
                               capture_output=True, timeout=3, env={"PATH": "/usr/bin"})
        return dict(hardlink=links, reflink=trial.returncode == 0)


def inspect(root, cache, args, seen, checkout=True):
    result = {"status": "ok"}
    try:
        directory(root)
        if checkout:
            result.update(packs(root, seen))
        used = subprocess.check_output(["/usr/bin/du", "-sx", "-B1", "--", root], timeout=10,
                                       stderr=subprocess.DEVNULL, env={"PATH": "/usr/bin"})
        result["bytes"] = int(used.split(b"\t", 1)[0])
        result["large"] = result["bytes"] >= args.large_gib * 2**30
        if result["large"] or result.get("older_than_day"):
            result["status"] = "review"
        result["same_device_as_cache"] = directory(cache).stat().st_dev == root.stat().st_dev
        if args.probe_links and root != cache:
            result.update(sharing(cache, root))
            if not (result["hardlink"] or result["reflink"]):
                result["status"] = "review"
        elif not result["same_device_as_cache"]:
            result["status"] = "review"
    except ERRORS:
        result["status"] = "partial"
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("roots", type=Path, nargs="+", help="Explicit trusted Git checkout roots")
    parser.add_argument("--cache", type=Path, default=os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    parser.add_argument("--worktrees", type=Path, help="Measure a whole worktree directory as well")
    parser.add_argument("--large-gib", type=int, default=10)
    parser.add_argument("--probe-links", action="store_true", help="Create and remove a sample in each directory")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if args.large_gib <= 0:
        parser.error("Use a positive size.")
    cache = args.cache.absolute()
    seen = set()
    try:
        readings = limits()
    except ERRORS:
        readings = dict(status="partial")
    report = dict(limits=readings, cache=inspect(cache, cache, args, seen, False))
    if args.worktrees:
        report["worktrees"] = inspect(args.worktrees.absolute(), cache, args, seen, False)
    for i, root in enumerate(args.roots, 1):
        report[f"checkout-{i}"] = inspect(root.absolute(), cache, args, seen)
    states = {r["status"] for r in report.values()}
    status = "partial" if "partial" in states else "review" if "review" in states else "ok"
    if args.json:
        print(json.dumps(dict(status=status, large_gib=args.large_gib, checks=report)))
    else:
        for label, item in report.items():
            print(label, item["status"], *(f"{k}={v}" for k, v in item.items() if k != "status"))
    return {"ok": 0, "review": 1, "partial": 3}[status]


if __name__ == "__main__":
    sys.exit(main())
