#!/usr/bin/env bash

set -euo pipefail
readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

usage() {
  cat <<'EOF'
Usage: scripts/check-linux.sh [options] [checks...] [-- test-arguments...]

Checks: tests (default), build, codegen, consumers, docs, asan, tsan.
  --swift VERSION         Select swift:VERSION-noble on macOS.
  --image IMAGE           Select a container image on macOS.
  --configuration CONFIG  Debug or release for builds, tests and sanitizers.
  --scratch-root PATH     Repo-relative build root (default .build/checks).
  --log-dir PATH          Host log root; a toolchain subdirectory is added.
                          Default: SCRATCH_ROOT/TOOLCHAIN/logs.
  --help                  Show this help.

Toolchains and checks get separate scratch directories. Builds and tests default
to release; ASan and TSan default to debug. Docs use debug. Codegen and consumer
fixtures use release. Tests treat warnings as errors. TSan schedules tests serially.
On native Linux the installed compiler is used, regardless of --swift/--image.
EOF
}

image="${SWIFT_IMAGE:-docker.io/library/swift:6.4.3-noble}"
configuration="${SWIFT_BUILD_CONFIGURATION:-}"
scratch_root=.build/checks
log_dir=
checks=()
test_args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --swift|--image|--configuration|--scratch-root|--log-dir)
      if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then echo "error: $1 requires a value" >&2; exit 2; fi
      case "$1" in
        --swift) image="docker.io/library/swift:$2-noble" ;;
        --image) image="$2" ;;
        --configuration) configuration="$2" ;;
        --scratch-root) scratch_root="$2" ;;
        --log-dir) log_dir="$2" ;;
      esac
      shift 2 ;;
    --help) usage; exit 0 ;;
    --) shift; test_args=("$@"); break ;;
    tests|build|codegen|consumers|docs|asan|tsan) checks+=("$1"); shift ;;
    *) echo "error: unknown option or check '$1'" >&2; exit 2 ;;
  esac
done
case "${configuration}" in ''|debug|release) ;; *) echo 'error: configuration must be debug or release' >&2; exit 2 ;; esac
case "/${scratch_root}/" in
  //*|*/../*|*/./*|//) echo 'error: --scratch-root must be a nonempty repo-relative path without dot segments' >&2; exit 2 ;;
esac
if [[ ${#checks[@]} -eq 0 ]]; then checks=(tests); fi
if [[ ${#test_args[@]} -gt 0 && " ${checks[*]} " != *' tests '* ]]; then
  echo 'error: trailing test arguments require the tests check' >&2
  exit 2
fi

toolchain="${image}"
if [[ "$(uname -s)" == Linux ]]; then
  toolchain="$(swift --version | sed -n '1p')"
fi
toolchain="$(printf '%s' "${toolchain}" | LC_ALL=C tr -c '[:alnum:].-' '_')"
scratch="${scratch_root}/${toolchain}"
if [[ -n "${log_dir}" ]]; then log_dir="${log_dir}/${toolchain}"; else log_dir="${scratch}/logs"; fi

run_check() {
  if [[ "${check}" == docs ]]; then
    SWIFT_IMAGE="${image}" DOCC_BUILD_DIR="${ROOT_DIR}/${check_scratch}" "${command[@]}"
    return
  fi
  bash scripts/run-linux.sh --image "${image}" --configuration "${selected_configuration}" \
    --scratch-path "${check_scratch}" -- "${command[@]}"
}

for check in "${checks[@]}"; do
  selected_configuration="${configuration:-release}"
  case "${check}" in
    asan|tsan) selected_configuration="${configuration:-debug}" ;;
    docs) selected_configuration=debug ;;
    codegen|consumers) selected_configuration=release ;;
  esac
  check_scratch="${scratch}/${check}-${selected_configuration}"
  case "${check}" in
    tests)
      command=(bash scripts/test-linux.sh -Xswiftc -warnings-as-errors)
      if [[ ${#test_args[@]} -gt 0 ]]; then command+=("${test_args[@]}"); fi
      ;;
    build) command=(bash scripts/build-linux.sh -Xswiftc -warnings-as-errors) ;;
    codegen) command=(scripts/check-vectorization.sh) ;;
    consumers) command=(bash -e -c 'scripts/check-sendability.sh && scripts/check-concurrency-signatures.sh') ;;
    asan) command=(scripts/test-asan-linux.sh -Xswiftc -warnings-as-errors) ;;
    tsan) command=(scripts/test-tsan-linux.sh -Xswiftc -warnings-as-errors) ;;
    docs) command=(scripts/build-docs.sh) ;;
  esac
  printf '\n==> %s (%s); log: %s/%s-%s.log\n' "${check}" "${selected_configuration}" "${log_dir}" "${check}" "${selected_configuration}"
  mkdir -p "${log_dir}"
  run_check 2>&1 | tee "${log_dir}/${check}-${selected_configuration}.log"
done
