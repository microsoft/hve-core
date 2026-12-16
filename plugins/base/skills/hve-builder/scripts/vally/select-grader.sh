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
      [--target-skill NAME] [--disallowed] [--expected-path PATH] [--expected-value VALUE]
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
disallowed=false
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
        --disallowed)
            disallowed=true
            shift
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

resolve_check_entry() {
    local candidate
    candidate="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    local row_kind
    local number
    local title
    local mapped
    local route
    local title_slug
    while IFS='|' read -r row_kind number title mapped route; do
        [[ "$row_kind" == "$kind" ]] || continue
        title_slug="$(slugify "$title")"
        if [[ "$candidate" == "$title" ||
            "$candidate" == "$title_slug" ||
            "$candidate" == "check ${number}: ${title}" ||
            "$candidate" == "check-${number}-${title_slug}" ]]; then
            printf '%s|%s' "$mapped" "$route"
            return 0
        fi
    done <<'EOF'
prompt|1|required frontmatter fields|output-matches|
prompt|2|agent delegation without duplication|prompt|
prompt|3|inputs documentation format|output-matches|
prompt|4|argument hint format|output-matches|
prompt|5|protocol structure presence|output-matches|
prompt|6|step and phase heading consistency|output-matches|
prompt|7|file references as markdown links|output-matches|
prompt|8|url references as markdown links|output-matches|
prompt|9|list type matches purpose|prompt|
prompt|10|prompt design principles|prompt|
prompt|11|few-shot examples in fenced code blocks|output-matches|
prompt|12|subagent invocation uses human-readable names|output-matches|
instructions|1|required frontmatter fields|output-matches|
instructions|2|applyto glob validity|prompt|
instructions|3|scope or applicability statement|output-matches|
instructions|4|core conventions as bulleted rules|output-matches|
instructions|5|code examples in fenced blocks|output-matches|
instructions|6|patterns to avoid section|output-matches|
instructions|7|validation tooling references|output-matches|
instructions|8|cross-file consistency with shared standards|prompt|
agent|1|required frontmatter fields|output-matches|
agent|2|conversational vs autonomous protocol distinction|prompt|
agent|3|next agent named in the body|output-matches|
agent|4|subagent user-invocable flag|output-matches|
agent|5|subagent structural template|output-matches|
agent|6|skill preloads and named activation|output-matches|
agent|7|tool restrictions format|prompt|
agent|8|subagent delegation by human-readable name|output-matches|
agent|9|phase and step heading consistency|output-matches|
skill|1|natural positive trigger|skill-invocation|positive
skill|2|near-miss negative route|skill-invocation|negative
skill|3|manual slash activation (`disable-model-invocation: true`)|skill-invocation|positive
skill|3|manual slash activation (disable-model-invocation: true)|skill-invocation|positive
skill|3|manual slash activation|skill-invocation|positive
skill|4|required frontmatter fields and directory match|output-matches|
skill|5|relative path portability|output-matches|
skill|6|progressive disclosure structure|output-matches|
skill|7|read-only mode discipline|diff-empty|
skill|8|script parity for cross-platform helpers|output-matches|
skill|9|h1 purpose alignment|output-matches|
skill|10|required frontmatter fields|output-matches|
skill|11|troubleshooting section|output-matches|
EOF
    return 1
}

matched_type=""
resolved_route=""
if matched_entry="$(resolve_check_entry "$check")"; then
    matched_type="${matched_entry%%|*}"
    resolved_route="${matched_entry#*|}"
fi
if [[ "$disallowed" == true ]]; then
    resolved_route="negative"
fi

if [[ -n "$grader_type" ]]; then
    grader_type="$(canonical_grader_type "$grader_type")" || exit 2
elif [[ -n "$matched_type" ]]; then
    grader_type="$matched_type"
else
    printf "Check '%s' not found in the %s mapping.\n" "$check" "$kind" >&2
    exit 1
fi

check_slug="$(slugify "$check")"
grader_name="$check_slug"
case "$grader_name" in
    completed|exit-success|error-count|skill-invocation|tool-calls|diff-empty|diff-contains|diff-not-contains|file-exists|file-not-exists|file-contains|file-not-contains|file-matches|file-not-matches|output-contains|output-not-contains|output-matches|output-not-matches|transcript-contains|transcript-not-contains|transcript-matches|transcript-not-matches|assistant-contains-tool-output|system-event|custom-metrics|max-repeat|loop-outcome|run-command|program|prompt|panel|turn-count|token-budget|tool-call-count|step-count|wall-time)
        grader_name="$(slugify "${grader_name}-check")"
        ;;
esac

if [[ "$grader_type" == "skill-invocation" ]]; then
    if [[ -z "${target_skill// /}" ]]; then
        printf 'TargetSkill is required for skill-invocation graders.\n' >&2
        exit 2
    fi
fi

case "$grader_type" in
    file-exists|file-not-exists|file-matches|file-not-matches)
        if [[ -z "${expected_path// /}" ]]; then
            printf 'ExpectedPath is required for %s graders.\n' "$grader_type" >&2
            exit 2
        fi
        ;;
esac

case "$grader_type" in
    diff-contains|diff-not-contains|file-matches|file-not-matches|output-contains|output-not-contains|output-matches|output-not-matches)
        if [[ -z "$expected_value" ]]; then
            printf 'ExpectedValue is required for %s graders.\n' "$grader_type" >&2
            exit 2
        fi
        ;;
esac

quoted_skill=""
quoted_path=""
quoted_value=""
if [[ "$grader_type" == "skill-invocation" ]]; then
    resolved_skill="$(slugify "$target_skill")"
    quoted_skill="$(yaml_dquote "$resolved_skill")" || exit 1
fi
if [[ -n "$expected_path" ]]; then
    quoted_path="$(yaml_dquote "$expected_path")" || exit 1
fi
if [[ -n "$expected_value" ]]; then
    quoted_value="$(yaml_dquote "$expected_value")" || exit 1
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
        if [[ "$resolved_route" == "negative" ]]; then
            printf '    config:\n'
            printf '      disallowed: [%s]\n' "$quoted_skill"
        else
            printf '    scope: parent\n'
            printf '    turn: 0\n'
            printf '    config:\n'
            printf '      required: [%s]\n' "$quoted_skill"
        fi
        ;;
    tool-calls)
        printf '    config:\n'
        printf '      required: ["view"]\n'
        ;;
    diff-contains|diff-not-contains)
        printf '    config:\n'
        printf '      value: %s\n' "$quoted_value"
        ;;
    file-exists|file-not-exists)
        printf '    config:\n'
        printf '      path: %s\n' "$quoted_path"
        ;;
    file-matches|file-not-matches)
        printf '    config:\n'
        printf '      path: %s\n' "$quoted_path"
        printf '      pattern: %s\n' "$quoted_value"
        ;;
    output-contains|output-not-contains)
        printf '    config:\n'
        printf '      substring: %s\n' "$quoted_value"
        ;;
    output-matches|output-not-matches)
        printf '    config:\n'
        printf '      pattern: %s\n' "$quoted_value"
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
