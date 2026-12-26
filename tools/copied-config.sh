#!/usr/bin/env bash
# Keep the caller's working directory for relative template paths.
exec python3 -IB "$(dirname -- "$0")/copied_config.py" "$@"
