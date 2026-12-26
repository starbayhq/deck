#!/usr/bin/env bash
# Offline by default. Pass --online or the reviewed tarball for the native preview.
set -euo pipefail
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
prepare="$repo/themes/prepare-dawn.sh"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data"
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE

expect_refusal() {
    local message=$1
    shift
    if "$prepare" "$@" >"$tmp/out" 2>"$tmp/error" || [[ -s $tmp/out ]] ||
        ! grep -Fq "$message" "$tmp/error"; then
        cat "$tmp/error" >&2
        echo "Expected a refusal containing '$message'." >&2
        exit 1
    fi
}

parent="$tmp/theme trial"
dawn="$parent/starship-dawn"
mkdir -p "$dawn/.git" "$dawn/backgrounds"
echo personal >"$dawn/backgrounds/1-flight14-dawn.webp"
expect_refusal untouched "$parent" "$tmp/missing"
[[ -d $dawn/.git && $(<"$dawn/backgrounds/1-flight14-dawn.webp") == personal ]]
mv "$dawn" "$tmp/existing"
ln -s "$tmp/existing" "$dawn"
expect_refusal untouched "$parent" "$tmp/missing"
[[ $(readlink "$dawn") == "$tmp/existing" ]]
mv "$tmp/existing" "$tmp/moved"
expect_refusal untouched "$parent" "$tmp/missing"
[[ -L $dawn && ! -e $dawn ]]
unlink "$dawn"
ln -s "$parent" "$tmp/link"
expect_refusal 'not a link' "$tmp/link/" "$tmp/missing"
echo damaged >"$tmp/archive"
expect_refusal 'does not match' "$parent" "$tmp/archive"
mkdir "$tmp/bin"
printf '#!/bin/bash\nexit 6\n' >"$tmp/bin/curl"
chmod +x "$tmp/bin/curl"
PATH="$tmp/bin:$PATH" expect_refusal 'Could not download dawn' "$parent"
[[ -z $(ls -A "$parent") ]]
echo "Existing themes, personal wallpaper, links and archive checks passed."

if (( $# == 0 )); then
    echo "SKIP native Dawn preview (pass --online or DAWN.tar.gz)"
    exit 0
fi
if [[ $1 == --online ]]; then
    shift
    # Check the other collection shown on Deck’s site without installing it.
    source "$repo/lib/archives.sh"
    stop() { echo "$2" >&2; exit "$1"; }
    mkdir "$tmp/afterglow"
    prepare_archive afterglow "$tmp/afterglow"
    (cd "$tmp/afterglow/new" && python3 -B .artwork/check-artwork.py)
fi
[[ $("$prepare" "$parent" "$@") == "$dawn" ]]
(cd "$dawn" && python3 -B .artwork/check-artwork.py)
stock=/usr/share/omarchy/themes
names=(01-first-light.webp 02-cloudbreak.webp 03-first-orbit.webp
       1-flight14-dawn.webp 5-tree-tops.webp 6-kanagawa.jpg)
backgrounds="$dawn/backgrounds"
files=("$backgrounds"/*)
intros=("$backgrounds"/intros/*)
# Only the six stills belong in the picker. Their intros live one level down.
(( ${#files[@]} == ${#names[@]} + 1 && ${#intros[@]} == 2 ))
[[ -d $backgrounds/intros && ! -L $backgrounds/intros ]]
resolver=/usr/share/omarchy/bin/omarchy-theme-bg-boot-intro
if [[ ! -x $resolver ]]; then echo "SKIP native intro matching (Omarchy helper unavailable)"; fi
for i in "${!names[@]}"; do
    [[ ${files[i]##*/} == "${names[i]}" ]]
    read -r width height < <(magick identify -ping -format '%w %h\n' "${files[i]}")
    (( width >= 1920 && height >= 1080 ))
    if (( i < 3 )); then (( width == 7680 && height == 4320 )); fi

    expected=''
    if (( i < 2 )); then
        expected="$backgrounds/intros/${names[i]%.*}.mp4"
        [[ -f $expected && ! -L $expected ]]
        ffprobe -v error -show_streams -of json "$expected" | jq -e '
            (.streams | length) == 1 and (.streams[0] |
                .codec_name == "h264" and .width == 3840 and .height == 2160 and
                .avg_frame_rate == "30/1" and (.duration | tonumber) == 5)
        ' >/dev/null
    fi
    if [[ -x $resolver ]]; then
        actual=$("$resolver" --resolve-only "${files[i]}")
        [[ $actual == "$expected" ]]
    fi
done
cmp "$stock/starship/backgrounds/2-flight14-dawn.webp" "$dawn/backgrounds/1-flight14-dawn.webp"
cmp "$stock/everforest/backgrounds/1-tree-tops.webp" "$dawn/backgrounds/5-tree-tops.webp"
cmp "$stock/kanagawa/backgrounds/1-kanagawa.jpg" "$dawn/backgrounds/6-kanagawa.jpg"
[[ $(magick identify -ping -format '%m %wx%h' "$dawn/preview.png") == 'PNG 1920x1080' ]]
jq -e '.type == "dark" and .semanticHighlighting' "$dawn/vscode-theme.json" >/dev/null
# Omarchy gives each image 30 seconds. On an ARM notebook a full-size one took 35.
small="$tmp/small/starship-dawn"
mkdir "$tmp/small"
cp -R "$dawn" "$small"
magick mogrify -resize '1920x1080^' "$small"/backgrounds/*.{webp,jpg}
OMARCHY_PATH=/usr/share/omarchy omarchy agent look theme "$small" --out "$tmp/preview.png" | tee "$tmp/report"
grep -Fxq 'problems: none' "$tmp/report"
[[ -s $tmp/preview.png ]]
echo "Dawn wallpaper order, two silent intros and native preview passed."
