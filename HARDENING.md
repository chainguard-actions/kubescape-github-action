<!-- markdownlint-disable -->

# Hardening Report: kubescape--github-action/v3.0.21

> This file was generated automatically by the hardening agent.

**Policy SHA:** `374911c4be584df24e6da57af2d990570ef0f859`

**Test Policy SHA:** `843adf9e4b8f85d0c08b27b9d0b09dd094b54702`

**Harden Agent Version:** `2`

Action **kubescape--github-action/v3.0.21** was hardened automatically. 1 finding(s) were identified and resolved across 1 iteration(s).

## Findings Fixed

### script-injection (severity: high)

Rule (b): the Docker entrypoint builds command strings from workflow-controlled inputs, then runs them with eval. Line 166 is `eval "${scan_command}"` and line 170 is `eval "${fix_command}"`. The inputs arrive as INPUT_* environment variables: INPUT_FILES, INPUT_FRAMEWORKS, INPUT_CONTROLS, INPUT_EXCEPTIONS, INPUT_CONTROLSCONFIG, INPUT_OUTPUTFILE, INPUT_FORMAT, INPUT_ACCOUNT, INPUT_ACCESSKEY, INPUT_SERVER, the threshold inputs, INPUT_IMAGE, INPUT_REGISTRYUSERNAME and INPUT_REGISTRYPASSWORD. They are joined into scan_command and fix_command without quoting. eval makes the shell parse the joined string again, so a value containing ;, |, $(...) or backticks runs arbitrary commands inside the action container. Build the command as an argument list with set -- "$@" ... and run it directly without eval.

Locations:

- `entrypoint.sh:166`
- `entrypoint.sh:170`

## Iteration Notes

### Iteration 1

**Fixes applied:** script-injection

**Notes:**

I rewrote entrypoint.sh so it no longer uses eval. The image ships only busybox, so the script stays POSIX sh with the #!/busybox/sh shebang. Both commands are now built as argument lists with set -- "$@" ... and run directly as "$@". The fix step became a direct `kubescape fix --no-confirm "${output_file}.json"`.

Single values are each passed as one quoted argument: outputFile, format, account, accessKey, server, the thresholds, exceptions, controlsConfig, image and the registry username/password. `files` and `frameworks` are still split on whitespace (globs included) as upstream did, using an unquoted expansion; nothing in them is evaluated.

Controls are split on commas, each one trimmed with sed (instead of xargs, which can't handle quotes), and passed to kubescape as one comma-joined argument. Upstream's eval also produced one argument here, so the behaviour is the same.

The log line now prints the arguments with $* instead of the old command string. Like upstream's echo, it still includes the registry password.

Not in the findings: I also pinned the Dockerfile base image to quay.io/kubescape/kubescape-cli:v3.0.21@sha256:591954e4... and kept entrypoint.sh executable.

The new script has not been run or tested.

