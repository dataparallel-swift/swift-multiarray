#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -ne 1 || "$1" == --help ]]; then
  echo "Usage: scripts/check-api-compatibility.sh BASELINE_TAG_OR_COMMIT"
  [[ $# -eq 1 ]]
  exit
fi

if [[ "$(uname -s)" != Linux ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" bash scripts/check-api-compatibility.sh "$@"
fi

cd "${ROOT_DIR}"
baseline="$(git rev-parse --verify --end-of-options "$1^{commit}")"
exec swift package \
  --scratch-path "${SWIFT_SCRATCH_PATH:-${ROOT_DIR}/.build/linux/api-compatibility}" \
  diagnose-api-breaking-changes "${baseline}" --products MultiArray
