# shellcheck shell=bash
# One optional addition. The caller validates the argument and sets name and target.
apply=false undo=false json=false item='' repo=''
for arg in "$@"; do
    case $arg in
        --apply) apply=true ;;
        --undo) undo=true ;;
        --json) json=true ;;
        -*) usage ;;
        *) [[ -z $item && -n $arg ]] || usage; item=$arg ;;
    esac
done
[[ -n $item ]] || usage

report() {
    if "$json"; then
        jq -cn --argjson code "$1" --arg status "$2" --arg effect "$3" --arg target "$target" \
            --arg name "$name" --arg source "$repo" \
            '{ready:($code==0), $status, $target, $effect} +
             (if $source=="" then {} else {$name, $source} end)'
    else
        printf '%s  %s\n%s\n' "$name" "$2" "$3"
    fi
    exit "$1"
}
