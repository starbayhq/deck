# Omarchy keeps all four switches. Systems ships as a built widget, the
# other three as Git checkouts for use with omarchy plugin update.
declare -ar plugins=(hatchway dockside comet systems)
declare -Ar plugin_commit=(
    [hatchway]=9b3060b91564b89da2d57aff57edcd46953c9ec9
    [dockside]=cc3f0764fe83168146dec9b919027cf013c772cd
    [comet]=874323842dd5097dba58d5634975223753d253f2
)
declare -Ar plugin_about=(
    [hatchway]="A launcher for apps, files and your clipboard."
    [dockside]="A dock that groups your open apps by workspace."
    [comet]="A cursor that is easy to find."
)

is_plugin() {
    local name
    for name in "${plugins[@]}"; do
        if [[ $name == "$1" ]]; then return 0; fi
    done
    return 1
}

# Say how to take one out with all it set up. Each knows that best.
plugin_removal() {
    case $1 in
        systems) echo "run omarchy plugin disable starbay.systems" ;;
        dockside) echo "set Omarchy dock to Visible in Dockside's settings, run omarchy plugin remove starbay.dockside" ;;
        *) echo "run ~/.config/omarchy/plugins/starbay.$1/bin/$1 uninstall" ;;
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

# Omarchy starts plugins named in the bar or the plugin list, even if they
# arrive later. Only emit names from the catalog, never arbitrary settings.
named_plugins() {
    jq -ers '
        if length != 1 or (.[0] | type) != "object" then error("Expected settings") end | .[0] |
        [(.bar | objects | .id, (.layout | objects | .[] | arrays | .[] | if type == "object" then .id else . end)),
         (.plugins | arrays | .[] | objects | .id)] as $named |
        ($named - [.disabledPlugins | arrays | .[]]) as $active |
        [$ARGS.positional[] | select(("starbay." + .) | IN($active[]))] | join(" ")' --args -- "${plugins[@]}" 2>/dev/null
}

# Is a desktop running? Then its shell should answer. Omarchy looks for it in the
# same place.
in_session() { [[ -n ${WAYLAND_DISPLAY:-} ]] || compgen -G "${XDG_RUNTIME_DIR:-/run/user/$UID}/wayland-[0-9]*" >/dev/null; }

# One snapshot per inspection. Either source can turn a plugin on, but both
# must say off. Without a session only the file matters.
read_switches() {
    (( ${#switches[@]} )) && return 0
    local file="$HOME/${targets[shell]}" saved='' live='' answer key fallback=off
    if [[ -e $file || -L $file ]]; then saved=$(named_plugins <"$file") || fallback=unknown; fi
    if answer=$(omarchy-shell shell listShellConfig 2>/dev/null); then live=$(named_plugins <<<"$answer") || fallback=unknown
    elif in_session; then fallback=unknown; fi
    for key in "${plugins[@]}"; do
        if [[ " $saved $live " == *" $key "* ]]; then switches[$key]=on
        else switches[$key]=$fallback; fi
    done
}

# Never reuse a preview during a change, even between two plugins.
plugin_off() {
    local -A switches=()
    read_switches
    [[ ${switches[$1]} == off ]]
}

# Omarchy identifies plugins by manifest ID. Parse the whole directory in one
# jq call, keeping paths in Bash and ignoring malformed manifests individually.
read_plugin_folders() {
    (( ${#folders[@]} )) && return 0
    local manifest key hits index
    local -a files=() paths=()
    for key in "${plugins[@]}"; do folders[$key]=''; done
    for manifest in "$HOME"/.config/omarchy/plugins/*/manifest.json; do
        [[ -f $manifest ]] || continue
        files+=(--rawfile "${#paths[@]}" "$manifest")
        paths+=("${manifest%/*}")
    done
    (( ${#paths[@]} )) || return 0
    hits=$(jq -nr "${files[@]}" '
        $ARGS.named | to_entries[] | .key as $index |
        (.value | fromjson? | objects | .id) as $id |
        $ARGS.positional[] | select("starbay." + . == $id) | "\($index) \(.)"
    ' --args -- "${plugins[@]}") || return 1
    while read -r index key; do
        [[ -n $key ]] || continue
        folders[$key]+="${folders[$key]:+$'\n'}${paths[index]}"
    done <<<"$hits"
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
    local -A folders=()
    plugin_off "$1" || stop 4 "Deck can't tell anymore that ${1^} would stay off. Preview again."
    read_plugin_folders
    [[ -z ${folders[$1]} ]] || stop 4 "Another copy of ${1^} arrived during setup. Preview again."
}
plugin_may_leave() {
    plugin_off "$1" && ! plugin_set_up "$1" || stop 4 "Deck can't tell anymore that ${1^} is off and has no command or key. Preview undo again."
}

plan_plugin() {
    local key=$1 path="$HOME/${targets[$1]}" shell="$HOME/${targets[shell]}" name=${1^} source=''
    if [[ -e $path || -L $path ]]; then
        if [[ ! -d $state/$key ]]; then source=$path; fi
    elif [[ -f $state/$key/done ]]; then
        row "$key" preserved "$path" "You removed $name. Deck won't add it again."
        return
    else
        read_plugin_folders
        source=${folders[$key]}
    fi
    if [[ -n $source ]]; then
        row "$key" preserved "${source%%$'\n'*}" "Keep your own copy of $name, turned on or off as it is."
        return
    fi
    if [[ ! -e $path && ! -L $path ]]; then
        read_switches
        case ${switches[$key]} in
            on)
                row "$key" preserved "$shell" "This file already turns on $name, so it would start at once. Deck leaves it out. To add it turned off, take starbay.$key out of this file and preview again."
                return ;;
            unknown)
                row "$key" conflict "$shell" "Deck can't tell whether $name would start at once. Check that this file is valid and that omarchy-shell shell ping says ok. Then preview again."
                return ;;
        esac
    fi
    if [[ $key == systems ]]; then
        plan_archive systems "Install the Systems bar widget, turned off. Enabling it runs code inside Omarchy’s shell."
        return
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
    if [[ $operation == install ]] && ! plugin_off "$1"; then
        stop 3 "${1^} is in place, but Deck can't tell anymore that it is off. See with ./enable.sh. To turn it off, run omarchy plugin disable starbay.$1."
    fi
}
