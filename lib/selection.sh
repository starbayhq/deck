# Deck owns only these additions. Omarchy owns the running session and packages.
source lib/appearance.sh
source lib/plugins.sh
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

# Parse exactly the bytes that went into the reviewed plan.
stage_list() {
    local copy="$work/$1"
    [[ -f $2 && -r $2 && ! -L $2 ]] || stop 2 "Expected a readable file at $2."
    cp -- "$2" "$copy"
    if IFS= read -r -d '' _ <"$copy"; then stop 2 "Expected plain text in $2."; fi
    kit_input "$1" "$copy"
}

# The copy may opt out of defaults. It cannot request approval, credentials,
# another directory or an additional plugin. Never source a checkout.
read_flight_kit() {
    local options="$flight_kit/options.list" flag
    if [[ -e $options || -L $options ]]; then
        stage_list options.list "$options"
        while IFS= read -r flag || [[ -n $flag ]]; do
            case $flag in
                ''|'#'*) ;;
                --keep-terminal) terminal=0 ;;
                --keep-editor) editor=0 ;;
                --skip-volume) volume=0 ;;
                *) stop 2 "Use only --keep-terminal, --keep-editor or --skip-volume in $options." ;;
            esac
        done <"$work/options.list"
    fi
    read_package_list "$flight_kit/packages.list"
    if selected zed && [[ " ${requested[*]} " != *" omazed "* ]]; then
        stop 2 "Include omazed alongside zed in packages.list for theme integration."
    fi
    if (( volume )); then choices+=,volume; fi
}

read_package_list() {
    local list=$1 package LC_ALL=C # In other languages a-z can include é.
    stage_list packages.list "$list"
    requested=()
    choices=packages
    while IFS= read -r package || [[ -n $package ]]; do
        [[ -z $package || $package == '#'* ]] && continue
        [[ $package =~ ^[a-z0-9][a-z0-9+._-]*$ && " ${requested[*]} " != *" $package "* ]] ||
            stop 2 "Invalid or duplicate package in $list. Use one repository package name per line."
        requested+=("$package")
        [[ -n $flight_kit ]] || continue
        case $package in
            ghostty|mpv|zed) choices+=",$package" ;;
        esac
    done <"$work/packages.list"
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

# pacman -Sp lists the transaction but skips conflict checks. Either package
# can declare the conflict. Match it against package names and virtual provides,
# ignoring the old copy of any dependency that pacman will upgrade.
package_conflict() {
    local pairs name other rule version cmp constraint='([<=>]+)(.+)$'
    pairs=$(expac -Q -l ' ' '%n %v|%H|%P' | awk -F'|' '
        NF != 3 || split($1, pkg, " ") != 2 {exit 1}
        FILENAME != "-" {incoming[pkg[1]]=1}
        FILENAME == "-" {inspected=1; if (pkg[1] in incoming) next}
        {
            if ($2 != "") conflicts[pkg[1]]=$2
            split(pkg[1] "=" pkg[2] " " $3, offers, " ")
            for (i in offers) {
                split(offers[i], item, "=")
                owners[item[1]]=owners[item[1]] " " pkg[1] "=" item[2]
            }
        }
        END {
            if (!inspected) exit 1
            for (name in conflicts) {
                split(conflicts[name], rules, " ")
                for (i in rules) {
                    key=rules[i]; sub(/[<=>].*/, "", key)
                    split(owners[key], matches, " ")
                    for (j in matches) {
                        split(matches[j], other, "=")
                        if (name != other[1] && (name in incoming || other[1] in incoming))
                            print name, other[1], rules[i], other[2]
                    }
                }
            }
        }' "$work/packages" -) || stop 2 "Cannot inspect package conflicts. Check expac and the local package database."
    while read -r name other rule version; do
        [[ -n $name ]] || continue
        if [[ $rule =~ $constraint ]]; then
            [[ -n $version ]] || continue
            cmp=$(vercmp "$version" "${BASH_REMATCH[2]}") || stop 2 "Cannot compare package versions."
            case ${BASH_REMATCH[1]}:$cmp in
                '<'*:-1|'>'*:1|*'=':0) ;;
                *) continue ;;
            esac
        fi
        row packages conflict "Install ${missing[*]}" "$name conflicts with $other. Choose which package to keep and preview again."
        return 0
    done <<<"$pairs"
    return 1
}

# Pacman expands a group and may resolve a virtual name to another package.
# Neither leaves an installed package with the requested name to verify.
exact_packages() {
    local name found
    found=$(cut -d' ' -f1 "$work/packages" | paste -sd ' ')
    for name in "${missing[@]}"; do
        [[ " $found " == *" $name "* ]] && continue
        row packages conflict "Install ${missing[*]}" "$name is a package group or virtual name. List the exact packages you want instead."
        return 1
    done
}

plan_packages() {
    local installed package
    missing=()
    if [[ -z $flight_kit$package_list ]]; then
        requested=()
        if selected ghostty; then requested+=(ghostty); fi
        if selected zed; then requested+=(zed omazed); fi
        if selected mpv; then requested+=(mpv); fi
    fi
    (( ${#requested[@]} )) || return 0
    installed=$(pacman -Qq | paste -sd ' ') || stop 2 "Cannot inspect installed packages."
    for package in "${requested[@]}"; do
        [[ " $installed " == *" $package "* ]] || missing+=("$package")
    done
    if (( ! ${#missing[@]} )); then
        row packages present "Packages" "Already installed: ${requested[*]}. No network or sudo."
    elif [[ " ${missing[*]} " == *" zed "* ]] && ! pacman -T vulkan-driver >/dev/null; then
        # With no provider, unattended pacman can select a driver for the
        # wrong hardware. Leave that decision to Omarchy and the owner.
        local hint="leave Zed out of the selection."
        if [[ -n $flight_kit ]]; then hint="remove zed and omazed from your copy of packages.list."; fi
        row packages waiting "Zed" "Zed needs a Vulkan driver. In a virtual machine, run omarchy pkg add vulkan-swrast. On hardware, install the driver for your GPU. To skip Zed, $hint" "" "" vulkan-driver
    elif pacman -Sp --needed --print-format '%n %v|%H|%P' -- "${missing[@]}" >"$work/packages" && [[ -s $work/packages ]]; then
        package_conflict && return
        exact_packages || return 0
        row packages pending "Install ${missing[*]}" \
            "Omarchy packages and dependencies. Uses sudo, package mirrors and system hooks. No app launches. Packages stay installed after undo." \
            "$(<"$work/packages")" "$(cut -d'|' -f1 "$work/packages")"
    else
        row packages failed "Packages" "Check local package metadata for ${missing[*]}."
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
    if [[ -L $path ]]; then
        keep_setting ghostty_config "$path" "Your link controls Ghostty. Keep your own includes and font settings."
        return
    fi
    if ! safe_path "$path"; then
        row ghostty_config conflict "$path" "Keep your existing config link."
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
        preference ghostty ghostty/deck.conf "Use 12 pt in Ghostty."
        echo 'config-file = "deck.conf"' >"$work/ghostty_config.added"
        if [[ $personal == true ]]; then
            sed '/^config-file = ?"config\.user"$/i config-file = "deck.conf"' "$base" >"$work/ghostty"
        else
            printf '\nconfig-file = "deck.conf"\nconfig-file = ?"config.user"\n' >"$work/ghostty_config.added"
            cat "$base" "$work/ghostty_config.added" >"$work/ghostty"
        fi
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

plan_mpv() {
    local path="$HOME/${targets[mpv_config]}"
    if [[ -L $path ]]; then
        keep_setting mpv_config "$path" "Your link controls playback. Leave it and any included files in place."
        return
    fi
    preference mpv mpv/deck.conf "Hold the last frame and cap floating video size."
    echo 'include=~~/deck.conf' >"$work/mpv"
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
            row zed_defaults conflict "$global" "Check the global settings file and its link."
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
            hatchway|dockside|comet|systems) label="Optional plugins, turned off" ;;
            systems-desktop|sunrise|afterglow) label="Available to turn on later" ;;
            keys) label="Keyboard shortcuts" ;;
        esac
        if [[ $label != "$last" ]]; then
            printf '\n  %s\n' "$label"
            last=$label
        fi
        case $key in
            packages)
                unset OMARCHY_PKG_DEFER OMARCHY_PKG_QUEUE_FILE
                # Keep the reviewed dependency list even if the transaction
                # is interrupted. Undo reports only names still installed. Leave
                # out upgrades of packages that were here before.
                if [[ -n $state ]]; then
                    LC_ALL=C comm -13 <(pacman -Qq | LC_ALL=C sort) <(cut -d' ' -f1 "$work/packages" | LC_ALL=C sort) >>"$state/packages"
                fi
                if (( yes )); then
                    sudo -n pacman -S --noconfirm --needed -- "${missing[@]}" ||
                        stop 3 "Package installation needs attention. Run omarchy pkg add ${missing[*]}, then preview again." waiting
                else
                    omarchy pkg add "${missing[@]}" ||
                        stop 3 "The packages did not install. Fix the problem above, then preview again."
                fi
                pacman -Q "${missing[@]}" >/dev/null || stop 3 "Some packages are still missing. Preview again."
                # Its package message asks for a setup command. Deck has a reviewed equivalent.
                if [[ -v observed[hook] && " ${missing[*]} " == *" omazed "* ]]; then
                    echo '    Deck sets up Omazed for you. Skip the "omazed setup" step above.'
                fi
                verify_inputs ;;
            theme) change_theme ;;
            keys) apply_keys ;;
            *)
                if [[ $operation == uninstall ]]; then
                    restore "$key"
                else
                    if [[ -n $flight_kit && -L ${source_file[$key]:-} ]]; then verify_inputs; fi
                    publish "$key"
                fi
                case $key in
                    hatchway|dockside|comet|systems) rescan_plugins "$key" ;;
                esac
                if [[ $operation == uninstall ]]; then rm -rf -- "$state/$key"; fi ;;
        esac
    done
    if [[ $operation == uninstall ]]; then
        rm -f -- "$state/selection"
        if ! has_records; then rm -f -- "$state/flight-kit"; fi
    fi
}
