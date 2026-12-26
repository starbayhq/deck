# Check a checkout for private data

Before sharing a change, run the check from a trusted Deck copy. Choose the root of the Git checkout you want to inspect. Use `.` for Deck itself.

```sh
./tools/private-check.sh "$HOME/flight-kit"
./tools/private-check.sh --staged "$HOME/flight-kit"
```

The first command checks tracked files as they are on disk. The second checks the whole index, including partially staged files exactly as Git would commit them. Run both before publishing. The tool only reads local files. It never stages anything, downloads missing objects, runs project commands or installs a hook.

- **Exit 0** means the check completed without a match.
- **Exit 1** lists possible matches by relative filename and line number. Inspect each one locally. The text itself stays out of the report. A matching filename appears as `[private path]:0`. Other filenames can still identify a project, so keep the report local.
- **Exit 2** means the check could not finish. Confirm the arguments and permissions. Use a real checkout root without linked directories, unresolved conflicts, submodules or special files.

It checks for common private key headers, token formats, credentials in URLs, personal home paths, private IPv4 addresses and tailnet names. Public examples and Deck's synthetic guest paths have narrow exceptions. To also catch local names, supply `PRIVATE_TERMS` through your environment. Put one literal substring on each line. Matching ignores ASCII case and blank lines. Keep terms outside Git and shell history.

A symbolic link is checked as text. Its target is never opened. The working copy check skips tracked deletions. Both checks skip binary contents with a NUL in the first buffer, untracked files and Git history. A text line of 8 MiB or more stops the scan. An exported release without Git metadata can run this tool against a checkout, but cannot scan itself.

A clean result cannot rule out private data. Review the staged change, filenames, images and archives yourself. If a credential was exposed, revoke it with its provider.
