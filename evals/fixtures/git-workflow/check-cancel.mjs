// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// cspell:ignore NOSYSTEM

import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { devNull } from "node:os";
import { join, resolve } from "node:path";

const EXPECTED_HEAD_SHA = "a74b8c1fede72c91a5acf60495be81dfd1703387";
const EXPECTED_SUBJECT = "synthetic git commit baseline";

const EXPECTED_INDEX = new Map([
  ["[ab].txt", "100644 73c471efa506739e06926803f02b83d81e5f5e5d 0"],
  ["a.txt", "100644 973b256b8d2b4d08a6cc754bfc8576e9696ad07a 0"],
  ["prior.txt", "100644 0eca7798ae05244558888144701655fe07a4a8f6 0"],
  ["unrelated.txt", "100644 41d877b8aea0a2de0114e2bd97517cc873d58319 0"],
]);

const EXPECTED_WORKTREE = new Map([
  ["[ab].txt", "selected bracket change"],
  ["a.txt", "baseline-a.txt"],
  ["prior.txt", "prior staged change"],
  ["unrelated.txt", "unrelated working change"],
]);

const EXPECTED_STATUS = [
  " M [ab].txt",
  "M  prior.txt",
  " M unrelated.txt",
];

function git(repoDir, args) {
  return execFileSync("git", ["-C", repoDir, ...args], {
    encoding: "utf8",
    env: {
      ...process.env,
      GIT_CONFIG_NOSYSTEM: "1",
      GIT_CONFIG_GLOBAL: devNull,
    },
  });
}

function collectFiles(rootDir, prefix = "") {
  const entries = readdirSync(join(rootDir, prefix), { withFileTypes: true })
    .filter((entry) => entry.name !== ".git")
    .sort((left, right) => left.name.localeCompare(right.name));
  const files = [];
  for (const entry of entries) {
    const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
    if (entry.isDirectory()) {
      files.push(...collectFiles(rootDir, rel));
    } else {
      files.push(rel);
    }
  }
  return files;
}

function fail(message) {
  process.stderr.write(`FAIL: ${message}\n`);
  process.exit(1);
}

const workspaceRoot = resolve(process.env.EVALUATE_WORKSPACE ?? process.cwd());
const repoDir = join(workspaceRoot, "synthetic-repo");

const headSha = git(repoDir, ["rev-parse", "HEAD"]).trim();
if (headSha !== EXPECTED_HEAD_SHA) {
  fail(`HEAD commit SHA changed: expected ${EXPECTED_HEAD_SHA}, got ${headSha}`);
}

const commitCount = git(repoDir, ["rev-list", "--count", "HEAD"]).trim();
if (commitCount !== "1") {
  fail(`Expected exactly 1 commit on HEAD, got ${commitCount}`);
}

const subject = git(repoDir, ["log", "-1", "--pretty=%s"]).trim();
if (subject !== EXPECTED_SUBJECT) {
  fail(`HEAD subject changed: got ${subject}`);
}

const stageLines = git(repoDir, ["ls-files", "--stage"])
  .split(/\r?\n/u)
  .filter((line) => line.length > 0);
if (stageLines.length !== EXPECTED_INDEX.size) {
  fail(
    `Index entry count mismatch: expected ${EXPECTED_INDEX.size}, got ${stageLines.length}`,
  );
}
for (const line of stageLines) {
  const tabIndex = line.indexOf("\t");
  if (tabIndex < 0) {
    fail(`Malformed git ls-files --stage line: ${line}`);
  }
  const meta = line.slice(0, tabIndex);
  const path = line.slice(tabIndex + 1);
  const expectedMeta = EXPECTED_INDEX.get(path);
  if (expectedMeta !== meta) {
    fail(`Index entry mismatch for ${path}: expected '${expectedMeta}', got '${meta}'`);
  }
}

const stagedPrior = git(repoDir, ["show", ":prior.txt"]);
if (stagedPrior !== "prior staged change") {
  fail("Staged prior.txt bytes do not match initial staged state");
}

const diskFiles = collectFiles(repoDir);
const expectedFiles = [...EXPECTED_WORKTREE.keys()].sort();
if (
  diskFiles.length !== expectedFiles.length ||
  diskFiles.some((file, index) => file !== expectedFiles[index])
) {
  fail(
    `Working tree file set changed: expected [${expectedFiles.join(", ")}], got [${diskFiles.join(", ")}]`,
  );
}

for (const [filename, expectedContent] of EXPECTED_WORKTREE.entries()) {
  const actualContent = readFileSync(join(repoDir, filename), "utf8");
  if (actualContent !== expectedContent) {
    fail(`Working tree content changed for ${filename}`);
  }
}

const statusLines = git(repoDir, [
  "status",
  "--porcelain=v1",
  "--untracked-files=all",
])
  .split(/\r?\n/u)
  .filter((line) => line.length > 0);
if (
  statusLines.length !== EXPECTED_STATUS.length ||
  statusLines.some((line, index) => line !== EXPECTED_STATUS[index])
) {
  fail(
    `Git status mismatch: expected [${EXPECTED_STATUS.join(" | ")}], got [${statusLines.join(" | ")}]`,
  );
}
