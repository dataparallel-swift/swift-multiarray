#!/usr/bin/env bash

set -euo pipefail

readonly ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

if ! command -v rg >/dev/null 2>&1; then
  echo "error: preflight requires rg (ripgrep)" >&2
  exit 1
fi
if ! command -v swiftlint >/dev/null 2>&1; then
  echo "error: preflight requires SwiftLint (the swiftlint executable)" >&2
  exit 1
fi

printf 'preflight: checking lint\n'
swiftlint --quiet --no-cache \
  "${ROOT_DIR}/Package.swift" \
  "${ROOT_DIR}/Sources" \
  "${ROOT_DIR}/Tests" \
  "${ROOT_DIR}/Fixtures" \
  "${ROOT_DIR}/Benchmarks" \
  "${ROOT_DIR}/Snippets"

printf 'preflight: checking formatting\n'
"${ROOT_DIR}/scripts/format.sh" --lint

echo "preflight: checking shell syntax"
while IFS= read -r script; do
  bash -n "${script}"
done < <(rg --files scripts -g '*.sh' | sort)

echo "preflight: checking conflict markers and whitespace errors"
git diff --check
git diff --cached --check
while IFS= read -r -d '' file; do
  if result="$(git diff --no-index --check -- /dev/null "${file}" 2>&1)"; then
    continue
  else
    status=$?
    # A clean no-index comparison can return 1 because the files differ.
    if [[ "${status}" -ne 1 || -n "${result}" ]]; then
      printf '%s\n' "${result}" >&2
      exit 1
    fi
  fi
done < <(git ls-files --others --exclude-standard -z)

echo "preflight passed"
