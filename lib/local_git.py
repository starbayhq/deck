"""Read selected trusted checkouts offline, independently of project shell settings."""
import subprocess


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
