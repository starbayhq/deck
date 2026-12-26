#!/usr/bin/env bash
# Keep the working directory intact so the target can be relative.
set -euo pipefail
exec /usr/bin/python3 -IB "$(dirname "$0")/private-check.py" "$@"
