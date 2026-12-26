# Show one inspection to a person or an agent. Nothing here changes a file.
json_report() {
    # Package names were validated without whitespace. Preserve list order,
    # even when a prerequisite blocks dependency resolution.
    jq -s --arg size "$1" --arg id "$id" --arg op "$operation" --arg choices "$choices" --arg flight_kit "$flight_kit" \
        --arg requested "${requested[*]}" --arg missing "${missing[*]}" --arg list "$package_list" \
        --argjson applied "$applied" --argjson blocked "$blocked" --slurpfile previous "$work/previous" \
        '{plan_id:$id, operation:$op, selection:$choices, applied:$applied,
          ready:($blocked == 0), actions:., changes:$previous} +
          (if $size != "" then {ghostty_font_size:($size|tonumber)} else {} end) +
          (if $flight_kit != "" then {flight_kit:$flight_kit} else {} end) +
          (if $list != "" then {package_list:$list} else {} end) +
          (if $ARGS.positional != [] then {also_recorded:$ARGS.positional} else {} end) +
          (if ($flight_kit != "" or $list != "") and $op != "uninstall" then
             {packages:{requested:($requested|split(" ")),missing:($missing|split(" "))}}
           else {} end)' "$work/actions" --args -- "${other[@]}"
}

# Read just the size in Ghostty's settings. A personal include can win even
# when the kit link is correct. A running Ghostty has to reload before even a
# new window uses the result. Never print the whole config.
ghostty_size() {
    ghostty +show-config --changes-only=false |
        awk '$1 == "font-size" && $2 == "=" && $3 ~ /^[0-9]+([.][0-9]+)?$/ {print $3; found++}
             END {if (found != 1) exit 1}'
}

# Deck and a kit are undone separately. Print the path of a connected one.
connected_kit() {
    local file path
    for file in "$HOME"/.local/state/{starbay,starbase}-flight-kit/flight-kit; do
        if [[ -f $file ]] && IFS= read -r -d '' path <"$file"; then printf '%s' "$path"; return; fi
    done
    return 1
}

# Undo leaves the other scope alone. Set the caller's `other` to the command that
# previews it, or leave it empty.
other_undo() {
    local kit record
    other=()
    [[ $operation == uninstall ]] || return 0
    if [[ -n $flight_kit ]]; then
        for record in "$HOME"/.local/state/{starbay,starbase}-deck/*/before; do
            if [[ -e $record ]]; then other=(./uninstall.sh --dry-run); fi
        done
    elif kit=$(connected_kit); then
        other=(./uninstall.sh --flight-kit "$kit" --dry-run)
    fi
}

first_edit() {
    local file="$flight_kit/ghostty/deck.conf"
    [[ $1 == 12 && ! -e $HOME/.config/ghostty/config.user && ! -L $HOME/.config/ghostty/config.user &&
       $file -ef $HOME/${targets[ghostty]} ]] || return 0
    jq -se 'any(.[]; .key=="ghostty")' "$work/previous" >/dev/null || return 0
    cmp -s "$file" flight-kit/ghostty/deck.conf || return 0
    printf '\n  %sMake it yours%s\n' "$accent" "$reset"
    printf '  omarchy launch editor %q\n' "$file"
    echo '  Change font-size = 12 to font-size = 14 and save.'
    echo '  Press Ctrl+Shift+Comma in Ghostty to reload. Set it back to 12 to undo.'
}

# Name the plugins that are ready, and the command that turns on just those.
plugins_off() {
    local key names=''
    local -a off=()
    for key in "${plugins[@]}"; do
        if selected "$key" && [[ $(plugin_folders "$key" | wc -l) == 1 && $(plugin_switch "$key") == off ]]; then
            off+=("$key")
            names+="${names:+, }${key^}"
        fi
    done
    (( ${#off[@]} )) || return 0
    printf '\n  Turned off  %s\n' "$names"
    if (( ${#off[@]} == ${#plugins[@]} )); then echo '  ./enable.sh all  Turn them on, or name the ones you want'
    else printf '  ./enable.sh %s  Turn on what you want\n' "${off[*]}"; fi
}

show() {
    local size='' accent='' reset=''
    local -a other
    other_undo
    if [[ -n $flight_kit && $operation != uninstall ]] && (( ! dry && ! blocked && ! ${#changes[@]} )) &&
        jq -se 'any(.[]; .key=="ghostty")' "$work/actions" >/dev/null && command -v ghostty >/dev/null; then
        size=$(ghostty_size) || size=''
    fi
    if (( json )); then
        json_report "$size"
        reported=1
        return
    fi
    if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
        accent=$'\033[1;38;2;255;171;115m'
        reset=$'\033[0m'
    fi
    printf '\n%sStarbay Deck%s   /   Omarchy\n\n' "$accent" "$reset"
    if [[ -n $package_list ]]; then
        printf '  Packages only  %s\n  No app settings or theme changes. Packages stay installed.\n\n' "$package_list"
    elif [[ -n $flight_kit ]]; then
        printf '  Flight Kit  %s\n\n' "$flight_kit"
        if [[ $operation == install && $applied == false ]] && (( ${#changes[@]} || blocked )); then
            echo "  Edits to linked settings take effect when the app reads them."
            echo "  Keep your launchers with --keep-terminal or --keep-editor."
            echo "  Use --skip-volume to leave out volume keys."
        fi
    elif stock_selection && [[ $operation == install && $applied == false ]]; then
        if selected dawn; then echo "  Starship Dawn  /  Your apps, launchers and shortcuts stay yours."; fi
        if [[ $choices != dawn ]]; then echo "  Optional plugins  /  Installed, but off until you turn them on."; fi
    fi
    if [[ $operation == install && $applied == true && $blocked == 0 && ${#changes[@]} == 0 ]]; then
        printf '  Changes applied and verified  %s\n' "$(wc -l <"$work/previous")"
        jq -r 'select(.status == "preserved") | "  Kept  \(.target)\n    \(.effect)"' "$work/actions"
    elif [[ $operation == uninstall && $applied == true && $blocked == 0 && ${#changes[@]} == 0 ]]; then
        printf '  Undone and verified  %s\n' "$(wc -l <"$work/previous")"
        jq -r '"  \(if .status == "preserved" then "Kept  " else "" end)\(.target)\n    \(.effect)"' "$work/actions"
    else
        # Keep blocking instructions visible after long package lists and diffs.
        jq -rs --arg home "$HOME/" 'sort_by(.status | IN("conflict","waiting","failed")) | .[] |
        "  \(.status)  \(.target | if startswith($home) then "~/" + ltrimstr($home) else . end)\n    \(.effect)" +
        (if .source and .status == "present" then "\n    Linked to \(.source)" else "" end) +
        (if .diff then "\n" + .diff else "" end)' "$work/actions"
    fi
    if (( blocked )); then
        echo "Resolve the items above, then preview again."
    elif (( ${#changes[@]} )); then
        # Keep package privileges and launcher changes next to the prompt
        # even if the full plan has scrolled off the screen.
        if [[ $operation == install && -n $flight_kit ]]; then
            printf '\n  %sFlight Kit%s   /   Pending changes  %s\n' "$accent" "$reset" "${#changes[@]}"
            if (( ${#missing[@]} )); then printf '  Install with sudo    %s and dependencies\n' "${missing[*]}"; fi
            if [[ -v observed[terminal] ]]; then echo '  Default terminal     Ghostty'; fi
            if [[ -v observed[editor] ]]; then echo '  Default editor       Zed'; fi
            if [[ -v observed[plugin] ]]; then echo '  Enable JotDown       Unsandboxed overlay and service'; fi
        fi
        if (( dry )); then printf '\nReview ID  %s\n' "$id"; fi
    elif [[ $operation == uninstall ]]; then
        if jq -se 'any(.[]; .status=="preserved")' "$work/actions" >/dev/null; then
            echo "Deck kept the files above and their backups for you to review."
        elif (( ! ${#other[@]} )); then
            echo "Nothing left to undo."
        fi
        if (( ${#other[@]} )); then
            if [[ -n $flight_kit ]]; then echo "Deck's theme is separate. To undo it too, preview it first."
            else echo "Your Flight Kit is still connected. To undo it too, preview it first."; fi
            printf -v other '%q ' "${other[@]}"
            printf '  %s\n' "${other% }"
        fi
    else
        if stock_selection && [[ $applied == true ]] && jq -se 'any(.[]; .key=="theme" and .status=="present")' "$work/actions" >/dev/null; then
            printf '\nStarship Dawn is active.\n'
            if (( ! yes )); then echo '  Try Super+2 for a clear view if workspace 2 is empty.'; fi
        elif [[ -n $flight_kit ]]; then
            printf '\nYour Flight Kit is ready.\n'
        elif ! stock_selection || ! selected dawn; then
            printf '\nYour selection is ready.\n'
        fi
        if selected ghostty && (( terminal )) && opens_ghostty; then echo "  Super+Enter      Open Ghostty"; fi
        if selected zed && (( editor )) && opens_zed; then echo "  Super+Shift+N    Open Zed"; fi
        if jq -se 'any(.[]; .key=="keys" and .status=="present")' "$work/actions" >/dev/null; then
            if selected volume; then echo "  Super+Ctrl+↑/↓   Adjust volume"; fi
            if selected jotdown && jq -se 'map({key,value:.status}) | from_entries | (.plugin // .jotdown) == "present"' \
                "$work/actions" >/dev/null; then echo "  Super+Ctrl+J     Capture a note"; fi
            echo "  Super+K          Find shortcuts"
        fi
        if selected dawn; then echo "  Super+Ctrl+Space Pick a wallpaper"; fi
        if selected dawn && [[ $applied == true ]]; then
            echo '  ./tools/sunrise.sh  Preview the optional Bash greeting'
        fi
        plugins_off
        if [[ -n $size ]]; then printf '  Ghostty          %s pt in your settings\n' "$size"; fi
        if [[ $applied == true && $yes == 0 && ! -e $HOME/flight-kit && ! -L $HOME/flight-kit ]] && stock_selection && selected dawn &&
            ! connected_kit >/dev/null; then
            printf '\n  Want Ghostty, Zed and mpv too? Copy the starter, then preview it from Deck.\n'
            echo '  mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"'
            echo '  ./install.sh --flight-kit "$HOME/flight-kit" --dry-run'
        elif [[ $applied == true && $yes == 0 && -n $flight_kit ]]; then
            first_edit "$size"
        fi
    fi
}
