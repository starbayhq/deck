#!/usr/bin/env bash
# Try a kit with dotfiles whose folders are links, before and after setup.
set -euo pipefail
cd "$(dirname "$0")/.."
stock=/usr/share/omarchy/config/ghostty/config
colors=/usr/share/omarchy/themes/tokyo-night/colors.toml
for need in "$stock" "$colors" /usr/bin/{ghostty,stow,omazed-generator.sh}; do
    if [[ ! -e $need ]]; then
        echo "SKIP linked folders (requires $need)"
        exit 0
    fi
done

source tests/cli.bash
export PATH="$tmp/bin:/usr/bin"
printf '#!/bin/bash\n[[ $* == -Qq ]] || exit 1\nprintf "%%s\\n" ghostty mpv zed omazed\n' >"$tmp/bin/pacman"
cat >"$tmp/bin/omarchy" <<'SH'
#!/bin/bash
case $* in
    'font current') echo "Test Font" ;;
    'hyprland window transparency') echo transparent ;;
    *) exit 1 ;;
esac
SH
chmod +x "$tmp/bin"/{pacman,omarchy}

# Stow links a whole folder when nothing is there yet, so most of its users have
# linked folders. Reading through one is safe. Writing through it is not.
for app in ghostty mpv zed hypr; do
    export HOME="$tmp/folder $app"
    root=$HOME/stow
    case $app in
        ghostty) file=config text='font-size = 17' ;;
        mpv) file=mpv.conf text='keep-open=no' ;;
        zed) file=settings.json text='{"buffer_font_size":16}' ;;
        hypr) file=bindings.lua text='-- personal keys' ;;
    esac
    folder=$HOME/.config/$app
    mine=$root/$app/.config/$app
    mkdir -p "$HOME/.config" "$mine" "$HOME/kit"
    cp -R flight-kit/. "$HOME/kit/"
    printf '%s\n' --keep-editor --keep-terminal >"$HOME/kit/options.list"
    case $app in
        hypr) : >"$HOME/kit/packages.list" ;;
        zed) printf '%s\n' zed omazed >"$HOME/kit/packages.list" ;;
        *) echo "$app" >"$HOME/kit/packages.list" ;;
    esac
    if [[ $app != hypr ]]; then echo --skip-volume >>"$HOME/kit/options.list"; fi
    echo "$text" >"$mine/$file"
    stow -d "$root" -t "$HOME" "$app"
    [[ -L $folder && ! -L $folder/$file ]]
    install=(./install.sh --flight-kit "$HOME/kit")
    before=$(tar -cf - -C "$HOME" . | sha256sum)
    apply "${install[@]}"
    assert_report '(.applied|not) and .changes==[] and ([.actions[] | select(.key!="packages") | .status] == ["preserved"])'
    run 0 ./check.sh --flight-kit "$HOME/kit"
    run 0 ./install.sh --packages flight-kit/packages.list --dry-run
    [[ $(tar -cf - -C "$HOME" . | sha256sum) == "$before" ]]

    # Approval covers what the file says and where the link leads.
    preview "${install[@]}"
    echo >>"$mine/$file"
    run 4 "${install[@]}" --yes --expect-plan "$id"
    preview "${install[@]}"
    cp -R "$mine" "$HOME/other"
    ln -sfnT "$HOME/other" "$folder"
    run 4 "${install[@]}" --yes --expect-plan "$id"

    # Without that file, setup would have to write into the checkout. Name the
    # link and a way on. A broken link needs a different one.
    rm "$HOME/other/$file"
    run 3 "${install[@]}" --dry-run
    assert_report "any(.actions[]; .status==\"conflict\" and (.effect | startswith(\"~/.config/$app is a link, and Deck won\")
        and (contains(\"Remove $app\") or contains(\"Uncomment --skip-volume\")) and contains(\"--no-folding\")))"
    [[ -z $(ls -A "$HOME/other") ]]
    rmdir "$HOME/other"
    run 3 "${install[@]}" --dry-run
    assert_report "any(.actions[]; .status==\"conflict\" and .effect==\"~/.config/$app is a broken link. Fix or remove it, then preview again.\")"
    [[ -L $folder && ! -e $HOME/.local/state/starbay-flight-kit ]]
done
echo "Linked folders stayed in control, without a write or a stale approval."

# The same when the kit came first. Undo says how to finish, and that works.
export HOME="$tmp/folders later"
theme=$HOME/.local/state/omarchy/current/theme
state=$HOME/.local/state/starbay-flight-kit
mkdir -p "$theme" "$HOME/.config/ghostty" "$HOME/stow" "$HOME/kit"
cp "$colors" "$theme/"
cp "$stock" "$HOME/.config/ghostty/config"
cp -R flight-kit/. "$HOME/kit/"
printf '%s\n' --keep-editor --keep-terminal --skip-volume >"$HOME/kit/options.list"
apply ./install.sh --flight-kit "$HOME/kit"
for app in ghostty mpv zed; do
    mkdir -p "$HOME/stow/$app/.config"
    mv "$HOME/.config/$app" "$HOME/stow/$app/.config/"
done
stow -d "$HOME/stow" -t "$HOME" ghostty mpv zed
[[ -L $HOME/.config/ghostty && -L $HOME/.config/mpv && -L $HOME/.config/zed ]]
before=$(tar -cf - -C "$HOME" stow kit | sha256sum)
run 0 ./check.sh --flight-kit "$HOME/kit"
assert_report '[.actions[] | select(.status=="preserved") | .key] == ["ghostty_config","mpv_config","zed_defaults","zed"]'
apply ./uninstall.sh --flight-kit "$HOME/kit"
assert_report 'all(.actions[] | select(.key!="packages"); .status=="preserved") and
    (["ghostty","mpv","zed"] - [.actions[].effect | capture("~/.config/(?<app>[a-z]+) is your own link now. To finish, move that link aside").app]) == []'
for app in ghostty mpv zed; do mv "$HOME/.config/$app" "$HOME/$app.aside"; done
apply ./uninstall.sh --flight-kit "$HOME/kit"
[[ ! -e $state/flight-kit && $(tar -cf - -C "$HOME" stow kit | sha256sum) == "$before" ]]
rm -r "$HOME/.config/ghostty"
for app in ghostty mpv zed; do mv -T "$HOME/$app.aside" "$HOME/.config/$app"; done
cmp "$HOME/kit/mpv/deck.conf" "$HOME/.config/mpv/deck.conf"
echo "Folders linked after setup, and undo, passed."

# A linked Omarchy folder can hold your own Dawn, but Deck won't add one there.
export HOME="$tmp/linked omarchy"
mkdir -p "$HOME/.config" "$HOME/dotfiles/omarchy"
ln -s ../dotfiles/omarchy "$HOME/.config/omarchy"
run 3 ./install.sh --only dawn --dry-run
assert_report 'any(.actions[]; .key=="dawn" and .status=="conflict" and (.effect|startswith("~/.config/omarchy is a link, and Deck won")))'
[[ -z $(ls -A "$HOME/dotfiles/omarchy") ]]
mkdir -p "$HOME/dotfiles/omarchy/themes/starship-dawn/backgrounds"
cp "$colors" "$HOME/dotfiles/omarchy/themes/starship-dawn/"
run 3 ./install.sh --only dawn --dry-run
assert_report 'any(.actions[]; .key=="dawn" and .status=="preserved")'
echo "A linked Omarchy folder passed."
