#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/test-linux.sh "$@"
fi

cd "${ROOT_DIR}"

readonly CONFIGURATION="${SWIFT_BUILD_CONFIGURATION:-release}"
exec swift test \
  --package-path "${ROOT_DIR}" \
  --configuration "${CONFIGURATION}" \
  --scratch-path "${SWIFT_SCRATCH_PATH:-${ROOT_DIR}/.build/linux/${CONFIGURATION}}" \
  --disable-xctest \
  "$@"
