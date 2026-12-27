#!/usr/bin/python3 -IBS
"""Preview two local revisions against live settings. Only --record saves state."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

DECK = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DECK / "lib"))
from local_git import checkout_info, git, has_filters
from health_state import save, state_file, timestamp

# Paths in a Flight Kit and their ordinary Deck destinations.
PREFERENCES = {
    "ghostty/deck.conf": ("ghostty/deck.conf", "ghostty", "ghostty/config.user"),
    "zed/settings.json": ("zed/global_settings.json", "zed", "zed/settings.json"),
    "mpv/deck.conf": ("mpv/deck.conf", "mpv", "mpv/mpv.conf"),
}


def revision(root, ref):
    value = checkout_info(root, "--verify", "--end-of-options", ref + "^{commit}")
    if value is None or not re.fullmatch(rb"[0-9a-f]{40}|[0-9a-f]{64}", value):
        raise ValueError
    return value.decode()


def tree(root, commit):
    result = {}
    for row in git(root, "ls-tree", "-rz", commit).split(b"\0"):
        if row:
            fields, name = row.split(b"\t", 1)
            result[os.fsdecode(name)] = fields.split()
    return result


def dirty(root):
    if has_filters(root):
        raise ValueError
    return bool(git(root, "status", "--porcelain", "-z", "--untracked-files=normal", "--ignore-submodules=none"))


def packages(kit, entry):
    if entry is None:
        return set()
    mode, _, blob = entry
    if mode not in (b"100644", b"100755"):
        raise ValueError
    result = set()
    for name in git(kit, "cat-file", "blob", blob).decode().split("\n"):
        if name and not name.startswith("#"):
            if name in result or not re.fullmatch("[a-z0-9][a-z0-9+._-]*", name):
                raise ValueError
            result.add(name)
    return result


def package_changes(kit, old, new):
    before = packages(kit, old)
    after = before if old == new else packages(kit, new)
    return sorted(after - before), sorted(before - after)


def live(source, target, old, new):
    # A folded Stow directory can be a link even if the final component is regular.
    try:
        resolved = target.resolve()
        if target.is_symlink() or target != resolved:
            if resolved == source:
                return "linked" if new else "link-would-break"
            return "other-link"
        if not target.exists():
            return "missing"
        if not target.is_file() or target.stat().st_size > 2**20:
            return "review"
        content = target.read_bytes()
        for version, state in ((new, "matches-new"), (old, "matches-old")):
            if version and version[0] in (b"100644", b"100755"):
                digest = hashlib.new("sha256" if len(version[2]) == 64 else "sha1", usedforsecurity=False)
                digest.update(f"blob {len(content)}\0".encode() + content)
                if digest.hexdigest().encode() == version[2]:
                    return state
        return "local-edit"
    except (RuntimeError, OSError):
        return "unavailable"


def settings(args, changed, old, new):
    home = Path.home()
    config = home / ".config"
    targets = {name: (config / path, action, config / override)
               for name, (path, action, override) in PREFERENCES.items()}
    for name, target, action in args.setting:
        if not Path(target).is_absolute() or not re.fullmatch("[a-z0-9-]+", action):
            raise ValueError
        targets[name] = (Path(target), action, None)
    results = []
    for name in sorted(changed):
        if args.stow and name.startswith("stow/") and name.count("/") >= 2:
            _, _, path = name.split("/", 2)
            if path.startswith("/") or ".." in Path(path).parts or not re.fullmatch(r"[\w./+-]+", name):
                raise ValueError
            action = "review"
            for prefix, suggestion in ((".config/hypr/", "hyprland"), (".config/bash/", "new-shell"),
                                       (".config/mpv/", "mpv"), (".agents/", "new-agent")):
                if path.startswith(prefix):
                    action = suggestion
            targets[name] = (home / path, action, None)
        if name not in targets:
            continue
        path, action, override = targets[name]
        status = live(args.flight_kit / name, path, old.get(name), new.get(name))
        results.append(dict(source=name, state=status, removed=name not in new,
                            override_file=bool(override and os.path.lexists(override)),
                            reload=action if status in ("linked", "matches-old") and name in new else None))
    return results


def verify(kit, deck_defaults):
    # Run only this explicitly trusted Deck's read-only checks, never the candidate or kit scripts.
    for args in (["--only", "all"] if deck_defaults else [], ["--flight-kit", str(kit)]):
        data = subprocess.check_output([DECK / "check.sh", *args, "--json"], cwd=DECK, timeout=90,
                                       stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        scope = json.loads(data)
        if not scope["ready"] or not scope["actions"] or any(
                row["status"] not in ("present", "preserved") for row in scope["actions"]):
            raise ValueError


def inspect(args):
    kit = args.flight_kit = args.flight_kit.absolute()
    roots = {"deck": DECK, "kit": kit}
    if kit.resolve(strict=True) != kit:
        raise ValueError
    key = hashlib.sha256(os.fsencode(DECK) + b"\0" + os.fsencode(kit)).hexdigest()
    filename = f"verified-{key}.json"
    heads = {k: revision(root, "HEAD") for k, root in roots.items()}
    if args.record:
        if any(dirty(root) for root in roots.values()):
            raise ValueError
        verify(kit, args.deck_defaults)
        with state_file(filename, write=True) as path:
            if any(dirty(root) or heads[k] != revision(root, "HEAD") for k, root in roots.items()):
                raise ValueError
            result = dict(revisions=heads, time=timestamp())
            save(path, result)
        return dict(status="recorded", **result)
    try:
        with state_file(filename) as path:
            saved = json.loads(path.read_text())
    except FileNotFoundError:
        baseline, revisions = "HEAD", heads
    else:
        baseline, revisions = "verified", saved["revisions"]
        # A damaged record or a moving ref must never look like a verified pair.
        if any(not re.fullmatch("[0-9a-f]{40}|[0-9a-f]{64}", revisions[k]) for k in roots):
            raise ValueError
    result = dict(status="preview", baseline=baseline, reloads=[])
    for key, root in roots.items():
        before = revisions[key]
        if baseline == "verified" and revision(root, before) != before:
            raise ValueError
        ref = getattr(args, key + "_ref")
        after = heads[key] if ref == "HEAD" else revision(root, ref)
        old = tree(root, before)
        if before == after:
            new, changed = old, set()
        else:
            new = tree(root, after)
            changed = {name for name in old.keys() | new.keys() if old.get(name) != new.get(name)}
        result[key] = dict(before=before, head=heads[key], candidate=after,
                           changed_files=len(changed), dirty=dirty(root))
        if key == "deck":
            setup = {"check.sh", "enable.sh", "install.sh", "uninstall.sh",
                     "config/bash/sunrise.bash", "tools/sunrise.sh", "config/hypr/volume.lua"}
            result["deck"]["review"] = sorted(
                name for name in changed if name in setup or re.fullmatch(r"lib/[^/]+\.sh", name))
            if "config/hypr/volume.lua" in changed:
                result["reloads"].append("hyprland-after-setup")
            continue
        added, removed = package_changes(kit, old["packages.list"], new["packages.list"])
        rows = settings(args, changed, old, new)
        result["kit"].update(packages_added=added, packages_removed=removed,
                             options_changed="options.list" in changed, settings=rows)
        if args.extra_packages:
            path = args.extra_packages
            if path not in old and path not in new:
                raise ValueError
            added, removed = package_changes(kit, old.get(path), new.get(path))
            result["kit"]["extra_packages"] = dict(added=added, removed=removed)
        result["reloads"] = sorted(set(result["reloads"]) | {row["reload"] for row in rows if row["reload"]})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--flight-kit", type=Path, required=True)
    parser.add_argument("--deck-ref", default="HEAD")
    parser.add_argument("--kit-ref", default="HEAD")
    parser.add_argument("--record", action="store_true", help="Verify and remember both clean HEADs")
    parser.add_argument("--deck-defaults", action="store_true", help="Require Deck's full default selection when recording")
    parser.add_argument("--stow", action="store_true", help="Include stow/PACKAGE/RELATIVE_HOME_FILE")
    parser.add_argument("--extra-packages", metavar="FILE", help="Compare an optional kit package list separately")
    parser.add_argument("--setting", nargs=3, action="append", default=[], metavar=("SOURCE", "TARGET", "RELOAD"))
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if args.record and (args.deck_ref != "HEAD" or args.kit_ref != "HEAD"):
        parser.error("Only record the checked-out HEADs")
    try:
        result = inspect(args)
    except (OSError, ValueError, AttributeError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError):
        result = dict(status="blocked", detail="Check local commits, package lists and private state. Recording also requires clean checkouts and both scopes verified.")
    print(json.dumps(result, indent=None if args.json else 2))
    return 3 if result["status"] == "blocked" else 0


if __name__ == "__main__":
    sys.exit(main())
