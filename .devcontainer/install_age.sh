#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 <version> <arch> <sha256>" >&2
  exit 2
}

TMP_DIR=""
cleanup() {
  [[ -z "${TMP_DIR}" ]] || rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

main() {
  [[ $# -eq 3 ]] || usage
  local version="$1" arch="$2" expected_sha="$3"
  local tmp age_bin age_keygen
  tmp="$(mktemp -d)"
  TMP_DIR="${tmp}"

  curl --proto '=https' --tlsv1.2 -fsSL --retry 5 --retry-delay 2 --retry-max-time 120 \
    -o "${tmp}/age.tar.gz" \
    "https://github.com/FiloSottile/age/releases/download/v${version}/age-v${version}-linux-${arch}.tar.gz"
  echo "${expected_sha}  ${tmp}/age.tar.gz" | sha256sum -c -
  tar -xzf "${tmp}/age.tar.gz" -C "${tmp}"

  age_bin="${tmp}/age/age"
  age_keygen="${tmp}/age/age-keygen"
  if [[ ! -x "${age_bin}" || ! -x "${age_keygen}" ]]; then
    echo "Unable to locate age binaries" >&2
    exit 1
  fi
  mkdir -p /tmp/bin
  install -m 0755 "${age_bin}" /tmp/bin/age
  install -m 0755 "${age_keygen}" /tmp/bin/age-keygen
}

main "$@"
