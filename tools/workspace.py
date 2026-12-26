#!/usr/bin/python3 -IBS
"""Inspect selected local Git worktrees and storage. Never remove Git files."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import stat
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))
from local_git import git
from health_state import save, state_file, timestamp

ERRORS = (ValueError, OSError, RuntimeError, subprocess.SubprocessError)

# Report only familiar categories. Never expose arbitrary directory names.
CACHES = {
    "go-build": "Check go env GOCACHE before considering go clean -cache. Builds will be slower once.",
    "mise": "Review mise cache help. Keep installed runtimes and project selections.",
    "uv": "Review uv cache prune after active installs finish.",
    "pip": "Inspect python -m pip cache info in the intended environment.",
    "pnpm": "Check pnpm store path separately. The store can be outside the cache.",
    "ms-playwright": "Check which browser versions the test suites require before removing any.",
    "BraveSoftware": "Review cached images and files in the browser. Keep profiles and sign-ins.",
    "other": "Review locally. Other files may belong to active work.",
}


def cache_details(root, used, write):
    sizes = dict.fromkeys(CACHES, 0)
    total = -1
    for row in used.split(b"\0"):
        if row:
            size, name = row.split(b"\t", 1)
            path = Path(os.fsdecode(name))
            if path == root:
                total = int(size)
            elif path.name in sizes and path.name != "other":
                sizes[path.name] = int(size)
    sizes["other"] = total - sum(sizes.values())
    disk = os.statvfs(root)
    if sizes["other"] < 0 or not disk.f_blocks:
        raise ValueError
    filename = "cache-" + hashlib.sha256(os.fsencode(root)).hexdigest() + ".json"
    details = dict(bytes=total, free_bytes=disk.f_bavail * disk.f_frsize,
                   low_space=disk.f_bavail * 10 < disk.f_blocks)
    before = {}
    try:
        with state_file(filename, write=write) as path:
            if write:
                details["saved"] = timestamp()
                save(path, dict(time=details["saved"], sizes=sizes))
            else:
                record = json.loads(path.read_text())
                before = record["sizes"]
                if (not isinstance(before, dict) or before.keys() != sizes.keys()
                        or not all(type(v) is int and v >= 0 for v in before.values())
                        or not re.fullmatch(r"[0-9T:+-]{25}", record["time"])):
                    raise ValueError
                details.update(baseline=record["time"], growth_bytes=total - sum(before.values()))
    except FileNotFoundError:
        if write:
            raise
        details["baseline"] = None
    except (TypeError, KeyError) as error:
        raise ValueError from error
    details["categories"] = {
        key: dict(bytes=size, growth_bytes=size - before[key] if before else None, advice=CACHES[key])
        for key, size in sizes.items() if size or before.get(key)
    }
    return details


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


def inspect(root, cache, args, seen, checkout=True, detailed=False):
    result = {"status": "ok"}
    try:
        directory(root)
        if checkout:
            result.update(packs(root, seen))
        depth = ["-d1", "--null"] if detailed else ["-s"]
        used = subprocess.check_output(["/usr/bin/du", "-x", *depth, "-B1", "--", root], timeout=10,
                                       stderr=subprocess.DEVNULL, env={"PATH": "/usr/bin"})
        if detailed:
            result.update(cache_details(root, used, args.save_cache))
        else:
            result["bytes"] = int(used.split(b"\t", 1)[0])
        result["large"] = result["bytes"] >= args.large_gib * 2**30
        if result["large"] or result.get("older_than_day") or result.get("low_space"):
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
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--cache-details", action="store_true", help="Group usage and compare with any saved reading")
    mode.add_argument("--save-cache", action="store_true", help="Save or replace private cache size reference")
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
    report = dict(limits=readings, cache=inspect(cache, cache, args, seen, False, args.cache_details or args.save_cache))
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
