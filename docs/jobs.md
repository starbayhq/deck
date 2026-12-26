# Manage a background job

Use [jobs.py](../tools/jobs.py) from a **trusted** working directory when a command needs to keep running after the terminal closes. For a build you will wait for, use [a foreground budget](doctor.md#limit-a-foreground-job). Both require a running systemd user manager.

## Preview and start

Set `deck` to your trusted Deck checkout. Choose limits that fit inside the available memory and the calling slice. For example, preview a one-minute test job.

```bash
job="$deck/tools/jobs.py"
budget=(--high 512M --max 1G --swap 0 --seconds 60)
"$job" preview "${budget[@]}" --json -- sleep 45
```

Preview validates the options without running anything. Use whole M or G values with the high threshold below the cap. Swap can also be zero. The lifetime is 1 to 86400 seconds. Review the command as well. Only `start` launches it.

For a busy desktop, add `--capacity` to `preview` and `start` before the command separator. Inspect `capacity.advice`. The [memory check](doctor.md#limit-a-foreground-job) runs each time. A `review` result exits 1 and an `unavailable` result exits 3. In either case a requested start returns `blocked` without launching a service or creating a job record.

```bash
started=$("$job" start "${budget[@]}" --json -- sleep 45) &&
  id=$(jq -er .id <<<"$started")
"$job" list
"$job" status "$id" --json
```

Give the helper a command that stays in the foreground. Arguments pass literally. The command inherits the working directory, HOME and PATH with a fixed C.UTF-8 locale. It receives no other caller environment, shell startup hook or interactive input. The program can still read your files, load project settings and access the network. Bind servers to loopback explicitly. Keep secrets out of arguments and logs.

Each job gets a temporary user service in the caller's slice. A parent cap can still stop it. The service stops on expiry or when the user manager shuts down, which can happen at logout. The helper never enables services or changes login settings.

## Inspect and stop

While running, `usage` includes available memory, peak and swap bytes, CPU nanoseconds and task count. `status` can succeed even when the command failed. Use `"$job" verify "$id" --json` to require `finished` with `exit_code` zero. Exit 1 means the job is still running or did not succeed.

For an HTTP preview, bind the server explicitly to `127.0.0.1`. Before sharing its URL, run `"$job" verify "$id" --port 5173 --json` with the actual port. This checks that the job is running, every listener on that port belongs to its service and loopback address, and a direct GET of `/` returns 2xx within three seconds. It follows no redirects. Exit 1 means the preview isn't ready. Inspect `http` and the private log before starting another server.

The command's combined output and private state stay in `${XDG_STATE_HOME:-$HOME/.local/state}/starbay-deck/jobs/$id/`. Read `output.log` locally. Logs can grow, and remain after the service stops. Remove only a finished job's directory when you no longer need it.

```bash
"$job" stop "$id" --json
```

Stop checks the recorded service invocation and process identity first. When the worker exits, systemd stops the remaining processes in that service, including detached children. Separately launched services have their own lifetime. An interrupted job may lack a final result. Review an unverified or unavailable record before taking further action.

Every command accepts `--json`. Exit 2 indicates incorrect usage. Exit 3 means launch, inspection or control could not be verified. The helper reports the command's own exit code in its record.
