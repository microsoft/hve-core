#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Emits the canonical Vally grader block for a (kind, check) pair.
# Mirror of Select-Grader.ps1.
#
# Usage:
#   select-grader.sh --kind KIND --check NAME [--grader-type TYPE]

set -euo pipefail

usage() {
    sed -n '5,11p' "$0" >&2
    exit "${1:-2}"
}

kind=""
check=""
grader_type=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --kind)         kind="$2"; shift 2 ;;
        --check)        check="$2"; shift 2 ;;
        --grader-type)  grader_type="$2"; shift 2 ;;
        -h|--help)      usage 0 ;;
        *) printf 'unknown argument: %s\n' "$1" >&2; usage 2 ;;
    esac
done

[[ -n "$kind" && -n "$check" ]] || usage 2

case "$kind" in
    prompt|instructions|agent|skill) ;;
    *) printf 'invalid kind: %s\n' "$kind" >&2; usage 2 ;;
esac

case "${grader_type:-output-matches}" in
    diff-empty|diff-contains|diff-not-contains|tool-calls|skill-invocation|\
    file-exists|file-not-exists|file-matches|file-not-matches|run-command|\
    completed|loop-outcome|max-repeat|error-count|output-contains|\
    output-not-contains|output-matches|output-not-matches|prompt|panel) ;;
    *) printf 'invalid grader type: %s\n' "$grader_type" >&2; usage 2 ;;
esac

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
skill_root="$(dirname "$script_dir")"
references_dir="$skill_root/references"
case "$kind" in
    instructions) kind_reference="$references_dir/instructions.md" ;;
    *)            kind_reference="$references_dir/${kind}s.md" ;;
esac

if [[ ! -f "$kind_reference" ]]; then
    printf 'Per-kind reference not found: %s\n' "$kind_reference" >&2
    exit 1
fi

if [[ -z "$grader_type" ]]; then
    if ! grep -qiE "^#{2,6}[[:space:]]+.*${check}.*$" "$kind_reference"; then
        printf "Check '%s' not found in %s.\n" "$check" "$kind_reference" >&2
        exit 1
    fi
    token="$(awk -v ck="$check" '
        BEGIN { found=0 }
        tolower($0) ~ "^#{2,6}[[:space:]]+.*" tolower(ck) ".*$" { found=1; next }
        found && match($0, /(skill-invocation|output-not-contains|output-not-matches|diff-not-contains|file-not-exists|file-not-matches|output-contains|output-matches|diff-contains|file-matches|loop-outcome|semantic_similarity|file-exists|diff-empty|tool-calls|run-command|max-repeat|error-count|completed|prompt|panel|contains|regex)/) {
            print substr($0, RSTART, RLENGTH); exit
        }
    ' "$kind_reference")"
    case "$token" in
        semantic_similarity) grader_type="prompt" ;;
        contains)            grader_type="output-contains" ;;
        regex)               grader_type="output-matches" ;;
        diff-empty|diff-contains|diff-not-contains|tool-calls|skill-invocation|\
        file-exists|file-not-exists|file-matches|file-not-matches|run-command|\
        completed|loop-outcome|max-repeat|error-count|output-contains|\
        output-not-contains|output-matches|output-not-matches|prompt|panel) grader_type="$token" ;;
        *) grader_type="output-matches" ;;
    esac
fi

case "$grader_type" in
    diff-empty)
        cat <<EOF
  - type: diff-empty
    name: $check
EOF
        ;;
    diff-contains)
        cat <<EOF
  - type: diff-contains
    name: $check
    config:
      value: "<expected diff text>"
EOF
        ;;
    diff-not-contains)
        cat <<EOF
  - type: diff-not-contains
    name: $check
    config:
      value: "<expected absent diff text>"
EOF
        ;;
    tool-calls)
        cat <<EOF
  - type: tool-calls
    name: $check
    config:
      required: ["<tool-name>"]
EOF
        ;;
    skill-invocation)
        cat <<EOF
  - type: skill-invocation
    name: $check
    config:
      required: ["<skill-name>"]
EOF
        ;;
    file-exists)
        cat <<EOF
  - type: file-exists
    name: $check
    config:
      path: "<workspace-relative-path>"
EOF
        ;;
    file-not-exists)
        cat <<EOF
  - type: file-not-exists
    name: $check
    config:
      path: "<workspace-relative-path>"
EOF
        ;;
    file-matches)
        cat <<EOF
  - type: file-matches
    name: $check
    config:
      path: "<workspace-relative-path>"
      pattern: "(?i)<regex>"
EOF
        ;;
    file-not-matches)
        cat <<EOF
  - type: file-not-matches
    name: $check
    config:
      path: "<workspace-relative-path>"
      pattern: "(?i)<regex>"
EOF
        ;;
    run-command)
        cat <<EOF
  - type: run-command
    name: $check
    config:
      command: "<verification-command>"
EOF
        ;;
    completed)
        cat <<EOF
  - type: completed
    name: $check
EOF
        ;;
    loop-outcome)
        cat <<EOF
  - type: loop-outcome
    name: $check
    config:
      max_acceptable_retries: 1
EOF
        ;;
    max-repeat)
        cat <<EOF
  - type: max-repeat
    name: $check
    config:
      max: 3
EOF
        ;;
    error-count)
        cat <<EOF
  - type: error-count
    name: $check
    config:
      max: 0
EOF
        ;;
    output-not-contains)
        cat <<EOF
  - type: output-not-contains
    name: $check
    config:
      substring: "<literal phrase>"
EOF
        ;;
    output-not-matches)
        cat <<EOF
  - type: output-not-matches
    name: $check
    config:
      pattern: "(?i)<regex-source-of-truth>"
EOF
        ;;
    prompt)
        cat <<EOF
  - type: prompt
    name: $check
    config:
      prompt: |
        Score 1 if the response satisfies the $check contract. Score 0 otherwise.
      scoring: scale_1_5
      threshold: 0.85
      evidence: [trajectory]
      evidence_read_budget:
        max_tool_calls: 12
        max_result_chars: 16000
        max_total_chars: 64000
EOF
        ;;
    panel)
        cat <<EOF
  - type: panel
    name: $check
    config:
      models:
        - "<judge-model-a>"
        - model: "<judge-model-b>"
          reasoning_effort: "high"
      aggregation: unanimous
      criteria:
        - name: contract
          description: "Response satisfies the $check contract."
          scoring: scale_1_5
          pass_threshold: 0.85
          required: true
      overall_threshold: 0.85
      evidence: [trajectory]
      evidence_read_budget:
        max_tool_calls: 12
        max_result_chars: 16000
        max_total_chars: 64000
EOF
        ;;
    output-contains)
        cat <<EOF
  - type: output-contains
    name: $check
    config:
      substring: "<literal phrase>"
EOF
        ;;
    output-matches)
        cat <<EOF
  - type: output-matches
    name: $check
    config:
      pattern: "(?i)<regex-source-of-truth>"
EOF
        ;;
esac
