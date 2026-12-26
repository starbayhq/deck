# Keep Deck and your Flight Kit together

Use this before replacing a machine. One private archive contains the public Deck release, your committed kit and a manifest with both Git revisions, every filename, SHA-256 digest and executable bit. The archive name includes both short revisions, so a Deck update alone gets its own file.

This saves the source needed for setup. Keep [local Git work](personalization.md#keep-local-git-work), account recovery information, private data, installed packages and machine-specific files separately. A fresh installation may still need package mirrors and downloads.

## Check coverage

Run `./tools/recovery-archive.py --coverage --json` to check Snapper configuration for the root mount and the mount containing your home directory. If `snapper.separate_home` is true, check both results. A root snapshot can leave home out.

`configured` means a readable Snapper configuration names that mount. `missing` means none was found. `unknown` means inspection was incomplete. This checks configuration only. Nested subvolumes may have different coverage. Confirm that snapshots exist and keep an independent backup off the PC.

To check a private backup directory, set `vault` to its absolute path. The first command finds the newest Deck archive by modification time. The second reads it and checks its contents using the SHA-256 you saved independently.

```sh
./tools/recovery-archive.py --coverage --output-dir "$vault" --json
./tools/recovery-archive.py --coverage --output-dir "$vault" --sha256 "$sha" --json
```

Check `latest` for `missing`, `unverified` or `verified`. Copying an archive can change its modification time. For tied timestamps, renamed files or older backups, [verify a specific file](#verify-and-recover).

### How recent is the backup?

From a trusted Deck checkout, add `--freshness` to inspect snapshot dates and the last [recorded recovery rehearsal](rehearse-vm.md#rehearse-a-verified-backup). With a known archive digest, add `--against "$kit"` to compare both source checkouts. For an external drive, include its expected mount point.

```sh
./tools/recovery-archive.py --coverage --freshness --json
./tools/recovery-archive.py --coverage --freshness --output-dir "$vault" \
  --require-mount "$mount" --sha256 "$sha" --against "$kit" --json
```

- `snapshots.root` and `snapshots.home` show the newest numbered Snapper entry for each mount, in UTC and whole days. `missing` means no configuration or no saved entries. Inaccessible, ambiguous or invalid results are `unknown`. The tool never requests elevation. A shared mount gives both rows the same result. Check nested subvolumes separately.
- `mount_checked` confirms the required mount point. A missing drive or mismatched checksum blocks the check. Inspect the connected drive to confirm its identity.
- `sources.deck` and `sources.kit` show `current` for matching clean checkouts, `changed` for different commits, `dirty` for unarchived changes or unsupported files and `unknown` for incomplete inspections. Ignored files still need separate coverage.
- `rehearsal` shows the date of the last recorded success. With a verified archive, `matched` and `different` compare its digest to the record. Without one, `recorded` gives a date only. Compare `list_sha256` with your reviewed file list to confirm scope. A missing or unreadable record gives `missing` or `unknown`.

These checks write nothing. A recent snapshot or rehearsal cannot confirm an independent copy of personal data.

## Review and create

Use two trusted Git checkout roots. Pause edits. Review the tracked files in the kit, including images, before archiving. Both checkouts must match their commits, with no staged changes, non-ignored untracked files, symlinks or submodules. Ignored untracked files stay out. The checks compare literal bytes and executable bits, so even a checkout transformed by a Git filter needs review. No checkout hooks, package scripts, fetches or GitHub access are required.

Choose an existing private directory you own with mode `0700`, outside both checkouts, on a filesystem that supports hard links. Use absolute paths without symlinks. Run from Deck.

**For a removable drive**, add `--require-mount "$mount"` inside the `backup` array below and to both directory checks above. Set `mount` to the drive's expected mount point, even if the backup directory is deeper. This refuses a missing mount or a different mount covering the directory. Check the intended drive before preview. A remount or a replacement of the directory between preview and creation requires a fresh plan.

```bash
kit="$HOME/flight-kit"
vault="$HOME/private-backups"
backup=(./tools/recovery-archive.py --flight-kit "$kit" --output-dir "$vault" --json)
preview=$("${backup[@]}") && jq . <<<"$preview"
```

Check `deck_revision`, `kit_revision`, file count and archive name. Only after review, create the archive with the same selection.

```bash
id=$(jq -er 'select(.ready and .status=="pending") | .plan_id' <<<"$preview") &&
  saved=$("${backup[@]}" --apply --expect-plan "$id") &&
  jq . <<<"$saved"
```

The tool checks the selected text with [Deck's privacy checker](private-check.md). This cannot certify that a kit contains no secrets. It stages a private archive, reads it back and compares every file before publishing. Existing archives are left alone. Keep the archive encrypted off the machine. Save its `sha256` independently somewhere you trust, along with a trusted copy of [the standalone verifier](../tools/recovery-archive.py). A digest supplied by the same untrusted source as the archive cannot establish its origin.

## Verify and recover

Try the off-machine copy before relying on it. On a replacement machine, the verifier needs only Python 3.11 or newer on Linux. Use your saved verifier, the path to the backup and the independent digest. To check the original immediately after creation, run these commands.

```bash
archive="$vault/$(jq -er .archive <<<"$saved")"
sha=$(jq -er .sha256 <<<"$saved")
check=(./tools/recovery-archive.py --verify "$archive" --sha256 "$sha" --json)
"${check[@]}"
```

Check the revisions. To recover, choose an **absent** destination in an existing, trusted parent directory. The command below writes files.

```bash
"${check[@]}" --extract "$HOME/recovered"
```

After checking the archive digest and manifest, the verifier writes regular files under `starbay-deck/` and `flight-kit/` in that private directory. It checks the restored bytes and modes. Keep those folders in place if you link settings from them. No installer runs. If extraction is interrupted, inspect the partial directory and retry at a new destination.

Exit 0 means the requested operation completed. A coverage report can succeed even when the PC lacks Snapper or an archive. Exit 2 indicates incorrect arguments, 3 means a check failed, and 4 means the plan changed. Preview again after a change. This tool is for small source trees, with up to 10,000 files and 128 MiB per checkout and in the combined uncompressed backup including the manifest.
