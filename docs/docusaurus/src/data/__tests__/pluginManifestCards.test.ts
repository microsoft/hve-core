// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import * as fs from "fs";
import * as path from "path";
import {
  loadPackageCards,
  resolvePluginMaturity,
  summarizePluginComponents,
} from "../pluginManifestCards";
import { labelRegistry } from "../labelRegistry";

const pluginLocatorPath = path.resolve(
  __dirname,
  "../../../../../.github/plugin/marketplace.json",
);

interface PluginManifest {
  name: string;
  description: string;
  version: string;
  [field: string]: unknown;
}

const catalog = JSON.parse(fs.readFileSync(pluginLocatorPath, "utf-8")) as {
  plugins: Array<{ name: string; source: string; version: string }>;
};
const repoRoot = path.resolve(path.dirname(pluginLocatorPath), "../..");
function readManifest(source: string): PluginManifest {
  return JSON.parse(fs.readFileSync(path.resolve(repoRoot, source, "plugin.json"), "utf-8"));
}
const manifest = readManifest(".");

function expectedContents(entry: PluginManifest) {
  return [
    { field: "agents", kind: "agents", label: "Agents", href: "/docs/reference/agents" },
    { field: "commands", kind: "prompts", label: "Prompts", href: "/docs/reference/prompts" },
    { field: "rules", kind: "instructions", label: "Instructions", href: "/docs/reference/instructions" },
    { field: "skills", kind: "skills", label: "Skills", href: "/docs/reference/skills" },
  ].flatMap(({ field, ...definition }) => {
    const value = entry[field];
    const hasEntries = typeof value === "string" || (Array.isArray(value) && value.length > 0);
    return !hasEntries ? [] : [definition];
  });
}

const packageCards = loadPackageCards(pluginLocatorPath);

describe("loadPackageCards against the canonical plugin manifest", () => {
  it("derives each package card from its own locator and plugin manifest", () => {
    expect(packageCards).toEqual(catalog.plugins.map(({ name, source }) => {
      const local = readManifest(source);
      return {
        name,
        title: path.resolve(repoRoot, source) === repoRoot ? labelRegistry.hveCore : name,
        description: local.description,
        href: `/docs/plugins/${name}`,
        maturity: name === "hve-experimentation"
          ? labelRegistry.experimental
          : labelRegistry.stable,
        contents: expectedContents(local),
      };
    }));
  });
});

describe("summarizePluginComponents", () => {
  it("summarizes non-empty component kinds in display order", () => {
    expect(summarizePluginComponents(manifest)).toEqual(expectedContents(manifest));
  });

  it("omits component kinds with no declared entries", () => {
    expect(summarizePluginComponents({
      agents: ["a.md"],
      commands: [],
      rules: null,
      skills: "skill-path",
    })).toEqual([
      { kind: "agents", label: "Agents", href: "/docs/reference/agents" },
      { kind: "skills", label: "Skills", href: "/docs/reference/skills" },
    ]);
  });
});

describe("resolvePluginMaturity", () => {
  it("maps hve-experimentation to experimental maturity", () => {
    expect(
      resolvePluginMaturity("hve-experimentation", { name: "hve-experimentation" }),
    ).toBe(labelRegistry.experimental);
  });

  it("maps plugins declaring an experimental keyword to experimental maturity", () => {
    expect(
      resolvePluginMaturity("hve-labs", { keywords: ["hve", "Experimental"] }),
    ).toBe(labelRegistry.experimental);
    expect(
      resolvePluginMaturity("hve-labs", {}, { keywords: ["experimental"] }),
    ).toBe(labelRegistry.experimental);
  });

  it("maps standard plugins to stable maturity", () => {
    expect(
      resolvePluginMaturity("hve-base", { keywords: ["hve", "rpi"] }),
    ).toBe(labelRegistry.stable);
  });
});
