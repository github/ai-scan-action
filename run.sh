#!/usr/bin/env bash
#
# AI Scan core runner. Resolves the Copilot CLI and invokes AI Scan
# core from an already-unpacked package directory (see `unpack.sh`,
# which does the tarball extraction). This
# runner does not inspect the CLI's inputs — the CLI reads everything
# it needs from the environment.
#
# The bundle (`argus.mjs`) runs on Node.js 22, provisioned by `action.yml`.
#
# The bundle reports the Copilot CLI version required by AI Scan. This
# runner downloads that exact version's standalone Linux x64 executable from
# the github/copilot-cli releases into an isolated directory.
#
# Usage:
#   run.sh <work-dir> <package-dir>
#
# Environment:
#   RUNNER_OS,           Set by the GitHub Actions runner. Only Linux
#   RUNNER_ARCH          X64 is supported.
#   GITHUB_TOKEN         Forwarded to AI Scan for the Octokit client
#                        and used as the default Copilot credential.
#   ARGUS_COPILOT_TOKEN  Optional Copilot-only credential.
#   ARGUS_COPILOT_INTEGRATION_ID
#                        Optional integration ID for Copilot requests.
# The remaining values are required by the CLI and forwarded verbatim:
#   GITHUB_REPOSITORY,   Populated by the GitHub Actions runner; the
#   GITHUB_REF,          CLI reads them directly to plumb Code Scanning
#   GITHUB_SHA,          wiring and the checkout root through.
#   GITHUB_WORKSPACE
#   ARGUS_SOURCE_ROOT    Subdirectory of the checkout to scan, relative
#                        to GITHUB_WORKSPACE. The action defaults it to
#                        `.` (scan the whole checkout).
#   ARGUS_BASELINE_REF   Baseline git ref reverify compares against.
#                        The action defaults it to the ref being
#                        built (`github.ref`); ignored for PR scans.
#   CODE_SCANNING_BASE_SHA
#                        PR base SHA (`pr-base-sha`) captured with the PR
#                        head. Selects a PR scan of `GITHUB_SHA`, uploaded to
#                        `GITHUB_REF`.
#   GITHUB_EVENT_NAME,  Without CODE_SCANNING_BASE_SHA, native `pull_request`
#   GITHUB_EVENT_PATH   scans read the event's base and PR-head SHAs.
# Optional run provenance, forwarded verbatim and reported in telemetry:
#   ARGUS_ACTION_VERSION Ref the action was invoked at (`github.action_ref`).
#   ARGUS_IMPLEMENTATION_VERSION
#                        Release tag of the AI Scan archive being run.
#   ARGUS_ACTION_STARTED_AT
#                        RFC 3339 timestamp of when the action started.
#   ARGUS_TELEMETRY_OUTBOX
#                        Directory in which the run keeps its telemetry
#                        outbox, so `finalize-telemetry` can send the
#                        final report if this run dies first. The action
#                        puts it in the runner's temp directory.
#
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: $0 <work-dir> <package-dir>" >&2
  exit 2
fi
: "${GITHUB_TOKEN:?GITHUB_TOKEN is required}"

work_dir="$1"
package_dir="$2"
copilot_dir="${work_dir}/argus-copilot"
github_copilot_token="${ARGUS_COPILOT_TOKEN:-${GITHUB_TOKEN}}"
github_copilot_integration_id="${ARGUS_COPILOT_INTEGRATION_ID:-}"
argus_bundle="${package_dir}/argus.mjs"

copilot_version="$(env -C "${package_dir}" node "${argus_bundle}" copilot-cli-version)"
if [[ ! "${copilot_version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$ ]]; then
  echo "run.sh: invalid required Copilot CLI version reported by Argus: ${copilot_version}" >&2
  exit 1
fi
if [[ "${RUNNER_OS:-}/${RUNNER_ARCH:-}" != Linux/X64 ]]; then
  echo "run.sh: AI Scan requires a Linux X64 runner, not ${RUNNER_OS:-unknown} ${RUNNER_ARCH:-unknown}" >&2
  exit 1
fi
copilot_url="https://github.com/github/copilot-cli/releases/download/v${copilot_version}/copilot-linux-x64.tar.gz"

echo "run.sh: downloading required Copilot CLI ${copilot_version} from ${copilot_url}"
mkdir -p "${copilot_dir}"
# `curl --retry` cannot safely restart a transfer that is piped to tar.
attempt=1
# The speed limit and timeout protect against stalled transfers
until curl -fsSL --connect-timeout 300 --speed-limit 16667 --speed-time 60 "${copilot_url}" | tar -xz -C "${copilot_dir}" copilot; do
  if ((attempt == 3)); then
    echo "run.sh: failed to download Copilot CLI ${copilot_version} after ${attempt} attempts" >&2
    exit 1
  fi
  sleep "${attempt}"
  attempt=$((attempt + 1))
done
COPILOT_CLI_PATH="${copilot_dir}/copilot"
test -x "${COPILOT_CLI_PATH}"
export COPILOT_CLI_PATH

argus_env=(COPILOT_GITHUB_TOKEN="${github_copilot_token}")
if [ -n "${github_copilot_integration_id}" ]; then
  argus_env+=(GITHUB_COPILOT_INTEGRATION_ID="${github_copilot_integration_id}")
fi

env -C "${package_dir}" "${argus_env[@]}" node "${argus_bundle}" actions-security-generic
