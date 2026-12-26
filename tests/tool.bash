# shellcheck shell=bash
# Disposable home for command-line tools. Jobs still need the user manager.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp XDG_STATE_HOME="$tmp/state" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=''
unset GIT_DIR GIT_COMMON_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_CONFIG_COUNT
report="$tmp/report"
reject=()

# Keep arguments and captured output private even on an unexpected exit.
capture() {
    local expected=$1 rc=0
    shift
    "$@" </dev/null >"$report" 2>"$tmp/err" || rc=$?
    if [[ $rc != "$expected" ]]; then
        echo "${0##*/} at lines ${BASH_LINENO[*]} expected exit $expected and got $rc." >&2
        exit 1
    fi
    if [[ -e $tmp/unexpected ]] || grep -Fiq -e "$tmp" "${reject[@]}" "$report" "$tmp/err"; then
        echo "Unexpected execution or private output in ${0##*/} at lines ${BASH_LINENO[*]}." >&2
        exit 1
    fi
}
