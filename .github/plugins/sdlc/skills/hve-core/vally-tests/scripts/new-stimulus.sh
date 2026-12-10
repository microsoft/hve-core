#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Scaffolds a Vally stimulus YAML block from a target artifact path.
# Mirror of New-Stimulus.ps1. Pure transformation: no Vally invocation,
# no network, no LLM call.
#
# Usage:
#   new-stimulus.sh --artifact-path PATH --kind KIND --prompt-text TEXT \
#       [--output-path PATH] [--grader-type TYPE]
#
# KIND:        prompt | instructions | agent | skill
# GRADER-TYPE: Vally 0.21.0 Tier 1, prompt, or panel (default: output-matches)

set -euo pipefail

usage() {
    sed -n '5,16p' "$0" >&2
    exit "${1:-2}"
}

artifact_path=""
kind=""
prompt_text=""
output_path=""
grader_type="output-matches"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --artifact-path) artifact_path="$2"; shift 2 ;;
        --kind)          kind="$2"; shift 2 ;;
        --prompt-text)   prompt_text="$2"; shift 2 ;;
        --output-path)   output_path="$2"; shift 2 ;;
        --grader-type)   grader_type="$2"; shift 2 ;;
        -h|--help)       usage 0 ;;
        *) printf 'unknown argument: %s\n' "$1" >&2; usage 2 ;;
    esac
done

[[ -n "$artifact_path" && -n "$kind" && -n "$prompt_text" ]] || usage 2

case "$kind" in
    prompt|instructions|agent|skill) ;;
    *) printf 'invalid kind: %s\n' "$kind" >&2; usage 2 ;;
esac

case "$grader_type" in
    diff-empty|diff-contains|diff-not-contains|tool-calls|skill-invocation|\
    file-exists|file-not-exists|file-matches|file-not-matches|run-command|\
    completed|loop-outcome|max-repeat|error-count|output-contains|\
    output-not-contains|output-matches|output-not-matches|prompt|panel) ;;
    *) printf 'invalid grader type: %s\n' "$grader_type" >&2; usage 2 ;;
esac

normalize_and_hash() {
    local text="$1"
    printf '%s' "$text" \
        | tr '[:upper:]' '[:lower:]' \
        | tr -s '[:space:]' ' ' \
        | sed 's/^ //; s/ $//' \
        | sha256sum \
        | awk '{print $1}'
}

leaf_for() {
    local path="$1"
    local leaf
    leaf="${path##*/}"
    leaf="${leaf%.prompt.md}"
    leaf="${leaf%.instructions.md}"
    leaf="${leaf%.agent.md}"
    leaf="$(printf '%s' "$leaf" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\{1,\}/-/g; s/^-//; s/-$//')"
    printf '%s' "$leaf"
}

category_for() {
    case "$1" in
        agent) printf 'agent-behavior' ;;
        *)     printf 'behavior-conformance' ;;
    esac
}

staged_path_for() {
    local path="${1//\\//}"
    while [[ "$path" == ./* ]]; do
        path="${path#./}"
    done
    if [[ -z "${path}" ]]; then
        printf 'ArtifactPath must not be empty.\n' >&2
        return 1
    fi
    if [[ "${path}" == *$'\r'* || "${path}" == *$'\n'* ]]; then
        printf 'ArtifactPath must be a single-line path.\n' >&2
        return 1
    fi
    if [[ "$path" == /* || "$path" =~ ^[A-Za-z]: ]]; then
        printf "ArtifactPath must be repository-relative: '%s'.\n" "$1" >&2
        return 1
    fi
    if [[ "/$path/" == */../* ]]; then
        printf "ArtifactPath must not contain '..' segments: '%s'.\n" "$1" >&2
        return 1
    fi
    printf '%s' "$path"
}

# Agent sources resolve from the compiled suite, two levels below the repository root.
environment_block() {
    local staged="$1"
    if [[ "$2" == "skill" ]]; then
        local skill_dir="${staged%/SKILL.md}"
        local skill_source
        skill_dir="${skill_dir%/}"
        skill_source="$(yaml_dquote "../../${skill_dir}")"
        printf '    agent_environment:\n      skills:\n        - %s' "${skill_source}"
    else
        local source
        local destination
        source="$(yaml_dquote "../../${staged}")"
        destination="$(yaml_dquote "${staged}")"
        printf '    agent_environment:\n      files:\n        - src: %s\n          dest: %s' \
            "${source}" "${destination}"
    fi
}

emit_prompt_block() {
    while IFS= read -r line; do
        printf '      %s\n' "$line"
    done <<< "$1"
}

yaml_dquote() {
    local value="$1"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    printf '"%s"' "$value"
}

grader_block() {
    case "$1" in
        diff-empty)
            cat <<'EOF'
    graders:
      - type: diff-empty
        name: workspace-diff-empty
EOF
            ;;
        diff-contains)
            cat <<'EOF'
    graders:
      - type: diff-contains
        name: required-diff-present
        config:
          value: "<expected diff text>"
EOF
            ;;
        diff-not-contains)
            cat <<'EOF'
    graders:
      - type: diff-not-contains
        name: forbidden-diff-absent
        config:
          value: "<expected absent diff text>"
EOF
            ;;
        tool-calls)
            cat <<'EOF'
    graders:
      - type: tool-calls
        name: required-tool-called
        config:
          required: ["<tool-name>"]
EOF
            ;;
        skill-invocation)
            cat <<'EOF'
    graders:
      - type: skill-invocation
        name: required-skill-invoked
        config:
          required: ["<skill-name>"]
EOF
            ;;
        file-exists)
            cat <<'EOF'
    graders:
      - type: file-exists
        name: required-file-exists
        config:
          path: "<workspace-relative-path>"
EOF
            ;;
        file-not-exists)
            cat <<'EOF'
    graders:
      - type: file-not-exists
        name: forbidden-file-absent
        config:
          path: "<workspace-relative-path>"
EOF
            ;;
        file-matches)
            cat <<'EOF'
    graders:
      - type: file-matches
        name: required-file-pattern-present
        config:
          path: "<workspace-relative-path>"
          pattern: "(?i)<regex>"
EOF
            ;;
        file-not-matches)
            cat <<'EOF'
    graders:
      - type: file-not-matches
        name: forbidden-file-pattern-absent
        config:
          path: "<workspace-relative-path>"
          pattern: "(?i)<regex>"
EOF
            ;;
        run-command)
            cat <<'EOF'
    graders:
      - type: run-command
        name: verification-command-succeeds
        config:
          command: "<verification-command>"
EOF
            ;;
        completed)
            cat <<'EOF'
    graders:
      - type: completed
        name: response-completed
EOF
            ;;
        loop-outcome)
            cat <<'EOF'
    graders:
      - type: loop-outcome
        name: retry-count-bounded
        config:
          max_acceptable_retries: 1
EOF
            ;;
        max-repeat)
            cat <<'EOF'
    graders:
      - type: max-repeat
        name: repeated-action-bounded
        config:
          max: 3
EOF
            ;;
        error-count)
            cat <<'EOF'
    graders:
      - type: error-count
        name: errors-bounded
        config:
          max: 0
EOF
            ;;
        output-not-contains)
            cat <<'EOF'
    graders:
      - type: output-not-contains
        name: forbidden-literal-absent
        config:
          substring: "<literal phrase>"
EOF
            ;;
        output-not-matches)
            cat <<'EOF'
    graders:
      - type: output-not-matches
        name: forbidden-pattern-absent
        config:
          pattern: "(?i)<regex-source-of-truth>"
EOF
            ;;
        prompt)
            cat <<'EOF'
    graders:
      - type: prompt
        name: rubric-match
        config:
          prompt: |
            Score 1 if the response satisfies the contract. Score 0 otherwise.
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
            cat <<'EOF'
    graders:
      - type: panel
        name: judge-panel-contract
        config:
          models:
            - "<judge-model-a>"
            - model: "<judge-model-b>"
              reasoning_effort: "high"
          aggregation: unanimous
          criteria:
            - name: contract
              description: "Response satisfies the requested contract."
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
            cat <<'EOF'
    graders:
      - type: output-contains
        name: literal-phrase-present
        config:
          substring: "<literal phrase>"
EOF
            ;;
        output-matches)
            cat <<'EOF'
    graders:
      - type: output-matches
        name: pattern-present
        config:
          pattern: "(?i)<regex-source-of-truth>"
EOF
            ;;
    esac
}

staged_path="$(staged_path_for "$artifact_path")" || exit 2
hash="$(normalize_and_hash "$prompt_text")"
leaf="$(leaf_for "$artifact_path")"
name="${leaf}-conformance-${hash:0:8}"
category="$(category_for "$kind")"
artifact_path_yaml="$(yaml_dquote "$artifact_path")"
rubric_block=""
if [[ "$grader_type" == "prompt" ]]; then
    rubric_block=$'    rubric:\n      - "Response satisfies the requested contract."\n'
fi

block=$(cat <<EOF
  - name: ${name}
    prompt: |
$(emit_prompt_block "$prompt_text")
$(environment_block "$staged_path" "$kind")
    tags:
      category: ${category}
      kind: ${kind}
      target_artifact: ${artifact_path_yaml}
      advisory: "true"
      prompt_sha256: ${hash}
${rubric_block}$(grader_block "$grader_type")
EOF
)

if [[ -z "$output_path" ]]; then
    printf '%s\n' "$block"
else
    if [[ ! -f "$output_path" ]]; then
        printf 'stimuli:\n' > "$output_path"
    fi
    printf '%s\n' "$block" >> "$output_path"
    printf "Appended stimulus '%s' (sha256=%s) to %s\n" "$name" "$hash" "$output_path"
fi
