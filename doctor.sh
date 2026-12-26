#!/bin/bash -p
# Keep the caller's PATH for inspection, never for loading the inspector.
exec /usr/bin/python3 -IBS "$(/usr/bin/dirname -- "$0")/lib/doctor.py" "$@"
