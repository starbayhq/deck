#!/usr/bin/env bash
# Preview, enable, update or remove the Starship Dawn greeting.
set -euo pipefail
umask 077
cd -P -- "$(dirname -- "$0")/.."
source lib/files.sh
source config/bash/sunrise.bash

usage() { echo "Usage: tools/sunrise.sh [--json] [--undo] [--apply]" >&2; exit 2; }
source tools/optional.bash sunrise "$@"
name='Dawn sunrise'
target=$HOME/.bashrc
conflict() { report 3 conflict "$1"; }

art=$(sunrise)
if ! "$json" && ! "$undo" && ! "$apply" && [[ -z ${NO_COLOR:-} ]]; then
    printf '%b\n' "$art"
fi

# Keep the greeting self-contained. A terminal never runs code from a checkout.
greeting_block() {
    cat <<'BASH'

# Deck sunrise
if [[ $- == *i* && -t 0 && -t 1 && ${TERM:-dumb} != dumb &&
      -z ${NO_COLOR:-}${SSH_CONNECTION:-}${SSH_TTY:-}${BASH_EXECUTION_STRING:-}${DECK_SUNRISE_SHOWN:-} ]]; then
    export DECK_SUNRISE_SHOWN=1
BASH
    printf "    builtin printf '%s\\\\n'\n" "$1"
    echo 'fi'
    echo '# End Deck sunrise'
}
block=$(greeting_block "$art")$'\n'

[[ $HOME == /* && -O $HOME && $(realpath -e -- "$HOME") == "$HOME" ]] ||
    conflict "Use an absolute, unlinked home directory."
if "$apply"; then
    exec 9<"$HOME"
    flock -n 9 || conflict "Another setup is in progress."
fi
[[ ! -L $target && -f $target && -O $target && -r $target && -w $target && $(stat -c %h "$target") == 1 ]] ||
    conflict "Keep your existing Bash setup. Only a regular, writable ~/.bashrc can be edited."
before=$(fingerprint "$target")
IFS= read -r -d '' old <"$target" && conflict "Expected a plain text ~/.bashrc."

if [[ $old == *'Deck sunrise'* || $old == *DECK_SUNRISE_SHOWN* ]]; then
    installed=$block
    if [[ $old != *"$installed"* ]]; then
        # Match the complete original block, including Dawn's fixed background.
        installed=$(greeting_block "$(sunrise '30;40;43')")$'\n'
        [[ $old == *"$installed"* ]] || conflict "Keep the edited greeting. Review it in ~/.bashrc."
    fi
    prefix=${old%%"$installed"*}
    after=${old#*"$installed"}
    [[ $prefix$after != *'Deck sunrise'* ]] || conflict "Review the duplicate sunrise in ~/.bashrc."
    if "$undo"; then
        "$apply" || report 0 pending "Remove the greeting from ~/.bashrc with ./tools/sunrise.sh --undo --apply."
        # The separator belongs to the block unless two personal lines now need it.
        if [[ -n $prefix && $prefix != *$'\n' && -n $after ]]; then prefix+=$'\n'; fi
        new=$prefix$after
        status=removed
    elif [[ $installed != "$block" ]]; then
        "$apply" || report 0 pending "Run ./tools/sunrise.sh --apply to use your terminal background in the greeting."
        new=$prefix$block$after
        status=updated
    else
        report 0 present "Enabled. Run ./tools/sunrise.sh --undo --apply to remove it."
    fi
else
    "$undo" && report 0 absent "No greeting to remove."
    [[ ${old%$'\n'} != *'\' ]] || conflict "Finish the trailing continuation in ~/.bashrc first."
    "$apply" || report 0 pending "Run ./tools/sunrise.sh --apply to add this greeting to ~/.bashrc for new local Bash terminals."
    new=$old$block
    status=added
fi

stage=$(mktemp -- "$HOME/.deck-sunrise.XXXXXXXX")
trap 'rm -f -- "$stage"' EXIT
printf '%s' "$new" >"$stage"
warnings=$(bash -n "$stage" 2>&1) && [[ -z $warnings ]] || conflict "Check Bash syntax in ~/.bashrc before changing it."
chmod --reference="$target" "$stage"
expected=$(fingerprint "$stage")
[[ $(fingerprint "$target") == "$before" ]] || conflict "~/.bashrc changed. Preview again."
mv -T -- "$stage" "$target"
[[ $(fingerprint "$target") == "$expected" ]] || conflict "Check the saved ~/.bashrc."
report 0 "$status" "Open a new Bash terminal to see the change."
