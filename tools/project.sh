#!/usr/bin/env bash
# Check filenames only. Never run Git, package managers or project code.
set -euo pipefail
usage() { echo 'Usage: ./tools/project.sh [--json] DIRECTORY' >&2; exit 2; }
json=false
if [[ ${1:-} == --json ]]; then json=true; shift; fi
if [[ $# == 2 && $2 == --json ]]; then json=true; set -- "$1"; fi
[[ $# == 1 && -n $1 && $1 != -* ]] || usage
dir=$1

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
            pnpm) hints+=("Review scripts before using pnpm install --frozen-lockfile.") ;;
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
report=$(jq -cn --arg status "$status" --arg files "${files[*]}" --arg managers "${managers[*]}" \
    --argjson count "${#issues[@]}" '
    {ready:($status=="inspected" or $status=="empty"), $status, dependencies:"unchecked",
     files:($files|split(" ")), node_managers:($managers|split(" ")),
     issues:$ARGS.positional[:$count], next:$ARGS.positional[$count:]}' --args -- "${issues[@]}" "${hints[@]}")
if "$json"; then echo "$report"
else jq -r '"\(.status)   Dependencies unchecked", (.files|join("  ")), .issues[], .next[]' <<<"$report"; fi
jq -e .ready <<<"$report" >/dev/null || exit 3
