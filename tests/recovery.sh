#!/usr/bin/env bash
# Races, interruptions and leftovers that could cost someone an edit.
# Run every check, or name the ones you want.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/cli.bash
export PATH="$tmp/bin:/usr/bin" TEST_TMP="$tmp"
stock=/usr/share/omarchy

# Start each check in its own home, with a kit that asks for the named packages.
fresh() {
    export HOME="$tmp/$1"
    shift
    kit="$HOME/kit"
    state="$HOME/.local/state/starbay-flight-kit"
    mkdir -p "$HOME/.config"
    cp -R flight-kit "$kit"
    printf '%s\n' --keep-terminal --keep-editor --skip-volume >"$kit/options.list"
    printf '%s\n' "$@" >"$kit/packages.list"
    install=(./install.sh --flight-kit "$kit")
    undo=(./uninstall.sh --flight-kit "$kit")
}
# Replace a command. The script sees the real one at /usr/bin.
fake() {
    { echo '#!/bin/bash'; cat; } >"$tmp/bin/$1"
    chmod +x "$tmp/bin/$1"
}
needs() {
    [[ -e $1 ]] && return
    echo "SKIP $2 (requires $1)" | tee "$tmp/skipped"
    return 1
}
fake pacman <<'SH'
case "$*" in
    -Qq) printf '%s\n' ghostty mpv zed omazed ;;
    '-Sp '*' -- desktop') printf '%s\n' 'panel 1||' 'files 1||' ;;
    '-Sp '*' -- desktop panel') printf '%s\n' 'panel 1||' 'files 1||' ;;
    *) exit 1 ;;
esac
SH
fake expac <<'SH'
echo 'mpv 1||'
SH

# Someone saves the file while undo is still preparing the original.
edit_during_undo() {
    needs "$stock/config/ghostty/config" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" ghostty
    local config="$HOME/.config/ghostty/config"
    mkdir -p "${config%/*}"
    cp "$stock/config/ghostty/config" "$config"
    apply "${install[@]}"
    preview "${undo[@]}"
    fake cp <<'SH'
/usr/bin/cp "$@" || exit
if [[ ${!#} == */.deck.*/old ]]; then echo 'font-size = 19' >>"$HOME/.config/ghostty/config"; fi
SH
    run 4 "${undo[@]}" --yes --expect-plan "$id"
    rm "$tmp/bin/cp"
    grep -Fxq 'font-size = 19' "$config"
    apply "${undo[@]}"
    { cat "$stock/config/ghostty/config"; echo 'font-size = 19'; } | cmp - "$config"
}

# Undo moves a file away before it deletes it. An edit you save just before that
# goes back in place. If something new is there by then, both survive.
edit_during_removal() {
    fresh "$FUNCNAME" mpv
    local config="$HOME/.config/mpv/mpv.conf" step
    for step in edit replace; do
        rm -f "$config" "$HOME/raced"
        apply "${install[@]}"
        preview "${undo[@]}"
        echo "$step" >"$HOME/step"
        fake mv <<'SH'
config="$HOME/.config/mpv/mpv.conf"
if [[ ${!#} != */.deck.*/old || -e $HOME/raced || $* != *mpv.conf* ]]; then exec /usr/bin/mv "$@"; fi
echo 'volume=42' >>"$config"
touch "$HOME/raced"
/usr/bin/mv "$@" || exit
if [[ $(<"$HOME/step") == replace ]]; then echo 'volume=7' >"$config"; fi
SH
        run 4 "${undo[@]}" --yes --expect-plan "$id"
        /usr/bin/rm "$tmp/bin/mv"
        if [[ $step == edit ]]; then
            grep -Fxq volume=42 "$config"
            [[ -z $(find "$HOME/.config" -name '.deck.*' -print -quit) ]]
        else
            [[ $(<"$config") == volume=7 ]]
            grep -Fxq volume=42 "$HOME"/.config/mpv/.deck.*/old
            grep -Fq "Your version of $config is in $HOME/.config/mpv/.deck." "$tmp/log"
        fi
        apply "${undo[@]}"
    done
}

# Setup can be lost after a change but before its record says so. A repeat run
# finishes the record. Without that, a later edit would look like the interruption.
unfinished_record() {
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" mpv
    local name="$HOME/.local/state/omarchy/current/theme.name" theme="$HOME/.local/state/starbay-deck/theme"
    apply "${install[@]}"
    rm "$state"/{mpv,mpv_config}/done
    run 1 ./check.sh --flight-kit "$kit"
    assert_report 'all(.actions[] | select(.key!="packages"); .status=="pending" and (.effect|contains("Finish its recovery record")))'
    apply "${install[@]}"
    assert_report '[.changes[].key]==["mpv","mpv_config"]'
    echo 'volume=42' >>"$HOME/.config/mpv/mpv.conf"
    run 0 ./check.sh --flight-kit "$kit"

    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    apply ./install.sh --only dawn
    rm "$theme/done"
    run 1 ./check.sh --only dawn
    apply ./install.sh --only dawn
    [[ -e $theme/done && $(wc -l <"$HOME/switched") == 1 ]]
    # A theme you picked after the interruption is a later choice too.
    rm "$theme/done"
    echo everforest >"$name"
    run 0 ./check.sh --only dawn
    assert_report 'any(.actions[]; .key=="theme" and .status=="preserved" and (.effect|contains("everforest")))'
    # The original theme means that the switch never happened.
    echo tokyo-night >"$name"
    apply ./install.sh --only dawn
    [[ $(<"$name") == starship-dawn && -e $theme/done ]]
}

# An include can reach Deck's fragment through a link with another name.
aliased_include() {
    needs "$stock/config/ghostty/config" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" ghostty mpv
    local player="$HOME/.config/mpv" config="$HOME/.config/ghostty"
    mkdir -p "$config"
    cp "$stock/config/ghostty/config" "$config/config"
    apply "${install[@]}"
    ln -s deck.conf "$player/mine.conf"
    ln -s mine.conf "$player/again.conf"
    echo 'include=~~/again.conf' >"$player/mpv.conf"
    ln -s "$config/deck.conf" "$config/mine.conf"
    sed -i 's/"deck.conf"/"mine.conf"/' "$config/config"
    apply "${undo[@]}"
    [[ -L $player/deck.conf && -L $config/deck.conf ]]
    assert_report '[.actions[] | select(.status=="preserved") | .key] | contains(["mpv","ghostty"])'
    # A link straight to your kit works without Deck's.
    ln -sf "$kit/mpv/deck.conf" "$player/mine.conf"
    ln -sf "$kit/ghostty/deck.conf" "$config/mine.conf"
    apply "${undo[@]}"
    cmp "$kit/mpv/deck.conf" "$player/again.conf"
    [[ ! -L $player/deck.conf && ! -L $config/deck.conf && ! -e $state/flight-kit ]]
}

# A record is staged before it is published. Losing the process in between
# leaves nothing to restore, so it must never keep a kit registered.
interrupted_record() {
    fresh "$FUNCNAME" mpv
    preview "${install[@]}"
    fake mv <<'SH'
if [[ ${!#} == */starbay-flight-kit/mpv ]]; then exit 73; fi
exec /usr/bin/mv "$@"
SH
    run 73 "${install[@]}" --yes --expect-plan "$id"
    rm "$tmp/bin/mv"
    [[ ! -e $HOME/.config/mpv/deck.conf && -z $(find "$state" -name '.record.*' -print -quit) ]]
    apply "${install[@]}"
    mkdir "$state/.record.12345678" # A power loss skips the cleanup above.
    apply "${undo[@]}"
    [[ ! -e $state/flight-kit && ! -L $HOME/.config/mpv/deck.conf ]]
    preview "${undo[@]}"
    assert_report '.actions==[]'
}

# Pacman expands a group, then no installed package has the group's name.
package_group() {
    fresh "$FUNCNAME"
    echo desktop >"$HOME/list"
    run 3 ./install.sh --packages "$HOME/list" --dry-run
    assert_report '.actions[0].status=="conflict" and (.actions[0].effect|contains("desktop"))'
    echo panel >>"$HOME/list"
    run 3 ./install.sh --packages "$HOME/list" --dry-run
    assert_report '.actions[0].effect | contains("desktop") and (contains("panel")|not)'
}

# A config that predates setup has no record, but may load Deck's fragment.
personal_include() {
    fresh "$FUNCNAME" mpv
    local config="$HOME/.config/mpv/mpv.conf"
    mkdir -p "${config%/*}"
    echo 'include=~~/deck.conf' >"$config"
    apply "${install[@]}"
    echo 'volume=42' >>"$config"
    apply "${undo[@]}"
    assert_report 'any(.actions[]; .key=="mpv" and .status=="preserved")'
    [[ ${config%/*}/deck.conf -ef $kit/mpv/deck.conf ]]
    # A bare name could be any file. The preview says how to clear it up.
    sed -i 's/^include=.*/include=mine.conf/' "$config"
    apply "${undo[@]}"
    assert_report 'any(.actions[]; .key=="mpv" and .status=="preserved" and (.effect|contains("~~/")))'
    sed -i 's/^include=/# &/' "$config"
    apply "${undo[@]}"
    [[ ! -L ${config%/*}/deck.conf && ! -e $state/flight-kit ]]
    grep -Fxq 'volume=42' "$config"

    # The include can also arrive after the review, while undo is running.
    rm "$config"
    apply "${install[@]}"
    preview "${undo[@]}"
    fake rm <<'SH'
/usr/bin/rm "$@" || exit
if [[ ${!#} == */starbay-flight-kit/mpv_config ]]; then echo 'include=~~/deck.conf' >"$HOME/.config/mpv/mpv.conf"; fi
SH
    run 4 "${undo[@]}" --yes --expect-plan "$id"
    /usr/bin/rm "$tmp/bin/rm"
    [[ ${config%/*}/deck.conf -ef $kit/mpv/deck.conf ]]
    apply "${undo[@]}"
    assert_report 'any(.actions[]; .key=="mpv" and .status=="preserved")'
}

# Undo keeps the include for a config.user that arrived after setup. That file
# can load the fragment itself.
personal_ghostty_include() {
    needs "$stock/config/ghostty/config" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" ghostty
    local dir="$HOME/.config/ghostty"
    mkdir -p "$dir"
    cp "$stock/config/ghostty/config" "$dir/config"
    apply "${install[@]}"
    echo 'config-file = "deck.conf"' >"$HOME/dotfile"
    ln -s "$HOME/dotfile" "$dir/config.user"
    apply "${undo[@]}"
    assert_report 'any(.actions[]; .key=="ghostty" and .status=="preserved")'
    [[ $dir/deck.conf -ef $kit/ghostty/deck.conf ]]
    # A file we fail to read might still load it.
    printf 'config-file = "%s"\n' mydeck.conf deck.conf.bak >"$HOME/dotfile"
    fake grep <<'SH'
if [[ ${!#} == */config.user ]]; then exit 2; fi
exec /usr/bin/grep "$@"
SH
    apply "${undo[@]}"
    rm "$tmp/bin/grep"
    [[ $dir/deck.conf -ef $kit/ghostty/deck.conf ]]
    apply "${undo[@]}"
    [[ ! -L $dir/deck.conf && ! -e $state/flight-kit ]]
}

# Records are written in place, so one must never share its data with
# another file. A careless copy of an old backup can do that.
linked_record() {
    fresh "$FUNCNAME" mpv
    mkdir -p -m 700 "$state"
    echo 'my data' >"$HOME/document"
    ln "$HOME/document" "$state/.selection"
    run 2 "${install[@]}" --dry-run
    [[ $(<"$HOME/document") == 'my data' && ! -e $HOME/.config/mpv ]]
}

# Set up Dawn as if Deck had installed it, with a stock theme still active.
stage_dawn() {
    local current="$HOME/.local/state/omarchy/current" dawn="$HOME/.config/omarchy/themes/starship-dawn"
    local record="$HOME/.local/state/starbay-deck/dawn"
    mkdir -p "$current/theme" "$dawn/backgrounds" "$record" "$HOME/.config/omarchy/hooks/theme-set.d"
    chmod 700 "${record%/*}"
    echo tokyo-night >"$current/theme.name"
    echo colors | tee "$dawn/colors.toml" >"$current/theme/colors.toml"
    touch "$current/background" "$record/done"
    echo absent >"$record/before"
    (source lib/files.sh; fingerprint "$dawn") >"$record/after"
}
fake omarchy <<'SH'
case "$*" in
    'theme set '*)
        # A hook can leave jobs running. They must not hold the JSON report open.
        if { true >&3; } 2>/dev/null; then touch "$HOME/unexpected"; fi
        echo "$3" >"$HOME/.local/state/omarchy/current/theme.name"; echo "$3" >>"$HOME/switched" ;;
    'font current') cat "$HOME/font" 2>/dev/null || echo 'Test Font' ;;
    'hyprland window transparency') cat "$HOME/window" 2>/dev/null || echo opaque ;;
    'default editor') cat "$HOME/.local/state/omarchy/defaults/editor" ;;
    'default terminal') if grep -q ghostty "$HOME/.config/xdg-terminals.list"; then echo ghostty; else echo foot; fi ;;
    *) exit 1 ;;
esac
SH

# Omarchy follows links when it runs hooks. The approval has to as well.
linked_hooks() {
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME"
    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    local hooks="$HOME/.config/omarchy/hooks" path
    mkdir "$HOME/dotfiles"
    for path in theme-set theme-set.d/mine; do
        echo 'echo first' >"$HOME/dotfiles/hook"
        ln -s "$HOME/dotfiles/hook" "$hooks/$path"
        preview ./install.sh --only dawn
        echo 'echo second' >"$HOME/dotfiles/hook"
        run 4 ./install.sh --only dawn --yes --expect-plan "$id"
        rm "$hooks/$path"
    done
    # A script can act on the name it was called by.
    ln -s "$HOME/dotfiles/hook" "$hooks/theme-set.d/a"
    preview ./install.sh --only dawn
    mv "$hooks/theme-set.d/a" "$hooks/theme-set.d/b"
    run 4 ./install.sh --only dawn --yes --expect-plan "$id"
    rm "$hooks/theme-set.d/b"
    # Nobody can approve a hook that Deck failed to read.
    ln -s "$HOME/dotfiles/hook" "$hooks/theme-set.d/mine"
    fake sha256sum <<'SH'
if [[ $(readlink /proc/self/fd/0) == */dotfiles/hook ]]; then exit 1; fi
exec /usr/bin/sha256sum "$@"
SH
    run 3 ./install.sh --only dawn --dry-run
    assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.target|endswith("/hooks")))'
    rm "$tmp/bin/sha256sum" "$hooks/theme-set.d/mine"
    # The same applies to an edit after the review, just before the switch.
    ln -s "$HOME/dotfiles/hook" "$hooks/theme-set.d/mine"
    preview ./install.sh --only dawn
    fake mv <<'SH'
/usr/bin/mv "$@" || exit
if [[ ${!#} == */starbay-deck/theme ]]; then echo 'echo third' >"$HOME/dotfiles/hook"; fi
SH
    run 4 ./install.sh --only dawn --yes --expect-plan "$id"
    rm "$tmp/bin/mv"
    [[ ! -e $HOME/switched ]]
    apply ./install.sh --only dawn
    [[ $(<"$HOME/switched") == starship-dawn ]]
    # Someone already went back. Undo has nothing to switch, so no hook runs.
    echo tokyo-night >"$HOME/.local/state/omarchy/current/theme.name"
    printf 'echo fourth\n' >"$hooks/theme-set.d/closed"
    chmod 000 "$hooks/theme-set.d/closed"
    preview ./uninstall.sh
    assert_report 'any(.actions[]; .key=="theme" and .status=="pending" and (.effect|contains("Keep your current theme tokyo-night")))'
    apply ./uninstall.sh
    [[ $(<"$HOME/switched") == starship-dawn && ! -e $HOME/.config/omarchy/themes/starship-dawn ]]
}

# The palette can belong to either journal. Switching themes rewrites it.
edited_palette() {
    needs /usr/bin/omazed-generator.sh "$FUNCNAME" || return 0
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME"
    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    cp "$stock/themes/tokyo-night/colors.toml" "$HOME/.local/state/omarchy/current/theme/"
    apply ./install.sh --only zed --keep-editor
    preview ./install.sh --only dawn
    # Omazed writes another palette for glassy windows, but only on the next theme
    # change. This one comes from a later theme, so it no longer matches the record.
    local palette="$HOME/.config/zed/themes/omazed.json" colors="$HOME/.local/state/omarchy/current/theme/colors.toml"
    cp "$stock/themes/kanagawa/colors.toml" "$colors"
    /usr/bin/omazed-generator.sh "$colors" "$HOME" /usr/bin/omazed-theme.tpl dark opaque >/dev/null
    cat "$HOME/omazed.json" >"$palette"
    echo glassy >"$HOME/window"
    preview ./install.sh --only dawn
    # Nothing is lost if the palette is gone.
    mv "$HOME/.config/zed/themes/omazed.json" "$HOME/aside"
    preview ./install.sh --only dawn
    mv "$HOME/aside" "$HOME/.config/zed/themes/omazed.json"
    echo ' ' >>"$HOME/.config/zed/themes/omazed.json"
    run 3 ./install.sh --only dawn --dry-run
    assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.target|endswith("/omazed.json")))'
    # Omarchy runs every hook in the folder, so a new name changes nothing.
    mv "$HOME/.config/omarchy/hooks/theme-set.d/"{omazed,renamed}
    run 3 ./install.sh --only dawn --dry-run
    assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.target|endswith("/omazed.json")))'
    [[ ! -e $HOME/switched ]]
}

# An identical hook from before setup stays yours, and stays behind on undo.
# Switching back to the old theme would run it over a palette we just kept.
surviving_hook() {
    needs /usr/bin/omazed-generator.sh "$FUNCNAME" || return 0
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME"
    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    local hook="$HOME/.config/omarchy/hooks/theme-set.d/omazed" palette="$HOME/.config/zed/themes/omazed.json"
    printf '#!/bin/bash\nomazed set "$1"\n' >"$hook"
    cp "$stock/themes/tokyo-night/colors.toml" "$HOME/.local/state/omarchy/current/theme/"
    apply ./install.sh --only zed --keep-editor
    [[ ! -e $HOME/.local/state/starbay-deck/hook ]]
    cp "$stock/themes/tokyo-night/colors.toml" "$HOME/.config/omarchy/themes/starship-dawn/"
    (source lib/files.sh; fingerprint "$HOME/.config/omarchy/themes/starship-dawn") >"$HOME/.local/state/starbay-deck/dawn/after"
    apply ./install.sh --only dawn
    echo ' ' >>"$palette"
    cp "$palette" "$HOME/edited"
    # It can have any name, or be one line of a personal script.
    local name
    for name in theme-set.d/omazed theme-set.d/renamed theme-set; do
        if [[ ! -e ${hook%/*/*}/$name ]]; then mv "$hook" "${hook%/*/*}/$name"; hook="${hook%/*/*}/$name"; fi
        apply ./uninstall.sh
        assert_report '[.actions[] | select(.key=="palette" or .key=="theme" or .key=="dawn") | .status] == ["preserved","preserved","preserved"]'
        [[ $(<"$HOME/switched") == starship-dawn && -f $hook ]]
    done
    cmp "$HOME/edited" "$palette"
    # Once nothing can rewrite the palette, undo restores the old theme.
    rm "$hook"
    apply ./uninstall.sh
    [[ $(tail -n1 "$HOME/switched") == tokyo-night && ! -e $HOME/.config/omarchy/themes/starship-dawn ]]
    cmp "$HOME/edited" "$palette"
}

# Zed writes to its own settings. Opening it twice is enough. Undo takes back
# only what Deck added, unless that would change or lose something personal.
zed_adds_settings() {
    needs /usr/bin/omazed-generator.sh "$FUNCNAME" || return 0
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" zed omazed
    local current="$HOME/.local/state/omarchy/current" zed="$HOME/.config/zed" edit
    local hook="$HOME/.config/omarchy/hooks/theme-set.d/omazed" settings="$HOME/.config/zed/settings.json"
    mkdir -p "$current/theme"
    echo tokyo-night >"$current/theme.name"
    cp "$stock/themes/tokyo-night/colors.toml" "$current/theme/"
    change() { jq "$1" "$settings" >"$HOME/edited" && cat "$HOME/edited" >"$settings"; }

    apply "${install[@]}"
    change '{cli_default_open_behavior:"existing_window"} + . + {agent:{enabled:false}}'
    preview "${undo[@]}"
    assert_report 'any(.actions[]; .key=="zed" and .status=="pending" and (.diff|contains("-  \"theme\": \"Omazed\"")))'
    # Stop once the personal settings are in place, then finish the job.
    fake rm <<'SH'
if [[ ${!#} == */starbay-flight-kit/zed ]]; then exit 73; fi
exec /usr/bin/rm "$@"
SH
    run 73 "${undo[@]}" --yes --expect-plan "$id"
    /usr/bin/rm "$tmp/bin/rm"
    apply "${undo[@]}"
    [[ $(jq -c . "$settings") == '{"cli_default_open_behavior":"existing_window","agent":{"enabled":false}}' ]]
    [[ $(stat -c %a "$settings") == 600 && ! -e $zed/themes/omazed.json && ! -e $hook && ! -e $state/flight-kit ]]

    # Omazed's package asks for its own setup too. That rewrites these files
    # with ordinary permissions. A new system font is no edit either.
    rm "$settings"
    apply "${install[@]}"
    chmod 711 "$hook"
    chmod 644 "$zed/themes/omazed.json"
    echo 'Other Font' >"$HOME/font"
    run 0 ./check.sh --flight-kit "$kit"
    assert_report 'all(.actions[]; .status=="present")'
    apply "${undo[@]}"
    [[ ! -e $settings && ! -e $zed/themes/omazed.json && ! -e $hook && ! -e $state/flight-kit ]]
    touch "$settings"

    # A changed value, another use of the palette or a comment keeps it all.
    for edit in '.theme="One Dark"' '.buffer_font_family="Mine"' '. + {theme_overrides:{Omazed:{}}}' \
        '. + {note:"omazed"}' comment duplicate; do
        rm "$settings"
        apply "${install[@]}"
        case $edit in
            comment) sed -i '1a\  // mine' "$settings" ;;
            duplicate) sed -i '1a\  "theme": "Omazed",' "$settings" ;;
            *) change "$edit" ;;
        esac
        cp "$settings" "$HOME/edited"
        apply "${undo[@]}"
        assert_report '[.actions[] | select(.status=="preserved") | .key] == ["hook","marker","palette","zed"]'
        cmp "$HOME/edited" "$settings"
        [[ -e $zed/themes/omazed.json && -e $hook ]]
        rm -r "$state" "$hook" "$zed/themes" "$HOME/.local/share/omazed"
    done
}

# Setup is not a lock. Later edits stay, nothing they touch blocks the kit, and
# undo takes back only Deck's own lines.
later_edits() {
    needs "$stock/config/ghostty/config" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" ghostty mpv
    local config="$HOME/.config/ghostty/config" player="$HOME/.config/mpv/mpv.conf" line
    mkdir -p "${config%/*}"
    # The font menu and text size setting edit this file, with or without Ghostty installed.
    sed 's/^font-family = .*/font-family = "A \& B \/ C"/; s/^font-size = .*/font-size = 14/' "$stock/config/ghostty/config" >"$config"
    cp "$config" "$HOME/original"
    apply "${install[@]}"
    apply "${undo[@]}"
    cmp "$HOME/original" "$config"

    apply "${install[@]}"
    sed -i 's/^font-family = .*/font-family = "Later"/; 1i cursor-style = block' "$config"
    echo 'cursor-style-blink = false' >>"$config"
    printf 'volume=42\n%s\n' "$(<"$player")" >"$player"
    printf 'mute=no' >>"$player" # No newline at the end.
    run 0 ./check.sh --flight-kit "$kit"
    assert_report 'all(.actions[]; .status=="present")'
    preview "${undo[@]}"
    assert_report 'all(.actions[]; .status=="pending") and any(.actions[]; .key=="ghostty_config" and (.diff|contains("Later")|not))'
    # Stop halfway, then finish.
    fake rm <<'SH'
if [[ ${!#} == */starbay-flight-kit/ghostty_config ]]; then exit 73; fi
exec /usr/bin/rm "$@"
SH
    run 73 "${undo[@]}" --yes --expect-plan "$id"
    /usr/bin/rm "$tmp/bin/rm"
    apply "${undo[@]}"
    { echo 'cursor-style = block'; sed 's/^font-family = .*/font-family = "Later"/' "$HOME/original"
      echo 'cursor-style-blink = false'; } | cmp - "$config"
    printf 'volume=42\nmute=no' | cmp - "$player"
    [[ ! -e $state/flight-kit && ! -L ${config%/*}/deck.conf && ! -L ${player%/*}/deck.conf ]]

    # Keep the file, its fragment and the record if Deck's lines changed too.
    rm "$player"
    for line in 'include=~~/deck.conf # mine' $'include=~~/deck.conf\r' $'include=~~/deck.conf\ninclude=~~/deck.conf' \
        $'include=~~/deck.conf\nscript=~~/deck.conf'; do
        cp "$HOME/original" "$config"
        apply "${install[@]}"
        printf '%s\n' "$line" >"$player"
        cp "$player" "$HOME/edited"
        run 0 ./check.sh --flight-kit "$kit"
        assert_report 'any(.actions[]; .key=="mpv_config" and .status=="preserved")'
        apply "${undo[@]}"
        assert_report '[.actions[] | select(.status=="preserved") | .key] == ["mpv_config","mpv"]'
        cmp "$HOME/edited" "$player"
        [[ -L ${player%/*}/deck.conf ]]
        # Moving the file aside finishes the job.
        rm "$player"
        apply "${undo[@]}"
        [[ ! -e $state/flight-kit && ! -L ${player%/*}/deck.conf ]]
    done

    # A personal file can load the fragment in turn.
    apply "${install[@]}"
    echo 'include=~~/mine.conf' >"$player"
    printf 'volume=42\ninclude="~~/deck.conf"\n' >"${player%/*}/mine.conf"
    run 0 ./check.sh --flight-kit "$kit"
    assert_report 'any(.actions[]; .key=="mpv_config" and .status=="preserved")'
    apply "${undo[@]}"
    [[ -L ${player%/*}/deck.conf ]]
    # Do what the preview says. Other includes can stay.
    assert_report 'any(.actions[]; .effect|contains("line that loads deck.conf"))'
    echo 'volume=42' >"${player%/*}/mine.conf"
    apply "${undo[@]}"
    [[ $(<"$player") == 'include=~~/mine.conf' && ! -e $state/flight-kit && ! -L ${player%/*}/deck.conf ]]
    rm "$player" "${player%/*}/mine.conf"
    for include in '"mine.conf"' '?~/mine.conf' "\"$HOME/mine.conf\""; do
        apply "${install[@]}"
        echo "config-file = $include" >>"$config"
        for file in "${config%/*}/mine.conf" "$HOME/mine.conf"; do echo 'config-file = "deck.conf"' >"$file"; done
        apply "${undo[@]}"
        [[ -L ${config%/*}/deck.conf ]]
        for file in "${config%/*}/mine.conf" "$HOME/mine.conf"; do echo 'cursor-style = block' >"$file"; done
        apply "${undo[@]}"
        { cat "$HOME/original"; echo "config-file = $include"; } | cmp - "$config"
        [[ ! -e $state/flight-kit && ! -L ${config%/*}/deck.conf ]]
        cp "$HOME/original" "$config"
    done

    # mpv allows a comment after the name. Ghostty starts from the folder of
    # the file it is reading. A pipe must not hang the preview.
    local folder=${config%/*}/sub
    mkdir "$folder"
    echo 'config-file = "second.conf"' >"$folder/first.conf"
    for include in 'include=~~home/mine.conf' 'include=~~/mine.conf # personal' "include='~~/mine.conf' # personal" 'include=~~/pipe'; do
        rm -f "$player" "${player%/*}"/{mine.conf,pipe}
        apply "${install[@]}"
        echo "$include" >"$player"
        echo 'include=~~/deck.conf#mine' >"${player%/*}/mine.conf"
        mkfifo "${player%/*}/pipe"
        echo 'config-file = "sub/first.conf"' >>"$config"
        echo 'config-file = "../deck.conf"' >"$folder/second.conf"
        preview timeout 60 "${undo[@]}"
        apply "${undo[@]}"
        [[ -L ${player%/*}/deck.conf && -L ${config%/*}/deck.conf ]]
        for file in "${player%/*}/mine.conf" "$folder/second.conf"; do echo '# mine' >"$file"; done
        rm "${player%/*}/pipe"
        apply "${undo[@]}"
        [[ $(<"$player") == "$include" && ! -e $state/flight-kit && ! -L ${player%/*}/deck.conf && ! -L ${config%/*}/deck.conf ]]
        cp "$HOME/original" "$config"
    done
    rm -r "$player" "${player%/*}/mine.conf" "$folder"

    # mpv looks for a bare name wherever you start it. Deck cannot follow that.
    for file in mpv.conf mine.conf; do
        apply "${install[@]}"
        echo 'include=~~/mine.conf' >"$player"
        echo 'include=other.conf' >"${player%/*}/$file"
        apply "${undo[@]}"
        assert_report 'any(.actions[]; .key=="mpv_config" and .status=="preserved" and (.effect|contains("start any relative include path with ~~/")))'
        [[ -L ${player%/*}/deck.conf ]]
        echo 'include=~~/other.conf' >"${player%/*}/$file"
        apply "${undo[@]}"
        [[ ! -e $state/flight-kit && ! -L ${player%/*}/deck.conf ]]
        rm -f "$player" "${player%/*}/mine.conf"
    done

    # Without the blank line before it, Deck's block no longer stands alone.
    apply "${install[@]}"
    { cat "$HOME/original"; printf 'config-file = "deck.conf"\nconfig-file = ?"config.user"\ncursor-style = block\n'; } >"$config"
    apply "${undo[@]}"
    { cat "$HOME/original"; echo 'cursor-style = block'; } | cmp - "$config"
    [[ ! -e $state/flight-kit ]]
    cp "$HOME/original" "$config"

    # Do what the preview says when a personal link took over, or when the
    # record comes from the first preview and has no copy of Deck's lines.
    for setup in link old; do
        apply "${install[@]}"
        if [[ $setup == link ]]; then
            for file in "$config" "$player"; do echo '# mine' >"$HOME/dotfile"; ln -sf "$HOME/dotfile" "$file"; done
        else
            rm "$state"/*/added
            for file in "$config" "$player"; do echo '# mine' >>"$file"; done
        fi
        run 0 ./check.sh --flight-kit "$kit"
        apply "${undo[@]}"
        assert_report '[.actions[] | select(.status=="preserved" and (.effect|contains("move it aside")))] | length == 4'
        rm "$config" "$player"
        apply "${undo[@]}"
        cmp "$HOME/original" "$config"
        [[ ! -e $player && ! -e $state/flight-kit ]]
    done

    # Someone who already took Deck's line out has nothing left to undo.
    apply "${install[@]}"
    echo 'volume=42' >"$player"
    apply "${undo[@]}"
    [[ $(<"$player") == volume=42 && ! -e $state/flight-kit && ! -L ${player%/*}/deck.conf ]]

    # A deleted config has nothing to lose. Undo brings the original back.
    rm "$player"
    apply "${install[@]}"
    rm -r "${config%/*}"
    run 3 ./check.sh --flight-kit "$kit"
    assert_report 'any(.actions[]; .key=="ghostty_config" and .status=="conflict" and (.effect|contains("undo")))'
    apply "${undo[@]}"
    cmp "$HOME/original" "$config"
    [[ ! -e $state/flight-kit ]]

    # An edit can land while setup is preparing its change. The next undo only
    # has to forget the attempt.
    preview "${install[@]}"
    fake mv <<'SH'
/usr/bin/mv "$@" || exit
if [[ ${!#} == */starbay-flight-kit/ghostty_config ]]; then echo 'font-size = 19' >>"$HOME/.config/ghostty/config"; fi
SH
    run 4 "${install[@]}" --yes --expect-plan "$id"
    /usr/bin/rm "$tmp/bin/mv"
    apply "${undo[@]}"
    { cat "$HOME/original"; echo 'font-size = 19'; } | cmp - "$config"
    [[ ! -e $state/flight-kit ]]
    cp "$HOME/original" "$config"

    # A personal include can arrive in the same edited config.
    apply "${install[@]}"
    echo 'cursor-style-blink = false' >>"$config"
    echo 'font-size = 17' >"$config.user"
    apply "${undo[@]}"
    grep -Fxq 'config-file = ?"config.user"' "$config"
    grep -Fxq 'cursor-style-blink = false' "$config"
    if grep -q 'deck.conf' "$config"; then exit 1; fi
}

# Another default app picked later has nothing of Deck's in it.
later_defaults() {
    needs /usr/bin/omazed-generator.sh "$FUNCNAME" || return 0
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME" ghostty zed omazed
    echo --skip-volume >"$kit/options.list"
    mkdir -p "$HOME/.local/state/omarchy/current/theme" "$HOME/.config/ghostty"
    cp "$stock/themes/tokyo-night/colors.toml" "$HOME/.local/state/omarchy/current/theme/"
    cp "$stock/config/ghostty/config" "$HOME/.config/ghostty/config"
    local editor="$HOME/.local/state/omarchy/defaults/editor" terminal="$HOME/.config/xdg-terminals.list"
    mkdir -p "${editor%/*}"
    echo plain >"$editor"
    apply "${install[@]}"
    echo code >"$editor"
    printf '# Picked in Omarchy\nfoot.desktop\n' >"$terminal"
    run 0 ./check.sh --flight-kit "$kit"
    assert_report '[.actions[] | select(.status=="preserved") | .key] == ["terminal","editor"]'
    apply "${undo[@]}"
    [[ $(<"$editor") == code && $(tail -n1 "$terminal") == foot.desktop && ! -e $state/flight-kit ]]
}

# Omarchy updates its own defaults. An untouched setup stays valid.
new_defaults() {
    fresh "$FUNCNAME" mpv
    mkdir "$HOME/deck"
    ./tools/export-release.sh | tar -xzf - --strip-components=1 -C "$HOME/deck"
    cd "$HOME/deck"
    apply "${install[@]}"
    sed -i 's|echo .include=~~/deck.conf. >|printf "include=~~/deck.conf\\n# new\\n" >|' lib/selection.sh
    grep -q '# new' lib/selection.sh
    run 0 ./check.sh --flight-kit "$kit"
    assert_report 'any(.actions[]; .key=="mpv_config" and .status=="present" and (.effect|contains("differs")))'
    apply "${undo[@]}"
    [[ ! -e $state/flight-kit && ! -e $HOME/.config/mpv/mpv.conf ]]
}

# Dawn holds many files. Losing power while deleting them must not strand the rest.
interrupted_removal() {
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME"
    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    local dawn="$HOME/.config/omarchy/themes/starship-dawn"
    preview ./uninstall.sh
    fake rm <<'SH'
for path; do
    if [[ $path == */omarchy/.deck.* ]]; then find "$path" -name colors.toml -delete; exit 73; fi
done
exec /usr/bin/rm "$@"
SH
    run 73 ./uninstall.sh --yes --expect-plan "$id"
    /usr/bin/rm "$tmp/bin/rm"
    # Omarchy would list a leftover here as another theme.
    [[ -z $(ls -A "${dawn%/*}") && -n $(ls -d "$HOME"/.config/omarchy/.deck.*) ]]
    apply ./uninstall.sh
    [[ ! -e $dawn && ! -e $HOME/.local/state/starbay-deck/dawn ]]
}

# Picking another theme is what the theme menu is for.
later_theme() {
    needs "$stock/themes/tokyo-night" "$FUNCNAME" || return 0
    fresh "$FUNCNAME"
    export HYPRLAND_INSTANCE_SIGNATURE=synthetic
    stage_dawn
    local name="$HOME/.local/state/omarchy/current/theme.name" theme
    apply ./install.sh --only dawn
    echo everforest >"$name"
    run 0 ./check.sh --only dawn
    assert_report 'any(.actions[]; .key=="theme" and .status=="preserved" and (.effect|contains("everforest")))'
    apply ./uninstall.sh
    [[ $(<"$name") == everforest && ! -e $HOME/.config/omarchy/themes/starship-dawn ]]
    # Deck never replaces a theme it could not restore.
    stage_dawn
    echo mine >"$name"
    mkdir "$HOME/.config/omarchy/themes/mine"
    run 3 ./install.sh --only dawn --dry-run
    assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.effect|contains("custom theme mine") and contains("pick a stock theme")))'
    # Dawn from omarchy theme install stays yours. Deck checks it but never selects or removes it.
    rm -r "$HOME/.local/state/starbay-deck"
    echo starship-dawn >"$name"
    mv "$HOME/.config/omarchy/themes/starship-dawn/backgrounds" "$HOME/"
    run 3 ./check.sh --only dawn
    assert_report 'any(.actions[]; .key=="dawn" and .status=="conflict" and (.effect|contains("setup-wallpapers")))'
    mv "$HOME/backgrounds" "$HOME/.config/omarchy/themes/starship-dawn/"
    run 0 ./check.sh --only dawn
    assert_report '[.actions[] | select(.key=="dawn" or .key=="theme") | .status]==["preserved","present"]'
    echo tokyo-night >"$name"
    run 3 ./install.sh --only dawn --dry-run
    assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.effect|contains("your own copy")))'
}

# Omarchy would list a half-prepared theme. A hard kill must not leave one there.
hidden_staging() (
    fresh "$FUNCNAME"
    source lib/files.sh
    local themes="$HOME/.config/omarchy/themes" state="$HOME/records" work="$HOME/work" scratch='' journal=''
    local -A observed=([dawn]=absent) wanted=([dawn]='') source_file=()
    mkdir "$state" "$work"
    build_asset() { ls -A "$themes" >"$HOME/seen"; mkdir "$2/new"; echo colors >"$2/new/colors.toml"; }
    publish dawn
    [[ ! -s $HOME/seen && -f $themes/starship-dawn/colors.toml && $(ls -A "$themes") == starship-dawn ]]
)

# A blocked choice names the step that leaves it out.
skipped_choice() {
    fresh "$FUNCNAME" mpv
    mkdir -p "$HOME/.config/mpv"
    echo mine >"$HOME/.config/mpv/mpv.conf"
    run 3 "${install[@]}" --dry-run
    assert_report 'any(.actions[]; .key=="mpv_config" and .status=="conflict" and (.effect|contains("Remove mpv from your kit")))'
    : >"$kit/packages.list"
    run 0 "${install[@]}" --dry-run
}

if (( ! $# )); then
    set -- later_edits later_defaults new_defaults interrupted_removal later_theme skipped_choice hidden_staging edit_during_undo edit_during_removal interrupted_record unfinished_record aliased_include package_group personal_include personal_ghostty_include \
        linked_record linked_hooks edited_palette surviving_hook zed_adds_settings
fi
for check in "$@"; do
    ("$check")
    if [[ -e $tmp/skipped ]]; then rm "$tmp/skipped"; else echo "Passed $check."; fi
done
