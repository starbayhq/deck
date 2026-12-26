#!/usr/bin/env bash
# Test the two transfer payloads without a hypervisor, network or a real home.
set -euo pipefail
cd -P "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
kit="$tmp/test kit"
mkdir -p "$kit/tests" "$kit/mpv" "$kit/.git"
printf '%s\n' '# private comment' mpv ghostty >"$kit/packages.list"
printf '%s\n' example >"$kit/mpv/deck.conf"
echo 'exit 42' >"$kit/tests/verify-kit.bash"
touch "$kit/.git/config" "$kit/other"
chmod 755 "$kit/tests/verify-kit.bash"
printf '%s\n' packages.list mpv/deck.conf tests/verify-kit.bash >"$tmp/list"
stage=$(mktemp -d "$tmp/stage.XXXXXXXX")
./tests/prepare-kit.sh "$kit" "$tmp/list" "$stage"
printf 'mpv\nghostty\n' | cmp - "$stage/requests"
mkdir "$tmp/out"
tar -xf "$stage/kit.tar" -C "$tmp/out"
diff -u <(sort "$tmp/list") <(find "$tmp/out" -type f -printf '%P\n' | sort)
[[ -x $tmp/out/tests/verify-kit.bash ]]
cmp "$kit/mpv/deck.conf" "$tmp/out/mpv/deck.conf"
reject() {
    local folder
    folder=$(mktemp -d "$tmp/bad.XXXXXXXX")
    printf '%s\n' packages.list "$1" >"$tmp/list"
    if ./tests/prepare-kit.sh "$kit" "$tmp/list" "$folder" 2>/dev/null; then exit 1; fi
    [[ ! -e $folder/kit.tar && ! -e $folder/requests ]]
}
ln -s mpv "$kit/link"
ln "$kit/other" "$kit/shared"
for path in link/deck.conf shared .git/config packages.list ../list mpv "$kit/other"; do reject "$path"; done
printf '%s\n' --config >"$kit/packages.list"
reject mpv/deck.conf
echo 'VM input list, online package names and offline files passed.'
