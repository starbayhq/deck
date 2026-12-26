#!/usr/bin/env bash
# Synthetic fixtures only. Markers can be malformed or executable.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work" PATH="$work/bin:$PATH"
root="$work/private project"
mkdir -p "$root/bin" "$work/bin"
printf '#!/bin/bash\ntouch "%s/unexpected"\nexit 1\n' "$work" >"$work/guard"
chmod +x "$work/guard"
for tool in ruby bundle rails git mise node npm yarn pnpm go; do ln -s ../guard "$work/bin/$tool"; done
cp "$work/guard" "$root/.env"
mkdir "$root/subproject"
touch "$root/subproject/Gemfile"
run() {
    local rc=0 expected=$1
    shift
    ./tools/project.sh "$@" >"$work/out" 2>"$work/log" || rc=$?
    [[ $rc == "$expected" && ! -e $work/unexpected ]]
    if grep -F -e private -e "$work" "$work/out" "$work/log"; then exit 1; fi
}
check() { jq -se "length==1 and (.[0] | .dependencies==\"unchecked\" and ($1))" "$work/out" >/dev/null; }
run 2 --apply "$root"
run 2 --json
run 3 --json "$work/absent"
check '.status=="blocked"'
run 0 --json "$root"
check '.status=="empty" and .files==[]'

for file in bin/rails Gemfile Gemfile.lock package.json pnpm-lock.yaml .ruby-version .node-version mise.toml go.mod; do
    cp "$work/guard" "$root/$file"
done
run 0 --json "$root"
check '.status=="inspected" and .ready and (.files|length)==9 and .node_managers==["pnpm"]'
check '(.next|join(" ")|contains("Rails")) and (.next|join(" ")|contains("go mod"))'
run 0 "$root"
grep -q pnpm "$work/out"

installed="$root/node_modules/.pnpm/lock.yaml"
deps() { run "$1" --dependencies --json "$root"; jq -e --arg d "$2" '.dependencies==$d' "$work/out" >/dev/null; }
deps 3 missing
mkdir -p "${installed%/*}"
printf 'old: data\n---\nprivate: value\n' >"$root/pnpm-lock.yaml"
printf 'private: value\n' >"$installed"
deps 0 matched
echo 'changed: true' >>"$installed"
deps 3 mismatch
mv "$root/node_modules" "$work/modules"
ln -s "$work/modules" "$root/node_modules"
deps 3 unavailable

touch "$root/yarn.lock"
run 3 "$root" --json
check '.status=="review" and .node_managers==["pnpm","yarn"] and .next==[]'
rm "$root/pnpm-lock.yaml"
run 0 --json "$root"
check '.node_managers==["yarn"]'
mv "$root/yarn.lock" "$root/package-lock.json"
run 0 --json "$root"
check '.node_managers==["npm"]'
rm "$root/Gemfile.lock" "$root/package-lock.json"
run 3 --json "$root"
check '(.ready|not) and .status=="review" and (.issues|length)==2 and .next==[]'

ln -s nowhere "$root/Gemfile.lock"
ln -s "$root/package.json" "$root/package-lock.json"
mkdir "$root/go.sum"
run 3 --json "$root"
check '.status=="blocked" and (.issues|length)==3 and .next==[]'
ln -s "$root" "$work/link"
run 3 --json "$work/link/"
check '.status=="blocked" and .files==[]'
run 3 --json "$work/link/subproject"
check '.status=="blocked" and .files==[]'
echo 'Project file inventory, ambiguous lockfiles, links and privacy checks passed.'
