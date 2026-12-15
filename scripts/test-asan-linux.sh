#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/test-asan-linux.sh "$@"
fi

export SWIFT_BUILD_CONFIGURATION="${SWIFT_BUILD_CONFIGURATION:-debug}"
export SWIFT_SCRATCH_PATH="${SWIFT_SCRATCH_PATH:-${ROOT_DIR}/.build/linux/asan-${SWIFT_BUILD_CONFIGURATION}}"

# Foundation Process.run() leaks weak-reference bookkeeping on Linux Swift 6.4.
# These compiler subprocess tests still run in the normal debug/release suites;
# exclude only them here, keeping leak detection enabled for library storage.
exec "${ROOT_DIR}/scripts/test-linux.sh" \
  --sanitize address \
  --skip MacroDiagnosticCompilationTests \
  "$@"
