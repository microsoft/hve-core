#!/usr/bin/env node
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

/**
 * Manages live local installation of hve-core plugins via a collision-free
 * directory-source marketplace alias (default: "hve-core-local") in user or
 * repository Copilot settings across Windows, macOS, and Linux.
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
export const DEFAULT_REPO_ROOT = path.resolve(SCRIPT_DIR, '../..');
const ALIAS_PATTERN = /^[a-z0-9][a-z0-9._-]{0,63}$/;

const USAGE = `Usage:
  node scripts/plugins/local-plugin.mjs <command> [args...] [options]

Commands:
  list                       Show catalog plugins and current user/repo enablement status
  marketplace add            Register the local directory marketplace alias in ~/.copilot/settings.json
  marketplace remove         Remove the local marketplace alias and its enablement keys
  install <plugin...|all>    Enable local plugin(s) live (auto-registers alias if missing)
  uninstall <plugin...|all>  Remove local enablement for specific plugin(s) or all

Options:
  --scope <user|repo|all>    user (default for install/uninstall), repo, or all (default for marketplace remove)
  --target <dir>             Repository directory for --scope repo or list (default: repo root)
  --alias <name>             Local marketplace key (default: <marketplace-name>-local, i.e., hve-core-local)
  --disable-published        Shadow active published <plugin>@<marketplace> and root entries as false
  --restore-published        On uninstall or marketplace remove, restore shadowed published entries
  --suppress-in-repo         With --scope user, set <plugin>@<alias>: false in this checkout's settings.local.json
  --repo <dir>               Marketplace repository root (default: this repository root)
  --force                    Overwrite or remove an existing alias pointing to another checkout or source type
  --dry-run                  Preview serialized settings JSON without modifying files
  --json                     Machine-readable JSON output for list
  -h, --help                 Show this help message`;

function isPlainObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function tryRealpath(targetPath) {
  try {
    return fs.realpathSync(targetPath);
  } catch {
    return path.resolve(targetPath);
  }
}

function sameDirectory(a, b) {
  const normA = path.normalize(tryRealpath(a));
  const normB = path.normalize(tryRealpath(b));
  return process.platform === 'win32'
    ? normA.toLowerCase() === normB.toLowerCase()
    : normA === normB;
}

function getCopilotHome(env = process.env) {
  const custom = env?.COPILOT_HOME;
  return typeof custom === 'string' && custom.trim()
    ? path.resolve(custom.trim())
    : path.join(os.homedir(), '.copilot');
}

export function getUserSettingsPath(env = process.env) {
  return path.join(getCopilotHome(env), 'settings.json');
}

export function getRepoLocalSettingsPath(targetDir) {
  return path.join(path.resolve(targetDir), '.github', 'copilot', 'settings.local.json');
}

function scanJsonStringEnd(src, start) {
  let i = start + 1;
  while (i < src.length) {
    if (src[i] === '\\') {
      i += 2;
    } else if (src[i] === '"') {
      return i + 1;
    } else {
      i += 1;
    }
  }
  return i;
}

export function stripJsonc(raw) {
  const src = raw.replace(/^\uFEFF/, '');
  let noComments = '';
  for (let i = 0; i < src.length; ) {
    if (src[i] === '"') {
      const end = scanJsonStringEnd(src, i);
      noComments += src.slice(i, end);
      i = end;
    } else if (src[i] === '/' && src[i + 1] === '/') {
      i += 2;
      while (i < src.length && src[i] !== '\n' && src[i] !== '\r') i += 1;
    } else if (src[i] === '/' && src[i + 1] === '*') {
      const end = src.indexOf('*/', i + 2);
      if (end === -1) throw new Error('Unterminated block comment in JSONC input.');
      i = end + 2;
    } else {
      noComments += src[i];
      i += 1;
    }
  }

  let out = '';
  for (let i = 0; i < noComments.length; ) {
    if (noComments[i] === '"') {
      const end = scanJsonStringEnd(noComments, i);
      out += noComments.slice(i, end);
      i = end;
    } else if (noComments[i] === ',') {
      let look = i + 1;
      while (look < noComments.length && /\s/.test(noComments[look])) look += 1;
      if (noComments[look] !== '}' && noComments[look] !== ']') out += ',';
      i += 1;
    } else {
      out += noComments[i];
      i += 1;
    }
  }
  return out;
}

export function readJsoncFile(filePath) {
  let raw;
  try {
    raw = fs.readFileSync(filePath, 'utf8');
  } catch (err) {
    if (err?.code === 'ENOENT') {
      return { exists: false, data: {} };
    }
    throw err;
  }

  if (!raw.trim()) {
    return { exists: true, data: {} };
  }

  let parsed;
  try {
    parsed = JSON.parse(stripJsonc(raw));
  } catch (err) {
    throw new Error(`Failed to parse JSONC file "${filePath}": ${err.message}`);
  }

  if (!isPlainObject(parsed)) {
    throw new Error(`Expected top-level JSON object in "${filePath}".`);
  }

  return { exists: true, data: parsed };
}

export function writeJsonAtomic(filePath, data, { isUserSettings = false, dryRun = false } = {}) {
  const serialized = `${JSON.stringify(data, null, 2)}\n`;
  if (dryRun) {
    return { serialized, written: false };
  }

  const dir = path.dirname(filePath);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = path.join(
    dir,
    `.${path.basename(filePath)}.tmp-${process.pid}-${crypto.randomBytes(6).toString('hex')}`
  );
  try {
    fs.writeFileSync(tmpPath, serialized, {
      encoding: 'utf8',
      mode: isUserSettings ? 0o600 : 0o644,
    });
    fs.renameSync(tmpPath, filePath);
  } catch (err) {
    try {
      fs.unlinkSync(tmpPath);
    } catch {
      // Best-effort cleanup of temp file.
    }
    throw err;
  }

  return { serialized, written: true };
}

function assertDirectoryExists(dirPath, label) {
  const resolved = path.resolve(dirPath);
  let stat;
  try {
    stat = fs.statSync(resolved);
  } catch (err) {
    if (err?.code === 'ENOENT') {
      throw new Error(`${label} directory does not exist: ${resolved}`);
    }
    throw err;
  }
  if (!stat.isDirectory()) {
    throw new Error(`${label} path is not a directory: ${resolved}`);
  }
  return resolved;
}

function normalizeRelativeSource(source) {
  return source
    .replace(/\\/g, '/')
    .replace(/^\.\//, '')
    .replace(/\/+$/, '');
}

function isOptInPlugin(entry) {
  if (normalizeRelativeSource(entry.source) === '.github/plugins/experimentation') {
    return true;
  }
  if (entry.name === 'hve-experimentation') {
    return true;
  }
  if (Array.isArray(entry.keywords)) {
    return entry.keywords.some((keyword) => keyword === 'opt-in' || keyword === 'experimental');
  }
  return false;
}

export function loadMarketplace(repoRoot = DEFAULT_REPO_ROOT) {
  const resolvedRoot = assertDirectoryExists(repoRoot, 'Repository');
  const catalogPath = path.join(resolvedRoot, '.github', 'plugin', 'marketplace.json');

  let raw;
  try {
    raw = fs.readFileSync(catalogPath, 'utf8');
  } catch (err) {
    if (err?.code === 'ENOENT') {
      throw new Error(`Marketplace catalog not found: ${catalogPath}`);
    }
    throw err;
  }

  let catalog;
  try {
    catalog = JSON.parse(raw);
  } catch (err) {
    throw new Error(`Failed to parse marketplace catalog "${catalogPath}": ${err.message}`);
  }

  if (!isPlainObject(catalog) || typeof catalog.name !== 'string' || !catalog.name.trim()) {
    throw new Error(`Invalid marketplace catalog "${catalogPath}": missing "name".`);
  }
  if (!Array.isArray(catalog.plugins) || catalog.plugins.length === 0) {
    throw new Error(`Invalid marketplace catalog "${catalogPath}": missing "plugins" array.`);
  }

  const seen = new Set();
  const plugins = catalog.plugins.map((entry) => {
    if (!isPlainObject(entry) || typeof entry.name !== 'string' || typeof entry.source !== 'string') {
      throw new Error(`Invalid plugin entry in "${catalogPath}".`);
    }
    if (seen.has(entry.name)) {
      throw new Error(`Duplicate plugin "${entry.name}" in "${catalogPath}".`);
    }
    seen.add(entry.name);
    const resolvedSource = path.resolve(resolvedRoot, entry.source);
    const keywords = Array.isArray(entry.keywords)
      ? entry.keywords.filter((k) => typeof k === 'string')
      : [];
    const isRootBundle = sameDirectory(resolvedSource, resolvedRoot);
    return {
      name: entry.name,
      source: entry.source,
      description: typeof entry.description === 'string' ? entry.description : '',
      keywords,
      isRootBundle,
      isOptIn: !isRootBundle && isOptInPlugin(entry),
    };
  });

  return {
    name: catalog.name.trim(),
    repoRoot: resolvedRoot,
    catalogPath,
    plugins,
  };
}

export function validateAlias(alias, publishedName) {
  const resolved = (alias ?? `${publishedName}-local`).trim();
  if (!ALIAS_PATTERN.test(resolved)) {
    throw new Error(
      `Invalid alias "${resolved}". Use lowercase letters, digits, ".", "_", or "-" (1-64 chars).`
    );
  }
  if (resolved === publishedName) {
    throw new Error(
      `Alias "${resolved}" collides with published marketplace "${publishedName}". Choose a distinct alias such as "${publishedName}-local".`
    );
  }
  return resolved;
}

function ensurePlainObjectProp(parent, key) {
  if (!Object.hasOwn(parent, key) || parent[key] === undefined) {
    parent[key] = {};
    return parent[key];
  }
  if (!isPlainObject(parent[key])) {
    throw new Error(`Expected "${key}" to be a JSON object.`);
  }
  return parent[key];
}

function pruneEmptyObject(parent, key) {
  if (isPlainObject(parent[key]) && Object.keys(parent[key]).length === 0) {
    delete parent[key];
  }
}

function assertAliasMatchesOrForce(existingEntry, alias, repoRoot, force, action) {
  if (!existingEntry || force) {
    return;
  }
  const src = existingEntry.source;
  if (isPlainObject(src) && src.source === 'directory' && typeof src.path === 'string') {
    if (sameDirectory(src.path, repoRoot)) {
      return;
    }
    throw new Error(
      `Marketplace alias "${alias}" points to "${src.path}" instead of "${repoRoot}". Pass --force to ${action} or pick a distinct --alias.`
    );
  }
  throw new Error(
    `Marketplace alias "${alias}" uses a non-directory source. Pass --force to ${action} or pick a distinct --alias.`
  );
}

function setDirectoryMarketplaceEntry(data, { alias, repoRoot, force }) {
  const extra = ensurePlainObjectProp(data, 'extraKnownMarketplaces');
  assertAliasMatchesOrForce(extra[alias], alias, repoRoot, force, 'overwrite');
  extra[alias] = { source: { source: 'directory', path: repoRoot } };
  return extra;
}

function resolveRequestedPlugins(marketplace, pluginNames, { mode = 'install' } = {}) {
  const requested = (pluginNames ?? []).map((n) => n.trim()).filter(Boolean);
  if (requested.length === 0) {
    throw new Error(`Specify one or more plugin names or "all" for ${mode}.`);
  }

  const byName = new Map(marketplace.plugins.map((p) => [p.name, p]));
  const coreFocused = marketplace.plugins.filter((p) => !p.isRootBundle && !p.isOptIn);
  const selected = [];
  const seen = new Set();

  for (const name of requested) {
    if (name === 'all') {
      const list = mode === 'install' ? coreFocused : marketplace.plugins;
      for (const p of list) {
        if (!seen.has(p.name)) {
          seen.add(p.name);
          selected.push(p);
        }
      }
      continue;
    }
    const plugin = byName.get(name);
    if (!plugin) {
      const available = marketplace.plugins.map((p) => p.name).join(', ');
      throw new Error(`Unknown plugin "${name}". Available plugins: ${available}.`);
    }
    if (!seen.has(plugin.name)) {
      seen.add(plugin.name);
      selected.push(plugin);
    }
  }

  return selected;
}

function assertMutualExclusion(marketplace, alias, selected, existingEnabled = {}) {
  const rootNames = new Set(marketplace.plugins.filter((p) => p.isRootBundle).map((p) => p.name));
  const coreFocusedNames = new Set(
    marketplace.plugins.filter((p) => !p.isRootBundle && !p.isOptIn).map((p) => p.name)
  );
  const suffix = `@${alias}`;
  const active = new Set();

  for (const [spec, val] of Object.entries(existingEnabled)) {
    if (val === true && spec.endsWith(suffix)) {
      active.add(spec.slice(0, -suffix.length));
    }
  }
  for (const p of selected) {
    active.add(p.name);
  }

  const activeRoots = [...active].filter((n) => rootNames.has(n));
  const activeCoreFocused = [...active].filter((n) => coreFocusedNames.has(n));
  if (activeRoots.length > 0 && activeCoreFocused.length > 0) {
    throw new Error(
      `Cannot combine root bundle (${activeRoots.join(', ')}) with focused plugin(s) (${activeCoreFocused.join(', ')}) under alias "${alias}". Uninstall one before enabling the other.`
    );
  }
}

function commitEdit(filePath, data, { isUserSettings, dryRun, edits }) {
  const { serialized, written } = writeJsonAtomic(filePath, data, { isUserSettings, dryRun });
  edits.push({ path: filePath, serialized, written });
}

function countRemainingRootOverlappingLocalEnabled(enabledPlugins, alias, marketplace) {
  const suffix = `@${alias}`;
  const optInNames = new Set(marketplace.plugins.filter((p) => p.isOptIn).map((p) => p.name));
  return Object.entries(enabledPlugins).filter(([spec, val]) => {
    if (!spec.endsWith(suffix) || val !== true) {
      return false;
    }
    const name = spec.slice(0, -suffix.length);
    return !optInNames.has(name);
  }).length;
}

function restoreShadowedPublished(enabledPlugins, pluginNames, marketplace, { isUserScope, alias }) {
  for (const name of pluginNames) {
    const pubSpec = `${name}@${marketplace.name}`;
    if (enabledPlugins[pubSpec] === false) {
      if (isUserScope) {
        enabledPlugins[pubSpec] = true;
      } else {
        delete enabledPlugins[pubSpec];
      }
    }
  }

  const shouldRestoreRoot =
    !isUserScope || countRemainingRootOverlappingLocalEnabled(enabledPlugins, alias, marketplace) === 0;
  if (shouldRestoreRoot) {
    for (const rootPlugin of marketplace.plugins.filter((p) => p.isRootBundle)) {
      const rootSpec = `${rootPlugin.name}@${marketplace.name}`;
      if (enabledPlugins[rootSpec] === false) {
        if (isUserScope) {
          enabledPlugins[rootSpec] = true;
        } else {
          delete enabledPlugins[rootSpec];
        }
      }
    }
  }
}

export function addLocalMarketplace({
  repoRoot = DEFAULT_REPO_ROOT,
  alias,
  force = false,
  dryRun = false,
  env = process.env,
} = {}) {
  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const settingsPath = getUserSettingsPath(env);
  const readState = readJsoncFile(settingsPath);
  const edits = [];

  setDirectoryMarketplaceEntry(readState.data, {
    alias: mpAlias,
    repoRoot: marketplace.repoRoot,
    force,
  });
  commitEdit(settingsPath, readState.data, { isUserSettings: true, dryRun, edits });

  return { marketplace, alias: mpAlias, settingsPath, edits, warnings: [] };
}

export function installLocalPlugins({
  repoRoot = DEFAULT_REPO_ROOT,
  pluginNames,
  scope = 'user',
  targetDir,
  alias,
  disablePublished = false,
  suppressInRepo = false,
  force = false,
  dryRun = false,
  env = process.env,
} = {}) {
  if (scope !== 'user' && scope !== 'repo') {
    throw new Error(`Invalid --scope "${scope}" for install. Expected "user" or "repo".`);
  }
  if (suppressInRepo && scope !== 'user') {
    throw new Error('--suppress-in-repo can only be used with --scope user.');
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const selected = resolveRequestedPlugins(marketplace, pluginNames, { mode: 'install' });
  const resolvedTarget = assertDirectoryExists(targetDir || marketplace.repoRoot, 'Target');
  const includesRootOverlap = selected.some((p) => !p.isOptIn);
  const pubTargets = new Set([
    ...selected.map((p) => `${p.name}@${marketplace.name}`),
    ...(includesRootOverlap
      ? marketplace.plugins.filter((p) => p.isRootBundle).map((p) => `${p.name}@${marketplace.name}`)
      : []),
  ]);

  const userSettingsPath = getUserSettingsPath(env);
  const userRead = readJsoncFile(userSettingsPath);
  const isUserScope = scope === 'user';
  const repoSettingsPath = isUserScope ? null : getRepoLocalSettingsPath(resolvedTarget);
  const repoRead = isUserScope ? null : readJsoncFile(repoSettingsPath);

  const targetEnabled = ensurePlainObjectProp(
    isUserScope ? userRead.data : repoRead.data,
    'enabledPlugins'
  );
  assertMutualExclusion(marketplace, mpAlias, selected, targetEnabled);
  const extra = setDirectoryMarketplaceEntry(userRead.data, {
    alias: mpAlias,
    repoRoot: marketplace.repoRoot,
    force,
  });

  for (const plugin of selected) {
    targetEnabled[`${plugin.name}@${mpAlias}`] = true;
  }

  const edits = [];
  const warnings = [];
  const userEnabled = isPlainObject(userRead.data.enabledPlugins)
    ? userRead.data.enabledPlugins
    : {};

  if (disablePublished) {
    const hasPublished = Object.hasOwn(extra, marketplace.name);
    for (const pubSpec of pubTargets) {
      if (!isUserScope) {
        targetEnabled[pubSpec] = false;
      } else if (
        Object.hasOwn(targetEnabled, pubSpec) &&
        (targetEnabled[pubSpec] === true || (hasPublished && targetEnabled[pubSpec] !== false))
      ) {
        targetEnabled[pubSpec] = false;
      }
    }
  } else {
    const activePub = [...pubTargets].filter((pubSpec) =>
      isUserScope
        ? targetEnabled[pubSpec] === true
        : targetEnabled[pubSpec] === true ||
          (targetEnabled[pubSpec] !== false && userEnabled[pubSpec] === true)
    );
    if (activePub.length > 0) {
      warnings.push(
        `Published plugin(s) ${activePub.join(', ')} are also active. Re-run with --disable-published to avoid duplicate agents and skills.`
      );
    }
  }

  commitEdit(userSettingsPath, userRead.data, { isUserSettings: true, dryRun, edits });

  if (isUserScope && suppressInRepo) {
    const checkoutPath = getRepoLocalSettingsPath(marketplace.repoRoot);
    const checkoutRead = readJsoncFile(checkoutPath);
    const checkoutEnabled = ensurePlainObjectProp(checkoutRead.data, 'enabledPlugins');
    for (const plugin of selected) {
      checkoutEnabled[`${plugin.name}@${mpAlias}`] = false;
    }
    commitEdit(checkoutPath, checkoutRead.data, { isUserSettings: false, dryRun, edits });
  } else if (!isUserScope) {
    commitEdit(repoSettingsPath, repoRead.data, { isUserSettings: false, dryRun, edits });
    if (sameDirectory(resolvedTarget, marketplace.repoRoot)) {
      warnings.push(
        'Enabling local plugins inside the hve-core checkout may duplicate agents and skills loaded by .vscode/settings.json. Consider --target <other-repo> or --scope user --suppress-in-repo.'
      );
    } else {
      warnings.push(
        `Ensure ".github/copilot/settings.local.json" is gitignored in "${resolvedTarget}" so personal overrides are not committed.`
      );
    }
  }

  return { marketplace, alias: mpAlias, scope, targetDir: resolvedTarget, selected, edits, warnings };
}

function cleanCheckoutSuppressions(repoRoot, alias, namesOrAll, { dryRun, edits }) {
  const checkoutPath = getRepoLocalSettingsPath(repoRoot);
  const checkoutRead = readJsoncFile(checkoutPath);
  if (!checkoutRead.exists || !isPlainObject(checkoutRead.data.enabledPlugins)) {
    return;
  }
  const enabled = checkoutRead.data.enabledPlugins;
  const suffix = `@${alias}`;
  const targetSpecs = namesOrAll
    ? namesOrAll.map((n) => `${n}${suffix}`)
    : Object.keys(enabled).filter((s) => s.endsWith(suffix));

  let changed = false;
  for (const spec of targetSpecs) {
    if (enabled[spec] === false) {
      delete enabled[spec];
      changed = true;
    }
  }
  if (changed) {
    pruneEmptyObject(checkoutRead.data, 'enabledPlugins');
    commitEdit(checkoutPath, checkoutRead.data, { isUserSettings: false, dryRun, edits });
  }
}

export function uninstallLocalPlugins({
  repoRoot = DEFAULT_REPO_ROOT,
  pluginNames,
  scope = 'user',
  targetDir,
  alias,
  restorePublished = false,
  dryRun = false,
  env = process.env,
} = {}) {
  if (scope !== 'user' && scope !== 'repo') {
    throw new Error(`Invalid --scope "${scope}" for uninstall. Expected "user" or "repo".`);
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const selected = resolveRequestedPlugins(marketplace, pluginNames, { mode: 'uninstall' });
  const selectedNames = selected.map((p) => p.name);
  const resolvedTarget = assertDirectoryExists(targetDir || marketplace.repoRoot, 'Target');
  const edits = [];

  const isUserScope = scope === 'user';
  const settingsPath = isUserScope
    ? getUserSettingsPath(env)
    : getRepoLocalSettingsPath(resolvedTarget);
  const readState = readJsoncFile(settingsPath);

  if (readState.exists && isPlainObject(readState.data.enabledPlugins)) {
    const enabled = readState.data.enabledPlugins;
    const before = JSON.stringify(enabled);
    for (const name of selectedNames) {
      delete enabled[`${name}@${mpAlias}`];
    }
    if (restorePublished) {
      restoreShadowedPublished(enabled, selectedNames, marketplace, {
        isUserScope,
        alias: mpAlias,
      });
    }
    if (JSON.stringify(enabled) !== before) {
      pruneEmptyObject(readState.data, 'enabledPlugins');
      commitEdit(settingsPath, readState.data, { isUserSettings: isUserScope, dryRun, edits });
    }
  }

  if (isUserScope) {
    cleanCheckoutSuppressions(marketplace.repoRoot, mpAlias, selectedNames, { dryRun, edits });
  }

  return { marketplace, alias: mpAlias, scope, targetDir: resolvedTarget, selected, edits, warnings: [] };
}

export function removeLocalMarketplace({
  repoRoot = DEFAULT_REPO_ROOT,
  scope = 'all',
  targetDir,
  alias,
  restorePublished = false,
  force = false,
  dryRun = false,
  env = process.env,
} = {}) {
  if (scope !== 'user' && scope !== 'repo' && scope !== 'all') {
    throw new Error(`Invalid --scope "${scope}" for marketplace remove. Expected "user", "repo", or "all".`);
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const resolvedTarget = assertDirectoryExists(targetDir || marketplace.repoRoot, 'Target');
  const allPluginNames = marketplace.plugins.map((p) => p.name);
  const suffix = `@${mpAlias}`;
  const edits = [];

  const cleanFile = (filePath, isUserScope) => {
    const readState = readJsoncFile(filePath);
    if (!readState.exists) return;
    let changed = false;

    if (isPlainObject(readState.data.extraKnownMarketplaces)) {
      const existing = readState.data.extraKnownMarketplaces[mpAlias];
      if (existing) {
        assertAliasMatchesOrForce(existing, mpAlias, marketplace.repoRoot, force, 'remove');
        delete readState.data.extraKnownMarketplaces[mpAlias];
        pruneEmptyObject(readState.data, 'extraKnownMarketplaces');
        changed = true;
      }
    }

    if (isPlainObject(readState.data.enabledPlugins)) {
      const enabled = readState.data.enabledPlugins;
      const before = JSON.stringify(enabled);
      for (const spec of Object.keys(enabled)) {
        if (spec.endsWith(suffix)) delete enabled[spec];
      }
      if (restorePublished) {
        restoreShadowedPublished(enabled, allPluginNames, marketplace, {
          isUserScope,
          alias: mpAlias,
        });
      }
      if (JSON.stringify(enabled) !== before) {
        pruneEmptyObject(readState.data, 'enabledPlugins');
        changed = true;
      }
    }

    if (changed) {
      commitEdit(filePath, readState.data, { isUserSettings: isUserScope, dryRun, edits });
    }
  };

  if (scope === 'user' || scope === 'all') {
    cleanFile(getUserSettingsPath(env), true);
  }
  if (scope === 'repo' || scope === 'all') {
    cleanFile(getRepoLocalSettingsPath(resolvedTarget), false);
    if (!sameDirectory(resolvedTarget, marketplace.repoRoot)) {
      cleanFile(getRepoLocalSettingsPath(marketplace.repoRoot), false);
    }
  } else if (scope === 'user') {
    cleanCheckoutSuppressions(marketplace.repoRoot, mpAlias, null, { dryRun, edits });
  }

  return { marketplace, alias: mpAlias, scope, targetDir: resolvedTarget, edits, warnings: [] };
}

export function getStatus({
  repoRoot = DEFAULT_REPO_ROOT,
  targetDir,
  alias,
  env = process.env,
} = {}) {
  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const resolvedTarget = assertDirectoryExists(targetDir || marketplace.repoRoot, 'Target');
  const userSettingsPath = getUserSettingsPath(env);
  const repoSettingsPath = getRepoLocalSettingsPath(resolvedTarget);
  const userRead = readJsoncFile(userSettingsPath);
  const repoRead = readJsoncFile(repoSettingsPath);

  const userExtra = isPlainObject(userRead.data.extraKnownMarketplaces)
    ? userRead.data.extraKnownMarketplaces
    : {};
  const userEnabled = isPlainObject(userRead.data.enabledPlugins)
    ? userRead.data.enabledPlugins
    : {};
  const repoEnabled = isPlainObject(repoRead.data.enabledPlugins)
    ? repoRead.data.enabledPlugins
    : {};

  return {
    publishedMarketplace: marketplace.name,
    alias: mpAlias,
    repoRoot: marketplace.repoRoot,
    targetDir: resolvedTarget,
    userSettingsPath,
    repoSettingsPath,
    registered: Boolean(userExtra[mpAlias]),
    marketplaceEntry: userExtra[mpAlias] ?? null,
    plugins: marketplace.plugins.map((p) => ({
      name: p.name,
      source: p.source,
      isRootBundle: p.isRootBundle,
      isOptIn: p.isOptIn,
      localUser: userEnabled[`${p.name}@${mpAlias}`] ?? null,
      localRepo: repoEnabled[`${p.name}@${mpAlias}`] ?? null,
      publishedUser: userEnabled[`${p.name}@${marketplace.name}`] ?? null,
      publishedRepo: repoEnabled[`${p.name}@${marketplace.name}`] ?? null,
    })),
  };
}

export function parseCliArgs(argv) {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    strict: true,
    options: {
      scope: { type: 'string' },
      target: { type: 'string' },
      alias: { type: 'string' },
      repo: { type: 'string' },
      'disable-published': { type: 'boolean', default: false },
      'restore-published': { type: 'boolean', default: false },
      'suppress-in-repo': { type: 'boolean', default: false },
      force: { type: 'boolean', default: false },
      'dry-run': { type: 'boolean', default: false },
      json: { type: 'boolean', default: false },
      help: { type: 'boolean', short: 'h', default: false },
    },
  });

  if (values.help || positionals.length === 0) {
    return { command: 'help', args: [], options: values };
  }

  const [first, second, ...rest] = positionals;
  if (first === 'marketplace') {
    if (second === 'add' || second === 'remove') {
      return { command: `marketplace ${second}`, args: rest, options: values };
    }
    throw new Error(`Unknown marketplace subcommand "${second ?? ''}". Use "add" or "remove".`);
  }

  if (first === 'list' || first === 'install' || first === 'uninstall') {
    return { command: first, args: positionals.slice(1), options: values };
  }

  throw new Error(`Unknown command "${first}". Run with --help to see supported commands.`);
}

function formatStatusText(status) {
  const state = (v) => (v === true ? 'on' : v === false ? 'off' : '-');
  const lines = [
    `Marketplace: ${status.publishedMarketplace} (local alias: ${status.alias})`,
    `Checkout:    ${status.repoRoot}`,
    `User file:   ${status.userSettingsPath} (${status.registered ? 'registered' : 'not registered'})`,
    `Repo file:   ${status.repoSettingsPath}`,
    '',
    'Plugin                  Local(user) Local(repo) Pub(user) Pub(repo)',
    '----------------------- ----------- ----------- --------- ---------',
  ];
  for (const p of status.plugins) {
    const label = p.isRootBundle ? `${p.name} (All)` : p.name;
    lines.push(
      `${label.padEnd(23)} ${state(p.localUser).padEnd(11)} ${state(p.localRepo).padEnd(11)} ${state(p.publishedUser).padEnd(9)} ${state(p.publishedRepo)}`
    );
  }
  return lines.join('\n');
}

function runCli(argv = process.argv.slice(2), env = process.env) {
  const { command, args, options } = parseCliArgs(argv);
  if (command === 'help') {
    console.log(USAGE);
    return;
  }

  const common = {
    repoRoot: options.repo || DEFAULT_REPO_ROOT,
    targetDir: options.target,
    alias: options.alias,
    dryRun: options['dry-run'],
    force: options.force,
    env,
  };

  if (command === 'list') {
    const status = getStatus(common);
    console.log(options.json ? JSON.stringify(status, null, 2) : formatStatusText(status));
    return;
  }

  let result;
  if (command === 'marketplace add') {
    result = addLocalMarketplace(common);
  } else if (command === 'marketplace remove') {
    result = removeLocalMarketplace({
      ...common,
      scope: options.scope || 'all',
      restorePublished: options['restore-published'],
    });
  } else if (command === 'install') {
    result = installLocalPlugins({
      ...common,
      pluginNames: args,
      scope: options.scope || 'user',
      disablePublished: options['disable-published'],
      suppressInRepo: options['suppress-in-repo'],
    });
  } else if (command === 'uninstall') {
    result = uninstallLocalPlugins({
      ...common,
      pluginNames: args,
      scope: options.scope || 'user',
      restorePublished: options['restore-published'],
    });
  }

  if (result.edits.length === 0) {
    console.log('No settings changes needed.');
  } else {
    for (const edit of result.edits) {
      console.log(
        options['dry-run'] ? `[dry-run] Would write ${edit.path}:` : `Updated ${edit.path}`
      );
      if (options['dry-run']) {
        console.log(edit.serialized.trimEnd());
      }
    }
  }

  for (const warning of result.warnings) {
    console.error(`Warning: ${warning}`);
  }
}

const isEntrypoint =
  process.argv[1] && sameDirectory(path.resolve(process.argv[1]), fileURLToPath(import.meta.url));
if (isEntrypoint) {
  try {
    runCli();
  } catch (err) {
    console.error(`Error: ${err.message}`);
    process.exitCode = 1;
  }
}
