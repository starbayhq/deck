#!/usr/bin/env bash
# Add a theme to Omarchy's picker without replacing a checkout or selecting it.
set -euo pipefail
umask 077
usage() { echo "Usage: $0 [--json] [--apply] HTTPS_URL_OR_LOCAL_REPOSITORY" >&2; exit 2; }
source "$(dirname -- "$0")/../tools/optional.bash"
"$undo" && usage
repo=${item%/}

# Follow omarchy-theme-install's naming so the normal picker, update and
# removal commands see a regular Git theme. Never turn a clone into a link.
if [[ $repo =~ ^https://[a-zA-Z0-9.-]+/[a-zA-Z0-9._+/-]+$ ]]; then
    protocol=https
elif [[ $repo == /* && -d $repo/.git && ! -L $repo/.git ]]; then
    protocol='file'
else
    usage
fi
name=${repo##*/}
name=${name%.git}
name=${name#omarchy-}
name=${name%-theme}
name=${name,,}
[[ $name =~ ^[a-z0-9][a-z0-9._+-]*$ ]] || usage
parent="$HOME/.config/omarchy/themes"
target="$parent/$name"

usable() {
    local file
    [[ -s $1/colors.toml && -f $1/colors.toml && ! -L $1/colors.toml &&
       -d $1/backgrounds && ! -L $1/backgrounds ]] || return 1
    # Omarchy 4.6.1 falls back to a top-level wallpaper for a missing
    # preview. A tracked README or an empty placeholder isn't a wallpaper.
    for file in "$1"/backgrounds/*; do
        [[ -f $file && -s $file && -r $file && ! -L $file ]] || continue
        case ${file,,} in
            *.jpg|*.jpeg|*.png|*.gif|*.bmp|*.webp|*.mp4|*.m4v|*.mov|*.webm|*.mkv|*.avi) return 0 ;;
        esac
    done
    return 1
}

[[ $HOME == /* && $(realpath -m -- "$parent") == "$parent" ]] ||
    report 3 conflict "Review the linked theme directory."
if [[ -e $target || -L $target ]]; then
    usable "$target" && report 0 preserved "Keep the existing theme. No download, update or activation."
    report 3 conflict "Review the existing path, colors.toml and wallpaper files."
fi
installed=$(omarchy theme list --folders) || report 3 failed "Cannot list Omarchy themes."
if grep -Fxq -- "$name" <<<"$installed" || [[ -d /usr/share/omarchy/themes/$name ]]; then
    report 3 conflict "Keep the theme supplied by Omarchy."
fi
action="Clone the public HTTPS repository"
if [[ $protocol == file ]]; then action="Clone the local repository's committed files"; fi
"$apply" || report 0 pending "$action into $target. Keep the active theme."

# Stage outside the picker and publish only to a still-vacant name. Restrict
# Git to the reviewed transport, including when an insteadOf rule is present.
mkdir -p -- "$parent"
stage=$(mktemp -d -- "${parent%/*}/.deck-theme.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
GIT_ALLOW_PROTOCOL=$protocol GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false \
    git -c credential.helper= -c core.hooksPath=/dev/null clone --no-local -- "$repo" "$stage/new" >&2 ||
    report 3 failed "Clone failed. Check the source or use a local Git checkout."
usable "$stage/new" || report 3 failed "Expected colors.toml and a nonempty image or video file in backgrounds/."
# The native picker can select an empty cover ahead of a good wallpaper.
# Check the staged copy under its final name without touching the live index.
index="$stage/.config/omarchy/themes"
mkdir -p "$index"
ln -s "$stage/new" "$index/$name"
rows=$(HOME="$stage" XDG_CACHE_HOME="$stage/.cache" omarchy-theme-switcher --print-rows) ||
    report 3 failed "Cannot inspect Omarchy's theme picker."
preview=false
while IFS=$'\t' read -r image thumbnail; do
    file=${image##*/}
    if [[ ${file%.*} == "$name" && -f $image && -s $image && -f $thumbnail && -s $thumbnail ]]; then
        preview=true
        break
    fi
done <<<"$rows"
"$preview" || report 3 failed "Check the theme's preview and first wallpaper. Omarchy found no usable preview."
[[ $(realpath -e -- "$parent") == "$parent" ]] &&
    mv -T --update=none-fail -- "$stage/new" "$target" ||
    report 3 conflict "The destination changed. Check the theme directory."
[[ -d $target/.git ]] && omarchy theme list --folders | grep -Fx -- "$name" >/dev/null ||
    report 3 failed "The checkout is in place. Check the Omarchy theme list."
report 0 added "Available in Omarchy's theme picker. The active theme is unchanged."
