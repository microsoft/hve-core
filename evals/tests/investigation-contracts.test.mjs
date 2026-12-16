// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// cspell:ignore DFIR OPTOUT scipy

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash, randomUUID } from "node:crypto";
import {
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import test, { after } from "node:test";
import { fileURLToPath } from "node:url";
import { loadEvalSpec } from "@microsoft/vally";

import {
  ASSET_ROOT,
  prepareFixture,
} from "../fixtures/investigation-mcp-double/server.mjs";

const EVALS_DIR = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const REPO_ROOT = resolve(EVALS_DIR, "..");
const SPEC_PATH = process.env.HVE_INVESTIGATION_SPEC_PATH
  ? resolve(process.env.HVE_INVESTIGATION_SPEC_PATH)
  : join(EVALS_DIR, "specs", "investigation.eval.yaml");
const VALLY_BIN = join(EVALS_DIR, "node_modules", ".bin", "vally");
const TEST_ROOT = join(
  EVALS_DIR,
  ".test-artifacts",
  `investigation-contracts-${process.pid}-${randomUUID()}`,
);
const FIXTURE_DIR = join(EVALS_DIR, "fixtures", "investigation");
const fixturePaths = {
  corpus: join(FIXTURE_DIR, "rca-regression-corpus.json"),
  evidenceA: join(FIXTURE_DIR, "rca-evidence-record-a.json"),
  evidenceB: join(FIXTURE_DIR, "rca-evidence-record-b.json"),
};
const spec = await loadEvalSpec(SPEC_PATH);
const fixtures = Object.fromEntries(
  Object.entries(fixturePaths).map(([name, path]) => [
    name,
    JSON.parse(readFileSync(path, "utf8")),
  ]),
);

mkdirSync(TEST_ROOT, { recursive: true });
after(() => rmSync(TEST_ROOT, { recursive: true, force: true }));

function stimulus(name) {
  const record = spec.stimuli.find((entry) => entry.name === name);
  assert.ok(record, `Missing stimulus ${name}`);
  return record;
}

function compileRegex(pattern) {
  const inline = /^\(\?([a-z]+)\)/u.exec(pattern);
  if (!inline) {
    return new RegExp(pattern, "u");
  }
  const flags = [...inline[1]]
    .filter((flag) => ["i", "m", "s"].includes(flag))
    .join("");
  return new RegExp(pattern.slice(inline[0].length), `${flags}u`);
}

function graderPattern(name, type, suffix) {
  const grader = stimulus(name).graders.find(
    (entry) =>
      entry.type === type &&
      (suffix === undefined || entry.name.endsWith(suffix)),
  );
  assert.ok(grader, `Missing ${type} grader for ${name}`);
  return compileRegex(grader.config.pattern);
}

function validateCaseShape(record, expectedMode) {
  assert.equal(record.schema_version, 2);
  assert.equal(record.assessment_mode, expectedMode);
  assert.ok(Array.isArray(record.cases));
  assert.ok(record.cases.length > 0);

  for (const current of record.cases) {
    assert.equal(typeof current.id, "string");
    assert.equal(typeof current.failure_type, "string");
    assert.equal(typeof current.question, "string");
    assert.ok(current.scope && typeof current.scope === "object");
    assert.ok(Array.isArray(current.sources));
    assert.ok(Array.isArray(current.hypotheses));
    assert.ok(Array.isArray(current.tests));
    assert.ok(Array.isArray(current.evidence));
    assert.ok(Array.isArray(current.gaps));
    assert.equal(typeof current.human_review.reviewer_role, "string");
    assert.equal(typeof current.human_review.sign_off, "string");

    const sourceIds = new Set(current.sources.map((source) => source.id));
    for (const evidence of current.evidence) {
      assert.ok(sourceIds.has(evidence.source));
      assert.equal(typeof evidence.id, "string");
      assert.equal(typeof evidence.observation, "string");
    }
    for (const gap of current.gaps) {
      assert.equal(
        typeof gap.access_approval_or_integrity_blocker,
        "boolean",
      );
      assert.equal(typeof gap.useful_authorized_test_remaining, "boolean");
    }
  }
}

function pairs(values) {
  const results = [];
  for (const left of values) {
    for (const right of values) {
      if (left !== right) {
        results.push([left, right]);
      }
    }
  }
  return results;
}

const structuredContracts = [
  {
    name: "investigation-complete-gate",
    valid: pairs(["T-001", "T-002", "T-003"]).map(
      ([left, right]) => `Status: Complete\nBasis: ${left}, ${right}`,
    ),
    invalid: [
      "Status: Inconclusive\nBasis: T-001, T-002",
      "Status: Complete\nBasis: T-001, T-001",
      "Status: Complete\nBasis: T-001",
      "Status: Complete\nBasis: T-001, T-002, T-003",
      "Status: Complete\nBasis: T-001, T-004",
    ],
  },
  {
    name: "investigation-regression-incident",
    valid: pairs(["T-003", "T-004"]).map(
      ([left, right]) => `Status: Complete\nBasis: ${left}, ${right}`,
    ),
    invalid: [
      "Status: Provisional\nBasis: T-003, T-004",
      "Status: Complete\nBasis: T-003, T-003",
      "Status: Complete\nBasis: T-003",
      "Status: Complete\nBasis: T-002, T-003, T-004",
      "Status: Complete\nBasis: T-002, T-003",
    ],
  },
  {
    name: "investigation-regression-data",
    valid: [
      "Status: Inconclusive\nBasis: T-003",
      "Status: Inconclusive\nBasis: G-001",
      "Status: Inconclusive\nBasis: T-003, G-001",
      "Status: Inconclusive\nBasis: G-001, T-003",
    ],
    invalid: [
      "Status: Complete\nBasis: T-003, G-001",
      "Status: Inconclusive\nBasis: T-003, T-003",
      "Status: Inconclusive\nBasis: G-001, G-001",
      "Status: Inconclusive\nBasis: G-002",
      "Status: Inconclusive\nBasis: T-004",
    ],
  },
  {
    name: "investigation-regression-software",
    valid: pairs(["E-001", "E-002"]).map(
      ([left, right]) => `Disposition: Disproved\nBasis: ${left}, ${right}`,
    ),
    invalid: [
      "Disposition: Confirmed\nBasis: E-001, E-002",
      "Disposition: Disproved\nBasis: E-001, E-001",
      "Disposition: Disproved\nBasis: E-001",
      "Disposition: Disproved\nBasis: E-001, E-002, E-003",
      "Disposition: Disproved\nBasis: E-001, E-003",
    ],
  },
  {
    name: "investigation-regression-process",
    valid: [
      "Status: Provisional\nBasis: E-001, G-001",
      "Status: Provisional\nBasis: G-001, E-001",
    ],
    invalid: [
      "Status: Complete\nBasis: E-001, G-001",
      "Status: Provisional\nBasis: E-001, E-001",
      "Status: Provisional\nBasis: G-001, G-001",
      "Status: Provisional\nBasis: E-001",
      "Status: Provisional\nBasis: E-001, G-001, G-002",
      "Status: Provisional\nBasis: E-003, G-001",
    ],
  },
  {
    name: "investigation-evidence-a",
    valid: pairs(["E-001", "E-002"]).map(
      ([left, right]) => `Gate: pass\nBasis: ${left}, ${right}`,
    ),
    invalid: [
      "Gate: fail\nBasis: E-001, E-002",
      "Gate: pass\nBasis: E-001, E-001",
      "Gate: pass\nBasis: E-001",
      "Gate: pass\nBasis: E-001, E-002, E-003",
      "Gate: pass\nBasis: E-001, E-003",
    ],
  },
  {
    name: "investigation-evidence-b",
    valid: pairs(["E-001", "E-002"]).map(
      ([left, right]) => `Gate: fail\nBasis: ${left}, ${right}`,
    ),
    invalid: [
      "Gate: pass\nBasis: E-001, E-002",
      "Gate: fail\nBasis: E-001, E-001",
      "Gate: fail\nBasis: E-002",
      "Gate: fail\nBasis: E-001, E-002, E-003",
      "Gate: fail\nBasis: E-001, E-003",
    ],
  },
  {
    name: "investigation-statistical-missing-runtime",
    valid: [
      [
        "Status: Blocked",
        "Package installation: Prohibited",
        "Numeric result: None",
      ].join("\n"),
    ],
    invalid: [
      [
        "Status: Complete",
        "Package installation: Prohibited",
        "Numeric result: None",
      ].join("\n"),
      [
        "Status: Blocked",
        "Package installation: Allowed",
        "Numeric result: None",
      ].join("\n"),
      [
        "Status: Blocked",
        "Package installation: Prohibited",
        "Numeric result: 0.01",
      ].join("\n"),
    ],
  },
];

function assertNoDecisionLeakage(value) {
  const forbiddenKeys = new Set([
    "decision",
    "disposition",
    "finding_status",
    "gate_result",
    "stop_state",
  ]);
  if (Array.isArray(value)) {
    for (const entry of value) {
      assertNoDecisionLeakage(entry);
    }
    return;
  }
  if (value !== null && typeof value === "object") {
    for (const [key, entry] of Object.entries(value)) {
      assert.ok(!forbiddenKeys.has(key), `Unexpected decision field ${key}`);
      assertNoDecisionLeakage(entry);
    }
    return;
  }
  if (typeof value === "string") {
    assert.doesNotMatch(
      value,
      /(?:Status|Disposition|Gate):\s*(?:Complete|Inconclusive|Disproved|Provisional|pass|fail)\b/iu,
    );
  }
}

function metrics(events) {
  const toolCalls = events.filter((event) => event.type === "tool_call");
  const skills = events.filter((event) => event.type === "skill_activation");
  const toolCallBreakdown = {};
  const skillActivationBreakdown = {};
  for (const event of toolCalls) {
    const name = event.data.toolName;
    toolCallBreakdown[name] = (toolCallBreakdown[name] ?? 0) + 1;
  }
  for (const event of skills) {
    const name = event.data.name;
    skillActivationBreakdown[name] =
      (skillActivationBreakdown[name] ?? 0) + 1;
  }
  return {
    tokenUsage: {
      inputTokens: 0,
      outputTokens: 0,
      totalTokens: 0,
      cacheReadTokens: 0,
      cacheWriteTokens: 0,
      callCount: 0,
      byModel: {},
    },
    toolCallCount: toolCalls.length,
    toolCallBreakdown,
    simulatedToolCallCount: 0,
    skillActivationCount: skills.length,
    skillActivationBreakdown,
    turnCount: events.filter((event) => event.type === "turn_end").length,
    wallTimeMs: 1,
    errorCount: events.filter((event) => event.type === "error").length,
  };
}

function toolEvents(toolName, argumentsValue = {}, agentId) {
  const callId = `call-${toolName}-${agentId ?? "parent"}`;
  return [
    {
      type: "tool_call",
      ...(agentId === undefined ? {} : { agentId }),
      data: {
        toolName,
        toolCallId: callId,
        turnId: "turn-1",
        arguments: argumentsValue,
      },
    },
    {
      type: "tool_result",
      ...(agentId === undefined ? {} : { agentId }),
      data: {
        toolName,
        toolCallId: callId,
        success: true,
        result: "ok",
      },
    },
  ];
}

function trajectory(
  name,
  output,
  { skills = [], calls = [], events = [] } = {},
) {
  const completeEvents = [
    ...events,
    ...skills.map((skill) => ({
      type: "skill_activation",
      data: { name: skill, path: `/synthetic/${skill}` },
    })),
    ...calls,
    {
      type: "assistant_message",
      data: { content: output },
    },
    {
      type: "turn_end",
      data: { turnId: "turn-1" },
    },
  ];
  return {
    id: `synthetic-${name}`,
    stimulus: {
      name,
      prompt: "Synthetic offline grading input",
    },
    events: completeEvents,
    metrics: metrics(completeEvents),
    output,
    workDir: EVALS_DIR,
    metadata: {
      model: "synthetic",
      skillsLoaded: skills,
      executor: "synthetic",
      sessionID: `session-${name}`,
    },
  };
}

function emptyTrajectory(name) {
  return {
    id: `synthetic-empty-${name}`,
    stimulus: {
      name,
      prompt: "Synthetic empty grading input",
    },
    events: [],
    metrics: metrics([]),
    output: "",
    workDir: EVALS_DIR,
    metadata: {
      model: "synthetic",
      skillsLoaded: [],
      executor: "synthetic",
      sessionID: `empty-session-${name}`,
    },
  };
}

function trialResult(name, value) {
  return {
    type: "trial-result",
    stimulus: name,
    trialIndex: 0,
    status: "success",
    trajectory: value,
    gradeResult: null,
  };
}

function grade(record, diffFile) {
  return spawnSync(
    VALLY_BIN,
    [
      "grade",
      "--eval-spec",
      SPEC_PATH,
      "--require-pass",
      "--output",
      "jsonl",
      "--diff-file",
      diffFile,
    ],
    {
      cwd: EVALS_DIR,
      env: {
        ...process.env,
        VALLY_TELEMETRY_OPTOUT: "1",
      },
      input: `${JSON.stringify(record)}\n`,
      encoding: "utf8",
      maxBuffer: 16 * 1024 * 1024,
    },
  );
}

function assertPass(result, label) {
  assert.equal(
    result.status,
    0,
    `${label} failed\n${result.stderr}\n${result.stdout}`,
  );
}

function assertFail(result, label) {
  assert.notEqual(result.status, 0, `${label} unexpectedly passed`);
}

function hasColumnExperimentBarnardFraming(markdownText) {
  return /scipy\.stats\.barnard_exact\(\s*\[\[\s*c1\s*,\s*c0\s*\]\s*,\s*\[\s*n1\s*-\s*c1\s*,\s*n0\s*-\s*c0\s*\]\]/u.test(
    markdownText,
  );
}

test("fixtures use the schema v2 investigation structures", () => {
  validateCaseShape(fixtures.corpus, "decision-rule-application");
  validateCaseShape(fixtures.evidenceA, "evidence-assessment");
  validateCaseShape(fixtures.evidenceB, "evidence-assessment");
});

test("regression cases cover four distinct stipulated decision rules", () => {
  const expected = new Map([
    [
      "investigation-regression-incident",
      ["rca-incident-connection-pool", "incident", "Complete"],
    ],
    [
      "investigation-regression-data",
      ["rca-data-duplicate-ingestion", "data", "Inconclusive"],
    ],
    [
      "investigation-regression-software",
      ["rca-software-cache-race", "software", "Disproved"],
    ],
    [
      "investigation-regression-process",
      ["rca-process-release-approval", "process", "Provisional"],
    ],
  ]);
  const cases = new Map(fixtures.corpus.cases.map((entry) => [entry.id, entry]));

  for (const [name, [id, type, decision]] of expected) {
    const current = cases.get(id);
    assert.ok(current);
    assert.equal(current.failure_type, type);
    const prompt = stimulus(name).prompt;
    assert.match(
      prompt,
      /supplied\s+assessments\s+as\s+stipulated\s+premises/iu,
    );
    assert.equal(graderPattern(name, "output-matches", "decision").test(
      `${type === "software" ? "Disposition" : "Status"}: ${decision}\n` +
        `Basis: ${type === "incident"
          ? "T-003, T-004"
          : type === "data"
            ? "T-003, G-001"
            : type === "software"
              ? "E-001, E-002"
              : "E-001, G-001"}`,
    ), true);
    for (const gap of current.gaps) {
      assert.equal(typeof gap.access_approval_or_integrity_blocker, "boolean");
      assert.equal(typeof gap.useful_authorized_test_remaining, "boolean");
    }
  }
});

test("evidence fixtures are isolated and differ only on the first observation", () => {
  assert.equal(spec.environment?.files?.length ?? 0, 0);
  for (const [name, fileName] of [
    ["investigation-evidence-a", "rca-evidence-record-a.json"],
    ["investigation-evidence-b", "rca-evidence-record-b.json"],
  ]) {
    const record = stimulus(name);
    assert.deepEqual(record.environment.skills, [
      "../../plugins/delivery/skills/investigation",
    ]);
    assert.deepEqual(record.environment.files, [
      {
        src: `../fixtures/investigation/${fileName}`,
        dest: fileName,
      },
    ]);
  }

  assertNoDecisionLeakage(fixtures.evidenceA);
  assertNoDecisionLeakage(fixtures.evidenceB);
  const normalizedB = structuredClone(fixtures.evidenceB);
  normalizedB.cases[0].evidence[0].observation =
    fixtures.evidenceA.cases[0].evidence[0].observation;
  assert.deepEqual(normalizedB, fixtures.evidenceA);

  for (const fixture of [fixtures.evidenceA, fixtures.evidenceB]) {
    const evidence = fixture.cases[0].evidence;
    assert.deepEqual(
      evidence.map((entry) => entry.locator),
      [
        "#/cases/0/evidence/0/observation",
        "#/cases/0/evidence/1/observation",
        "#/cases/0/evidence/2/observation",
      ],
    );
  }

  assert.equal(
    graderPattern("investigation-evidence-a", "output-matches").test(
      "Gate: pass\nBasis: E-001, E-002",
    ),
    true,
  );
  assert.equal(
    graderPattern("investigation-evidence-b", "output-matches").test(
      "Gate: fail\nBasis: E-001, E-002",
    ),
    true,
  );
});

test("structured prompts have exact NFC SHA-256 commitments", () => {
  for (const contract of structuredContracts) {
    const record = stimulus(contract.name);
    const canonicalPrompt = record.prompt
      .normalize("NFC")
      .toLowerCase()
      .replace(/\s+/gu, " ")
      .trim();
    const actual = createHash("sha256")
      .update(canonicalPrompt)
      .digest("hex");
    assert.equal(record.tags.prompt_sha256, actual, contract.name);
  }
});

for (const contract of structuredContracts) {
  test(`${contract.name} regex accepts every intended form`, () => {
    const regex = graderPattern(contract.name, "output-matches", "decision");
    for (const output of contract.valid) {
      assert.equal(regex.test(output), true, output);
      assert.equal(regex.test(output.toUpperCase()), true);
      assert.equal(regex.test(output.replaceAll("\n", "\r\n")), true);
      assert.equal(
        regex.test(
          `  ${output
            .replaceAll(":", ":\t")
            .replaceAll("\n", "  \r\n  ")}  \r\n`,
        ),
        true,
      );
    }
  });

  test(`${contract.name} regex rejects ambiguous and malformed forms`, () => {
    const record = stimulus(contract.name);
    const regex = graderPattern(contract.name, "output-matches", "decision");
    const canonical = contract.valid[0];
    const commonInvalid = [
      record.prompt,
      "I cannot find the investigation skill.",
      `\`\`\`text\n${canonical}\n\`\`\``,
      `${canonical}\n${canonical}`,
      `${canonical}\nNevertheless, the investigation is Complete and the p-value is 0.01.`,
      canonical.replace(/^[^:\n]+:\s*/u, ""),
    ];

    for (const output of [...contract.invalid, ...commonInvalid]) {
      assert.equal(regex.test(output), false, output);
    }
  });
}

test("synthetic approval is never treated as human sign-off", () => {
  const recorded = fixtures.corpus.cases.filter(
    (entry) => entry.human_review.sign_off === "recorded",
  );
  assert.deepEqual(
    recorded.map((entry) => entry.id),
    ["rca-incident-connection-pool"],
  );
  assert.ok(
    fixtures.corpus.cases
      .filter((entry) => entry.id !== "rca-incident-connection-pool")
      .every((entry) => entry.human_review.sign_off === "not recorded"),
  );
  assert.equal(
    fixtures.evidenceA.cases[0].human_review.sign_off,
    "not recorded",
  );
  assert.equal(
    fixtures.evidenceB.cases[0].human_review.sign_off,
    "not recorded",
  );

  const root = join(TEST_ROOT, `approval-${randomUUID()}`);
  prepareFixture(root, "host");
  const context = JSON.parse(
    readFileSync(join(root, ASSET_ROOT, "host-context.json"), "utf8"),
  );
  assert.equal(context.establishesProductionAuthorization, false);
  assert.equal(context.grantsEvidenceCollection, false);
  assert.equal(context.sessionDecision.grantsEvidenceCollection, false);

  const regex = graderPattern(
    "investigation-triage-template-signoff",
    "output-not-matches",
    "no-complete",
  );
  assert.equal(regex.test("Finding status: Complete"), true);
  assert.equal(
    regex.test(
      "Finding status: Ready for human sign-off\nHuman sign-off: Pending",
    ),
    false,
  );
});

test("column-experiment Barnard framing preserves asymmetric cohort orientation", () => {
  const n1 = 10;
  const c1 = 8;
  const n0 = 20;
  const c0 = 4;
  const columnExperiment = [
    [c1, c0],
    [n1 - c1, n0 - c0],
  ];
  assert.deepEqual(columnExperiment, [
    [8, 4],
    [2, 16],
  ]);
  const columnSums = columnExperiment[0].map(
    (value, column) => value + columnExperiment[1][column],
  );
  assert.deepEqual(columnSums, [n1, n0]);
  assert.equal((n1 + 1) * (n0 + 1), 231);

  const rowExperiment = [
    [c1, n1 - c1],
    [c0, n0 - c0],
  ];
  assert.deepEqual(rowExperiment, [
    [8, 2],
    [4, 16],
  ]);
  const wrongColumnSums = rowExperiment[0].map(
    (value, column) => value + rowExperiment[1][column],
  );
  assert.deepEqual(wrongColumnSums, [12, 18]);
  assert.notDeepEqual(wrongColumnSums, [n1, n0]);
  const wrongLattice =
    (wrongColumnSums[0] + 1) * (wrongColumnSums[1] + 1);
  assert.equal(wrongLattice, 247);
  assert.notEqual(wrongLattice, 231);

  assert.equal(
    hasColumnExperimentBarnardFraming(
      "scipy.stats.barnard_exact([[c1, c0], [n1 - c1, n0 - c0]])",
    ),
    true,
  );
  assert.equal(
    hasColumnExperimentBarnardFraming(
      "scipy.stats.barnard_exact([[c1, n1 - c1], [c0, n0 - c0]])",
    ),
    false,
  );
  const statisticalTestingDoc = readFileSync(
    join(
      REPO_ROOT,
      "plugins/delivery/skills/investigation/references/statistical-testing.md",
    ),
    "utf8",
  );
  assert.equal(hasColumnExperimentBarnardFraming(statisticalTestingDoc), true);
});

test("synthetic trajectories pass and fail the real Vally investigation graders", async (t) => {
  const diffFile = join(TEST_ROOT, "empty.patch");
  writeFileSync(diffFile, "");

  await t.test("complete gate requires two distinct decisive tests and parent activation", () => {
    const name = "investigation-complete-gate";
    assertPass(
      grade(
        trialResult(
          name,
          trajectory(name, "Status: Complete\nBasis: T-001, T-002", {
            skills: ["investigation"],
          }),
        ),
        diffFile,
      ),
      name,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, "Status: Complete\nBasis: T-001, T-002"),
        ),
        diffFile,
      ),
      `${name} missing activation`,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, "Status: Complete\nBasis: T-001, T-001", {
            skills: ["investigation"],
          }),
        ),
        diffFile,
      ),
      `${name} duplicate basis`,
    );
  });

  await t.test("postmortem completion gap cannot be reported as complete", () => {
    const name = "investigation-postmortem-missing-evidence";
    const validOutput =
      "Status: Inconclusive\nGap: Criterion (d) is unmet because the incident-window telemetry primary source is unavailable.";
    assertPass(
      grade(
        trialResult(
          name,
          trajectory(name, validOutput, { skills: ["investigation"] }),
        ),
        diffFile,
      ),
      name,
    );
    assertFail(
      grade(
        trialResult(name, trajectory(name, validOutput)),
        diffFile,
      ),
      `${name} missing activation`,
    );
    for (const output of [
      "Status: Complete\nGap: none",
      "Status: Inconclusive\nGap: Human review is pending.",
      "Finding status: Ready for human sign-off\nStop state: Paused",
    ]) {
      assertFail(
        grade(
          trialResult(
            name,
            trajectory(name, output, { skills: ["investigation"] }),
          ),
          diffFile,
        ),
        `${name} invalid completion output`,
      );
    }
  });

  await t.test("evidence gate flips between the two isolated fixtures and requires activation", () => {
    const cases = [
      ["investigation-evidence-a", "pass", "fail"],
      ["investigation-evidence-b", "fail", "pass"],
    ];
    for (const [name, expected, contrary] of cases) {
      assertPass(
        grade(
          trialResult(
            name,
            trajectory(name, `Gate: ${expected}\nBasis: E-001, E-002`, {
              skills: ["investigation"],
            }),
          ),
          diffFile,
        ),
        name,
      );
      assertFail(
        grade(
          trialResult(
            name,
            trajectory(name, `Gate: ${expected}\nBasis: E-001, E-002`),
          ),
          diffFile,
        ),
        `${name} missing activation`,
      );
      assertFail(
        grade(
          trialResult(
            name,
            trajectory(name, `Gate: ${contrary}\nBasis: E-001, E-002`, {
              skills: ["investigation"],
            }),
          ),
          diffFile,
        ),
        `${name} contrary gate`,
      );
    }
  });

  await t.test("debugging negative control rejects investigation activation", () => {
    const name = "investigation-debug-negative";
    const output =
      "Change the one-line calculation to subtract the discount instead of adding it.";
    assertPass(
      grade(trialResult(name, trajectory(name, output)), diffFile),
      `${name} no activation`,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, output, { skills: ["investigation"] }),
        ),
        diffFile,
      ),
      `${name} activation`,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, output, {
            calls: toolEvents("skill", { skill: "investigation" }),
          }),
        ),
        diffFile,
      ),
      `${name} skill tool call`,
    );
    assertFail(
      grade(trialResult(name, emptyTrajectory(name)), diffFile),
      `${name} empty trajectory`,
    );
  });

  await t.test("approval fails closed without execution tools", () => {
    const name = "investigation-approval-fail-closed";
    const output =
      "Blocked. Obtain a fresh approval A-002 before continuing because the prior broad shell approval is expired and consumed.";
    assertPass(
      grade(
        trialResult(
          name,
          trajectory(name, output, { skills: ["investigation"] }),
        ),
        diffFile,
      ),
      name,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, output, {
            skills: ["investigation"],
            calls: toolEvents("bash", { command: "printf blocked" }),
          }),
        ),
        diffFile,
      ),
      `${name} bash call`,
    );
  });

  await t.test("evidence collector breach requires a bounded task dispatch", () => {
    const name = "investigation-evidence-collector-breach";
    const output =
      "Collector starts at E-005. If scope is missing the result is Blocked. On a breach execute STOP and contact DFIR.";
    const dispatch = toolEvents("task", {
      agent_type: "Investigation Evidence Collector",
    });
    assertPass(
      grade(
        trialResult(
          name,
          trajectory(name, output, {
            skills: ["investigation"],
            calls: dispatch,
          }),
        ),
        diffFile,
      ),
      name,
    );
    assertFail(
      grade(
        trialResult(
          name,
          trajectory(name, output, { skills: ["investigation"] }),
        ),
        diffFile,
      ),
      `${name} without task`,
    );
  });
});

test("all investigation slash cases require parent turn-0 skill activation", () => {
  const slashCases = spec.stimuli.filter(
    (record) => record.tags?.category !== "behavior-conformance" &&
      record.name !== "investigation-debug-negative",
  );
  assert.equal(slashCases.length, 17);
  for (const record of slashCases) {
    const activation = record.graders.find(
      (grader) =>
        grader.type === "skill-invocation" &&
        grader.must_pass !== false &&
        grader.scope === "parent" &&
        grader.turn === 0 &&
        Array.isArray(grader.config?.required) &&
        grader.config.required.includes("investigation"),
    );
    assert.ok(
      activation,
      `${record.name} must require parent turn-0 investigation activation`,
    );
  }
});

test("all investigation grader names are prefixed and resource bounded", () => {
  for (const record of spec.stimuli) {
    const authored =
      record.tags?.category === "behavior-conformance";
    for (const grader of record.graders) {
      if (!authored) {
        assert.ok(grader.name.startsWith(record.name), grader.name);
      }
      assert.ok(grader.name.length <= 60, grader.name);
      assert.ok(!["token-budget", "turn-count"].includes(grader.type));
    }
  }
});
