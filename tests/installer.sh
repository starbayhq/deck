#!/usr/bin/env bash
# Exercise the real entry points without a package manager or user session.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/cli.bash
mpv="$HOME/.config/mpv"
state="$HOME/.local/state/starbay-deck"

# Only these local tools are visible. A stray sudo, curl or session command fails.
for tool in awk bash cat chmod cmp cp cut diff dirname find flock grep jq mkdir mktemp \
    paste realpath rm rmdir sha256sum sort stat tar touch; do
    ln -s "$(type -P "$tool")" "$tmp/bin/$tool"
done
cat >"$tmp/bin/pacman" <<'SH'
#!/usr/bin/env bash
[[ $* == -Qq ]] || exit 1
echo mpv
SH
cat >"$tmp/bin/mv" <<'SH'
#!/usr/bin/env bash
if [[ ${!#} == "$HOME/.config/mpv/mpv.conf" && -e $HOME/interrupt ]]; then
    rm "$HOME/interrupt"
    exit 73
fi
exec /usr/bin/mv "$@"
SH
chmod +x "$tmp/bin"/{pacman,mv}

cli_env=(env -i HOME="$HOME" PATH="$tmp/bin" TMPDIR="$tmp")
install=(./install.sh --only mpv)
run 2 "${install[@]}" --yes
run 2 "${install[@]}" --dry-run --yes
run 2 ./install.sh --only unknown
run 2 ./install.sh --packages missing.list --dry-run
assert_report '.message | contains("package list")'
run 2 ./check.sh --only mpv --yes
run 1 ./check.sh --only mpv
assert_report 'any(.actions[]; .key == "mpv_config" and .status == "pending")'
preview "${install[@]}"
assert_report '.ready and (.applied | not) and .selection == "mpv"'
run 2 "${install[@]}" --expect-plan "$id"
run 4 "${install[@]}" --yes --keep-editor --expect-plan "$id"
assert_report '.status == "stale"'
{ flock -n 8; run 4 "${install[@]}" --yes --expect-plan "$id"; } 8<"$HOME"
[[ -z $(ls -A "$HOME") ]]

# An identical pre-existing fragment changes ownership and invalidates approval.
mkdir -p "$mpv"
cp flight-kit/mpv/deck.conf "$mpv/"
run 4 "${install[@]}" --yes --expect-plan "$id"
assert_report '.ready == false and .status == "stale"'
[[ ! -e $state && ! -e $mpv/mpv.conf ]]
mv "$mpv/deck.conf" "$tmp/original"
ln -s "$tmp/original" "$mpv/deck.conf"
run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key == "mpv" and .status == "conflict")'
[[ -L $mpv/deck.conf ]]
unlink "$mpv/deck.conf"
mv "$mpv" "$tmp/external"
ln -s "$tmp/external" "$mpv"
run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key == "mpv_config" and (.effect | startswith("~/.config/mpv is a link, and Deck won")))'
[[ -L $mpv && -z $(ls -A "$tmp/external") ]]
unlink "$mpv"
mkdir "$mpv"
echo 'volume=42' >"$mpv/mpv.conf"
run 4 "${install[@]}" --yes --expect-plan "$id"
apply "${install[@]}"
assert_report '(.applied | not) and [.actions[] | select(.key != "packages") | .key, .status] == ["mpv_config", "preserved"]'
preview "${install[@]}"
echo 'volume=43' >"$mpv/mpv.conf"
run 4 "${install[@]}" --yes --expect-plan "$id"
echo 'volume=42' >"$mpv/mpv.conf"
[[ ! -e $state && ! -e $mpv/deck.conf ]]
mv "$mpv/mpv.conf" "$mpv/personal.conf"

preview "${install[@]}"
touch "$HOME/interrupt"
run 73 "${install[@]}" --yes --expect-plan "$id"
assert_report '.status == "failed" and .exit_code == 73'
[[ -z $(find "$mpv" -name '.deck.*' -print -quit) ]]
[[ -f $state/mpv_config/after && ! -e $mpv/mpv.conf && $(stat -c %a "$state") == 700 ]]
preview "${install[@]}"
run 0 "${install[@]}" --yes --expect-plan "$id"
assert_report '.applied and [.changes[].key] == ["mpv_config"]'
cmp flight-kit/mpv/deck.conf "$mpv/deck.conf"
grep -Fxq 'include=~~/deck.conf' "$mpv/mpv.conf"
run 0 ./check.sh
assert_report 'all(.actions[]; .status == "present")'

# An older journal must remain usable in place, with no new state or
# silent choice between two different sets of recovery records.
legacy="$HOME/.local/state/starbase-deck"
mv "$state" "$legacy"
run 0 ./check.sh
preview ./uninstall.sh
[[ ! -e $state ]]
mkdir -m 700 "$state"
touch "$state/conflicting"
run 2 ./uninstall.sh --dry-run
[[ -e $state/conflicting && -f $legacy/mpv/after && -f $mpv/mpv.conf ]]
rm "$state/conflicting"
run 0 ./uninstall.sh --yes --expect-plan "$id"
[[ ! -e $mpv/mpv.conf && ! -e $mpv/deck.conf ]]
preview "${install[@]}"
run 0 "${install[@]}" --yes --expect-plan "$id"
[[ -f $state/mpv/after && ! -e $legacy/mpv ]]
preview ./install.sh
run 0 ./install.sh --yes --expect-plan "$id"
assert_report '(.applied | not) and .changes == []'
preview ./uninstall.sh
[[ -f $mpv/mpv.conf && -f $mpv/deck.conf ]]
run 0 ./uninstall.sh --yes --expect-plan "$id"
[[ ! -e $mpv/mpv.conf && ! -e $mpv/deck.conf && $(<"$mpv/personal.conf") == volume=42 ]]

preview "${install[@]}"
run 0 "${install[@]}" --yes --expect-plan "$id"
preview ./uninstall.sh
echo 'keep-open=no' >>"$mpv/mpv.conf"
run 4 ./uninstall.sh --yes --expect-plan "$id"
assert_report '.status == "stale"'
preview ./uninstall.sh
assert_report 'all(.actions[]; .status == "pending")'
run 0 ./uninstall.sh --yes --expect-plan "$id"
[[ $(<"$mpv/mpv.conf") == keep-open=no && ! -e $mpv/deck.conf ]]
echo "Installer review, interruption, resume, rerun and undo passed."
