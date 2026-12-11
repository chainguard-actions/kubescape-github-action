<!-- markdownlint-disable -->

# Hardening Report: kubescape--github-action/v3.0.4

> This file was generated automatically by the hardening agent.

**Policy SHA:** `374911c4be584df24e6da57af2d990570ef0f859`

**Test Policy SHA:** `843adf9e4b8f85d0c08b27b9d0b09dd094b54702`

**Harden Agent Version:** `2`

Action **kubescape--github-action/v3.0.4** was hardened automatically. 1 finding(s) were identified and resolved across 1 iteration(s).

## Findings Fixed

### script-injection (severity: high)

Rule (b): the Docker entrypoint script joins workflow-controlled inputs into one command string and runs it with eval. It reads these inputs without quoting or escaping: INPUT_FRAMEWORKS, INPUT_CONTROLS, INPUT_FILES, INPUT_FORMAT, INPUT_EXCEPTIONS, INPUT_CONTROLSCONFIG, INPUT_OUTPUTFILE, INPUT_ACCOUNT, INPUT_ACCESSKEY, INPUT_SERVER, the threshold inputs, INPUT_IMAGE, INPUT_REGISTRYUSERNAME and INPUT_REGISTRYPASSWORD. Offending line: `eval "${scan_command}"`. The shell then re-parses the string, so any ';', '|', '&', backticks or $(...) in an input run as commands. The second line has the same problem: `eval "${fix_command}"` runs a string built from INPUT_OUTPUTFILE. Fix: build the command as an argument list (set -- ...) and run it directly without eval.

Locations:

- `entrypoint.sh:166`
- `entrypoint.sh:170`

## Iteration Notes

### Iteration 1

**Fixes applied:** script-injection

**Notes:**

I rewrote entrypoint.sh so it no longer uses eval. The script still runs under POSIX busybox sh. Both kubescape commands are now built with `set -- "$@" ...` and run directly with "$@". Single-value inputs are now separate double-quoted arguments: account, access key, server, the thresholds, format, output file, exceptions, controls config, image, and registry username/password (as `--username=` / `--password=`). The fix step now calls `kubescape fix --no-confirm "${output_file}.json"` directly. Controls are trimmed and comma-joined into one argument, which matches what upstream's eval of the quoted string produced. Frameworks and files stay unquoted on purpose, so they still split on whitespace and expand globs as upstream did. No value is evaluated, so ';', '|', '&', backticks and $(...) in an input are passed as plain text. One small difference from upstream: the eval honoured quotes inside the frameworks and files values, and the new split does not, so a path with a space in it can no longer be quoted. The changes have not been run or tested.

