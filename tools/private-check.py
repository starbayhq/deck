"""Report suspicious locations in tracked text without printing the matches."""
import io
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

# Match high-confidence formats. Also check the raw line against the owner's
# literal terms, even when the line mentions a public example.
CREDENTIAL = re.compile(
    rb"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----|gh[pousr]_[a-zA-Z0-9]{30}|github_pat_[\w]{30}"
    rb"|sk-[a-zA-Z0-9_-]{24}|xox[abprsu]-[0-9]|(?:AKIA|ASIA)[0-9A-Z]{16}|tskey-[a-z]+-[\w-]{8}"
    rb"|(?<![a-zA-Z])[a-zA-Z]+://[^\s/:@]+:[^\s/@]+@"
)
HOME = re.compile(rb"/(?:home|Users)/(?!(?:you|user|USER|test|tester|example)(?![\w.-]))[\w.-]+")
TAILNET = re.compile(rb"(?<![\w-])(?!(?:login|your-tailnet|example)\.)[\w-]+\.ts\.net\b", re.I)
OCTET = rb"(?:25[0-5]|2[0-4]\d|1?\d?\d)"
PRIVATE = re.compile(
    rb"(?<![\d.])(?!(?:10\.0\.0\.0/8|172\.16\.0\.0/12|192\.168\.0\.0/16)(?!\d))"
    rb"(?:10\." + OCTET + rb"|172\.(?:1[6-9]|2\d|3[01])|192\.168|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7]))"
    rb"\." + OCTET + rb"\." + OCTET + rb"(?!\d)"
)
TERMS = [s.lower() for s in os.environb.get(b"PRIVATE_TERMS", b"").splitlines() if s]


def sensitive(line, path=b""):
    if TERMS:
        lower = line.lower()
        if any(term in lower for term in TERMS):
            return True
    # Only Deck's public guest paths, QEMU DNS address and rejected URL fixtures.
    if path == b"tests/vm-guest.bash":
        line = re.sub(rb"/home/" rb"omarchy\b|(?<![\d.])10\.0\.2\.3(?!\d)", b"", line)
    elif path.startswith(b"website/scripts/desktop/"):
        line = re.sub(rb"/home/(?:you|kit|out)\b", b"", line)
    elif path in (b"tests/theme-add.sh", b"tests/webapp.sh"):
        line = re.sub(rb"https://" rb"user:(?:secret@example\.org|hiddenpass@private\.invalid)\b", b"", line)
    return any(rule.search(line) for rule in (CREDENTIAL, HOME, TAILNET, PRIVATE))


def scan(path, stream):
    # Never log matching filenames or unescaped terminal control sequences.
    label = ascii(os.fsdecode(path))[1:-1]
    found = sensitive(path)
    if found:
        label = "[private path]"
        print(f"{label}:0")
    if b"\0" in stream.peek(8192)[:8192]:
        return found
    n = 0
    while line := stream.readline(8 * 1024 * 1024):
        if len(line) == 8 * 1024 * 1024:
            raise ValueError  # Don't silently split a token on a huge line.
        n += 1
        if sensitive(line, path):
            print(f"{label}:{n}")
            found = True
    return found


def working_file(path):
    # Open one component at a time. A tracked folder replaced by a link
    # must not turn a local check into a read outside the chosen checkout.
    parents, leaf = os.path.split(path)
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    parent = os.open(".", flags)
    try:
        for part in parents.split(b"/") if parents else ():
            child = os.open(part, flags, dir_fd=parent)
            os.close(parent)
            parent = child
        mode = os.stat(leaf, dir_fd=parent, follow_symlinks=False).st_mode
        if stat.S_ISLNK(mode):
            return io.BufferedReader(io.BytesIO(os.readlink(leaf, dir_fd=parent)))
        if not stat.S_ISREG(mode):
            raise ValueError
        fd = os.open(leaf, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            os.close(fd)
            raise ValueError
        return os.fdopen(fd, "rb")
    finally:
        os.close(parent)


def git(*args):
    # No inherited repository, external file monitor, replacement objects,
    # remote fetches or error messages containing private data.
    return subprocess.Popen(
        ["/usr/bin/git", "-c", "core.fsmonitor=false", *args], stderr=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stdin=subprocess.DEVNULL,
        env={"GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
             "GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": "", "GIT_NO_REPLACE_OBJECTS": "1",
             "GIT_OPTIONAL_LOCKS": "0", "PATH": "/usr/bin"},
    )


def output(*args):
    with git(*args) as proc:
        data = proc.stdout.read()
        if proc.wait():
            raise ValueError
        return data


def check(root, staged):
    if root.is_symlink() or Path(os.path.abspath(root)) != root.resolve(strict=True) or (root / ".git").is_symlink():
        raise ValueError
    os.chdir(root)
    if not Path(".git").exists() or output("rev-parse", "--show-prefix") != b"\n":
        raise ValueError
    found = False
    for entry in output("ls-files", "--stage", "-z").split(b"\0"):
        if not entry:
            continue
        fields, path = entry.split(b"\t", 1)
        mode, oid, stage = fields.split()
        if stage != b"0" or mode not in (b"100644", b"100755", b"120000"):
            raise ValueError
        if staged:
            # Read the indexed object itself. Never apply filters or textconv.
            with git("cat-file", "blob", oid) as proc:
                found |= scan(path, proc.stdout)
                while proc.stdout.read(65536):  # Drain skipped binary data.
                    pass
                if proc.wait():
                    raise ValueError
        else:
            try:
                stream = working_file(path)
            except FileNotFoundError:
                continue  # A tracked deletion in the working tree.
            with stream:
                found |= scan(path, stream)
    return int(found)


def main():
    args = sys.argv[1:]
    staged = args[:1] == ["--staged"]
    if staged:
        args.pop(0)
    if len(args) != 1 or not args[0] or args[0].startswith("-"):
        print("Usage: ./tools/private-check.sh [--staged] DIRECTORY", file=sys.stderr)
        return 2
    try:
        return check(Path(args[0]), staged)
    except (ValueError, OSError):
        print("Private data check incomplete. Check the Git root, links, file types and index.", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
