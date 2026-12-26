"""Check file identity at Omarchy's instruction destinations. Never read or replace rules."""
import os
from pathlib import Path
import shutil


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
        yield dict(name="agents", subject=name, status=status, state=state,
                   issues=[state] if status == "warning" else [],
                   detail={"linked": "Uses the shared instructions.", "missing": "No instruction file.",
                           "broken": "Broken instruction link.", "separate": "Separate file. Review before linking.",
                           "unavailable": "Cannot verify against the shared file."}[state])


def tool(name):
    if shutil.which(name, path=os.environ.get("PATH", "")):
        return dict(status="ok", detail="Found on this PATH.", on_path=True)
    # Look for executable files only. Do not invoke mise, a shim or a shell startup file.
    home = Path.home()
    data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
    mise = Path(os.environ.get("MISE_DATA_DIR") or data / "mise")
    pnpm = Path(os.environ.get("PNPM_HOME") or data / "pnpm")
    dirs = [home / ".local/bin", pnpm, pnpm / "bin", Path("/usr/bin")]
    runtime = {"bundle": "ruby", "rails": "ruby", "npm": "node", "pnpm": "node"}.get(name, name)
    dirs.extend((mise / "installs" / runtime).glob("*/bin"))
    found = any((d / name).is_file() and os.access(d / name, os.X_OK) for d in dirs)
    detail = "Executable found outside this PATH." if found else "Missing from this PATH."
    return dict(status="warning", detail=detail, on_path=False, found_elsewhere=found)
