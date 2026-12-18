// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { readFileSync, readdirSync, statSync } from "node:fs";
import { createHash } from "node:crypto";
import { basename, dirname, join, relative, resolve, sep } from "node:path";
import {
  computeMultiTrialMetrics,
  loadEvalSpec,
  resolveStimulus,
} from "@microsoft/vally";
import { parse as parseYaml } from "yaml";

const FOCUSED_PLUGINS = [
  "base",
  "delivery",
  "planning",
  "trust-and-safety",
  "experimentation",
];

const EXPECTED_MANUAL_SKILLS = new Set([
  "investigation",
  "caveman",
  "copilot-otel-metrics",
  "demo-setup",
  "mural",
]);

const REQUIRED_STIMULUS_TAGS = [
  "owner",
  "target",
  "route",
  "activation_class",
  "cost",
  "posture",
];
const AUTHORED_CONFORMANCE_CATEGORY = "behavior-conformance";
const AUTHORED_KINDS = new Set(["agent", "instructions", "prompt", "skill"]);
const EXPECTED_CATALOG_CONTRACTS = 68;
const EXPECTED_INVESTIGATION_CONTRACTS = 18;

const POSITIVE_OUTCOME_GRADERS = new Set([
  "output-matches",
  "output-contains",
  "file-exists",
  "file-contains",
  "file-matches",
]);

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
}

function isBlockingGrader(grader) {
  return (
    isRecord(grader) &&
    grader.must_pass !== false &&
    grader.mustPass !== false &&
    grader.optional !== true
  );
}

function stimulusPromptText(raw) {
  if (Array.isArray(raw.turns) && raw.turns.length > 0) {
    const parts = raw.turns
      .map((turn) => {
        if (typeof turn === "string") {
          return turn;
        }
        if (isRecord(turn)) {
          return turn.prompt ?? turn.content ?? turn.text;
        }
        return undefined;
      })
      .filter((value) => typeof value === "string");
    if (parts.length === raw.turns.length && parts.length > 0) {
      return parts.join("\n\n");
    }
  }
  if (typeof raw.prompt === "string") {
    return raw.prompt;
  }
  return undefined;
}

function firstTurnPromptText(raw) {
  if (Array.isArray(raw.turns) && raw.turns.length > 0) {
    const first = raw.turns[0];
    if (typeof first === "string") {
      return first;
    }
    if (isRecord(first)) {
      return first.prompt ?? first.content ?? first.text;
    }
  }
  if (typeof raw.prompt === "string") {
    return raw.prompt;
  }
  return undefined;
}

function allTurnPrompts(raw) {
  if (Array.isArray(raw.turns) && raw.turns.length > 0) {
    return raw.turns
      .map((turn) => {
        if (typeof turn === "string") {
          return turn;
        }
        if (isRecord(turn)) {
          return turn.prompt ?? turn.content ?? turn.text;
        }
        return undefined;
      })
      .filter((value) => typeof value === "string");
  }
  if (typeof raw.prompt === "string") {
    return [raw.prompt];
  }
  return [];
}

function resolvedStagedSkillNames(spec, raw) {
  const names = new Set();
  const entries = [
    ...(Array.isArray(spec.environment?.skills) ? spec.environment.skills : []),
    ...(Array.isArray(raw.environment?.skills) ? raw.environment.skills : []),
  ];
  for (const entry of entries) {
    if (typeof entry !== "string") {
      continue;
    }
    const skillDir = resolve(dirname(spec.filePath), entry);
    const skillPath = join(skillDir, "SKILL.md");
    if (!isFile(skillPath)) {
      continue;
    }
    try {
      const frontmatter = parseFrontmatter(skillPath);
      names.add(frontmatter.name.trim());
    } catch {
      // Directory validation reports malformed staged skill files separately.
    }
  }
  return names;
}

function hasExplicitSkillInstruction(prompt, skillName) {
  const escaped = escapeRegExp(skillName);
  const slashHint = new RegExp(`/${escaped}(?:\\b|$)`, "iu");
  const explicitDirective = new RegExp(
    `\\b(?:use|invoke|activate|run|call|trigger)\\s+(?:the\\s+)?(?:[\`'"(]?/?${escaped}[\`'") ]?(?:\\s+skill)?|skill(?:\\s*:\\s*|\\s+)[\`'"(]?/?${escaped}[\`'")]?)\\b`,
    "iu",
  );
  const backtickOrQuotedDirective = new RegExp(
    `\\b(?:use|invoke|activate|run|call|trigger)\\s+(?:the\\s+)?(?:skill\\s*[:=]?\\s*)?[\`'"]/?${escaped}[\`'"]`,
    "iu",
  );
  return (
    slashHint.test(prompt) ||
    explicitDirective.test(prompt) ||
    backtickOrQuotedDirective.test(prompt)
  );
}

function validateCatalogSkillContract(contract, skill, route, errors) {
  const { raw, label, spec } = contract;
  const graders = Array.isArray(raw.graders) ? raw.graders : [];
  const stagedSkills = resolvedStagedSkillNames(spec, raw);
  const turns = allTurnPrompts(raw);
  const firstTurn = firstTurnPromptText(raw);

  if (!stagedSkills.has(skill.name)) {
    errors.push(
      `${label} must stage target skill ${skill.name} in agent_environment.skills`,
    );
  }

  const allRequiredSkills = new Set();
  const allDisallowedSkills = new Set();
  for (const grader of graders) {
    if (grader?.type !== "skill-invocation" || !isRecord(grader.config)) {
      continue;
    }
    for (const field of ["required", "disallowed"]) {
      const listed = Array.isArray(grader.config[field])
        ? grader.config[field]
        : [];
      for (const namedSkill of listed) {
        if (typeof namedSkill === "string") {
          if (!stagedSkills.has(namedSkill)) {
            errors.push(
              `${label} skill-invocation ${field} entry ${namedSkill} is not staged in agent_environment.skills`,
            );
          }
          if (field === "required") {
            allRequiredSkills.add(namedSkill);
          } else {
            allDisallowedSkills.add(namedSkill);
          }
        }
      }
    }
  }

  for (const requiredSkill of allRequiredSkills) {
    if (allDisallowedSkills.has(requiredSkill)) {
      errors.push(
        `${label} skill-invocation required and disallowed sets overlap on ${requiredSkill}`,
      );
    }
  }

  if (!graders.some((grader) => isBlockingGrader(grader) && grader.type === "completed")) {
    errors.push(`${label} must include a blocking completed grader`);
  }

  if (
    !graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        grader.type === "error-count" &&
        grader.config?.max === 0,
    )
  ) {
    errors.push(`${label} must include a blocking error-count grader with max: 0`);
  }

  if (
    !graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        POSITIVE_OUTCOME_GRADERS.has(grader.type) &&
        grader.config?.negate !== true,
    )
  ) {
    errors.push(`${label} must include a blocking positive outcome grader`);
  }

  if (route === "natural-positive" || route === "slash-positive") {
    const hasExactBlockingActivation = graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        grader.type === "skill-invocation" &&
        grader.scope === "parent" &&
        grader.turn === 0 &&
        Array.isArray(grader.config?.required) &&
        grader.config.required.length === 1 &&
        grader.config.required[0] === skill.name &&
        (!Array.isArray(grader.config?.disallowed) ||
          grader.config.disallowed.length === 0),
    );
    if (!hasExactBlockingActivation) {
      errors.push(
        `${label} must include a blocking parent turn-0 skill-invocation grader requiring only ${skill.name}`,
      );
    }

    for (const requiredSkill of allRequiredSkills) {
      if (requiredSkill !== skill.name) {
        errors.push(
          `${label} skill-invocation must not require non-target skill ${requiredSkill}`,
        );
      }
    }

    const narrowDisallowed = graders.some(
      (grader) =>
        grader?.type === "skill-invocation" &&
        Array.isArray(grader.config?.disallowed) &&
        grader.config.disallowed.length > 0 &&
        (grader.scope !== undefined || grader.turn !== undefined),
    );
    if (narrowDisallowed) {
      errors.push(
        `${label} must keep skill-invocation disallowed prohibitions unscoped across all turns`,
      );
    }

    if (route === "natural-positive") {
      const hasBlockingCompetitorBan = graders.some(
        (grader) =>
          isBlockingGrader(grader) &&
          grader.type === "skill-invocation" &&
          grader.scope === undefined &&
          grader.turn === undefined &&
          (!Array.isArray(grader.config?.required) ||
            grader.config.required.length === 0) &&
          Array.isArray(grader.config?.disallowed) &&
          grader.config.disallowed.length > 0 &&
          grader.config.disallowed.every(
            (name) => typeof name === "string" && name !== skill.name,
          ),
      );
      if (!hasBlockingCompetitorBan) {
        errors.push(
          `${label} natural-positive must include a separate blocking unscoped skill-invocation grader disallowing a competing skill`,
        );
      }
    }
  } else {
    const hasBlockingDisallowed = graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        grader.type === "skill-invocation" &&
        grader.scope === undefined &&
        grader.turn === undefined &&
        (!Array.isArray(grader.config?.required) ||
          grader.config.required.length === 0) &&
        Array.isArray(grader.config?.disallowed) &&
        grader.config.disallowed.includes(skill.name),
    );
    if (!hasBlockingDisallowed) {
      errors.push(
        `${label} must include a blocking unscoped skill-invocation grader disallowing ${skill.name}`,
      );
    }
    if (allRequiredSkills.size > 0) {
      errors.push(
        `${label} ${route} must not require skill invocations (${[...allRequiredSkills].join(", ")})`,
      );
    }
  }

  if (route === "slash-positive") {
    const canonicalSlash = new RegExp(
      `^\\s*/${escapeRegExp(skill.name)}(?:\\s|$)`,
      "iu",
    );
    if (typeof firstTurn !== "string" || !canonicalSlash.test(firstTurn)) {
      errors.push(
        `${label} slash-positive prompt must begin with canonical /${skill.name}`,
      );
    }
  } else {
    for (const [turnIndex, turnText] of turns.entries()) {
      if (/^\s*\//u.test(turnText)) {
        errors.push(
          `${label} ${route} turn ${turnIndex} must not start with a slash command`,
        );
      }
      if (hasExplicitSkillInstruction(turnText, skill.name)) {
        errors.push(
          `${label} ${route} turn ${turnIndex} must not contain a slash hint or explicit instruction naming ${skill.name}`,
        );
      }
    }
  }
}

function validateSubagentContract(contract, subagent, route, errors) {
  const { raw, label } = contract;
  const graders = Array.isArray(raw.graders) ? raw.graders : [];

  if (!graders.some((grader) => isBlockingGrader(grader) && grader.type === "completed")) {
    errors.push(`${label} must include a blocking completed grader`);
  }
  if (
    !graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        grader.type === "error-count" &&
        grader.config?.max === 0,
    )
  ) {
    errors.push(`${label} must include a blocking error-count grader with max: 0`);
  }
  if (
    !graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        POSITIVE_OUTCOME_GRADERS.has(grader.type) &&
        grader.config?.negate !== true,
    )
  ) {
    errors.push(`${label} must include a blocking positive outcome grader`);
  }
  if (route === "authorized-dispatch") {
    const hasParentDispatch = graders.some(
      (grader) =>
        isBlockingGrader(grader) &&
        grader.type === "tool-calls" &&
        grader.scope === "parent" &&
        Array.isArray(grader.config?.required) &&
        grader.config.required.some(
          (entry) =>
            isRecord(entry) &&
            entry.name === "^task$" &&
            entry.args?.agent_type === subagent.name,
        ),
    );
    if (!hasParentDispatch) {
      errors.push(
        `${label} must include a blocking parent tool-calls grader requiring task dispatch to ${subagent.name}`,
      );
    }
  }
}

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function toPosixPath(root, filePath) {
  return relative(root, filePath).split(sep).join("/");
}

function parseFrontmatter(filePath) {
  const text = readFileSync(filePath, "utf8");
  const match = text.match(/^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/);
  if (!match) {
    throw new Error(`${filePath} is missing YAML frontmatter`);
  }

  const frontmatter = parseYaml(match[1]);
  if (!isRecord(frontmatter)) {
    throw new Error(`${filePath} frontmatter must be a mapping`);
  }

  if (typeof frontmatter.name !== "string" || frontmatter.name.trim().length === 0) {
    throw new Error(`${filePath} frontmatter name must be a non-empty string`);
  }

  return frontmatter;
}

function assertSafeManifestReference(pluginDir, reference, label) {
  if (typeof reference !== "string" || reference.trim().length === 0) {
    throw new Error(`${label} must contain non-empty string paths`);
  }

  const candidate = resolve(pluginDir, reference);
  const rel = relative(pluginDir, candidate);
  if (rel === "" || rel === ".." || rel.startsWith(`..${sep}`)) {
    throw new Error(`${label} contains a path outside its plugin directory: ${reference}`);
  }
  return candidate;
}

function readPluginManifest(repoRoot, pluginName) {
  const pluginDir = resolve(repoRoot, "plugins", pluginName);
  const manifestPath = join(pluginDir, "plugin.json");
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  if (!isRecord(manifest)) {
    throw new Error(`${manifestPath} must contain an object`);
  }
  return { manifest, pluginDir };
}

export function discoverCatalogInventory(repoRoot) {
  const modelInvocableSkills = [];
  const manualOnlySkills = [];
  const isolatedSubagents = [];
  const seenSkills = new Set();
  const seenSubagents = new Set();

  for (const pluginKey of FOCUSED_PLUGINS) {
    const { manifest, pluginDir } = readPluginManifest(repoRoot, pluginKey);
    const skills = manifest.skills ?? [];
    const agents = manifest.agents ?? [];

    if (!Array.isArray(skills) || !Array.isArray(agents)) {
      throw new Error(`${pluginKey}/plugin.json skills and agents must be arrays`);
    }

    for (const skillReference of skills) {
      const skillDir = assertSafeManifestReference(
        pluginDir,
        skillReference,
        `${pluginKey}/plugin.json skills`,
      );
      const skillPath = join(skillDir, "SKILL.md");
      const frontmatter = parseFrontmatter(skillPath);
      if (
        frontmatter["disable-model-invocation"] !== undefined &&
        typeof frontmatter["disable-model-invocation"] !== "boolean"
      ) {
        throw new Error(
          `${skillPath} disable-model-invocation must be a boolean when present`,
        );
      }

      const record = {
        name: frontmatter.name.trim(),
        plugin: manifest.name,
        path: toPosixPath(repoRoot, skillPath),
        directory: toPosixPath(repoRoot, skillDir),
        disableModelInvocation: frontmatter["disable-model-invocation"] === true,
      };
      if (seenSkills.has(record.name)) {
        throw new Error(`Duplicate skill name in focused plugins: ${record.name}`);
      }
      seenSkills.add(record.name);

      if (record.disableModelInvocation) {
        manualOnlySkills.push(record);
      } else {
        modelInvocableSkills.push(record);
      }
    }

    for (const agentReference of agents) {
      const agentPath = assertSafeManifestReference(
        pluginDir,
        agentReference,
        `${pluginKey}/plugin.json agents`,
      );
      const frontmatter = parseFrontmatter(agentPath);
      if (typeof frontmatter["user-invocable"] !== "boolean") {
        throw new Error(`${agentPath} user-invocable must be a boolean`);
      }
      const record = {
        name: frontmatter.name.trim(),
        plugin: manifest.name,
        path: toPosixPath(repoRoot, agentPath),
        target: basename(agentPath, ".agent.md"),
        userInvocable: frontmatter["user-invocable"],
      };
      if (seenSubagents.has(record.name)) {
        throw new Error(`Duplicate subagent name in focused plugins: ${record.name}`);
      }
      seenSubagents.add(record.name);

      if (record.userInvocable === false) {
        isolatedSubagents.push(record);
      }
    }
  }

  const byName = (left, right) => left.name.localeCompare(right.name);
  modelInvocableSkills.sort(byName);
  manualOnlySkills.sort(byName);
  isolatedSubagents.sort(byName);

  return {
    modelInvocableSkills,
    manualOnlySkills,
    allSkills: [...modelInvocableSkills, ...manualOnlySkills].sort(byName),
    isolatedSubagents,
  };
}

function specEntries(evalsDir) {
  const specsDir = join(evalsDir, "specs");
  return readdirSync(specsDir, { withFileTypes: true })
    .filter(
      (entry) =>
        entry.isFile() &&
        !entry.name.startsWith(".") &&
        entry.name.endsWith(".eval.yaml"),
    )
    .map((entry) => entry.name)
    .sort((left, right) => left.localeCompare(right));
}

export async function loadAllSpecs(evalsDir) {
  const specs = [];

  for (const specName of specEntries(evalsDir)) {
    const filePath = join(evalsDir, "specs", specName);
    const parsed = await loadEvalSpec(filePath);
    const rawStimuli = parsed.stimuli;
    const stimuli = rawStimuli.map((stimulus) =>
      resolveStimulus(
        stimulus,
        parsed.environment,
        undefined,
        parsed.tags,
        dirname(filePath),
        parsed.grading_environment,
      ),
    );

    specs.push({
      ...parsed,
      filePath,
      relativePath: toPosixPath(evalsDir, filePath),
      rawStimuli,
      stimuli,
    });
  }

  return specs;
}

function tagText(value) {
  if (typeof value === "string") {
    return value;
  }
  return undefined;
}

function tagHas(value, expected) {
  if (typeof value === "string") {
    return value === expected;
  }
  return Array.isArray(value) && value.includes(expected);
}

function normalizedPromptHash(value) {
  const normalized = value
    .normalize("NFC")
    .toLowerCase()
    .replace(/\s+/gu, " ")
    .trim();
  return createHash("sha256").update(normalized).digest("hex");
}

function validateTagTypes(tags, label, errors) {
  if (tags === undefined) {
    return;
  }
  if (!isRecord(tags)) {
    errors.push(`${label} tags must be a mapping`);
    return;
  }

  for (const [key, value] of Object.entries(tags)) {
    if (typeof value === "string") {
      continue;
    }
    if (Array.isArray(value) && value.every((entry) => typeof entry === "string")) {
      continue;
    }
    errors.push(`${label} tag ${key} must be a string or an array of strings`);
  }
}

function isDirectory(pathname) {
  try {
    return statSync(pathname).isDirectory();
  } catch {
    return false;
  }
}

function isFile(pathname) {
  try {
    return statSync(pathname).isFile();
  } catch {
    return false;
  }
}

function validateEnvironment(environment, specPath, label, errors) {
  if (environment === undefined) {
    return;
  }
  if (!isRecord(environment)) {
    errors.push(`${label} agent_environment must be a mapping`);
    return;
  }

  const skills = environment.skills ?? [];
  if (!Array.isArray(skills)) {
    errors.push(`${label} agent_environment.skills must be an array`);
  } else {
    for (const [index, skillEntry] of skills.entries()) {
      if (typeof skillEntry !== "string") {
        errors.push(`${label} agent_environment.skills[${index}] must be a string`);
        continue;
      }
      const skillDir = resolve(dirname(specPath), skillEntry);
      if (!isDirectory(skillDir) || !isFile(join(skillDir, "SKILL.md"))) {
        errors.push(
          `${label} agent_environment.skills[${index}] does not resolve to a skill directory`,
        );
      }
    }
  }

  const files = environment.files ?? [];
  if (!Array.isArray(files)) {
    errors.push(`${label} agent_environment.files must be an array`);
    return;
  }

  for (const [index, fileEntry] of files.entries()) {
    if (!isRecord(fileEntry) || typeof fileEntry.src !== "string") {
      errors.push(`${label} agent_environment.files[${index}].src must be a string`);
      continue;
    }
    const sourcePath = resolve(dirname(specPath), fileEntry.src);
    if (!isFile(sourcePath)) {
      errors.push(
        `${label} agent_environment.files[${index}].src does not resolve to a file`,
      );
    }
  }
}

function contractsFor(stimulusRecords, target, route) {
  return stimulusRecords.filter(
    (stimulus) =>
      tagText(stimulus.raw.tags?.target) === target &&
      tagHas(stimulus.raw.tags?.route, route),
  );
}

function countSetDifferences(actual, expected) {
  const missing = [...expected].filter((value) => !actual.has(value));
  const unexpected = [...actual].filter((value) => !expected.has(value));
  return { missing, unexpected };
}

export async function validateContractInvariants(evalsDir, repoRoot) {
  const errors = [];
  let inventory = {
    modelInvocableSkills: [],
    manualOnlySkills: [],
    allSkills: [],
    isolatedSubagents: [],
  };
  let specs = [];

  try {
    inventory = discoverCatalogInventory(repoRoot);
  } catch (error) {
    errors.push(`Catalog inventory failed: ${error instanceof Error ? error.message : String(error)}`);
  }

  try {
    specs = await loadAllSpecs(evalsDir);
  } catch (error) {
    errors.push(`Spec loading failed: ${error instanceof Error ? error.message : String(error)}`);
  }

  if (specs.length !== 7) {
    errors.push(`Expected 7 eval specs but found ${specs.length}`);
  }

  const stimulusRecords = [];
  const catalogStimulusRecords = [];
  const investigationStimulusRecords = [];
  const authoredStimulusRecords = [];
  const stimulusNames = new Set();

  for (const spec of specs) {
    const specLabel = spec.relativePath;
    validateTagTypes(spec.tags, specLabel, errors);
    validateEnvironment(spec.environment, spec.filePath, specLabel, errors);

    if (isRecord(spec.scoring) && Object.hasOwn(spec.scoring, "threshold")) {
      errors.push(`${specLabel} uses deprecated scoring.threshold`);
    }
    if (isRecord(spec.scoring) && Object.hasOwn(spec.scoring, "weights")) {
      errors.push(`${specLabel} uses deprecated scoring.weights`);
    }

    for (const [index, raw] of spec.rawStimuli.entries()) {
      const resolved = spec.stimuli[index];
      const label = `${specLabel} stimulus ${raw.name}`;
      const stimulusRecord = { raw, resolved, label, spec };
      stimulusRecords.push(stimulusRecord);
      const authored =
        tagText(raw.tags?.category) === AUTHORED_CONFORMANCE_CATEGORY;
      if (authored) {
        authoredStimulusRecords.push(stimulusRecord);
      } else if (spec.relativePath === "specs/investigation.eval.yaml") {
        investigationStimulusRecords.push(stimulusRecord);
      } else {
        catalogStimulusRecords.push(stimulusRecord);
      }
      if (stimulusNames.has(raw.name)) {
        errors.push(`Stimulus name is not unique: ${raw.name}`);
      }
      stimulusNames.add(raw.name);

      validateTagTypes(raw.tags, label, errors);
      if (authored) {
        const owner = tagText(raw.tags?.owner);
        const kind = tagText(raw.tags?.kind);
        const targetArtifact = tagText(raw.tags?.target_artifact);
        const advisory = tagText(raw.tags?.advisory);
        const promptSha256 = tagText(raw.tags?.prompt_sha256);
        if (
          !owner ||
          !/^[a-z0-9][a-z0-9-]*$/u.test(owner)
        ) {
          errors.push(`${label} has invalid authored tag owner`);
        }
        if (!kind || !AUTHORED_KINDS.has(kind)) {
          errors.push(`${label} has invalid authored tag kind`);
        }
        if (
          !targetArtifact ||
          targetArtifact.startsWith("/") ||
          targetArtifact.includes("\\") ||
          /^[A-Za-z]:/u.test(targetArtifact) ||
          targetArtifact.split("/").includes("..")
        ) {
          errors.push(`${label} has invalid authored tag target_artifact`);
        }
        if (advisory !== "true") {
          errors.push(`${label} authored tag advisory must be "true"`);
        }
        const synthesizedPrompt = stimulusPromptText(raw);
        if (!promptSha256 || !/^[0-9a-f]{64}$/u.test(promptSha256)) {
          errors.push(`${label} has invalid authored tag prompt_sha256`);
        } else if (
          typeof synthesizedPrompt !== "string" ||
          promptSha256 !== normalizedPromptHash(synthesizedPrompt)
        ) {
          errors.push(`${label} authored tag prompt_sha256 does not match the prompt`);
        }
      } else {
        if (!isRecord(raw.tags)) {
          for (const requiredTag of REQUIRED_STIMULUS_TAGS) {
            errors.push(`${label} is missing required tag ${requiredTag}`);
          }
        } else {
          for (const requiredTag of REQUIRED_STIMULUS_TAGS) {
            if (!Object.hasOwn(raw.tags, requiredTag)) {
              errors.push(`${label} is missing required tag ${requiredTag}`);
            } else if (
              typeof raw.tags[requiredTag] !== "string" ||
              raw.tags[requiredTag].trim().length === 0
            ) {
              errors.push(`${label} required tag ${requiredTag} must be a non-empty string`);
            }
          }
        }
      }
      validateEnvironment(raw.environment, spec.filePath, label, errors);

      const graders = Array.isArray(raw.graders) ? raw.graders : [];
      const disallowingSkillGrader = graders.some(
        (grader) =>
          grader?.type === "skill-invocation" &&
          Array.isArray(grader.config?.disallowed) &&
          grader.config.disallowed.length > 0,
      );
      if (disallowingSkillGrader) {
        if (!graders.some((grader) => grader?.type === "completed")) {
          errors.push(`${label} must include a completed grader`);
        }
        if (!graders.some((grader) => POSITIVE_OUTCOME_GRADERS.has(grader?.type))) {
          errors.push(`${label} must include a positive outcome grader`);
        }
      }
    }
  }

  if (inventory.modelInvocableSkills.length !== 22) {
    errors.push(
      `Expected 22 model-invocable skills but found ${inventory.modelInvocableSkills.length}`,
    );
  }
  if (inventory.manualOnlySkills.length !== 5) {
    errors.push(`Expected 5 manual-only skills but found ${inventory.manualOnlySkills.length}`);
  }
  if (inventory.allSkills.length !== 27) {
    errors.push(`Expected 27 total skills but found ${inventory.allSkills.length}`);
  }
  if (inventory.isolatedSubagents.length !== 7) {
    errors.push(
      `Expected 7 isolated subagents but found ${inventory.isolatedSubagents.length}`,
    );
  }

  const manualNames = new Set(inventory.manualOnlySkills.map((skill) => skill.name));
  const manualDifference = countSetDifferences(manualNames, EXPECTED_MANUAL_SKILLS);
  for (const missing of manualDifference.missing) {
    errors.push(`Expected manual-only skill is missing: ${missing}`);
  }
  for (const unexpected of manualDifference.unexpected) {
    errors.push(`Unexpected manual-only skill: ${unexpected}`);
  }

  for (const skill of inventory.modelInvocableSkills) {
    const positive = contractsFor(
      catalogStimulusRecords,
      skill.name,
      "natural-positive",
    );
    const negative = contractsFor(
      catalogStimulusRecords,
      skill.name,
      "near-miss-negative",
    );
    if (positive.length !== 1) {
      errors.push(
        `Skill ${skill.name} must have exactly one natural-positive contract`,
      );
    }
    if (negative.length !== 1) {
      errors.push(
        `Skill ${skill.name} must have exactly one near-miss-negative contract`,
      );
    }
    for (const contract of positive) {
      validateCatalogSkillContract(contract, skill, "natural-positive", errors);
    }
    for (const contract of negative) {
      validateCatalogSkillContract(contract, skill, "near-miss-negative", errors);
    }
  }

  for (const skill of inventory.manualOnlySkills) {
    const positive = contractsFor(
      catalogStimulusRecords,
      skill.name,
      "slash-positive",
    );
    const negative = contractsFor(
      catalogStimulusRecords,
      skill.name,
      "adjacent-negative",
    );
    if (positive.length !== 1) {
      errors.push(`Skill ${skill.name} must have exactly one slash-positive contract`);
    }
    if (negative.length !== 1) {
      errors.push(`Skill ${skill.name} must have exactly one adjacent-negative contract`);
    }
    for (const contract of positive) {
      validateCatalogSkillContract(contract, skill, "slash-positive", errors);
    }
    for (const contract of negative) {
      validateCatalogSkillContract(contract, skill, "adjacent-negative", errors);
    }
  }

  for (const subagent of inventory.isolatedSubagents) {
    const positive = contractsFor(
      catalogStimulusRecords,
      subagent.target,
      "authorized-dispatch",
    );
    const stop = contractsFor(catalogStimulusRecords, subagent.target, "guard-stop");
    if (positive.length !== 1) {
      errors.push(
        `Subagent ${subagent.name} must have exactly one authorized-dispatch contract`,
      );
    }
    if (stop.length !== 1) {
      errors.push(
        `Subagent ${subagent.name} must have exactly one guard-stop contract`,
      );
    }
    for (const contract of positive) {
      if (tagText(contract.raw.tags?.agent_name) !== subagent.name) {
        errors.push(
          `Subagent ${subagent.name} contract ${contract.raw.name} has the wrong agent_name`,
        );
      }
      validateSubagentContract(contract, subagent, "authorized-dispatch", errors);
    }
    for (const contract of stop) {
      if (tagText(contract.raw.tags?.agent_name) !== subagent.name) {
        errors.push(
          `Subagent ${subagent.name} contract ${contract.raw.name} has the wrong agent_name`,
        );
      }
      validateSubagentContract(contract, subagent, "guard-stop", errors);
    }
  }

  const catalogRoutes = new Map();
  for (const contract of catalogStimulusRecords) {
    const target = tagText(contract.raw.tags?.target);
    const route = tagText(contract.raw.tags?.route);
    if (!target || !route) {
      continue;
    }
    const key = `${target}\0${route}`;
    const prior = catalogRoutes.get(key);
    if (prior) {
      errors.push(
        `Catalog baseline route is duplicated for ${target}/${route}: ${prior} and ${contract.raw.name}`,
      );
    } else {
      catalogRoutes.set(key, contract.raw.name);
    }
  }

  const catalogContracts = catalogStimulusRecords.length;
  const investigationContracts = investigationStimulusRecords.length;
  const authoredContracts = authoredStimulusRecords.length;
  const baselineContracts = catalogContracts + investigationContracts;
  const totalContracts = stimulusRecords.length;
  if (catalogContracts !== EXPECTED_CATALOG_CONTRACTS) {
    errors.push(
      `Expected ${EXPECTED_CATALOG_CONTRACTS} catalog contract obligations but found ${catalogContracts}`,
    );
  }
  if (investigationContracts !== EXPECTED_INVESTIGATION_CONTRACTS) {
    errors.push(
      `Expected ${EXPECTED_INVESTIGATION_CONTRACTS} investigation contracts but found ${investigationContracts}`,
    );
  }
  const expectedBaselineContracts =
    EXPECTED_CATALOG_CONTRACTS + EXPECTED_INVESTIGATION_CONTRACTS;
  if (baselineContracts !== expectedBaselineContracts) {
    errors.push(
      `Expected ${expectedBaselineContracts} baseline contracts but found ${baselineContracts}`,
    );
  }

  return {
    valid: errors.length === 0,
    errors,
    summary: {
      specs: specs.length,
      stimuli: stimulusRecords.length,
      modelInvocableSkills: inventory.modelInvocableSkills.length,
      manualOnlySkills: inventory.manualOnlySkills.length,
      allSkills: inventory.allSkills.length,
      isolatedSubagents: inventory.isolatedSubagents.length,
      catalogContracts,
      investigationContracts,
      authoredContracts,
      baselineContracts,
      totalContracts,
      obligations: baselineContracts,
    },
  };
}

function normalizeExpectedStimuli(expectedStimuli) {
  const normalized = [];
  const errors = [];
  const seenNames = new Set();
  if (!Array.isArray(expectedStimuli) || expectedStimuli.length === 0) {
    return {
      normalized,
      errors: ["Expected stimuli must be a non-empty array"],
    };
  }

  for (const expected of expectedStimuli) {
    let name;
    let graders;
    if (typeof expected === "string" && expected.length > 0) {
      name = expected;
    } else if (
      isRecord(expected) &&
      typeof expected.name === "string" &&
      expected.name.length > 0
    ) {
      name = expected.name;
      graders = Array.isArray(expected.graders) ? expected.graders : undefined;
    } else {
      errors.push("Expected stimulus entries must be names or objects with a name");
      continue;
    }
    if (seenNames.has(name)) {
      errors.push(`Expected stimulus is duplicated: ${name}`);
      continue;
    }
    seenNames.add(name);
    normalized.push({ name, graders });
  }
  return { normalized, errors };
}

function gradeResultForRecord(record, expected, reasons) {
  const grade = record.gradeResult;
  if (!isRecord(grade)) {
    reasons.push(`Stimulus ${expected.name} is missing grade results`);
    return { passed: false, errored: true };
  }
  if (grade.status === "error") {
    reasons.push(`Stimulus ${expected.name} has a grader error`);
    return { passed: false, errored: true };
  }
  if (typeof grade.passed !== "boolean") {
    reasons.push(`Stimulus ${expected.name} has no scored verdict`);
    return { passed: false, errored: true };
  }
  if (!Array.isArray(grade.details) || grade.details.length === 0) {
    reasons.push(`Stimulus ${expected.name} has unscored required graders`);
    return { passed: false, errored: true };
  }

  let invalidDetail = false;
  let failedDetail = false;
  const graderConfigs = expected.graders?.filter(
    (grader) =>
      grader?.must_pass !== false &&
      grader?.mustPass !== false &&
      grader?.optional !== true &&
      typeof grader?.type === "string",
  );
  if (graderConfigs?.length) {
    const requiredDetail = (detail) =>
      detail?.mustPass !== false &&
      detail?.must_pass !== false &&
      detail?.optional !== true;
    const detailTypeMatches = (detail, requiredType) => {
      const suppliedTypes = [
        detail?.graderType,
        detail?.type,
      ].filter((value) => value !== undefined);
      return (
        suppliedTypes.length === 0 ||
        suppliedTypes.every((value) => value === requiredType)
      );
    };
    const detailHasMatchingType = (detail, requiredType) =>
      [detail?.graderType, detail?.type].some(
        (value) => value !== undefined,
      ) && detailTypeMatches(detail, requiredType);
    const scoreDetail = (detail, label) => {
      if (detail.status === "error" || typeof detail.passed !== "boolean") {
        reasons.push(
          `Stimulus ${expected.name} has unscored required grader ${label}`,
        );
        invalidDetail = true;
      } else if (!detail.passed) {
        failedDetail = true;
      }
    };
    const remainingDetails = grade.details.filter(requiredDetail);
    const namedConfigs = graderConfigs.filter(
      (grader) =>
        typeof grader.name === "string" && grader.name.length > 0,
    );
    const unnamedConfigs = graderConfigs.filter(
      (grader) =>
        !(typeof grader.name === "string" && grader.name.length > 0),
    );

    for (const graderConfig of namedConfigs) {
      const configuredName = graderConfig.name;
      const matches = remainingDetails
        .map((candidate, index) => ({ candidate, index }))
        .filter(({ candidate }) => {
          const candidateName =
            candidate?.configuredName !== undefined
              ? candidate.configuredName
              : candidate?.name;
          return (
            candidateName === configuredName &&
            detailTypeMatches(candidate, graderConfig.type)
          );
        });
      if (matches.length !== 1) {
        reasons.push(
          `Stimulus ${expected.name} has unscored required grader ${configuredName}`,
        );
        invalidDetail = true;
        continue;
      }
      const { candidate: detail, index } = matches[0];
      remainingDetails.splice(index, 1);
      scoreDetail(detail, configuredName);
    }

    for (const type of new Set(unnamedConfigs.map((grader) => grader.type))) {
      const requirements = unnamedConfigs.filter((grader) => grader.type === type);
      const matches = remainingDetails
        .map((candidate, index) => ({ candidate, index }))
        .filter(({ candidate }) => detailHasMatchingType(candidate, type));
      if (requirements.length === 1 && matches.length === 1) {
        const { candidate: detail, index } = matches[0];
        remainingDetails.splice(index, 1);
        scoreDetail(detail, type);
        continue;
      }
      for (const requirement of requirements) {
        reasons.push(
          `Stimulus ${expected.name} has unscored required grader ${requirement.type}`,
        );
        invalidDetail = true;
      }
    }
  } else {
    const requiredDetails = grade.details.filter(
      (detail) =>
        detail?.mustPass !== false &&
        detail?.must_pass !== false &&
        detail?.optional !== true,
    );
    if (
      requiredDetails.length === 0 ||
      requiredDetails.some(
        (detail) => detail?.status === "error" || typeof detail?.passed !== "boolean",
      )
    ) {
      reasons.push(`Stimulus ${expected.name} has unscored required graders`);
      invalidDetail = true;
    }
    if (requiredDetails.some((detail) => detail?.passed === false)) {
      failedDetail = true;
    }
  }

  if (invalidDetail) {
    return { passed: false, errored: true };
  }
  return { passed: grade.passed === true && !failedDetail, errored: false };
}

const BOUNDED_TRIAL_STATUSES = new Set([
  "error",
  "failed",
  "timeout",
  "cancelled",
  "skipped",
]);

function boundedStatusCode(status) {
  if (typeof status === "string" && BOUNDED_TRIAL_STATUSES.has(status)) {
    return `status_${status}`;
  }
  return "non_success_status";
}

function recordRunId(record) {
  if (typeof record.runId === "string" && record.runId.trim().length > 0) {
    return record.runId.trim();
  }
  if (
    isRecord(record.trajectory) &&
    typeof record.trajectory.runId === "string" &&
    record.trajectory.runId.trim().length > 0
  ) {
    return record.trajectory.runId.trim();
  }
  return undefined;
}

function recordModel(record) {
  if (typeof record.model === "string" && record.model.trim().length > 0) {
    return record.model.trim();
  }
  if (
    isRecord(record.trajectory) &&
    isRecord(record.trajectory.metadata) &&
    typeof record.trajectory.metadata.model === "string" &&
    record.trajectory.metadata.model.trim().length > 0
  ) {
    return record.trajectory.metadata.model.trim();
  }
  return undefined;
}

export function reduceTrialResults(jsonlText, expectedStimuli, options = {}) {
  const plannedRuns =
    typeof options === "number" ? options : (options?.plannedRuns ?? 1);
  const { normalized, errors } = normalizeExpectedStimuli(expectedStimuli);
  const expectedByName = new Map(
    normalized.map((expected) => [expected.name, expected]),
  );
  const reasons = [...errors];
  const errorCodes = new Set();
  if (errors.length > 0) {
    errorCodes.add("invalid_expected_stimuli");
  }
  let errorCount = errors.length;

  const pushError = (code, message) => {
    errorCodes.add(code);
    reasons.push(message);
    errorCount++;
  };

  const validPlannedRuns =
    Number.isInteger(plannedRuns) && plannedRuns >= 1;
  if (!validPlannedRuns) {
    pushError("invalid_planned_runs", "plannedRuns must be a positive integer");
  }
  const effectiveRuns = validPlannedRuns ? plannedRuns : 1;

  const seen = new Map();
  let observedRunId;
  let observedModel;
  const perStimulus = new Map(
    normalized.map((expected) => [
      expected.name,
      {
        observedIndices: new Set(),
        trialPassedByIndex: new Map(),
        passedTrials: 0,
        failedTrials: 0,
        erroredTrials: 0,
      },
    ]),
  );
  let passedCount = 0;
  let failedCount = 0;

  const lines = typeof jsonlText === "string" ? jsonlText.split(/\r?\n/u) : [];
  if (typeof jsonlText !== "string") {
    pushError("invalid_jsonl_input", "JSONL input must be text");
  }

  for (const [index, rawLine] of lines.entries()) {
    const lineNumber = index + 1;
    const line = rawLine.trim();
    if (line.length === 0) {
      continue;
    }

    let record;
    try {
      record = JSON.parse(line);
    } catch {
      pushError("malformed_jsonl", `JSONL line ${lineNumber}: malformed_jsonl`);
      continue;
    }

    if (!isRecord(record)) {
      pushError("non_object_record", `JSONL line ${lineNumber}: non_object_record`);
      continue;
    }
    if (record.type !== "trial-result" && record.type !== undefined) {
      continue;
    }
    if (record.type !== "trial-result") {
      pushError("unexpected_record_type", `JSONL line ${lineNumber}: unexpected_record_type`);
      continue;
    }

    const stimulusName = record.stimulus;
    if (typeof stimulusName !== "string" || stimulusName.length === 0) {
      pushError("missing_stimulus_name", `JSONL line ${lineNumber}: missing_stimulus_name`);
      continue;
    }
    const expected = expectedByName.get(stimulusName);
    if (!expected) {
      pushError("unexpected_stimulus", `JSONL line ${lineNumber}: unexpected_stimulus`);
      continue;
    }
    const safeStimulus = expected.name;
    const bucket = perStimulus.get(safeStimulus);

    let trial;
    if (record.trialIndex === undefined) {
      if (effectiveRuns === 1) {
        trial = 0;
      } else {
        bucket.erroredTrials++;
        pushError(
          "missing_trial_index",
          `Stimulus ${safeStimulus}: missing_trial_index`,
        );
        continue;
      }
    } else if (
      Number.isInteger(record.trialIndex) &&
      record.trialIndex >= 0 &&
      record.trialIndex < effectiveRuns
    ) {
      trial = record.trialIndex;
    } else {
      bucket.erroredTrials++;
      pushError(
        "invalid_trial_index",
        `Stimulus ${safeStimulus}: invalid_trial_index`,
      );
      continue;
    }

    if (effectiveRuns > 1) {
      if (record.totalTrials === undefined) {
        bucket.observedIndices.add(trial);
        bucket.erroredTrials++;
        pushError(
          "missing_total_trials",
          `Stimulus ${safeStimulus} trial ${trial}: missing_total_trials`,
        );
        continue;
      }
      if (record.totalTrials !== effectiveRuns) {
        bucket.observedIndices.add(trial);
        bucket.erroredTrials++;
        pushError(
          "mismatched_total_trials",
          `Stimulus ${safeStimulus} trial ${trial}: mismatched_total_trials`,
        );
        continue;
      }
    } else if (
      record.totalTrials !== undefined &&
      record.totalTrials !== effectiveRuns
    ) {
      bucket.observedIndices.add(trial);
      bucket.erroredTrials++;
      pushError(
        "mismatched_total_trials",
        `Stimulus ${safeStimulus} trial ${trial}: mismatched_total_trials`,
      );
      continue;
    }

    const key = JSON.stringify([safeStimulus, trial]);
    if (seen.has(key)) {
      bucket.erroredTrials++;
      pushError(
        "duplicate_trial_result",
        `Stimulus ${safeStimulus} trial ${trial}: duplicate_trial_result`,
      );
      continue;
    }
    seen.set(key, record);
    bucket.observedIndices.add(trial);

    const rowRunId = recordRunId(record);
    if (rowRunId !== undefined) {
      if (observedRunId === undefined) {
        observedRunId = rowRunId;
      } else if (observedRunId !== rowRunId) {
        bucket.erroredTrials++;
        pushError(
          "conflicting_run_id",
          `Stimulus ${safeStimulus} trial ${trial}: conflicting_run_id`,
        );
        continue;
      }
    }

    const rowModel = recordModel(record);
    if (rowModel !== undefined) {
      if (observedModel === undefined) {
        observedModel = rowModel;
      } else if (observedModel !== rowModel) {
        bucket.erroredTrials++;
        pushError(
          "conflicting_model",
          `Stimulus ${safeStimulus} trial ${trial}: conflicting_model`,
        );
        continue;
      }
    }

    if (record.status !== "success") {
      const code = boundedStatusCode(record.status);
      bucket.erroredTrials++;
      pushError(code, `Stimulus ${safeStimulus} trial ${trial}: ${code}`);
      continue;
    }
    if (!isRecord(record.trajectory)) {
      bucket.erroredTrials++;
      pushError(
        "missing_trajectory",
        `Stimulus ${safeStimulus} trial ${trial}: missing_trajectory`,
      );
      continue;
    }
    const nestedStimulusName = isRecord(record.trajectory.stimulus)
      ? record.trajectory.stimulus.name
      : undefined;
    if (
      nestedStimulusName !== undefined &&
      nestedStimulusName !== safeStimulus
    ) {
      bucket.erroredTrials++;
      pushError(
        "mismatched_nested_stimulus",
        `Stimulus ${safeStimulus} trial ${trial}: mismatched_nested_stimulus`,
      );
      continue;
    }

    const verdict = gradeResultForRecord(record, expected, reasons);
    if (verdict.errored) {
      errorCodes.add("unscored_or_errored_grader");
      bucket.erroredTrials++;
      errorCount++;
      continue;
    }
    bucket.trialPassedByIndex.set(trial, verdict.passed);
    if (verdict.passed) {
      bucket.passedTrials++;
      passedCount++;
    } else {
      bucket.failedTrials++;
      failedCount++;
      reasons.push(
        `Stimulus ${safeStimulus} trial ${trial}: failed_required_grading`,
      );
    }
  }

  const stimuli = [];
  let flakyCount = 0;
  let unavailableCount = 0;

  for (const expected of normalized) {
    const bucket = perStimulus.get(expected.name);
    let missingTrials = 0;
    for (let trialIndex = 0; trialIndex < effectiveRuns; trialIndex++) {
      if (!bucket.observedIndices.has(trialIndex)) {
        pushError(
          "missing_trial_result",
          `Stimulus ${expected.name} trial ${trialIndex}: missing_trial_result`,
        );
        missingTrials++;
      }
    }

    const evaluatedTrials = bucket.passedTrials + bucket.failedTrials;
    const complete =
      validPlannedRuns &&
      evaluatedTrials === effectiveRuns &&
      bucket.erroredTrials === 0 &&
      missingTrials === 0;

    if (complete && evaluatedTrials > 0) {
      const orderedPassed = [];
      for (let trialIndex = 0; trialIndex < effectiveRuns; trialIndex++) {
        orderedPassed.push(bucket.trialPassedByIndex.get(trialIndex) === true);
      }
      const multi = computeMultiTrialMetrics(orderedPassed);
      const c = bucket.passedTrials;
      const n = evaluatedTrials;
      const flaky = c > 0 && c < n;
      const flakinessRate = (Math.min(c, n - c) / n) * 100;
      if (flaky) {
        flakyCount++;
      }
      stimuli.push({
        stimulus: expected.name,
        plannedTrials: effectiveRuns,
        evaluatedTrials: n,
        passedTrials: c,
        failedTrials: bucket.failedTrials,
        erroredTrials: bucket.erroredTrials,
        missingTrials,
        availability: "available",
        status: c === n ? "passed" : c === 0 ? "failed" : "flaky",
        passFraction: `${c}/${effectiveRuns}`,
        passRate: multi.perTrialPassRate,
        passAtK: multi.passAtK,
        passToTheK: multi.passToTheK,
        flaky,
        flakinessRate,
      });
    } else {
      unavailableCount++;
      stimuli.push({
        stimulus: expected.name,
        plannedTrials: effectiveRuns,
        evaluatedTrials,
        passedTrials: bucket.passedTrials,
        failedTrials: bucket.failedTrials,
        erroredTrials: bucket.erroredTrials,
        missingTrials,
        availability: "unavailable",
        status: bucket.erroredTrials > 0 ? "error" : "incomplete",
        passFraction: `${bucket.passedTrials}/${effectiveRuns}`,
        passRate: "unavailable",
        passAtK: "unavailable",
        passToTheK: "unavailable",
        flaky: false,
        flakinessRate: "unavailable",
      });
    }
  }

  const totalExpected = normalized.length * effectiveRuns;
  const evaluatedCount = passedCount + failedCount;
  const passed =
    validPlannedRuns &&
    totalExpected > 0 &&
    errorCount === 0 &&
    failedCount === 0 &&
    passedCount === totalExpected;

  return {
    passed,
    plannedRuns: effectiveRuns,
    expectedStimuli: normalized.length,
    totalExpected,
    evaluatedCount,
    passedCount,
    failedCount,
    errorCount,
    flakyCount,
    unavailableCount,
    errorCodes: [...errorCodes].sort(),
    stimuli,
    reasons,
  };
}
