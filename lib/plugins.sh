# The three optional parts of Deck. Setup installs them turned off. Only enable.sh
# or Omarchy turns one on. Each is a normal Git checkout at a reviewed commit, so
# `omarchy plugin update` can move it forward later.
declare -ar plugins=(hatchway dockside comet)
declare -Ar plugin_commit=(
    [hatchway]=b55964f1b5a26663b3e5306478372a341d27f8a0
    [dockside]=9a2cba808fab263a4a841258083ee801a0ff7435
    [comet]=94256aeb114763a48e3bc6b5a4b5c59e3b797ec6
)
declare -Ar plugin_about=(
    [hatchway]="A launcher for apps, files and your clipboard."
    [dockside]="A dock that groups your open apps by workspace."
    [comet]="A cursor that is easy to find."
)
# Each part knows how to put back what it changed, so undo leaves that to it.
declare -Ar plugin_removal=(
    [hatchway]="run ~/.config/omarchy/plugins/starbay.hatchway/bin/hatchway uninstall"
    [dockside]="set Omarchy dock to Visible in Dockside's settings, run omarchy plugin remove starbay.dockside"
    [comet]="run ~/.config/omarchy/plugins/starbay.comet/bin/comet uninstall"
)

# Read a checkout without running its hooks or touching its index.
plugin_git() {
    local path=$1
    shift
    GIT_OPTIONAL_LOCKS=0 git -C "$path" -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@" 2>/dev/null
}

# Omarchy keeps the list of plugins that are on in shell.json.
plugin_on() {
    jq -e --arg id "starbay.$1" 'any(.plugins[]?; .id == $id)' "$HOME/${targets[plugin]}" >/dev/null 2>&1
}

# Git rewrites its own files at any time. What counts is the commit, the
# branches and stashes beside it, and any edit of yours.
checkout_fingerprint() {
    local head refs edits
    if head=$(plugin_git "$1" rev-parse --verify HEAD) &&
        refs=$(plugin_git "$1" for-each-ref --format='%(refname) %(objectname)' refs/heads refs/stash) &&
        edits=$(plugin_git "$1" status --porcelain --untracked-files=all) &&
        edits+=$(plugin_git "$1" diff --no-ext-diff --no-textconv --binary HEAD | sha256sum); then
        printf '%s\n' "$head" "$refs" "$edits" | sha256sum | cut -d' ' -f1
    else
        echo unsafe
    fi
}

# After `omarchy plugin update` the commit is newer but still a public one.
# Anything you changed, committed or stashed makes the checkout yours.
updated_plugin() {
    local path=$1 head ref
    head=$(plugin_git "$path" rev-parse --verify HEAD) &&
        [[ -z $(plugin_git "$path" status --porcelain --untracked-files=all) &&
           $(plugin_git "$path" for-each-ref --format='%(refname) %(objectname)' refs/heads refs/stash) == "refs/heads/main $head" ]] ||
        return 1
    for ref in FETCH_HEAD refs/remotes/origin/main; do
        if plugin_git "$path" merge-base --is-ancestor "$head" "$ref"; then return 0; fi
    done
    return 1
}

plan_plugin() {
    local key=$1 path="$HOME/${targets[$1]}" name=${1^} source
    if [[ -d $state/$key ]]; then
        if [[ -f $state/$key/done && ! -e $path && ! -L $path ]]; then
            row "$key" preserved "$path" "You removed $name. Deck won't add it again."
            return
        fi
    elif [[ -e $path || -L $path ]]; then
        row "$key" preserved "$path" "Keep your own copy of $name, turned on or off as it is."
        return
    fi
    source="Clone github.com/starbayhq/$key at ${plugin_commit[$key]:0:7}."
    if [[ -n $archives ]]; then source="Clone $archives/$key.bundle at ${plugin_commit[$key]:0:7}."; fi
    offer "$key" "" "${plugin_about[$key]} $source It stays off until you turn it on. Then it runs in Omarchy's shell without a sandbox."
    if [[ -v observed[$key] && -n $archives ]]; then
        [[ -f $archives/$key.bundle ]] || stop 2 "Missing $archives/$key.bundle. Use --only dawn to leave out the plugins."
        sha256sum <"$archives/$key.bundle" >>"$work/inputs"
    fi
}

clone_plugin() {
    local key=$1 target=$2 url="https://github.com/starbayhq/$1.git" protocol=https source
    source=$url
    if [[ -n $archives ]]; then source=$archives/$key.bundle protocol='file'; fi
    GIT_ALLOW_PROTOCOL=$protocol GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false \
        git -c credential.helper= -c core.hooksPath=/dev/null clone --quiet --branch main -- "$source" "$target" ||
        stop 3 "Could not get ${key^}. Check your connection, then preview again."
    git -C "$target" remote set-url origin "$url"
    git -C "$target" -c core.hooksPath=/dev/null reset --quiet --hard "${plugin_commit[$key]}" &&
        [[ $(plugin_git "$target" rev-parse HEAD) == "${plugin_commit[$key]}" ]] ||
        stop 3 "The reviewed commit of ${key^} is missing from its repository."
    jq -e --arg id "starbay.$key" '.id == $id' "$target/manifest.json" >/dev/null &&
        omarchy-plugin-validate "$target" >&2 || stop 3 "${key^} is not a valid Omarchy plugin."
}

# The new folder shows up in Omarchy's list at once. Without a running shell it
# does at the next login.
rescan_plugins() { omarchy-shell shell rescanPlugins >/dev/null 2>&1 || :; }
