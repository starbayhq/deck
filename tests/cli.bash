# shellcheck shell=bash
# All installer tests start in a disposable home, disconnected from the session.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/test home"
mkdir "$HOME" "$tmp/bin"
unset DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
unset OMARCHY_PATH # Omarchy's commands find a running shell by it.
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME
mkdir "$tmp/run"
export XDG_RUNTIME_DIR="$tmp/run" # Without it, they look for your session.

cli_env=()
run() {
    local expected=$1 rc=0
    shift
    "${cli_env[@]}" "$@" --json >"$tmp/result" 2>"$tmp/log" </dev/null || rc=$?
    if (( rc != expected )) || [[ -e $HOME/unexpected ]]; then
        cat "$tmp/log" "$tmp/result" >&2
        echo "Expected $expected, got $rc for $*" >&2
        exit 1
    fi
}
assert_report() { jq -e "$1" "$tmp/result" >/dev/null; }
preview() {
    run 0 "$@" --dry-run
    id=$(jq -er 'select(.ready) | .plan_id | select(test("^[0-9a-f]{64}$"))' "$tmp/result")
}
apply() {
    preview "$@"
    run 0 "$@" --yes --expect-plan "$id"
    assert_report .ready
}
