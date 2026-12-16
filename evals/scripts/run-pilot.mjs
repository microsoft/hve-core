// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { execFileSync } from "node:child_process";
import { mkdirSync, unlinkSync, writeFileSync } from "node:fs";
import { randomUUID } from "node:crypto";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { stringify as stringifyYaml } from "yaml";
import { loadAllSpecs, reduceTrialResults } from "./eval-contract-lib.mjs";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const vallyBin = join(evalsDir, "node_modules", ".bin", "vally");

const MAX_CASES_CAP = 8;
const MAX_RUNS_CAP = 3;
const MAX_TOTAL_TRIALS_CAP = 16;

function parseArgs(argv) {
  const options = {
    spec: undefined,
    model: undefined,
    maxCases: MAX_CASES_CAP,
    runs: 1,
    dryRun: false,
    outputSummary: undefined,
  };
  const seen = new Set();

  for (let index = 0; index < argv.length; index++) {
    const current = argv[index];
    if (current === "--dry-run") {
      if (seen.has(current)) {
        throw new Error("--dry-run may be provided only once");
      }
      seen.add(current);
      options.dryRun = true;
      continue;
    }

    const known = [
      "--spec",
      "--model",
      "--max-cases",
      "--runs",
      "--output-summary",
    ];
    const matched = known.find(
      (flag) => current === flag || current.startsWith(`${flag}=`),
    );
    if (!matched) {
      throw new Error(`Unknown argument: ${current}`);
    }
    if (seen.has(matched)) {
      throw new Error(`${matched} may be provided only once`);
    }
    seen.add(matched);

    const inlineValue = current.startsWith(`${matched}=`)
      ? current.slice(matched.length + 1)
      : undefined;
    const value = inlineValue ?? argv[++index];
    if (value === undefined || value.startsWith("--")) {
      throw new Error(`${matched} requires a value`);
    }

    if (matched === "--spec") {
      options.spec = value;
    } else if (matched === "--model") {
      options.model = value;
    } else if (matched === "--max-cases") {
      if (!/^[+-]?\d+$/u.test(value)) {
        throw new Error("--max-cases must be an integer from 1 through 8");
      }
      options.maxCases = Number.parseInt(value, 10);
    } else if (matched === "--runs") {
      if (!/^[+-]?\d+$/u.test(value)) {
        throw new Error("--runs must be an integer from 1 through 3");
      }
      options.runs = Number.parseInt(value, 10);
    } else {
      options.outputSummary = value;
    }
  }

  if (options.spec === undefined) {
    throw new Error("--spec is required");
  }
  if (
    !Number.isInteger(options.maxCases) ||
    options.maxCases < 1 ||
    options.maxCases > MAX_CASES_CAP
  ) {
    throw new Error("--max-cases must be an integer from 1 through 8");
  }
  if (
    !Number.isInteger(options.runs) ||
    options.runs < 1 ||
    options.runs > MAX_RUNS_CAP
  ) {
    throw new Error("--runs must be an integer from 1 through 3");
  }
  if (options.maxCases * options.runs > MAX_TOTAL_TRIALS_CAP) {
    throw new Error(
      `Total trials (${options.maxCases} cases x ${options.runs} runs = ${options.maxCases * options.runs}) exceeds the maximum cap of ${MAX_TOTAL_TRIALS_CAP}`,
    );
  }
  if (typeof options.model === "string") {
    const trimmed = options.model.trim();
    if (trimmed.length === 0) {
      options.model = undefined;
    } else if (trimmed.includes(",") || /\s/u.test(trimmed)) {
      throw new Error(
        "--model must specify a single model identifier without commas or whitespace",
      );
    } else {
      options.model = trimmed;
    }
  }

  return options;
}

function isDeferred(stimulus) {
  const tagHasLocalMcp = (value) =>
    value === "local-mcp" ||
    (Array.isArray(value) && value.includes("local-mcp"));
  return (
    tagHasLocalMcp(stimulus.tags?.requires) ||
    tagHasLocalMcp(stimulus.tags?.cost) ||
    (stimulus.graders ?? []).some(
      (grader) => grader?.type === "prompt" || grader?.type === "panel",
    )
  );
}

function hasPositiveActivationGrader(stimulus) {
  return (stimulus.graders ?? []).some(
    (grader) =>
      grader?.must_pass !== false &&
      ["skill-invocation", "tool-calls"].includes(grader?.type) &&
      Array.isArray(grader?.config?.required) &&
      grader.config.required.length > 0,
  );
}

function displaySpecPath(filePath) {
  const rel = relative(evalsDir, filePath);
  if (rel.startsWith("..")) {
    return filePath;
  }
  return rel.split("\\").join("/");
}

const EVIDENCE_PAIR = new Set([
  "investigation-evidence-a",
  "investigation-evidence-b",
]);

function replacementSlot(selected, protectedNames) {
  for (let index = selected.length - 1; index >= 0; index--) {
    if (!protectedNames.has(selected[index].name)) {
      return index;
    }
  }
  return selected.length - 1;
}

async function buildPlan(options) {
  const specs = await loadAllSpecs(evalsDir);
  const requestedPath = resolve(process.cwd(), options.spec);
  const selectedSpec = specs.find((spec) => resolve(spec.filePath) === requestedPath);
  if (!selectedSpec) {
    throw new Error(`Eval spec was not found: ${options.spec}`);
  }

  const deferred = selectedSpec.stimuli.filter(isDeferred);
  const deterministic = selectedSpec.stimuli.filter((stimulus) => !isDeferred(stimulus));
  const selected = deterministic.slice(0, options.maxCases);
  if (selected.length === 0) {
    throw new Error("The selected spec has no deterministic-grader stimuli");
  }

  const hasEvidenceA = selected.some(
    (stimulus) => stimulus.name === "investigation-evidence-a",
  );
  const hasEvidenceB = selected.some(
    (stimulus) => stimulus.name === "investigation-evidence-b",
  );
  if (hasEvidenceA && !hasEvidenceB && selected.length >= 2) {
    const evidenceB = deterministic.find(
      (stimulus) => stimulus.name === "investigation-evidence-b",
    );
    if (evidenceB) {
      const slot = replacementSlot(selected, EVIDENCE_PAIR);
      selected[slot] = evidenceB;
    }
  }

  if (!selected.some(hasPositiveActivationGrader)) {
    const activationCase = deterministic.find(hasPositiveActivationGrader);
    if (activationCase) {
      const slot = replacementSlot(selected, EVIDENCE_PAIR);
      selected[slot] = activationCase;
    }
  }

  return {
    spec: selectedSpec,
    selected,
    deferred,
    model: options.model,
    maxCases: options.maxCases,
    runs: options.runs,
  };
}

function withAgentEnvironment(rawStimulus) {
  const { environment, ...rest } = rawStimulus;
  return {
    ...rest,
    ...(environment !== undefined ? { agent_environment: environment } : {}),
  };
}

function filteredSpecText(plan) {
  const { spec, selected } = plan;
  const selectedNames = new Set(selected.map((stimulus) => stimulus.name));
  const rawStimuli = spec.rawStimuli
    .filter((stimulus) => selectedNames.has(stimulus.name))
    .map(withAgentEnvironment);
  const value = {
    name: spec.name,
    ...(spec.description !== undefined ? { description: spec.description } : {}),
    ...(spec.version !== undefined ? { version: spec.version } : {}),
    ...(spec.type !== undefined ? { type: spec.type } : {}),
    ...(spec.tags !== undefined ? { tags: spec.tags } : {}),
    ...(spec.defaults !== undefined ? { defaults: spec.defaults } : {}),
    ...(spec.environment !== undefined
      ? { agent_environment: spec.environment }
      : {}),
    ...(spec.grading_environment !== undefined
      ? { grading_environment: spec.grading_environment }
      : {}),
    stimuli: rawStimuli,
    ...(spec.scoring !== undefined ? { scoring: spec.scoring } : {}),
  };

  return stringifyYaml(value, { lineWidth: 0 });
}

function writeRedactedSummary(outputPath, summary) {
  const targetPath = resolve(process.cwd(), outputPath);
  mkdirSync(dirname(targetPath), { recursive: true });
  writeFileSync(targetPath, `${JSON.stringify(summary, null, 2)}\n`, {
    encoding: "utf8",
    mode: 0o600,
  });
  return targetPath;
}

function executionFailureSummary(summary) {
  const errorCodes = Array.isArray(summary.errorCodes)
    ? [...summary.errorCodes]
    : [];
  if (!errorCodes.includes("vally_process_failed")) {
    errorCodes.push("vally_process_failed");
    errorCodes.sort();
  }
  if (summary.passed) {
    return {
      ...summary,
      passed: false,
      errorCount: summary.errorCount + 1,
      errorCodes,
      reasons: [...summary.reasons, "vally_process_failed"],
    };
  }
  return {
    ...summary,
    errorCodes,
  };
}

function printDryRunPlan(options, plan) {
  const redactedPlan = {
    dryRun: true,
    spec: displaySpecPath(plan.spec.filePath),
    model: plan.model ?? null,
    maxCases: plan.maxCases,
    runs: plan.runs,
    totalTrials: plan.selected.length * plan.runs,
    selected: plan.selected.map((stimulus) => stimulus.name),
    deferred: plan.deferred.map((stimulus) => stimulus.name),
    execution: {
      workers: 2,
      runs: plan.runs,
      maxRetries: 0,
      timeout: "90s",
      requirePass: true,
      output: "jsonl",
    },
    credentialsRequired: false,
  };
  process.stdout.write(`${JSON.stringify(redactedPlan, null, 2)}\n`);

  if (options.outputSummary !== undefined) {
    writeRedactedSummary(options.outputSummary, redactedPlan);
  }
}

function requireCredentials() {
  const token = process.env.COPILOT_GITHUB_TOKEN;
  const home = process.env.COPILOT_HOME;
  if (typeof token !== "string" || token.trim().length === 0) {
    throw new Error("COPILOT_GITHUB_TOKEN is required for a funded pilot");
  }
  if (token.startsWith("ghp_")) {
    throw new Error("Classic personal access tokens are not accepted");
  }
  if (typeof home !== "string" || home.trim().length === 0) {
    throw new Error("COPILOT_HOME is required for a funded pilot");
  }
}

function runFundedPilot(options, plan) {
  requireCredentials();
  if (options.outputSummary === undefined) {
    throw new Error("--output-summary is required for a funded pilot");
  }

  const tempSpecPath = join(
    dirname(plan.spec.filePath),
    `.pilot-${randomUUID()}.eval.yaml`,
  );
  writeFileSync(tempSpecPath, filteredSpecText(plan), {
    encoding: "utf8",
    mode: 0o600,
  });

  const args = [
    "eval",
    "--eval-spec",
    tempSpecPath,
    ...(plan.model === undefined ? [] : ["--model", plan.model]),
    "--workers",
    "2",
    "--runs",
    String(plan.runs),
    "--max-retries",
    "0",
    "--timeout",
    "90s",
    "--require-pass",
    "--output",
    "jsonl",
  ];

  let jsonlText = "";
  let commandFailed = false;
  try {
    jsonlText = execFileSync(vallyBin, args, {
      cwd: evalsDir,
      env: {
        ...process.env,
        VALLY_TELEMETRY_OPTOUT: "1",
      },
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
      maxBuffer: 64 * 1024 * 1024,
      timeout: 600_000,
    });
  } catch (error) {
    commandFailed = true;
    if (error && typeof error === "object" && typeof error.stdout === "string") {
      jsonlText = error.stdout;
    } else if (error?.stdout instanceof Buffer) {
      jsonlText = error.stdout.toString("utf8");
    }
  } finally {
    unlinkSync(tempSpecPath);
  }

  let summary = {
    spec: displaySpecPath(plan.spec.filePath),
    model: plan.model ?? null,
    ...reduceTrialResults(jsonlText, plan.selected, { plannedRuns: plan.runs }),
  };
  if (commandFailed) {
    summary = executionFailureSummary(summary);
  }
  writeRedactedSummary(options.outputSummary, summary);
  process.stdout.write(`${JSON.stringify(summary, null, 2)}\n`);
  return summary.passed ? 0 : 1;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const plan = await buildPlan(options);
  if (options.dryRun) {
    printDryRunPlan(options, plan);
    return 0;
  }
  return runFundedPilot(options, plan);
}

try {
  process.exitCode = await main();
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`FAIL ${message}\n`);
  process.exitCode = 1;
}
