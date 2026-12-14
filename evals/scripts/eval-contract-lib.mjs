// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { readFileSync, readdirSync, statSync } from "node:fs";
import { basename, dirname, join, relative, resolve, sep } from "node:path";
import { loadEvalSpec, resolveStimulus } from "@microsoft/vally";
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

const POSITIVE_OUTCOME_GRADERS = new Set([
  "output-matches",
  "output-contains",
  "file-exists",
  "file-contains",
  "file-matches",
]);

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
  const pluginDir = resolve(repoRoot, ".github", "plugins", pluginName);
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
      const stimulusRecord = { raw, resolved, label };
      stimulusRecords.push(stimulusRecord);
      if (spec.relativePath === "specs/investigation.eval.yaml") {
        investigationStimulusRecords.push(stimulusRecord);
      } else {
        catalogStimulusRecords.push(stimulusRecord);
      }
      if (stimulusNames.has(raw.name)) {
        errors.push(`Stimulus name is not unique: ${raw.name}`);
      }
      stimulusNames.add(raw.name);

      validateTagTypes(raw.tags, label, errors);
      if (!isRecord(raw.tags)) {
        for (const requiredTag of REQUIRED_STIMULUS_TAGS) {
          errors.push(`${label} is missing required tag ${requiredTag}`);
        }
      } else {
        for (const requiredTag of REQUIRED_STIMULUS_TAGS) {
          if (!Object.hasOwn(raw.tags, requiredTag)) {
            errors.push(`${label} is missing required tag ${requiredTag}`);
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

  if (inventory.modelInvocableSkills.length !== 21) {
    errors.push(
      `Expected 21 model-invocable skills but found ${inventory.modelInvocableSkills.length}`,
    );
  }
  if (inventory.manualOnlySkills.length !== 5) {
    errors.push(`Expected 5 manual-only skills but found ${inventory.manualOnlySkills.length}`);
  }
  if (inventory.allSkills.length !== 26) {
    errors.push(`Expected 26 total skills but found ${inventory.allSkills.length}`);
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
      if (typeof contract.raw.prompt === "string" &&
          contract.raw.prompt.toLowerCase().includes(`/${skill.name.toLowerCase()}`)) {
        errors.push(
          `Skill ${skill.name} natural-positive prompt contains a slash command hint`,
        );
      }
    }
  }

  for (const skill of inventory.manualOnlySkills) {
    if (
      contractsFor(
        catalogStimulusRecords,
        skill.name,
        "slash-positive",
      ).length !== 1
    ) {
      errors.push(`Skill ${skill.name} must have exactly one slash-positive contract`);
    }
    if (
      contractsFor(
        catalogStimulusRecords,
        skill.name,
        "adjacent-negative",
      ).length !== 1
    ) {
      errors.push(`Skill ${skill.name} must have exactly one adjacent-negative contract`);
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
    for (const contract of [...positive, ...stop]) {
      if (tagText(contract.raw.tags?.agent_name) !== subagent.name) {
        errors.push(
          `Subagent ${subagent.name} contract ${contract.raw.name} has the wrong agent_name`,
        );
      }
    }
  }

  const catalogContracts = catalogStimulusRecords.length;
  const investigationContracts = investigationStimulusRecords.length;
  const totalContracts = stimulusRecords.length;
  if (catalogContracts !== 66) {
    errors.push(
      `Expected 66 catalog contract obligations but found ${catalogContracts}`,
    );
  }
  if (investigationContracts !== 17) {
    errors.push(
      `Expected 17 investigation contracts but found ${investigationContracts}`,
    );
  }
  if (totalContracts !== 83) {
    errors.push(`Expected 83 total contracts but found ${totalContracts}`);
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
      totalContracts,
      obligations: catalogContracts,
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
    (grader) => grader?.must_pass !== false && typeof grader?.type === "string",
  );
  if (graderConfigs?.length) {
    for (const graderConfig of graderConfigs) {
      const detail = grade.details.find(
        (candidate) =>
          (graderConfig.name !== undefined &&
            candidate?.configuredName === graderConfig.name) ||
          candidate?.graderType === graderConfig.type,
      );
      if (!detail) {
        reasons.push(
          `Stimulus ${expected.name} has unscored required grader ${graderConfig.name ?? graderConfig.type}`,
        );
        invalidDetail = true;
        continue;
      }
      if (detail.status === "error" || typeof detail.passed !== "boolean") {
        reasons.push(
          `Stimulus ${expected.name} has unscored required grader ${graderConfig.name ?? graderConfig.type}`,
        );
        invalidDetail = true;
      } else if (!detail.passed) {
        failedDetail = true;
      }
    }
  } else {
    const requiredDetails = grade.details.filter((detail) => detail?.mustPass !== false);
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

export function reduceTrialResults(jsonlText, expectedStimuli) {
  const { normalized, errors } = normalizeExpectedStimuli(expectedStimuli);
  const expectedByName = new Map(normalized.map((expected) => [expected.name, expected]));
  const reasons = [...errors];
  const seen = new Map();
  const seenStimuli = new Set();
  let passedCount = 0;
  let failedCount = 0;
  let errorCount = errors.length;

  const lines = typeof jsonlText === "string" ? jsonlText.split(/\r?\n/u) : [];
  if (typeof jsonlText !== "string") {
    reasons.push("JSONL input must be text");
    errorCount++;
  }

  for (const [index, rawLine] of lines.entries()) {
    const line = rawLine.trim();
    if (line.length === 0) {
      continue;
    }

    let record;
    try {
      record = JSON.parse(line);
    } catch {
      reasons.push(`JSONL line ${index + 1} is malformed`);
      errorCount++;
      continue;
    }

    if (!isRecord(record)) {
      reasons.push(`JSONL line ${index + 1} is not an object`);
      errorCount++;
      continue;
    }
    if (record.type !== "trial-result" && record.type !== undefined) {
      continue;
    }
    if (record.type !== "trial-result") {
      reasons.push(`JSONL line ${index + 1} is not a trial-result record`);
      errorCount++;
      continue;
    }

    const stimulusName = record.stimulus;
    if (typeof stimulusName !== "string" || stimulusName.length === 0) {
      reasons.push(`JSONL line ${index + 1} is missing a stimulus name`);
      errorCount++;
      continue;
    }
    const expected = expectedByName.get(stimulusName);
    if (!expected) {
      reasons.push(`Unexpected stimulus result: ${stimulusName}`);
      errorCount++;
      continue;
    }

    const trial = record.trialIndex ?? 0;
    if (!Number.isInteger(trial) || trial < 0) {
      reasons.push(`Stimulus ${stimulusName} has an invalid trial index`);
      errorCount++;
      continue;
    }
    const key = JSON.stringify([stimulusName, trial]);
    if (seen.has(key)) {
      reasons.push(`Duplicate trial result for stimulus ${stimulusName} trial ${trial}`);
      errorCount++;
      continue;
    }
    seen.set(key, record);
    seenStimuli.add(stimulusName);

    if (record.status !== "success") {
      reasons.push(`Stimulus ${stimulusName} has status ${String(record.status)}`);
      errorCount++;
      continue;
    }
    if (!isRecord(record.trajectory)) {
      reasons.push(`Stimulus ${stimulusName} is missing trajectory results`);
      errorCount++;
      continue;
    }

    const verdict = gradeResultForRecord(record, expected, reasons);
    if (verdict.errored) {
      errorCount++;
      continue;
    }
    if (verdict.passed) {
      passedCount++;
    } else {
      failedCount++;
      reasons.push(`Stimulus ${stimulusName} failed required grading`);
    }
  }

  for (const expected of normalized) {
    if (!seenStimuli.has(expected.name)) {
      reasons.push(`Missing trial result for stimulus ${expected.name}`);
      errorCount++;
    }
  }

  const totalExpected = normalized.length;
  const passed =
    totalExpected > 0 &&
    errorCount === 0 &&
    failedCount === 0 &&
    passedCount === totalExpected;

  return {
    passed,
    totalExpected,
    passedCount,
    failedCount,
    errorCount,
    reasons,
  };
}
