#!/usr/bin/env bash
# One optional Omarchy launcher. Only the local launcher needs its URL.
set +x
set -euo pipefail
umask 077
cd -P -- "$(dirname -- "$0")/.."
source lib/files.sh

usage() { echo "Usage: tools/webapp.sh [--json] [--undo] [--apply] NAME" >&2; exit 2; }
source tools/optional.bash
name=$item
pattern="^[[:alnum:]][[:alnum:] ._+'-]*$"
[[ $name =~ $pattern && $name != *' ' ]] || usage
apps="$HOME/.local/share/applications"
target="$apps/$name.desktop"
state="$HOME/.local/state/starbay-webapps"
record="$state/$name.sha256"

conflict() { report 3 conflict "$1"; }

[[ $HOME == /* && -d $HOME && -O $HOME && $(realpath -e -- "$HOME") == "$HOME" ]] ||
    conflict "Use an absolute, unlinked home directory."
if "$apply"; then
    exec 9<"$HOME"
    flock -n 9 || conflict "Another setup is in progress."
fi
safe_path "$target" && safe_path "$record" || conflict "Keep existing links. Review the launcher and state paths."
for file in "$target" "$record"; do
    if [[ -e $file && ( ! -f $file || ! -O $file || ! -r $file || $(stat -c %h -- "$file") != 1 ) ]]; then
        conflict "Review the linked or non-regular file."
    fi
done

if [[ -f $record ]]; then
    expected=$(<"$record")
    [[ $expected =~ ^[a-f0-9]{64}$ ]] || conflict "Review the saved launcher checksum."
    if [[ -f $target ]]; then
        [[ $(fingerprint "$target") == "$expected" ]] || conflict "The launcher changed. Keep the later edits."
        "$undo" || report 0 present "Verified the launcher. No changes."
    else
        "$undo" || conflict "The launcher is missing. Preview undo to clear its record."
    fi
    "$apply" || report 0 pending "Remove only this unchanged launcher and its checksum. Keep icons and browser data."
    # Native webapp removal also deletes same-named icons that may predate us.
    if [[ -e $target || -L $target ]]; then
        [[ $(fingerprint "$target") == "$expected" ]] || conflict "The launcher changed during undo."
        rm -- "$target"
    fi
    rm -- "$record"
    report 0 removed "Cleared the launcher and its checksum."
fi
[[ ! -e $target ]] || report 0 preserved "An existing launcher owns this name. Leave it untouched."
"$undo" && report 0 absent "No saved change."
[[ ${XDG_DATA_HOME:-$HOME/.local/share} == "$HOME/.local/share" ]] ||
    conflict "Omarchy creates launchers under ~/.local/share. Review your data directory."
IFS=: read -ra search <<<"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for root in "${search[@]}"; do
    if [[ $root == /* && -e "$root/applications/$name.desktop" ]]; then
        conflict "This name would hide an installed application. Choose another."
    fi
done
command -v omarchy >/dev/null && command -v desktop-file-validate >/dev/null ||
    report 3 failed "Check that Omarchy and desktop-file-utils are installed."
"$apply" || report 0 pending "Create a private launcher with the user-home icon. Supply the URL locally on apply. No site request."

# Read a single address without echoing it or accepting it as a CLI option.
unset url
if [[ -t 0 ]]; then
    IFS= read -rs -p 'HTTP(S) address without credentials > ' url || conflict "No address supplied."
    echo >&2
else
    # Read to EOF and allow one trailing newline. Reject NUL and extra lines.
    IFS= read -r -d '' -n 8193 url && conflict "Supply one short HTTP(S) address."
    url=${url%$'\n'}
fi
address='^https?://([[:alnum:]][[:alnum:]._-]*|\[[[:xdigit:]:.]+\])(:[0-9]{1,5})?([/?#][^[:cntrl:][:space:]]*)?$'
[[ $url =~ $address && $url != *\\* ]] || conflict "Use one HTTP(S) address without credentials or spaces."
port=${BASH_REMATCH[2]#:}
[[ -z $port ]] || (( 10#$port >= 1 && 10#$port <= 65535 )) || conflict "Use a valid port."

# Let Omarchy quote the address and generate Chromium's window class. Stage
# under an empty home so the native writer cannot overwrite a user's entry.
mkdir -p -- "$apps" "$state"
stage=$(mktemp -d -- "$HOME/.local/share/.deck-webapp.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
new="$stage/.local/share/applications/$name.desktop"
(cd "$stage" && HOME=$stage XDG_DATA_HOME="$stage/.local/share" omarchy webapp install "$name" "$url" user-home) >/dev/null 2>&1 ||
    report 3 failed "Omarchy could not create the launcher."
unset url
[[ -f $new && ! -L $new && -x $new ]] &&
    grep -Fxq "Name=$name" "$new" && grep -Fxq 'Icon=user-home' "$new" &&
    grep -Eq '^Exec=omarchy-launch-webapp "https?://.+"$' "$new" && grep -q '^StartupWMClass=.' "$new" &&
    desktop-file-validate "$new" >/dev/null 2>&1 || report 3 failed "Check the generated launcher format."
chmod 700 "$new"
expected=$(fingerprint "$new")
safe_path "$target" && safe_path "$record" &&
    mv -T --update=none-fail -- "$new" "$target" 2>/dev/null || conflict "The destination changed. Review the launcher."
[[ $(fingerprint "$target") == "$expected" ]] || conflict "The installed launcher changed. Keep your version."
(set -C; echo "$expected" >"$record") || conflict "Launcher created without an undo record. Keep it for manual review."
report 0 added "Added the launcher to the Omarchy menu. No site request."
