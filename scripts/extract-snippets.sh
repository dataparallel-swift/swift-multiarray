#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -ne 1 || -z "$1" ]]; then
  echo 'usage: scripts/extract-snippets.sh OUTPUT.json' >&2
  exit 2
fi

if [[ -z "${SNIPPET_EXTRACT:-}" ]]; then
  case "$(uname -s)" in
    Darwin)
      swiftc_path="$(xcrun --find swiftc)"
      SNIPPET_EXTRACT="$(dirname "${swiftc_path}")/snippet-extract"
      ;;
    Linux)
      if command -v snippet-extract >/dev/null; then
        SNIPPET_EXTRACT="$(command -v snippet-extract)"
      else
        readonly TOOL_DIR="${ROOT_DIR}/.build/docc-tooling/swift-docc-plugin"
        # A snippet-extract executable built by another Swift toolchain (or
        # against another Linux distribution) may crash when reused here.
        toolchain_key="$({
          swift --version
          if [[ -f /etc/os-release ]]; then
            cat /etc/os-release
          fi
        } | sha256sum)"
        readonly TOOL_SCRATCH_DIR="${ROOT_DIR}/.build/docc-tooling/swiftpm-${toolchain_key%% *}"
        SNIPPET_EXTRACT="${TOOL_SCRATCH_DIR}/release/snippet-extract"

        if [[ ! -x "${SNIPPET_EXTRACT}" ]]; then
          if [[ ! -f "${TOOL_DIR}/Package.swift" ]]; then
            mkdir -p "$(dirname "${TOOL_DIR}")"
            git clone --depth 1 --branch 1.4.6 \
              https://github.com/swiftlang/swift-docc-plugin.git "${TOOL_DIR}"
          fi

          swift build \
            --package-path "${TOOL_DIR}" \
            --scratch-path "${TOOL_SCRATCH_DIR}" \
            --configuration release \
            --product snippet-extract
        fi
      fi
      ;;
    *)
      echo 'error: extract-snippets.sh supports only Linux and macOS' >&2
      exit 1
      ;;
  esac
fi

if ! command -v "${SNIPPET_EXTRACT}" >/dev/null; then
  echo 'error: snippet-extract was not found; set SNIPPET_EXTRACT to its executable path' >&2
  exit 1
fi

snippet_files=("${ROOT_DIR}"/Snippets/*.swift)
if [[ ! -f "${snippet_files[0]}" ]]; then
  echo "error: no documentation snippets were found at ${ROOT_DIR}/Snippets" >&2
  exit 1
fi

mkdir -p "$(dirname "$1")"
exec "${SNIPPET_EXTRACT}" --output "$1" --module-name swift-multiarray "${snippet_files[@]}"
