#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Scaffolds a Vally 0.23.0 stimulus without invoking Vally or a model.
# Duplicate prompts are skipped before an output file is changed.

set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  new-stimulus.sh --artifact-path PATH --kind KIND --prompt-text TEXT
      [--output-path PATH] [--target-spec-path PATH]
      [--grader-type TYPE] [--tag key=value] [--advisory-grader]
      [--expected-path PATH] [--expected-value VALUE]

KIND:
  prompt, instructions, agent, or skill

GRADER TYPE:
  output-matches, output-not-matches, output-contains, output-not-contains,
  completed, error-count, diff-empty, diff-contains, diff-not-contains,
  file-exists, file-not-exists, file-matches, file-not-matches,
  skill-invocation, tool-calls, or prompt
EOF
    exit "${1:-2}"
}

require_value() {
    if [[ $# -lt 2 || -z "$2" ]]; then
        printf 'missing value for %s\n' "$1" >&2
        usage 2
    fi
}

artifact_path=""
kind=""
prompt_text=""
output_path=""
target_spec_path=""
grader_type="output-matches"
advisory_grader=false
expected_path=""
expected_value=""
tags=()
tag_count=0
tag_keys=()
tag_values=()
tag_key_count=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --artifact-path)
            require_value "$1" "${2-}"
            artifact_path="$2"
            shift 2
            ;;
        --kind)
            require_value "$1" "${2-}"
            kind="$2"
            shift 2
            ;;
        --prompt-text)
            require_value "$1" "${2-}"
            prompt_text="$2"
            shift 2
            ;;
        --output-path)
            require_value "$1" "${2-}"
            output_path="$2"
            shift 2
            ;;
        --target-spec-path)
            require_value "$1" "${2-}"
            target_spec_path="$2"
            shift 2
            ;;
        --grader-type)
            require_value "$1" "${2-}"
            grader_type="$2"
            shift 2
            ;;
        --tag)
            require_value "$1" "${2-}"
            tags[$tag_count]="$2"
            ((tag_count += 1))
            shift 2
            ;;
        --advisory-grader)
            advisory_grader=true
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

[[ -n "$artifact_path" && -n "$kind" && -n "$prompt_text" ]] || usage 2

case "$kind" in
    prompt|instructions|agent|skill) ;;
    *)
        printf 'invalid kind: %s\n' "$kind" >&2
        exit 2
        ;;
esac

case "$grader_type" in
    output-matches|output-not-matches|output-contains|output-not-contains|completed|error-count|diff-empty|diff-contains|diff-not-contains|file-exists|file-not-exists|file-matches|file-not-matches|skill-invocation|tool-calls|prompt) ;;
    *)
        printf 'invalid grader type: %s\n' "$grader_type" >&2
        exit 2
        ;;
esac

repository_path() {
    local input="$1"
    local label="$2"
    local path="${input//\\//}"
    local -a input_parts=()
    local -a output_parts=()
    local segment

    if [[ "$path" == *$'\r'* || "$path" == *$'\n'* ]]; then
        printf '%s must be a single-line path.\n' "$label" >&2
        return 1
    fi
    if [[ "$path" == /* || "$path" =~ ^[A-Za-z]: ]]; then
        printf "%s must be repository-relative: '%s'.\n" "$label" "$input" >&2
        return 1
    fi

    IFS='/' read -r -a input_parts <<< "$path"
    for segment in "${input_parts[@]}"; do
        if [[ "$segment" == ".." ]]; then
            printf "%s must not contain '..' segments: '%s'.\n" "$label" "$input" >&2
            return 1
        fi
        if [[ -n "$segment" && "$segment" != "." ]]; then
            output_parts+=("$segment")
        fi
    done
    if [[ ${#output_parts[@]} -eq 0 ]]; then
        printf '%s must not be empty.\n' "$label" >&2
        return 1
    fi

    local old_ifs="$IFS"
    IFS='/'
    printf '%s' "${output_parts[*]}"
    IFS="$old_ifs"
}

slugify() {
    local slug
    slug="$(LC_ALL=C printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9][^a-z0-9]*/-/g; s/^-//; s/-$//')"
    if [[ -z "$slug" ]]; then
        slug="artifact"
    fi
    printf '%s' "$slug"
}

normalize_and_hash() {
    printf '%s' "$1" | python3 -c 'import hashlib, re, sys, unicodedata; t = unicodedata.normalize("NFC", sys.stdin.read()).lower(); t = re.sub(r"\s+", " ", t).strip(); print(hashlib.sha256(t.encode("utf-8")).hexdigest())'
}

yaml_dquote() {
    printf '%s' "$1" | python3 -c 'import json, sys; print(json.dumps(sys.stdin.read()), end="")'
}

is_in_repo_spec() {
    [[ "$1" =~ ^evals/specs/[^/]+\.eval\.ya?ml$ ]]
}

owner_for() {
    local artifact="$1"
    local plugin="${artifact#plugins/}"
    plugin="${plugin%%/*}"
    case "$plugin" in
        base|delivery|experimentation|planning|trust-and-safety)
            printf 'hve-%s' "$plugin"
            ;;
        *) return 1 ;;
    esac
}

category_for() {
    if is_in_repo_spec "$2"; then
        printf 'behavior-conformance'
    elif [[ "$1" == "agent" ]]; then
        printf 'agent-behavior'
    else
        printf 'behavior-conformance'
    fi
}

leaf_for() {
    local path="$1"
    local kind="$2"
    local leaf="${path##*/}"
    local lower_leaf
    lower_leaf="$(printf '%s' "$leaf" | tr '[:upper:]' '[:lower:]')"
    if [[ "$kind" == "skill" && "$lower_leaf" == "skill.md" ]]; then
        local directory="${path%/*}"
        if [[ "$directory" == "$path" ]]; then
            leaf="skill"
        else
            leaf="${directory##*/}"
        fi
    else
        leaf="$(printf '%s' "$leaf" | tr '[:upper:]' '[:lower:]')"
        leaf="${leaf%.prompt.md}"
        leaf="${leaf%.instructions.md}"
        leaf="${leaf%.agent.md}"
    fi
    slugify "$leaf"
}

skill_directory() {
    local path="$1"
    if [[ "$path" == */SKILL.md || "$path" == SKILL.md ]]; then
        local directory="${path%/SKILL.md}"
        if [[ -z "$directory" || "$directory" == "$path" ]]; then
            printf '.'
        else
            printf '%s' "${directory%/}"
        fi
    else
        printf '%s' "$path"
    fi
}

spec_relative_path() {
    local artifact="$1"
    local target="$2"
    if [[ -z "$target" ]]; then
        printf '../../%s' "$artifact"
        return
    fi

    local -a spec_parts=()
    local -a spec_directory=()
    local -a artifact_parts=()
    local spec_directory_count=0
    local common=0
    local index
    local -a relative_parts=()
    IFS='/' read -r -a spec_parts <<< "$target"
    IFS='/' read -r -a artifact_parts <<< "$artifact"
    if [[ ${#spec_parts[@]} -gt 1 ]]; then
        spec_directory=("${spec_parts[@]:0:${#spec_parts[@]}-1}")
        spec_directory_count=${#spec_parts[@]}
        ((spec_directory_count -= 1))
    fi
    while [[ $common -lt $spec_directory_count &&
        $common -lt ${#artifact_parts[@]} &&
        "${spec_directory[$common]}" == "${artifact_parts[$common]}" ]]; do
        ((common += 1))
    done
    for ((index = common; index < spec_directory_count; index++)); do
        relative_parts+=("..")
    done
    for ((index = common; index < ${#artifact_parts[@]}; index++)); do
        relative_parts+=("${artifact_parts[$index]}")
    done
    if [[ ${#relative_parts[@]} -eq 0 ]]; then
        printf '.'
        return
    fi
    local old_ifs="$IFS"
    IFS='/'
    printf '%s' "${relative_parts[*]}"
    IFS="$old_ifs"
}

parse_tags() {
    local tag
    local key
    local value
    local existing
    tag_keys=()
    tag_values=()
    tag_key_count=0
    for ((tag_index = 0; tag_index < tag_count; tag_index++)); do
        tag="${tags[$tag_index]}"
        if [[ "$tag" != *=* ]]; then
            printf "Tag '%s' must use key=value form.\n" "$tag" >&2
            return 1
        fi
        key="${tag%%=*}"
        value="${tag#*=}"
        if [[ ! "$key" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
            printf "Tag key '%s' is invalid.\n" "$key" >&2
            return 1
        fi
        if [[ "$key" == "owner" && -z "$value" ]]; then
            printf 'Tag owner must be non-empty.\n' >&2
            return 1
        fi
        case "$key" in
            advisory|prompt_sha256|category|kind|target_artifact)
                printf "Tag '%s' is reserved and cannot be overridden.\n" "$key" >&2
                return 1
                ;;
        esac
        for ((key_index = 0; key_index < tag_key_count; key_index++)); do
            if [[ "${tag_keys[$key_index]}" == "$key" ]]; then
                printf "Tag '%s' is specified more than once.\n" "$key" >&2
                return 1
            fi
        done
        tag_keys[$tag_key_count]="$key"
        tag_values[$tag_key_count]="$value"
        ((tag_key_count += 1))
    done
}

emit_prompt_block() {
    while IFS= read -r line; do
        printf '      %s\n' "$line"
    done <<< "$1"
}

yaml_block_prompt_safe() {
    local text="$1"
    [[ -n "$text" ]] || return 1
    [[ "$text" != [[:space:]]* ]] || return 1
    [[ "$text" != *$'\r'* ]] || return 1
    [[ "$text" != *$'\n' ]] || return 1
}

grader_block() {
    local type="$1"
    local name="$2"
    local skill_slug="$3"
    printf '    graders:\n'
    printf '      - type: %s\n' "$type"
    printf '        name: %s\n' "$name"
    if [[ "$advisory_grader" == true ]]; then
        printf '        must_pass: false\n'
    fi
    case "$type" in
        completed|diff-empty) ;;
        error-count)
            printf '        config:\n'
            printf '          max: 0\n'
            ;;
        skill-invocation)
            printf '        config:\n'
            printf '          required: [%s]\n' "$(yaml_dquote "$skill_slug")"
            ;;
        tool-calls)
            printf '        config:\n'
            printf '          required: ["view"]\n'
            ;;
        diff-contains)
            local val="${expected_value:-<expected diff snippet>}"
            printf '        config:\n'
            printf '          value: %s\n' "$(yaml_dquote "$val")"
            ;;
        diff-not-contains)
            local val="${expected_value:-<forbidden diff snippet>}"
            printf '        config:\n'
            printf '          value: %s\n' "$(yaml_dquote "$val")"
            ;;
        file-exists)
            local path_val="${expected_path:-<expected-file-path>}"
            printf '        config:\n'
            printf '          path: %s\n' "$(yaml_dquote "$path_val")"
            ;;
        file-not-exists)
            local path_val="${expected_path:-<forbidden-file-path>}"
            printf '        config:\n'
            printf '          path: %s\n' "$(yaml_dquote "$path_val")"
            ;;
        file-matches)
            local path_val="${expected_path:-<expected-file-path>}"
            local pat_val="${expected_value:-(?i)<expected-file-pattern>}"
            printf '        config:\n'
            printf '          path: %s\n' "$(yaml_dquote "$path_val")"
            printf '          pattern: %s\n' "$(yaml_dquote "$pat_val")"
            ;;
        file-not-matches)
            local path_val="${expected_path:-<expected-file-path>}"
            local pat_val="${expected_value:-(?i)<forbidden-file-pattern>}"
            printf '        config:\n'
            printf '          path: %s\n' "$(yaml_dquote "$path_val")"
            printf '          pattern: %s\n' "$(yaml_dquote "$pat_val")"
            ;;
        output-contains)
            local sub_val="${expected_value:-<literal phrase>}"
            printf '        config:\n'
            printf '          substring: %s\n' "$(yaml_dquote "$sub_val")"
            ;;
        output-not-contains)
            local sub_val="${expected_value:-<forbidden literal phrase>}"
            printf '        config:\n'
            printf '          substring: %s\n' "$(yaml_dquote "$sub_val")"
            ;;
        output-matches)
            local pat_val="${expected_value:-(?i)<regex-source-of-truth>}"
            printf '        config:\n'
            printf '          pattern: %s\n' "$(yaml_dquote "$pat_val")"
            ;;
        output-not-matches)
            local pat_val="${expected_value:-(?i)<forbidden-regex-pattern>}"
            printf '        config:\n'
            printf '          pattern: %s\n' "$(yaml_dquote "$pat_val")"
            ;;
        prompt)
            printf '        config:\n'
            printf '          prompt: |\n'
            printf '            Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.\n'
            printf '          scoring: scale_1_5\n'
            printf '          threshold: 0.85\n'
            printf '          evidence:\n'
            printf '            - trajectory\n'
            ;;
    esac
}

eval_name_for() {
    local leaf="${1##*/}"
    leaf="${leaf%.eval.yaml}"
    leaf="${leaf%.eval.yml}"
    leaf="${leaf%.yaml}"
    leaf="${leaf%.yml}"
    slugify "$leaf"
}

staged_path="$(repository_path "$artifact_path" 'ArtifactPath')" || exit 2
if [[ -z "$target_spec_path" &&
    "$output_path" =~ (^|/)(evals/specs/[^/]+\.eval\.ya?ml)$ ]]; then
    target_spec_path="${BASH_REMATCH[2]}"
fi
if [[ -n "$target_spec_path" ]]; then
    target_spec_path="$(repository_path "$target_spec_path" 'TargetSpecPath')" || exit 2
fi
parse_tags || exit 2
if is_in_repo_spec "$target_spec_path"; then
    owner_present=false
    for ((owner_index = 0; owner_index < tag_key_count; owner_index++)); do
        if [[ "${tag_keys[$owner_index]}" == "owner" ]]; then
            owner_present=true
            break
        fi
    done
    if [[ "$owner_present" == false ]]; then
        if ! owner="$(owner_for "$staged_path")"; then
            printf 'Owner tag is required when the artifact owner cannot be derived.\n' >&2
            exit 2
        fi
        tag_keys[$tag_key_count]="owner"
        tag_values[$tag_key_count]="$owner"
        ((tag_key_count += 1))
    fi
fi

hash="$(normalize_and_hash "$prompt_text")"
hash8="${hash:0:8}"
artifact_leaf="$(leaf_for "$staged_path" "$kind")"
name="${artifact_leaf}-conformance-${hash8}"
grader_suffix="-${hash8}-grader"
max_leaf_length=$((60 - ${#grader_suffix}))
grader_leaf="${artifact_leaf:0:max_leaf_length}"
grader_leaf="${grader_leaf%-}"
[[ -n "$grader_leaf" ]] || grader_leaf="artifact"
grader_name="${grader_leaf}${grader_suffix}"
category="$(category_for "$kind" "$target_spec_path")"

environment_artifact="$staged_path"
if [[ "$kind" == "skill" ]]; then
    environment_artifact="$(skill_directory "$staged_path")"
fi
source_path="$(spec_relative_path "$environment_artifact" "$target_spec_path")"
source_yaml="$(yaml_dquote "$source_path")"
destination_yaml="$(yaml_dquote "$staged_path")"

if [[ "$kind" == "skill" ]]; then
    environment_block=$(cat <<EOF
    agent_environment:
      skills:
        - ${source_yaml}
EOF
)
else
    environment_block=$(cat <<EOF
    agent_environment:
      files:
        - src: ${source_yaml}
          dest: ${destination_yaml}
EOF
)
fi

tag_block=$(
    printf '    tags:\n'
    printf '      category: %s\n' "$(yaml_dquote "$category")"
    printf '      kind: %s\n' "$(yaml_dquote "$kind")"
    printf '      target_artifact: %s\n' "$(yaml_dquote "$staged_path")"
    printf '      advisory: "true"\n'
    printf '      prompt_sha256: %s\n' "$(yaml_dquote "$hash")"
    for ((index = 0; index < tag_key_count; index++)); do
        printf '      %s: %s\n' "${tag_keys[$index]}" "$(yaml_dquote "${tag_values[$index]}")"
    done
)

block=$(
    printf '# sha256:%s\n' "$hash"
    printf '  - name: %s\n' "$name"
    if yaml_block_prompt_safe "$prompt_text"; then
        printf '    prompt: |-\n'
        emit_prompt_block "$prompt_text"
    else
        printf '    prompt: %s\n' "$(yaml_dquote "$prompt_text")"
    fi
    printf '%s\n' "$environment_block"
    printf '%s\n' "$tag_block"
    if [[ "$grader_type" == "prompt" ]]; then
        printf '    rubric:\n'
        printf '      - The response satisfies the selected contract.\n'
    fi
    grader_block "$grader_type" "$grader_name" "$artifact_leaf"
)

if [[ -z "$output_path" ]]; then
    printf '%s\n' "$block"
    exit 0
fi

existing_hashes=""
if [[ -f "$output_path" ]]; then
    if ! existing_hashes="$(
        python3 - "$output_path" <<'PY'
import hashlib
import json
import re
import sys
import unicodedata
from pathlib import Path

BLOCK = re.compile(r"^[|>][1-9+-]{0,2}$")
MARKER = re.compile(
    r"(?:#\s*sha256:\s*|prompt_sha256:\s*[\"']?)"
    r"([0-9a-f]{64})(?![0-9a-f])",
    re.IGNORECASE,
)


def scalar(raw):
    value = raw.strip()
    if len(value) >= 2 and value.startswith("'") and value.endswith("'"):
        return value[1:-1].replace("''", "'")
    if len(value) >= 2 and value.startswith('"') and value.endswith('"'):
        try:
            return str(json.loads(value))
        except json.JSONDecodeError:
            return value[1:-1]
    return re.split(r"\s+#", value, maxsplit=1)[0].rstrip()


def block(lines, start, parent):
    result = []
    content_indent = None
    for line in lines[start:]:
        stripped = line.strip()
        indent = len(line) - len(line.lstrip(" "))
        if not stripped:
            result.append("")
            continue
        if indent <= parent:
            break
        if content_indent is None:
            content_indent = indent
        if indent < content_indent:
            break
        result.append(line[content_indent:])
    return "\n".join(result)


def turns(lines, start):
    result = []
    index = start
    while index < len(lines):
        line = lines[index]
        indent = len(line) - len(line.lstrip(" "))
        if line.strip() and indent <= 4:
            break
        match = re.match(r"^ {6}-\s*(.*)$", line)
        if match is None:
            index += 1
            continue
        value = match.group(1).strip()
        if BLOCK.fullmatch(value):
            result.append(block(lines, index + 1, 6))
        elif value and not re.match(r"^(?:role|content|prompt|text):", value):
            result.append(scalar(value))
        else:
            role = "user"
            nested_prompt = None
            nested = index
            while nested < len(lines):
                current = lines[nested]
                current_indent = len(current) - len(current.lstrip(" "))
                if nested > index and current.strip() and current_indent <= 6:
                    break
                field = re.match(r"^\s+(role|content|prompt|text):\s*(.*)$", current)
                if field:
                    key, raw_value = field.groups()
                    if key == "role":
                        role = scalar(raw_value).lower()
                    elif nested_prompt is None:
                        nested_prompt = scalar(raw_value)
                nested += 1
            if role == "user" and nested_prompt is not None:
                result.append(nested_prompt)
        index += 1
    return result


text = Path(sys.argv[1]).read_text(encoding="utf-8")
lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
prompts = []
for index, line in enumerate(lines):
    match = re.match(r"^ {4}(prompt|turns):\s*(.*)$", line)
    if match is None:
        continue
    key, value = match.groups()
    if key == "turns":
        prompts.extend(turns(lines, index + 1))
    elif BLOCK.fullmatch(value.strip()):
        prompts.append(block(lines, index + 1, 4))
    elif value.strip():
        prompts.append(scalar(value))

hashes = {match.group(1).lower() for match in MARKER.finditer(text)}
for prompt in prompts:
    normalized = unicodedata.normalize("NFC", prompt).lower()
    normalized = re.sub(r"\s+", " ", normalized).strip()
    hashes.add(hashlib.sha256(normalized.encode("utf-8")).hexdigest())
for value in sorted(hashes):
    print(value)
PY
    )"; then
        printf 'Unable to inspect existing stimuli for duplicates.\n' >&2
        exit 1
    fi
fi

if [[ -n "$existing_hashes" ]] &&
    grep -Fqx "$hash" <<< "$existing_hashes"; then
    printf "Skipped duplicate stimulus '%s' (sha256=%s) in %s\n" \
        "$name" "$hash" "$output_path"
    exit 0
fi

if [[ -e "$output_path" ]]; then
    printf '\n%s\n' "$block" >> "$output_path"
else
    spec_name="$(eval_name_for "$output_path")"
    cat > "$output_path" <<EOF
name: ${spec_name}
type: capability
defaults:
  executor: copilot-sdk
  runs: 1
  timeout: 90s
stimuli:
${block}
EOF
fi

printf "Appended stimulus '%s' (sha256=%s) to %s\n" "$name" "$hash" "$output_path"
