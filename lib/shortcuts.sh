# The shortcuts Deck added to this workstation, as a selection. Records from
# the first preview have no copy of the lines. Look for them in the file.
recorded_keys() {
    local file="$state/keys/added" lines=''
    if [[ ! -f $file ]]; then file="$HOME/${targets[keys]}"; fi
    if [[ -f $file ]]; then lines=$(<"$file"); fi
    if [[ $lines == *'o.bind("SUPER + CTRL + UP",'* ]]; then echo volume; fi
    if [[ $lines == *'o.bind("SUPER + CTRL + J",'* ]]; then echo jotdown; fi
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
    local file="$HOME/${targets[keys]}" report part current added="$work/keys.added" skip=''
    local -a flags=()
    if [[ -L $file ]]; then
        if ! personal_input "$file"; then
            row keys conflict "$file" "Check the personal link and its parent directories."
            return
        fi
        row keys preserved "$file" "Your link controls shortcuts. Check your bindings in Super+K."
        if selected jotdown; then plan_notes linked; fi
        return
    fi
    if selected jotdown; then
        flags+=(--include-jotdown)
        plan_notes
    fi
    current=$(snapshot "$file")
    if [[ -d $state/keys && ( $current == "$(<"$state/keys/after")" || ( -f $state/keys/done && $current =~ ^[a-f0-9]{64}$ ) ) ]]; then
        report=$(recorded_keys)
        for part in volume jotdown; do
            # Without a copy of the lines, a missing one can be your own edit.
            if selected "$part" && [[ -f $state/keys/added && $report != *"$part"* ]]; then
                skip="undo this setup and start again from Omarchy's original files."
                if [[ $part == volume ]]; then skip="Add it yourself with config/README.md, or $skip"; else skip="To add it, $skip"; fi
                row keys conflict "$file" "The $part shortcut was not part of your setup. $skip" "$current"
                return
            fi
        done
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
            skip="leave volume and jotdown out of the selection"
        else
            if selected volume; then skip="uncomment --skip-volume in options.list"; fi
            if selected jotdown; then skip+="${skip:+ and }omit --with-jotdown"; fi
        fi
        row keys conflict "$file" "This file has your own shortcuts, so Deck won't change it. To continue, $skip. See config/README.md to add shortcuts yourself." "$current"
        return
    fi
    if ! report=$(./config/hypr/check.sh "${flags[@]}" --json) && [[ -z $report ]]; then
        row keys waiting "$file" "Check ./config/hypr/check.sh in the Omarchy session. After virtual keyboard input, press a key on the workstation keyboard and retry."
        return
    fi
    : >"$added"
    for part in volume jotdown; do
        selected "$part" || continue
        if ! jq -e --arg name "$part" '.[$name].status == "available"' <<<"$report" >/dev/null; then
            skip="Exclude $part"
            if [[ -n $flight_kit ]]; then
                if [[ $part == volume ]]; then skip="Use --skip-volume"; else skip="Omit --with-jotdown"; fi
            fi
            row keys conflict "$file" "Keep the existing $part shortcut. $skip and preview again."
            return
        fi
        printf '\n' >>"$added"
        cat "config/hypr/$part.lua" >>"$added"
    done
    cat "$base" "$added" >"$work/keys"
    offer keys "$work/keys" "Append the requested keys and reload Hyprland." "$base"
}

keys_active() {
    local errors
    errors=$(hyprctl configerrors) || return 1
    [[ -z ${errors//[[:space:]]/} ]] &&
        hyprctl -j binds | jq -e --arg choices "$choices" --arg op "$operation" '
            def has_key($key; $name; $repeat):
                [.[] | select(.modmask == 68 and .submap == "" and (.key | ascii_upcase) == $key)] |
                if $op == "uninstall" then all(.[]; .description != $name or .repeat != $repeat)
                else length == 1 and .[0].description == $name and .[0].repeat == $repeat end;
            ($choices | split(",")) as $selected |
            type == "array" and length > 0 and
            (($selected | index("volume")) == null or (has_key("UP"; "Volume up"; true) and has_key("DOWN"; "Volume down"; true))) and
            (($selected | index("jotdown")) == null or has_key("J"; "JotDown"; false))' >/dev/null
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
            if [[ ${wanted[keys]:-} != "${observed[keys]}" ]]; then choices=$(recorded_keys | paste -sd ,); fi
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

# Omarchy rewrites shell.json when the owner changes the dock or adds a
# plugin. Only the exact entry Deck inserted is ours. Require a lossless
# jq round trip and a single reference before offering to remove it. If
# Omarchy already took it out, there is nothing left to change.
stage_without_jotdown() {
    local shell="$HOME/${targets[plugin]}" copy="$work/shell.json"
    [[ -f $state/plugin/done && $1 =~ ^[a-f0-9]{64}$ && -f $shell ]] || return 1
    cp -p -- "$shell" "$copy" && [[ $(fingerprint "$copy") == "$1" ]] || return 1
    if ! grep -Fq arpitjalan.jotdown "$copy"; then
        cp -p -- "$copy" "$work/without-plugin"
        return
    fi
    jq . "$copy" | cmp -s - "$copy" &&
        jq -es '
            select(length == 1) | .[0] |
            select((.plugins | type) == "array") |
            select([.. | strings | select(. == "arpitjalan.jotdown")] | length == 1) |
            select(any(.plugins[]; . == {"id":"arpitjalan.jotdown"})) |
            .plugins -= [{"id":"arpitjalan.jotdown"}]' "$copy" >"$work/without-plugin" &&
        chmod --reference="$copy" "$work/without-plugin"
}

plan_notes() {
    local shell="$HOME/${targets[plugin]}" stock=/usr/share/omarchy/config/omarchy/shell.json info current
    info=$(omarchy plugin list --json | jq -er '
        if type != "array" then error("Expected plugin inventory") end |
        map(select(.id=="arpitjalan.jotdown")) |
        if length == 0 then "absent"
        elif length != 1 or (.[0].enabled | type) != "boolean" then error("Invalid JotDown state")
        elif .[0].enabled then "enabled" else "disabled" end') ||
        stop 2 "Cannot inspect the JotDown plugin."
    if [[ ${1:-} == linked || ( $info != absent && ! -d $state/jotdown ) ]]; then
        if [[ $info == enabled ]]; then
            row jotdown present "JotDown" "Use the already enabled plugin. Leave it installed."
        elif [[ $info == absent ]]; then
            row jotdown waiting "JotDown" "Set up JotDown alongside your personal bindings or exclude jotdown."
        else
            row jotdown conflict "JotDown" "Leave your disabled plugin alone."
        fi
        return
    fi
    if [[ -f $state/jotdown/done && ! -e $HOME/${targets[jotdown]} && $info == absent ]]; then
        row jotdown preserved "JotDown" "You removed the plugin in Omarchy. Undo this setup to clear its shortcut and records."
        return
    fi
    plan_archive jotdown
    current=$(snapshot "$shell")
    if [[ -d $state/plugin ]] && { [[ $current == "$(<"$state/plugin/after")" ]] ||
        { grep -Fq arpitjalan.jotdown "$shell" && stage_without_jotdown "$current"; }; }; then
        if [[ ! -f $state/plugin/done ]]; then
            finish plugin "$current"
        elif [[ $info == enabled ]]; then
            row plugin present "$shell" "JotDown is enabled." "$current"
        else
            row plugin conflict "$shell" "Check the JotDown service and plugin settings in Omarchy."
        fi
        return
    fi
    if [[ $current == absent ]]; then
        missing_config plugin
        return
    fi
    if [[ -f $state/plugin/done && -f $shell && ( -L $shell || $current =~ ^[a-f0-9]{64}$ ) ]]; then
        row plugin preserved "$shell" "You changed JotDown in Omarchy. Keep your version." "$current"
        return
    fi
    if [[ $current == unsafe || ! -f $shell ]] ||
        ! { cmp -s "$shell" "$stock" || jq . "$shell" | cmp -s - "$shell"; } ||
        ! jq -es 'length == 1 and (.[0].plugins | type) == "array" and ([.. | strings | select(.=="arpitjalan.jotdown")] | length == 0)' "$shell" >/dev/null; then
        row plugin conflict "$shell" "Keep your plugin settings and formatting. Check JotDown in Omarchy."
        return
    fi
    jq '.plugins += [{"id":"arpitjalan.jotdown"}]' "$shell" >"$work/plugin"
    offer plugin "$work/plugin" "Enable the JotDown service and overlay. Leave notes and personal preferences alone." "$shell"
}

reload_notes() {
    local i active=false
    omarchy-shell shell rescanPlugins >/dev/null
    if [[ $1 == plugin ]]; then
        omarchy-shell shell reloadConfig >/dev/null
        if [[ $operation == install ]]; then active=true; fi
        for i in {1..40}; do
            if omarchy plugin list --json | jq -e --argjson active "$active" \
                'any(.[]; .id=="arpitjalan.jotdown" and .enabled) == $active' >/dev/null; then return; fi
            sleep .1
        done
        stop 3 "JotDown activation did not match the plan. Check the Omarchy shell."
    fi
}
