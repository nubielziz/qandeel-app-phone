#!/usr/bin/env bash
# Builds a release APK on a build machine of GitHub: `tool/build_apk.sh <what "flutter build apk" is to be told>`.
# Those machines share their addresses, so Maven Central now and then turns them away for a while (429). Such a build is tried
# again after a pause; one that fails for any other reason is not.
set -euo pipefail

output="${RUNNER_TEMP:-/tmp}/output"
for pause in 60 120 240 0; do
  if flutter build apk --release "$@" 2>&1 | tee "$output"; then
    exit 0
  fi
  if [ "$pause" = 0 ] || ! grep -qE 'Could not (GET|HEAD|resolve|download)|Connection (reset|timed out)' "$output"; then
    exit 1
  fi
  echo "A download was refused. The next try is in $pause seconds."
  sleep "$pause"
done
