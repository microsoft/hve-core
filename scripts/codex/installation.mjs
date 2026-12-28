// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { createHash, randomUUID } from 'node:crypto';
import fs from 'node:fs/promises';
import { homedir } from 'node:os';
import path from 'node:path';

const STATE = '.hve-codex/install-state.json';
const LOCK = '.hve-codex-install.lock';
const BEGIN = '<!-- BEGIN HVE CORE CODEX -->';
const END = '<!-- END HVE CORE CODEX -->';
const digest = (content) => createHash('sha256').update(content).digest('hex');

function relativePath(value) {
  if (typeof value !== 'string' || !value || /[\\:\0\r\n]/u.test(value)
    || path.posix.isAbsolute(value) || value.split('/').some((part) => !part || part === '.' || part === '..')) {
    throw new Error(`Unsafe integration path: ${JSON.stringify(value)}`);
  }
  return value;
}

function ownedPath(value, scope) {
  relativePath(value);
  const native = scope === 'global'
    ? /^(?:skills\/hve-[a-z0-9-]+\/(?:SKILL\.md|agents\/openai\.yaml)|agents\/hve-[a-z0-9-]+\.toml)$/u.test(value)
    : value.startsWith('.agents/skills/hve-') || value.startsWith('.codex/agents/hve-');
  if (!value.startsWith('.hve-codex/') && !native) {
    throw new Error(`Path is outside adapter ownership: ${value}`);
  }
  if (value === STATE) throw new Error(`Reserved integration path: ${value}`);
  return value;
}

async function maybeStat(file) {
  try {
    return await fs.lstat(file);
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}

async function targetDirectory(targetRoot, scope) {
  if (scope === 'global') {
    if (targetRoot !== undefined) throw new Error('Choose --global or --target, not both.');
    const profile = process.env.CODEX_HOME || path.join(homedir(), '.codex');
    if (!path.isAbsolute(profile) || !(await maybeStat(profile))?.isDirectory()) {
      throw new Error('Global installation requires an existing absolute Codex profile directory. Open Codex first.');
    }
    const root = await fs.realpath(profile);
    const personal = await fs.realpath(homedir());
    if (root === path.parse(root).root || root === personal || personal.startsWith(`${root}${path.sep}`)) {
      throw new Error('Refusing a filesystem root, home or parent as the Codex profile.');
    }
    return root;
  }
  if (scope !== 'project') throw new Error('Unknown Codex installation scope.');
  if (typeof targetRoot !== 'string' || !targetRoot) throw new Error('An explicit target directory is required.');
  const absolute = path.resolve(targetRoot);
  const stat = await maybeStat(absolute);
  if (!stat?.isDirectory() || stat.isSymbolicLink()) {
    throw new Error(`Target must be an existing, non-symlink directory: ${absolute}`);
  }
  const root = await fs.realpath(absolute);
  if (root === path.parse(root).root) throw new Error('The filesystem root cannot be an integration target.');
  const personal = await fs.realpath(homedir());
  const profiles = new Set([path.join(personal, '.codex'), path.join(personal, '.agents')]);
  if (process.env.CODEX_HOME) profiles.add(path.resolve(process.env.CODEX_HOME));
  const within = (file, directory) => file === directory || file.startsWith(`${directory}${path.sep}`);
  for (const profile of profiles) {
    const directory = await fs.realpath(profile).catch(error => {
      if (error.code === 'ENOENT') return profile;
      throw error;
    });
    if (root === personal || within(root, directory) || ['.codex', '.agents', '.hve-codex'].some(name => within(directory, path.join(root, name)))) {
      throw new Error('Choose a project directory, not your personal home or Codex configuration.');
    }
  }
  return root;
}

async function safePath(root, relative) {
  relativePath(relative);
  const segments = relative.split('/');
  let current = root;
  for (const [index, segment] of segments.entries()) {
    current = path.join(current, segment);
    const stat = await maybeStat(current);
    if (stat?.isSymbolicLink()) throw new Error(`Symlink in integration path: ${relative}`);
    if (stat && index < segments.length - 1 && !stat.isDirectory()) {
      throw new Error(`Non-directory ancestor in integration path: ${relative}`);
    }
  }
  return current;
}

async function entry(root, relative) {
  const absolute = await safePath(root, relative);
  const stat = await maybeStat(absolute);
  if (!stat) return null;
  if (!stat.isFile()) throw new Error(`Expected a regular integration file: ${relative}`);
  return { content: await fs.readFile(absolute), mode: stat.mode & 0o777 };
}

function equal(left, right) {
  return left === null || right === null
    ? left === right
    : left.mode === right.mode && left.content.equals(right.content);
}

function instructionText(value) {
  const text = value?.content.toString('utf8') ?? '';
  if (value && !Buffer.from(text).equals(value.content)) {
    throw new Error('Existing root instructions are not valid UTF-8; refusing to rewrite their bytes.');
  }
  return text;
}

async function stateAt(root, scope) {
  const stored = await entry(root, STATE);
  if (!stored) return { state: null, stored: null };
  let state;
  try {
    state = JSON.parse(stored.content.toString('utf8'));
  } catch (error) {
    throw new Error(`Invalid ownership state at ${STATE}: ${error.message}`, { cause: error });
  }
  const validBridge = scope === 'global' ? state?.bridge === null
    : ['AGENTS.md', 'AGENTS.override.md'].includes(state?.bridge?.path)
      && typeof state.bridge.block === 'string' && state.bridge.block.includes(BEGIN)
      && state.bridge.block.includes(END) && typeof state.bridge.created === 'boolean';
  if (state?.schemaVersion !== 1 || (state.scope ?? 'project') !== scope || !validBridge
    || !state.files || typeof state.files !== 'object' || Array.isArray(state.files)) {
    throw new Error(`Unsupported or malformed ownership state at ${STATE}.`);
  }
  for (const [file, record] of Object.entries(state.files)) {
    ownedPath(file, scope);
    if (!/^[a-f0-9]{64}$/u.test(record?.sha256) || ![0o644, 0o755].includes(record.mode)) {
      throw new Error(`Invalid ownership record: ${file}`);
    }
  }
  if (!Array.isArray(state.directories) || state.directories.some(directory => {
    relativePath(directory);
    if (directory === '.hve-codex' || directory.startsWith('.hve-codex/')) return false;
    if (scope === 'global') return !/^(?:agents|skills(?:\/hve-[a-z0-9-]+(?:\/agents)?)?)$/u.test(directory);
    return !['.agents', '.agents/skills', '.codex', '.codex/agents'].includes(directory)
      && !directory.startsWith('.agents/skills/hve-');
  })) throw new Error('Invalid owned directory inventory.');
  return { state, stored };
}

function withoutBridge(text, block) {
  const index = text.indexOf(block);
  if (index < 0 || text.indexOf(block, index + block.length) >= 0) {
    throw new Error('The managed HVE instruction block was changed or removed; preserve your edits before updating.');
  }
  const outside = text.slice(0, index) + text.slice(index + block.length);
  if (outside.includes(BEGIN) || outside.includes(END)) throw new Error('Duplicate HVE instruction markers found.');
  return outside;
}

async function checkOwned(root, state) {
  const observed = new Map();
  for (const [file, record] of Object.entries(state.files)) {
    const current = await entry(root, file);
    if (!current || digest(current.content) !== record.sha256 || current.mode !== record.mode) {
      throw new Error(`Owned file has local changes or is missing: ${file}. Preserve or restore it before updating/removing.`);
    }
    observed.set(file, current);
  }
  return observed;
}

async function withLock(root, action) {
  const lockPath = await safePath(root, LOCK);
  let handle;
  try {
    handle = await fs.open(lockPath, 'wx', 0o600);
  } catch (error) {
    if (error.code === 'EEXIST') throw new Error(`Another operation or stale lock exists: ${lockPath}. Resolve it before retrying.`);
    throw error;
  }
  try {
    await handle.writeFile(`${process.pid}\n`);
    return await action();
  } finally {
    await handle.close();
    await fs.unlink(lockPath);
  }
}

async function ensureParents(root, relative, created) {
  const parts = relative.split('/').slice(0, -1);
  let parent = '';
  for (const part of parts) {
    parent = parent ? `${parent}/${part}` : part;
    const absolute = await safePath(root, parent);
    if (!(await maybeStat(absolute))) {
      await fs.mkdir(absolute);
      created.add(parent);
    }
  }
}

async function writeEntry(root, relative, value, created) {
  const absolute = await safePath(root, relative);
  if (value === null) {
    await fs.unlink(absolute);
    return;
  }
  await ensureParents(root, relative, created);
  const temporary = `${absolute}.hve-${randomUUID()}.tmp`;
  try {
    await fs.writeFile(temporary, value.content, { flag: 'wx', mode: value.mode });
    await fs.chmod(temporary, value.mode);
    await fs.rename(temporary, absolute);
  } finally {
    try {
      await fs.unlink(temporary);
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
    }
  }
}

async function pruneDirectories(root, relatives) {
  for (const relative of [...relatives].sort((a, b) => b.split('/').length - a.split('/').length || b.localeCompare(a))) {
    const absolute = await safePath(root, relative);
    try {
      await fs.rmdir(absolute);
    } catch (error) {
      if (!['ENOENT', 'ENOTEMPTY', 'EEXIST'].includes(error.code)) throw error;
    }
  }
}

async function transact(root, changes) {
  const applied = [];
  const created = new Set();
  try {
    for (const change of changes) {
      if (!equal(await entry(root, change.file), change.before)) {
        throw new Error(`File changed during the operation: ${change.file}`);
      }
      await writeEntry(root, change.file, change.after, created);
      applied.push(change);
    }
  } catch (error) {
    const failures = [error];
    for (const change of applied.reverse()) {
      try {
        if (!equal(await entry(root, change.file), change.after)) {
          throw new Error(`Rollback preserved a concurrent edit: ${change.file}`);
        }
        await writeEntry(root, change.file, change.before, created);
      } catch (rollbackError) {
        failures.push(rollbackError);
      }
    }
    await pruneDirectories(root, created);
    if (failures.length > 1) throw new AggregateError(failures, 'Integration failed; rollback needs attention. Preserve remaining files.');
    throw error;
  }
}

function projectionFiles(projection, scope) {
  const validBridge = scope === 'global' ? projection?.bridge === null
    : typeof projection?.bridge === 'string' && projection.bridge.trim()
      && !projection.bridge.includes(BEGIN) && !projection.bridge.includes(END);
  if (!(projection?.files instanceof Map) || !validBridge || (projection.catalog?.scope ?? 'project') !== scope) {
    throw new Error('Invalid integration projection.');
  }
  const files = new Map();
  const foldedPaths = new Set();
  for (const [file, value] of [...projection.files].sort(([a], [b]) => a.localeCompare(b))) {
    ownedPath(file, scope);
    if (!Buffer.isBuffer(value?.content) || ![0o644, 0o755].includes(value.mode)) {
      throw new Error(`Invalid projected file: ${file}`);
    }
    if (foldedPaths.has(file.toLowerCase())) throw new Error(`Case-insensitive projected path collision: ${file}`);
    foldedPaths.add(file.toLowerCase());
    files.set(file, value);
  }
  for (const file of files.keys()) {
    const parts = file.split('/');
    for (let i = 1; i < parts.length; i++) {
      if (foldedPaths.has(parts.slice(0, i).join('/').toLowerCase())) {
        throw new Error(`Projected file is also a directory: ${file}`);
      }
    }
  }
  if (!files.size) throw new Error('An empty integration projection cannot be installed.');
  return files;
}

async function projectBridge(root, state, projection) {
  const override = await entry(root, 'AGENTS.override.md');
  const effective = instructionText(override).trim() ? 'AGENTS.override.md' : 'AGENTS.md';
  if (state && state.bridge.path !== effective) throw new Error('A root AGENTS override now shadows the installed bridge. Uninstall before changing its location.');
  const previous = await entry(root, effective);
  const original = instructionText(previous);
  const outside = state ? withoutBridge(original, state.bridge.block) : original;
  if (!state && (outside.includes(BEGIN) || outside.includes(END))) {
    throw new Error('HVE instruction markers exist without ownership state; refusing to overwrite them.');
  }
  const block = `\n${BEGIN}\n${projection.bridge.trim()}\n${END}\n`;
  const content = Buffer.from(state ? original.replace(state.bridge.block, () => block) : outside + block);
  if (content.byteLength > 32768) throw new Error('Root instructions would exceed the Codex default 32 KiB budget. Shorten them before installing.');
  return {
    record: { path: effective, block, created: state?.bridge.created ?? previous === null },
    change: { file: effective, before: previous, after: { content, mode: previous?.mode ?? 0o644 } },
  };
}

export async function installProjection({ targetRoot, projection, scope = 'project', dryRun = false }) {
  const root = await targetDirectory(targetRoot, scope);
  const files = projectionFiles(projection, scope);
  const execute = async () => {
    const { state, stored } = await stateAt(root, scope);
    const observed = state ? await checkOwned(root, state) : new Map();
    const bridge = scope === 'project' ? await projectBridge(root, state, projection) : null;
    const parents = new Set();
    for (const file of [...files.keys(), STATE]) {
      for (let parent = path.posix.dirname(file); parent !== '.' && !parents.has(parent); parent = path.posix.dirname(parent)) {
        parents.add(parent);
      }
    }
    const directories = new Set(state?.directories ?? []);
    for (const parent of parents) {
      if (!await maybeStat(await safePath(root, parent))) directories.add(parent);
    }
    const newState = {
      schemaVersion: 1,
      ...(scope === 'global' ? { scope } : {}),
      source: projection.catalog?.source ?? null,
      directories: [...directories].sort(),
      files: Object.fromEntries([...files].map(([file, value]) => [file, { sha256: digest(value.content), mode: value.mode }])),
      bridge: bridge?.record ?? null,
    };
    const changes = [];
    for (const [file, after] of files) {
      const before = observed.get(file) ?? await entry(root, file);
      if (!state?.files[file] && before) throw new Error(`Unowned file collision: ${file}`);
      if (!equal(before, after)) changes.push({ file, before, after });
    }
    for (const [file, before] of observed) {
      if (!files.has(file)) changes.push({ file, before, after: null });
    }
    if (bridge && !equal(bridge.change.before, bridge.change.after)) changes.push(bridge.change);
    const nextState = { content: Buffer.from(`${JSON.stringify(newState, null, 2)}\n`), mode: 0o644 };
    if (!equal(stored, nextState)) changes.push({ file: STATE, before: stored, after: nextState });
    if (!dryRun) await transact(root, changes);
    return { operation: 'install', scope, target: root, dryRun, changed: changes.length, files: files.size, bridge: newState.bridge?.path ?? null, source: newState.source };
  };
  return dryRun ? execute() : withLock(root, execute);
}

export async function inspectInstallation({ targetRoot, scope = 'project' }) {
  const root = await targetDirectory(targetRoot, scope);
  const { state } = await stateAt(root, scope);
  if (!state) return { installed: false, ok: false, scope, target: root, issues: ['HVE Codex is not installed.'] };
  const issues = [];
  for (const [file, record] of Object.entries(state.files)) {
    const current = await entry(root, file);
    if (!current || digest(current.content) !== record.sha256 || current.mode !== record.mode) issues.push(`Owned file drift: ${file}`);
  }
  if (state.bridge) {
    const bridge = await entry(root, state.bridge.path);
    const text = instructionText(bridge);
    if (!text.includes(state.bridge.block)) issues.push('Managed root instruction block is missing or changed.');
    if (text.indexOf(BEGIN) !== text.lastIndexOf(BEGIN) || text.indexOf(END) !== text.lastIndexOf(END)) issues.push('Duplicate managed instruction markers.');
    if (state.bridge.path === 'AGENTS.md' && instructionText(await entry(root, 'AGENTS.override.md')).trim()) issues.push('AGENTS.override.md shadows the installed bridge.');
    if (bridge?.content.byteLength > 32768) issues.push('Root instructions exceed the Codex default 32 KiB budget.');
  }
  return { installed: true, scope, ok: issues.length === 0, target: root, source: state.source, files: Object.keys(state.files).length, bridge: state.bridge?.path ?? null, issues };
}

export async function removeInstallation({ targetRoot, scope = 'project', dryRun = false }) {
  const root = await targetDirectory(targetRoot, scope);
  const execute = async () => {
    const { state, stored } = await stateAt(root, scope);
    if (!state) throw new Error('HVE Codex is not installed in this target.');
    const observed = await checkOwned(root, state);
    const changes = [...observed].map(([file, before]) => ({ file, before, after: null }));
    if (state.bridge) {
      const previous = await entry(root, state.bridge.path);
      const outside = withoutBridge(instructionText(previous), state.bridge.block);
      const nextBridge = !outside && state.bridge.created
        ? null : { content: Buffer.from(outside), mode: previous.mode };
      changes.push({ file: state.bridge.path, before: previous, after: nextBridge });
    }
    changes.push({ file: STATE, before: stored, after: null });
    if (!dryRun) {
      await transact(root, changes);
      await pruneDirectories(root, state.directories);
    }
    return { operation: 'uninstall', scope, target: root, dryRun, changed: changes.length, files: observed.size };
  };
  return dryRun ? execute() : withLock(root, execute);
}
