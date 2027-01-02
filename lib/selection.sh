# Deck owns only these additions. Omarchy owns the running session and packages.
source lib/packages.sh
source lib/appearance.sh
source lib/shortcuts.sh

# The target of a new link can change while pacman waits for approval or
# downloads packages. Keep the reviewed bytes separate from the link itself.
kit_input() {
    local digest
    digest=$(sha256sum <"$2")
    kit_inputs[$1]=$digest
    printf '%s\n' "$digest" >>"$work/inputs"
}

verify_inputs() {
    local file path
    if [[ -n $flight_kit && ! -v kit_inputs[options.list] && ( -e $flight_kit/options.list || -L $flight_kit/options.list ) ]]; then
        stop 4 "Flight Kit options changed during setup. Preview again." stale
    fi
    for file in "${!kit_inputs[@]}"; do
        path=${package_list:-$flight_kit/$file}
        [[ -f $path && -r $path && $(realpath -e -- "$path") == "$path" &&
           $(sha256sum <"$path") == "${kit_inputs[$file]}" ]] ||
            stop 4 "Setup input changed. Preview $file again." stale
    done
}

# Fingerprint the original bytes before trimming the private copy for parsing.
stage_list() {
    local copy="$work/$1"
    [[ -f $2 && -r $2 && ! -L $2 ]] || stop 2 "Expected a readable file at $2."
    cat -- "$2" >"$copy"
    if IFS= read -r -d '' _ <"$copy"; then stop 2 "Expected plain text in $2."; fi
    kit_input "$1" "$copy"
    LC_ALL=C sed -i 's/\r$//; s/^[[:blank:]]*//; s/[[:blank:]]*$//' "$copy"
}

# The copy may opt out of defaults. It cannot request approval, credentials,
# another directory or an additional plugin. Never source a checkout.
read_flight_kit() {
    local options="$flight_kit/options.list" flag line=0
    if [[ -e $options || -L $options ]]; then
        stage_list options.list "$options"
        while IFS= read -r flag || [[ -n $flag ]]; do
            ((++line))
            case $flag in
                ''|'#'*) ;;
                --keep-terminal) terminal=0 ;;
                --keep-editor) editor=0 ;;
                --skip-volume) volume=0 ;;
                *) stop 2 "$options:$line: Use one option per line. Choose --keep-terminal, --keep-editor or --skip-volume." ;;
            esac
        done <"$work/options.list"
    fi
    read_package_list "$flight_kit/packages.list"
    if (( volume )); then choices+=,volume; fi
}

# The earlier --only interface installed copies. A Flight Kit keeps the editable
# source in one place, and undo can unlink it without touching its contents.
preference() {
    local key=$1 detail=$3 source="${flight_kit:-flight-kit}/$2"
    if [[ ! -r $source || ! -f $source || -L $source || -L ${source%/*} ]]; then
        row "$key" conflict "$source" "Expected a readable native settings file."
        return
    fi
    if [[ -z $flight_kit ]]; then
        offer "$key" "$source" "$detail"
    else
        kit_input "$2" "$source"
        ln -sfnT -- "$source" "$work/$key.link"
        if ! cmp -s -- "$source" "flight-kit/$2"; then
            detail="Review your customized file before linking it."
        fi
        offer "$key" "$work/$key.link" "Link $source. $detail"
    fi
}

# Recognize just Omarchy's original file plus one final personal include.
# Stow may own config.user. Never adopt or rewrite the file or its link.
personal_ghostty_include() {
    local base=$1 path=$2 bytes
    bytes=$(stat -c %s "$base") || return 1
    cmp -s -n "$bytes" "$base" "$path" &&
        tail -c "+$((bytes + 1))" "$path" | LC_ALL=C awk '
            /\0/ {bad=1}
            /^[[:blank:]]*(#|$)/ {next}
            $0 == "config-file = ?\"config.user\"" {count++; next}
            {bad=1}
            END {exit (bad || count != 1)}'
}

# Omarchy's font and text size settings write into its own file. Stage the packaged
# file with the owner's choices, so they are not taken for a custom config.
stock_ghostty() {
    FONT=$(grep -m1 '^font-family = ".*"$' "$1") SIZE=$(grep -m1 -Ex 'font-size = [0-9.]+' "$1") awk '
        ENVIRON["FONT"] != "" && /^font-family = ".*"$/ {print ENVIRON["FONT"]; next}
        ENVIRON["SIZE"] != "" && /^font-size = [0-9.]+$/ {print ENVIRON["SIZE"]; next} {print}' \
        /usr/share/omarchy/config/ghostty/config
}

plan_ghostty() {
    local base="$work/ghostty.stock" path="$HOME/${targets[ghostty_config]}"
    local original=$path personal=false personal_size=false
    if linked "$path"; then
        keep_setting ghostty_config "$path" "Your link controls Ghostty. Keep your own includes and font settings."
        return
    fi
    if [[ -e $path.user || -L $path.user ]] && ! personal_input "$path.user"; then
        row ghostty conflict "$path.user" "Check your unreadable personal file or broken link."
        return
    fi
    if [[ -d $state/ghostty_config ]]; then original="$state/ghostty_config/backup"; fi
    : >"$work/original"
    if [[ -f $original && $(snapshot "$original") != unsafe ]]; then cp -- "$original" "$work/original"; fi
    stock_ghostty "$work/original" >"$base" || stop 2 "Cannot read the packaged Omarchy Ghostty config."
    if [[ -s $work/original ]]; then
        if personal_ghostty_include "$base" "$work/original"; then
            base="$work/original"
            personal=true
        fi
    fi
    if [[ -f $path.user ]] &&
        grep -Eq '^[[:blank:]]*font-size[[:blank:]]*=[[:blank:]]*[0-9]+([.][0-9]+)?[[:blank:]]*$' "$path.user"; then
        personal_size=true
    fi
    if [[ $personal == true && $personal_size == true && ! -d $state/ghostty && ! -d $state/ghostty_config ]]; then
        row ghostty preserved "$path.user" "Edit the font size here. Your personal include already sets it." "$(snapshot "$path")"
        row ghostty_config present "$path" "Omarchy loads your personal preferences once. Keep the existing include."
    else
        echo 'config-file = "deck.conf"' >"$work/ghostty_config.added"
        if [[ $personal == true ]]; then
            sed '/^config-file = ?"config\.user"$/i config-file = "deck.conf"' "$base" >"$work/ghostty"
        else
            printf '\nconfig-file = "deck.conf"\nconfig-file = ?"config.user"\n' >"$work/ghostty_config.added"
            cat "$base" "$work/ghostty_config.added" >"$work/ghostty"
        fi
        if personal_file ghostty "$base" "$work/ghostty"; then
            keep_setting ghostty_config "$path" "Your own file controls Ghostty, so setup leaves it alone. To use the recommended settings instead, move this file aside and preview again."
            return
        fi
        preference ghostty ghostty/deck.conf "Use 12 pt in Ghostty."
        offer ghostty_config "$work/ghostty" "Keep Omarchy colors. Load deck.conf then your optional config.user." "$base"
        if [[ $personal_size == true && $blocked == 0 ]]; then
            row ghostty_user preserved "$path.user" "Edit the font size here. Ghostty reads this file after deck.conf."
        fi
    fi
    if (( ! blocked )) && [[ ! -v observed[ghostty_config] ]] && command -v ghostty >/dev/null; then
        if ! ghostty +validate-config >/dev/null; then
            row ghostty_check failed "Ghostty" "Review the effective Ghostty configuration."
        fi
    fi
}

# Did you write this config before Deck added anything beside it? Dotfiles can be
# ordinary copies as well as links. After the app, pass the versions that come
# from Omarchy or Deck.
personal_file() {
    local app=$1 path="$HOME/${targets[$1_config]}" known
    [[ -f $path && ! -d $state/$app && ! -d $state/${app}_config ]] || return 1
    for known in "${@:2}"; do
        if cmp -s -- "$path" "$known"; then return 1; fi
    done
}

plan_mpv() {
    local path="$HOME/${targets[mpv_config]}"
    if linked "$path"; then
        keep_setting mpv_config "$path" "Your link controls playback. Leave it and any included files in place."
        return
    fi
    echo 'include=~~/deck.conf' >"$work/mpv"
    if personal_file mpv "$work/mpv"; then
        keep_setting mpv_config "$path" "Your own file controls playback, so setup leaves mpv alone. To use the recommended settings instead, move this file aside and preview again."
        return
    fi
    preference mpv mpv/deck.conf "Hold the last frame and cap floating video size."
    cp -- "$work/mpv" "$work/mpv_config.added"
    offer mpv_config "$work/mpv" "Load Deck preferences. Keep file associations."
}

# Zed adds settings of its own, and so may you. If the theme and font are still
# the ones Deck wrote, stage the file without them. Comments, other formatting
# or another mention of Omazed need your review instead.
stage_without_omazed() {
    local settings="$HOME/${targets[zed]}" copy="$work/zed.json" ours="$work/zed-ours.json"
    [[ -f $state/zed/done && $1 =~ ^[a-f0-9]{64}$ && -f $settings ]] || return 1
    cp -p -- "$settings" "$copy" && [[ $(fingerprint "$copy") == "$1" ]] &&
        jq . "$copy" 2>/dev/null | cmp -s - "$copy" &&
        jq -es 'select(length == 1) | .[0] | {theme, buffer_font_family}' "$copy" >"$ours" &&
        chmod --reference="$copy" "$ours" && [[ $(fingerprint "$ours") == "$(<"$state/zed/after")" ]] &&
        jq -e 'del(.theme, .buffer_font_family) |
            select([.. | strings, (objects | keys[]) | select(test("omazed"; "i"))] == [])' "$copy" >"$work/without-zed" &&
        chmod --reference="$copy" "$work/without-zed"
}

# Someone who already uses Omazed has a palette without a record. Omazed can
# write it again, and an existing hook does so on the next theme change.
plan_palette() {
    local path="$HOME/${targets[palette]}" current
    current=$(snapshot "$path")
    if [[ -d $state/palette || ! $current =~ ^[a-f0-9]{64}$ ]]; then
        offer palette "" "Generate the editor palette with the packaged Omazed generator."
    elif generates_palette "$current"; then
        row palette present "$path" "Omazed already generated this palette. Leave ownership with you." "$current"
    elif hooks_rewrite_palette; then
        row palette preserved "$path" "Keep this palette. Your theme hook updates it on the next theme change." "$current"
    else
        row palette conflict "$path" "Edited, or made for another theme. Move this file aside and preview again." "$current"
    fi
}

# Zed loads global_settings.json first. Keep its portable preferences
# separate so local theme settings cannot mask an edit made in Flight Kit.
plan_zed() {
    local global="$HOME/${targets[zed_defaults]}" settings="$HOME/${targets[zed]}" font
    local layout='{}'
    # An existing Zed setup may use only settings.json. Do not add globals
    # under it or install a theme hook that would change the owner's palette.
    # A folder you linked later is yours as well, with everything in it.
    if obstacle "$settings" >/dev/null && [[ -e $settings ]]; then
        if [[ -L $global || -e $global ]]; then
            keep_setting zed_defaults "$global" "Leave your global editor preferences in control."
        fi
        keep_setting zed "$settings" "Your link controls Zed. Skip the kit's editor preferences and theme integration."
        return
    fi
    if [[ ! -d $state/zed && ! -d $state/zed_defaults && ( -L $settings || -e $settings ) ]]; then
        if [[ -L $global || -e $global ]]; then
            keep_setting zed_defaults "$global" "Leave your global editor preferences in control."
        fi
        keep_setting zed "$settings" "Keep your local settings. Skip the kit's editor preferences and theme integration. To use the kit's instead, move this file aside and preview again."
        return
    fi
    if [[ -L $global || -e $global ]] &&
        [[ ! -d $state/zed_defaults || $(snapshot "$global") != "$(<"$state/zed_defaults/after")" ]]; then
        if ! personal_input "$global"; then
            row zed_defaults conflict "$global" "$(why_blocked zed_defaults "$global")"
            return
        fi
        row zed_defaults preserved "$global" "Leave your global editor preferences in control."
        if ! jq -se 'length == 1 and (.[0] | type == "object" and (has("theme") or has("buffer_font_family") | not))' \
                "$global" >/dev/null 2>&1; then
            row zed conflict "$settings" "Cannot safely add a theme and font over personal settings. Leave Zed out of the selection."
            return
        fi
    elif [[ -d $state/zed && ! -d $state/zed_defaults && -f $settings ]] &&
        safe_path "$settings" && jq -e 'has("diff_view_style")' "$settings" >/dev/null 2>&1; then
        # The earlier combined setup kept all six values together. Never silently migrate it.
        layout=$(<flight-kit/zed/settings.json)
    else
        preference zed_defaults zed/settings.json "Use unified diffs and a quiet project view. Local Zed settings take precedence."
    fi
    if [[ -f $state/zed/done && ( -L $settings || -e $settings ) && $(snapshot "$settings") != "$(<"$state/zed/after")" ]]; then
        keep_setting zed "$settings" "Your local Zed edits take precedence over the global settings."
    else
        font=$(omarchy font current) || stop 2 "Cannot inspect the current Omarchy font."
        [[ -n $font ]] || stop 2 "Could not inspect the current font."
        jq -n --argjson layout "$layout" --arg font "$font" \
            '$layout + {theme:"Omazed",buffer_font_family:$font}' >"$work/zed"
        offer zed "$work/zed" "Use Omazed and $font in Zed."
    fi
    plan_palette
    if [[ -v observed[palette] ]] && ! selected dawn; then
        sha256sum "$current_dir/theme/colors.toml" >>"$work/inputs" ||
            stop 2 "Select an Omarchy theme before setting up Zed."
        fingerprint "$current_dir/theme/light.mode" >>"$work/inputs"
        palette_window >>"$work/inputs"
    fi
    : >"$work/marker"
    offer marker "$work/marker" "Keep Omazed from resetting later settings."
    printf '#!/bin/bash\nomazed set "$1"\n' >"$work/hook"
    chmod 700 "$work/hook"
    offer hook "$work/hook" "Regenerate the Zed palette when Omarchy changes themes."
}

opens_ghostty() {
    local active
    # xdg-terminal-exec can rewrite or remove its cache even during a query.
    active=$(XDG_CACHE_HOME="$work/terminal-cache" XTE_CACHE_ENABLED=false omarchy default terminal) &&
        [[ $active == ghostty ]]
}

opens_zed() { [[ $(omarchy default editor) == zeditor ]]; }

plan_terminal() {
    local path="$HOME/${targets[terminal]}" override="$HOME/.config/hyprland-xdg-terminals.list"
    local stock=/usr/share/omarchy/default/xdg-terminal-exec/hyprland-xdg-terminals.list current=''
    if [[ -e $override || -L $override ]]; then
        row terminal conflict "Terminal" "Preserve the Hyprland-specific preference. Use --keep-terminal."
        return
    fi
    echo com.mitchellh.ghostty.desktop >"$work/terminal"
    if [[ -f $path ]]; then current=$(snapshot "$path"); fi
    # Omarchy's own setter includes comments. Trust its resolver for personal
    # lists, and leave all recovery records to the usual ownership checks.
    if [[ ! -e $state/terminal && $current =~ ^[a-f0-9]{64}$ ]] &&
        ! cmp -s "$path" "$stock" && ! cmp -s "$path" "$work/terminal" && opens_ghostty; then
        row terminal preserved "$path" "Your terminal preference already opens Ghostty." "$current"
        return
    fi
    offer terminal "$work/terminal" "Super+Enter opens Ghostty. Use --keep-terminal to keep the current default." "$stock"
    if [[ -f $state/terminal/done && $current =~ ^[a-f0-9]{64}$ ]] &&
        matches_record terminal "$current" && ! opens_ghostty; then
        row terminal_check failed "Terminal" "Inspect the active xdg-terminal-exec preferences."
    fi
}

plan_selection() {
    local key
    local -A switches=() folders=()
    plan_packages
    if [[ -n $package_list ]]; then return; fi
    if selected dawn; then plan_dawn; fi
    for key in "${plugins[@]}"; do
        if selected "$key"; then plan_plugin "$key"; fi
    done
    if selected systems-desktop; then plan_desktop; fi
    if selected sunrise; then plan_sunrise; fi
    if selected afterglow; then plan_afterglow; fi
    if selected ghostty; then
        plan_ghostty
        if (( terminal )); then plan_terminal; fi
    fi
    if selected mpv; then plan_mpv; fi
    if selected zed; then
        plan_zed
        if (( editor )); then
            echo zeditor >"$work/editor"
            echo plain >"$work/plain"
            offer editor "$work/editor" "Super+Shift+N opens Zed. Keep MIME handlers. Use --keep-editor to opt out." "$work/plain"
            if [[ -f $state/editor/done ]] && matches_record editor "$(snapshot "$HOME/${targets[editor]}")" && ! opens_zed; then
                row editor_check failed "Editor" "Check the active editor with omarchy default editor."
            fi
        fi
    fi
    if selected volume; then plan_keys; fi
}

apply_changes() {
    local key label last=''
    if [[ $operation == install && -z $package_list ]]; then
        if [[ -n $flight_kit ]]; then
            printf '%s\0' "$flight_kit" >"$state/.flight-kit"
            mv -T "$state/.flight-kit" "$state/flight-kit"
        fi
        printf '%s %s %s %s\n' "${defaults:-$choices}" "$cli_terminal" "$cli_editor" "$cli_volume" >"$state/.selection"
        mv -T "$state/.selection" "$state/selection"
    fi
    for key in "${changes[@]}"; do
        case $key in
            selection) continue ;; # Saved above or cleared after undo.
            packages) label="Applications and dependencies" ;;
            dawn|theme) label="Wallpaper and theme" ;;
            ghostty|ghostty_config|terminal) label="Ghostty" ;;
            mpv|mpv_config) label="Video playback" ;;
            zed_defaults|zed|palette|marker|hook|editor) label="Zed and editor colors" ;;
            systems-desktop|sunrise|afterglow) label="Available to turn on later" ;;
            keys) label="Keyboard shortcuts" ;;
            *) label="Optional plugins, turned off" ;;
        esac
        if [[ $label != "$last" ]]; then
            printf '\n  %s\n' "$label"
            last=$label
        fi
        case $key in
            packages) apply_packages ;;
            theme) change_theme ;;
            keys) apply_keys ;;
            *)
                if [[ $operation == uninstall ]]; then
                    restore "$key"
                else
                    if [[ -n $flight_kit && -L ${source_file[$key]:-} ]]; then verify_inputs; fi
                    publish "$key"
                fi
                if is_plugin "$key"; then rescan_plugins "$key"; fi
                if [[ $operation == uninstall ]]; then rm -rf -- "$state/$key"; fi ;;
        esac
    done
    if [[ $operation == uninstall ]]; then
        rm -f -- "$state/selection"
        if ! has_records; then rm -f -- "$state/flight-kit"; fi
    fi
}
