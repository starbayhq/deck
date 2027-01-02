# A closed list keeps restoration independent of paths in saved state.
source "${BASH_SOURCE[0]%/*}/plugins.sh"
declare -A targets=(
    [systems-desktop]=.local/share/deck/systems-desktop
    [afterglow]=.config/omarchy/themes/starship-afterglow
    [sunrise]=.local/share/deck/sunrise.bash
    [dawn]=.config/omarchy/themes/starship-dawn
    [theme]=.local/state/omarchy/current/theme.name
    [ghostty]=.config/ghostty/deck.conf [ghostty_config]=.config/ghostty/config
    [terminal]=.config/xdg-terminals.list
    [mpv]=.config/mpv/deck.conf [mpv_config]=.config/mpv/mpv.conf
    [zed_defaults]=.config/zed/global_settings.json [zed]=.config/zed/settings.json
    [editor]=.local/state/omarchy/defaults/editor
    [palette]=.config/zed/themes/omazed.json [marker]=.local/share/omazed/initialized
    [hook]=.config/omarchy/hooks/theme-set.d/omazed
    [shell]=.config/omarchy/shell.json
    [keys]=.config/hypr/bindings.lua
)
for plugin in "${plugins[@]}"; do targets[$plugin]=.config/omarchy/plugins/starbay.$plugin; done
unset plugin
readonly targets

# A staged .record directory is published before Deck changes a target. One left
# by a lost process describes no change, so only published names count.
has_records() {
    local key
    for key in "${!targets[@]}"; do
        if [[ -d $state/$key ]]; then return; fi
    done
    return 1
}

safe_path() {
    local p=$1
    while [[ $p != "$HOME" ]]; do
        [[ $p == "$HOME/"* && ! -L $p ]] || return 1
        p=${p%/*}
        [[ ! -e $p || -d $p ]] || return 1
    done
}

# Print what keeps Deck from writing below a folder, such as a link. Of several,
# print the one closest to home, because the others depend on it.
obstacle() {
    local p=${1%/*} found=''
    while [[ $p == "$HOME/"* ]]; do
        if [[ -L $p || ( -e $p && ! -d $p ) ]]; then found=$p; fi
        p=${p%/*}
    done
    [[ -n $found ]] && printf '%s' "$found"
}

# Is this path yours through a link, its own or that of a folder above it?
linked() { [[ -L $1 ]] || obstacle "$1" >/dev/null; }

fingerprint() {
    local path=$1
    if [[ -L $path ]]; then
        # A Flight Kit link belongs to the installer. Its contents belong to the user.
        printf 'link:'
        readlink -z -- "$path" | sha256sum | cut -d' ' -f1
    elif [[ ! -e $path ]]; then
        echo absent
    elif [[ -f $path && -r $path && $(stat -c %h "$path") == 1 ]]; then
        { stat -c %a "$path"; cat -- "$path"; } | sha256sum | cut -d' ' -f1
    elif [[ -d $path/.git && ! -L $path/.git && -f $path/manifest.json ]]; then
        checkout_fingerprint "$path"
    elif [[ -d $path ]]; then
        # Include extra files, empty directories, permissions and link targets.
        tar --sort=name --mtime=@0 --owner=0 --group=0 -cf - -C "$path" . | sha256sum | cut -d' ' -f1
    else
        echo unsafe
    fi
}

snapshot() {
    if safe_path "$1"; then
        fingerprint "$1"
    elif [[ -n $flight_kit && -L $1 ]] && safe_path "${1%/*}" &&
        [[ $1 == "$HOME/${targets[ghostty]}" || $1 == "$HOME/${targets[mpv]}" || $1 == "$HOME/${targets[zed_defaults]}" ]]; then
        fingerprint "$1"
    else
        echo unsafe
    fi
}

# Personal files may be links, or sit in a folder that is one. Stow links whole
# folders unless told otherwise. Bind approval to their location and bytes, but
# never use their resolved paths as write targets or in reports.
personal_input() {
    local path=$1
    [[ -f $path && -r $path ]] || return 1
    realpath -ez -- "$path" >>"$work/inputs" && sha256sum <"$path" >>"$work/inputs"
}

# Inspect an owner-controlled file without adopting its contents or link.
keep_setting() {
    if personal_input "$2"; then
        row "$1" preserved "$2" "$3"
    else
        row "$1" conflict "$2" "$(why_blocked "$1" "$2")"
    fi
}

# Say what is in the way of a path and what to do next.
why_blocked() {
    local path=$2 parent name skip
    skip="$(how_to_skip "$1") to continue."
    if parent=$(obstacle "$path"); then
        name="~/${parent#"$HOME/"}"
        if [[ ! -e $parent ]]; then echo "$name is a broken link. Fix or remove it, then preview again."
        elif [[ ! -d $parent ]]; then echo "$name is not a folder. Move it aside, then preview again."
        else echo "$name is a link, and Deck won't write through it. $skip To use these settings, make it a real folder and link the files inside. Stow does that with --no-folding."; fi
    elif [[ -L $path && ! -e $path ]]; then echo "This link is broken. Fix or remove it, then preview again."
    elif [[ -e $path && ( ! -r $path || ! ( -f $path || -d $path ) ) ]]; then echo "Deck can't read this. Check what it is and its permissions, then preview again."
    elif [[ -L $path ]]; then echo "This is your own link, so Deck won't replace it. $skip"
    elif [[ -d $path ]]; then echo "Deck can't tell what is in this folder. $skip"
    else echo "Deck can't change this safely, because the file has more than one hard link. $skip"; fi
}

difference() {
    local path=$1 after=$2 rc=0
    [[ -f $path && -f $after ]] || return 0
    diff -U0 --label "$path" --label "$path (proposed)" "$path" "$after" || rc=$?
    (( rc <= 1 )) || stop 2 "Unable to compare $path"
}

# A theme switch runs Omazed's hook. Accept its new palette only when
# the packaged generator reproduces it exactly. Omazed's own setup writes the
# same hook and palette with other permissions, which is no edit of yours.
matches_record() {
    local key=$1 current=$2 path="$HOME/${targets[$1]}"
    [[ $current != unsafe ]] || return 1
    # The same files can still have a worktree or a commit of yours behind them.
    if [[ -v plugin_commit[$key] ]]; then public_plugin "$key"; return; fi
    [[ $current == "$(<"$state/$key/after")" ]] && return 0
    [[ -f $state/$key/done && $current =~ ^[a-f0-9]{64}$ && -f $path ]] || return 1
    case $key in
        hook) [[ $({ echo 700; cat -- "$path"; } | sha256sum | cut -d' ' -f1) == "$(<"$state/hook/after")" ]] ;;
        palette) generates_palette "$current" ;;
        *) return 1 ;;
    esac
}

# Would Omazed write this palette again for the current theme? It has one for
# glassy windows, but turning those on or off changes nothing until the next theme.
generates_palette() {
    local path="$HOME/${targets[palette]}" stage window
    [[ $1 =~ ^[a-f0-9]{64}$ && -f $path ]] || return 1
    for window in opaque blurred; do
        if stage=$(mktemp -d "$work/palette.XXXXXXXX") && build_asset palette "$stage" "$window" >/dev/null &&
            chmod --reference="$path" "$stage/new" && [[ $1 == "$(fingerprint "$stage/new")" ]]; then return 0; fi
    done
    return 1
}

# Does this file load Deck's fragment, itself or through a file it includes?
# Assume so if one cannot be read or the trail gets long. mpv writes the app's
# own folder as ~~ and looks for a bare name wherever you start it, so we cannot
# follow that. Ghostty starts from the folder of the file it is reading.
loads_deck() {
    local file=$1 app=$2 here=${3:-$2} depth=${4:-0} target rc=0
    grep -Eq '^[[:space:]]*[^#[:space:]].*[^[:alnum:]_.-]deck\.conf([^[:alnum:]_.-]|$)' -- "$file" || rc=$?
    (( rc == 1 && depth < 5 )) || return 0
    while IFS= read -r target; do
        case $target in
            '~~/'*|'~~home/'*) target=$app/${target#*/} ;;
            '~/'*) target=$HOME/${target#'~/'} ;;
            '~'*|'%'*) return 0 ;;
            /*) ;;
            *)
                if [[ $app == */mpv ]]; then return 0; fi
                target=$here/$target ;;
        esac
        [[ -e $target ]] || continue
        if [[ ! -f $target ]] || leads_to_deck "$target" "$app" || loads_deck "$target" "$app" "${target%/*}" $((depth + 1)); then return 0; fi
    done < <(sed -nE "$include_names" "$file")
    return 1
}
# A link with another name can lead to the fragment too. Follow it step by step,
# because one that goes straight to your kit works without Deck's.
leads_to_deck() {
    local path=$1 next hop
    for hop in {1..40}; do
        if [[ ${path##*/} == deck.conf && ${path%/*} -ef $2 ]]; then return 0; fi
        [[ -L $path ]] || return 1
        next=$(readlink -- "$path")
        if [[ $next != /* ]]; then next=${path%/*}/$next; fi
        path=$next
    done
}
# Print the path from each include. mpv allows quotes and a comment after it.
declare -r include_names='
    s/^[[:space:]]*include[[:space:]]*=[[:space:]]*("([^"]*)"|'\''([^'\'']*)'\''|([^#]*[^#[:space:]])).*/\2\3\4/p
    s/^[[:space:]]*config-file[[:space:]]*=[[:space:]]*[?]?"?([^"]*[^"[:space:]])"?[[:space:]]*$/\1/p'

# Does this copy of a file still use what Deck added to it?
uses_addition() {
    local rc=0
    if [[ $1 != keys ]]; then
        loads_deck "$2" "$HOME/${targets[$1]%/*}"
        return
    fi
    grep -Fxqf <(grep '^o\.bind' "$state/keys/added") -- "$2" || rc=$?
    (( rc != 1 ))
}

# Ghostty's config.user can arrive after setup. It then needs the include that
# Deck added for it.
include_needed() {
    local user="$HOME/${targets[ghostty_config]}.user"
    [[ $1 == ghostty_config && ! -e $state/$1/had_user && ( -f $user || -L $user ) ]]
}

# You may have edited a file since Deck added a few lines to it. Stage it
# without them. They must be there once, whole and unchanged, and nothing else
# may use what they load. A file without them needs no change.
stage_without_addition() {
    local key=$1 path="$HOME/${targets[$1]}" record="$state/$1" copy="$work/$1.now" result="$work/without-$1"
    local text added='' head tail LC_ALL=C
    [[ $2 =~ ^[a-f0-9]{64}$ && -f $path ]] || return 1
    if include_needed "$key"; then
        added=$'config-file = "deck.conf"\n'
    elif [[ -f $record/added ]]; then
        IFS= read -r -d '' added <"$record/added" || :
    fi
    [[ -n $added ]] && cp -p -- "$path" "$copy" && [[ $(fingerprint "$copy") == "$2" ]] || return 1
    # Only a file without NUL bytes reads to its end.
    if IFS= read -r -d '' text <"$copy"; then return 1; fi
    if uses_addition "$key" "$copy"; then
        head=${text%%"$added"*} tail=${text#*"$added"}
        [[ $text == "$head$added$tail" && $tail != *"$added"* ]] || return 1
        # Deck's blank line may be gone. Its newline then ends a line of yours.
        if [[ -n $head && $head != *$'\n' ]]; then
            [[ $added == $'\n'* ]] || return 1
            head+=$'\n'
        fi
        text=$head$tail
    fi
    printf %s "$text" >"$result" && chmod --reference="$copy" "$result" && ! uses_addition "$key" "$result"
}

# Is everything Deck added still in the file, as Deck wrote it?
keeps_addition() { stage_without_addition "$1" "$2" && uses_addition "$1" "$HOME/${targets[$1]}"; }

# Name the step that leaves out a choice.
how_to_skip() {
    local package
    case $1 in
        terminal|editor) echo "Use --keep-$1"; return ;;
        ghostty|ghostty_config) package=ghostty ;;
        mpv|mpv_config) package=mpv ;;
        zed|zed_defaults|palette|marker|hook) package='zed and omazed' ;;
        keys) if [[ -n $flight_kit ]]; then echo "Uncomment --skip-volume in options.list"; return; fi ;;
    esac
    if [[ -n $flight_kit && -n ${package:-} ]]; then echo "Remove $package from your kit's packages.list"
    else echo "Exclude this choice"; fi
}

# A lost process can leave a finished change without its last note. Add that note,
# or a later edit would look like the interruption.
finish() {
    observed[$1]=$2
    wanted[$1]=$2
    row "$1" pending "$HOME/${targets[$1]}" "Already in place. Finish its recovery record." "$2"
}

# Source is a staged file, or empty for a pinned download / generated palette.
# Only an absent destination or an explicitly supplied stock file may change.
offer() {
    local key=$1 source=$2 detail=$3 stock=${4:-}
    local path="$HOME/${targets[$key]}" record="$state/$key" current next='' patch=''
    current=$(snapshot "$path")
    if [[ -n $source ]]; then
        next=$(fingerprint "$source")
        source_file[$key]=$source
    fi
    if [[ $current == unsafe || ( $current == link:* && $current != "$next" ) ]]; then
        row "$key" conflict "$path" "$(why_blocked "$key" "$path")"
        return
    fi
    if [[ -d $record ]]; then
        if [[ ! -f $record/done && $current == "$(<"$record/after")" ]]; then
            finish "$key" "$current"
            return
        elif matches_record "$key" "$current"; then
            detail="Verified the installed setting."
            if [[ -n $source && $current != "$next" ]] && ! cmp -s "$source" "$path"; then
                detail+=" It differs from today's recommendation."
            fi
            row "$key" present "$path" "$detail" "$current"
            return
        elif [[ -f $record/done && $current != absent ]]; then
            # Setup is not a lock. The file is yours to edit.
            if keeps_addition "$key" "$current"; then
                row "$key" present "$path" "Deck's lines are in place. Your later edits stay." "$current"
            else
                row "$key" preserved "$path" "Changed since setup. Keep your version." "$current"
            fi
            return
        elif [[ -f $record/done || $current != "$(<"$record/before")" ]]; then
            row "$key" conflict "$path" "Missing or changed before setup finished. Preview undo first." "$current"
            return
        fi
    elif [[ $current == "$next" ]] || { [[ ! -L $source && -f $path && -f $source ]] && cmp -s "$path" "$source"; }; then
        row "$key" present "$path" "Already configured. Leave ownership with you." "$current"
        return
    fi
    if [[ $current != absent ]]; then
        if [[ ! -f $path || ! -f $stock ]] || ! cmp -s "$path" "$stock"; then
            row "$key" conflict "$path" "Keep the existing configuration. $(how_to_skip "$key") to continue." "$current"
            return
        fi
        chmod --reference="$path" "$source"
        next=$(fingerprint "$source")
        patch=$(difference "$path" "$source")
    fi
    observed[$key]=$current
    wanted[$key]=$next
    row "$key" pending "$path" "$detail" "$current $next" "$patch"
}

# Omarchy lists every folder beside a theme or plugin. Work one level up, so an
# interruption never leaves half of one there.
stage_beside() {
    local parent=${2%/*}
    if [[ $1 == dawn || $1 == afterglow ]] || is_plugin "$1"; then parent=${parent%/*}; fi
    mktemp -d -- "$parent/.deck.XXXXXXXX"
}

# Prepare the recovery record before touching the target. Publishing the
# record and publishing each new file are separate, resumable renames.
publish() {
    local key=$1 path="$HOME/${targets[$1]}" record="$state/$1" new stage
    local before=${observed[$key]}
    [[ $(snapshot "$path") == "$before" ]] || stop 4 "Changed during setup. Preview $path again."
    if [[ -d $record && $before == "$(<"$record/after")" ]]; then
        touch "$record/done"
        return
    fi
    mkdir -p -- "${path%/*}"
    stage=$(stage_beside "$key" "$path")
    scratch=$stage
    if [[ -v source_file[$key] ]]; then cp -pP -- "${source_file[$key]}" "$stage/new"
    elif [[ -v plugin_commit[$key] ]]; then clone_plugin "$key" "$stage/new"
    else build_asset "$key" "$stage"; fi
    new=$(fingerprint "$stage/new")
    [[ $new != absent && $new != unsafe && ( -z ${wanted[$key]} || $new == "${wanted[$key]}" ) ]] ||
        stop 4 "A source changed. Preview $path again."
    if [[ ! -d $record ]]; then
        journal=$(mktemp -d "$state/.record.XXXXXXXX")
        if [[ $before != absent ]]; then
            cp -p -- "$path" "$journal/backup"
            [[ $(fingerprint "$journal/backup") == "$before" ]] || stop 4 "Backup mismatch for $path."
        fi
        echo "$before" >"$journal/before"
        echo "$new" >"$journal/after"
        if [[ $key == ghostty_config && -f $path.user ]]; then touch "$journal/had_user"; fi
        if [[ -f $work/$key.added ]]; then cp -- "$work/$key.added" "$journal/added"; fi
        if [[ -f $work/$key.public ]]; then cp -- "$work/$key.public" "$journal/public"; fi
        mv -T --update=none-fail "$journal" "$record"
        journal=
    else
        [[ $(<"$record/after") == "$new" ]] || stop 4 "The interrupted change differs. Preview undo first."
        if [[ -f $work/$key.public ]]; then cp -- "$work/$key.public" "$record/public"; fi
    fi
    [[ $(snapshot "$path") == "$before" ]] || stop 4 "Changed during setup. Preview $path again."
    if is_plugin "$key"; then plugin_may_arrive "$key"; fi
    if [[ $before == absent ]]; then
        mv -T --update=none-fail "$stage/new" "$path"
    else
        mv -T "$stage/new" "$path"
    fi
    rmdir "$stage"
    scratch=
    [[ $(snapshot "$path") == "$new" ]] || stop 3 "Verification failed for $path."
    touch "$record/done"
}

# Personal files can load the fragment Deck added beside them. That includes a
# main config without a record, and Ghostty's config.user, whose include
# survives undo. Keep the fragment if we cannot read one of them.
loads_fragment() {
    local fragment="$HOME/${targets[$1]}" config="$HOME/${targets[$1_config]}" file
    local -a files=()
    [[ -e $fragment || -L $fragment ]] || return 1
    if [[ ! -d $state/$1_config ]]; then files+=("$config"); fi
    if [[ $1 == ghostty ]]; then files+=("$config.user"); fi
    for file in "${files[@]}"; do
        [[ -e $file || -L $file ]] || continue
        if [[ ! -f $file ]] || loads_deck "$file" "${config%/*}"; then return 0; fi
    done
    return 1
}

# Someone who picked another default app replaced Deck's choice completely.
stage_later_default() {
    local ours=zeditor path="$HOME/${targets[$1]}"
    if [[ $1 == terminal ]]; then ours=com.mitchellh.ghostty.desktop; fi
    [[ -f $path && $2 =~ ^[a-f0-9]{64}$ ]] && cp -p -- "$path" "$work/without-$1" &&
        [[ $(fingerprint "$work/without-$1") == "$2" ]] && ! grep -Fq "$ours" "$work/without-$1"
}

theme_in_use() {
    [[ ! -r $current_dir/theme.name || $(<"$current_dir/theme.name") == "starship-$1" ]]
}

plan_undo() {
    local key record path current before detail patch group why switch parent
    local -a order=("${plugins[@]}" systems-desktop sunrise afterglow keys editor hook marker palette zed zed_defaults mpv_config mpv terminal ghostty_config ghostty theme dawn)
    local -A groups=([hook]=zed [marker]=zed [palette]=zed [zed]=zed
        [mpv_config]=mpv [ghostty_config]=ghostty [theme]=dawn)
    local -A keep=() switches=() folders=()
    # An edited include still needs its companion file. Preserve that set
    # together while allowing unrelated preferences to be restored.
    for key in "${order[@]}"; do
        record="$state/$key"
        [[ -d $record && $key != theme ]] || continue
        current=$(snapshot "$HOME/${targets[$key]}")
        observed[$key]=$current
        if [[ -f $record/restored && $current == "$(<"$record/restored")" ]]; then
            # An interrupted undo already published the personal-only config.
            wanted[$key]=$current
        elif [[ $current != absent && $current != "$(<"$record/before")" ]] && { include_needed "$key" || ! matches_record "$key" "$current"; }; then
            if case $key in
                zed) stage_without_omazed "$current" ;;
                terminal|editor) stage_later_default "$key" "$current" ;;
                *) stage_without_addition "$key" "$current" ;;
            esac; then
                source_file[$key]="$work/without-$key"
                wanted[$key]=$(fingerprint "$work/without-$key")
            else
                why="move it aside"
                if [[ -L $HOME/${targets[$key]} ]]; then
                    : # Your file may have nothing to take out.
                elif [[ -f $record/added ]]; then
                    why="take out each line that loads deck.conf"
                    case $key in
                        keys) why="take out Deck's shortcuts" ;;
                        mpv_config) why+=", start any relative include path with ~~/" ;;
                    esac
                fi
                keep[${groups[$key]:-$key}]="~/${targets[$key]} was edited or replaced. To finish, $why and preview undo again"
                # Deck never looks for its own lines behind a link of yours.
                if parent=$(obstacle "$HOME/${targets[$key]}"); then
                    keep[${groups[$key]:-$key}]="~/${parent#"$HOME/"} is your own link now. To finish, move that link aside and preview undo again. You can put it back afterwards"
                    continue
                fi
                if [[ -v plugin_commit[$key] && ! -e $record/public ]]; then
                    keep[$key]="an earlier Deck added ~/${targets[$key]} and did not record enough to tell whether you changed it. To finish, $why and preview undo again"
                fi
                if [[ $key == palette ]]; then
                    keep[zed]="Deck can't confirm that Omazed wrote ~/${targets[palette]}. To finish, pick your theme again or move the file aside, and preview undo again"
                fi
            fi
        fi
    done
    for key in "${plugins[@]}"; do
        [[ -d $state/$key && ${observed[$key]} != absent ]] || continue
        read_switches
        switch=${switches[$key]}
        if [[ $switch == on ]]; then why="${key^} is turned on"
        elif [[ $switch == off ]] && plugin_set_up "$key"; then why="the command or key of ${key^} is still set up"
        elif [[ $switch == off ]]; then continue
        else
            keep[$key]="Deck can't tell whether ${key^} is turned on. To finish, check that ~/${targets[shell]} is valid and that omarchy-shell shell ping says ok, and preview undo again"
            continue
        fi
        if [[ -z ${keep[$key]:-} ]]; then
            keep[$key]="$why. To finish, $(plugin_removal "$key") and preview undo again"
        else
            # Its own removal deletes the whole folder, with your work in it.
            read_plugin_folders
            grep -Fxq -- "$HOME/${targets[$key]}" <<<"${folders[$key]}" || continue
            keep[$key]="~/${targets[$key]} was edited or replaced, and $why. To finish, first copy that folder somewhere safe. Then $(plugin_removal "$key") and preview undo again"
        fi
    done
    for key in mpv ghostty; do
        [[ -d $state/$key ]] && loads_fragment "$key" || continue
        keep[$key]="your own config still loads deck.conf"
        if [[ $key == mpv ]]; then keep[mpv]+=" or uses a relative include path. Start such a path with ~~/ so Deck can check it"; fi
    done
    # Switching themes would rewrite the palette we are keeping.
    if [[ -n ${keep[zed]:-} ]] && hooks_rewrite_palette; then keep[dawn]="the editor theme integration was customized"; fi
    if [[ -d $state/afterglow ]] && theme_in_use afterglow; then
        keep[afterglow]="Starship Afterglow may still be active. Select another theme before undo"
    fi
    if [[ -d $state/dawn && ! -d $state/theme ]] && theme_in_use dawn; then
        keep[dawn]="the current theme may still use these files"
    fi
    for key in "${order[@]}"; do
        record="$state/$key"
        [[ -d $record ]] || continue
        group=${groups[$key]:-$key}
        path="$HOME/${targets[$key]}"
        if [[ -n ${keep[$group]:-} ]]; then
            row "$key" preserved "$path" "Keeping related files and backups because ${keep[$group]}." "${observed[$key]:-}"
            continue
        fi
        if [[ $key == theme ]]; then plan_theme; continue; fi
        current=${observed[$key]}
        before=${wanted[$key]:-$(<"$record/before")}
        patch=''
        if [[ $current == "$before" ]]; then
            detail="Already restored. Clear the record."
            if [[ -n ${source_file[$key]:-} ]]; then detail="Nothing of Deck's is left here. Keep your version."; fi
        elif [[ $key == zed && -n ${source_file[zed]:-} ]]; then
            detail="Remove only Deck's theme and font. Keep your other Zed settings."
        elif [[ -n ${source_file[$key]:-} ]]; then
            detail="Remove only Deck's lines. Keep your own."
        elif [[ $before == absent ]]; then
            detail="Remove this unchanged Deck addition."
        else
            [[ $(fingerprint "$record/backup") == "$before" ]] || stop 2 "Invalid backup for $path."
            detail="Restore the original file and permissions."
        fi
        if [[ $current != "$before" && ${wanted[$key]:-$before} != absent ]]; then
            patch=$(difference "$path" "${source_file[$key]:-$record/backup}")
        fi
        row "$key" pending "$path" "$detail" "$current" "$patch"
    done
    if [[ -s $state/packages ]]; then
        local installed remaining
        installed=$(pacman -Qq) || stop 2 "Cannot inspect packages left installed."
        remaining=$(grep -Fxf "$state/packages" <<<"$installed" | paste -sd ' ' || :)
        if [[ -n $remaining ]]; then row packages present "Packages left installed" "$remaining"; fi
    fi
    # A package-only install or a stopped package command can leave a
    # selection without file records. Let the owner disconnect that copy.
    if has_records; then return; fi
    if [[ -n $flight_kit && -f $state/flight-kit ]]; then
        row selection pending "$state/flight-kit" "Forget this kit's path and setup choices. Keep its files and packages."
    elif [[ -f $state/selection ]]; then
        row selection pending "$state/selection" "Forget the choices of a setup that did not finish."
    fi
}

# Put the original back but keep the record. A running app may still need to
# notice, and the caller removes the record once it has.
restore() {
    local key=$1 path="$HOME/${targets[$1]}" record="$state/$1" before
    before=${wanted[$key]:-$(<"$record/before")}
    [[ $(snapshot "$path") == "${observed[$key]}" ]] || stop 4 "Changed during undo. Preview $path again."
    if [[ ${observed[$key]} != "$before" ]]; then
        if [[ $before == absent ]]; then
            if [[ $key == dawn || $key == afterglow ]] && theme_in_use "$key"; then
                stop 4 "Switch themes and preview undo again."
            fi
            # An include can arrive after the review.
            if [[ $key == mpv || $key == ghostty ]] && loads_fragment "$key"; then
                stop 4 "Your own config now loads $path. Preview undo again."
            fi
            # Move it out of the way in one step. Deleting a folder takes many,
            # and half of one would look like your edit after an interruption.
            # Look once more at what was moved, and at how it got there. If
            # anything changed meanwhile, cleanup puts it back.
            scratch=$(stage_beside "$key" "$path")
            [[ $(snapshot "$path") == "${observed[$key]}" ]] || stop 4 "Changed during undo. Preview $path again."
            held=$path
            mv -T -- "$path" "$scratch/old"
            safe_path "${path%/*}" && [[ $(fingerprint "$scratch/old") == "${observed[$key]}" ]] ||
                stop 4 "Changed during undo. Preview $path again."
            if is_plugin "$key"; then plugin_may_leave "$key"; fi
            if [[ -v plugin_commit[$key] ]]; then
                public_plugin "$key" "$scratch/old" || stop 4 "Changed during undo. Preview $path again."
            fi
            held=''
            rm -rf -- "$scratch"
            scratch=
        else
            mkdir -p -- "${path%/*}"
            scratch=$(mktemp -d -- "${path%/*}/.deck.XXXXXXXX")
            cp -p -- "${source_file[$key]:-$record/backup}" "$scratch/old"
            [[ $(fingerprint "$scratch/old") == "$before" ]] || stop 2 "Invalid backup for $path."
            if [[ -n ${source_file[$key]:-} ]]; then
                echo "$before" >"$record/.restored"
                mv -T "$record/.restored" "$record/restored"
            fi
            # Preparing the original takes time. Keep an edit saved meanwhile.
            [[ $(snapshot "$path") == "${observed[$key]}" ]] || stop 4 "Changed during undo. Preview $path again."
            mv -T "$scratch/old" "$path"
            rmdir "$scratch"
            scratch=
        fi
    fi
    [[ $(snapshot "$path") == "$before" ]] || stop 3 "Could not restore $path."
}
