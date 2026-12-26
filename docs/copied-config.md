# Upgrade one copied setting

Use [copied-config.sh](../tools/copied-config.sh) for a plain configuration file you copied into your home directory. This optional tool runs as your user with Python 3. It never runs a service command. Keep linked settings in the source that owns them, and use Deck's [normal recovery](installation.md#interruptions-and-removal) for files managed by the installer.

## Preview

Find the exact previous template in a trusted release or backup. Never use the live file as the old template. Doing that would make local edits look like a clean match. Read the proposed template and compare the versions locally. For example, from Deck with two trusted versions of a setting:

```bash
copy=(--old "$HOME/templates/v1/example.conf"
      --new "$HOME/templates/v2/example.conf"
      --target "$HOME/.config/example/settings.conf")
./tools/copied-config.sh "${copy[@]}" --json
```

| What Deck finds | Result |
| --- | --- |
| The copy matches the proposed template | `current`. No change or claim of ownership. |
| It matches the previous template only | `pending`. Review the new version before applying. |
| It differs from both or is missing | `preserved`. Keep the edits or removal. |
| A path includes a link, `..`, or a shared file | `preserved`. Review the paths separately. |
| The original template is unavailable or the recovery location is unsafe | Inspection stops. Never guess the old version. |

The preview writes nothing. It omits paths and file contents from the report. Use ordinary files and absolute paths under your own home for the target and recovery area. Both the preview and apply leave executable files, extended attributes and custom access control lists alone.

## Apply and undo

Only a pending preview provides a plan ID. After reviewing that preview, set `id` to its `plan_id` and repeat the same arguments.

```bash
./tools/copied-config.sh "${copy[@]}" --apply --expect-plan "$id" --json
```

The helper saves the previous bytes, replaces the copy by rename in the same directory and checks its bytes, group and permissions. Exit 0 means a successful preview or verified change. Exit 2 indicates incorrect usage, 3 means blocked or preserved, and 4 means a stale plan. On exit 1, check what happened before retrying. Close conflicting editors during changes. Follow the app's own instructions for when to reload.

Preview undo separately, then use that preview's ID only if you approve it.

```bash
./tools/copied-config.sh "${copy[@]}" --undo --json
./tools/copied-config.sh "${copy[@]}" --undo --apply --expect-plan "$undo_id" --json
```

Undo works only for the most recent unchanged copy. If you no longer have the templates, you can omit both `--old` and `--new` on **both** undo commands. A changed or replaced copy stays in place.

Recovery records are private files under `$XDG_STATE_HOME/starbay-deck/copied-config` (normally `~/.local/state/starbay-deck/copied-config`). Each contains a checksum line followed by the exact previous bytes. Undo removes only the matching record after verification. Older upgrades or an interrupted write can leave additional records for manual review. Keep them private. The tool never replays a chain of changes.
