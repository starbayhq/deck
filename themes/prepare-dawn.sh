#!/usr/bin/env bash
# Prepare an independent copy for inspection. Never select or update a theme.
set -euo pipefail

source "$(dirname -- "$0")/../lib/archives.sh"
stop() { echo "$2" >&2; exit "$1"; }

if [[ $# == 1 && $1 == --sha256 ]]; then
    echo "${archive_digest[dawn]}"
    exit 0
fi

if (( $# < 1 || $# > 2 )); then
    echo "Usage: $0 DIRECTORY [DAWN.tar.gz]" >&2
    exit 2
fi
parent=$1
while [[ $parent == */ ]]; do parent=${parent%/}; done
if [[ ! -d $parent || -L $parent ]]; then
    echo "Choose an existing directory that is not a link." >&2
    exit 1
fi
target="$parent/starship-dawn"
if [[ -e $target || -L $target ]]; then
    echo "Leaving $target untouched. Choose a fresh directory." >&2
    exit 1
fi

stage=$(mktemp -d -- "$parent/.deck-dawn.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
if (( $# == 2 )) && [[ ! -f $2 ]]; then echo "Expected a Dawn archive file." >&2; exit 1; fi
prepare_archive dawn "$stage" "${2:-}"
mv --no-target-directory --update=none-fail -- "$stage/new" "$target"
printf '%s\n' "$target"
