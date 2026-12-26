#!/usr/bin/python3 -IBS
"""Record a reviewed step or inspect the local maintenance history. Never execute a step."""
import argparse
import json
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))
from health_state import save, state_file, timestamp

STATES = ("started", "applied", "skipped", "kept", "pending-restart", "pending-reboot",
          "verified", "undone", "failed", "stopped")
OPEN = {"started", "applied", "pending-restart", "pending-reboot", "failed", "stopped"}


def history(step, state):
    with state_file("maintenance.json", write=bool(step)) as path:
        records = json.loads(path.read_text()) if path.exists() else []
        if not isinstance(records, list):
            raise ValueError
        latest = {}
        for entry in records:
            if (entry["state"] not in STATES or not re.fullmatch(r"[a-z][a-z0-9_-]{0,47}", entry["step"])
                    or not re.fullmatch(r"[0-9T:+-]{25}", entry["time"]) or len(entry) != 3):
                raise ValueError
            latest[entry["step"]] = entry["state"]
        if step:
            if state == "started" and latest.get(step) == "started":
                raise SystemExit("This step already has an open start. Check for ongoing or interrupted work.")
            records.append(dict(time=timestamp(), step=step, state=state))
            latest[step] = state
            save(path, records)
        return records, {k: v for k, v in latest.items() if v in OPEN}


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("step", nargs="?", help="Short public step name, e.g. theme")
    parser.add_argument("state", nargs="?", choices=STATES)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if args.step is not None and (not args.state or not re.fullmatch(r"[a-z][a-z0-9_-]{0,47}", args.step)):
        parser.error("Provide a public step name and its state together.")
    try:
        records, pending = history(args.step, args.state)
    except FileNotFoundError:
        if args.step:
            raise SystemExit("Could not create private maintenance state.")
        records, pending = [], {}
    except (OSError, ValueError, TypeError, KeyError):
        raise SystemExit("Review the private maintenance log and permissions. No action was run.")
    if args.json:
        print(json.dumps(dict(history=records, pending=pending), indent=2))
    else:
        for entry in records[-1:] if args.step else records:
            print(entry["time"], entry["step"], entry["state"])
        print("Needs review:", ", ".join(f"{k} ({v})" for k, v in pending.items()) or "none")


if __name__ == "__main__":
    main()
