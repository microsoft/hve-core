#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# component-copy.sh
# Copies selected HVE-Core components, compares desired membership and digests,
# previews upgrades, and updates the schema version 2 tracking manifest
# transactionally.
#
# Usage: component-copy.sh <hve_core_base_path> <target_root> <selection_name> <component...>
# Environment:
#   REPORT_ONLY=true
#   PREVIEW_UPGRADE=true
#   KEEP_EXISTING=true
#   COLLISIONS_FILE=path
#   PRESERVE_MODIFIED=true
#   ACCEPT_MODIFIED_FILE=path  newline-delimited reviewed target-relative paths
#   RETIRE_UNCHANGED=true
#   RETIRE_PATHS_FILE=path
#   QUARANTINE_DIR=path
#
# Retired opt-in entries retain their state delta and append
# OPT_IN=hve-experimentation. SUMMARY_MOVED_TO_OPT_IN is supplemental.

set -euo pipefail
export LC_ALL=C

readonly SCHEMA_VERSION=2
readonly EXCLUDED_SKILL_PATH='(^|/)(tests|\.venv|\.hypothesis|node_modules|__pycache__|\.ruff_cache|\.pytest_cache|\.git)(/|$)|(^|/)\.env(\..+)?$|(^|/)(\.DS_Store|Thumbs\.db)$|\.pyc$'

entries_file=""
rollback_dir=""
rollback_manifest=""
manifest_temp=""
manifest_baseline_sha=""
transaction_active=false
manifest_existed=false
CREATED_RECOVERY_MANIFEST=0
PUBLISHED_TRACKING_MANIFEST=0

declare -a rollback_backup_paths=()
declare -a rollback_backup_files=()
declare -a rollback_created_files=()
declare -a rollback_created_dirs=()
declare -a rollback_migration_sources=()
declare -a rollback_migration_destinations=()
declare -a rollback_quarantine_sources=()
declare -a rollback_quarantine_destinations=()
declare -a sorted_values=()

usage() {
  echo "Usage: $0 <hve_core_base_path> <target_root> <selection_name> <component...>" >&2
  exit 1
}

fail() {
  echo "❌ $1" >&2
  exit 1
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

sort_ordinal() {
  sorted_values=("$@")
  local i j key
  for ((i = 1; i < ${#sorted_values[@]}; i++)); do
    key="${sorted_values[i]}"
    j=$((i - 1))
    while ((j >= 0)) && [[ "${sorted_values[j]}" > "$key" ]]; do
      sorted_values[j + 1]="${sorted_values[j]}"
      j=$((j - 1))
    done
    sorted_values[j + 1]="$key"
  done
}

is_excluded_skill_path() {
  local skill_path="$1"
  local restore_nocasematch=false
  local matched=false

  if ! shopt -q nocasematch; then
    shopt -s nocasematch
    restore_nocasematch=true
  fi
  [[ "$skill_path" =~ $EXCLUDED_SKILL_PATH ]] && matched=true
  [[ "$restore_nocasematch" == "true" ]] && shopt -u nocasematch
  [[ "$matched" == "true" ]]
}

assert_relative_path() {
  local relative="$1" origin="$2" remainder segment
  [[ "$relative" != /* ]] || fail "$origin '$relative' must be relative."
  [[ ! "$relative" =~ ^[A-Za-z]: ]] || fail "$origin '$relative' must be relative."
  [[ "$relative" != *\\* ]] || fail "$origin '$relative' must use forward slashes."
  remainder="$relative"
  while true; do
    segment="${remainder%%/*}"
    [[ -n "$segment" ]] || fail "$origin '$relative' must not contain empty path segments."
    [[ "$segment" != "." && "$segment" != ".." ]] ||
      fail "$origin '$relative' must not contain relative path segments."
    if [[ "$remainder" == */* ]]; then
      remainder="${remainder#*/}"
    else
      break
    fi
  done
}

assert_within_target_root() {
  local base="$1" relative="$2" component="$3"
  local current="$base" segment remainder="$relative"
  assert_relative_path "$relative" "Target path"

  while [[ -n "$remainder" ]]; do
    segment="${remainder%%/*}"
    if [[ "$remainder" == */* ]]; then
      remainder="${remainder#*/}"
    else
      remainder=""
    fi
    [[ -n "$segment" ]] || continue
    current="$current/$segment"
    if [[ -L "$current" ]]; then
      fail "Component '$component' resolves through a link at '$current', which may write outside the target root."
    fi
    [[ -e "$current" || -L "$current" ]] || break
  done

  echo "$base/$relative"
}

assert_source_without_link() {
  local base="$1" relative="$2" component="$3"
  local current="$base" segment remainder="$relative"
  assert_relative_path "$relative" "Source path"

  while [[ -n "$remainder" ]]; do
    segment="${remainder%%/*}"
    if [[ "$remainder" == */* ]]; then
      remainder="${remainder#*/}"
    else
      remainder=""
    fi
    [[ -n "$segment" ]] || continue
    current="$current/$segment"
    if [[ -L "$current" ]]; then
      fail "Component '$component' source resolves through a link at '$current', which may read outside the HVE-Core source."
    fi
    [[ -e "$current" || -L "$current" ]] || break
  done
}

assert_manifest_not_link() {
  local manifest_path="$1"
  if [[ -L "$manifest_path" ]]; then
    fail "Tracking manifest '$manifest_path' is a link, which may redirect writes outside the target root."
  fi
}

assert_absolute_path_without_link() {
  local path="$1" anchor="$2" component="$3"
  local common="$anchor" current remainder segment

  while [[ "$path" != "$common" && "$path" != "$common/"* ]]; do
    [[ "$common" != "/" ]] || break
    common=$(dirname "$common")
  done
  current="$common"
  remainder="${path#"$common"}"
  remainder="${remainder#/}"
  while [[ -n "$remainder" ]]; do
    segment="${remainder%%/*}"
    if [[ "$remainder" == */* ]]; then
      remainder="${remainder#*/}"
    else
      remainder=""
    fi
    [[ -n "$segment" ]] || continue
    if [[ "$current" == "/" ]]; then
      current="/$segment"
    else
      current="$current/$segment"
    fi
    if [[ -L "$current" ]]; then
      fail "Component '$component' resolves through a link at '$current', which may write outside the approved root."
    fi
    [[ -e "$current" || -L "$current" ]] || break
  done
}

is_quarantine_inside_github() {
  local path="$1" target_base="$2"
  if [[ "$path" == "$target_base/.github" || "$path" == "$target_base/.github/"* ]]; then
    return 0
  fi
  if [[ "$path" == "$target_base" || "$path" == "$target_base/"* ]]; then
    return 1
  fi
  [[ "/${path#/}/" == */.github/* ]]
}

resolve_quarantine_root() {
  local requested="$1" target_base="$2" timestamp_name="$3"
  quarantine_root=""
  if [[ -z "$requested" ]]; then
    quarantine_root=$(assert_within_target_root "$target_base" ".hve-quarantine/$timestamp_name" "quarantine")
  elif [[ "$requested" == /* ]]; then
    case "$requested" in
      "/"|*//*|*/.|*/..|*/./*|*/../*|*/) fail "Quarantine path '$requested' is not a clean absolute path." ;;
    esac
    quarantine_root="$requested"
    assert_absolute_path_without_link "$quarantine_root" "$target_base" "quarantine"
  else
    assert_relative_path "$requested" "Quarantine path"
    quarantine_root=$(assert_within_target_root "$target_base" "$requested" "quarantine")
  fi
  if is_quarantine_inside_github "$quarantine_root" "$target_base"; then
    fail "Quarantine path '$quarantine_root' must not be inside .github."
  fi
  [[ "$quarantine_root" != "/" ]] || fail "Quarantine path '$quarantine_root' must not be a filesystem root."
  if [[ -e "$quarantine_root" && ! -d "$quarantine_root" ]]; then
    fail "Quarantine path '$quarantine_root' is not a directory."
  fi
}

prune_github_parents() {
  local relative="$1" target_base="$2" kind parent stop
  [[ "$relative" == .github/* ]] || return 0
  remainder="${relative#.github/}"
  kind="${remainder%%/*}"
  [[ "$kind" != "$remainder" ]] || return 0
  stop="$target_base/.github/$kind"
  parent=$(dirname "$target_base/$relative")
  while [[ "$parent" != "$stop" && "$parent" == "$stop/"* ]]; do
    if [[ -n "$(find "$parent" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
      break
    fi
    rmdir "$parent"
    parent=$(dirname "$parent")
  done
}

field_descriptor() {
  case "$1" in
    agents) echo "agent|.github/agents|.md|.agent.md" ;;
    commands) echo "prompt|.github/prompts|.md|.prompt.md" ;;
    rules) echo "instruction|.github/instructions|.instructions.md|.instructions.md" ;;
    skills) echo "skill|.github/skills||" ;;
    *) echo "" ;;
  esac
}

to_package_component_path() {
  local field="$1" manifest_path="$2"
  [[ "$manifest_path" == plugins/* ]] || {
    fail "Plugin manifest path '$manifest_path' must start with 'plugins/<plugin>/'."
  }
  case "/$manifest_path/" in
    *\\*|*//*|*/./*|*/../*) fail "Unsafe plugin manifest path '$manifest_path'." ;;
  esac
  [[ "$manifest_path" =~ [[:cntrl:]] ]] && fail "Unsafe plugin manifest path '$manifest_path'."

  local target_path="$manifest_path" root source_suffix package_suffix relative
  if [[ "$manifest_path" =~ ^plugins/[a-z0-9][a-z0-9-]*/(.+)$ ]]; then
    target_path=".github/${BASH_REMATCH[1]}"
  fi
  IFS='|' read -r _ root package_suffix source_suffix <<<"$(field_descriptor "$field")"
  [[ "$target_path" == "$root/"?* && "$target_path" == *"$source_suffix" ]] ||
    fail "Invalid source path '$manifest_path' for plugin manifest field '$field'."
  relative="${target_path#"$root"/}"
  printf '%s\n' "$field/${relative%"$source_suffix"}$package_suffix"
}

to_opt_in_component_path() {
  local field="$1" manifest_path="$2"
  if [[ "$manifest_path" == plugins/* ]]; then
    to_package_component_path "$field" "$manifest_path"
    return
  fi
  assert_relative_path "$manifest_path" "Opt-in manifest path"
  [[ "$manifest_path" != *[[:cntrl:]]* && "$manifest_path" == "$field/"* ]] ||
    fail "Unsafe opt-in manifest path '$manifest_path'."
  printf '%s\n' "${manifest_path%/}"
}

flat_component_path() {
  local component="$1"
  local field="${component%%/*}"
  [[ "$component" == */* && -n "$(field_descriptor "$field")" ]] || {
    printf '\n'
    return 0
  }
  printf '%s/%s\n' "$field" "${component##*/}"
}

component_target_path() {
  local component="$1"
  local field="${component%%/*}"
  local descriptor root package_suffix source_suffix relative
  descriptor=$(field_descriptor "$field")
  [[ -n "$descriptor" ]] || {
    printf '\n'
    return 0
  }
  IFS='|' read -r _ root package_suffix source_suffix <<<"$descriptor"
  relative="${component#"$field"/}"
  if [[ -n "$package_suffix" ]]; then
    [[ "$relative" == *"$package_suffix" ]] || {
      printf '\n'
      return 0
    }
    relative="${relative%"$package_suffix"}$source_suffix"
  fi
  printf '%s/%s\n' "$root" "$relative"
}

migrated_tracking_path() {
  local tracked="$1" legacy_component="$2" canonical_component="$3"
  local field="${legacy_component%%/*}" kind root package_suffix source_suffix
  local descriptor legacy_root canonical_root within_skill
  descriptor=$(field_descriptor "$field")
  [[ -n "$descriptor" ]] || {
    printf '\n'
    return 0
  }
  IFS='|' read -r kind root package_suffix source_suffix <<<"$descriptor"
  if [[ "$kind" != "skill" ]]; then
    component_target_path "$canonical_component"
    return 0
  fi
  legacy_root="$root/${legacy_component#"$field"/}"
  [[ "$tracked" == "$legacy_root/"* ]] || {
    printf '\n'
    return 0
  }
  within_skill="${tracked#"$legacy_root"/}"
  canonical_root=$(component_target_path "$canonical_component")
  [[ -n "$canonical_root" ]] || return 0
  printf '%s/%s\n' "$canonical_root" "$within_skill"
}

normalize_component_path() {
  local candidate="$1"
  candidate="${candidate#"${candidate%%[![:space:]]*}"}"
  candidate="${candidate%"${candidate##*[![:space:]]}"}"

  [[ -n "$candidate" ]] || fail "Component path must be a non-empty string."
  [[ "$candidate" =~ [[:cntrl:]] ]] && fail "Component path '$candidate' must not contain control characters."
  [[ "$candidate" == *\\* ]] && fail "Component path '$candidate' must use forward slashes."
  [[ "$candidate" == /* ]] && fail "Component path '$candidate' must be relative to the package root."
  [[ "$candidate" =~ ^[A-Za-z]: ]] && fail "Component path '$candidate' must be relative to the package root."
  while [[ "$candidate" == */ ]]; do candidate="${candidate%/}"; done
  assert_relative_path "$candidate" "Component path"
  echo "$candidate"
}

rollback_transaction() {
  local i source destination parent
  set +e
  if [[ "$CREATED_RECOVERY_MANIFEST" -eq 1 &&
    -n "${quarantine_manifest_path:-}" &&
    -f "$quarantine_manifest_path" &&
    ! -L "$quarantine_manifest_path" ]]; then
    rm -f "$quarantine_manifest_path"
  fi
  for ((i = ${#rollback_quarantine_sources[@]} - 1; i >= 0; i--)); do
    source="${rollback_quarantine_sources[i]}"
    destination="${rollback_quarantine_destinations[i]}"
    if [[ -f "$destination" && ! -L "$destination" && ! -e "$source" ]]; then
      parent=$(dirname "$source")
      mkdir -p "$parent"
      mv "$destination" "$source"
    fi
  done
  for ((i = ${#rollback_created_files[@]} - 1; i >= 0; i--)); do
    source="${rollback_created_files[i]}"
    if [[ -f "$source" && ! -L "$source" ]]; then
      rm -f "$source"
    fi
  done
  for ((i = 0; i < ${#rollback_backup_paths[@]}; i++)); do
    source="${rollback_backup_paths[i]}"
    destination="${rollback_backup_files[i]}"
    if [[ -f "$destination" && ! -L "$destination" && ! -L "$source" ]]; then
      mkdir -p "$(dirname "$source")"
      cp -p "$destination" "$source"
    fi
  done
  for ((i = ${#rollback_migration_sources[@]} - 1; i >= 0; i--)); do
    source="${rollback_migration_sources[i]}"
    destination="${rollback_migration_destinations[i]}"
    if [[ -f "$destination" && ! -L "$destination" && ! -e "$source" ]]; then
      parent=$(dirname "$source")
      mkdir -p "$parent"
      mv "$destination" "$source"
    fi
  done
  if [[ "$PUBLISHED_TRACKING_MANIFEST" -eq 1 ]]; then
    if [[ -n "$rollback_manifest" && -f "$rollback_manifest" ]]; then
      rm -f "$manifest_path"
      cp -p "$rollback_manifest" "$manifest_path"
    elif [[ "$manifest_existed" == "false" &&
      -f "$manifest_path" &&
      ! -L "$manifest_path" ]]; then
      rm -f "$manifest_path"
    fi
  fi
  sort_ordinal "${rollback_created_dirs[@]}"
  for ((i = ${#sorted_values[@]} - 1; i >= 0; i--)); do
    rmdir "${sorted_values[i]}" 2>/dev/null || true
  done
  set -e
}

cleanup() {
  [[ -z "$manifest_temp" ]] || rm -f "$manifest_temp"
  [[ -z "$entries_file" ]] || rm -f "$entries_file"
  [[ -z "$rollback_dir" ]] || rm -rf "$rollback_dir"
  return 0
}

on_exit() {
  local status=$?
  trap - EXIT
  if [[ "$status" -ne 0 && "$transaction_active" == "true" ]]; then
    rollback_transaction
  fi
  cleanup
  exit "$status"
}
trap on_exit EXIT

main() {
  [[ $# -ge 4 ]] || usage
  command -v jq >/dev/null 2>&1 || fail "jq is required by the Bash installer scripts. Install jq or use the PowerShell scripts."

  local hve_core_base_path="$1"
  local target_root_arg="$2"
  local selection_name="$3"
  shift 3

  [[ -d "$hve_core_base_path" ]] || fail "HVE-Core base path not found: $hve_core_base_path"
  [[ -d "$target_root_arg" ]] || fail "Target root not found: $target_root_arg"
  [[ -n "$selection_name" ]] || fail "Selection name must be a non-empty string."

  local source_root target_base
  source_root=$(cd "$hve_core_base_path" && pwd)
  target_base=$(cd "$target_root_arg" && pwd)
  manifest_path="$target_base/.hve-tracking.json"
  assert_manifest_not_link "$manifest_path"
  [[ ! -e "$manifest_path" || -f "$manifest_path" ]] ||
    fail "Tracking manifest '$manifest_path' must be a regular file."

  local plugin_manifest_path="$source_root/plugin.json"
  [[ -f "$plugin_manifest_path" ]] || fail "Plugin manifest not found: $plugin_manifest_path"
  assert_source_without_link "$source_root" "plugin.json" "plugin manifest"

  local -A sources=()
  local declarations field source_rel component_path
  declarations=$(jq -r '
    ["agents", "commands", "rules", "skills"][] as $field | (.[$field] // [])[]
    | select(. != null and . != "")
    | if type != "string" or test("\\p{C}") then error("Unsafe plugin manifest path.")
      else "\($field)\t\(.)" end' "$plugin_manifest_path")
  while IFS=$'\t' read -r field source_rel; do
    [[ -n "$field" ]] || continue
    component_path=$(to_package_component_path "$field" "$source_rel")
    if [[ -n "${sources[$component_path]+x}" && "${sources[$component_path]}" != "$source_rel" ]]; then
      fail "Component '$component_path' has multiple source paths in the plugin manifest."
    fi
    sources["$component_path"]="$source_rel"
  done <<<"$declarations"
  [[ ${#sources[@]} -gt 0 ]] || fail "Plugin manifest '$plugin_manifest_path' declares no installable components."

  local opt_in_manifest_rel="plugins/experimentation/plugin.json"
  local opt_in_manifest="$source_root/$opt_in_manifest_rel"
  local -A opt_in_components=()
  if [[ -e "$opt_in_manifest" || -L "$opt_in_manifest" ]]; then
    assert_source_without_link "$source_root" "$opt_in_manifest_rel" "opt-in manifest"
    [[ -f "$opt_in_manifest" ]] || fail "Opt-in manifest '$opt_in_manifest' must be a regular file."
    declarations=$(jq -r '
      ["agents", "commands", "rules", "skills"][] as $field | (.[$field] // [])[]
      | select(. != null and . != "")
      | if type != "string" or test("\\p{C}") then error("Unsafe opt-in manifest path.")
        else "\($field)\t\(.)" end' "$opt_in_manifest")
    while IFS=$'\t' read -r field source_rel; do
      [[ -n "$field" ]] || continue
      component_path=$(to_opt_in_component_path "$field" "$source_rel")
      opt_in_components["$component_path"]=1
    done <<<"$declarations"
  fi

  local package_json="$source_root/package.json"
  [[ -f "$package_json" ]] || fail "Source package file not found: $package_json"
  assert_source_without_link "$source_root" "package.json" "source version"
  local version
  version=$(jq -r '.version' "$package_json")

  local -A raw_existing_entry=()
  local -A raw_existing_component=()
  local -A raw_existing_status=()
  local -A raw_existing_sha=()
  local existing_path existing_json existing_schema entry_status
  local -a raw_existing_paths=()
  manifest_existed=false
  if [[ -f "$manifest_path" ]]; then
    manifest_existed=true
    manifest_baseline_sha=$(sha256_of "$manifest_path")
    existing_schema=$(jq -r '.schemaVersion // "missing"' "$manifest_path")
    if [[ "$existing_schema" != "$SCHEMA_VERSION" ]]; then
      fail "Unsupported .hve-tracking.json schemaVersion '$existing_schema' (expected $SCHEMA_VERSION). Delete .hve-tracking.json and re-run the installer for a clean reinstall."
    fi
    while IFS= read -r -d '' existing_path; do
      existing_json=$(jq -c --arg path "$existing_path" '.files[$path]' "$manifest_path")
      entry_status=$(jq -r '.status // ""' <<<"$existing_json")
      [[ "$entry_status" == "managed" || "$entry_status" == "ejected" ]] ||
        fail "Tracking manifest entry '$existing_path' has unsupported status '$entry_status'."
      assert_relative_path "$existing_path" "Tracked path"
      assert_within_target_root "$target_base" "$existing_path" "$(jq -r '.component' <<<"$existing_json")" >/dev/null
      raw_existing_entry["$existing_path"]="$existing_json"
      raw_existing_component["$existing_path"]=$(jq -r '.component' <<<"$existing_json")
      raw_existing_status["$existing_path"]="$entry_status"
      raw_existing_sha["$existing_path"]=$(jq -r '.sha256' <<<"$existing_json")
      raw_existing_paths+=("$existing_path")
    done < <(jq -j '.files // {} | keys[] | . , "\u0000"' "$manifest_path")
    sort_ordinal "${raw_existing_paths[@]}"
    raw_existing_paths=("${sorted_values[@]}")
  fi

  local retire_paths_file="${RETIRE_PATHS_FILE:-}"
  local retire_unchanged="${RETIRE_UNCHANGED:-false}"
  if [[ -n "$retire_paths_file" && "$retire_unchanged" != "true" ]]; then
    fail "RETIRE_PATHS_FILE requires RETIRE_UNCHANGED=true. No cleanup was performed."
  fi

  local git_work_tree=false
  if command -v git >/dev/null 2>&1 &&
    [[ "$(git -C "$source_root" rev-parse --is-inside-work-tree 2>/dev/null || true)" == "true" ]]; then
    git_work_tree=true
  fi

  local -a plan_components=()
  local -a desired_paths=()
  local -A plan_kinds=()
  local -A plan_maturities=()
  local -A plan_targets=()
  local -A desired_component=()
  local -A desired_kind=()
  local -A desired_maturity=()
  local -A desired_source=()
  local -A desired_source_relative=()
  local -A desired_sha=()
  local -A seen_components=()
  local -A seen_targets=()
  local raw candidate descriptor kind root package_suffix source_suffix relative target_rel file target_file
  for raw in "$@"; do
    candidate=$(normalize_component_path "$raw")
    field="${candidate%%/*}"
    descriptor=$(field_descriptor "$field")
    [[ -n "$descriptor" ]] || fail "Component path '$candidate' must start with one of: agents, commands, rules, skills."
    [[ -n "${sources[$candidate]+x}" ]] || fail "Component '$candidate' is not declared in the plugin manifest."
    [[ -z "${seen_components[$candidate]+x}" ]] || continue
    seen_components["$candidate"]=1

    IFS='|' read -r kind root package_suffix source_suffix <<<"$descriptor"
    relative="${candidate#"$field"/}"
    if [[ -n "$package_suffix" ]]; then
      [[ "$relative" == *"$package_suffix" ]] || fail "Component path '$candidate' must end with '$package_suffix'."
      relative="${relative%"$package_suffix"}$source_suffix"
    fi
    target_rel="$root/$relative"
    source_rel="${sources[$candidate]}"
    assert_source_without_link "$source_root" "$source_rel" "$candidate"
    [[ -z "${seen_targets[$target_rel]+x}" ]] || fail "Component '$candidate' resolves to duplicate target '$target_rel'."
    seen_targets["$target_rel"]=1
    assert_within_target_root "$target_base" "$target_rel" "$candidate" >/dev/null

    local -a component_files=()
    if [[ "$kind" == "skill" ]]; then
      [[ -d "$source_root/$source_rel" ]] || fail "Skill component '$candidate' has no source directory at '$source_rel'."
      local -A tracked_sources=()
      if [[ "$git_work_tree" == "true" ]]; then
        while IFS= read -r -d '' file; do
          tracked_sources["$file"]=1
        done < <(git -C "$source_root" ls-files -z -- "$source_rel")
      fi
      while IFS= read -r -d '' file; do
        if [[ "$git_work_tree" == "true" && -z "${tracked_sources[$file]+x}" ]]; then
          continue
        fi
        target_file="$target_rel${file#"$source_rel"}"
        if is_excluded_skill_path "$target_file"; then
          continue
        fi
        assert_source_without_link "$source_root" "$file" "$candidate"
        assert_within_target_root "$target_base" "$target_file" "$candidate" >/dev/null
        [[ -z "${desired_component[$target_file]+x}" ]] ||
          fail "Multiple selected components resolve to target '$target_file'."
        component_files+=("$target_file")
        desired_paths+=("$target_file")
        desired_component["$target_file"]="$candidate"
        desired_kind["$target_file"]="$kind"
        desired_maturity["$target_file"]="stable"
        desired_source["$target_file"]="$source_root/$file"
        desired_source_relative["$target_file"]="$file"
        desired_sha["$target_file"]=$(sha256_of "$source_root/$file")
      done < <(cd "$source_root" && find "$source_rel" -type f -print0)
      [[ ${#component_files[@]} -gt 0 ]] || fail "Skill component '$candidate' has no files at '$source_rel'."
    else
      [[ -f "$source_root/$source_rel" ]] || fail "Component '$candidate' has no source file at '$source_rel'."
      if [[ "$git_work_tree" == "true" ]] &&
        ! git -C "$source_root" ls-files --error-unmatch -- "$source_rel" >/dev/null 2>&1; then
        fail "Component '$candidate' has no tracked source file at '$source_rel'."
      fi
      assert_within_target_root "$target_base" "$target_rel" "$candidate" >/dev/null
      component_files+=("$target_rel")
      desired_paths+=("$target_rel")
      desired_component["$target_rel"]="$candidate"
      desired_kind["$target_rel"]="$kind"
      desired_maturity["$target_rel"]="stable"
      desired_source["$target_rel"]="$source_root/$source_rel"
      desired_source_relative["$target_rel"]="$source_rel"
      desired_sha["$target_rel"]=$(sha256_of "$source_root/$source_rel")
    fi

    sort_ordinal "${component_files[@]}"
    component_files=("${sorted_values[@]}")
    plan_components+=("$candidate")
    plan_kinds["$candidate"]="$kind"
    plan_maturities["$candidate"]="stable"
    plan_targets["$candidate"]="$target_rel"
  done

  sort_ordinal "${plan_components[@]}"
  plan_components=("${sorted_values[@]}")
  sort_ordinal "${desired_paths[@]}"
  desired_paths=("${sorted_values[@]}")

  local -A desired_path_set=()
  for existing_path in "${desired_paths[@]}"; do
    desired_path_set["$existing_path"]=1
  done

  local -A kept_components=()
  if [[ "${KEEP_EXISTING:-false}" == "true" && -n "${COLLISIONS_FILE:-}" &&
    -f "${COLLISIONS_FILE}" ]]; then
    local kept canonical_kept
    while IFS= read -r kept || [[ -n "$kept" ]]; do
      kept="${kept#"${kept%%[![:space:]]*}"}"
      kept="${kept%"${kept##*[![:space:]]}"}"
      [[ -n "$kept" ]] || continue
      canonical_kept=$(flat_component_path "$kept")
      if [[ -n "$canonical_kept" ]]; then
        kept_components["$canonical_kept"]=1
      else
        kept_components["$kept"]=1
      fi
    done <"${COLLISIONS_FILE}"
  fi

  local -A existing_entry=()
  local -A existing_component=()
  local -A existing_status=()
  local -A existing_sha=()
  local -A desired_existing_path=()
  local -A migration_original=()
  local -A migration_sha=()
  local -A migrated_path_set=()
  local -A blocked_migration_paths=()
  local -A blocked_migration_collision_paths=()
  local -a existing_paths=()
  local legacy_path legacy_component canonical_component canonical_path
  local legacy_full canonical_full can_migrate legacy_safe legacy_exists
  local canonical_exists managed_eligible destination_available source_available
  for legacy_path in "${raw_existing_paths[@]}"; do
    existing_json="${raw_existing_entry[$legacy_path]}"
    entry_status="${raw_existing_status[$legacy_path]}"
    legacy_component="${raw_existing_component[$legacy_path]}"
    canonical_component=$(flat_component_path "$legacy_component")
    canonical_path=""
    if [[ -n "$canonical_component" && -n "${sources[$canonical_component]+x}" ]]; then
      canonical_path=$(migrated_tracking_path \
        "$legacy_path" "$legacy_component" "$canonical_component")
    fi

    if [[ (-n "${sources[$legacy_component]+x}" || "$canonical_path" == "$legacy_path") &&
      -n "${desired_path_set[$legacy_path]+x}" ]]; then
      existing_entry["$legacy_path"]="$existing_json"
      existing_component["$legacy_path"]="$legacy_component"
      existing_status["$legacy_path"]="$entry_status"
      existing_sha["$legacy_path"]="${raw_existing_sha[$legacy_path]}"
      existing_paths+=("$legacy_path")
      if [[ -z "${desired_existing_path[$legacy_path]+x}" ]]; then
        desired_existing_path["$legacy_path"]="$legacy_path"
      fi
      continue
    fi

    if [[ -z "$canonical_path" || -z "${desired_path_set[$canonical_path]+x}" ]]; then
      existing_entry["$legacy_path"]="$existing_json"
      existing_component["$legacy_path"]="$legacy_component"
      existing_status["$legacy_path"]="$entry_status"
      existing_sha["$legacy_path"]="${raw_existing_sha[$legacy_path]}"
      existing_paths+=("$legacy_path")
      continue
    fi

    legacy_full="$target_base/$legacy_path"
    canonical_full="$target_base/$canonical_path"
    legacy_safe=false
    legacy_exists=false
    canonical_exists=false
    if [[ -e "$legacy_full" || -L "$legacy_full" ]]; then
      legacy_exists=true
      if [[ -f "$legacy_full" && ! -L "$legacy_full" ]]; then
        legacy_safe=true
      fi
    fi
    if [[ -e "$canonical_full" || -L "$canonical_full" ]]; then
      canonical_exists=true
    fi
    managed_eligible=false
    if [[ "$entry_status" == "managed" &&
      (-z "$canonical_component" || -z "${kept_components[$canonical_component]+x}") ]]; then
      managed_eligible=true
    fi
    destination_available=false
    if [[ -z "${raw_existing_entry[$canonical_path]+x}" &&
      -z "${existing_entry[$canonical_path]+x}" &&
      "$canonical_exists" == "false" ]]; then
      destination_available=true
    fi
    source_available=false
    if [[ "$legacy_exists" == "false" || "$legacy_safe" == "true" ]]; then
      source_available=true
    fi
    can_migrate=false
    if [[ "$managed_eligible" == "true" &&
      "$destination_available" == "true" &&
      "$source_available" == "true" &&
      -z "${desired_existing_path[$canonical_path]+x}" ]]; then
      can_migrate=true
    fi

    if [[ "$can_migrate" == "true" ]]; then
      existing_json=$(jq -c --arg component "$canonical_component" \
        '.component = $component' <<<"$existing_json")
      existing_entry["$canonical_path"]="$existing_json"
      existing_component["$canonical_path"]="$canonical_component"
      existing_status["$canonical_path"]="$entry_status"
      existing_sha["$canonical_path"]="${raw_existing_sha[$legacy_path]}"
      existing_paths+=("$canonical_path")
      desired_existing_path["$canonical_path"]="$canonical_path"
      migrated_path_set["$canonical_path"]=1
      if [[ "$legacy_safe" == "true" ]]; then
        migration_original["$canonical_path"]="$legacy_path"
        migration_sha["$canonical_path"]=$(sha256_of "$legacy_full")
      fi
      continue
    fi

    existing_entry["$legacy_path"]="$existing_json"
    existing_component["$legacy_path"]="$legacy_component"
    existing_status["$legacy_path"]="$entry_status"
    existing_sha["$legacy_path"]="${raw_existing_sha[$legacy_path]}"
    existing_paths+=("$legacy_path")
    if [[ -z "${desired_existing_path[$canonical_path]+x}" ]]; then
      desired_existing_path["$canonical_path"]="$legacy_path"
      if [[ "$managed_eligible" == "true" ]]; then
        blocked_migration_paths["$canonical_path"]=1
        if [[ "$canonical_exists" == "true" &&
          -z "${raw_existing_entry[$canonical_path]+x}" ]]; then
          blocked_migration_collision_paths["$canonical_path"]=1
        fi
      fi
    fi
  done
  if (( ${#existing_paths[@]} > 0 )); then
    sort_ordinal "${existing_paths[@]}"
    existing_paths=("${sorted_values[@]}")
  fi

  local -A desired_existing_path_set=()
  local -A mapped_active_paths=()
  for existing_path in "${!desired_existing_path[@]}"; do
    local mapped_path="${desired_existing_path[$existing_path]}"
    desired_existing_path_set["$mapped_path"]=1
    if [[ "$mapped_path" != "$existing_path" ]]; then
      mapped_active_paths["$mapped_path"]=1
    fi
  done

  local -A delta_type=()
  local -A delta_component=()
  local -A delta_scope=()
  local -A delta_opt_in=()
  local -a delta_paths=()
  local target_path current_hash legacy_flat_component tracked_path
  for existing_path in "${desired_paths[@]}"; do
    if [[ -n "${blocked_migration_collision_paths[$existing_path]+x}" ]]; then
      delta_paths+=("$existing_path")
      delta_type["$existing_path"]="unowned_collision"
      delta_component["$existing_path"]="${desired_component[$existing_path]}"
      continue
    fi
    tracked_path="${desired_existing_path[$existing_path]:-$existing_path}"
    if [[ -n "${migration_original[$existing_path]+x}" ]]; then
      target_path="$target_base/${migration_original[$existing_path]}"
    else
      target_path="$target_base/$tracked_path"
    fi
    delta_paths+=("$tracked_path")
    delta_component["$tracked_path"]="${desired_component[$existing_path]}"
    if [[ -z "${existing_entry[$tracked_path]+x}" ]]; then
      if [[ -e "$target_path" || -L "$target_path" ]]; then
        delta_type["$tracked_path"]="unowned_collision"
      else
        delta_type["$tracked_path"]="addition"
      fi
      continue
    fi
    delta_component["$tracked_path"]="${existing_component[$tracked_path]}"
    if [[ "${existing_status[$tracked_path]}" == "ejected" ]]; then
      delta_type["$tracked_path"]="ejected"
      delta_scope["$tracked_path"]="desired"
    elif [[ ! -f "$target_path" ]]; then
      delta_type["$tracked_path"]="missing"
      delta_scope["$tracked_path"]="desired"
    else
      current_hash=$(sha256_of "$target_path")
      if [[ "$current_hash" != "${existing_sha[$tracked_path]}" ]]; then
        delta_type["$tracked_path"]="user_modified"
        delta_scope["$tracked_path"]="desired"
      elif [[ "$current_hash" != "${desired_sha[$existing_path]}" ]]; then
        delta_type["$tracked_path"]="replacement"
      else
        delta_type["$tracked_path"]="unchanged"
      fi
    fi
  done

  for existing_path in "${existing_paths[@]}"; do
    [[ -z "${desired_existing_path_set[$existing_path]+x}" ]] || continue
    target_path="$target_base/$existing_path"
    delta_paths+=("$existing_path")
    delta_component["$existing_path"]="${existing_component[$existing_path]}"
    legacy_flat_component=$(flat_component_path "${existing_component[$existing_path]}")
    if [[ -z "${sources[${existing_component[$existing_path]}]+x}" &&
      (-n "${opt_in_components[${existing_component[$existing_path]}]+x}" ||
        (-n "$legacy_flat_component" &&
          -n "${opt_in_components[$legacy_flat_component]+x}")) ]]; then
      delta_opt_in["$existing_path"]=1
    fi
    if [[ "${existing_status[$existing_path]}" == "ejected" ]]; then
      delta_type["$existing_path"]="ejected"
      delta_scope["$existing_path"]="retired"
    elif [[ ! -f "$target_path" ]]; then
      delta_type["$existing_path"]="missing"
      delta_scope["$existing_path"]="retired"
    elif [[ "$(sha256_of "$target_path")" != "${existing_sha[$existing_path]}" ]]; then
      delta_type["$existing_path"]="user_modified"
      delta_scope["$existing_path"]="retired"
    else
      delta_type["$existing_path"]="retired_unchanged"
    fi
  done
  sort_ordinal "${delta_paths[@]}"
  delta_paths=("${sorted_values[@]}")

  local -A accepted_modified=()
  local accept_modified_file="${ACCEPT_MODIFIED_FILE:-}"
  if [[ -n "$accept_modified_file" ]]; then
    [[ -f "$accept_modified_file" ]] ||
      fail "Accepted modified path list not found: $accept_modified_file"
    local accepted
    while IFS= read -r accepted || [[ -n "$accepted" ]]; do
      [[ -n "$accepted" ]] || continue
      [[ "$accepted" != *[[:cntrl:]]* ]] ||
        fail "ACCEPT_MODIFIED_FILE entries must be clean target-relative paths."
      assert_relative_path "$accepted" "ACCEPT_MODIFIED_FILE"
      [[ -n "${desired_path_set[$accepted]+x}" &&
        ( -n "${desired_existing_path[$accepted]+x}" ||
          -z "${desired_existing_path[$accepted]+x}" &&
            "${delta_type[$accepted]:-}" == "unowned_collision" ) ]] ||
        fail "Accept-modified path '$accepted' is not a tracked desired file or an unowned collision."
      accepted_modified["$accepted"]=1
    done <"$accept_modified_file"
  fi

  if [[ "${PREVIEW_UPGRADE:-false}" == "true" ]]; then
    if [[ -n "$retire_paths_file" ]]; then
      local -a preview_retire_paths=()
      local -A preview_retire_seen=()
      [[ -f "$retire_paths_file" ]] || fail "Retirement path list not found: $retire_paths_file"
      while IFS= read -r existing_path || [[ -n "$existing_path" ]]; do
        [[ -n "$existing_path" ]] && preview_retire_paths+=("$existing_path")
      done <"$retire_paths_file"
      if [[ ${#preview_retire_paths[@]} -gt 0 ]]; then
        local preview_quarantine_timestamp_name preview_quarantine_root preview_retire_path preview_destination
        preview_quarantine_timestamp_name=$(date -u +"%Y%m%dT%H%M%SZ")
        resolve_quarantine_root "${QUARANTINE_DIR:-}" "$target_base" "$preview_quarantine_timestamp_name"
        preview_quarantine_root="$quarantine_root"
        local preview_quarantine_manifest="$preview_quarantine_root/quarantine-manifest.json"
        assert_absolute_path_without_link "$preview_quarantine_manifest" "$target_base" "quarantine manifest"
        [[ ! -e "$preview_quarantine_manifest" && ! -L "$preview_quarantine_manifest" ]] ||
          fail "Quarantine manifest '$preview_quarantine_manifest' already exists."
        sort_ordinal "${preview_retire_paths[@]}"
        preview_retire_paths=("${sorted_values[@]}")
        for preview_retire_path in "${preview_retire_paths[@]}"; do
          [[ "$preview_retire_path" != *[[:cntrl:]]* ]] ||
            fail "Retirement paths must be clean target-relative paths."
          assert_relative_path "$preview_retire_path" "RetirePath"
          [[ -z "${preview_retire_seen[$preview_retire_path]+x}" ]] || continue
          preview_retire_seen["$preview_retire_path"]=1
          assert_within_target_root "$target_base" "$preview_retire_path" "retirement" >/dev/null
          [[ -n "${existing_entry[$preview_retire_path]+x}" ]] ||
            fail "RetirePath '$preview_retire_path' is not tracked."
          [[ -z "${desired_path_set[$preview_retire_path]+x}" ]] ||
            fail "RetirePath '$preview_retire_path' is still desired."
          [[ -z "${mapped_active_paths[$preview_retire_path]+x}" ]] ||
            fail "RetirePath '$preview_retire_path' is still active as a mapped component path."
          [[ "${existing_status[$preview_retire_path]}" == "managed" ]] ||
            fail "RetirePath '$preview_retire_path' is not managed and cannot be quarantined."
          target_path="$target_base/$preview_retire_path"
          [[ -f "$target_path" && ! -L "$target_path" ]] ||
            fail "RetirePath '$preview_retire_path' is not an existing regular file."
          [[ "$(sha256_of "$target_path")" == "${existing_sha[$preview_retire_path]}" ]] ||
            fail "RetirePath '$preview_retire_path' was modified after installation and cannot be quarantined."
          preview_destination="$preview_quarantine_root/$preview_retire_path"
          assert_absolute_path_without_link "$preview_destination" "$target_base" "quarantine destination"
          [[ ! -e "$preview_destination" && ! -L "$preview_destination" ]] ||
            fail "Quarantine destination '$preview_destination' already exists."
        done
      fi
    fi
    local additions=0 replacements=0 unchanged=0 retired_unchanged=0 user_modified=0 ejected=0 missing=0 unowned_collisions=0 moved=0
    local line installed_version version_changed upgrade_changes
    for existing_path in "${delta_paths[@]}"; do
      line="DELTA=${delta_type[$existing_path]}|PATH=$existing_path|COMPONENT=${delta_component[$existing_path]}"
      if [[ -n "${delta_scope[$existing_path]+x}" ]]; then
        line+="|SCOPE=${delta_scope[$existing_path]}"
      fi
      if [[ -n "${delta_opt_in[$existing_path]+x}" ]]; then
        line+="|OPT_IN=hve-experimentation"
        moved=$((moved + 1))
      fi
      echo "$line"
      case "${delta_type[$existing_path]}" in
        addition) additions=$((additions + 1)) ;;
        replacement) replacements=$((replacements + 1)) ;;
        unchanged) unchanged=$((unchanged + 1)) ;;
        retired_unchanged) retired_unchanged=$((retired_unchanged + 1)) ;;
        user_modified) user_modified=$((user_modified + 1)) ;;
        ejected) ejected=$((ejected + 1)) ;;
        missing) missing=$((missing + 1)) ;;
        unowned_collision) unowned_collisions=$((unowned_collisions + 1)) ;;
      esac
    done
    local -a preview_migration_paths=()
    sort_ordinal "${!migration_original[@]}"
    preview_migration_paths=("${sorted_values[@]}")
    for existing_path in "${preview_migration_paths[@]}"; do
      echo "DELTA=layout_migration|FROM=${migration_original[$existing_path]}|PATH=$existing_path|COMPONENT=${desired_component[$existing_path]}"
    done
    local layout_migrations=${#preview_migration_paths[@]}
    installed_version="none"
    if [[ "$manifest_existed" == "true" ]]; then
      installed_version=$(jq -r '.version' "$manifest_path")
    fi
    version_changed=false
    [[ "$version" != "$installed_version" ]] && version_changed=true
    upgrade_changes=false
    if ((additions + replacements + retired_unchanged + user_modified + missing + unowned_collisions + moved + layout_migrations > 0)); then
      upgrade_changes=true
    fi
    echo "INSTALLED_VERSION=$installed_version"
    echo "SOURCE_VERSION=$version"
    echo "VERSION_CHANGED=$version_changed"
    echo "UPGRADE_HAS_CHANGES=$upgrade_changes"
    echo "SUMMARY_ADDITIONS=$additions"
    echo "SUMMARY_REPLACEMENTS=$replacements"
    echo "SUMMARY_UNCHANGED=$unchanged"
    echo "SUMMARY_RETIRED_UNCHANGED=$retired_unchanged"
    echo "SUMMARY_USER_MODIFIED=$user_modified"
    echo "SUMMARY_EJECTED=$ejected"
    echo "SUMMARY_MISSING=$missing"
    echo "SUMMARY_UNOWNED_COLLISIONS=$unowned_collisions"
    echo "SUMMARY_MOVED_TO_OPT_IN=$moved"
    echo "SUMMARY_LAYOUT_MIGRATIONS=$layout_migrations"
    return 0
  fi

  if [[ "${REPORT_ONLY:-false}" == "true" ]]; then
    local -a collision_components=()
    local -a collision_targets=()
    local reported exists
    for reported in "${plan_components[@]}"; do
      if [[ -e "$target_base/${plan_targets[$reported]}" ]]; then
        exists=true
        collision_components+=("$reported")
        collision_targets+=("${plan_targets[$reported]}")
      else
        exists=false
      fi
      echo "COMPONENT=$reported|KIND=${plan_kinds[$reported]}|MATURITY=${plan_maturities[$reported]}|TARGET=${plan_targets[$reported]}|EXISTS=$exists"
    done
    if [[ ${#collision_components[@]} -gt 0 ]]; then
      echo "COLLISIONS_DETECTED=true"
      echo "COLLISION_COMPONENTS=$(
        IFS=','
        echo "${collision_components[*]}"
      )"
      echo "COLLISION_TARGETS=$(
        IFS=','
        echo "${collision_targets[*]}"
      )"
    else
      echo "COLLISIONS_DETECTED=false"
    fi
    return 0
  fi

  local -A final_entry=()
  local -A entry_updates=()
  local -a copy_action_paths=()
  local -A copy_action_expected_absent=()
  local -A copy_action_expected_sha=()
  local -a messages=()
  local protect_modified=false
  local blocked_changes=false
  if [[ "${PRESERVE_MODIFIED:-false}" == "true" || "$manifest_existed" == "true" ]]; then
    protect_modified=true
  fi
  for existing_path in "${existing_paths[@]}"; do
    final_entry["$existing_path"]="${existing_entry[$existing_path]}"
  done

  local component copied expected_entry canonical_existing canonical_expected metadata_changed
  for component in "${plan_components[@]}"; do
    if [[ -n "${kept_components[$component]+x}" ]]; then
      messages+=("⏭️ Kept existing: $component")
      continue
    fi
    copied=false
    for existing_path in "${desired_paths[@]}"; do
      [[ "${desired_component[$existing_path]}" == "$component" ]] || continue
      tracked_path="${desired_existing_path[$existing_path]:-$existing_path}"
      if [[ -n "${migration_original[$existing_path]+x}" ]]; then
        target_path="$target_base/${migration_original[$existing_path]}"
      else
        target_path="$target_base/$tracked_path"
      fi
      expected_entry=$(jq -nc \
        --arg component "$component" \
        --arg kind "${desired_kind[$existing_path]}" \
        --arg maturity "${desired_maturity[$existing_path]}" \
        --arg ver "$version" \
        --arg sha "${desired_sha[$existing_path]}" \
        '{component: $component, kind: $kind, maturity: $maturity, version: $ver, sha256: $sha, status: "managed"}')
      if [[ -n "${blocked_migration_paths[$existing_path]+x}" ]]; then
        messages+=("⚠️ Skipped layout collision: $existing_path")
        blocked_changes=true
        continue
      fi
      if [[ -z "${existing_entry[$tracked_path]+x}" ]]; then
        if [[ "$protect_modified" == "true" &&
          (-e "$target_path" || -L "$target_path") &&
          -z "${accepted_modified[$existing_path]+x}" ]]; then
          messages+=("⚠️ Skipped unowned collision: $existing_path")
          blocked_changes=true
          continue
        fi
        if [[ -e "$target_path" || -L "$target_path" ]]; then
          [[ -f "$target_path" && ! -L "$target_path" ]] ||
            fail "Target path '$existing_path' is not a regular file."
          copy_action_expected_absent["$existing_path"]=false
          copy_action_expected_sha["$existing_path"]=$(sha256_of "$target_path")
        else
          copy_action_expected_absent["$existing_path"]=true
          copy_action_expected_sha["$existing_path"]=""
        fi
        copy_action_paths+=("$existing_path")
        entry_updates["$existing_path"]="$expected_entry"
        copied=true
        continue
      fi
      if [[ "${existing_status[$tracked_path]}" == "ejected" ]]; then
        messages+=("🔒 Skipped ejected: $tracked_path")
        continue
      fi
      [[ ! -L "$target_path" ]] ||
        fail "Target path '$tracked_path' is a link."
      if [[ ! -f "$target_path" ]]; then
        [[ ! -e "$target_path" ]] ||
          fail "Target path '$tracked_path' is not a regular file."
        copy_action_expected_absent["$existing_path"]=true
        copy_action_expected_sha["$existing_path"]=""
        copy_action_paths+=("$existing_path")
        entry_updates["$existing_path"]="$expected_entry"
        copied=true
        continue
      fi
      current_hash=$(sha256_of "$target_path")
      if [[ "$current_hash" != "${existing_sha[$tracked_path]}" &&
        "$protect_modified" == "true" &&
        -z "${accepted_modified[$existing_path]+x}" ]]; then
        messages+=("⚠️ Skipped modified: $tracked_path")
        blocked_changes=true
        continue
      fi
      if [[ "$current_hash" == "${existing_sha[$tracked_path]}" &&
        "$current_hash" == "${desired_sha[$existing_path]}" ]]; then
        messages+=("⏭️ Unchanged: $existing_path")
        canonical_existing=$(jq -cS '.' <<<"${existing_entry[$tracked_path]}")
        canonical_expected=$(jq -cS '.' <<<"$expected_entry")
        metadata_changed=false
        [[ "$canonical_existing" == "$canonical_expected" ]] || metadata_changed=true
        if [[ "$metadata_changed" == "true" ]]; then
          entry_updates["$existing_path"]="$expected_entry"
        fi
        continue
      fi
      copy_action_expected_absent["$existing_path"]=false
      copy_action_expected_sha["$existing_path"]="$current_hash"
      copy_action_paths+=("$existing_path")
      entry_updates["$existing_path"]="$expected_entry"
      copied=true
    done
    if [[ "$copied" == "true" ]]; then
      messages+=("✅ Copied $component → ${plan_targets[$component]}")
    fi
  done
  sort_ordinal "${!migration_original[@]}"
  for existing_path in "${sorted_values[@]}"; do
    messages+=("📦 Migrated ${migration_original[$existing_path]} → $existing_path")
  done

  local -a retire_paths=()
  local -A retire_seen=()
  local -a retire_action_paths=()
  local -a retire_action_destinations=()
  local -a retire_action_hashes=()
  local quarantine_root=""
  local quarantine_timestamp=""
  local quarantine_timestamp_name=""
  if [[ "$retire_unchanged" == "true" ]]; then
    if [[ -n "$retire_paths_file" ]]; then
      [[ -f "$retire_paths_file" ]] || fail "Retirement path list not found: $retire_paths_file"
      while IFS= read -r existing_path || [[ -n "$existing_path" ]]; do
        [[ -n "$existing_path" ]] && retire_paths+=("$existing_path")
      done <"$retire_paths_file"
    fi
    if [[ ${#retire_paths[@]} -eq 0 ]]; then
      messages+=("⏭️ No retired files selected for cleanup")
    else
      sort_ordinal "${retire_paths[@]}"
      retire_paths=("${sorted_values[@]}")
      quarantine_timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
      quarantine_timestamp_name=$(date -u +"%Y%m%dT%H%M%SZ")
      resolve_quarantine_root "${QUARANTINE_DIR:-}" "$target_base" "$quarantine_timestamp_name"
      local planned_quarantine_manifest="$quarantine_root/quarantine-manifest.json"
      assert_absolute_path_without_link "$planned_quarantine_manifest" "$target_base" "quarantine manifest"
      [[ ! -e "$planned_quarantine_manifest" && ! -L "$planned_quarantine_manifest" ]] ||
        fail "Quarantine manifest '$planned_quarantine_manifest' already exists."
      local retire_path live_hash destination
      for retire_path in "${retire_paths[@]}"; do
        [[ "$retire_path" != *[[:cntrl:]]* ]] ||
          fail "Retirement paths must be clean target-relative paths."
        assert_relative_path "$retire_path" "RetirePath"
        [[ -z "${retire_seen[$retire_path]+x}" ]] || continue
        retire_seen["$retire_path"]=1
        assert_within_target_root "$target_base" "$retire_path" "retirement" >/dev/null
        [[ -n "${existing_entry[$retire_path]+x}" ]] ||
          fail "RetirePath '$retire_path' is not tracked."
        [[ -z "${desired_path_set[$retire_path]+x}" ]] ||
          fail "RetirePath '$retire_path' is still desired."
        [[ -z "${mapped_active_paths[$retire_path]+x}" ]] ||
          fail "RetirePath '$retire_path' is still active as a mapped component path."
        [[ "${existing_status[$retire_path]}" == "managed" ]] ||
          fail "RetirePath '$retire_path' is not managed and cannot be quarantined."
        target_path="$target_base/$retire_path"
        [[ -f "$target_path" && ! -L "$target_path" ]] ||
          fail "RetirePath '$retire_path' is not an existing regular file."
        live_hash=$(sha256_of "$target_path")
        [[ "$live_hash" == "${existing_sha[$retire_path]}" ]] ||
          fail "RetirePath '$retire_path' was modified after installation and cannot be quarantined."
        destination="$quarantine_root/$retire_path"
        assert_absolute_path_without_link "$destination" "$target_base" "quarantine destination"
        [[ ! -e "$destination" && ! -L "$destination" ]] ||
          fail "Quarantine destination '$destination' already exists."
        retire_action_paths+=("$retire_path")
        retire_action_destinations+=("$destination")
        retire_action_hashes+=("$live_hash")
      done
    fi
  fi

  sort_ordinal "${!entry_updates[@]}"
  local -a entry_update_paths=("${sorted_values[@]}")
  for existing_path in "${entry_update_paths[@]}"; do
    final_entry["$existing_path"]="${entry_updates[$existing_path]}"
  done
  local -A final_components=()
  local -A retire_action_set=()
  for existing_path in "${retire_action_paths[@]}"; do
    retire_action_set["$existing_path"]=1
  done
  for existing_path in "${!final_entry[@]}"; do
    [[ -z "${retire_action_set[$existing_path]+x}" ]] || continue
    component=$(jq -r '.component' <<<"${final_entry[$existing_path]}")
    [[ -n "$component" ]] && final_components["$component"]=1
  done
  sort_ordinal "${!final_components[@]}"
  local -a final_component_paths=("${sorted_values[@]}")
  local -a old_components=()
  if [[ "$manifest_existed" == "true" ]]; then
    mapfile -t old_components < <(jq -r '.selection.components // [] | .[]' "$manifest_path" | LC_ALL=C sort)
  fi
  local selection_changed=false
  if [[ ${#final_component_paths[@]} -ne ${#old_components[@]} ]]; then
    selection_changed=true
  else
    local component_index
    for ((component_index = 0; component_index < ${#final_component_paths[@]}; component_index++)); do
      if [[ "${final_component_paths[component_index]}" != "${old_components[component_index]}" ]]; then
        selection_changed=true
        break
      fi
    done
  fi

  local manifest_needs_write=false
  if [[ "$manifest_existed" == "false" ]] ||
    [[ "$(jq -r '.version // "none"' "$manifest_path")" != "$version" ]] ||
    [[ "$(jq -r '.source // "none"' "$manifest_path")" != "microsoft/hve-core" ]] ||
    [[ "$(jq -r '.selection.profile // "custom"' "$manifest_path")" != "$selection_name" ]] ||
    [[ "$selection_changed" == "true" ]] ||
    [[ ${#entry_updates[@]} -gt 0 || ${#retire_action_paths[@]} -gt 0 ||
      ${#migrated_path_set[@]} -gt 0 ]]; then
    manifest_needs_write=true
  fi

  if [[ "$manifest_needs_write" == "false" ]]; then
    local message
    for message in "${messages[@]}"; do echo "$message"; done
    if [[ "$blocked_changes" == "true" ]]; then
      echo "⏭️ No changes made"
    else
      echo "✅ Already up to date (no changes)"
    fi
    return 0
  fi

  local rollback_relative=".hve-rollback.$$.$RANDOM"
  while [[ -e "$target_base/$rollback_relative" || -L "$target_base/$rollback_relative" ]]; do
    rollback_relative=".hve-rollback.$$.$RANDOM"
  done
  rollback_dir=$(assert_within_target_root "$target_base" "$rollback_relative" "rollback staging")
  transaction_active=true
  mkdir "$rollback_dir"
  rollback_created_dirs+=("$rollback_dir")
  if [[ "$manifest_existed" == "true" ]]; then
    rollback_manifest="$rollback_dir/manifest.json"
    cp -p "$manifest_path" "$rollback_manifest"
  fi

  local backup_index=0 target_parent missing_dir cursor
  sort_ordinal "${!migration_original[@]}"
  local -a migration_paths=("${sorted_values[@]}")
  local migration_path migration_source migration_destination
  for migration_path in "${migration_paths[@]}"; do
    migration_source="$target_base/${migration_original[$migration_path]}"
    migration_destination="$target_base/$migration_path"
    assert_within_target_root \
      "$target_base" "${migration_original[$migration_path]}" "layout migration" >/dev/null
    assert_within_target_root \
      "$target_base" "$migration_path" "layout migration" >/dev/null
    [[ -f "$migration_source" && ! -L "$migration_source" ]] ||
      fail "Migrated path '${migration_original[$migration_path]}' is no longer a regular file."
    [[ "$(sha256_of "$migration_source")" == "${migration_sha[$migration_path]}" ]] ||
      fail "Migrated path '${migration_original[$migration_path]}' changed before the upgrade."
    [[ ! -e "$migration_destination" && ! -L "$migration_destination" ]] ||
      fail "Migration destination '$migration_path' appeared during the upgrade."
    target_parent=$(dirname "$migration_destination")
    cursor="$target_parent"
    local -a migration_missing_dirs=()
    while [[ ! -e "$cursor" && ! -L "$cursor" ]]; do
      migration_missing_dirs+=("$cursor")
      cursor=$(dirname "$cursor")
    done
    for missing_dir in "${migration_missing_dirs[@]}"; do
      rollback_created_dirs+=("$missing_dir")
    done
    mkdir -p "$target_parent"
    assert_within_target_root \
      "$target_base" "$migration_path" "layout migration" >/dev/null
    mv "$migration_source" "$migration_destination"
    rollback_migration_sources+=("$migration_source")
    rollback_migration_destinations+=("$migration_destination")
    prune_github_parents "${migration_original[$migration_path]}" "$target_base"
  done

  for existing_path in "${copy_action_paths[@]}"; do
    assert_source_without_link "$source_root" "${desired_source_relative[$existing_path]}" "${desired_component[$existing_path]}"
    [[ "$(sha256_of "${desired_source[$existing_path]}")" == "${desired_sha[$existing_path]}" ]] ||
      fail "Source file '${desired_source_relative[$existing_path]}' changed during the upgrade."
    target_path=$(assert_within_target_root "$target_base" "$existing_path" "${desired_component[$existing_path]}")
    if [[ -e "$target_path" && ! -f "$target_path" ]]; then
      fail "Target path '$existing_path' is not a regular file."
    fi
    if [[ -L "$target_path" ]]; then
      fail "Target path '$existing_path' is a link."
    fi
    local backup_path=""
    if [[ "${copy_action_expected_absent[$existing_path]}" == "true" ]]; then
      [[ ! -e "$target_path" && ! -L "$target_path" ]] ||
        fail "Target path '$existing_path' appeared before the write."
    else
      [[ -f "$target_path" && ! -L "$target_path" ]] ||
        fail "Target path '$existing_path' disappeared before the write."
      [[ "$(sha256_of "$target_path")" == "${copy_action_expected_sha[$existing_path]}" ]] ||
        fail "Target path '$existing_path' changed before the write."
      backup_index=$((backup_index + 1))
      backup_path="$rollback_dir/file-$backup_index"
      cp -p "$target_path" "$backup_path"
      [[ "$(sha256_of "$backup_path")" == "${copy_action_expected_sha[$existing_path]}" ]] ||
        fail "Target path '$existing_path' changed while staging its rollback copy."
    fi
    target_parent=$(dirname "$target_path")
    cursor="$target_parent"
    local -a missing_dirs=()
    while [[ ! -e "$cursor" && ! -L "$cursor" ]]; do
      missing_dirs+=("$cursor")
      cursor=$(dirname "$cursor")
    done
    for missing_dir in "${missing_dirs[@]}"; do
      rollback_created_dirs+=("$missing_dir")
    done
    assert_within_target_root "$target_base" "$existing_path" "${desired_component[$existing_path]}" >/dev/null
    mkdir -p "$target_parent"
    target_path=$(assert_within_target_root "$target_base" "$existing_path" "${desired_component[$existing_path]}")
    if [[ "${copy_action_expected_absent[$existing_path]}" == "true" ]]; then
      local copy_status=0 restore_noclobber=false
      if [[ -o noclobber ]]; then
        restore_noclobber=false
      else
        set -o noclobber
        restore_noclobber=true
      fi
      if ! exec 9>"$target_path"; then
        [[ "$restore_noclobber" == "false" ]] || set +o noclobber
        fail "Target path '$existing_path' appeared before the write."
      fi
      [[ "$restore_noclobber" == "false" ]] || set +o noclobber
      rollback_created_files+=("$target_path")
      cat "${desired_source[$existing_path]}" >&9 || copy_status=$?
      exec 9>&-
      [[ "$copy_status" -eq 0 ]] ||
        fail "Unable to copy source file '${desired_source_relative[$existing_path]}'."
    else
      [[ -f "$target_path" && ! -L "$target_path" &&
        "$(sha256_of "$target_path")" == "${copy_action_expected_sha[$existing_path]}" ]] ||
        fail "Target path '$existing_path' changed before the write."
      rollback_backup_paths+=("$target_path")
      rollback_backup_files+=("$backup_path")
      cp "${desired_source[$existing_path]}" "$target_path"
    fi
    [[ "$(sha256_of "$target_path")" == "${desired_sha[$existing_path]}" ]] ||
      fail "Copied file '$existing_path' does not match the desired digest."
  done

  local action_index quarantine_dest quarantine_manifest
  local quarantine_manifest_path=""
  for ((action_index = 0; action_index < ${#retire_action_paths[@]}; action_index++)); do
    existing_path="${retire_action_paths[action_index]}"
    target_path=$(assert_within_target_root "$target_base" "$existing_path" "retirement")
    [[ "${existing_status[$existing_path]}" == "managed" && -f "$target_path" && ! -L "$target_path" ]] ||
      fail "RetirePath '$existing_path' is no longer an eligible managed file."
    [[ "$(sha256_of "$target_path")" == "${existing_sha[$existing_path]}" ]] ||
      fail "RetirePath '$existing_path' changed before quarantine and the upgrade was rolled back."
    if [[ ! -d "$quarantine_root" ]]; then
      cursor="$quarantine_root"
      local -a quarantine_missing_dirs=()
      while [[ ! -e "$cursor" && ! -L "$cursor" ]]; do
        quarantine_missing_dirs+=("$cursor")
        cursor=$(dirname "$cursor")
      done
      for missing_dir in "${quarantine_missing_dirs[@]}"; do
        rollback_created_dirs+=("$missing_dir")
      done
      assert_absolute_path_without_link "$quarantine_root" "$target_base" "quarantine"
      mkdir -p "$quarantine_root"
    fi
    assert_absolute_path_without_link "$quarantine_root" "$target_base" "quarantine"
    quarantine_dest="${retire_action_destinations[action_index]}"
    assert_absolute_path_without_link "$quarantine_dest" "$target_base" "quarantine destination"
    [[ ! -e "$quarantine_dest" && ! -L "$quarantine_dest" ]] ||
      fail "Quarantine destination '$quarantine_dest' appeared during the upgrade."
    target_parent=$(dirname "$quarantine_dest")
    cursor="$target_parent"
    local -a quarantine_parent_dirs=()
    while [[ ! -e "$cursor" && ! -L "$cursor" ]]; do
      quarantine_parent_dirs+=("$cursor")
      cursor=$(dirname "$cursor")
    done
    for missing_dir in "${quarantine_parent_dirs[@]}"; do
      rollback_created_dirs+=("$missing_dir")
    done
    mkdir -p "$target_parent"
    assert_absolute_path_without_link "$quarantine_dest" "$target_base" "quarantine destination"
    target_path=$(assert_within_target_root "$target_base" "$existing_path" "retirement")
    [[ -f "$target_path" && ! -L "$target_path" &&
      "$(sha256_of "$target_path")" == "${existing_sha[$existing_path]}" ]] ||
      fail "RetirePath '$existing_path' changed before quarantine and the upgrade was rolled back."
    mv "$target_path" "$quarantine_dest"
    rollback_quarantine_sources+=("$target_path")
    rollback_quarantine_destinations+=("$quarantine_dest")
    prune_github_parents "$existing_path" "$target_base"
  done

  if [[ ${#retire_action_paths[@]} -gt 0 ]]; then
    quarantine_manifest="$quarantine_root/quarantine-manifest.json"
    entries_file="$rollback_dir/quarantine.ndjson"
    : >"$entries_file"
    for ((action_index = 0; action_index < ${#retire_action_paths[@]}; action_index++)); do
      jq -nc --arg original "${retire_action_paths[action_index]}" \
        --arg sha "${retire_action_hashes[action_index]}" \
        '{originalPath: $original, quarantinePath: $original, sha256: $sha}' >>"$entries_file"
    done
    assert_absolute_path_without_link "$quarantine_manifest" "$target_base" "quarantine manifest"
    [[ ! -e "$quarantine_manifest" && ! -L "$quarantine_manifest" ]] ||
      fail "Quarantine manifest '$quarantine_manifest' appeared during the upgrade."
    quarantine_manifest_path="$quarantine_manifest"
    local recovery_status=0 restore_recovery_noclobber=false
    if [[ -o noclobber ]]; then
      restore_recovery_noclobber=false
    else
      set -o noclobber
      restore_recovery_noclobber=true
    fi
    if ! exec 9>"$quarantine_manifest"; then
      [[ "$restore_recovery_noclobber" == "false" ]] || set +o noclobber
      fail "Quarantine manifest '$quarantine_manifest' appeared during the upgrade."
    fi
    [[ "$restore_recovery_noclobber" == "false" ]] || set +o noclobber
    CREATED_RECOVERY_MANIFEST=1
    jq -n --arg ts "$quarantine_timestamp" --arg ver "$version" \
      --slurpfile files "$entries_file" \
      '{timestamp: $ts, sourceVersion: $ver, files: ($files | sort_by(.originalPath))}' \
      >&9 || recovery_status=$?
    exec 9>&-
    [[ "$recovery_status" -eq 0 ]] || fail "Unable to write quarantine manifest."
  fi

  entries_file="$rollback_dir/manifest.ndjson"
  : >"$entries_file"
  sort_ordinal "${!final_entry[@]}"
  local -a final_entry_paths=("${sorted_values[@]}")
  for existing_path in "${final_entry_paths[@]}"; do
    [[ -z "${retire_action_set[$existing_path]+x}" ]] || continue
    jq -nc --arg path "$existing_path" --argjson value "${final_entry[$existing_path]}" \
      '{($path): $value}' >>"$entries_file"
  done
  local components_json installed
  components_json=$(printf '%s\n' "${final_component_paths[@]}" | jq -R -s -c 'split("\n") | map(select(length > 0))')
  installed=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  assert_within_target_root "$target_base" ".hve-tracking.json.$$.$RANDOM.tmp" "tracking manifest temp" >/dev/null
  manifest_temp=$(mktemp "$manifest_path.XXXXXXXX")
  assert_manifest_not_link "$manifest_path"
  jq -n --argjson schema "$SCHEMA_VERSION" --arg src "microsoft/hve-core" --arg ver "$version" \
    --arg inst "$installed" --arg profile "$selection_name" \
    --argjson components "$components_json" --slurpfile file_entries "$entries_file" \
    '{schemaVersion: $schema, source: $src, version: $ver, installed: $inst,
      selection: {profile: $profile, components: $components},
      files: ($file_entries
        | reduce .[] as $entry ({}; . * $entry)
        | to_entries
        | sort_by(.key)
        | from_entries)}' >"$manifest_temp"
  assert_manifest_not_link "$manifest_path"
  assert_within_target_root "$target_base" ".hve-tracking.json" "tracking manifest" >/dev/null
  if [[ "$manifest_existed" == "true" ]]; then
    [[ -f "$manifest_path" &&
      "$(sha256_of "$manifest_path")" == "$manifest_baseline_sha" ]] ||
      fail ".hve-tracking.json changed after transaction planning; refusing to overwrite it."
  elif [[ -e "$manifest_path" || -L "$manifest_path" ]]; then
    fail ".hve-tracking.json appeared after transaction planning; refusing to overwrite it."
  fi
  mv -f "$manifest_temp" "$manifest_path"
  PUBLISHED_TRACKING_MANIFEST=1
  manifest_temp=""
  transaction_active=false

  local message
  for message in "${messages[@]}"; do echo "$message"; done
  if [[ ${#retire_action_paths[@]} -gt 0 ]]; then
    echo "QUARANTINE_DIR=$quarantine_root"
    for ((action_index = 0; action_index < ${#retire_action_paths[@]}; action_index++)); do
      echo "📦 Quarantined ${retire_action_paths[action_index]} → ${retire_action_destinations[action_index]}"
    done
  fi
  echo "✅ Created .hve-tracking.json"
}

main "$@"
