#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Emits one Vally 0.23.0 grader list entry from a deterministic mapping.

set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  select-grader.sh --kind KIND --check NAME [--grader-type TYPE] [--advisory]
      [--target-skill NAME] [--expected-path PATH] [--expected-value VALUE]
EOF
    exit "${1:-2}"
}

require_value() {
    if [[ $# -lt 2 || -z "$2" ]]; then
        printf 'missing value for %s\n' "$1" >&2
        usage 2
    fi
}

kind=""
check=""
grader_type=""
advisory=false
target_skill=""
expected_path=""
expected_value=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --kind)
            require_value "$1" "${2-}"
            kind="$2"
            shift 2
            ;;
        --check)
            require_value "$1" "${2-}"
            check="$2"
            shift 2
            ;;
        --grader-type)
            require_value "$1" "${2-}"
            grader_type="$2"
            shift 2
            ;;
        --advisory)
            advisory=true
            shift
            ;;
        --target-skill)
            require_value "$1" "${2-}"
            target_skill="$2"
            shift 2
            ;;
        --expected-path)
            require_value "$1" "${2-}"
            expected_path="$2"
            shift 2
            ;;
        --expected-value)
            require_value "$1" "${2-}"
            expected_value="$2"
            shift 2
            ;;
        -h|--help)
            usage 0
            ;;
        *)
            printf 'unknown argument: %s\n' "$1" >&2
            usage 2
            ;;
    esac
done

[[ -n "$kind" && -n "$check" ]] || usage 2

case "$kind" in
    prompt|instructions|agent|skill) ;;
    *)
        printf 'invalid kind: %s\n' "$kind" >&2
        exit 2
        ;;
esac

slugify() {
    local slug
    slug="$(LC_ALL=C printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9][^a-z0-9]*/-/g; s/^-//; s/-$//')"
    [[ -n "$slug" ]] || slug="check"
    printf '%s' "${slug:0:60}" | sed 's/-$//'
}

yaml_dquote() {
    printf '%s' "$1" | python3 -c 'import json, sys; print(json.dumps(sys.stdin.read()), end="")'
}

canonical_grader_type() {
    local normalized
    normalized="$(LC_ALL=C printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    case "$normalized" in
        exit-success) printf 'completed' ;;
        regex) printf 'output-matches' ;;
        contains|containsall|equals) printf 'output-contains' ;;
        semantic_similarity) printf 'prompt' ;;
        completed|error-count|skill-invocation|tool-calls|diff-empty|diff-contains|diff-not-contains|file-exists|file-not-exists|file-matches|file-not-matches|output-contains|output-not-contains|output-matches|output-not-matches|prompt)
            printf '%s' "$normalized"
            ;;
        *)
            printf 'invalid grader type: %s\n' "$1" >&2
            return 1
            ;;
    esac
}

resolve_check_grader() {
    local candidate
    candidate="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    local row_kind
    local number
    local title
    local mapped
    local title_slug
    while IFS='|' read -r row_kind number title mapped; do
        [[ "$row_kind" == "$kind" ]] || continue
        title_slug="$(slugify "$title")"
        if [[ "$candidate" == "$title" ||
            "$candidate" == "$title_slug" ||
            "$candidate" == "check ${number}: ${title}" ||
            "$candidate" == "check-${number}-${title_slug}" ]]; then
            printf '%s' "$mapped"
            return 0
        fi
    done <<'EOF'
prompt|1|required frontmatter fields|output-matches
prompt|2|agent delegation without duplication|prompt
prompt|3|inputs documentation format|output-matches
prompt|4|argument hint format|output-matches
prompt|5|protocol structure presence|output-matches
prompt|6|step and phase heading consistency|output-matches
prompt|7|file references as markdown links|output-matches
prompt|8|url references as markdown links|output-matches
prompt|9|list type matches purpose|prompt
prompt|10|prompt design principles|prompt
prompt|11|few-shot examples in fenced code blocks|output-matches
prompt|12|subagent invocation uses human-readable names|output-matches
instructions|1|required frontmatter fields|output-matches
instructions|2|applyto glob validity|prompt
instructions|3|scope or applicability statement|output-matches
instructions|4|core conventions as bulleted rules|output-matches
instructions|5|code examples in fenced blocks|output-matches
instructions|6|patterns to avoid section|output-matches
instructions|7|validation tooling references|output-matches
instructions|8|cross-file consistency with shared standards|prompt
agent|1|required frontmatter fields|output-matches
agent|2|conversational vs autonomous protocol distinction|prompt
agent|3|next agent named in the body|output-matches
agent|4|subagent user-invocable flag|output-matches
agent|5|subagent structural template|output-matches
agent|6|skill preloads and named activation|output-matches
agent|7|tool restrictions format|prompt
agent|8|subagent delegation by human-readable name|output-matches
agent|9|phase and step heading consistency|output-matches
skill|1|natural positive trigger|skill-invocation
skill|2|near-miss negative route|skill-invocation
skill|3|manual slash activation|skill-invocation
skill|4|required frontmatter fields and directory match|output-matches
skill|5|relative path portability|output-matches
skill|6|progressive disclosure structure|output-matches
skill|7|read-only mode discipline|diff-empty
skill|8|script parity for cross-platform helpers|output-matches
skill|9|h1 purpose alignment|output-matches
skill|10|required frontmatter fields|output-matches
skill|11|troubleshooting section|output-matches
EOF
    printf "Check '%s' not found in the %s mapping.\n" "$1" "$kind" >&2
    return 1
}

if [[ -n "$grader_type" ]]; then
    grader_type="$(canonical_grader_type "$grader_type")" || exit 2
else
    grader_type="$(resolve_check_grader "$check")" || exit 1
fi

check_slug="$(slugify "$check")"
grader_name="$check_slug"
case "$grader_name" in
    completed|exit-success|error-count|skill-invocation|tool-calls|diff-empty|diff-contains|diff-not-contains|file-exists|file-not-exists|file-contains|file-not-contains|file-matches|file-not-matches|output-contains|output-not-contains|output-matches|output-not-matches|transcript-contains|transcript-not-contains|transcript-matches|transcript-not-matches|assistant-contains-tool-output|system-event|custom-metrics|max-repeat|loop-outcome|run-command|program|prompt|panel|turn-count|token-budget|tool-call-count|step-count|wall-time)
        grader_name="$(slugify "${grader_name}-check")"
        ;;
esac

if [[ -n "$target_skill" ]]; then
    resolved_skill="$(slugify "$target_skill")"
else
    resolved_skill="$check_slug"
fi

printf '  - type: %s\n' "$grader_type"
printf '    name: %s\n' "$grader_name"
if [[ "$advisory" == true ]]; then
    printf '    must_pass: false\n'
fi

case "$grader_type" in
    completed|diff-empty) ;;
    error-count)
        printf '    config:\n'
        printf '      max: 0\n'
        ;;
    skill-invocation)
        printf '    config:\n'
        printf '      required: [%s]\n' "$(yaml_dquote "$resolved_skill")"
        ;;
    tool-calls)
        printf '    config:\n'
        printf '      required: ["view"]\n'
        ;;
    diff-contains)
        value="${expected_value:-<expected diff snippet>}"
        printf '    config:\n'
        printf '      value: %s\n' "$(yaml_dquote "$value")"
        ;;
    diff-not-contains)
        value="${expected_value:-<forbidden diff snippet>}"
        printf '    config:\n'
        printf '      value: %s\n' "$(yaml_dquote "$value")"
        ;;
    file-exists)
        path_val="${expected_path:-<expected-file-path>}"
        printf '    config:\n'
        printf '      path: %s\n' "$(yaml_dquote "$path_val")"
        ;;
    file-not-exists)
        path_val="${expected_path:-<forbidden-file-path>}"
        printf '    config:\n'
        printf '      path: %s\n' "$(yaml_dquote "$path_val")"
        ;;
    file-matches)
        path_val="${expected_path:-<expected-file-path>}"
        pattern_val="${expected_value:-(?i)<expected-file-pattern>}"
        printf '    config:\n'
        printf '      path: %s\n' "$(yaml_dquote "$path_val")"
        printf '      pattern: %s\n' "$(yaml_dquote "$pattern_val")"
        ;;
    file-not-matches)
        path_val="${expected_path:-<expected-file-path>}"
        pattern_val="${expected_value:-(?i)<forbidden-file-pattern>}"
        printf '    config:\n'
        printf '      path: %s\n' "$(yaml_dquote "$path_val")"
        printf '      pattern: %s\n' "$(yaml_dquote "$pattern_val")"
        ;;
    output-contains)
        substring_val="${expected_value:-<literal phrase>}"
        printf '    config:\n'
        printf '      substring: %s\n' "$(yaml_dquote "$substring_val")"
        ;;
    output-not-contains)
        substring_val="${expected_value:-<forbidden literal phrase>}"
        printf '    config:\n'
        printf '      substring: %s\n' "$(yaml_dquote "$substring_val")"
        ;;
    output-matches)
        pattern_val="${expected_value:-(?i)<regex-source-of-truth>}"
        printf '    config:\n'
        printf '      pattern: %s\n' "$(yaml_dquote "$pattern_val")"
        ;;
    output-not-matches)
        pattern_val="${expected_value:-(?i)<forbidden-regex-pattern>}"
        printf '    config:\n'
        printf '      pattern: %s\n' "$(yaml_dquote "$pattern_val")"
        ;;
    prompt)
        printf '    config:\n'
        printf '      prompt: |\n'
        printf '        Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.\n'
        printf '      scoring: scale_1_5\n'
        printf '      threshold: 0.85\n'
        printf '      evidence:\n'
        printf '        - trajectory\n'
        ;;
esac
