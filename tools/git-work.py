#!/usr/bin/python3 -IBS
"""Count local Git work in selected trusted checkouts, using only cached refs."""
import json
import os
from pathlib import Path
import subprocess
import sys

USAGE = "Usage: ./tools/git-work.py [--json] DIRECTORY [DIRECTORY ...]"


def git(root, *args):
    # Ignore the calling project's environment, user settings, hooks and file monitor.
    # Don't refresh the index, prompt or contact even a partial clone's promisor remote.
    proc = subprocess.run(
        ["/usr/bin/git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", *args],
        cwd=root, stdin=subprocess.DEVNULL, capture_output=True, check=True, timeout=15,
        env={"PATH": "/usr/bin", "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
             "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_ALLOW_PROTOCOL": "", "GIT_TERMINAL_PROMPT": "0",
             "GIT_OPTIONAL_LOCKS": "0", "GIT_NO_REPLACE_OBJECTS": "1", "GIT_NO_LAZY_FETCH": "1"})
    if proc.stderr:  # e.g. an unreadable directory skipped by status
        raise ValueError
    return proc.stdout


def working_tree(root):
    rows = git(root, "status", "--porcelain=v2", "-z", "--branch", "--no-ahead-behind",
               "--no-renames", "--untracked-files=all", "--ignore-submodules=all").split(b"\0")
    counts = dict(staged=0, unstaged=0, untracked=0, conflicts=0)
    for row in rows:
        if row.startswith(b"1 "):
            counts["staged"] += row[2:3] != b"."
            counts["unstaged"] += row[3:4] != b"."
        elif row.startswith(b"? "):
            counts["untracked"] += 1
        elif row.startswith(b"u "):
            counts["conflicts"] += 1
        elif row and not row.startswith(b"# "):
            raise ValueError
    counts["unborn"] = b"# branch.oid (initial)" in rows
    counts["detached"] = b"# branch.head (detached)" in rows
    counts["submodule_entries"] = git(root, "ls-files", "--format=%(objectmode)").count(b"160000\n")
    return counts


def inventory(root, selected):
    if (os.path.abspath(root) != str(root.resolve(strict=True))
            or (root / ".git").is_symlink() or not (root / ".git").exists()
            or git(root, "rev-parse", "--show-prefix", "--is-inside-work-tree") != b"\ntrue\n"):
        return dict(status="partial", reason="Choose a checkout root without linked directories.")
    # A working tree comparison can call a clean filter even with Git hooks disabled.
    keys = git(root, "config", "--null", "--name-only", "--list").split(b"\0")
    if any(k.startswith(b"filter.") and k.endswith((b".clean", b".process")) for k in keys):
        return dict(status="partial", reason="Review local Git filters before checking this checkout.")

    counts = working_tree(root)
    # Walk each commit once even if several branches contain it. Also compare each
    # upstream, since a commit on another remote branch may still need pushing here.
    tips = [] if counts["unborn"] else ["HEAD"]
    counts["local_commits"] = int(git(root, "rev-list", "--count", *tips, "--branches", "--not", "--remotes"))
    branches = git(root, "for-each-ref", "--format=%(upstream)%00%(upstream:track,nobracket)", "refs/heads")
    counts.update(branches_ahead=0, no_upstream=0, missing_upstream=0)
    for branch in branches.splitlines():
        ref, track = branch.split(b"\0")
        if not ref.startswith(b"refs/remotes/"):
            counts["no_upstream"] += 1
        elif track == b"gone":
            counts["missing_upstream"] += 1
        elif track.startswith(b"ahead "):
            counts["branches_ahead"] += 1
    stashes = git(root, "stash", "list", "--no-show-signature", "--no-patch", "--no-notes", "--format=%H")
    counts["stashes"] = len(stashes.splitlines())
    # Don't open other working trees merely because Git knows about them.
    entries = git(root, "worktree", "list", "--porcelain", "-z").split(b"\0\0")
    counts["unselected_worktrees"] = sum(
        os.fsdecode(entry.split(b"\0", 1)[0][9:]) not in selected
        for entry in entries if entry and b"bare" not in entry.split(b"\0"))
    if git(root, "rev-parse", "--is-shallow-repository") != b"false\n":
        return dict(status="partial", reason="Shallow history. Commit counts may be incomplete.", **counts)
    return dict(status="review" if any(counts.values()) else "ok", **counts)


def main(args):
    as_json = args[:1] == ["--json"]
    if as_json:
        args = args[1:]
    if args == ["--help"]:
        print(USAGE)
        print(__doc__)
        return 0
    if not args or any(not arg or arg.startswith("-") for arg in args):
        print(USAGE, file=sys.stderr)
        return 2
    selected = {os.path.abspath(arg) for arg in args}
    results = []
    for root in args:
        try:
            results.append(inventory(Path(root), selected))
        except (OSError, ValueError, subprocess.SubprocessError):
            results.append(dict(status="partial", reason="Check the Git root, permissions and local objects."))
    states = {r["status"] for r in results}
    status = "partial" if "partial" in states else "review" if "review" in states else "ok"
    if as_json:
        print(json.dumps(dict(status=status, cached_refs=True, checkouts=results), indent=2))
    else:
        print("Offline Git check against cached remote branches. Checkouts are in argument order.")
        for number, item in enumerate(results, 1):
            details = [f"{k.replace('_', ' ')} {v}" for k, v in item.items() if k not in ("status", "reason") and v]
            print(f"Checkout {number}  {item['status']}  {', '.join(details)}  {item.get('reason', '')}".rstrip())
    return {"ok": 0, "review": 1, "partial": 3}[status]


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
