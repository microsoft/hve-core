#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# publisher-toolchain-digest.sh
# Computes the tree digest of the Marketplace publisher toolchain and optionally
# compares it with a committed digest. Platform-specific optional packages are
# part of the tree, so the committed value is computed on Linux x64, the platform
# the publish job runs on.

set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: publisher-toolchain-digest.sh <toolchain-root> [--expected <file>]

Prints the SHA-256 digest of <toolchain-root>/package.json and of every regular
file and symbolic link under <toolchain-root>/node_modules. With --expected,
exits 1 unless the digest equals the single lowercase hexadecimal digest in
<file>. The file may have one trailing newline and no other content.
EOF
  exit 2
}

err() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

# Emits "<path>\t<sha256>" for regular files and "<path>\t-> <target>" for
# symbolic links, sorted by path in byte order. npm's hidden lockfile is skipped
# because npm rewrites it differently across npm major versions.
tree_manifest() {
  local root="$1"
  local entry target hash

  cd "${root}"
  [[ -f package.json ]] || err "package.json is missing under ${root}"
  [[ -d node_modules ]] || err "node_modules is missing under ${root}"

  find package.json node_modules \( -type f -o -type l \) \
    ! -path node_modules/.package-lock.json -print0 |
    LC_ALL=C sort -z |
    while IFS= read -r -d '' entry; do
      if [[ "${entry}" == *$'\t'* || "${entry}" == *$'\n'* ]]; then
        err "unsupported character in path: ${entry}"
      fi
      if [[ -L "${entry}" ]]; then
        target="$(readlink -- "${entry}")"
        if [[ "${target}" == *$'\t'* || "${target}" == *$'\n'* ]]; then
          err "unsupported character in link target: ${entry}"
        fi
        printf '%s\t-> %s\n' "${entry}" "${target}"
      else
        hash="$(sha256sum -- "${entry}")"
        printf '%s\t%s\n' "${entry}" "${hash%% *}"
      fi
    done
}

main() {
  local root=""
  local expected_file=""
  local digest expected expected_bytes expected_last_byte

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --expected)
        [[ -n "${2:-}" ]] || usage
        expected_file="$2"
        shift 2
        ;;
      -*)
        usage
        ;;
      *)
        [[ -z "${root}" ]] || usage
        root="$1"
        shift
        ;;
    esac
  done
  [[ -n "${root}" ]] || usage

  digest="$(tree_manifest "${root}" | sha256sum | cut -d' ' -f1)"
  printf '%s\n' "${digest}"

  if [[ -n "${expected_file}" ]]; then
    [[ -f "${expected_file}" ]] || err "${expected_file} is not a regular file"
    expected_bytes="$(wc -c < "${expected_file}")"
    if [[ "${expected_bytes}" -eq 65 ]]; then
      expected_last_byte="$(LC_ALL=C od -An -tx1 -j 64 -N 1 "${expected_file}" | tr -d '[:space:]')"
      [[ "${expected_last_byte}" == "0a" ]] ||
        err "${expected_file} does not hold a SHA-256 digest"
    fi
    expected="$(cat -- "${expected_file}")"
    [[ ("${expected_bytes}" -eq 64 || "${expected_bytes}" -eq 65) &&
      "${expected}" =~ ^[0-9a-f]{64}$ ]] ||
      err "${expected_file} does not hold a SHA-256 digest"
    [[ "${digest}" == "${expected}" ]] ||
      err "toolchain digest ${digest} does not match ${expected_file}; recompute it on Linux x64 and commit the new value"
  fi
}

main "$@"
