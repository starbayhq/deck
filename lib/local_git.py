"""Read selected trusted checkouts offline, independently of project shell settings."""
import subprocess


def git_command(root, *args):
    # Ignore the calling project's environment, user settings, hooks and file monitor.
    # Don't refresh the index, prompt or contact even a partial clone's promisor remote.
    return dict(
        args=["/usr/bin/git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", *args],
        cwd=root, stdin=subprocess.DEVNULL,
        env={"PATH": "/usr/bin", "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
             "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_ALLOW_PROTOCOL": "", "GIT_TERMINAL_PROMPT": "0",
             "GIT_OPTIONAL_LOCKS": "0", "GIT_NO_REPLACE_OBJECTS": "1", "GIT_NO_LAZY_FETCH": "1"})


def git_output(root, *args):
    """Read raw index or object data without logging private paths."""
    return subprocess.check_output(**git_command(root, *args), stderr=subprocess.DEVNULL)


def git(root, *args):
    proc = subprocess.run(**git_command(root, *args), capture_output=True, check=True, timeout=15)
    if proc.stderr:  # e.g. an unreadable directory skipped by status
        raise ValueError
    return proc.stdout


def has_filters(root):
    # A working tree comparison can call a clean filter even with Git hooks disabled.
    keys = git(root, "config", "--null", "--name-only", "--list").split(b"\0")
    return any(k.startswith(b"filter.") and k.endswith((b".clean", b".process")) for k in keys)
