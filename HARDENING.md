<!-- markdownlint-disable -->

# Hardening Report: kubescape--github-action/v3.0.5

> This file was generated automatically by the hardening agent.

**Policy SHA:** `374911c4be584df24e6da57af2d990570ef0f859`

**Test Policy SHA:** `843adf9e4b8f85d0c08b27b9d0b09dd094b54702`

**Harden Agent Version:** `2`

Action **kubescape--github-action/v3.0.5** was hardened automatically. 1 finding(s) were identified and resolved across 1 iteration(s).

## Findings Fixed

### script-injection (severity: high)

The Docker action's entrypoint script runs a command string built from unsanitized action inputs through eval. Line 166 is `eval "${scan_command}"`. The scan_command string is put together from INPUT_FRAMEWORKS, INPUT_CONTROLS, INPUT_FILES, INPUT_IMAGE, INPUT_ACCOUNT, INPUT_ACCESSKEY, INPUT_SERVER, INPUT_FAILEDTHRESHOLD, INPUT_COMPLIANCETHRESHOLD, INPUT_SEVERITYTHRESHOLD, INPUT_FORMAT, INPUT_OUTPUTFILE, INPUT_EXCEPTIONS, INPUT_CONTROLSCONFIG, INPUT_REGISTRYUSERNAME and INPUT_REGISTRYPASSWORD. The shell parses these values again when eval runs, so any metacharacters in them (;, |, &, $(...), backticks) are executed as commands. Line 170, `eval "${fix_command}"`, has the same problem: fix_command contains INPUT_OUTPUTFILE. Fix: build the arguments with set -- and quote each one, then call kubescape directly without eval.

Locations:

- `entrypoint.sh:166`
- `entrypoint.sh:170`

## Iteration Notes

### Iteration 1

**Fixes applied:** script-injection

**Notes:**

Rewrote entrypoint.sh (busybox /bin/sh, POSIX only) to build the kubescape arguments with `set --` and call `kubescape "$@"` directly. Both evals are gone, and `kubescape fix --no-confirm "${output_file}.json"` now runs without eval too. Each single-value input (account, access key, server, thresholds, format, output, exceptions, controls-config, image, and registry --username=/--password=) is passed as one quoted argument. The controls value is still trimmed with xargs as upstream did and passed as one argument. The frameworks and files inputs are still split on whitespace through unquoted expansion, as upstream's split worked, but nothing in them is evaluated. All other upstream behavior is kept: image scans always apply the severity threshold, file-fix runs drop it, the JSON format is added when fixing files, and the validations are unchanged. The printed command still shows the arguments, as upstream did. The Scan subcommand line now hides the registry credentials.

