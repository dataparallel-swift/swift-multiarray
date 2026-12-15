#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/test-tsan-linux.sh "$@"
fi

export SWIFT_BUILD_CONFIGURATION="${SWIFT_BUILD_CONFIGURATION:-debug}"
export SWIFT_SCRATCH_PATH="${SWIFT_SCRATCH_PATH:-${ROOT_DIR}/.build/linux/tsan-${SWIFT_BUILD_CONFIGURATION}}"

exec "${ROOT_DIR}/scripts/test-linux.sh" --sanitize thread --no-parallel "$@"
