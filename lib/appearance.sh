# Use a pinned public snapshot only on first installation. Keep personal
# checkouts and wallpapers out of the ownership record.
source lib/archives.sh
source lib/systems.sh
current_dir="$HOME/.local/state/omarchy/current"

plan_dawn() {
    local path="$HOME/${targets[dawn]}"
    if [[ ( -L $path || -d $path ) && ! -d $state/dawn && ! -d $state/theme ]]; then
        # A linked checkout or omarchy theme install can already supply Dawn.
        # Never select that theme or run its hooks on the owner's behalf.
        if safe_path "${path%/*}" && [[ -d $path/backgrounds && -s $path/colors.toml && -f $path/colors.toml && -r $path/colors.toml ]]; then
            realpath -ez -- "$path" >>"$work/inputs"
            sha256sum <"$path/colors.toml" >>"$work/inputs"
            row dawn preserved "$path" "Keep your own copy of Dawn and its wallpapers."
            plan_theme
        else
            row dawn conflict "$path" "Your own copy of Dawn needs colors.toml and wallpapers in backgrounds. For older copies without wallpapers, run setup-wallpapers and select Dawn again."
        fi
        return
    fi
    plan_archive dawn "Install Starship Dawn with three illustrations and copy three local Omarchy wallpapers."
    plan_theme
}

plan_afterglow() {
    local path="$HOME/${targets[afterglow]}"
    if [[ ! -d $state/afterglow && -s $path/colors.toml && -d $path/backgrounds ]] && safe_path "${path%/*}"; then
        row afterglow preserved "$path" "Keep your own copy of Starship Afterglow."
    else
        plan_archive afterglow "Add Starship Afterglow to the theme picker without selecting it."
    fi
}

plan_sunrise() {
    local path
    if [[ ! -d $state/sunrise ]]; then
        for path in "$HOME/.bashrc" "$HOME/.config/fastfetch/config.jsonc"; do
            if [[ -f $path ]] && grep -Eq '^(#|//) Deck sunrise|DECK_SUNRISE_SHOWN' "$path"; then
                row sunrise preserved "$path" "Keep your existing Sunrise setup. Bash and Fastfetch stay as you chose."
                return
            fi
        done
    fi
    source config/bash/sunrise.bash
    greeting_block "$(sunrise)" >"$work/sunrise"
    offer sunrise "$work/sunrise" "Install Sunrise without changing Bash or Fastfetch. Preview the logo with ./tools/sunrise.sh or the greeting with ./tools/sunrise.sh --bash."
}

plan_archive() {
    local key=$1 detail=$2 source archive=${1%-desktop}
    source="Download the pinned $archive archive over HTTPS from codeload.github.com."
    if [[ -n $archives ]]; then source="Use $archives/$archive.tar.gz offline."; fi
    offer "$key" "" "$source Verify SHA-256. $detail"
    [[ ${observed[$key]:-} == absent ]] || return 0
    if [[ $key == dawn ]]; then
        local stock=/usr/share/omarchy/themes
        sha256sum "$stock/starship/backgrounds/2-flight14-dawn.webp" \
            "$stock/everforest/backgrounds/1-tree-tops.webp" "$stock/kanagawa/backgrounds/1-kanagawa.jpg" \
            >>"$work/inputs" || stop 2 "Check the omarchy-themes-backgrounds package."
    fi
    if [[ -n $archives ]]; then
        [[ -f $archives/$archive.tar.gz ]] || stop 2 "Missing $archives/$archive.tar.gz"
        verify_archive "$archive" "$archives/$archive.tar.gz" || stop 2 "The $key archive does not match the reviewed revision."
        echo "${archive_digest[$archive]}" >>"$work/inputs"
    fi
}

# Match the packaged Omazed hook when generating or verifying a palette.
palette_window() {
    if [[ $(omarchy hyprland window transparency 2>/dev/null) == glassy ]]; then
        echo blurred
    else
        echo opaque
    fi
}

build_asset() {
    local key=$1 stage=$2 window=${3:-} theme="$current_dir/theme" mode=dark
    # Save the public commit alongside the fingerprint, as clone_plugin does.
    local archive=${archive_source[${key%-desktop}]:-}
    if [[ -n $archive ]]; then echo "${archive##*/}" >"$work/$key.public"; fi
    case $key in
        dawn) prepare_archive "$key" "$stage" "${archives:+$archives/$key.tar.gz}" ;;
        afterglow)
            mkdir "$work/afterglow" "$stage/new"
            prepare_archive afterglow "$work/afterglow" "${archives:+$archives/afterglow.tar.gz}"
            "$work/afterglow/new/install" --archive | tar -xzf - --strip-components=1 -C "$stage/new" ;;
        systems|systems-desktop) prepare_systems "$key" "$stage" ;;
        palette)
            if [[ -f $theme/light.mode ]] || grep -Eq '^mode[[:space:]]*=[[:space:]]*"light"' "$theme/colors.toml"; then
                mode=light
            fi
            if ! /usr/bin/omazed-generator.sh "$theme/colors.toml" "$stage" /usr/bin/omazed-theme.tpl "$mode" "${window:-$(palette_window)}" >"$work/omazed.log"; then
                cat "$work/omazed.log" >&2
                return 1
            fi
            jq -e '.themes[0].name == "Omazed"' "$stage/omazed.json" >/dev/null &&
            mv -T "$stage/omazed.json" "$stage/new" ;;
        hatchway|dockside|comet) clone_plugin "$key" "$stage/new" ;;
    esac
}

# Fill the caller's `hooks` with what Omarchy runs after a theme switch. This
# follows omarchy-hook.
active_hooks() {
    local base="$HOME/.config/omarchy/hooks/theme-set" path
    hooks=()
    for path in "$base" "$base.d"/*; do
        if [[ -f $path && $path != *.sample ]]; then hooks+=("$path"); fi
    done
}

# An Omazed hook can have any name or owner, or be one line of a personal
# script. Assume the worst of a hook we cannot read.
hooks_rewrite_palette() {
    local hook rc
    local -a hooks
    active_hooks
    for hook in "${hooks[@]}"; do
        [[ $hook != "$HOME/${targets[hook]}" ]] || return 0
        rc=0
        grep -qi omazed -- "$hook" || rc=$?
        (( rc == 1 )) || return 0
    done
    return 1
}

# Omazed's hook rewrites the palette when Deck switches themes. A kit or an
# earlier --only setup may own that file, so check both journals. The local
# state only redirects matches_record. It never changes the caller's scope.
can_refresh_palette() {
    local state scope
    hooks_rewrite_palette || return 0
    for scope in deck flight-kit; do
        # Undo keeps Dawn when it keeps its own edited palette.
        if [[ $operation == uninstall && $scope == deck ]]; then continue; fi
        choose_state "$scope"
        [[ -d $state/palette ]] || continue
        observed[theme_palette]=$(snapshot "$HOME/${targets[palette]}")
        [[ ${observed[theme_palette]} != absent ]] || continue
        matches_record palette "${observed[theme_palette]}" || return 1
    done
}

# Approve the names Omarchy will run and the scripts behind them. Print nothing
# and fail if one cannot be read. Undo removes Deck's own hook before it switches.
theme_hooks() {
    local hook list
    local -a hooks
    active_hooks
    list=$(mktemp "$work/hooks.XXXXXXXX") || return
    for hook in "${hooks[@]}"; do
        if [[ $operation == uninstall && -d $state/hook && $hook == "$HOME/${targets[hook]}" ]]; then continue; fi
        printf '%s\0' "$hook" && realpath -ez -- "$hook" && sha256sum <"$hook" || return
    done >"$list"
    sha256sum <"$list" | cut -d' ' -f1
}

plan_theme() {
    local current record="$state/theme" next=starship-dawn
    if ! safe_path "$current_dir/theme.name" || [[ ! -f $current_dir/theme.name || -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
        row theme waiting "Appearance" "Run from the Omarchy user session."
        return
    fi
    current=$(<"$current_dir/theme.name")
    if [[ ! $current =~ ^[[:alnum:]][[:alnum:]_.-]*$ ]]; then stop 2 "Cannot identify the active theme."; fi
    if [[ $operation == uninstall ]]; then
        next=$(<"$record/previous")
        if [[ $current != starship-dawn ]]; then
            row theme pending "Appearance" "Keep your current theme $current. Release Deck's previous selection." "$current"
            observed[theme]=$current
            wanted[theme]=$current
            return
        fi
        if [[ ! $next =~ ^[[:alnum:]][[:alnum:]_.-]*$ || ! -d /usr/share/omarchy/themes/$next ||
              -e $HOME/.config/omarchy/themes/$next ]]; then
            row theme conflict "Appearance" "Original theme unavailable or overridden. Select a stock theme before undo."
            return
        fi
    elif [[ -d $record && $current != starship-dawn && ( -f $record/done || $current != "$(<"$record/previous")" ) ]]; then
        row theme preserved "Appearance" "Keep $current, the theme you picked later. Dawn stays in the picker." "$current"
        return
    elif [[ $current == starship-dawn ]]; then
        if cmp -s "$current_dir/theme/colors.toml" "$HOME/${targets[dawn]}/colors.toml" && [[ -f $current_dir/background ]]; then
            if [[ -d $record && ! -f $record/done ]]; then
                # The switch went through, but its record was never finished.
                observed[theme]=$current
                wanted[theme]=$current
                row theme pending "Appearance" "Starship Dawn is active. Finish its recovery record." "$current"
                return
            fi
            row theme present "Appearance" "Starship Dawn is active." "$current"
        else
            row theme failed "Appearance" "Check the active colors and wallpaper with Omarchy."
        fi
        return
    elif [[ -e $HOME/${targets[dawn]} && ! -d $state/dawn ]]; then
        if [[ $defaults == all ]]; then
            row theme preserved "Appearance" "Keep $current. Your own copy of Dawn stays in the picker." "$current"
        else
            row theme conflict "Appearance" "Select your own copy of Dawn in Omarchy before retrying."
        fi
        return
    elif [[ ! -d /usr/share/omarchy/themes/$current || -e $HOME/.config/omarchy/themes/$current ]]; then
        row theme conflict "Appearance" "Keep your custom theme $current. Deck can only undo to a stock theme. To use Dawn, pick a stock theme first, then preview again."
        return
    fi
    if [[ $current != "$next" ]] && ! can_refresh_palette; then
        row theme conflict "$HOME/${targets[palette]}" "Deck can't confirm that Omazed wrote this Zed palette, and switching themes would overwrite it. Pick your theme again or move the file aside, then preview again."
        return
    fi
    if ! observed[theme_hooks]=$(theme_hooks); then
        row theme conflict "$HOME/.config/omarchy/hooks" "Cannot read one of your theme hooks. Check its link and permissions."
        return
    fi
    observed[theme]=$current
    wanted[theme]=$next
    row theme pending "Appearance" "Switch from $current to $next. Omarchy retints apps, changes the wallpaper, reloads terminals and runs theme-set hooks. Browser and splash colors may use sudo. Remote theme sync stays off for this switch." \
        "${observed[theme_hooks]} ${observed[theme_palette]:-} $(readlink "$current_dir/background" || :)"
}

change_theme() {
    local record="$state/theme" next=${wanted[theme]} current=${observed[theme]}
    [[ $(<"$current_dir/theme.name") == "$current" ]] || stop 4 "Theme changed. Preview again."
    if [[ ! -d $record ]]; then
        journal=$(mktemp -d "$state/.record.XXXXXXXX")
        echo "$current" >"$journal/previous"
        mv -T --update=none-fail "$journal" "$record"
        journal=
    fi
    if [[ $current != "$next" ]]; then
        if [[ $next == starship-dawn ]]; then
            safe_path "$HOME/${targets[dawn]}" || stop 4 "Dawn changed. Preview again."
        fi
        if [[ -v observed[theme_palette] && $(snapshot "$HOME/${targets[palette]}") != "${observed[theme_palette]:-}" ]]; then
            stop 4 "Zed palette changed. Preview again."
        fi
        [[ $(theme_hooks) == "${observed[theme_hooks]}" ]] || stop 4 "Theme hooks changed. Preview again."
        OMARCHY_THEME_SYNC_FROM=starbay-deck OMARCHY_THEME_WAIT=1 omarchy theme set "$next" 3>&- ||
            stop 3 "Omarchy did not finish the switch to $next. Check it in the theme picker, then preview again."
        [[ $(<"$current_dir/theme.name") == "$next" ]] || stop 3 "Omarchy did not activate $next."
    fi
    if [[ $operation == uninstall ]]; then rm -rf -- "$record"; else touch "$record/done"; fi
}
