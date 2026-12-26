#!/usr/bin/env bash
# Two disposable local repositories. No access to the owner's history, keys or settings.
set -euo pipefail
cd -P "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT PRIVATE_TERMS
export HOME="$tmp" XDG_STATE_HOME="$tmp/state" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=''
export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.org
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
deck="$tmp/deck" kit="$tmp/private kit" vault="$tmp/vault" new="$tmp/recovered"
mkdir -p "$deck/tools" "$deck/lib" "$kit/nested" "$tmp/template"
mkdir -m700 "$vault"
cp lib/health_state.py "$deck/lib/"
cp tools/{private-check.py,recovery-archive.py,export-release.sh} "$deck/tools/"
printf '%s\n' tools/{private-check.py,recovery-archive.py,export-release.sh,release-files} >"$deck/tools/release-files"
touch "$deck/outside-release"
printf 'mpv\n' >"$kit/packages.list"
touch "$kit/options.list"
printf 'ignored\n' >"$kit/.gitignore"
printf 'literal\n' >"$kit/nested/a file"
chmod +x "$kit/nested/a file"
echo local >"$kit/ignored"
echo '* filter=fixture' >"$kit/.gitattributes"
for repo in "$kit" "$deck"; do
    git init -q --template="$tmp/template" "$repo"
    git -C "$repo" add .
    git -C "$repo" commit -qm fixture
done
git -C "$kit" config filter.fixture.clean "touch '$tmp/hook-ran'; cat"
tool="$deck/tools/recovery-archive.py"
create=(--flight-kit "$kit" --output-dir "$vault")
report="$tmp/report"
expect() {
    local rc=0 status=$1
    shift
    "$tool" --json "$@" >"$report" 2>"$tmp/err" || rc=$?
    if [[ $rc != "$status" ]]; then cat "$report" "$tmp/err" >&2; exit 1; fi
    if grep -qF "$tmp" "$report" "$tmp/err"; then exit 1; fi
}
expect 2 "${create[@]}" --apply
expect 2 --coverage --require-mount "$tmp"
expect 2 --coverage --output-dir "$vault" --apply
expect 2 --coverage --sha256 "$(printf '%064d' 0)"
expect 2 --coverage --freshness --against "$kit"
expect 0 --coverage
jq -e '.status=="coverage" and (.verified|not) and (.snapper.root|IN("configured","missing","unknown"))' "$report" >/dev/null
expect 0 --coverage --output-dir "$vault"
jq -e '.latest=="missing" and (.verified|not)' "$report" >/dev/null
expect 3 --coverage --output-dir "$vault" --sha256 "$(printf '%064d' 0)"
expect 3 "${create[@]}" --require-mount "$tmp"
expect 3 --coverage --output-dir "$vault" --require-mount "$tmp"
python3 -IBS - "$tool" "$tmp" <<'PY'
from pathlib import Path
import runpy
import sys
from unittest.mock import patch

snapper = runpy.run_path(sys.argv[1])["snapper"]
configs = Path(sys.argv[2]) / "configs"
configs.mkdir()
(configs / "root").write_text('SUBVOLUME="/"\n')
assert snapper("/", configs) == dict(root="configured", home="configured", separate_home=False)
assert snapper("/proc", configs) == dict(root="configured", home="missing", separate_home=True)
assert snapper(configs / "absent", configs)["home"] == "unknown"
(configs / "other").write_text('SUBVOLUME="/proc"\n')
snapshots = {}
with patch("subprocess.check_output", side_effect=["0*,\n2,2002-01-02 02:00:00\n1,2001-01-01 01:00:00\n", "0,\n"]):
    assert snapper("/proc", configs, snapshots)["home"] == "configured"
assert snapshots["root"]["time"] == "2002-01-02T02:00:00+00:00" and snapshots["root"]["age_days"] >= 0
assert snapshots["home"]["status"] == "missing"
with patch("subprocess.check_output", side_effect=PermissionError):
    snapper("/", configs, snapshots)
assert snapshots["root"] == snapshots["home"] == {"status": "unknown"}
(configs / "other").write_text("bad\n")
assert snapper("/proc", configs)["home"] == "unknown"
assert snapper("/", configs / "root")["root"] == "unknown"
PY
expect 0 "${create[@]}"
id=$(jq -er 'select(.ready and .status=="pending") | .plan_id' "$report")
[[ -z $(ls -A "$vault") && ! -e $tmp/hook-ran ]]
PRIVATE_TERMS=literal expect 3 "${create[@]}"
chmod 755 "$vault"
expect 3 "${create[@]}"
expect 3 --coverage --output-dir "$vault"
chmod 700 "$vault"
touch "$kit/untracked"
expect 3 "${create[@]}"
rm "$kit/untracked"
echo changed >>"$kit/packages.list"
expect 3 "${create[@]}"
printf 'mpv\n' >"$kit/packages.list"
[[ ! -e $tmp/hook-ran ]]
git -C "$kit" config --unset filter.fixture.clean
git -C "$kit" rm -q --cached options.list
expect 3 "${create[@]}"
git -C "$kit" restore --staged options.list
echo version2 >>"$deck/outside-release"
expect 3 "${create[@]}"
git -C "$deck" commit -qam revision2
expect 4 "${create[@]}" --apply --expect-plan "$id"
[[ -z $(ls -A "$vault") ]]
expect 0 "${create[@]}"
id=$(jq -er '.plan_id' "$report")
expect 0 "${create[@]}" --apply --expect-plan "$id"
digest=$(jq -er 'select(.verified and .status=="created") | .sha256' "$report")
archive="$vault/$(jq -er '.archive' "$report")"
d=$(git -C "$deck" rev-parse HEAD)
k=$(git -C "$kit" rev-parse HEAD)
[[ $archive == "$vault/rebuild-${d:0:12}-${k:0:12}.tar.gz" && $(stat -c %a "$archive") == 600 ]]
expect 3 "${create[@]}" --apply --expect-plan "$id"
mount_at=$(findmnt -n -o TARGET -T "$vault")
status=(--coverage --output-dir "$vault" --require-mount "$mount_at")
expect 0 "${status[@]}"
jq -e '.latest=="unverified" and .mount_checked and (.verified|not)' "$report" >/dev/null
expect 0 "${status[@]}" --sha256 "$digest"
jq -e '.latest=="verified" and .verified and .mount_checked' "$report" >/dev/null
# No host snapshot queries. Only the disposable archive, checkouts and state directory are used.
python3 -IBS - "$tool" "$kit" "$vault" "$digest" <<'PY'
from argparse import Namespace
from pathlib import Path
import os
import runpy
import sys
from unittest.mock import patch

_, tool, kit, vault, sha = sys.argv
api = runpy.run_path(tool)
args = Namespace(against=Path(kit), freshness=True, sha256=sha)
state = Path(os.environ["XDG_STATE_HOME"])
with patch.dict(api["snapper"].__globals__, latest_snapshot=lambda _: {"status": "unknown"}):
    def report():
        return api["coverage"](args, Path(vault))

    initial = report()
    assert initial["sources"] == {"kit": "current", "deck": "current"}
    assert initial["rehearsal"]["status"] == "missing" and not state.exists()
    api["rehearsal"](sha, Path(kit) / "packages.list")
    record = report()["rehearsal"]
    assert record["status"] == "matched" and record["age_days"] == 0
    assert api["rehearsal"]("0" * 64)["status"] == "different"
    receipt = state / "starbay-deck/doctor/rehearsal.json"
    assert receipt.stat().st_mode & 0o777 == 0o600 and kit not in receipt.read_text()
    receipt.write_text("{}")
    other = Path(kit) / "untracked"
    other.touch()
    result = report()
    assert result["rehearsal"]["status"] == "unknown" and result["sources"]["kit"] == "dirty"
    other.unlink()
    assert api["source_status"](Path(kit), "0" * 40) == "changed"
PY
# A newer archive must not inherit verification of an earlier digest.
newer="$vault/rebuild-111111111111-222222222222.tar.gz"
touch -d '2 hours' "$newer"
expect 3 "${status[@]}" --sha256 "$digest"
touch -r "$archive" "$newer"
expect 3 "${status[@]}"
rm "$newer"
ln -s "$archive" "$newer"
expect 3 "${status[@]}"
rm "$newer"
# Replacing a reviewed vault or dropping its mount constraint invalidates the plan.
guarded="$tmp/guarded"
mkdir -m700 "$guarded"
guard=(--flight-kit "$kit" --output-dir "$guarded" --require-mount "$mount_at")
expect 0 "${guard[@]}"
guard_id=$(jq -er 'select(.mount_checked) | .plan_id' "$report")
expect 4 --flight-kit "$kit" --output-dir "$guarded" --apply --expect-plan "$guard_id"
mv "$guarded" "$tmp/previous"
mkdir -m700 "$guarded"
expect 4 "${guard[@]}" --apply --expect-plan "$guard_id"
[[ -z $(ls -A "$guarded") ]]
expect 0 "${guard[@]}"
guard_id=$(jq -er .plan_id "$report")
expect 0 "${guard[@]}" --apply --expect-plan "$guard_id"
jq -e '.mount_checked and .verified and .status=="created"' "$report" >/dev/null
[[ -f $guarded/${archive##*/} ]]
verify=(--verify "$archive" --sha256 "$digest")
expect 0 "${verify[@]}"
jq -e --arg d "$d" --arg k "$k" '.verified and .deck_revision==$d and .kit_revision==$k' "$report" >/dev/null
expect 3 --verify "$archive" --sha256 "$(printf '%064d' 0)" --extract "$new"
[[ ! -e $new ]]
cp "$tool" "$tmp/standalone"
tool="$tmp/standalone"
expect 0 "${verify[@]}" --extract "$new"
expect 3 "${verify[@]}" --extract "$new"
[[ -x "$new/flight-kit/nested/a file" && ! -e $new/flight-kit/ignored && ! -e $new/flight-kit/.git ]]
cmp "$kit/nested/a file" "$new/flight-kit/nested/a file"
"$deck/tools/export-release.sh" | tar -xzf - -C "$tmp"
diff -qr "$tmp/starbay-deck" "$new/starbay-deck"
ln -s "$tmp/no-such" "$tmp/link"
expect 3 "${verify[@]}" --extract "$tmp/link"
[[ -L $tmp/link && ! -e $tmp/no-such ]]
# Recomputing an outer digest must not bypass the manifest or path checks.
python3 -IBS - "$archive" "$tmp" <<'PY'
import io
from pathlib import Path
import sys
import tarfile
for change in ("contents", "mode", "duplicate", "missing", "link", "parent", "absolute"):
    with tarfile.open(sys.argv[1]) as src, tarfile.open(Path(sys.argv[2]) / (change + ".bad"), "w:gz") as out:
        for entry in src:
            data = src.extractfile(entry).read()
            if entry.name == "flight-kit/packages.list":
                if change == "contents":
                    data = b"x" * entry.size
                if change == "mode":
                    entry.mode = 0o755
                if change == "duplicate":
                    out.addfile(entry, io.BytesIO(data))
                if change == "missing":
                    continue
                if change == "link":
                    entry.type, entry.linkname, entry.size = tarfile.SYMTYPE, "options.list", 0
                if change == "parent":
                    entry.name = "flight-kit/../../escaped"
                if change == "absolute":
                    entry.name = sys.argv[2] + "/escaped"
            out.addfile(entry, io.BytesIO(data))
PY
for bad in "$tmp"/*.bad; do
    sum=$(sha256sum <"$bad")
    expect 3 --verify "$bad" --sha256 "${sum%% *}" --extract "$tmp/other"
    [[ ! -e $tmp/other && ! -e $tmp/escaped ]]
done
tool="$deck/tools/recovery-archive.py"
ln -s options.list "$kit/link"
git -C "$kit" add link
git -C "$kit" commit -qm link
expect 3 "${create[@]}"
echo 'Source backup, staged and local edits, stale plans, privacy, checksums and safe recovery passed.'
