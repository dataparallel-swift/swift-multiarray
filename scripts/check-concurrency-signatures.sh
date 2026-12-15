#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/check-concurrency-signatures.sh
fi

cd "${ROOT_DIR}"

export SWIFT_BUILD_CONFIGURATION=release
"${ROOT_DIR}/scripts/build-linux.sh" --target MultiArray
BUILD_DIR="$("${ROOT_DIR}/scripts/build-linux.sh" --target MultiArray --show-bin-path)"
readonly BUILD_DIR
if [[ -e "${BUILD_DIR}/Modules/MultiArray.swiftmodule" ]]; then
  readonly MODULE_DIR="${BUILD_DIR}/Modules"
else
  readonly MODULE_DIR="${BUILD_DIR}"
fi
if [[ ! -e "${MODULE_DIR}/MultiArray.swiftmodule" ]]; then
  echo "error: could not find the built MultiArray module" >&2
  exit 1
fi

# A positive client typecheck cannot distinguish `sending` from an ordinary
# closure parameter on all supported compilers. Guard that source-level
# modifier explicitly, while the client checks the actual built API.
if ! grep -Fq 'initializingWith body: sending(' \
  "${ROOT_DIR}/Sources/MultiArray/Extensions/MultiArray+async.swift"; then
  echo "error: async initializer lost its sending body parameter" >&2
  exit 1
fi

readonly -a SWIFTC_ARGS=(
  -typecheck
  -parse-as-library
  -swift-version 6
  -strict-concurrency=complete
  -warnings-as-errors
  -I "${MODULE_DIR}"
)

swiftc "${SWIFTC_ARGS[@]}" "${ROOT_DIR}/Fixtures/Concurrency/Signatures.swift"

if diagnostics="$(swiftc "${SWIFTC_ARGS[@]}" "${ROOT_DIR}/Fixtures/Concurrency/NonSendableBuffer.swift" 2>&1)"; then
  echo "error: non-Sendable initialization buffer unexpectedly compiled" >&2
  exit 1
else
  status=$?
fi
if [[ "${status}" -ne 1 ]] || ! grep -Fq \
  "error: type 'NonSendableElement' does not conform to the 'Sendable' protocol" <<<"${diagnostics}"; then
  echo "error: non-Sendable initialisation buffer did not produce the expected conformance error (compiler status ${status})" >&2
  echo "${diagnostics}" >&2
  exit 1
fi

echo "concurrency signature check passed"
