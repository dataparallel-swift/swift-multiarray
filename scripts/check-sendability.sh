#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/check-sendability.sh
fi

cd "${ROOT_DIR}"

readonly FIXTURE_DIR="${ROOT_DIR}/Fixtures/Sendability"
TEMP_DIR="$(mktemp -d)"
readonly TEMP_DIR
trap 'rm -rf "${TEMP_DIR}"' EXIT

export SWIFT_BUILD_CONFIGURATION=release
"${ROOT_DIR}/scripts/build-linux.sh" --target MultiArray
BUILD_DIR="$("${ROOT_DIR}/scripts/build-linux.sh" --target MultiArray --show-bin-path)"
readonly BUILD_DIR
if [[ -e "${BUILD_DIR}/Modules/MultiArray.swiftmodule" ]]; then
  readonly MODULE_DIR="${BUILD_DIR}/Modules"
else
  readonly MODULE_DIR="${BUILD_DIR}"
fi
if [[ -x "${BUILD_DIR}/MultiArrayMacros-tool" ]]; then
  readonly PLUGIN_PATH="${BUILD_DIR}/MultiArrayMacros-tool"
else
  readonly PLUGIN_PATH="${BUILD_DIR}/MultiArrayMacros"
fi
if [[ ! -e "${MODULE_DIR}/MultiArray.swiftmodule" || ! -x "${PLUGIN_PATH}" ]]; then
  echo "error: could not find the built MultiArray module and macro plugin" >&2
  exit 1
fi

readonly -a SWIFTC_ARGS=(
  -typecheck
  -parse-as-library
  -swift-version 6
  -strict-concurrency=complete
  -warnings-as-errors
  -I "${MODULE_DIR}"
  -load-plugin-executable "${PLUGIN_PATH}#MultiArrayMacros"
  "${FIXTURE_DIR}/Support.swift"
)

swiftc "${SWIFTC_ARGS[@]}" "${FIXTURE_DIR}/Positive.swift"
swiftc "${SWIFTC_ARGS[@]}" "${FIXTURE_DIR}/SemanticArrayDataContract.swift"

check_rejected() {
  local fixture="$1"
  local type="$2"
  local diagnostics="${TEMP_DIR}/${fixture}.txt"
  local status

  if swiftc "${SWIFTC_ARGS[@]}" "${FIXTURE_DIR}/${fixture}.swift" >"${diagnostics}" 2>&1; then
    echo "error: ${fixture}.swift unexpectedly compiled" >&2
    exit 1
  else
    status=$?
  fi
  if [[ "${status}" -ne 1 ]] || ! grep -Fq \
    "error: type '${type}' does not conform to the 'Sendable' protocol" "${diagnostics}"; then
    echo "error: ${fixture}.swift did not produce the expected Sendable conformance error (compiler status ${status})" >&2
    cat "${diagnostics}" >&2
    exit 1
  fi
}

check_rejected NonSendableElement NonSendableElement
check_rejected NonSendableRepresentation HiddenReference
check_rejected NonSendableBuffer 'MultiArrayBuffer<Int32>'

echo "sendability check passed"
