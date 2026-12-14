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

  assert.equal(specPaths.length, 6);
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
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
});
