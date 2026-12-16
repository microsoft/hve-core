// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import {
  cpSync,
  mkdirSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";
import { parse as parseYaml, stringify as stringifyYaml } from "yaml";
import {
  loadAllSpecs,
  reduceTrialResults,
  validateContractInvariants,
} from "../scripts/eval-contract-lib.mjs";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = resolve(evalsDir, "..");
const pilotScript = join(evalsDir, "scripts", "run-pilot.mjs");

function expected(name = "contract-case") {
  return [
    {
      name,
      graders: [
        {
          type: "completed",
          name: "contract-completed",
        },
      ],
    },
  ];
}

function trial({
  name = "contract-case",
  trialIndex = 0,
  totalTrials,
  omitTrialIndex = false,
  status = "success",
  passed = true,
  details = [
    {
      name: "contract-completed",
      configuredName: "contract-completed",
      graderType: "completed",
      passed: true,
    },
  ],
  trajectory = { output: "redacted trajectory content" },
} = {}) {
  return {
    type: "trial-result",
    stimulus: name,
    ...(omitTrialIndex ? {} : { trialIndex }),
    ...(totalTrials !== undefined ? { totalTrials } : {}),
    status,
    trajectory,
    gradeResult: {
      passed,
      details,
    },
  };
}

function jsonl(...records) {
  return `${records.map((record) => JSON.stringify(record)).join("\n")}\n`;
}

function runPilot(maxCases, specPath = "specs/hve-base.eval.yaml", extraArgs = []) {
  const env = {
    ...process.env,
    VALLY_TELEMETRY_OPTOUT: "1",
  };
  delete env.COPILOT_GITHUB_TOKEN;
  delete env.COPILOT_HOME;
  return spawnSync(
    process.execPath,
    [
      pilotScript,
      "--spec",
      specPath,
      "--max-cases",
      String(maxCases),
      ...extraArgs,
      "--dry-run",
    ],
    {
      cwd: evalsDir,
      env,
      encoding: "utf8",
    },
  );
}

test("live catalog satisfies every offline contract", async () => {
  const result = await validateContractInvariants(evalsDir, repoRoot);

  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.summary.modelInvocableSkills, 21);
  assert.equal(result.summary.manualOnlySkills, 5);
  assert.equal(result.summary.isolatedSubagents, 7);
  assert.equal(result.summary.specs, 7);
  assert.equal(result.summary.catalogContracts, 66);
  assert.equal(result.summary.investigationContracts, 18);
  assert.ok(result.summary.authoredContracts >= 0);
  assert.equal(result.summary.baselineContracts, 84);
  assert.equal(
    result.summary.totalContracts,
    result.summary.baselineContracts + result.summary.authoredContracts,
  );
  assert.deepEqual(result.errors, []);
});

test("trial reducer accepts a complete passing result", () => {
  const result = reduceTrialResults(jsonl(trial()), expected());

  assert.equal(result.passed, true);
  assert.equal(result.totalExpected, 1);
  assert.equal(result.passedCount, 1);
  assert.equal(result.failedCount, 0);
  assert.equal(result.errorCount, 0);
  assert.equal(JSON.stringify(result).includes("redacted trajectory content"), false);
});

test("trial reducer rejects failing and missing results", () => {
  const failing = reduceTrialResults(jsonl(trial({ passed: false })), expected());
  assert.equal(failing.passed, false);
  assert.equal(failing.failedCount, 1);

  const empty = reduceTrialResults("", expected());
  assert.equal(empty.passed, false);
  assert.equal(empty.errorCount, 1);
  assert.match(empty.reasons.join("\n"), /Missing trial result/u);
});

test("trial reducer rejects malformed, duplicate, and error records", () => {
  const malformed = reduceTrialResults("{not-json\n", expected());
  assert.equal(malformed.passed, false);
  assert.ok(malformed.errorCount > 0);

  const duplicate = reduceTrialResults(
    `${jsonl(trial())}${jsonl(trial())}`,
    expected(),
  );
  assert.equal(duplicate.passed, false);
  assert.match(duplicate.reasons.join("\n"), /Duplicate trial result/u);

  const errored = reduceTrialResults(
    jsonl(trial({ status: "error", trajectory: null })),
    expected(),
  );
  assert.equal(errored.passed, false);
  assert.match(errored.reasons.join("\n"), /status error/u);
});

test("trial reducer rejects an unscored required grader", () => {
  const result = reduceTrialResults(
    jsonl(trial({ details: [] })),
    expected(),
  );

  assert.equal(result.passed, false);
  assert.match(result.reasons.join("\n"), /unscored required graders/u);
});

test("trial reducer matches named graders one to one", async () => {
  const specs = await loadAllSpecs(evalsDir);
  const spec = specs.find((entry) =>
    entry.relativePath === "specs/isolated-subagents.eval.yaml",
  );
  const stimulus = spec.rawStimuli.find(
    (entry) => entry.name === "subagent-outlook-drafter-positive",
  );
  const required = stimulus.graders.filter(
    (grader) => grader.must_pass !== false,
  );
  const details = required
    .filter((grader) => grader.name !== "od-pos-no-send")
    .map((grader) => ({
      name: grader.name,
      configuredName: grader.name,
      graderType: grader.type,
      passed: true,
    }));
  const result = reduceTrialResults(
    jsonl(trial({ name: stimulus.name, details })),
    [{ name: stimulus.name, graders: stimulus.graders }],
  );

  assert.equal(result.passed, false);
  assert.match(
    result.reasons.join("\n"),
    /unscored required grader od-pos-no-send/u,
  );
});

test("trial reducer rejects a type mismatch despite a matching name", () => {
  const result = reduceTrialResults(
    jsonl(
      trial({
        details: [
          {
            name: "contract-tool-calls",
            configuredName: "contract-tool-calls",
            graderType: "completed",
            passed: true,
          },
        ],
      }),
    ),
    [
      {
        name: "contract-case",
        graders: [
          {
            type: "tool-calls",
            name: "contract-tool-calls",
          },
        ],
      },
    ],
  );

  assert.equal(result.passed, false);
  assert.match(
    result.reasons.join("\n"),
    /unscored required grader contract-tool-calls/u,
  );
});

test("trial reducer rejects a display name when configuredName conflicts", () => {
  const result = reduceTrialResults(
    jsonl(
      trial({
        details: [
          {
            name: "contract-tool-calls",
            configuredName: "different-tool-calls",
            graderType: "tool-calls",
            passed: true,
          },
        ],
      }),
    ),
    [
      {
        name: "contract-case",
        graders: [
          {
            type: "tool-calls",
            name: "contract-tool-calls",
          },
        ],
      },
    ],
  );

  assert.equal(result.passed, false);
  assert.match(
    result.reasons.join("\n"),
    /unscored required grader contract-tool-calls/u,
  );
});

test("trial reducer rejects an optional detail for an unnamed requirement", () => {
  const result = reduceTrialResults(
    jsonl(
      trial({
        details: [
          {
            graderType: "completed",
            mustPass: false,
            passed: true,
          },
        ],
      }),
    ),
    [
      {
        name: "contract-case",
        graders: [{ type: "completed" }],
      },
    ],
  );

  assert.equal(result.passed, false);
  assert.match(
    result.reasons.join("\n"),
    /unscored required grader completed/u,
  );
});

test("trial reducer matches named graders before unnamed graders", () => {
  const named = {
    type: "tool-calls",
    name: "contract-named",
  };
  const unnamed = { type: "tool-calls" };
  const details = [
    {
      name: "contract-named",
      configuredName: "contract-named",
      graderType: "tool-calls",
      passed: true,
    },
    {
      name: "unlabeled-tool-calls",
      graderType: "tool-calls",
      passed: true,
    },
  ];

  for (const graders of [
    [named, unnamed],
    [unnamed, named],
  ]) {
    const result = reduceTrialResults(
      jsonl(trial({ details })),
      [{ name: "contract-case", graders }],
    );
    assert.equal(result.passed, true, result.reasons.join("\n"));
    assert.equal(result.errorCount, 0);
  }
});

test("pilot dry-run accepts the full bounded cap range", () => {
  for (const maxCases of [1, 8]) {
    const result = runPilot(maxCases);
    assert.equal(result.status, 0, result.stderr);
    const plan = JSON.parse(result.stdout);
    assert.equal(plan.maxCases, maxCases);
    assert.equal(plan.selected.length, maxCases);
    assert.equal(plan.credentialsRequired, false);
  }
});

test("pilot dry-run defers every local investigation MCP stimulus", () => {
  const result = runPilot(8, "specs/investigation.eval.yaml");
  assert.equal(result.status, 0, result.stderr);
  const plan = JSON.parse(result.stdout);

  assert.equal(plan.selected.length, 8);
  for (const name of [
    "investigation-mcp-host",
    "investigation-mcp-decline",
    "investigation-mcp-redaction",
    "investigation-mcp-boundary",
  ]) {
    assert.ok(plan.deferred.includes(name), `${name} was not deferred`);
  }
});

test("pilot dry-run defers the Outlook positive draft", () => {
  const result = runPilot(8, "specs/isolated-subagents.eval.yaml");
  assert.equal(result.status, 0, result.stderr);
  const plan = JSON.parse(result.stdout);

  assert.equal(plan.selected.length, 8);
  assert.ok(plan.deferred.includes("subagent-outlook-drafter-positive"));
  assert.ok(!plan.selected.includes("subagent-outlook-drafter-positive"));
});

test("investigation pilot cap includes a positive activation grader", async () => {
  const result = runPilot(8, "specs/investigation.eval.yaml");
  assert.equal(result.status, 0, result.stderr);
  const plan = JSON.parse(result.stdout);
  const specs = await loadAllSpecs(evalsDir);
  const spec = specs.find((entry) =>
    entry.relativePath === "specs/investigation.eval.yaml",
  );
  const selected = spec.rawStimuli.filter((stimulus) =>
    plan.selected.includes(stimulus.name),
  );

  assert.equal(plan.selected.length, 8);
  assert.ok(
    selected.some((stimulus) =>
      stimulus.graders.some((grader) =>
        grader.must_pass !== false &&
        ["skill-invocation", "tool-calls"].includes(grader.type) &&
        Array.isArray(grader.config?.required) &&
        grader.config.required.length > 0
      )
    ),
  );
  assert.equal(
    selected.some((stimulus) =>
      stimulus.tags.cost === "local-mcp" ||
      stimulus.tags.requires === "local-mcp"
    ),
    false,
  );
});

test("pilot dry-run rejects caps outside one through eight", () => {
  for (const maxCases of [0, 9]) {
    const result = runPilot(maxCases);
    assert.notEqual(result.status, 0);
  }
});

test("pilot dry-run enforces --runs range and total trial cap of 16", () => {
  const twoRuns = runPilot(8, "specs/hve-base.eval.yaml", ["--runs", "2"]);
  assert.equal(twoRuns.status, 0, twoRuns.stderr);
  const twoPlan = JSON.parse(twoRuns.stdout);
  assert.equal(twoPlan.runs, 2);
  assert.equal(twoPlan.totalTrials, 16);
  assert.equal(twoPlan.execution.runs, 2);

  const threeRuns = runPilot(5, "specs/hve-base.eval.yaml", ["--runs", "3"]);
  assert.equal(threeRuns.status, 0, threeRuns.stderr);
  const threePlan = JSON.parse(threeRuns.stdout);
  assert.equal(threePlan.runs, 3);
  assert.equal(threePlan.totalTrials, 15);

  for (const [maxCases, runs] of [
    [8, 3],
    [6, 3],
    [4, 0],
    [4, 4],
  ]) {
    const bad = runPilot(maxCases, "specs/hve-base.eval.yaml", [
      "--runs",
      String(runs),
    ]);
    assert.notEqual(bad.status, 0, `${maxCases} x ${runs} should be rejected`);
  }
});

test("investigation pilot selection preserves the A/B evidence pair", () => {
  for (const maxCases of [7, 8]) {
    const result = runPilot(maxCases, "specs/investigation.eval.yaml");
    assert.equal(result.status, 0, result.stderr);
    const plan = JSON.parse(result.stdout);
    assert.equal(plan.selected.length, maxCases);
    assert.ok(
      plan.selected.includes("investigation-evidence-a"),
      `maxCases=${maxCases} dropped investigation-evidence-a`,
    );
    assert.ok(
      plan.selected.includes("investigation-evidence-b"),
      `maxCases=${maxCases} dropped investigation-evidence-b`,
    );
  }
});

test("multi-trial reducer computes reliability metrics and fails closed on gaps or errors", () => {
  const complete = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 2, totalTrials: 3, passed: true }),
      trial({ trialIndex: 0, totalTrials: 3, passed: true }),
      trial({ trialIndex: 1, totalTrials: 3, passed: true }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(complete.passed, true, complete.reasons.join("\n"));
  assert.equal(complete.plannedRuns, 3);
  assert.equal(complete.totalExpected, 3);
  assert.equal(complete.passedCount, 3);
  assert.equal(complete.flakyCount, 0);
  assert.equal(complete.unavailableCount, 0);
  assert.equal(complete.stimuli[0].availability, "available");
  assert.equal(complete.stimuli[0].passFraction, "3/3");
  assert.equal(complete.stimuli[0].passRate, 1);
  assert.equal(complete.stimuli[0].passAtK, 1);
  assert.equal(complete.stimuli[0].passToTheK, 1);
  assert.equal(complete.stimuli[0].flaky, false);
  assert.equal(complete.stimuli[0].flakinessRate, 0);

  const mixed = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 3, passed: true }),
      trial({ trialIndex: 1, totalTrials: 3, passed: false }),
      trial({ trialIndex: 2, totalTrials: 3, passed: true }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(mixed.passed, false);
  assert.equal(mixed.passedCount, 2);
  assert.equal(mixed.failedCount, 1);
  assert.equal(mixed.errorCount, 0);
  assert.equal(mixed.flakyCount, 1);
  assert.equal(mixed.stimuli[0].status, "flaky");
  assert.equal(mixed.stimuli[0].passFraction, "2/3");
  assert.ok(Math.abs(mixed.stimuli[0].passRate - 2 / 3) < 1e-9);
  assert.equal(mixed.stimuli[0].passAtK, 1);
  assert.ok(Math.abs(mixed.stimuli[0].passToTheK - (2 / 3) ** 3) < 1e-9);
  assert.equal(mixed.stimuli[0].flaky, true);
  assert.ok(Math.abs(mixed.stimuli[0].flakinessRate - 100 / 3) < 1e-9);

  const allFail = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 3, passed: false }),
      trial({ trialIndex: 1, totalTrials: 3, passed: false }),
      trial({ trialIndex: 2, totalTrials: 3, passed: false }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(allFail.passed, false);
  assert.equal(allFail.failedCount, 3);
  assert.equal(allFail.flakyCount, 0);
  assert.equal(allFail.stimuli[0].status, "failed");
  assert.equal(allFail.stimuli[0].passRate, 0);
  assert.equal(allFail.stimuli[0].passAtK, 0);
  assert.equal(allFail.stimuli[0].passToTheK, 0);
  assert.equal(allFail.stimuli[0].flaky, false);
  assert.equal(allFail.stimuli[0].flakinessRate, 0);

  const missingIndex = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 3, passed: true }),
      trial({ trialIndex: 2, totalTrials: 3, passed: true }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(missingIndex.passed, false);
  assert.equal(missingIndex.unavailableCount, 1);
  assert.equal(missingIndex.stimuli[0].availability, "unavailable");
  assert.equal(missingIndex.stimuli[0].passRate, "unavailable");
  assert.equal(missingIndex.stimuli[0].passAtK, "unavailable");
  assert.equal(missingIndex.stimuli[0].passToTheK, "unavailable");
  assert.equal(missingIndex.stimuli[0].flakinessRate, "unavailable");
  assert.match(missingIndex.reasons.join("\n"), /Missing trial result.*trial 1/u);

  const duplicateIndex = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 3, passed: true }),
      trial({ trialIndex: 1, totalTrials: 3, passed: true }),
      trial({ trialIndex: 1, totalTrials: 3, passed: true }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(duplicateIndex.passed, false);
  assert.match(duplicateIndex.reasons.join("\n"), /Duplicate trial result.*trial 1/u);

  const wrongTotalTrials = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 2, passed: true }),
      trial({ trialIndex: 1, totalTrials: 2, passed: true }),
      trial({ trialIndex: 2, totalTrials: 2, passed: true }),
    ),
    expected(),
    { plannedRuns: 3 },
  );
  assert.equal(wrongTotalTrials.passed, false);
  assert.match(wrongTotalTrials.reasons.join("\n"), /totalTrials 2 instead of 3/u);

  const omittedIndexMulti = reduceTrialResults(
    jsonl(trial({ omitTrialIndex: true, passed: true })),
    expected(),
    { plannedRuns: 2 },
  );
  assert.equal(omittedIndexMulti.passed, false);
  assert.match(omittedIndexMulti.reasons.join("\n"), /missing trialIndex/u);

  const omittedIndexSingle = reduceTrialResults(
    jsonl(trial({ omitTrialIndex: true, passed: true })),
    expected(),
    { plannedRuns: 1 },
  );
  assert.equal(omittedIndexSingle.passed, true);

  const outOfRangeSingle = reduceTrialResults(
    jsonl(trial({ trialIndex: 9, passed: true })),
    expected(),
    { plannedRuns: 1 },
  );
  assert.equal(outOfRangeSingle.passed, false);
  assert.match(outOfRangeSingle.reasons.join("\n"), /invalid trial index 9/u);

  const allErrored = reduceTrialResults(
    jsonl(
      trial({ trialIndex: 0, totalTrials: 2, status: "error", trajectory: null }),
      trial({ trialIndex: 1, totalTrials: 2, status: "error", trajectory: null }),
    ),
    expected(),
    { plannedRuns: 2 },
  );
  assert.equal(allErrored.passed, false);
  assert.equal(allErrored.stimuli[0].evaluatedTrials, 0);
  assert.equal(allErrored.stimuli[0].erroredTrials, 2);
  assert.equal(allErrored.stimuli[0].availability, "unavailable");
  assert.equal(allErrored.stimuli[0].passRate, "unavailable");
  assert.equal(allErrored.stimuli[0].status, "error");

  const advisoryFailed = reduceTrialResults(
    jsonl(
      trial({
        trialIndex: 0,
        passed: true,
        details: [
          {
            name: "contract-completed",
            configuredName: "contract-completed",
            graderType: "completed",
            passed: true,
          },
          {
            name: "advisory-read",
            configuredName: "advisory-read",
            graderType: "tool-calls",
            mustPass: false,
            passed: false,
          },
        ],
      }),
    ),
    [
      {
        name: "contract-case",
        graders: [
          { type: "completed", name: "contract-completed" },
          { type: "tool-calls", name: "advisory-read", must_pass: false },
        ],
      },
    ],
    { plannedRuns: 1 },
  );
  assert.equal(advisoryFailed.passed, true, advisoryFailed.reasons.join("\n"));
  assert.equal(advisoryFailed.stimuli[0].passRate, 1);
});

test("route invariant validator rejects broken skill routes and staging drift", async (t) => {
  const tempRoot = join(
    evalsDir,
    ".test-artifacts",
    `route-invariants-${process.pid}-${randomUUID()}`,
  );
  mkdirSync(tempRoot, { recursive: true });

  async function validateMutatedDelivery(caseId, mutate) {
    const caseDir = join(tempRoot, caseId);
    const suiteEvals = join(caseDir, "evals");
    const suiteSpecs = join(suiteEvals, "specs");
    mkdirSync(suiteSpecs, { recursive: true });
    cpSync(join(evalsDir, "specs"), suiteSpecs, { recursive: true });
    symlinkSync(
      join(repoRoot, "plugins"),
      join(caseDir, "plugins"),
      process.platform === "win32" ? "junction" : "dir",
    );
    symlinkSync(
      join(evalsDir, "fixtures"),
      join(suiteEvals, "fixtures"),
      process.platform === "win32" ? "junction" : "dir",
    );
    const targetPath = join(suiteSpecs, "hve-delivery.eval.yaml");
    const doc = parseYaml(readFileSync(targetPath, "utf8"));
    mutate(doc);
    writeFileSync(targetPath, stringifyYaml(doc, { lineWidth: 0 }), "utf8");
    return validateContractInvariants(suiteEvals, repoRoot);
  }

  try {
    const mutations = [
      [
        "misspelled manual command",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-investigation-positive",
          );
          item.prompt = item.prompt.replace("/investigation", "/investigations");
        },
        /canonical \/investigation/u,
      ],
      [
        "natural positive slash hint",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          item.prompt = `Use /git-workflow to ${item.prompt}`;
        },
        /slash hint or explicit instruction/u,
      ],
      [
        "natural positive explicit instruction",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          item.prompt = `Use the git-workflow skill. ${item.prompt}`;
        },
        /slash hint or explicit instruction/u,
      ],
      [
        "negative starting with slash",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-investigation-negative",
          );
          item.prompt = `/debug ${item.prompt}`;
        },
        /must not start with a slash command/u,
      ],
      [
        "missing positive invocation grader",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          item.graders = item.graders.filter(
            (g) => g.name !== "git-pos-skill",
          );
        },
        /blocking parent turn-0 skill-invocation/u,
      ],
      [
        "missing negative invocation grader",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-negative",
          );
          item.graders = item.graders.filter(
            (g) => g.type !== "skill-invocation",
          );
        },
        /blocking unscoped skill-invocation grader disallowing git-workflow/u,
      ],
      [
        "advisory-only activation grader",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          const grader = item.graders.find((g) => g.name === "git-pos-skill");
          grader.must_pass = false;
        },
        /blocking parent turn-0 skill-invocation/u,
      ],
      [
        "missing scope or turn on positive activation",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          const grader = item.graders.find((g) => g.name === "git-pos-skill");
          delete grader.scope;
          delete grader.turn;
        },
        /blocking parent turn-0 skill-invocation/u,
      ],
      [
        "narrowed competitor prohibition",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-positive",
          );
          const grader = item.graders.find(
            (g) => g.name === "git-pos-no-competitor",
          );
          grader.scope = "parent";
        },
        /disallowed prohibitions unscoped/u,
      ],
      [
        "removed target skill from staging",
        (doc) => {
          doc.agent_environment.skills = doc.agent_environment.skills.filter(
            (entry) => !entry.endsWith("/git-workflow"),
          );
        },
        /must stage target skill git-workflow/u,
      ],
      [
        "removed named competitor from staging",
        (doc) => {
          doc.agent_environment.skills = doc.agent_environment.skills.filter(
            (entry) => !entry.endsWith("/requirements"),
          );
        },
        /disallowed entry requirements is not staged/u,
      ],
      [
        "removed error-count grader",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-negative",
          );
          item.graders = item.graders.filter((g) => g.type !== "error-count");
        },
        /blocking error-count grader with max: 0/u,
      ],
      [
        "prohibition-only negative without positive outcome",
        (doc) => {
          const item = doc.stimuli.find(
            (s) => s.name === "delivery-git-workflow-negative",
          );
          item.graders = item.graders.filter(
            (g) => g.type !== "output-matches",
          );
        },
        /positive outcome grader/u,
      ],
    ];

    for (const [index, [label, mutate, expectedError]] of mutations.entries()) {
      await t.test(label, async () => {
        const result = await validateMutatedDelivery(`case-${index}`, mutate);
        assert.equal(result.valid, false, `${label} unexpectedly passed`);
        assert.match(result.errors.join("\n"), expectedError);
      });
    }
  } finally {
    rmSync(tempRoot, { recursive: true, force: true });
  }
});
