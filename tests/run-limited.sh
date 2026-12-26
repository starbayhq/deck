#!/usr/bin/env bash
set -euo pipefail
cd -P "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export PATH="$tmp:/usr/bin" HOME=$tmp
cat >"$tmp/systemd-run" <<'FAKE'
#!/bin/bash
printf '%s\0' "$@" > "$HOME/args"
exit 17
FAKE
chmod +x "$tmp/systemd-run"
limited=("$PWD/tools/run-limited.sh" --high 512M --max 1G --swap 0)
"${limited[@]}" --json | jq -e '.MemoryHigh=="512M" and .MemoryMax=="1G" and .MemorySwapMax=="0" and .inherit_slice' >/dev/null
"${limited[@]}" >/dev/null
for args in '--json -- false' '--high 256M' '--' '--swap 1G' '--invalid'; do
    rc=0
    "${limited[@]}" $args 2>/dev/null || rc=$?
    [[ $rc == 2 ]]
done
for value in 512M 1024M 2G -1G 0 010M 1GB '2M;touch'; do
    tools/run-limited.sh --high "$value" --max 512M --swap 1G -- false 2>/dev/null && exit 1
done
[[ ! -e $tmp/args ]]
cmd=(make 'space name' '--property=MemoryMax=infinity' '${USER}' '')
rc=0
"${limited[@]}" -- "${cmd[@]}" || rc=$?
[[ $rc == 17 ]]
printf '%s\0' --user --scope --collect --quiet --slice-inherit --expand-environment=no \
    '--description=Limited foreground job' -p MemoryHigh=512M -p MemoryMax=1G -p MemorySwapMax=0 -- "${cmd[@]}" | cmp - "$tmp/args"
echo 'Foreground job preview, limits, inheritance, literal arguments and exit status passed.'
