#!/usr/bin/env bash
#
# Unpacks the AI Scan distribution tarball and checks its entry point.
#
# Prints the package directory — the only thing written to stdout — on
# success. This is the single source of truth for where the bundle
# landed: callers capture it rather than reconstructing the path.
# Diagnostics go to stderr.
#
# Usage:
#   unpack.sh <work-dir> <tarball>
#
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: $0 <work-dir> <tarball>" >&2
  exit 2
fi

work_dir="$1"
tarball="$2"
package_dir="${work_dir}/argus-core-package"

mkdir -p "${package_dir}"
tar -xJf "${tarball}" -C "${package_dir}"
argus_bundle="${package_dir}/argus.mjs"
if [ ! -f "${argus_bundle}" ]; then
  echo "unpack.sh: ${tarball} is not an AI Scan Node bundle archive (expected argus.mjs)." >&2
  exit 1
fi

echo "${package_dir}"
