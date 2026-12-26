#!/usr/bin/env bash
# Run a single foreground build or test inside the caller's existing budget.
set -euo pipefail
usage() {
    echo 'Usage: ./tools/run-limited.sh --high SIZE --max SIZE --swap SIZE [--json | -- COMMAND [ARG...]]' >&2
    echo 'Use whole M or G units, for example 512M or 4G. Swap can also be 0.' >&2
    exit 2
}
high='' max='' swap='' json=false
while (($#)); do
    case $1 in
        --high|--max|--swap)
            [[ ${2:-} =~ ^[1-9][0-9]{0,5}[MG]$ || ( $1 == --swap && ${2:-} == 0 ) ]] || usage
            case $1 in
                --high) [[ ! $high ]] || usage; high=$2 ;;
                --max) [[ ! $max ]] || usage; max=$2 ;;
                --swap) [[ ! $swap ]] || usage; swap=$2 ;;
            esac
            shift ;;
        --json) json=true ;;
        --) shift; (( $# )) && [[ -n $1 ]] || usage; break ;;
        *) usage ;;
    esac
    shift
done
[[ -n $high && -n $max && -n $swap ]] || usage
(( $(numfmt --from=iec "$high") < $(numfmt --from=iec "$max") )) || usage
if "$json"; then
    (( $# == 0 )) || usage
    jq -n --arg MemoryHigh "$high" --arg MemoryMax "$max" --arg MemorySwapMax "$swap" \
        '{MemoryHigh:$MemoryHigh, MemoryMax:$MemoryMax, MemorySwapMax:$MemorySwapMax, inherit_slice:true}'
elif (( ! $# )); then
    echo "One foreground command, throttled at $high, memory capped at $max and swap at $swap."
    echo 'Add -- COMMAND [ARG...] to run it inside the current slice.'
else
    exec systemd-run --user --scope --collect --quiet --slice-inherit --expand-environment=no \
        --description='Limited foreground job' -p "MemoryHigh=$high" -p "MemoryMax=$max" -p "MemorySwapMax=$swap" -- "$@"
fi
