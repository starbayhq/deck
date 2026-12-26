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
    read -ra bad <<<"$args"
    "${limited[@]}" "${bad[@]}" 2>/dev/null || rc=$?
    [[ $rc == 2 ]]
done
for value in 512M 1G 0 010M 1GB '2M;touch'; do
    tools/run-limited.sh --high "$value" --max 512M --swap 1G -- false 2>/dev/null && exit 1
done
# The parent's 6 GiB includes 2 GiB in the nested slice. Only the inherited
# slice and its ancestors constrain the new unit, not the caller's scope.
mkdir -p "$tmp"/{lib,tools,self}
cp tools/run-limited.sh "$tmp/tools"
cp lib/capacity.py "$tmp/lib"
cat >"$tmp/lib/doctor.py" <<'PY'
from pathlib import Path
PROC = CGROUP = Path.home()
gib = str
def memory():
    return dict(total_bytes=10 << 30, available_bytes=6 << 30, swap_total_bytes=2 << 30,
                swap_free_bytes=2 << 30, pressure_percent=0)
PY
parent=$tmp/user@$UID.service
child=$parent/build.slice
mkdir -p "$child"
echo "0::/user@$UID.service/build.slice/test.scope" >"$tmp/self/cgroup"
for group in "$parent" "$child"; do
    echo 'some avg60=0.00' >"$group/memory.pressure"
    echo max >"$group/memory.max"
    echo max >"$group/memory.swap.max"
done
echo $((6 << 30)) >"$parent/memory.current"
echo $((9 << 30)) >"$parent/memory.high"
echo $((2 << 30)) >"$child/memory.current"
echo $((6 << 30)) >"$child/memory.high"
echo $((1 << 30)) >"$child/memory.swap.max"
echo $((1 << 29)) >"$child/memory.swap.current"
probe=("$tmp/tools/run-limited.sh" --capacity --high 3G --max 5G --swap 512M)
"${probe[@]}" --json | jq -e '.capacity|.status=="ok" and .high_headroom_bytes==3221225472
    and .max_headroom_bytes==5368709120 and .swap_headroom_bytes==536870912' >/dev/null
echo 'some avg60=15.00' >"$parent/memory.pressure"
rc=0
"${probe[@]}" -- false 2>"$tmp/advice" || rc=$?
[[ $rc == 1 ]]
grep -q 'fewer workers' "$tmp/advice"
rm "$child/memory.high"
rc=0
"${probe[@]}" --json >"$tmp/check" || rc=$?
[[ $rc == 3 ]]
jq -e '.capacity.status=="unavailable"' "$tmp/check" >/dev/null
[[ ! -e $tmp/args ]]
cmd=(make 'space name' '--property=MemoryMax=infinity' "\${USER}" '')
rc=0
"${limited[@]}" -- "${cmd[@]}" || rc=$?
[[ $rc == 17 ]]
printf '%s\0' --user --scope --collect --quiet --slice-inherit --expand-environment=no \
    '--description=Limited foreground job' -p MemoryHigh=512M -p MemoryMax=1G -p MemorySwapMax=0 -- "${cmd[@]}" | cmp - "$tmp/args"
echo 'Foreground job preview, limits, inheritance, literal arguments and exit status passed.'
