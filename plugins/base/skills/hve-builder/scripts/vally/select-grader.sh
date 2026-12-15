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

canonical_grader_type() {
    case "$1" in
        regex) printf 'output-matches' ;;
        contains) printf 'output-contains' ;;
        semantic_similarity) printf 'prompt' ;;
        completed|skill-invocation|tool-calls|diff-empty|output-contains|output-matches|prompt)
            printf '%s' "$1"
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
skill|1|required frontmatter fields|output-matches
skill|2|name matches directory|prompt
skill|4|h1 title matches skill purpose|prompt
skill|5|required content sections|prompt
skill|6|relative path portability|prompt
skill|7|progressive disclosure structure|prompt
skill|8|script parity for cross-platform helpers|prompt
skill|9|troubleshooting section|output-matches
skill|10|semantic invocation alignment|prompt
EOF
    printf "Check '%s' not found in the %s mapping.\n" "$1" "$kind" >&2
    return 1
}

if [[ -n "$grader_type" ]]; then
    grader_type="$(canonical_grader_type "$grader_type")" || exit 2
else
    grader_type="$(resolve_check_grader "$check")" || exit 1
fi

grader_name="$(slugify "$check")"
case "$grader_name" in
    completed|skill-invocation|tool-calls|diff-empty|output-contains|output-matches|prompt)
        grader_name="$(slugify "${grader_name}-check")"
        ;;
esac

printf '  - type: %s\n' "$grader_type"
printf '    name: %s\n' "$grader_name"
if [[ "$advisory" == true ]]; then
    printf '    must_pass: false\n'
fi

case "$grader_type" in
    completed|diff-empty) ;;
    skill-invocation)
        printf '    config:\n'
        printf '      required: ["%s"]\n' "$grader_name"
        ;;
    tool-calls)
        printf '    config:\n'
        printf '      required: ["view"]\n'
        ;;
    output-contains)
        printf '    config:\n'
        printf '      substring: "<literal phrase>"\n'
        ;;
    output-matches)
        printf '    config:\n'
        printf '      pattern: "(?i)<regex-source-of-truth>"\n'
        ;;
    prompt)
        printf '    config:\n'
        printf '      prompt: |\n'
        printf '        Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.\n'
        printf '      scoring: scale_1_5\n'
        printf '      threshold: 0.85\n'
        ;;
esac
