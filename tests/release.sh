#!/usr/bin/env bash
# The public tree must work on its own, including its links and next export.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

./tools/export-release.sh >"$tmp/first.tar.gz"
tar -xzf "$tmp/first.tar.gz" -C "$tmp"
cd "$tmp/starbay-deck"
[[ ! -e website ]] || { echo "The website belongs outside the workstation release." >&2; exit 1; }
diff -u <(sort tools/release-files) <(find . -type f -printf '%P\n' | sort)
[[ -z $(find . -type l -print -quit) ]]
# A new installer module must work from the export with no checkout nearby.
mkdir "$tmp/home"
: >"$tmp/empty.list"
env -i HOME="$tmp/home" PATH=/usr/bin TMPDIR="$tmp" ./install.sh --packages "$tmp/empty.list" --dry-run --json |
    jq -e '.ready and .selection=="packages" and .actions==[]' >/dev/null
(
    export HOME="$tmp/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
    mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
    cd "$HOME/flight-kit"
    git init -q
    ignored=(.env preview.json .artifacts/report.json)
    git check-ignore "${ignored[@]}" packages.list dev/packages.list options.list |
        diff -u <(printf '%s\n' "${ignored[@]}") -
)
for script in install.sh uninstall.sh check.sh doctor.sh enable.sh themes/*.sh tests/*.sh config/hypr/*.sh tools/*.sh tools/{git-work,jobs,maintenance,readiness,recovery-archive,update-impact,workspace}.py tools/run-*.py; do
    [[ -x $script ]] || { echo "Missing executable bit on $script" >&2; exit 1; }
done

# Check relative Markdown links, images and simple heading anchors in the export.
while IFS=: read -r page link; do
    link=${link:2:-1}
    [[ $link == https://* ]] && continue
    target=${link%%#*}
    if [[ -n $target ]]; then target="$(dirname "$page")/$target"; else target=$page; fi
    if [[ ! -e $target || $(realpath -e -- "$target") != "$PWD/"* ]]; then
        echo "$page links outside the release or to a missing file: $link" >&2
        exit 1
    fi
    if [[ $link == *#* ]] && ! sed -nE '/^#+ /{s/^#+ //;s/[^[:alnum:] _-]//g;s/ /-/g;p;}' "$target" |
        grep -Fix -- "${link#*#}" >/dev/null; then
        echo "$page links to a missing heading: $link" >&2
        exit 1
    fi
done < <(grep -rHoE --include='*.md' '\]\([^)]+\)' .)

mkdir .git .artifacts
touch .git/config .artifacts/photo.png docs/private.md flight-kit/local.sh private-brief.md
./tools/export-release.sh >"$tmp/second.tar.gz"
cmp "$tmp/first.tar.gz" "$tmp/second.tar.gz"
ln README.md private-copy.md
if ./tools/export-release.sh >"$tmp/rejected" 2>"$tmp/error" ||
    [[ -s $tmp/rejected ]] || ! grep -q 'unsafe release file: README.md' "$tmp/error"; then
    echo "Expected the export to reject a hard link." >&2
    exit 1
fi
unlink private-copy.md
mv flight-kit "$tmp/other"
ln -s "$tmp/other" flight-kit
if ./tools/export-release.sh >"$tmp/rejected" 2>"$tmp/error" ||
    [[ -s $tmp/rejected ]] || ! grep -q 'unsafe release file: flight-kit/' "$tmp/error"; then
    echo "Expected the export to reject a linked directory." >&2
    exit 1
fi
echo "Public file list, links, executable scripts and reproducible export passed."
