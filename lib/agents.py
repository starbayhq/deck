"""Check file identity at Omarchy's instruction destinations. Never read or replace rules."""
import hashlib
import os
from pathlib import Path
import stat


def rules(expected, previous):
    home = Path.home()
    config = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    common = home / ".agents/AGENTS.md"
    source = Path(expected) if expected else common
    paths = {
        "shared": common,
        "config": config / "AGENTS.md",
        "claude": home / ".claude/CLAUDE.md",
        "codex": home / ".codex/AGENTS.md",
        "pi": Path(os.environ.get("PI_CODING_AGENT_DIR") or home / ".pi/agent") / "AGENTS.md",
        "opencode": Path(os.environ.get("OPENCODE_CONFIG_DIR") or config / "opencode") / "AGENTS.md",
        "agy": home / ".gemini/config/AGENTS.md",
        "grok": home / ".grok/AGENTS.md",
        "copilot": Path(os.environ.get("COPILOT_HOME") or home / ".copilot") / "copilot-instructions.md",
        "qwen": Path(os.environ.get("QWEN_HOME") or home / ".qwen") / "AGENTS.md",
        "mcode": Path(os.environ.get("MINIMAX_DATA_DIR") or home / ".minimax") / "AGENTS.md",
        "kilo": config / "kilo/AGENTS.md",
        "freebuff": home / ".AGENTS.md",
    }
    # Secondary accounts should link their instructions back to the primary home.
    for harness, variable in (("codex", "CODEX_HOME"), ("claude", "CLAUDE_CONFIG_DIR"), ("grok", "GROK_HOME")):
        active = os.environ.get(variable)
        label = harness + "-active"
        if active and Path(active) != paths[harness].parent:
            paths[label] = Path(active) / paths[harness].name
        elif label in previous:
            # A different terminal may not select that account. Its path is never saved.
            yield dict(name="agents", subject=label, status="unavailable", state="inactive",
                       detail="Check again in the environment that selected the alternate home.")
    for name, path in paths.items():
        if name != "shared" and not name.endswith("-active") and name not in previous and not (
                path.is_symlink() if name == "freebuff" else path.parent.is_dir()):
            continue
        try:
            if not path.exists():
                state = "broken" if path.is_symlink() else "missing"
            elif not source.is_file() or not os.access(source, os.R_OK):
                state = "unavailable"
            else:
                state = "linked" if path.samefile(source) else "separate"
        except OSError:
            state = "unavailable"
        status = {"linked": "ok", "unavailable": "unavailable"}.get(state, "warning")
        result = dict(name="agents", subject=name, status=status, state=state,
                      issues=[state] if status == "warning" else [],
                      detail={"linked": "Uses the shared instructions.", "missing": "No instruction file.",
                              "broken": "Broken instruction link.", "separate": "Separate file. Review before linking.",
                              "unavailable": "Cannot verify against the shared file."}[state])
        if name.endswith("-active"):
            # The files can all point to the same shared rules. Compare the selected homes.
            result["_identity"] = hashlib.sha256(os.fsencode(path.parent.absolute())).hexdigest()
        yield result


def candidates(name, mise, home):
    """Keep PATH order. Repeated directories and aliases to one file count once."""
    found = set()
    for directory in dict.fromkeys(os.get_exec_path()):
        path = Path(directory) / name
        try:
            info = path.stat()
            identity = (info.st_dev, info.st_ino)
            if identity in found or not stat.S_ISREG(info.st_mode) or not os.access(path, os.X_OK):
                continue
            target = path.resolve(strict=True)
        except (OSError, RuntimeError):
            continue
        found.add(identity)
        if path.absolute().parent == mise / "shims":
            source = "mise-shim"
        elif target.is_relative_to(mise / "installs"):
            source = "mise"
        elif target.is_relative_to("/usr"):
            source = "system"
        elif target.is_relative_to(home):
            source = "user"
        else:
            source = "other"
        # A shim and the manager it points to can behave differently.
        yield source, hashlib.sha256(os.fsencode(f"{source}/{target}/{identity}/{info.st_mtime_ns}")).hexdigest()


def tool(name):
    # Look for executable files only. Do not invoke mise, a shim or a shell startup file.
    home = Path.home()
    data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
    mise = Path(os.environ.get("MISE_DATA_DIR") or data / "mise")
    matches = list(candidates(name, mise, home))
    if matches:
        sources = [source for source, _ in matches]
        detail = f"First on PATH is {sources[0]}."
        if len(sources) > 1:
            detail += " Also on PATH, " + ", ".join(sources[1:]) + "."
        return dict(status="ok", detail=detail, on_path=True, sources=sources, _identity=matches[0][1])
    pnpm = Path(os.environ.get("PNPM_HOME") or data / "pnpm")
    dirs = [home / ".local/bin", pnpm, pnpm / "bin", Path("/usr/bin")]
    runtime = {"bundle": "ruby", "rails": "ruby", "npm": "node", "pnpm": "node"}.get(name, name)
    dirs.extend((mise / "installs" / runtime).glob("*/bin"))
    found = any((d / name).is_file() and os.access(d / name, os.X_OK) for d in dirs)
    detail = "Executable found outside this PATH." if found else "Missing from this PATH."
    return dict(status="warning", detail=detail, on_path=False, found_elsewhere=found)
