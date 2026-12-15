#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly CATALOG="${ROOT_DIR}/Sources/MultiArray/MultiArray.docc"
readonly DOCC_PORT="${DOCC_PORT:-0}"

usage() {
  cat <<'EOF'
Usage: scripts/build-docs.sh [--serve] [--snippet-graph PATH]

Build MultiArray's documentation with the Linux Swift toolchain.

Options:
  --serve               Serve the generated documentation on 127.0.0.1.
  --snippet-graph PATH  Use pre-extracted snippet symbols.
  --help                Show this help.

Environment:
  DOCC_BUILD_DIR  Build and output directory. Defaults to .build/docc.
                  On macOS, use a path inside this checkout.
  DOCC_PORT       Local server port. Defaults to an available port selected by
                  the operating system.
  SNIPPET_EXTRACT Path or command name for snippet-extract. If unset, use
                  Xcode's copy on macOS; on Linux, use PATH or build a pinned
                  copy.
  SWIFT_IMAGE     The container image to use on macOS. Defaults to swift:6.4.3-noble.
EOF
}

serve=0
snippet_graph=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --serve) serve=1; shift ;;
    --snippet-graph)
      if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
        echo 'error: --snippet-graph requires a path' >&2
        exit 2
      fi
      snippet_graph="$2"
      shift 2
      ;;
    --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

host="$(uname -s)"
case "${host}" in
  Darwin|Linux) ;;
  *) echo 'error: build-docs.sh supports only Linux and macOS' >&2; exit 1 ;;
esac

build_dir="${DOCC_BUILD_DIR:-${ROOT_DIR}/.build/docc}"
mkdir -p "${build_dir}"
build_dir="$(cd "${build_dir}" && pwd -P)"
if [[ "${build_dir}" == / || "${build_dir}" == "$(cd "${ROOT_DIR}" && pwd -P)" ]]; then
  echo 'error: documentation output must be a dedicated build directory' >&2
  exit 2
fi

if [[ ! -d "${CATALOG}" ]]; then
  echo "error: documentation catalog was not found at ${CATALOG}" >&2
  exit 1
fi

readonly OUTPUT="${build_dir}/MultiArray.doccarchive"
readonly STATIC_OUTPUT="${build_dir}/html"
readonly SNIPPET_SYMBOLS="${build_dir}/snippets.symbols.json"
if [[ "${host}" == Darwin ]]; then
  physical_root="$(cd "${ROOT_DIR}" && pwd -P)"
  case "${build_dir}" in
    "${physical_root}"/*) container_dir="/workspace${build_dir#"${physical_root}"}" ;;
    *) echo 'error: macOS documentation output must be inside the checkout' >&2; exit 2 ;;
  esac
  if [[ -z "${snippet_graph}" ]]; then
    snippet_graph="${SNIPPET_SYMBOLS}"
    "${ROOT_DIR}/scripts/extract-snippets.sh" "${snippet_graph}"
  fi
  snippet_graph="$(cd "$(dirname "${snippet_graph}")" && pwd -P)/$(basename "${snippet_graph}")"
  case "${snippet_graph}" in
    "${physical_root}"/*) container_graph="/workspace${snippet_graph#"${physical_root}"}" ;;
    *) echo 'error: macOS snippet graph must be inside the checkout' >&2; exit 2 ;;
  esac
  "${ROOT_DIR}/scripts/run-linux.sh" -- env DOCC_BUILD_DIR="${container_dir}" \
    scripts/build-docs.sh --snippet-graph "${container_graph}"
else
  if ! command -v docc >/dev/null; then
    echo 'error: docc was not found in the Swift toolchain' >&2
    exit 1
  fi
  if [[ -z "${snippet_graph}" ]]; then
    "${ROOT_DIR}/scripts/extract-snippets.sh" "${SNIPPET_SYMBOLS}"
  elif [[ ! "${snippet_graph}" -ef "${SNIPPET_SYMBOLS}" ]]; then
    # Preserve a supplied graph before refreshing the generated output.
    cp "${snippet_graph}" "${SNIPPET_SYMBOLS}"
  fi

  readonly SYMBOL_GRAPH_DIR="${build_dir}/symbol-graphs"
  export SWIFT_BUILD_CONFIGURATION=debug
  export SWIFT_SCRATCH_PATH="${build_dir}/swiftpm"

  # SwiftPM compiles snippets as executables. Run Guide to check its assertions.
  "${ROOT_DIR}/scripts/build-linux.sh" --product Guide
  "${ROOT_DIR}/scripts/build-linux.sh" --product Vectorization
  module_bin_dir="$("${ROOT_DIR}/scripts/build-linux.sh" --show-bin-path)"
  "${module_bin_dir}/Guide"

  rm -rf "${SYMBOL_GRAPH_DIR}" "${OUTPUT}" "${STATIC_OUTPUT}"
  mkdir -p "${SYMBOL_GRAPH_DIR}"

  # Extract from the compiled module to avoid rebuilding SwiftSyntax with
  # different compiler flags.
  swift symbolgraph-extract \
    -module-name MultiArray \
    -I "${module_bin_dir}" \
    -I "${module_bin_dir}/Modules" \
    -minimum-access-level public \
    -output-dir "${SYMBOL_GRAPH_DIR}"
  if [[ ! -f "${SYMBOL_GRAPH_DIR}/MultiArray.symbols.json" ]]; then
    echo "error: MultiArray symbol graph was not produced in ${SYMBOL_GRAPH_DIR}" >&2
    exit 1
  fi
  cp "${SNIPPET_SYMBOLS}" "${SYMBOL_GRAPH_DIR}/swift-multiarray-snippets.symbols.json"

  docc convert "${CATALOG}" \
    --additional-symbol-graph-dir "${SYMBOL_GRAPH_DIR}" \
    --fallback-display-name MultiArray \
    --fallback-bundle-identifier org.dataparallel-swift.multiarray \
    --fallback-default-module-kind framework \
    --output-dir "${OUTPUT}" \
    --warnings-as-errors

  echo "Generated documentation archive at ${OUTPUT}"
fi

if [[ ${serve} -eq 1 ]]; then
  if ! command -v python3 >/dev/null; then
    echo 'error: python3 is required to serve the generated documentation' >&2
    exit 1
  fi

  if [[ "${host}" == Darwin ]]; then
    "${ROOT_DIR}/scripts/run-linux.sh" -- docc process-archive transform-for-static-hosting \
      "${container_dir}/MultiArray.doccarchive" --output-path "${container_dir}/html"
  else
    docc process-archive transform-for-static-hosting "${OUTPUT}" --output-path "${STATIC_OUTPUT}"
  fi

  exec python3 - "${STATIC_OUTPUT}" "${DOCC_PORT}" <<'PYTHON'
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer


class NoCacheHandler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


directory = sys.argv[1]
port = int(sys.argv[2])
handler = partial(NoCacheHandler, directory=directory)

with ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
    host, selected_port = server.server_address
    print("Serving documentation:", flush=True)
    print(
        f"  http://{host}:{selected_port}/documentation/multiarray/",
        flush=True,
    )

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
PYTHON
fi
