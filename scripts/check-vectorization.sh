#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  exec "${ROOT_DIR}/scripts/run-linux.sh" scripts/check-vectorization.sh
fi

cd "${ROOT_DIR}"

readonly FIXTURE="${ROOT_DIR}/Snippets/Vectorization.swift"
TEMP_DIR="$(mktemp -d)"
readonly TEMP_DIR
readonly MODULE_IR="${TEMP_DIR}/VectorizationFixture.ll"
readonly MOVE_IR="${TEMP_DIR}/move.ll"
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

swiftc \
  -O \
  -emit-ir \
  -parse-as-library \
  -module-name VectorizationFixture \
  -I "${MODULE_DIR}" \
  -load-plugin-executable "${PLUGIN_PATH}#MultiArrayMacros" \
  "${FIXTURE}" \
  -o "${MODULE_IR}"

awk '
  /^define .*VectorizationFixture4move/ { printing = 1 }
  printing { print }
  printing && /^}/ { exit }
' "${MODULE_IR}" > "${MOVE_IR}"

if [[ ! -s "${MOVE_IR}" ]]; then
  echo "error: could not find the fixture move function in generated IR" >&2
  exit 1
fi

if ! grep -Fq 'vector.body:' "${MOVE_IR}"; then
  echo "error: fixture move IR does not contain a vector loop" >&2
  sed -n '1,240p' "${MOVE_IR}" >&2
  exit 1
fi

VECTOR_WIDTH="$(sed -nE 's/.*fadd <([0-9]+) x float>.*/\1/p' "${MOVE_IR}" | sed -n '1p')"
if [[ -z "${VECTOR_WIDTH}" || "${VECTOR_WIDTH}" -lt 2 ]]; then
  echo "error: fixture move IR does not contain a vector float addition" >&2
  sed -n '1,240p' "${MOVE_IR}" >&2
  exit 1
fi

for pattern in \
  "load <${VECTOR_WIDTH} x float>" \
  "fadd <${VECTOR_WIDTH} x float>" \
  "store <${VECTOR_WIDTH} x float>"
do
  if ! grep -Fq "${pattern}" "${MOVE_IR}"; then
    echo "error: fixture move IR does not contain: ${pattern}" >&2
    sed -n '1,240p' "${MOVE_IR}" >&2
    exit 1
  fi
done

echo "vectorization check passed (${VECTOR_WIDTH}-wide float operations)"
