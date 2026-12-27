#!/usr/bin/env bash
# Turn on the plugins that Deck installed. Omarchy keeps the switch, and each
# plugin sets up its own command and key.
set -euo pipefail
usage() {
    cat <<'HELP'
./enable.sh all                        Turn on all installed Deck plugins
./enable.sh hatchway systems           Turn on just the ones you name
./enable.sh                            See which ones are on

It says what changes and asks first. --yes answers for you.
HELP
}

CDPATH='' cd -- "$(dirname -- "$0")"
source lib/files.sh

names=() yes=0 all=0
while (( $# )); do
    case $1 in
        all) all=1 ;;
        --yes) yes=1 ;;
        --help|-h) usage; exit 0 ;;
        *)
            is_plugin "$1" || { echo "Unknown plugin or option $1." >&2; usage >&2; exit 2; }
            if [[ " ${names[*]} " != *" $1 "* ]]; then names+=("$1"); fi ;;
    esac
    shift
done
if (( EUID == 0 )); then echo "Run this as the workstation owner, without sudo." >&2; exit 2; fi
[[ ${XDG_CONFIG_HOME:-$HOME/.config} == "$HOME/.config" ]] || { echo "Deck supports Omarchy's standard user directories." >&2; exit 2; }

# Print on, off or missing.
state() {
    jq -r --arg id "starbay.$1" 'map(select(.id == $id)) |
        if length == 0 then "missing" elif .[0].enabled then "on" else "off" end' <<<"$listed"
}
list() {
    listed=$(omarchy plugin list --json 9<&-) && jq -e 'type == "array"' <<<"$listed" >/dev/null ||
        { echo "Cannot read Omarchy's plugins. Run this from your Omarchy session." >&2; return 2; }
}
# Take the setup lock before deciding what "all" includes. Listing stays read-only.
if (( all || ${#names[@]} )); then
    exec 9<"$HOME"
    flock -n 9 || { echo "Another Deck operation is in progress. Retry after it finishes." >&2; exit 4; }
fi
list || exit
if (( all )); then
    names=()
    for name in "${plugins[@]}"; do
        if [[ $(state "$name") != missing ]]; then names+=("$name"); fi
    done
    (( ${#names[@]} )) || { echo "No Deck plugins installed." >&2; exit 3; }
fi

if (( ! ${#names[@]} )); then
    for name in "${plugins[@]}"; do printf '  %-9s %s\n' "${name^}" "$(state "$name")"; done
    echo
    usage
    exit 0
fi

# Say why a plugin's own command can't set it up here. It writes to these places,
# where something of yours is in the way or leads elsewhere.
obstacle() {
    local name=$1 link="$HOME/.local/bin/$1" command="${folder[$1]}/bin/$1" icons="$HOME/.local/share/icons" found linked=0
    found=${folders[$name]}
    # Dockside and Systems have no command, and Hatchway only needs its key by then.
    if [[ $name == dockside || $name == systems || $name-${todo[$name]} == hatchway-unfinished || $(readlink -m -- "$link") == "$(readlink -m -- "$command")" ]]; then linked=1; fi
    if [[ $found != "${folder[$name]}" ]]; then
        printf '%s is in more than one folder. Keep one of them:\n%s\n' "${name^}" "$found"
    elif [[ ${found##*/} != "starbay.$name" && ! ( -L $found && ${found##*/} == "starbay.$name.dev-"* ) ]]; then
        echo "${name^} is in $found, where its own setup can't manage it. Rename that folder to starbay.$name."
    elif [[ $name == hatchway && $(key_plan) == unknown ]]; then
        echo "Hyprland doesn't say which keys you have, so Deck can't tell whether Hatchway needs one. Run this from your Omarchy session."
    elif (( ! linked )) && [[ -L $link ]]; then
        echo "Your link $link leads to $(readlink -- "$link"). Move it aside so that ${name^} can add its own command there."
    elif [[ $name == comet ]] && ! safe_path "$icons"; then
        echo "Comet would add its cursors to your linked $icons. If that is fine, run $command install yourself."
    elif (( ! linked )) && ! safe_path "${link%/*}"; then
        echo "${name^} would add its command to your linked ${link%/*}. If that is fine, run $command install yourself."
    else
        return 1
    fi
}

# Does a key open Hatchway? Print yes, or how to get one: add, or manual if its
# setup would write through a link of yours. Print unknown if Hyprland doesn't
# answer. The files alone say little, because Hyprland may not have loaded them.
key_plan() {
    local bound
    bound=$(hyprctl -j binds 2>/dev/null | jq -r 'if type != "array" then error("Expected keys") else any(.[]; .submap == "" and
        (.arg == "hatchway:toggle" or .description == "Hatchway launcher" or ("\(.arg)" | test("hatchway (toggle|show|run)")))) end' 2>/dev/null) || bound=''
    case $bound in
        true) echo yes ;;
        false) if safe_path "$HOME/.config/hypr/hyprland.lua" && safe_path "$HOME/.config/hypr/hatchway.lua"; then echo add; else echo manual; fi ;;
        *) echo unknown ;;
    esac
}
# Give Hatchway its key, if that is still what you agreed to.
add_key() {
    local command=$1 now attempt
    now=$(key_plan)
    if [[ $now == yes ]]; then return 0; fi
    if [[ $now != "$key" || $now == unknown ]]; then
        echo "Your Hyprland keys or settings changed since you answered, so Hatchway's key was left alone." >&2
        return 1
    fi
    if [[ $now == manual ]]; then
        printf 'To add the key, first save what this prints as ~/.config/hypr/hatchway.lua:\n  %q setup hyprland --print\n' "$command"
        printf 'Then add this line to your own hyprland.lua and run hyprctl reload:\n  require("hypr.hatchway")\n'
        return 0
    fi
    "$command" setup hyprland --yes 9<&- || return
    for attempt in {1..20}; do
        if [[ $(key_plan) == yes ]]; then return 0; fi
        sleep .1
    done
    echo "Hyprland still has no key for Hatchway. Check ~/.config/hypr/hatchway.lua and run hyprctl reload." >&2
    return 1
}
# A plugin added to a running shell can load only halfway. Hatchway then opens and
# searches, but saves nothing. It knows whether it has read its files.
hatchway_ready() {
    local attempt
    for attempt in {1..30}; do
        if [[ $("${folder[hatchway]}/bin/hatchway" call system.info 2>/dev/null 9<&- | jq -r '.data.ready' 2>/dev/null) == true ]]; then return 0; fi
        sleep .1
    done
    echo "Hatchway loaded, but it can't save anything yet. Run omarchy restart shell." >&2
    return 1
}
# Comet draws your cursor after Omarchy turns it on, and that can fail.
comet_ready() {
    local status
    status=$("${folder[comet]}/bin/comet" status 2>/dev/null 9<&-) && [[ $status != *"isn't drawn yet"* ]]
}

# off, on, or unfinished if an earlier try stopped halfway
pending=() absent=() failed=() retry=() key=unknown
declare -A folder=() folders=() todo=()
read_plugin_folders
for name in "${names[@]}"; do
    folder[$name]=${folders[$name]%%$'\n'*}
    todo[$name]=$(state "$name")
    if [[ ${todo[$name]} == missing || -z ${folder[$name]} ]]; then absent+=("$name"); continue; fi
    if [[ ${todo[$name]} == on ]]; then
        case $name in
            hatchway) [[ $(key_plan) == yes ]] || todo[$name]=unfinished ;;
            comet) comet_ready || todo[$name]=unfinished ;;
        esac
    fi
    if [[ ${todo[$name]} == on ]]; then
        echo "${name^} is already on."
        if [[ $name == hatchway ]] && ! hatchway_ready; then failed+=(Hatchway) retry+=(hatchway); fi
    elif obstacle "$name" >&2; then
        failed+=("${name^}") retry+=("$name")
    else
        pending+=("$name")
    fi
done
if (( ${#absent[@]} )); then
    printf -v absent '%s, ' "${absent[@]}"
    echo "Not installed: ${absent%, }. Use ./install.sh --only with the names you want, separated by commas." >&2
    echo "For a plugin you removed, follow its own installation guide." >&2
    exit 3
fi

if (( ${#pending[@]} )); then
    echo
    for name in "${pending[@]}"; do
        case $name-${todo[$name]} in
            hatchway-off) echo "  Hatchway  Adds the hatchway command to ~/.local/bin. From then on it keeps what you copy for a week." ;;
            hatchway-*) echo "  Hatchway  Is on, but has no key yet." ;;
            systems-*) echo "  Systems   Shows system activity in the bar. The desktop app stays separate." ;;
            dockside-*) echo "  Dockside  Shows a dock, then asks what to do with Omarchy's own." ;;
            comet-off) echo "  Comet     Changes your cursor and adds the comet command to ~/.local/bin." ;;
            comet-*) echo "  Comet     Is on, but hasn't drawn your cursor yet. Tries again, and adds the comet command to ~/.local/bin if it isn't there." ;;
            *) printf '  %-9s %s\n' "${name^}" "${plugin_about[$name]}" ;;
        esac
        if [[ $name == hatchway ]]; then
            key=$(key_plan)
            case $key in
                yes) echo "            Keeps the key you already have for it." ;;
                add) echo "            Opens with Ctrl+Alt+Space, from a new ~/.config/hypr/hatchway.lua that your hyprland.lua loads." ;;
                manual) echo "            Your Hyprland settings are linked, so you add its key yourself." ;;
            esac
        fi
    done
    printf '\nPlugins run inside Omarchy'\''s shell, without a sandbox.\n'
    if (( ! yes )); then
        [[ -t 0 && -t 1 ]] || { echo "Without a terminal, add --yes." >&2; exit 2; }
        read -r -p 'Turn on? [y/N] ' answer || answer=''
        if [[ ${answer,,} != y && ${answer,,} != yes ]]; then echo "Nothing changed."; exit 0; fi
    fi
fi

turn_on() {
    local name=$1 command="${folder[$1]}/bin/$1"
    local -A folders=()
    # A link can arrive while you read the question or another plugin starts.
    read_plugin_folders || return
    if obstacle "$name" >&2; then return 1; fi
    if [[ $name == dockside || $name == systems ]]; then
        omarchy plugin enable "starbay.$name" 9<&- || return
    elif [[ $name != hatchway || ${todo[$name]} == off ]]; then
        "$command" install 9<&- || return
    fi
    # Believe Omarchy rather than the command.
    if ! list || [[ $(state "$name") != on ]]; then
        echo "Omarchy did not turn on ${name^}." >&2
        return 1
    fi
    case $name in
        hatchway) add_key "$command" && hatchway_ready ;;
        comet) comet_ready || { echo "Check the cursor with comet status." >&2; return 1; } ;;
    esac
}

# A problem with one of them shouldn't hold back the others.
for name in "${pending[@]}"; do
    printf '\n%s\n' "${name^}"
    turn_on "$name" || { failed+=("${name^}"); retry+=("$name"); }
done
if (( ${#failed[@]} )); then
    printf -v failed '%s, ' "${failed[@]}"
    printf '\nNeeds a look: %s. See the messages above, then run ./enable.sh %s again.\n' "${failed%, }" "${retry[*]}" >&2
    exit 3
fi
if (( ! ${#pending[@]} )); then exit 0; fi
printf '\nTo turn off a plugin, run its command below.\n'
printf '  omarchy plugin disable starbay.%s\n' "${pending[@]}"
if [[ " ${pending[*]} " == *' dockside '* ]]; then echo "For Dockside, first set Omarchy dock back to Visible in its settings."; fi
echo 'That keeps a command and key. To see how to remove what Deck added, run ./uninstall.sh --dry-run.'
