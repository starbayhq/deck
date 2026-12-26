#!/usr/bin/python3 -IBS
"""Back up a reviewed pair of source checkouts, or verify a trusted backup offline."""
import argparse
import contextlib
import csv
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import re
import runpy
import stat
import subprocess
import sys
import tarfile
import tempfile

DECK = Path(__file__).resolve().parents[1]
# These archives hold source and settings. Bound memory even for a malformed input.
MAX_BYTES = 128 * 2**20
MAX_FILES = 10000
HEX = r"[0-9a-f]{64}"


class Review(Exception):
    pass


def require(condition, message="Check archive contents, file types and paths."):
    if not condition:
        raise Review(message)


def checked(path):
    path = path.absolute()
    require(path == path.resolve(strict=True), "Choose existing paths without links or redirects.")
    return path


def safe_name(name):
    require(not any(ord(c) < 32 or c == "\\" for c in name)
            and not {"", ".", "..", ".git"}.intersection(name.split("/")))
    return name


def git(root, *args):
    # Disable ambient repositories, replacement objects, optional writes and lazy fetches.
    return subprocess.check_output(
        ["/usr/bin/git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", *args],
        cwd=root, stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        env={"PATH": "/usr/bin", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
             "GIT_NO_REPLACE_OBJECTS": "1", "GIT_NO_LAZY_FETCH": "1", "GIT_OPTIONAL_LOCKS": "0",
             "GIT_ALLOW_PROTOCOL": "", "GIT_TERMINAL_PROMPT": "0"})


def head(root):
    require((root / ".git").exists() and not (root / ".git").is_symlink()
            and git(root, "rev-parse", "--show-prefix") == b"\n", "Choose a Git checkout root.")
    return git(root, "rev-parse", "--verify", "HEAD^{commit}").strip().decode()


def checkout(root):
    revision = head(root)
    dirty = "Keep local work separately. Both checkouts must be clean."
    require(not git(root, "ls-files", "--others", "--exclude-standard", "-z"), dirty)
    index = git(root, "ls-files", "--stage", "-z").split(b"\0")
    tree = git(root, "ls-tree", "-rz", revision).split(b"\0")
    require(len(index) == len(tree), dirty)
    files = {}
    total = 0
    for entry, staged in zip(tree[:-1], index[:-1], strict=True):
        fields, path = entry.split(b"\t", 1)
        mode, _, oid = fields.split()
        require(mode in (b"100644", b"100755"), "Links and submodules need separate review.")
        require(staged == mode + b" " + oid + b" 0\t" + path, dirty)
        name = safe_name(path.decode())
        source = checked(root / name)
        info = source.stat()
        total += info.st_size
        require(stat.S_ISREG(info.st_mode) and total <= MAX_BYTES and len(files) < MAX_FILES)
        # Compare raw Git blob IDs. Never invoke a checkout's clean filters or trust index stat hints.
        data = source.read_bytes()
        blob = hashlib.new("sha256" if len(oid) == 64 else "sha1", usedforsecurity=False)
        blob.update(f"blob {len(data)}\0".encode())
        blob.update(data)
        require(blob.hexdigest().encode() == oid and bool(info.st_mode & 0o100) == (mode == b"100755"), dirty)
        files[name] = (int(mode[-3:], 8), data)
    require(git(root, "rev-parse", "HEAD").strip().decode() == revision, dirty)
    return revision, files


def describe(deck, kit, files):
    require(all(re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", value) for value in (deck, kit)))
    entries = {name: [mode, hashlib.sha256(data).hexdigest()] for name, (mode, data) in files.items()}
    return json.dumps(dict(version=1, deck_revision=deck, kit_revision=kit, files=entries),
                      sort_keys=True, separators=(",", ":")).encode()


def sources(kit):
    deck_rev, deck = checkout(DECK)
    kit_rev, personal = checkout(kit)
    # Use the same allowlist as export-release.sh. Never execute either checkout's export commands.
    names = deck["tools/release-files"][1].decode().splitlines()
    require(len(names) == len(set(names)) and "tools/release-files" in names)
    files = {"starbay-deck/" + name: deck[name] for name in names}
    files.update({"flight-kit/" + name: item for name, item in personal.items()})
    require("flight-kit/packages.list" in files and "flight-kit/options.list" in files,
            "Choose a Flight Kit with committed package and option lists.")
    scan = runpy.run_path(str(DECK / "tools/private-check.py"))["scan"]
    with contextlib.redirect_stdout(io.StringIO()):
        for name, (_, data) in files.items():
            require(not scan(name.removeprefix("starbay-deck/").encode(), io.BufferedReader(io.BytesIO(data))),
                    "Review the tracked sources with Deck's private-check.sh before creating a backup.")
    return deck_rev, kit_rev, files


def write_archive(path, manifest, files):
    with tarfile.open(path, "x:gz") as tar:
        for name, (mode, data) in {"manifest.json": (0o600, manifest), **files}.items():
            entry = tarfile.TarInfo(name)
            entry.mode, entry.size = mode, len(data)
            tar.addfile(entry, io.BytesIO(data))


def read_archive(path, expected):
    require(path.is_file())
    files = {}
    total = 0
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
        require(expected is None or digest == expected, "Archive checksum differs from the saved SHA-256.")
        stream.seek(0)
        with tarfile.open(fileobj=stream, mode="r:gz") as tar:
            for entry in tar:
                name = safe_name(entry.name)
                total += entry.size
                require(entry.type == tarfile.REGTYPE and not entry.sparse and entry.size >= 0
                        and total <= MAX_BYTES and len(files) <= MAX_FILES and name not in files)
                if name == "manifest.json":
                    require(entry.mode == 0o600)
                else:
                    require(name.startswith(("starbay-deck/", "flight-kit/")) and entry.mode in (0o644, 0o755))
                files[name] = (entry.mode, tar.extractfile(entry).read())
    # Refuse a file that would also have to be a directory.
    for name in files:
        require(not any(str(p) in files for p in Path(name).parents))
    manifest = files.pop("manifest.json")[1]
    info = json.loads(manifest)
    deck, kit = info["deck_revision"], info["kit_revision"]
    require(manifest == describe(deck, kit, files), "File list, checksums or permissions differ from the manifest.")
    require({"starbay-deck/tools/release-files", "flight-kit/packages.list", "flight-kit/options.list"} <= files.keys())
    require({"starbay-deck/" + name for name in files["starbay-deck/tools/release-files"][1].decode().splitlines()}
            == {name for name in files if name.startswith("starbay-deck/")})
    return digest, deck, kit, files


def verify(args):
    digest, deck, kit, files = read_archive(checked(args.verify), args.sha256)
    if args.extract:
        parent = checked(args.extract.parent)
        require(not parent.stat().st_mode & 0o022 or parent.stat().st_mode & stat.S_ISVTX,
                "Choose a private extraction parent.")
        target = parent / args.extract.name
        require(not os.path.lexists(target), "Choose a new extraction directory.")
        # All checks precede extraction. Write only regular files under a fresh private root.
        target.mkdir(mode=0o700)
        for name, (mode, data) in files.items():
            dest = target / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            with dest.open("xb") as out:
                out.write(data)
                os.fchmod(out.fileno(), mode)
            require(dest.read_bytes() == data and stat.S_IMODE(dest.stat().st_mode) == mode)
    return dict(status="extracted" if args.extract else "verified", sha256=digest, verified=True,
                deck_revision=deck, kit_revision=kit, files=len(files))


@contextlib.contextmanager
def mounted(directory):
    # st_dev alone cannot distinguish bind mounts. Keep the opened directory pinned
    # so a detached volume can never redirect a write to the directory underneath.
    fd = os.open(directory, os.O_DIRECTORY | os.O_NOFOLLOW | os.O_PATH)
    try:
        info = Path(f"/proc/self/fdinfo/{fd}").read_text()
        match = re.search(r"^mnt_id:\s*(\d+)$", info, re.M)
        require(match, "Cannot identify the mounted volume.")
        for line in Path("/proc/self/mountinfo").read_text(errors="surrogateescape").splitlines():
            fields = line.split(" ", 5)
            if fields[0] == match[1]:
                name = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), fields[4])
                yield Path(f"/proc/self/fd/{fd}"), Path(name), match[1]
                return
        raise Review("Cannot identify the mounted volume.")
    finally:
        os.close(fd)


def dated(status, date):
    date = date.astimezone(timezone.utc)
    days = (datetime.now(timezone.utc) - date).days
    if days < 0:
        raise ValueError
    return dict(status=status, time=date.isoformat(timespec="seconds"), age_days=days)


def latest_snapshot(config):
    try:
        output = subprocess.check_output(
            ["/usr/bin/snapper", "--utc", "--iso", "--csvout", "--no-headers", "--config", config,
             "list", "--columns", "number,date"], timeout=5, stdin=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, text=True, env={"PATH": "/usr/bin", "LC_ALL": "C"})
        dates = []
        for number, stamp in csv.reader(output.splitlines(), strict=True):
            if int(number.rstrip("+-*")) > 0:  # 0 is the live system.
                date = datetime.fromisoformat(stamp)
                dates.append(date if date.tzinfo else date.replace(tzinfo=timezone.utc))
        return dated("found", max(dates)) if dates else dict(status="missing")
    except (OSError, ValueError, OverflowError, csv.Error, subprocess.SubprocessError):
        return dict(status="unknown")


def snapper(home, configs=Path("/etc/snapper/configs"), snapshots=None):
    # A config identifies intent only. Do not infer recent snapshots or a backup.
    try:
        with mounted(home) as (_, mount, _):
            home_mount = mount
    except (OSError, Review):
        home_mount = None
    configured, other = {}, "missing"
    try:
        entries = list(configs.iterdir())
    except FileNotFoundError:
        entries = []
    except OSError:
        entries, other = [], "unknown"
    for path in entries:
        try:
            if not stat.S_ISREG(path.lstat().st_mode):
                raise ValueError
            lines = re.findall(r"^SUBVOLUME=(.*)$", path.read_text(), re.M)
            match = re.fullmatch(r"""(["']?)(/[^"'\n]*)\1""", lines[0]) if len(lines) == 1 else None
            if not match:
                raise ValueError
            configured.setdefault(Path(match[2]), []).append(path.name)
        except (OSError, ValueError):
            other = "unknown"
    if snapshots is not None:
        for key, mount in (("root", Path("/")), ("home", home_mount)):
            names = configured.get(mount, [])
            if key == "home" and mount == Path("/"):
                snapshots[key] = snapshots["root"]
            elif len(names) == 1:
                snapshots[key] = latest_snapshot(names[0])
            else:
                snapshots[key] = dict(status="unknown" if names or mount is None else other)
    return dict(root="configured" if Path("/") in configured else other,
                home="unknown" if home_mount is None else "configured" if home_mount in configured else other,
                separate_home=None if home_mount is None else home_mount != Path("/"))


def rehearsal(digest, reviewed_list=None):
    # Only the trusted VM driver supplies a list, after all boots and the disk check pass.
    state = runpy.run_path(str(DECK / "lib/health_state.py"))
    with state["state_file"]("rehearsal.json", write=reviewed_list is not None) as path:
        if reviewed_list is not None:
            require(re.fullmatch(HEX, digest))
            return state["save"](path, dict(time=state["timestamp"](), sha256=digest,
                                            list_sha256=hashlib.sha256(reviewed_list.read_bytes()).hexdigest()))
        data = json.loads(path.read_text())
        if not all(re.fullmatch(HEX, data[key]) for key in ("sha256", "list_sha256")):
            raise ValueError
        when = datetime.fromisoformat(data["time"])
        if not when.tzinfo:
            raise ValueError
        status = "recorded" if not digest else "matched" if digest == data["sha256"] else "different"
        return dict(dated(status, when), list_sha256=data["list_sha256"])


def source_status(root, archived):
    try:
        root = checked(root)
        if head(root) != archived:
            return "changed"
        try:
            return "current" if checkout(root)[0] == archived else "changed"
        except (Review, FileNotFoundError):
            return "dirty"
    except (Review, OSError, ValueError, RuntimeError, subprocess.SubprocessError):
        return "unknown"


def coverage(args, vault=None):
    sha = args.sha256
    snapshots = {} if args.freshness else None
    row = dict(status="coverage", verified=False, snapper=snapper(Path.home(), snapshots=snapshots))
    if args.freshness:
        row["snapshots"] = snapshots
        try:
            row["rehearsal"] = rehearsal(sha)
        except FileNotFoundError:
            row["rehearsal"] = dict(status="missing")
        except (OSError, ValueError, OverflowError, KeyError, TypeError, RuntimeError):
            row["rehearsal"] = dict(status="unknown")
    if vault is None:
        return row
    latest = []
    for path in vault.iterdir():
        if re.fullmatch(r"rebuild-[0-9a-f]{12}-[0-9a-f]{12}\.tar\.gz", path.name):
            info = path.lstat()
            require(stat.S_ISREG(info.st_mode), "Check the latest archive. Use regular files only.")
            latest.append((info.st_mtime_ns, path))
    if not latest:
        require(not sha, "No source archives found in this directory.")
        return dict(row, latest="missing")
    latest.sort(reverse=True)
    require(len(latest) == 1 or latest[0][0] != latest[1][0], "Latest archive is ambiguous. Verify one file directly.")
    modified, path = latest[0]
    row.update(archive=path.name, modified_ns=modified, latest="unverified")
    if sha:
        digest, deck, kit, files = read_archive(path, sha)
        row.update(latest="verified", verified=True, sha256=digest,
                   deck_revision=deck, kit_revision=kit, files=len(files))
        if args.against:
            row["sources"] = dict(deck=source_status(DECK, deck), kit=source_status(args.against, kit))
    return row


def destination(args):
    if not args.output_dir:
        return coverage(args)
    vault = checked(args.output_dir)
    info = vault.stat()
    require(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o077,
            "Use a private backup directory you own.")
    if not args.require_mount:
        return coverage(args, vault) if args.coverage else create(args, vault, None)
    with mounted(vault) as (pinned, mount, number):
        require(mount == checked(args.require_mount) and os.path.samestat(info, pinned.stat()),
                "The expected mount does not hold this backup directory.")
        boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        identity = [boot, str(mount), number, info.st_dev, info.st_ino]
        report = coverage(args, pinned) if args.coverage else create(args, pinned, identity)
        return dict(report, mount_checked=True)


def create(args, vault, identity):
    kit = checked(args.flight_kit)
    directory = args.output_dir.absolute()
    require(not any(directory.is_relative_to(p) for p in (kit, DECK)), "Use a directory outside both checkouts.")
    deck, revision, files = sources(kit)
    manifest = describe(deck, revision, files)
    require(len(files) <= MAX_FILES and len(manifest) + sum(len(data) for _, data in files.values()) <= MAX_BYTES)
    target = vault / f"rebuild-{deck[:12]}-{revision[:12]}.tar.gz"
    require(not os.path.lexists(target), "That archive already exists. Verify it or choose another directory.")
    selection = [str(DECK), str(kit), str(directory)]
    if identity:
        selection.append(identity)
    plan = hashlib.sha256(manifest + json.dumps(selection).encode()).hexdigest()
    result = dict(archive=target.name, deck_revision=deck, kit_revision=revision, files=len(files))
    if not args.apply:
        return dict(result, status="pending", plan_id=plan, verified=False)
    if args.expect_plan != plan:
        return dict(status="stale", ready=False, detail="Preview the sources and destination again.")
    with tempfile.TemporaryDirectory(dir=vault) as tmp:
        stage = Path(tmp) / "backup.tar.gz"
        write_archive(stage, manifest, files)
        digest, d, k, restored = read_archive(stage, None)
        require((d, k, restored) == (deck, revision, files))
        os.link(stage, target)  # Atomic publication. Even a racing writer cannot be overwritten.
    return dict(result, status="created", verified=True, sha256=digest)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--flight-kit", type=Path)
    group.add_argument("--verify", type=Path)
    group.add_argument("--coverage", action="store_true", help="Check Snapper configuration and optionally the latest archive")
    parser.add_argument("--freshness", action="store_true", help="Also inspect snapshot dates and the last VM rehearsal")
    parser.add_argument("--against", type=Path, metavar="KIT", help="Compare verified revisions to Deck and a kit checkout")
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--require-mount", type=Path, help="Require this exact mount for the backup directory")
    parser.add_argument("--extract", type=Path)
    parser.add_argument("--sha256")
    parser.add_argument("--expect-plan")
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if args.require_mount and not args.output_dir:
        parser.error("Use --require-mount with --output-dir.")
    if (args.freshness and not args.coverage) or (args.against and not (args.freshness and args.sha256)):
        parser.error("Use --freshness with --coverage. Add --against KIT only when verifying with --sha256.")
    if args.coverage:
        if (args.apply or args.extract or args.expect_plan is not None
                or args.sha256 is not None and (not args.output_dir or not re.fullmatch(HEX, args.sha256))):
            parser.error("Use --coverage [--output-dir VAULT [--sha256 DIGEST] [--require-mount MOUNT]].")
    elif args.verify:
        if args.output_dir or args.apply or args.expect_plan is not None or not re.fullmatch(HEX, args.sha256 or ""):
            parser.error("Use --verify ARCHIVE --sha256 DIGEST [--extract NEW_DIRECTORY].")
    elif (not args.output_dir or args.extract or args.sha256 is not None or args.apply != (args.expect_plan is not None)
          or (args.apply and not re.fullmatch(HEX, args.expect_plan))):
        parser.error("Use --flight-kit KIT --output-dir VAULT [--apply --expect-plan ID].")
    os.umask(0o077)
    try:
        row = verify(args) if args.verify else destination(args)
        row.setdefault("ready", True)
    except Review as error:
        row = dict(status="blocked", ready=False, detail=str(error))
    except (OSError, ValueError, KeyError, TypeError, RuntimeError, EOFError, tarfile.TarError, subprocess.SubprocessError):
        row = dict(status="blocked", ready=False, detail="Check the source checkouts, archive and destination locally.")
    if args.json:
        print(json.dumps(row))
    else:
        for key, value in row.items():
            print(key, value)
    return {"blocked": 3, "stale": 4}.get(row["status"], 0)


if __name__ == "__main__":
    sys.exit(main())
