# The three optional parts of Deck. Setup installs them turned off. Only enable.sh
# or Omarchy turns one on. Each is a normal Git checkout at a reviewed commit, so
# `omarchy plugin update` can move it forward later.
declare -ar plugins=(hatchway dockside comet)
declare -Ar plugin_commit=(
    [hatchway]=b55964f1b5a26663b3e5306478372a341d27f8a0
    [dockside]=cc3f0764fe83168146dec9b919027cf013c772cd
    [comet]=85ea97b03a504443e98b398ec277a0e48f7c9607
)
declare -Ar plugin_about=(
    [hatchway]="A launcher for apps, files and your clipboard."
    [dockside]="A dock that groups your open apps by workspace."
    [comet]="A cursor that is easy to find."
)
# Say how to take one out with all it set up. Each knows that best, except that
# Hatchway would replace a linked hyprland.lua with a copy.
plugin_removal() {
    local command="~/.config/omarchy/plugins/starbay.$1/bin/$1 uninstall"
    case $1 in
        dockside) echo "set Omarchy dock to Visible in Dockside's settings, run omarchy plugin remove starbay.dockside" ;;
        hatchway)
            if safe_path "$HOME/.config/hypr/hyprland.lua"; then echo "run $command"
            else echo "take any hypr.hatchway line out of your own hyprland.lua, delete ~/.config/hypr/hatchway.lua if you have it, run $command"; fi ;;
        *) echo "run $command" ;;
    esac
}

# Git with none of your settings, hooks, filters or environment. They could run a
# program, change what arrives or point Git at another repository.
plain_git() (
    unset "${!GIT_@}"
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ATTR_NOSYSTEM=1 GIT_OPTIONAL_LOCKS=0
    export GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false
    exec git -c core.hooksPath=/dev/null -c core.attributesFile=/dev/null -c core.fsmonitor=false "$@"
)

# Work in one checkout, whatever its own settings say about where its files are.
plugin_git() { plain_git -C "$1" --git-dir="$1/.git" --work-tree="$1" "${@:2}" 2>/dev/null; }

# Does this configuration turn it on? Omarchy does so for each plugin named in the
# bar or the plugin list, also one that arrives later.
plugin_named() {
    jq -ers --arg id "starbay.$1" '
        if length != 1 or (.[0] | type) != "object" then error("Expected settings") end | .[0] |
        [(.bar | objects | .id, (.layout | objects | .[] | arrays | .[] | if type == "object" then .id else . end)),
         (.plugins | arrays | .[] | objects | .id)] as $named |
        if any(.disabledPlugins | arrays | .[]; . == $id) or all($named[]; . != $id) then "off" else "on" end' 2>/dev/null
}

# Is a desktop running? Then its shell should answer. Omarchy looks for it in the
# same place.
in_session() { [[ -n ${WAYLAND_DISPLAY:-} ]] || compgen -G "${XDG_RUNTIME_DIR:-/run/user/$UID}/wayland-[0-9]*" >/dev/null; }

# Print on, off or unknown. The running shell can still use other settings than
# the file holds, so both have to say off. Without a session, the file decides.
plugin_switch() {
    local file="$HOME/${targets[plugin]}" saved=off live=off answer
    if [[ -e $file || -L $file ]]; then saved=$(plugin_named "$1" <"$file") || saved=unknown; fi
    if answer=$(omarchy-shell shell listShellConfig 2>/dev/null); then live=$(plugin_named "$1" <<<"$answer") || live=unknown
    elif in_session; then live=unknown; fi
    if [[ $saved == on || $live == on ]]; then echo on
    elif [[ $saved == off && $live == off ]]; then echo off
    else echo unknown; fi
}

# Print each folder that holds this plugin. Omarchy goes by the ID in the
# manifest, whatever the folder is called.
plugin_folders() {
    local manifest
    for manifest in "$HOME"/.config/omarchy/plugins/*/manifest.json; do
        if jq -e --arg id "starbay.$1" '.id == $id' "$manifest" >/dev/null 2>&1; then echo "${manifest%/*}"; fi
    done
}

# Is its command or key still there? They stay when you turn a plugin off.
plugin_set_up() {
    local link="$HOME/.local/bin/$1"
    [[ -L $link && $(readlink -m -- "$link") == "$(readlink -m -- "$HOME/${targets[$1]}/bin/$1")" ]] ||
        [[ $1 == hatchway && -e $HOME/.config/hypr/hatchway.lua ]]
}

# Git rewrites its own files at any time. What counts is the commit, the branches
# and stashes beside it, what is staged, and every file in the folder.
checkout_fingerprint() {
    local head refs staged files
    if head=$(plugin_git "$1" rev-parse --verify HEAD) &&
        refs=$(plugin_git "$1" for-each-ref --exclude=refs/remotes --format='%(refname) %(objectname)') &&
        staged=$(plugin_git "$1" ls-files --stage | sha256sum) &&
        files=$(tar --sort=name --mtime=@0 --owner=0 --group=0 --anchored --exclude=./.git -cf - -C "$1" . 2>/dev/null | sha256sum); then
        printf '%s\n' "$head" "$refs" "$staged" "$files" | sha256sum | cut -d' ' -f1
    else
        echo unsafe
    fi
}

# Does the folder hold exactly the files of its commit? Read them all, because
# Git skips a file that it ignores or was told to assume unchanged.
unedited_checkout() {
    local path=$1 file i list
    local -a files hashes
    list=$(mktemp -d "$work/files.XXXXXXXX") &&
        (cd -- "$path" && find . -path ./.git -prune -o ! -type d -printf '%P\0') >"$list/found" &&
        LC_ALL=C sort -z "$list/found" >"$list/sorted" &&
        plugin_git "$path" ls-tree -r -z --format='%(objectmode) %(objectname) %(path)' HEAD >"$list/committed" &&
        plugin_git "$path" diff-index --cached --quiet HEAD || return 1
    mapfile -d '' -t files <"$list/sorted"
    for file in "${files[@]}"; do [[ -f $path/$file && ! -L $path/$file && -r $path/$file ]] || return 1; done
    plugin_git "$path" hash-object --no-filters -- "${files[@]}" >"$list/hashes" || return 1
    mapfile -t hashes <"$list/hashes"
    for i in "${!files[@]}"; do
        if [[ -x $path/${files[i]} ]]; then file=100755; else file=100644; fi
        printf '%s %s %s\0' "$file" "${hashes[i]}" "${files[i]}"
    done | cmp -s - "$list/committed"
}

# Is it still just the published plugin? Git also keeps commits that no branch
# shows anymore, so look at every one it has. Setup records the reviewed commit,
# and a later update leaves its own in FETCH_HEAD, with where it came from. Another
# commit, branch, tag, stash or edit makes the checkout yours, and so does another
# origin or a worktree that shares its history.
public_plugin() {
    local key=$1 path=${2:-$HOME/${targets[$1]}} refs objects history type name
    local from="(https://github\\.com/|git@github\\.com:|ssh://git@github\\.com/)starbayhq/$1"
    local -a public
    local -A known=()
    [[ -d $path/.git && ! -L $path/.git && ! -e $path/.git/worktrees &&
       $(plugin_git "$path" config --local --get-all remote.origin.url) =~ ^$from(\.git)?$ ]] || return 1
    mapfile -t public < <(
        cat -- "$state/$key/public" 2>/dev/null
        sed -nE "s#^([0-9a-f]{40})\t(not-for-merge)?\t(.* of )?$from\$#\1#p" "$path/.git/FETCH_HEAD" 2>/dev/null)
    history=$(plugin_git "$path" rev-list "${public[@]}") &&
        refs=$(plugin_git "$path" for-each-ref --format='%(refname)') &&
        objects=$(plugin_git "$path" cat-file --batch-all-objects --batch-check='%(objecttype) %(objectname)') || return 1
    while read -r name; do [[ $name == refs/heads/main || $name == refs/remotes/origin/* ]] || return 1; done <<<"$refs"
    while read -r name; do known[$name]=1; done <<<"$history"
    while read -r type name; do
        case $type in commit|tag) [[ -v known[$name] ]] || return 1 ;; esac
    done <<<"$objects"
    unedited_checkout "$path"
}

# Look again right before a plugin arrives or leaves. A lot can happen during a
# download or a prompt.
plugin_may_arrive() {
    [[ $(plugin_switch "$1") == off ]] || stop 4 "Deck can't tell anymore that ${1^} would stay off. Preview again."
    [[ -z $(plugin_folders "$1") ]] || stop 4 "Another copy of ${1^} arrived during setup. Preview again."
}
plugin_may_leave() {
    [[ $(plugin_switch "$1") == off ]] && ! plugin_set_up "$1" || stop 4 "Deck can't tell anymore that ${1^} is off and has no command or key. Preview undo again."
}

plan_plugin() {
    local key=$1 path="$HOME/${targets[$1]}" shell="$HOME/${targets[plugin]}" name=${1^} source=''
    if [[ -e $path || -L $path ]]; then
        if [[ ! -d $state/$key ]]; then source=$path; fi
    elif [[ -f $state/$key/done ]]; then
        row "$key" preserved "$path" "You removed $name. Deck won't add it again."
        return
    else
        source=$(plugin_folders "$key")
    fi
    if [[ -n $source ]]; then
        row "$key" preserved "${source%%$'\n'*}" "Keep your own copy of $name, turned on or off as it is."
        return
    fi
    if [[ ! -e $path && ! -L $path ]]; then
        case $(plugin_switch "$key") in
            on)
                row "$key" preserved "$shell" "This file already turns on $name, so it would start at once. Deck leaves it out. To add it turned off, take starbay.$key out of this file and preview again."
                return ;;
            unknown)
                row "$key" conflict "$shell" "Deck can't tell whether $name would start at once. Check that this file is valid and that omarchy-shell shell ping says ok. Then preview again."
                return ;;
        esac
    fi
    source="Clone github.com/starbayhq/$key at ${plugin_commit[$key]:0:7}."
    if [[ -n $archives ]]; then source="Clone $archives/$key.bundle at ${plugin_commit[$key]:0:7}."; fi
    offer "$key" "" "${plugin_about[$key]} $source It stays off until you turn it on. Then it runs in Omarchy's shell without a sandbox."
    if [[ -n $archives && ${observed[$key]:-} == absent ]]; then
        [[ -f $archives/$key.bundle ]] || stop 2 "Missing $archives/$key.bundle. Use --only dawn to leave out the plugins."
        sha256sum <"$archives/$key.bundle" >>"$work/inputs"
    fi
}

# Get the repository first, and hand on just the reviewed commit with its history.
# Later commits stay out, also those that only an archive of yours has.
clone_plugin() {
    local key=$1 target=$2 commit=${plugin_commit[$1]} url="https://github.com/starbayhq/$1.git" protocol=https source copy="$work/$1.git"
    local -a clone=(clone --quiet --single-branch --no-tags --template= --branch main)
    source=$url
    if [[ -n $archives ]]; then source=$archives/$key.bundle protocol='file'; fi
    plain_git -c credential.helper= -c protocol.allow=never -c "protocol.$protocol.allow=always" "${clone[@]}" --bare -- "$source" "$copy" ||
        stop 3 "Could not get ${key^}. Check your connection, then preview again."
    plain_git -C "$copy" merge-base --is-ancestor "$commit" refs/heads/main 2>/dev/null &&
        plain_git -C "$copy" update-ref refs/heads/main "$commit" &&
        plain_git -c protocol.allow=never -c protocol.file.allow=always "${clone[@]}" --no-local --no-checkout -- "$copy" "$target" &&
        plugin_git "$target" remote set-url origin "$url" &&
        plugin_git "$target" reset --quiet --hard "$commit" &&
        [[ $(plugin_git "$target" rev-parse --verify HEAD) == "$commit" ]] ||
        stop 3 "The reviewed commit of ${key^} is missing from its repository."
    unedited_checkout "$target" || stop 3 "The files of ${key^} differ from its reviewed commit."
    echo "$commit" >"$work/$key.public"
    jq -e --arg id "starbay.$key" '.id == $id' "$target/manifest.json" >/dev/null &&
        omarchy-plugin-validate "$target" >&2 || stop 3 "${key^} is not a valid Omarchy plugin."
}

# The new folder shows up in Omarchy's list at once. Without a running shell it
# does at the next login.
rescan_plugins() {
    omarchy-shell shell rescanPlugins >/dev/null 2>&1 || :
    if [[ $operation == install && $(plugin_switch "$1") != off ]]; then
        stop 3 "${1^} is in place, but Deck can't tell anymore that it is off. See with ./enable.sh. To turn it off, run omarchy plugin disable starbay.$1."
    fi
}
