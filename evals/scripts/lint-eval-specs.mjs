// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { execFileSync } from "node:child_process";
import { readdirSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const specsDir = join(evalsDir, "specs");
const vallyBin = join(evalsDir, "node_modules", ".bin", "vally");
const specPaths = readdirSync(specsDir, { withFileTypes: true })
  .filter(
    (entry) =>
      entry.isFile() &&
      !entry.name.startsWith(".") &&
      entry.name.endsWith(".eval.yaml"),
  )
  .map((entry) => join(specsDir, entry.name))
  .sort((left, right) =>
    relative(evalsDir, left).localeCompare(relative(evalsDir, right)),
  );

let failed = false;

if (specPaths.length === 0) {
  process.stderr.write("FAIL no eval specs found under specs\n");
  process.exitCode = 1;
} else {
  for (const specPath of specPaths) {
    const displayPath = relative(evalsDir, specPath).split("\\").join("/");
    try {
      execFileSync(
        vallyBin,
        ["lint", "--eval-spec", displayPath, "--strict"],
        {
          cwd: evalsDir,
          env: {
            ...process.env,
            VALLY_TELEMETRY_OPTOUT: "1",
          },
          encoding: "utf8",
          stdio: ["ignore", "pipe", "pipe"],
        },
      );
      process.stdout.write(`PASS ${displayPath}\n`);
    } catch (error) {
      failed = true;
      process.stderr.write(`FAIL ${displayPath}\n`);
      const stderr =
        error && typeof error === "object" && typeof error.stderr === "string"
          ? error.stderr.trim()
          : "";
      if (stderr.length > 0) {
        process.stderr.write(`${stderr}\n`);
      }
    }
  }

  if (failed) {
    process.exitCode = 1;
  }
}
