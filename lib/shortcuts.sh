# The shortcuts Deck added to this workstation, as a selection. Records from
# the first preview have no copy of the lines. Look for them in the file.
recorded_keys() {
    local file="$state/keys/added" lines=''
    if [[ ! -f $file ]]; then file="$HOME/${targets[keys]}"; fi
    if [[ -f $file ]]; then lines=$(<"$file"); fi
    if [[ $lines == *'o.bind("SUPER + CTRL + UP",'* ]]; then echo volume; fi
}

# Omarchy supplies the files Deck adds to here. One can be missing.
missing_config() {
    local next="Run omarchy refresh config ${targets[$1]#.config/}, then preview again."
    if [[ -d $state/$1 ]]; then next="Preview undo first. It restores the original."; fi
    row "$1" conflict "$HOME/${targets[$1]}" "This file is missing. $next"
}

# Only add bindings to the stock file. Reuse the same conflict check for
# interactive and unattended setup, including keycodes hidden by Super+K.
plan_keys() {
    local base=/usr/share/omarchy/config/hypr/bindings.lua
    local file="$HOME/${targets[keys]}" report current added="$work/keys.added" skip=''
    if [[ -L $file ]]; then
        if ! personal_input "$file"; then
            row keys conflict "$file" "Check the personal link and its parent directories."
            return
        fi
        row keys preserved "$file" "Your link controls shortcuts. Check your bindings in Super+K."
        return
    fi
    current=$(snapshot "$file")
    if [[ -d $state/keys && ( $current == "$(<"$state/keys/after")" || ( -f $state/keys/done && $current =~ ^[a-f0-9]{64}$ ) ) ]]; then
        # Without a copy of the lines, a missing one can be your own edit.
        if [[ -f $state/keys/added && $(recorded_keys) != volume ]]; then
            row keys conflict "$file" "Your setup did not include volume keys. Add them yourself with config/README.md or undo this setup first." "$current"
            return
        fi
        if [[ ! -f $state/keys/done ]]; then
            finish keys "$current"
        elif { [[ $current == "$(<"$state/keys/after")" ]] || keeps_addition keys "$current"; } && keys_active; then
            row keys present "$file" "Verified the selected shortcuts." "$current"
        elif [[ $current == "$(<"$state/keys/after")" ]]; then
            row keys conflict "$file" "The shortcuts are in this file but not active. Check hyprctl configerrors." "$current"
        else
            row keys preserved "$file" "Changed since setup. Your version controls these shortcuts. Check them in Super+K." "$current"
        fi
        return
    fi
    if [[ $current == absent ]]; then
        missing_config keys
        return
    fi
    if [[ $current == unsafe ]] || ! cmp -s "$base" "$file"; then
        if [[ -z $flight_kit ]]; then
            skip="leave volume out of the selection"
        else
            skip="uncomment --skip-volume in options.list"
        fi
        row keys conflict "$file" "This file has your own shortcuts, so Deck won't change it. To continue, $skip. See config/README.md to add shortcuts yourself." "$current"
        return
    fi
    if ! report=$(./config/hypr/check.sh --json) && [[ -z $report ]]; then
        row keys waiting "$file" "Check ./config/hypr/check.sh in the Omarchy session. After virtual keyboard input, press a key on the workstation keyboard and retry."
        return
    fi
    if ! jq -e '.volume.status == "available"' <<<"$report" >/dev/null; then
        skip="Exclude volume"
        if [[ -n $flight_kit ]]; then skip="Use --skip-volume"; fi
        row keys conflict "$file" "Keep the existing volume shortcut. $skip and preview again."
        return
    fi
    printf '\n' >"$added"
    cat config/hypr/volume.lua >>"$added"
    cat "$base" "$added" >"$work/keys"
    if [[ -n $flight_kit ]]; then skip=" Use --skip-volume to keep your shortcuts."; fi
    offer keys "$work/keys" "Bind Super+Ctrl+↑/↓ for volume and reload Hyprland.$skip" "$base"
}

keys_active() {
    local errors
    errors=$(hyprctl configerrors) || return 1
    [[ -z ${errors//[[:space:]]/} ]] &&
        hyprctl -j binds | jq -e --arg choices "$choices" --arg op "$operation" '
            def has_key($key; $name; $repeat):
                [.[] | select(.modmask == 68 and .submap == "" and (.key | ascii_upcase) == $key)] |
                if $op == "uninstall" then all(.[]; .description != $name or .repeat != $repeat)
                else length == 1 and (.[0] | .description == $name and .repeat == $repeat
                    and (.submap_universal | tostring) == "true") end;
            ($choices | split(",")) as $selected |
            type == "array" and length > 0 and
            (($selected | index("volume")) == null or (has_key("UP"; "Volume up"; true) and has_key("DOWN"; "Volume down"; true)))' >/dev/null
}

apply_keys() {
    local i reply record="$state/keys"
    if [[ $operation == uninstall ]]; then
        # The last install may have selected unrelated apps. Verify only the
        # bindings this undo takes out. Remember them in case the file is
        # restored but Hyprland does not reload it.
        local choices=''
        [[ $(snapshot "$HOME/${targets[keys]}") == "${observed[keys]}" ]] || stop 4 "Bindings changed. Preview undo again."
        if [[ ! -f $record/removed ]]; then
            # You may have replaced them with your own already.
            if [[ ${wanted[keys]:-} != "${observed[keys]}" ]]; then choices=$(recorded_keys); fi
            echo "$choices" >"$record/.removed"
            mv -T "$record/.removed" "$record/removed"
        fi
        choices=$(<"$record/removed")
        restore keys
    else
        publish keys
    fi
    reply=$(hyprctl reload) || stop 3 "Hyprland did not reload. Check hyprctl, then preview again. $reply"
    for i in {1..30}; do
        if keys_active; then
            if [[ $operation == uninstall ]]; then rm -rf -- "$record"; fi
            return
        fi
        sleep .1
    done
    stop 3 "Review hyprctl configerrors and the effective shortcuts."
}
