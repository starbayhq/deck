#!/usr/bin/env bash
# Preview, enable, update or remove the Fastfetch logo or the optional Bash greeting.
set -euo pipefail
umask 077
cd -P -- "$(dirname -- "$0")/.."
source lib/files.sh
source config/bash/sunrise.bash

usage() { echo "Usage: tools/sunrise.sh [--bash] [--json] [--undo] [--apply]" >&2; exit 2; }
greeting=false
if [[ ${1:-} == --bash ]]; then greeting=true; shift; fi
source tools/optional.bash sunrise "$@"
name='Dawn sunrise'
target=$HOME/.config/fastfetch/config.jsonc
if "$greeting"; then target=$HOME/.bashrc; fi
conflict() { report 3 conflict "$1"; }

[[ $HOME == /* && -O $HOME && $(realpath -e -- "$HOME") == "$HOME" ]] ||
    conflict "Use an absolute, unlinked home directory."
if "$apply"; then
    exec 9<"$HOME"
    flock -n 9 || conflict "Another setup is in progress."
fi
# Omarchy measures about.txt as plain text. Put the colored logo in the
# user config instead. A digest distinguishes our copy from a later edit.
stock=/etc/fastfetch/config.jsonc
logo=keep
plan_logo() {
    [[ ${XDG_CONFIG_HOME:-$HOME/.config} == "$HOME/.config" ]] && safe_path "$target" || return 0
    local body hash
    original=$(fingerprint "$target")
    if [[ $original != absent ]]; then
        [[ -f $target && -O $target && -r $target && $original != unsafe ]] || return 0
        hash=$(tail -n +2 "$target" | sha256sum)
        [[ $(head -n 1 "$target") == "// Deck sunrise ${hash%% *}" ]] || return 0
        if "$undo"; then logo=remove; return; fi
    else
        "$undo" && return 0
        # Fastfetch marks every existing config. Only the first one wins.
        [[ $(fastfetch --list-config-paths 2>/dev/null | grep -F ' (*)' | head -1) == '/etc/fastfetch/ (*)' ]] || return 0
        cmp -s "$HOME/.config/omarchy/branding/about.txt" /usr/share/omarchy/icon.txt || return 0
    fi
    body=$(jq -e --arg art "$(printf '%b' "$art")" '
        select(.logo.source == "~/.config/omarchy/branding/about.txt") |
        .logo.type="data-raw" | .logo.source=$art | .logo.padding.top=7 | .logo.padding.left=1' "$stock" 2>/dev/null) || return 0
    hash=$(sha256sum <<<"$body")
    generated="// Deck sunrise ${hash%% *}"$'\n'$body
    if cmp -s "$target" - <<<"$generated"; then logo=present; else logo=write; fi
}

if ! "$greeting"; then
    art=$(fastfetch_sunrise)
    if ! "$json" && ! "$undo" && ! "$apply" && [[ -z ${NO_COLOR:-} ]]; then printf '%b\n' "$art"; fi
    plan_logo
    case $logo in
        present) report 0 present "Fastfetch uses Sunrise." ;;
        keep) report 0 preserved "Leave Fastfetch settings unchanged." ;;
        remove) message="Remove Deck's Fastfetch override." ;;
        write) message="Set the Fastfetch logo in ~/.config/fastfetch/config.jsonc." ;;
    esac
    "$apply" || report 0 pending "$message"
    safe_path "$target" && [[ $(fingerprint "$target") == "$original" ]] || conflict "Fastfetch changed. Preview again."
    if [[ $logo == remove ]]; then
        rm -- "$target"
        report 0 removed "Removed Deck's Fastfetch override."
    fi
    mkdir -p -- "${target%/*}"
    stage=$(mktemp -- "${target%/*}/.sunrise.XXXXXXXX")
    trap 'rm -f -- "$stage"' EXIT
    printf '%s\n' "$generated" >"$stage"
    if [[ $original == absent ]]; then
        mv -T --update=none-fail -- "$stage" "$target" || conflict "Fastfetch changed. Preview again."
    else
        [[ $(fingerprint "$target") == "$original" ]] || conflict "Fastfetch changed. Preview again."
        mv -T -- "$stage" "$target"
    fi
    cmp -s "$target" - <<<"$generated" || conflict "Check your Fastfetch config."
    report 0 updated "Run fastfetch to see Sunrise."
fi

art=$(sunrise)
if ! "$json" && ! "$undo" && ! "$apply" && [[ -z ${NO_COLOR:-} ]]; then
    printf '%b\n' "$art"
fi

block=$(greeting_block "$art")$'\n'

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
        "$apply" || report 0 pending "Remove the greeting from ~/.bashrc with ./tools/sunrise.sh --bash --undo --apply."
        # The separator belongs to the block unless two personal lines now need it.
        if [[ -n $prefix && $prefix != *$'\n' && -n $after ]]; then prefix+=$'\n'; fi
        new=$prefix$after
        status=removed
    elif [[ $installed != "$block" ]]; then
        "$apply" || report 0 pending "Run ./tools/sunrise.sh --bash --apply to use your terminal background in the greeting."
        new=$prefix$block$after
        status=updated
    else
        report 0 present "Enabled. Run ./tools/sunrise.sh --bash --undo --apply to remove it."
    fi
else
    "$undo" && report 0 absent "No greeting to remove."
    [[ ${old%$'\n'} != *'\' ]] || conflict "Finish the trailing continuation in ~/.bashrc first."
    "$apply" || report 0 pending "Run ./tools/sunrise.sh --bash --apply to add this greeting to ~/.bashrc for new local Bash terminals."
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
