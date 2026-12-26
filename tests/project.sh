#!/usr/bin/env bash
# Synthetic fixtures only. Markers can be malformed or executable.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/tool.bash
export PATH="$tmp/bin:$PATH"
root="$tmp/private project"
mkdir -p "$root/bin" "$tmp/bin"
printf '#!/bin/bash\ntouch "%s/unexpected"\nexit 1\n' "$tmp" >"$tmp/guard"
chmod +x "$tmp/guard"
for tool in ruby bundle rails git mise node npm yarn pnpm go; do ln -s ../guard "$tmp/bin/$tool"; done
cp "$tmp/guard" "$root/.env"
mkdir "$root/subproject"
touch "$root/subproject/Gemfile"
reject=(-e private)
run() { capture "$1" ./tools/project.sh "${@:2}"; }
check() { jq -se "length==1 and (.[0] | .dependencies==\"unchecked\" and ($1))" "$report" >/dev/null; }
run 2 --apply "$root"
run 2 --json
run 3 --json "$tmp/absent"
check '.status=="blocked"'
run 0 --json "$root"
check '.status=="empty" and .files==[]'

for file in bin/rails Gemfile Gemfile.lock package.json pnpm-lock.yaml .ruby-version .node-version mise.toml go.mod; do
    cp "$tmp/guard" "$root/$file"
done
run 0 --json "$root"
check '.status=="inspected" and .ready and (.files|length)==9 and .node_managers==["pnpm"]'
check '(.next|join(" ")|contains("Rails")) and (.next|join(" ")|contains("go mod"))'
run 0 "$root"
grep -q pnpm "$report"

installed="$root/node_modules/.pnpm/lock.yaml"
deps() { run "$1" --dependencies --json "$root"; jq -e --arg d "$2" '.dependencies==$d' "$report" >/dev/null; }
deps 3 missing
mkdir -p "${installed%/*}"
printf 'old: data\n---\nprivate: value\n' >"$root/pnpm-lock.yaml"
printf 'private: value\n' >"$installed"
deps 0 matched
echo 'changed: true' >>"$installed"
deps 3 mismatch
mv "$root/node_modules" "$tmp/modules"
ln -s "$tmp/modules" "$root/node_modules"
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
ln -s "$root" "$tmp/link"
run 3 --json "$tmp/link/"
check '.status=="blocked" and .files==[]'
run 3 --json "$tmp/link/subproject"
check '.status=="blocked" and .files==[]'
echo 'Project file inventory, ambiguous lockfiles, links and privacy checks passed.'
