#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly SCRATCH_ROOT="${MULTIARRAY_CHECK_SCRATCH_PATH:-/tmp/swift-multiarray-check-macos}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: check-macos.sh requires a macOS host" >&2
  exit 1
fi

printf '\n==> Running preflight\n'
"${ROOT_DIR}/scripts/preflight.sh"

for configuration in debug release; do
  printf '\n==> Testing %s configuration\n' "${configuration}"
  SWIFT_BUILD_CONFIGURATION="${configuration}" \
    MULTIARRAY_SCRATCH_PATH="${SCRATCH_ROOT}/${configuration}" \
    "${ROOT_DIR}/scripts/test-macos.sh" -Xswiftc -warnings-as-errors
done
