#!/usr/bin/env bash
# Exercise both installation orders with a synthetic personal repository.
set -euo pipefail
cd "$(dirname "$0")/.."
stock=/usr/share/omarchy/config/ghostty/config
if [[ ! -f $stock ]] || ! command -v ghostty >/dev/null || ! command -v stow >/dev/null; then
    echo "SKIP personalization (requires Omarchy's Ghostty config, Ghostty and GNU Stow)"
    exit 0
fi

source tests/cli.bash
export PATH="$tmp/bin:/usr/bin"
dir=$HOME/.config/ghostty
user=$tmp/flight-kit/ghostty/.config/ghostty/config.user
state=$HOME/.local/state/starbay-deck
mkdir -p "$dir" "${user%/*}"
printf '#!/bin/bash\n[[ $* == -Qq ]] || exit 1\necho ghostty\necho mpv\necho zed\necho omazed\n' >"$tmp/bin/pacman"
chmod +x "$tmp/bin/pacman"

install=(./install.sh --only ghostty --keep-terminal)
size() {
    ghostty +show-config --changes-only=false | grep -Fx "font-size = $1" >/dev/null
    [[ -L $dir/config.user && $dir/config.user -ef $user ]]
}
link_user() {
    stow --no-folding -d "$tmp/flight-kit" -t "$HOME" ghostty
}

# Exercise the terminal prompt and the corresponding agent checks in isolation.
(
    export HOME="$tmp/new user" SHELL=/bin/bash NO_COLOR=1
    export kit="$HOME/my kit"
    mkdir -p "$HOME/.config/ghostty" "$kit"
    cp "$stock" "$HOME/.config/ghostty/config"
    cp -R flight-kit/. "$kit/"
    echo ghostty >"$kit/packages.list"
    printf '%s\n' --keep-terminal --skip-volume >"$kit/options.list"
    check=(./check.sh --flight-kit "$kit")
    guided() {
        printf '%s\n' "$1" | script -qec './install.sh --flight-kit "$kit"' /dev/null >"$tmp/screen"
    }
    absent() {
        if grep -E "$1" "$tmp/screen" >&2; then exit 1; fi
    }
    guided n
    [[ ! -e $HOME/.config/ghostty/deck.conf ]]
    absent 'Make it yours'
    grep -q 'Nothing changed' "$tmp/screen"
    guided yes
    grep -Fq "omarchy launch editor $(printf %q "$kit/ghostty/deck.conf")" "$tmp/screen"
    grep -q 'font-size = 14' "$tmp/screen"
    absent 'Super\+Enter|Default terminal|Install with sudo'
    guided y
    absent 'Make it yours|Apply these changes'
    for pt in 12 14 12; do
        sed -i "s/^font-size = .*/font-size = $pt/" "$kit/ghostty/deck.conf"
        run 0 "${check[@]}"
        jq -e --argjson pt "$pt" '.ghostty_font_size==$pt and .changes==[]' "$tmp/result" >/dev/null
    done
    printf 'y\n' | script -qec './uninstall.sh --flight-kit "$kit"' /dev/null >"$tmp/screen"
    grep -q 'Undone and verified' "$tmp/screen"
    absent 'preserved|Kept'
    echo 'font-size = 17' >"$HOME/.config/ghostty/config.user"
    guided y
    grep -q '17 pt in your settings' "$tmp/screen"
    absent 'Make it yours'
    run 0 "${check[@]}"
    assert_report '.ghostty_font_size==17 and any(.actions[]; .key=="ghostty_user" and .status=="preserved")'
)
echo "Guided setup, first edit, undo and personal override passed."

# A personal terminal list can select Ghostty without matching Deck's bytes.
(
    export HOME="$tmp/terminal user"
    export PATH="$HOME/bin:$PATH"
    kit="$HOME/my kit"
    list=$HOME/.config/xdg-terminals.list
    override=$HOME/.config/hyprland-xdg-terminals.list
    record=$HOME/.local/state/starbay-flight-kit/terminal
    mkdir -p "$HOME/bin" "$HOME/.config/ghostty" "$kit"
    cp "$stock" "$HOME/.config/ghostty/config"
    cp -R flight-kit/. "$kit/"
    echo ghostty >"$kit/packages.list"
    echo --skip-volume >"$kit/options.list"
    install=(./install.sh --flight-kit "$kit")
    cat >"$HOME/bin/omarchy" <<'SH'
#!/bin/bash
touch "$HOME/queried"
[[ $* == "default terminal" && -n $XDG_CACHE_HOME && $XDG_CACHE_HOME != "$HOME/.cache" ]] || exit 1
echo "${TEST_TERMINAL-ghostty}"
exit "${TEST_STATUS:-0}"
SH
    chmod +x "$HOME/bin/omarchy"
    printf '%s\n' '# My preference' com.mitchellh.ghostty.desktop foot.desktop >"$list"
    preview "${install[@]}"
    assert_report 'any(.actions[]; .key=="terminal" and .status=="preserved")'
    echo '# Still mine' >>"$list"
    run 4 "${install[@]}" --yes --expect-plan "$id"
    run 3 env TEST_TERMINAL=foot "${install[@]}" --dry-run
    run 3 env TEST_TERMINAL= "${install[@]}" --dry-run
    run 3 env TEST_STATUS=1 "${install[@]}" --dry-run
    cp "$list" "$tmp/original"
    apply "${install[@]}"
    [[ ! -e $record ]]
    run 0 ./check.sh --flight-kit "$kit"
    apply ./uninstall.sh --flight-kit "$kit"
    cmp "$tmp/original" "$list"

    # Never ask the resolver to inspect a linked or competing preference.
    rm "$HOME/queried"
    touch "$override"
    run 3 "${install[@]}" --dry-run
    rm "$override"
    ln -s missing "$override"
    run 3 "${install[@]}" --dry-run
    rm "$override" "$list"
    ln -s "$tmp/original" "$list"
    run 3 "${install[@]}" --dry-run
    rm "$tmp/original"
    run 3 "${install[@]}" --dry-run
    [[ ! -e $HOME/queried ]]

    # A previously installed file still has to match Deck's recovery record.
    unlink "$list"
    apply "${install[@]}"
    [[ -f $record/done ]]
    run 3 env TEST_TERMINAL=foot ./check.sh --flight-kit "$kit"
    echo '# Local edit' >>"$list"
    run 0 env TEST_TERMINAL=foot ./check.sh --flight-kit "$kit"
    assert_report 'any(.actions[]; .key=="terminal" and .status=="preserved")'
    if TEST_TERMINAL=foot ./check.sh --flight-kit "$kit" | grep -q 'Open Ghostty'; then exit 1; fi
)
echo "Personal terminal preferences, stale approval, ownership and undo passed."

# Flight Kit first. A private choice already satisfies the recommendation.
cp "$stock" "$dir/config"
printf '\n# My own settings\nconfig-file = ?"config.user"\n' >>"$dir/config"
chmod 640 "$dir/config"
cp -p "$dir/config" "$tmp/personal"
echo 'font-size = 12' >"$user"
link_user
apply "${install[@]}"
assert_report '(.applied | not) and any(.actions[]; .key=="ghostty" and .status=="preserved" and
    (.target|endswith("/config.user")) and (has("source")|not))'
[[ ! -e $state && ! -e $dir/deck.conf ]]
size 12
echo 'font-size = 14' >"$user"
run 0 ./check.sh --only ghostty --keep-terminal
apply ./uninstall.sh
cmp "$tmp/personal" "$dir/config"
size 14

# Omarchy + one include is safe. A file with other directives or a duplicate
# include is yours. Setup leaves it alone and adds nothing beside it.
for extra in 'font-size = 17' 'config-file = ?"config.user"' 'config-file = "other"'; do
    printf '%s\n' "$extra" >>"$dir/config"
    cp "$dir/config" "$tmp/edited"
    apply "${install[@]}"
    assert_report '(.applied|not) and any(.actions[]; .key=="ghostty_config" and .status=="preserved")'
    cmp "$tmp/edited" "$dir/config"
    [[ ! -e $state && ! -e $dir/deck.conf ]]
    cp "$tmp/personal" "$dir/config"
done

# With no personal size, add a default before the original include.
echo 'cursor-style = block' >"$user"
apply "${install[@]}"
size 12
[[ $(grep -Fc 'config-file = ?"config.user"' "$dir/config") == 1 ]]
echo 'font-size = 15' >>"$user"
size 15
apply "${install[@]}"
assert_report '.applied == false'
apply ./uninstall.sh
cmp "$tmp/personal" "$dir/config"
[[ $(stat -c %a "$dir/config") == 640 ]]
size 15

# Review cannot silently activate a newly linked or retargeted file.
unlink "$dir/config.user"
cp "$stock" "$dir/config"
preview "${install[@]}"
link_user
run 4 "${install[@]}" --yes --expect-plan "$id"
preview "${install[@]}"
cp "$user" "$tmp/other"
ln -sfn "$tmp/other" "$dir/config.user"
run 4 "${install[@]}" --yes --expect-plan "$id"
unlink "$dir/config.user"
link_user
apply "${install[@]}"
size 15
apply ./uninstall.sh
cmp "$stock" "$dir/config"
[[ $dir/config.user -ef $user ]]

# Deck first. A later personal edit must stay active after removal.
unlink "$dir/config.user"
apply "${install[@]}"
preview ./uninstall.sh
link_user
run 4 ./uninstall.sh --yes --expect-plan "$id"
run 0 ./check.sh
size 15
# Simulate losing the process between publishing the personal config
# and clearing its recovery record. A fresh undo can finish the job.
cat >"$tmp/bin/mv" <<'SH'
#!/usr/bin/env bash
/usr/bin/mv "$@" || exit $?
if [[ ${!#} == "$HOME/.config/ghostty/config" ]]; then exit 73; fi
SH
chmod +x "$tmp/bin/mv"
preview ./uninstall.sh
run 73 ./uninstall.sh --yes --expect-plan "$id"
rm "$tmp/bin/mv"
size 15
apply ./uninstall.sh
[[ ! -e $dir/deck.conf && ! -d $state/ghostty_config ]]
size 15
apply "${install[@]}"
assert_report '.applied == false'
echo "Ghostty personal settings passed in both orders, including edit, stale approval and undo."

# A linked main mpv config owns all playback preferences. Never run its
# scripts, copy its contents to the review or silently adopt a new link.
player=$HOME/.config/mpv
media=$tmp/flight-kit/mpv/.config/mpv
mkdir -p "$player" "$media"
printf 'keep-open=no\n# personal-marker\n' >"$media/mpv.conf"
stow --no-folding -d "$tmp/flight-kit" -t "$HOME" mpv
install=(./install.sh --only mpv)
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="mpv_config" and .status=="preserved")'
if grep -Fq personal-marker "$tmp/result"; then exit 1; fi
echo 'autofit-larger=65%x65%' >>"$media/mpv.conf"
run 4 "${install[@]}" --yes --expect-plan "$id"
apply "${install[@]}"
[[ ! -e $player/deck.conf && $player/mpv.conf -ef $media/mpv.conf ]]
mv "$media/mpv.conf" "$tmp/saved"
run 3 "${install[@]}" --dry-run
[[ -L $player/mpv.conf ]]
mv "$tmp/saved" "$media/mpv.conf"
apply ./uninstall.sh
[[ $player/mpv.conf -ef $media/mpv.conf ]]

# Move Deck's include into a personal checkout. Preserve the fragment
# that the linked file still needs, even when the rest of Deck is undone.
stow --no-folding -D -d "$tmp/flight-kit" -t "$HOME" mpv
apply "${install[@]}"
mv "$player/mpv.conf" "$media/mpv.conf"
echo 'keep-open=no' >>"$media/mpv.conf"
stow --no-folding -d "$tmp/flight-kit" -t "$HOME" mpv
run 0 ./check.sh
apply ./uninstall.sh
[[ $player/mpv.conf -ef $media/mpv.conf ]]
cmp flight-kit/mpv/deck.conf "$player/deck.conf"
echo "mpv ownership, stale approvals and linked includes passed."

colors=/usr/share/omarchy/themes/tokyo-night/colors.toml
if [[ ! -x /usr/bin/omazed-generator.sh || ! -f $colors ]]; then
    echo "SKIP Zed personalization (requires Omazed and Tokyo Night)"
    exit 0
fi
cat >"$tmp/bin/omarchy" <<'SH'
#!/bin/bash
case $* in
    'font current') echo "Test Font" ;;
    'hyprland window transparency') echo "${TEST_TRANSPARENCY:-transparent}" ;;
    *) exit 1 ;;
esac
SH
chmod +x "$tmp/bin/omarchy"
export HOME="$tmp/editor home"
theme=$HOME/.local/state/omarchy/current/theme
zed=$HOME/.config/zed
editor=$tmp/flight-kit/zed/.config/zed
mkdir -p "$theme" "$zed" "$editor"
cp "$colors" "$theme/"
install=(./install.sh --only zed --keep-editor)
global=$editor/global_settings.json
echo '{"diff_view_style":"split","personal-marker":true}' >"$global"
stow --no-folding -d "$tmp/flight-kit" -t "$HOME" zed
apply "${install[@]}"
jq -e 'keys==["buffer_font_family","theme"] and .theme=="Omazed"' "$zed/settings.json" >/dev/null
if grep -Fq personal-marker "$tmp/result"; then exit 1; fi
echo '{"project_panel":{"dock":"right"}}' >"$global"
run 0 ./check.sh
apply "${install[@]}"
assert_report '.applied == false'
apply ./uninstall.sh
[[ ! -e $zed/settings.json && $zed/global_settings.json -ef $global ]]
echo '{"theme":"Personal"}' >"$global"
run 3 "${install[@]}" --dry-run
[[ ! -e $zed/settings.json ]]
echo '{"buffer_font_size":16}' >"$zed/settings.json"
apply "${install[@]}"
assert_report '.applied == false'
grep -Fxq '{"buffer_font_size":16}' "$zed/settings.json"
rm "$zed/settings.json"
stow --no-folding -D -d "$tmp/flight-kit" -t "$HOME" zed

# A fresh installation uses the native global and local files separately.
cp /usr/share/omarchy/themes/catppuccin-latte/colors.toml "$theme/"
preview "${install[@]}"
TEST_TRANSPARENCY=glassy run 4 "${install[@]}" --yes --expect-plan "$id"
TEST_TRANSPARENCY=glassy apply "${install[@]}"
jq -e '.themes[0] | .appearance=="light" and .style["background.appearance"]=="blurred"' \
    "$zed/themes/omazed.json" >/dev/null
cmp flight-kit/zed/settings.json "$zed/global_settings.json"
echo '{"diff_view_style":"split"}' >"$zed/global_settings.json"
run 0 ./check.sh
assert_report 'any(.actions[]; .key=="zed_defaults" and .status=="preserved")'
mv "$zed/global_settings.json" "$global"
stow --no-folding -d "$tmp/flight-kit" -t "$HOME" zed
run 0 ./check.sh
apply ./uninstall.sh
[[ -L $zed/global_settings.json && ! -e $zed/settings.json ]]
jq -e '.diff_view_style=="split"' "$global" >/dev/null
echo "Zed global and local preferences passed in both installation orders."

# Exercise the same create, customize, preview and verify sequence an agent
# uses. Both app files and the package list belong to the copy.
export HOME="$tmp/agent home"
theme=$HOME/.local/state/omarchy/current/theme
mkdir -p "$theme" "$HOME/.config/ghostty"
cp "$colors" "$theme/"
cp "$stock" "$HOME/.config/ghostty/config"
mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
[[ -s $HOME/flight-kit/AGENTS.md ]]
sed -i 's/font-size = 12/font-size = 14/' "$HOME/flight-kit/ghostty/deck.conf"
sed -i 's/"left"/"right"/' "$HOME/flight-kit/zed/settings.json"
echo tree >>"$HOME/flight-kit/packages.list"
echo 'echo tree' >>"$tmp/bin/pacman"
printf '%s\n' --keep-editor --keep-terminal --skip-volume >"$HOME/flight-kit/options.list"
apply ./install.sh --flight-kit "$HOME/flight-kit"
assert_report '([.actions[] | select(.source) | .key] | sort) == ["ghostty","mpv","zed_defaults"]
    and all(.actions[]; .key!="terminal" and .key!="editor" and .key!="keys")
    and any(.actions[]; .key=="packages" and (.effect|contains("tree")))'
ghostty +show-config --changes-only=false | grep -Fx 'font-size = 14' >/dev/null
jq -e '.project_panel.dock=="right"' "$HOME/.config/zed/global_settings.json" >/dev/null
sed -i 's/font-size = 14/font-size = 16/' "$HOME/flight-kit/ghostty/deck.conf"
ghostty +show-config --changes-only=false | grep -Fx 'font-size = 16' >/dev/null
run 0 ./check.sh --flight-kit "$HOME/flight-kit"

# Zed can add local preferences when saving from the app. Keep them, and
# continue checking the kit link and the generated palette independently.
local_settings=$HOME/.config/zed/settings.json
cp -p "$local_settings" "$tmp/initial-settings"
jq '.buffer_font_size = 16' "$tmp/initial-settings" >"$local_settings"
apply ./install.sh --flight-kit "$HOME/flight-kit"
assert_report '(.applied|not) and any(.actions[]; .key=="zed" and .status=="preserved")
    and any(.actions[]; .key=="zed_defaults" and .source)'
preview ./uninstall.sh --flight-kit "$HOME/flight-kit"
assert_report 'all(.actions[] | select(.key=="hook" or .key=="zed"); .status=="pending")'
jq -e '.buffer_font_size==16' "$local_settings" >/dev/null
mv "$tmp/initial-settings" "$local_settings"

# A new native palette follows a theme switch. A manual change must survive.
palette=$HOME/.config/zed/themes/omazed.json
cp /usr/share/omarchy/themes/everforest/colors.toml "$theme/"
/usr/bin/omazed-generator.sh "$theme/colors.toml" "${palette%/*}" /usr/bin/omazed-theme.tpl dark >/dev/null
run 0 ./check.sh --flight-kit "$HOME/flight-kit"
cp /usr/share/omarchy/themes/catppuccin-latte/colors.toml "$theme/"
export TEST_TRANSPARENCY=glassy
/usr/bin/omazed-generator.sh "$theme/colors.toml" "${palette%/*}" /usr/bin/omazed-theme.tpl light blurred >/dev/null
run 0 ./check.sh --flight-kit "$HOME/flight-kit"
cp -p "$palette" "$tmp/generated"

# Dawn's own journal is separate, but activating and undoing it both run
# the kit's palette hook. Neither preview may approve an overwrite.
export HYPRLAND_INSTANCE_SIGNATURE=synthetic
echo catppuccin-latte >"${theme%/*}/theme.name"
preview ./install.sh
echo ' ' >>"$palette"
run 3 ./install.sh --dry-run
assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.target|endswith("/omazed.json")))'
state=$HOME/.local/state/starbay-deck
mkdir -m 700 "$state" "$state/theme"
echo catppuccin-latte >"$state/theme/previous"
echo starship-dawn >"${theme%/*}/theme.name"
run 3 ./uninstall.sh --dry-run
assert_report 'any(.actions[]; .key=="theme" and .status=="conflict" and (.target|endswith("/omazed.json")))'
unset HYPRLAND_INSTANCE_SIGNATURE
preview ./uninstall.sh --flight-kit "$HOME/flight-kit"
assert_report 'any(.actions[]; .key=="palette" and .status=="preserved")'
mv "$tmp/generated" "$palette"
HYPRLAND_INSTANCE_SIGNATURE=synthetic preview ./uninstall.sh
apply ./uninstall.sh --flight-kit "$HOME/flight-kit"
unset TEST_TRANSPARENCY
[[ ! -e $palette && ! -L $HOME/.config/ghostty/deck.conf ]]
grep -Fxq 'font-size = 16' "$HOME/flight-kit/ghostty/deck.conf"
echo "Agent customization, theme changes and edit preservation passed."

# Existing owner setups need neither the sample files nor the theme hook.
export HOME="$tmp/owner home"
mkdir -p "$HOME"/{.config/{ghostty,zed},kit}
printf '%s\n' --keep-editor --keep-terminal --skip-volume >"$HOME/kit/options.list"
printf '%s\n' ghostty zed omazed >"$HOME/kit/packages.list"
echo 'font-size = 17' >"$tmp/personal-terminal"
ln -s "$tmp/personal-terminal" "$HOME/.config/ghostty/config"
echo '{"buffer_font_size":15}' >"$HOME/.config/zed/settings.json"
install=(./install.sh --flight-kit "$HOME/kit")
apply "${install[@]}"
assert_report '(.applied|not) and [.actions[]|select(.status=="preserved")|.key]==["ghostty_config","zed"]
    and all(.actions[]; has("source")|not)'
[[ ! -e $HOME/.local/state/starbay-flight-kit && ! -e $HOME/.config/zed/global_settings.json ]]
preview "${install[@]}"
echo 'font-size = 18' >"$tmp/personal-terminal"
run 4 "${install[@]}" --yes --expect-plan "$id"
mv "$tmp/personal-terminal" "$tmp/elsewhere"
run 3 "${install[@]}" --dry-run
[[ -L $HOME/.config/ghostty/config ]]
echo "Linked Ghostty and local-only Zed ownership passed."

# Someone who already uses Omazed can move settings.json aside, as the preview
# suggests. The palette and hook it wrote stay theirs through setup and undo.
export HOME="$tmp/omazed home"
theme=$HOME/.local/state/omarchy/current/theme
zed=$HOME/.config/zed
palette=$zed/themes/omazed.json
hook=$HOME/.config/omarchy/hooks/theme-set.d/omazed
mkdir -p "$theme" "${palette%/*}" "${hook%/*}" "$HOME/kit/zed"
cp "$colors" "$theme/"
cp flight-kit/zed/settings.json "$HOME/kit/zed/"
printf '%s\n' --keep-editor --keep-terminal --skip-volume >"$HOME/kit/options.list"
printf '%s\n' zed omazed >"$HOME/kit/packages.list"
/usr/bin/omazed-generator.sh "$theme/colors.toml" "${palette%/*}" /usr/bin/omazed-theme.tpl dark >/dev/null
printf '#!/bin/bash\nomazed set "$1"\n' >"$hook"
chmod 755 "$hook"
cp -p "$palette" "$tmp/generated"
install=(./install.sh --flight-kit "$HOME/kit")
preview "${install[@]}"
assert_report '[.actions[] | select(.key=="palette" or .key=="hook") | .status] == ["present","present"]'
# The hook rewrites an older palette. Without one, an edit could be lost later.
echo ' ' >>"$palette"
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="palette" and .status=="preserved")'
mv "$hook" "$tmp/hook"
run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key=="palette" and .status=="conflict" and (.effect|contains("Move this file aside")))'
echo '# personal hook' >"$hook"
run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key=="hook" and .status=="conflict" and (.effect|contains("Remove zed and omazed")))'
mv "$tmp/hook" "$hook"
mv "$tmp/generated" "$palette"
apply "${install[@]}"
run 0 ./check.sh --flight-kit "$HOME/kit"
[[ -L $zed/global_settings.json && -f $zed/settings.json ]]
apply ./uninstall.sh --flight-kit "$HOME/kit"
[[ -f $palette && -x $hook && ! -e $zed/settings.json && ! -L $zed/global_settings.json ]]
echo "Existing Omazed setup passed."

# Exercise a copied kit alongside file-level Stow links in both orders.
for order in stow-first kit-first; do
    export HOME="$tmp/$order"
    dir=$HOME/.config/ghostty
    player=$HOME/.config/mpv
    zed=$HOME/.config/zed
    state=$HOME/.local/state/starbay-flight-kit
    root=$HOME/stow
    links=(stow --no-folding -d "$root" -t "$HOME")
    user=$root/ghostty/.config/ghostty/config.user
    media=$root/mpv/.config/mpv/mpv.conf
    global=$root/zed/.config/zed/global_settings.json
    bindings=$root/hypr/.config/hypr/bindings.lua
    mkdir -p "$dir" "${user%/*}" "${media%/*}" "${global%/*}" "${bindings%/*}"
    echo 'font-size = 15' >"$user"
    echo 'keep-open=no' >"$media"
    echo '{"diff_view_style":"split"}' >"$global"
    echo '-- personal keys' >"$bindings"

    if [[ $order == kit-first ]]; then
        theme=$HOME/.local/state/omarchy/current/theme
        mkdir -p "$theme"
        cp "$colors" "$theme/"
        cp "$stock" "$dir/config"
        first=$HOME/first
        mkdir "$first" && cp -R flight-kit/. "$first/"
        printf '%s\n' --keep-editor --keep-terminal --skip-volume >"$first/options.list"
        apply ./install.sh --flight-kit "$first"
        [[ -L $dir/deck.conf && -L $player/deck.conf && -L $zed/global_settings.json ]]
        "${links[@]}" ghostty
        run 0 ./check.sh --flight-kit "$first"
        assert_report 'any(.actions[]; .key=="ghostty_user" and .status=="preserved")'
        size 15

        # Disconnect before handing the overlapping paths to Stow.
        apply ./uninstall.sh --flight-kit "$first"
        for path in "$dir/deck.conf" "$player/deck.conf" "$player/mpv.conf" \
            "$zed/global_settings.json" "$zed/settings.json" "$state/flight-kit"; do
            [[ ! -e $path && ! -L $path ]]
        done
        size 15
    else
        cp "$tmp/personal" "$dir/config"
        "${links[@]}" ghostty
    fi

    "${links[@]}" mpv zed hypr
    echo '{"buffer_font_size":16}' >"$zed/settings.json"
    kit=$HOME/flight-kit
    mkdir "$kit" && cp -R flight-kit/. "$kit/"
    # Inspect the linked bindings while keeping both launchers.
    printf '%s\n' --keep-editor --keep-terminal >"$kit/options.list"
    install=(./install.sh --flight-kit "$kit")
    before=$(tar -cf - -C "$HOME" .config stow flight-kit | sha256sum)
    apply "${install[@]}"
    [[ $(tar -cf - -C "$HOME" .config stow flight-kit | sha256sum) == "$before" ]]
    assert_report '(.applied|not) and .changes==[] and
        ([.actions[] | select(.status=="preserved") | .key] | sort) ==
        ["ghostty","keys","mpv_config","zed","zed_defaults"]'
    for input in "$user" "$media" "$global" "$zed/settings.json" "$bindings"; do
        preview "${install[@]}"
        echo >>"$input"
        run 4 "${install[@]}" --yes --expect-plan "$id"
        assert_report '.status=="stale"'
    done
    echo 'font-size = 17' >"$user"
    run 0 ./check.sh --flight-kit "$kit"
    apply "${install[@]}"
    assert_report '(.applied|not) and .changes==[]'
    size 17
    [[ $player/mpv.conf -ef $media && $zed/global_settings.json -ef $global ]]
    [[ $HOME/.config/hypr/bindings.lua -ef $bindings ]]
    [[ ! -e $state/flight-kit && ! -e $dir/deck.conf && ! -e $player/deck.conf ]]
    if [[ $order == stow-first ]]; then [[ ! -e $state ]]; fi
done
echo "Copied kit and Stow passed in both orders, including personal edits and handoff to a second copy."
