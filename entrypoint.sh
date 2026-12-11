#!/busybox/sh

# Checks if `string` contains `substring`.
#
# Arguments:
#   String to check.
#
# Returns:
#   0 if `string` contains `substring`, otherwise 1.
contains() {
  case "$1" in
    *$2*) return 0 ;;
    *) return 1 ;;
  esac
}

set -e

# Kubescape uses the client name to make a request for checking for updates
export KS_CLIENT="github_actions"

if [ -n "${INPUT_FRAMEWORKS}" ] && [ -n "${INPUT_CONTROLS}" ]; then
  echo "Framework and Control are specified. Please specify either one of them"
  exit 1
fi

if [ -z "${INPUT_FRAMEWORKS}" ] && [ -z "${INPUT_CONTROLS}" ] && [ -z "${INPUT_IMAGE}" ]; then
  echo "Scannign scope is not specified. Scanning all frameworks"
  INPUT_FRAMEWORKS="all"
fi


if [ -n "${INPUT_FRAMEWORKS}" ] && [ -n "${INPUT_IMAGE}" ] || [ -n "${INPUT_CONTROLS}" ] && [ -n "${INPUT_IMAGE}" ] ; then
  errmsg="Image and Framework / Control are specified. Kubescape does not support scanning both at the moment."
  errmsg="${errmsg} Please specify either one of them or neither."
  echo "${errmsg}"
  exit 1
fi

if [ -n "${INPUT_IMAGE}" ] && [ "${INPUT_FIXFILES}" = "true" ]; then
  errmsg="The run requests both an image scan and file fix suggestions. Kubescape does not support fixing image scan results at the moment."
  errmsg="${errmsg} Please specify either one of them or neither."
  echo "${errmsg}"
  exit 1
fi

# Split the controls by comma, trim each control and join them back with
# commas. The result is passed to kubescape as a single argument (upstream
# quoted the controls and evaluated the string, which produced a single
# comma-joined argument).
controls=""
if [ -n "${INPUT_CONTROLS}" ]; then
  set -f
  IFS=','
  # shellcheck disable=SC2086
  set -- ${INPUT_CONTROLS}
  set +f
  unset IFS
  for control in "$@"; do
    control=$(printf '%s' "${control}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//') # Remove leading/trailing whitespaces
    controls="${controls}${control},"
  done
  controls="${controls%?}"
fi

scan_input="${INPUT_FILES}"

output_formats="${INPUT_FORMAT}"
have_json_format="false"
if [ -n "${output_formats}" ] && contains "${output_formats}" "json"; then
  have_json_format="true"
fi

should_fix_files="false"
if [ "${INPUT_FIXFILES}" = "true" ]; then
  should_fix_files="true"
fi

# If a user requested Kubescape to fix their files, but forgot to ask for JSON
# output, do it for them
if [ "${should_fix_files}" = "true" ] && [ "${have_json_format}" != "true" ]; then
  output_formats="${output_formats},json"
fi

output_file=$([ -n "${INPUT_OUTPUTFILE}" ] && echo "${INPUT_OUTPUTFILE}" || echo "results")

if [ -n "${INPUT_FAILEDTHRESHOLD}" ] && [ -n "${INPUT_COMPLIANCETHRESHOLD}" ]; then
  echo "Both failedThreshold and complianceThreshold are specified. Please specify either one of them or neither"
  exit 1
fi

# When a user requests to fix files, the action should not fail because the
# results exceed severity. This is subject to change in the future.
severity_threshold=""
if [ -n "${INPUT_SEVERITYTHRESHOLD}" ] && [ "${should_fix_files}" = "false" ]; then
  severity_threshold="${INPUT_SEVERITYTHRESHOLD}"
fi

# Handle image scanning request
use_auth="false"
image_arg=""
echo "image is <${INPUT_IMAGE}>"
if [ -n "${INPUT_IMAGE}" ]; then

  # By default, assume we are not authenticated. This means we can pull public
  # images from the container runtime daemon
  image_arg="${INPUT_IMAGE}"

  severity_threshold="${INPUT_SEVERITYTHRESHOLD}"

  if [ -n "${INPUT_REGISTRYUSERNAME}" ] && [ -n "${INPUT_REGISTRYPASSWORD}" ]; then
    use_auth="true"

    # When trying to authenticate, we cannot assume that the runner has access
    # to an *authenticated* container runtime daemon, so we should always try
    # to pull images from the registry
    image_arg="registry://${image_arg}"
  else
    echo "NOTICE: Received no registry credentials, pulling without authentication."
    printf "Hint: If you provide credentials, make sure you include both the username and password.\n\n"
  fi

  echo "Scan subcommand: image"
fi

# Build the scan command as a positional argument list and run it directly
# (no eval), so input values are never re-parsed by the shell.
# TODO: include artifacts_opt once https://github.com/kubescape/kubescape/issues/1040 is resolved
set -- kubescape scan

if [ -n "${INPUT_IMAGE}" ]; then
  set -- "$@" image
  if [ "${use_auth}" = "true" ]; then
    set -- "$@" "--username=${INPUT_REGISTRYUSERNAME}" "--password=${INPUT_REGISTRYPASSWORD}"
  fi
fi

if [ -n "${INPUT_FRAMEWORKS}" ]; then
  # Whitespace separated list, split as upstream did
  # shellcheck disable=SC2086
  set -- "$@" framework ${INPUT_FRAMEWORKS}
fi

if [ -n "${INPUT_CONTROLS}" ]; then
  set -- "$@" control "${controls}"
fi

if [ -n "${INPUT_IMAGE}" ]; then
  set -- "$@" "${image_arg}"
elif [ -n "${scan_input}" ]; then
  # Whitespace separated list of paths (globs allowed), split as upstream did
  # shellcheck disable=SC2086
  set -- "$@" ${scan_input}
else
  set -- "$@" .
fi

if [ -n "${INPUT_ACCOUNT}" ]; then set -- "$@" --account "${INPUT_ACCOUNT}"; fi
if [ -n "${INPUT_ACCESSKEY}" ]; then set -- "$@" --access-key "${INPUT_ACCESSKEY}"; fi
if [ -n "${INPUT_SERVER}" ]; then set -- "$@" --server "${INPUT_SERVER}"; fi
if [ -n "${INPUT_FAILEDTHRESHOLD}" ]; then set -- "$@" --fail-threshold "${INPUT_FAILEDTHRESHOLD}"; fi
if [ -n "${INPUT_COMPLIANCETHRESHOLD}" ]; then set -- "$@" --compliance-threshold "${INPUT_COMPLIANCETHRESHOLD}"; fi
if [ -n "${severity_threshold}" ]; then set -- "$@" --severity-threshold "${severity_threshold}"; fi

set -- "$@" --format "${output_formats}" --output "${output_file}"

if [ -n "${INPUT_VERBOSE}" ] && [ "${INPUT_VERBOSE}" != "false" ]; then
  set -- "$@" --verbose
fi

if [ -n "${INPUT_EXCEPTIONS}" ]; then set -- "$@" --exceptions "${INPUT_EXCEPTIONS}"; fi
if [ -n "${INPUT_CONTROLSCONFIG}" ]; then set -- "$@" --controls-config "${INPUT_CONTROLSCONFIG}"; fi

echo "$*"
"$@"

if [ "$should_fix_files" = "true" ]; then
  kubescape fix --no-confirm "${output_file}.json"
fi
