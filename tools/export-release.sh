#!/usr/bin/env bash
# Export only reviewed working files. Never copy directory contents or Git metadata.
set -euo pipefail
cd -P "$(dirname "$0")/.."
[[ $# == 0 && ! -t 1 ]] || { echo "Usage: ./tools/export-release.sh > deck.tar.gz" >&2; exit 2; }
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
umask 022
while IFS= read -r file; do
    if [[ ! -f $file || -L $file || $(realpath -e -- "$file") != "$PWD/$file" || $(stat -c %h -- "$file") != 1 ]]; then
        echo "Missing or unsafe release file: $file" >&2
        exit 1
    fi
    mode=644
    [[ ! -x $file ]] || mode=755
    install -Dm "$mode" -- "$file" "$stage/starbay-deck/$file"
done <tools/release-files

LC_ALL=C tar --sort=name --format=ustar --mtime=@0 --owner=0 --group=0 --numeric-owner \
    -C "$stage" -cf - starbay-deck | gzip -n
