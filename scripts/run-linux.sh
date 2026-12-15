#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

usage() {
  cat <<'EOF'
Usage: scripts/run-linux.sh [options] [--] <command> [args...]

Runs directly on Linux, or in a Noble Swift container on macOS.
Options must precede the command. Existing environment overrides still work.

  --swift VERSION         Select swift:VERSION-noble (container only).
  --image IMAGE           Select a container image (container only).
  --configuration CONFIG  Set SWIFT_BUILD_CONFIGURATION (debug or release).
  --scratch-path PATH     Set SWIFT_SCRATCH_PATH, relative to the repo or absolute in Linux.
  --log PATH              Tee combined output to a host file; preserve exit status.
  --help                  Show this help.

On native Linux, --swift/--image do not install or switch the host toolchain.
EOF
}

log_path=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --swift|--image|--configuration|--scratch-path|--log)
      if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
        echo "error: $1 requires a value" >&2
        exit 2
      fi
      case "$1" in
        --swift) export SWIFT_IMAGE="docker.io/library/swift:$2-noble" ;;
        --image) export SWIFT_IMAGE="$2" ;;
        --configuration)
          case "$2" in debug|release) ;; *) echo "error: configuration must be debug or release" >&2; exit 2 ;; esac
          export SWIFT_BUILD_CONFIGURATION="$2"
          ;;
        --scratch-path) export SWIFT_SCRATCH_PATH="$2" ;;
        --log) log_path="$2" ;;
      esac
      shift 2
      ;;
    --help) usage; exit 0 ;;
    --) shift; break ;;
    -*) echo "error: unknown runner option '$1'" >&2; exit 2 ;;
    *) break ;;
  esac
done
if [[ $# -eq 0 ]]; then usage >&2; exit 2; fi

cd "${ROOT_DIR}"
if [[ -n "${log_path}" ]]; then
  mkdir -p "$(dirname "${log_path}")"
  # Re-enter without --log so pipefail preserves failures from the command or tee.
  bash "${ROOT_DIR}/scripts/run-linux.sh" -- "$@" 2>&1 | tee "${log_path}"
  exit $?
fi
case "$(uname -s)" in
  Linux) exec "$@" ;;
  Darwin) ;;
  *)
    echo "error: run-linux.sh supports only Linux and macOS hosts" >&2
    exit 1
    ;;
esac

readonly SWIFT_IMAGE="${SWIFT_IMAGE:-docker.io/library/swift:6.4.3-noble}"
container_args=(
  run --rm
  --hostname "${CONTAINER_HOSTNAME:-swift-multiarray-builder}"
  --volume "${ROOT_DIR}:/workspace"
  --workdir /workspace
)
# A host path inside the checkout refers to the same files through the mount.
case "${SWIFT_SCRATCH_PATH:-}" in
  "${ROOT_DIR}"/*) SWIFT_SCRATCH_PATH="/workspace${SWIFT_SCRATCH_PATH#"${ROOT_DIR}"}" ;;
esac
for name in SWIFT_BUILD_CONFIGURATION SWIFT_SCRATCH_PATH ASAN_OPTIONS TSAN_OPTIONS; do
  if [[ -n "${!name:-}" ]]; then
    container_args+=(--env "${name}=${!name}")
  fi
done

exec podman "${container_args[@]}" \
  "${SWIFT_IMAGE}" \
  "$@"
