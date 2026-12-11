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

# Normalize the controls value (upstream passed it to kubescape as a single
# quoted argument)
if [ -n "${INPUT_CONTROLS}" ]; then
  controls=""
  set -f
  IFS=','
  set -- "${INPUT_CONTROLS}"
  set +f
  unset IFS
  for control in "$@"; do
    control=$(echo "${control}" | xargs) # Remove leading/trailing whitespaces
    controls="${controls}${control},"
  done
  controls="${controls%?}"
fi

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

# If account ID is empty, we load artifacts from the local path, otherwise we
# load from the cloud (this will enable custom framework support)
# TODO: include artifacts option once https://github.com/kubescape/kubescape/issues/1040 is resolved
artifacts_path="/home/ks/.kubescape"

if [ -n "${INPUT_FAILEDTHRESHOLD}" ] && [ -n "${INPUT_COMPLIANCETHRESHOLD}" ]; then
  echo "Both failedThreshold and complianceThreshold are specified. Please specify either one of them or neither"
  exit 1
fi

# Build the kubescape command as positional parameters, so every value stays a
# single, literal argument and nothing is re-evaluated by the shell.
set -- scan

echo "image is <${INPUT_IMAGE}>"
use_registry_auth="false"
if [ -n "${INPUT_IMAGE}" ]; then
  # By default, assume we are not authenticated. This means we can pull public
  # images from the container runtime daemon
  image_arg="${INPUT_IMAGE}"

  set -- "$@" image
  if [ -n "${INPUT_REGISTRYUSERNAME}" ] && [ -n "${INPUT_REGISTRYPASSWORD}" ]; then
    use_registry_auth="true"
    set -- "$@" "--username=${INPUT_REGISTRYUSERNAME}" "--password=${INPUT_REGISTRYPASSWORD}"

    # When trying to authenticate, we cannot assume that the runner has access
    # to an *authenticated* container runtime daemon, so we should always try
    # to pull images from the registry
    image_arg="registry://${image_arg}"
  else
    echo "NOTICE: Received no registry credentials, pulling without authentication."
    printf "Hint: If you provide credentials, make sure you include both the username and password.\n\n"
  fi
  if [ "${use_registry_auth}" = "true" ]; then
    echo "Scan subcommand: image --username=*** --password=***"
  else
    echo "Scan subcommand: image"
  fi
fi

if [ -n "${INPUT_FRAMEWORKS}" ]; then
  # shellcheck disable=SC2086
  set -- "$@" framework ${INPUT_FRAMEWORKS}
fi

if [ -n "${INPUT_CONTROLS}" ]; then
  set -- "$@" control "${controls}"
fi

if [ -n "${INPUT_IMAGE}" ]; then
  set -- "$@" "${image_arg}"
elif [ -n "${INPUT_FILES}" ]; then
  # Unquoted on purpose: a whitespace-separated list of paths/globs, as upstream
  # shellcheck disable=SC2086
  set -- "$@" ${INPUT_FILES}
else
  set -- "$@" .
fi

[ -n "${INPUT_ACCOUNT}" ] && set -- "$@" --account "${INPUT_ACCOUNT}"
[ -n "${INPUT_ACCESSKEY}" ] && set -- "$@" --access-key "${INPUT_ACCESSKEY}"
[ -n "${INPUT_SERVER}" ] && set -- "$@" --server "${INPUT_SERVER}"
[ -n "${INPUT_FAILEDTHRESHOLD}" ] && set -- "$@" --fail-threshold "${INPUT_FAILEDTHRESHOLD}"
[ -n "${INPUT_COMPLIANCETHRESHOLD}" ] && set -- "$@" --compliance-threshold "${INPUT_COMPLIANCETHRESHOLD}"

# When a user requests to fix files, the action should not fail because the
# results exceed severity. This is subject to change in the future.
# Image scans always honor the severity threshold.
if [ -n "${INPUT_SEVERITYTHRESHOLD}" ]; then
  if [ -n "${INPUT_IMAGE}" ] || [ "${should_fix_files}" = "false" ]; then
    set -- "$@" --severity-threshold "${INPUT_SEVERITYTHRESHOLD}"
  fi
fi

set -- "$@" --format "${output_formats}" --output "${output_file}"

if [ -n "${INPUT_VERBOSE}" ] && [ "${INPUT_VERBOSE}" != "false" ]; then
  set -- "$@" --verbose
fi

[ -n "${INPUT_EXCEPTIONS}" ] && set -- "$@" --exceptions "${INPUT_EXCEPTIONS}"
[ -n "${INPUT_CONTROLSCONFIG}" ] && set -- "$@" --controls-config "${INPUT_CONTROLSCONFIG}"

: "${artifacts_path}"

echo "kubescape $*"
kubescape "$@"

if [ "$should_fix_files" = "true" ]; then
  kubescape fix --no-confirm "${output_file}.json"
fi
