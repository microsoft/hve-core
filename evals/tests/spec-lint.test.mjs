// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  mkdtempSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const specsDir = join(evalsDir, "specs");
const vallyBin = join(evalsDir, "node_modules", ".bin", "vally");

function lint(specPath) {
  return spawnSync(
    vallyBin,
    ["lint", "--eval-spec", specPath, "--strict"],
    {
      cwd: evalsDir,
      env: {
        ...process.env,
        VALLY_TELEMETRY_OPTOUT: "1",
      },
      encoding: "utf8",
    },
  );
}

test("all live eval specs pass strict lint", () => {
  const specPaths = readdirSync(specsDir)
    .filter((name) => !name.startsWith(".") && name.endsWith(".eval.yaml"))
    .sort()
    .map((name) => join(specsDir, name));

  assert.equal(specPaths.length, 7);
  for (const specPath of specPaths) {
    const result = lint(specPath);
    assert.equal(
      result.status,
      0,
      `${specPath} failed strict lint\n${result.stderr}`,
    );
  }
});

test("strict lint rejects invalid contract shapes", () => {
  const tempDir = mkdtempSync(join(tmpdir(), "hve-eval-spec-lint-"));
  const cases = {
    "deprecated-threshold.eval.yaml": `name: deprecated-threshold
type: capability
stimuli:
  - name: threshold-case
    prompt: Return a concise answer.
    graders:
      - type: completed
scoring:
  threshold: 0.8
`,
    "duplicate-names.eval.yaml": `name: duplicate-names
type: capability
stimuli:
  - name: duplicate-case
    prompt: Return the first answer.
    graders:
      - type: completed
  - name: duplicate-case
    prompt: Return the second answer.
    graders:
      - type: completed
`,
    "missing-skill.eval.yaml": `name: missing-skill
type: capability
agent_environment:
  skills:
    - ./skills/does-not-exist
stimuli:
  - name: missing-skill-case
    prompt: Return a concise answer.
    graders:
      - type: completed
`,
    "diff-with-scope.eval.yaml": `name: diff-with-scope
type: capability
stimuli:
  - name: diff-scope-case
    prompt: Return a concise answer.
    graders:
      - type: diff-empty
        name: diff-scoped
        scope: parent
`,
    "repo-evidence-with-scope.eval.yaml": `name: repo-evidence-with-scope
type: capability
stimuli:
  - name: repo-scope-case
    prompt: Return a concise answer.
    rubric:
      - Satisfies the rubric.
    graders:
      - type: prompt
        name: repo-scoped-judge
        scope: parent
        config:
          scoring: scale_1_5
          threshold: 0.85
          evidence:
            - source: repo
              include: ["src/**"]
`,
    "legacy-output-delivery.eval.yaml": `name: legacy-output-delivery
type: capability
stimuli:
  - name: delivery-case
    prompt: Return a concise answer.
    rubric:
      - Satisfies the rubric.
    graders:
      - type: prompt
        name: legacy-delivery-judge
        config:
          scoring: scale_1_5
          threshold: 0.85
          output_delivery: workspace
`,
  };

  try {
    for (const [name, content] of Object.entries(cases)) {
      const specPath = join(tempDir, name);
      writeFileSync(specPath, content, "utf8");
      const result = lint(specPath);
      assert.notEqual(
        result.status,
        0,
        `${name} should fail strict lint`,
      );
    }

    const boundedJudgePath = join(tempDir, "valid-bounded-judge.eval.yaml");
    writeFileSync(
      boundedJudgePath,
      `name: valid-bounded-judge
type: capability
stimuli:
  - name: bounded-judge-case
    prompt: Return a concise answer.
    rubric:
      - Satisfies the rubric.
    graders:
      - type: prompt
        name: bounded-repo-judge
        config:
          scoring: scale_1_5
          threshold: 0.85
          evidence:
            - trajectory
            - source: repo
              include: ["src/**"]
              exclude: ["**/*.snap"]
              max_files: 10
              max_file_bytes: 16000
              max_total_bytes: 64000
          evidence_read_budget:
            max_tool_calls: 12
            max_result_chars: 16000
            max_total_chars: 64000
`,
      "utf8",
    );
    const validResult = lint(boundedJudgePath);
    assert.equal(
      validResult.status,
      0,
      `valid-bounded-judge.eval.yaml failed strict lint\n${validResult.stderr}`,
    );
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
});
