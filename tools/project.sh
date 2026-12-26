#!/usr/bin/env bash
# Check filenames by default. Never run Git, package managers or project code.
set -euo pipefail
usage() { echo 'Usage: ./tools/project.sh [--json] [--dependencies] DIRECTORY' >&2; exit 2; }
json=false compare=false dir=''
for arg; do
    case $arg in
        --json) json=true ;;
        --dependencies) compare=true ;;
        -*|'') usage ;;
        *) [[ -z $dir ]] || usage; dir=$arg ;;
    esac
done
[[ -n $dir ]] || usage

pnpm_lock() {
    /usr/bin/python3 -IBS - "$dir" <<'PY'
import os, stat, sys

def read(parent, name):
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
    with os.fdopen(fd, "rb") as lock:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise ValueError
        data = lock.read(16 << 20)
        if lock.read(1):
            raise ValueError
        return data

# pnpm installs only the last YAML document. Include a separator on line one.
flags = os.O_DIRECTORY | os.O_NOFOLLOW
root = os.open(sys.argv[1], flags)
expected = read(root, "pnpm-lock.yaml").rsplit(b"\n---\n", 1)[-1].removeprefix(b"---\n")
if not expected.strip():
    raise ValueError
try:
    modules = os.open("node_modules", flags, dir_fd=root)
    store = os.open(".pnpm", flags, dir_fd=modules)
    print("matched" if read(store, "lock.yaml") == expected else "mismatch")
except FileNotFoundError:
    print("missing")
PY
}

files=() managers=() issues=() hints=()
status=inspected
inspect() {
    # Compare the literal and resolved paths to catch linked parents too.
    if [[ ! -d $dir || ! -r $dir || ! -x $dir || $(realpath -ms -- "$dir") != "$(realpath -e -- "$dir")" ]]; then
        status=blocked
        issues+=("Choose a readable project directory without links.")
        return
    fi
    local file
    for file in mise.toml .mise.toml .tool-versions .ruby-version .node-version .nvmrc .go-version \
        Gemfile Gemfile.lock bin/rails package.json pnpm-lock.yaml package-lock.json npm-shrinkwrap.json yarn.lock go.mod go.sum; do
        if [[ ( $file == bin/rails && -L $dir/bin ) || -L $dir/$file ]]; then
            issues+=("Review the link for $file.")
        elif [[ -f $dir/$file && -r $dir/$file ]]; then
            files+=("$file")
        elif [[ -e $dir/$file ]]; then
            issues+=("Expected a readable regular file for $file.")
        fi
    done
    if (( ${#issues[@]} )); then status=blocked; return; fi
    if (( ! ${#files[@]} )); then status=empty; return; fi
    if has mise.toml || has .mise.toml || has .tool-versions; then
        hints+=("Review the project tool configuration before trusting or installing through mise.")
    fi

    if has Gemfile; then
        has Gemfile.lock || issues+=("Gemfile.lock is missing. Check the project policy before resolving gems.")
        hints+=("Review the Gemfile before using BUNDLE_FROZEN=true bundle check.")
    elif has Gemfile.lock || has bin/rails; then
        issues+=("Check the Ruby project root for a Gemfile.")
    fi
    if has bin/rails; then hints+=("Review the Rails setup guide before any database changes."); fi

    if has pnpm-lock.yaml; then managers+=(pnpm); fi
    if has package-lock.json || has npm-shrinkwrap.json; then managers+=(npm); fi
    if has yarn.lock; then managers+=(yarn); fi
    if (( ${#managers[@]} > 1 )); then issues+=("Multiple Node package managers have lockfiles."); fi
    if has package-lock.json && has npm-shrinkwrap.json; then issues+=("Review both npm lockfiles."); fi
    if has package.json; then
        case ${managers[*]} in
            '') issues+=("No recognized Node lockfile. Confirm the workspace root and package manager.") ;;
            pnpm) "$compare" || hints+=("Review scripts before using pnpm install --frozen-lockfile.") ;;
            npm) hints+=("Review scripts and existing node_modules before npm ci replaces them.") ;;
            yarn) hints+=("Check the Yarn version before choosing a frozen or immutable install.") ;;
        esac
    elif (( ${#managers[@]} )); then
        issues+=("Check the Node workspace root for package.json.")
    fi
    if has go.mod; then
        hints+=("Review go.mod and any checksums before using go mod download.")
    elif has go.sum; then
        issues+=("Check the Go module root for go.mod.")
    fi
    if (( ${#issues[@]} )); then status=review; hints=(); fi
}
has() { [[ " ${files[*]} " == *" $1 "* ]]; }
inspect 2>/dev/null
dependencies=unchecked
if "$compare"; then
    dependencies=not-applicable
    if [[ $status == blocked ]]; then dependencies=unavailable
    elif has pnpm-lock.yaml; then
        dependencies=$(pnpm_lock 2>/dev/null) || dependencies=unavailable
        case $dependencies in
            unavailable) status=blocked; issues+=("Review lockfile sizes, links and read access.") ;;
            missing|mismatch) status=review; issues+=("Review the installed pnpm lock before starting the project.") ;;
        esac
        if [[ $status != inspected ]]; then hints=(); fi
    fi
fi
report=$(jq -cn --arg status "$status" --arg files "${files[*]}" --arg managers "${managers[*]}" \
    --arg dependencies "$dependencies" --argjson count "${#issues[@]}" '
    {ready:($status=="inspected" or $status=="empty"), $status, $dependencies,
     files:($files|split(" ")), node_managers:($managers|split(" ")),
     issues:$ARGS.positional[:$count], next:$ARGS.positional[$count:]}' --args -- "${issues[@]}" "${hints[@]}")
if "$json"; then echo "$report"
else jq -r '(if .dependencies=="unchecked" then "Dependencies" else "pnpm lock" end) as $label |
    "\(.status)   \($label) \(.dependencies)", (.files|join("  ")), .issues[], .next[]' <<<"$report"; fi
jq -e .ready <<<"$report" >/dev/null || exit 3
