#!/usr/bin/env bash
# Turn on the plugins that Deck installed. Omarchy keeps the switch, and each
# plugin sets up its own command and key.
set -euo pipefail
usage() {
    cat <<'HELP'
./enable.sh all                        Turn on Hatchway, Dockside and Comet
./enable.sh hatchway dockside comet    Turn on just the ones you name
./enable.sh                            See which ones are on

It says what changes and asks first. --yes answers for you.
HELP
}

folder="$HOME/.config/omarchy/plugins"
names=() yes=0
while (( $# )); do
    case $1 in
        all) names=(hatchway dockside comet) ;;
        hatchway|dockside|comet) if [[ " ${names[*]} " != *" $1 "* ]]; then names+=("$1"); fi ;;
        --yes) yes=1 ;;
        --help|-h) usage; exit 0 ;;
        *) echo "Unknown plugin or option $1." >&2; usage >&2; exit 2 ;;
    esac
    shift
done
if (( EUID == 0 )); then echo "Run this as the workstation owner, without sudo." >&2; exit 2; fi
listed=$(omarchy plugin list --json) && jq -e 'type == "array"' <<<"$listed" >/dev/null ||
    { echo "Cannot read Omarchy's plugins. Run this from your Omarchy session." >&2; exit 2; }
# Print on, off or missing.
state() {
    jq -r --arg id "starbay.$1" 'map(select(.id == $id)) |
        if length == 0 then "missing" elif .[0].enabled then "on" else "off" end' <<<"$listed"
}

if (( ! ${#names[@]} )); then
    for name in hatchway dockside comet; do printf '  %-9s %s\n' "${name^}" "$(state "$name")"; done
    echo
    usage
    exit 0
fi

pending=() absent=()
for name in "${names[@]}"; do
    case $(state "$name") in
        on) echo "${name^} is already on." ;;
        off) pending+=("$name") ;;
        *) absent+=("${name^}") ;;
    esac
done
if (( ${#absent[@]} )); then
    echo "Not installed: ${absent[*]}. Run ./install.sh first, or add it with omarchy plugin add." >&2
    exit 3
fi
if (( ! ${#pending[@]} )); then exit 0; fi

echo
for name in "${pending[@]}"; do
    case $name in
        hatchway) echo "  Hatchway  Adds the hatchway command and opens with Ctrl+Alt+Space. From then on it keeps what you copy for a week." ;;
        dockside) echo "  Dockside  Shows a dock, then asks what to do with Omarchy's own." ;;
        comet)    echo "  Comet     Changes your cursor and adds the comet command." ;;
    esac
done
printf '\nPlugins run inside Omarchy'\''s shell, without a sandbox.\n'
if (( ! yes )); then
    [[ -t 0 && -t 1 ]] || { echo "Without a terminal, add --yes." >&2; exit 2; }
    read -r -p 'Turn on? [y/N] ' answer || answer=''
    if [[ ${answer,,} != y && ${answer,,} != yes ]]; then echo "Nothing changed."; exit 0; fi
fi

# A plugin added to a running shell can load only halfway. Hatchway then opens and
# searches, but saves nothing. It knows whether it has read its files.
hatchway_ready() {
    local attempt
    for attempt in {1..30}; do
        if [[ $("$command" call system.info 2>/dev/null | jq -r '.data.ready' 2>/dev/null) == true ]]; then return 0; fi
        sleep .1
    done
    echo "Hatchway loaded, but it can't save anything yet. Run omarchy restart shell." >&2
    return 1
}

# A problem with one of them shouldn't hold back the others.
failed=()
for name in "${pending[@]}"; do
    printf '\n%s\n' "${name^}"
    case $name in
        hatchway)
            command="$folder/starbay.hatchway/bin/hatchway"
            if ! "$command" install; then failed+=(Hatchway)
            else
                "$command" setup hyprland --yes || failed+=("Hatchway's key")
                hatchway_ready || failed+=("Hatchway's files")
            fi ;;
        dockside) omarchy plugin enable starbay.dockside || failed+=(Dockside) ;;
        comet) "$folder/starbay.comet/bin/comet" install || failed+=(Comet) ;;
    esac
done
if (( ${#failed[@]} )); then
    printf -v failed '%s, ' "${failed[@]}"
    printf '\nNeeds a look: %s. See the messages above.\n' "${failed%, }" >&2
    exit 3
fi
printf '\nTo turn one off again, run omarchy plugin disable with starbay.hatchway, starbay.dockside or starbay.comet.\n'
if [[ " ${pending[*]} " == *' dockside '* ]]; then echo "For Dockside, first set Omarchy dock back to Visible in its settings."; fi
