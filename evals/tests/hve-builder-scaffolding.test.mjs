// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash, randomUUID } from "node:crypto";
import {
  appendFileSync,
  cpSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, relative, resolve, sep } from "node:path";
import test, { after } from "node:test";
import { fileURLToPath } from "node:url";
import { validateContractInvariants } from "../scripts/eval-contract-lib.mjs";

const EVALS_DIR = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const REPO_ROOT = resolve(EVALS_DIR, "..");
const VALLY_BIN = join(EVALS_DIR, "node_modules", ".bin", "vally");
const SCAFFOLD_DIR = join(
  REPO_ROOT,
  "plugins",
  "base",
  "skills",
  "hve-builder",
  "scripts",
  "vally",
);
const PYTHON_SCRIPT = join(SCAFFOLD_DIR, "import_corpus.py");
const POWERSHELL_SCRIPT = join(SCAFFOLD_DIR, "New-Stimulus.ps1");
const BASH_SCRIPT = join(SCAFFOLD_DIR, "new-stimulus.sh");
const TEST_ROOT = join(
  EVALS_DIR,
  ".test-artifacts",
  `hve-builder-scaffolding-${process.pid}-${randomUUID()}`,
);
const SKILL_ARTIFACT = "plugins/base/skills/hve-builder/SKILL.md";
const GRADER_TYPES = [
  "completed",
  "error-count",
  "diff-empty",
  "diff-contains",
  "diff-not-contains",
  "file-exists",
  "file-not-exists",
  "file-matches",
  "file-not-matches",
  "skill-invocation",
  "tool-calls",
  "output-contains",
  "output-not-contains",
  "output-matches",
  "output-not-matches",
  "prompt",
];

mkdirSync(TEST_ROOT, { recursive: true });
after(() => rmSync(TEST_ROOT, { recursive: true, force: true }));

function run(command, args, extraEnv = {}) {
  return spawnSync(command, args, {
    cwd: REPO_ROOT,
    env: {
      ...process.env,
      VALLY_TELEMETRY_OPTOUT: "1",
      ...extraEnv,
    },
    encoding: "utf8",
  });
}

function assertSucceeded(result, label) {
  assert.equal(
    result.status,
    0,
    `${label} failed\n${result.stdout}\n${result.stderr}`,
  );
}

function repoRelative(path) {
  return relative(REPO_ROOT, path).split(sep).join("/");
}

function lint(specPath) {
  const result = run(VALLY_BIN, [
    "lint",
    "--eval-spec",
    specPath,
    "--strict",
  ]);
  assertSucceeded(result, `strict lint for ${specPath}`);
}

function csvField(value) {
  const text = String(value);
  return `"${text.replaceAll('"', '""')}"`;
}

function writeCorpus(
  path,
  grader,
  tags = "owner=hve-builder",
  prompt = `Validate ${grader}.`,
) {
  const header = [
    "prompt",
    "kind",
    "target_artifact",
    "grader",
    "tags",
    "expected_refusal_category",
    "notes",
    "expected_path",
    "expected_value",
  ];
  const row = [
    prompt,
    "skill",
    SKILL_ARTIFACT,
    grader,
    tags,
    "",
    "integration",
    "reports/out.md",
    "(?i)validated",
  ];
  writeFileSync(
    path,
    `${header.map(csvField).join(",")}\n${row.map(csvField).join(",")}\n`,
    "utf8",
  );
}

function copyEvalSuite(label, targetSpecName = "hve-base.eval.yaml") {
  const suiteRoot = join(TEST_ROOT, label);
  const suiteEvals = join(suiteRoot, "evals");
  const suiteSpecs = join(suiteEvals, "specs");
  mkdirSync(suiteSpecs, { recursive: true });
  cpSync(join(EVALS_DIR, "specs"), suiteSpecs, { recursive: true });
  symlinkSync(
    join(REPO_ROOT, "plugins"),
    join(suiteRoot, "plugins"),
    process.platform === "win32" ? "junction" : "dir",
  );
  symlinkSync(
    join(EVALS_DIR, "fixtures"),
    join(suiteEvals, "fixtures"),
    process.platform === "win32" ? "junction" : "dir",
  );
  return {
    suiteEvals,
    suiteSpecs,
    targetSpec: join(suiteSpecs, targetSpecName),
  };
}

async function assertCompleteSuite(suiteEvals, before) {
  for (const name of readdirSync(join(suiteEvals, "specs"))
    .filter((entry) => entry.endsWith(".eval.yaml"))
    .sort()) {
    lint(join(suiteEvals, "specs", name));
  }
  const contract = await validateContractInvariants(suiteEvals, REPO_ROOT);
  assert.equal(contract.valid, true, contract.errors.join("\n"));
  assert.equal(contract.summary.catalogContracts, 66);
  assert.equal(contract.summary.investigationContracts, 18);
  assert.equal(contract.summary.baselineContracts, 84);
  assert.equal(
    contract.summary.authoredContracts,
    before.summary.authoredContracts + 1,
  );
  assert.equal(
    contract.summary.totalContracts,
    before.summary.totalContracts + 1,
  );
}

test("hve-builder scaffolders do not contain legacy plugin paths", () => {
  for (const script of [PYTHON_SCRIPT, POWERSHELL_SCRIPT, BASH_SCRIPT]) {
    assert.doesNotMatch(readFileSync(script, "utf8"), /\.github[/\\]plugins/u);
  }
});

test("Python corpus importer emits strict Vally specs for every grader", () => {
  for (const grader of GRADER_TYPES) {
    const caseRoot = join(TEST_ROOT, `python-${grader}`);
    const reportDir = join(caseRoot, "reports");
    const sourcePath = join(caseRoot, "corpus.csv");
    const specPath = join(caseRoot, "python.eval.yaml");
    mkdirSync(reportDir, { recursive: true });
    writeCorpus(sourcePath, grader);

    const result = run("python3", [
      PYTHON_SCRIPT,
      sourcePath,
      "--skip-safety",
      "--target-spec-path",
      repoRelative(specPath),
      "--report-dir",
      reportDir,
    ]);
    assertSucceeded(result, `Python scaffolder for ${grader}`);

    const patchName = readdirSync(reportDir).find((name) =>
      name.endsWith(".patch.yml"),
    );
    assert.ok(patchName, `Python scaffolder did not emit a patch for ${grader}`);
    const patch = readFileSync(join(reportDir, patchName), "utf8");
    writeFileSync(
      specPath,
      `name: python-${grader}
type: capability
defaults:
  executor: copilot-sdk
  runs: 1
  timeout: 90s
stimuli:
${patch}`,
      "utf8",
    );
    lint(specPath);
  }
});

test("PowerShell scaffolder emits strict Vally specs for every grader", (t) => {
  const probe = run("pwsh", ["--version"]);
  if (probe.status !== 0) {
    t.skip(`pwsh is unavailable: ${probe.stderr || probe.error?.message}`);
    return;
  }

  for (const grader of GRADER_TYPES) {
    const specPath = join(TEST_ROOT, `powershell-${grader}.eval.yaml`);
    const result = run("pwsh", [
      "-NoProfile",
      "-File",
      POWERSHELL_SCRIPT,
      "-ArtifactPath",
      SKILL_ARTIFACT,
      "-Kind",
      "skill",
      "-PromptText",
      `Validate PowerShell ${grader}.`,
      "-TargetSpecPath",
      repoRelative(specPath),
      "-OutputPath",
      specPath,
      "-GraderType",
      grader,
      "-Tags",
      "owner=hve-builder",
      "-ExpectedPath",
      "reports/out.md",
      "-ExpectedValue",
      "(?i)validated",
    ]);
    assertSucceeded(result, `PowerShell scaffolder for ${grader}`);
    lint(specPath);
  }
});

test("Bash scaffolder emits strict Vally specs for every grader", () => {
  for (const grader of GRADER_TYPES) {
    const specPath = join(TEST_ROOT, `bash-${grader}.eval.yaml`);
    const result = run("bash", [
      BASH_SCRIPT,
      "--artifact-path",
      SKILL_ARTIFACT,
      "--kind",
      "skill",
      "--prompt-text",
      `Validate Bash ${grader}.`,
      "--target-spec-path",
      repoRelative(specPath),
      "--output-path",
      specPath,
      "--grader-type",
      grader,
      "--tag",
      "owner=hve-builder",
      "--expected-path",
      "reports/out.md",
      "--expected-value",
      "(?i)validated",
    ]);
    assertSucceeded(result, `Bash scaffolder for ${grader}`);
    lint(specPath);
  }
});

test("Python append preserves the complete in-repo eval contract", async () => {
  const suite = copyEvalSuite("python-in-repo");
  const before = await validateContractInvariants(suite.suiteEvals, REPO_ROOT);
  assert.equal(before.valid, true, before.errors.join("\n"));
  const source = join(suite.suiteEvals, "corpus.csv");
  const reports = join(suite.suiteEvals, "reports");
  writeCorpus(source, "output-matches", "shape=workflow");
  mkdirSync(reports, { recursive: true });
  const result = run("python3", [
    PYTHON_SCRIPT,
    source,
    "--target",
    suite.targetSpec,
    "--target-spec-path",
    "evals/specs/hve-base.eval.yaml",
    "--skip-safety",
    "--report-dir",
    reports,
  ]);
  assertSucceeded(result, "Python in-repo append");
  const patchName = readdirSync(reports).find((name) =>
    name.endsWith(".patch.yml"),
  );
  assert.ok(patchName);
  appendFileSync(
    suite.targetSpec,
    readFileSync(join(reports, patchName), "utf8"),
  );
  await assertCompleteSuite(suite.suiteEvals, before);
});

test("PowerShell append preserves the complete in-repo eval contract", async (t) => {
  const probe = run("pwsh", ["--version"]);
  if (probe.status !== 0) {
    t.skip(`pwsh is unavailable: ${probe.stderr || probe.error?.message}`);
    return;
  }
  const suite = copyEvalSuite("powershell-in-repo");
  const before = await validateContractInvariants(suite.suiteEvals, REPO_ROOT);
  assert.equal(before.valid, true, before.errors.join("\n"));
  const result = run("pwsh", [
    "-NoProfile",
    "-File",
    POWERSHELL_SCRIPT,
    "-ArtifactPath",
    SKILL_ARTIFACT,
    "-Kind",
    "skill",
    "-PromptText",
    "Validate the in-repo PowerShell builder append contract.",
    "-TargetSpecPath",
    "evals/specs/hve-base.eval.yaml",
    "-OutputPath",
    suite.targetSpec,
    "-ExpectedValue",
    "(?i)validated",
  ]);
  assertSucceeded(result, "PowerShell in-repo append");
  await assertCompleteSuite(suite.suiteEvals, before);
});

test("Bash append preserves the complete in-repo eval contract", async () => {
  const suite = copyEvalSuite("bash-in-repo");
  const before = await validateContractInvariants(suite.suiteEvals, REPO_ROOT);
  assert.equal(before.valid, true, before.errors.join("\n"));
  const result = run("bash", [
    BASH_SCRIPT,
    "--artifact-path",
    SKILL_ARTIFACT,
    "--kind",
    "skill",
    "--prompt-text",
    "Validate the in-repo Bash builder append contract.",
    "--target-spec-path",
    "evals/specs/hve-base.eval.yaml",
    "--output-path",
    suite.targetSpec,
    "--expected-value",
    "(?i)validated",
  ]);
  assertSucceeded(result, "Bash in-repo append");
  await assertCompleteSuite(suite.suiteEvals, before);
});

test("Python appends after authored and investigation cases", async () => {
  const authoredSuite = copyEvalSuite("python-authored-series");
  for (const [index, prompt] of [
    "Validate the first authored builder append.",
    "Validate a second authored builder append.",
  ].entries()) {
    const before = await validateContractInvariants(
      authoredSuite.suiteEvals,
      REPO_ROOT,
    );
    assert.equal(before.valid, true, before.errors.join("\n"));
    const source = join(authoredSuite.suiteEvals, `corpus-${index}.csv`);
    const reports = join(authoredSuite.suiteEvals, `reports-${index}`);
    writeCorpus(source, "output-matches", "shape=workflow", prompt);
    mkdirSync(reports, { recursive: true });
    const result = run("python3", [
      PYTHON_SCRIPT,
      source,
      "--target",
      authoredSuite.targetSpec,
      "--target-spec-path",
      "evals/specs/hve-base.eval.yaml",
      "--skip-safety",
      "--report-dir",
      reports,
    ]);
    assertSucceeded(result, `Python authored append ${index + 1}`);
    const patchName = readdirSync(reports).find((name) =>
      name.endsWith(".patch.yml"),
    );
    assert.ok(patchName);
    appendFileSync(
      authoredSuite.targetSpec,
      readFileSync(join(reports, patchName), "utf8"),
    );
    await assertCompleteSuite(authoredSuite.suiteEvals, before);
  }

  const investigationSuite = copyEvalSuite(
    "python-investigation",
    "investigation.eval.yaml",
  );
  const beforeInvestigation = await validateContractInvariants(
    investigationSuite.suiteEvals,
    REPO_ROOT,
  );
  assert.equal(
    beforeInvestigation.valid,
    true,
    beforeInvestigation.errors.join("\n"),
  );
  const source = join(investigationSuite.suiteEvals, "corpus.csv");
  const reports = join(investigationSuite.suiteEvals, "reports");
  writeCorpus(
    source,
    "completed",
    "shape=workflow",
    "Validate an investigation behavior-conformance append.",
  );
  mkdirSync(reports, { recursive: true });
  const append = run("python3", [
    PYTHON_SCRIPT,
    source,
    "--target",
    investigationSuite.targetSpec,
    "--target-spec-path",
    "evals/specs/investigation.eval.yaml",
    "--skip-safety",
    "--report-dir",
    reports,
  ]);
  assertSucceeded(append, "Python investigation append");
  const patchName = readdirSync(reports).find((name) =>
    name.endsWith(".patch.yml"),
  );
  assert.ok(patchName);
  appendFileSync(
    investigationSuite.targetSpec,
    readFileSync(join(reports, patchName), "utf8"),
  );
  await assertCompleteSuite(
    investigationSuite.suiteEvals,
    beforeInvestigation,
  );
  const contractTests = run(
    process.execPath,
    [
      "--test",
      join(EVALS_DIR, "tests", "investigation-contracts.test.mjs"),
    ],
    {
      HVE_INVESTIGATION_SPEC_PATH: investigationSuite.targetSpec,
    },
  );
  assertSucceeded(contractTests, "Investigation contracts after authored append");
});

test("stimulus-template example appends cleanly into hve-base without duplicating baseline routes", async () => {
  const suite = copyEvalSuite("stimulus-template-append");
  const before = await validateContractInvariants(suite.suiteEvals, REPO_ROOT);
  assert.equal(before.valid, true, before.errors.join("\n"));

  const templatePath = join(
    REPO_ROOT,
    "plugins",
    "base",
    "skills",
    "hve-builder",
    "assets",
    "stimulus-template.yml",
  );
  const rawTemplate = readFileSync(templatePath, "utf8");
  const promptText =
    "Inspect src/cart.mjs for pricing calculation defects and report findings without editing files.";
  const digest = createHash("sha256")
    .update(promptText.normalize("NFC").toLowerCase().replace(/\s+/gu, " ").trim())
    .digest("hex");
  const entryBlock = rawTemplate
    .slice(rawTemplate.indexOf("  - name:"))
    .replace("<sha256-of-nfc-lowercased-collapsed-prompt>", digest);
  appendFileSync(suite.targetSpec, `\n${entryBlock}`, "utf8");
  await assertCompleteSuite(suite.suiteEvals, before);
});
