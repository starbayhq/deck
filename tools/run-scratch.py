#!/usr/bin/python3 -IBS
"""Give a trusted foreground job private temporary space under the user's disk cache."""
import argparse
from contextlib import suppress
import json
import os
from pathlib import Path
import shutil
import signal
import stat
import subprocess
import sys
import tempfile


def inspect(cache, minimum):
    if not cache.is_absolute() or ".." in cache.parts or os.geteuid() == 0:
        raise ValueError
    for path in (cache, *cache.parents):
        info = path.lstat()
        if not stat.S_ISDIR(info.st_mode) or info.st_uid not in (0, os.getuid()) or info.st_mode & 0o022:
            raise ValueError
    if cache.stat().st_uid != os.getuid() or not os.access(cache, os.W_OK | os.X_OK):
        raise ValueError
    fs, blocks, size = subprocess.check_output(
        ["/usr/bin/stat", "-f", "-c", "%T %a %S", "--", cache], text=True,
        env={"LC_ALL": "C"}, stderr=subprocess.DEVNULL, timeout=4).split()
    free = int(blocks) * int(size)
    disk = fs in {"btrfs", "ext2/ext3", "ext4", "xfs", "f2fs", "zfs", "bcachefs"}
    reason = None
    if not disk:
        reason = "Unsupported filesystem"
    elif free < minimum * 2**30:
        reason = "Insufficient space"
    return dict(ready=reason is None, min_gib=minimum, available_bytes=free, filesystem=fs, reason=reason)


def cleanup(folder, handle):
    for retry in (False, True):
        # Leave moved or replaced directories for manual review.
        if not os.path.samestat(os.fstat(handle), folder.lstat()):
            raise OSError
        try:
            shutil.rmtree(folder)
            return
        except PermissionError:
            if retry:
                raise
            # Some builds leave read-only module trees. Only change directory
            # descriptors under the original root, never files or link targets.
            os.fchmod(handle, 0o700)
            for _, _, _, directory in os.fwalk(".", dir_fd=handle, follow_symlinks=False):
                os.fchmod(directory, 0o700)


def run(cache, command):
    interrupted = 0

    def stop(number, _):
        nonlocal interrupted
        interrupted = number

    for sig in (signal.SIGINT, signal.SIGHUP, signal.SIGTERM):
        signal.signal(sig, stop)
    folder = Path(tempfile.mkdtemp(prefix="deck-scratch-", dir=cache))
    handle = os.open(folder, os.O_DIRECTORY | os.O_NOFOLLOW)
    status = None
    try:
        env = dict(os.environ, TMPDIR=str(folder), TMP=str(folder), TEMP=str(folder))
        with subprocess.Popen(command, env=env, start_new_session=True) as child:
            while not interrupted:
                try:
                    code = child.wait(timeout=0.25)
                    status = code if code >= 0 else 128 - code
                    break
                except subprocess.TimeoutExpired:
                    continue
            else:
                with suppress(ProcessLookupError):
                    os.killpg(child.pid, signal.SIGTERM)
                with suppress(subprocess.TimeoutExpired):
                    child.wait(timeout=2)
                with suppress(ProcessLookupError):
                    os.killpg(child.pid, signal.SIGKILL)
                status = 128 + interrupted
    finally:
        try:
            cleanup(folder, handle)
        except OSError:
            if status is None:
                raise
            print(f"Job exited with status {status}. Scratch cleanup failed. Check the cache locally.", file=sys.stderr)
            status = 3
        finally:
            os.close(handle)
    return status


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False,
                                     usage="%(prog)s [--min-gib N] [--json | -- COMMAND [ARG...]]")
    parser.add_argument("--min-gib", type=int, default=1, help="Minimum free GiB before starting (default 1)")
    parser.add_argument("--json", action="store_true", help="Preview only")
    split = argv.index("--") if "--" in argv else len(argv)
    args, command = parser.parse_args(argv[:split]), argv[split + 1:]
    if args.min_gib < 1 or (split < len(argv) and (args.json or not command or not command[0])):
        parser.error("Provide a positive minimum and use -- COMMAND only without --json.")
    try:
        cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
        result = inspect(cache, args.min_gib)
    except (OSError, ValueError, subprocess.SubprocessError):
        result = dict(ready=False, reason="Use a writable, user-owned local cache without links or shared writes.")
    if args.json:
        print(json.dumps(result))
    elif not result["ready"]:
        print(result["reason"], file=sys.stderr)
    elif not command:
        print(f'{result["available_bytes"] / 2**30:.1f} GiB free. Add -- COMMAND to run with private scratch space.')
    else:
        try:
            return run(cache, command)
        except OSError:
            print("Scratch setup, launch or cleanup failed. Check the cache locally.", file=sys.stderr)
            return 3
    return 0 if result["ready"] else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
