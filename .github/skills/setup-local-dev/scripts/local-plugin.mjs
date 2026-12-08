#!/usr/bin/env node
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

/**
 * Manages live local installation of focused hve-core plugins using a collision-free
 * directory-source marketplace alias (default: "hve-core-local") in user or repository
 * Copilot settings without mutating repository plugin manifests or copying plugin files.
 */

import childProcess from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs, stripVTControlCharacters } from 'node:util';

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
export const DEFAULT_REPO_ROOT = path.resolve(SCRIPT_DIR, '../../../..');
export const MAX_FILE_BYTES = 1024 * 1024;
const ALIAS_PATTERN = /^[a-z0-9][a-z0-9._-]{0,63}$/;
const PLUGIN_NAME_PATTERN = /^[a-z0-9][a-z0-9._-]{0,63}$/i;
const MANIFEST_CANDIDATES = [
  'plugin.json',
  path.join('.claude-plugin', 'plugin.json'),
  path.join('.plugin', 'plugin.json'),
];
const READ_OPEN_FLAGS =
  fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW ?? 0) | (fs.constants.O_NONBLOCK ?? 0);
const WRITE_EXCL_FLAGS =
  fs.constants.O_WRONLY |
  fs.constants.O_CREAT |
  fs.constants.O_EXCL |
  (fs.constants.O_NOFOLLOW ?? 0);
const DEFAULT_CLI_TIMEOUT_MS = 15_000;
const DEFAULT_CLI_MAX_BUFFER = 1024 * 1024;

const USAGE = `Usage:
  node .github/skills/setup-local-dev/scripts/local-plugin.mjs <command> [args...] [options]

Commands:
  list                       Show catalog plugins and current user/repo enablement status
  marketplace add            Register the local directory marketplace alias in ~/.copilot/settings.json
  marketplace remove         Remove the local marketplace alias and all its enablement keys
  install <plugin...|all>    Enable specific local plugin(s) live (auto-registers alias if missing)
  uninstall <plugin...|all>  Remove local enablement for specific plugin(s)
  verify [plugin]            Inspect live discovery via \`copilot plugin list --json\` and \`copilot skill list\`

Options:
  --scope <user|repo|all>    \`user\` (default for install/uninstall/marketplace add), \`repo\`, or \`all\` (default for marketplace remove)
  --target <dir>             Repository directory for \`--scope repo\` or \`verify\` (default: repo root)
  --alias <name>             Local marketplace key (default: \`<marketplace-name>-local\`, i.e., \`hve-core-local\`)
  --self-contained           With \`--scope repo\`, write \`extraKnownMarketplaces\` directly into \`settings.local.json\`
  --disable-published        Shadow active published \`<plugin>@<marketplace>\` and root \`<root>@<marketplace>\` entries as \`false\`
  --restore-published        On \`uninstall\` or \`marketplace remove\`, restore shadowed published entries
  --suppress-in-repo         With \`--scope user\`, set \`<plugin>@<alias>: false\` in this checkout's \`settings.local.json\`
  --repo <dir>               Marketplace repository root (default: repository root)
  --force                    Allow overwriting or removing an existing alias pointing to another checkout or source type
  --dry-run                  Preview serialized settings JSON without modifying any file
  --json                     Machine-readable JSON output for \`list\`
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

function getCopilotHome(env = process.env) {
  const custom = env?.COPILOT_HOME;
  if (typeof custom === 'string' && custom.trim()) {
    return path.resolve(custom.trim());
  }
  return path.join(os.homedir(), '.copilot');
}

export function getUserSettingsPath(env = process.env) {
  return path.join(getCopilotHome(env), 'settings.json');
}

export function getRepoLocalSettingsPath(targetDir) {
  return path.join(path.resolve(targetDir), '.github', 'copilot', 'settings.local.json');
}

function assertNoSymlinksUnderRoot(baseRoot, targetPath, { createDirs = false, dirMode } = {}) {
  const resolvedBase = path.resolve(baseRoot);
  const resolvedTarget = path.resolve(targetPath);
  const rel = path.relative(resolvedBase, resolvedTarget);
  if (rel.startsWith('..') || path.isAbsolute(rel)) {
    throw new Error(`Path "${resolvedTarget}" escapes base directory "${resolvedBase}".`);
  }

  const checkOrCreateDir = (dirPath, recursive = false) => {
    try {
      const stat = fs.lstatSync(dirPath);
      if (stat.isSymbolicLink()) {
        throw new Error(`Refusing to traverse symbolic link directory: ${dirPath}`);
      }
      if (!stat.isDirectory()) {
        throw new Error(`Expected directory at: ${dirPath}`);
      }
    } catch (err) {
      if (err?.code === 'ENOENT') {
        if (!createDirs) {
          return false;
        }
        const mkdirOpts = {
          ...(recursive ? { recursive: true } : {}),
          ...(dirMode !== undefined ? { mode: dirMode } : {}),
        };
        fs.mkdirSync(dirPath, Object.keys(mkdirOpts).length > 0 ? mkdirOpts : undefined);
        const created = fs.lstatSync(dirPath);
        if (created.isSymbolicLink() || !created.isDirectory()) {
          throw new Error(`Directory creation safety check failed at: ${dirPath}`);
        }
        if (dirMode !== undefined && process.platform !== 'win32') {
          fs.chmodSync(dirPath, dirMode);
        }
        return true;
      }
      throw err;
    }
    return true;
  };

  if (!checkOrCreateDir(resolvedBase, true)) {
    return;
  }

  const segments = rel ? rel.split(path.sep).filter(Boolean) : [];
  let current = resolvedBase;
  for (let i = 0; i < segments.length - 1; i += 1) {
    current = path.join(current, segments[i]);
    if (!checkOrCreateDir(current)) {
      return;
    }
  }

  if (segments.length > 0) {
    try {
      const leafStat = fs.lstatSync(resolvedTarget);
      if (leafStat.isSymbolicLink()) {
        throw new Error(`Refusing to access symbolic link file: ${resolvedTarget}`);
      }
      if (!leafStat.isFile()) {
        throw new Error(`Not a regular file: ${resolvedTarget}`);
      }
    } catch (err) {
      if (err?.code !== 'ENOENT') {
        throw err;
      }
    }
  }
}

function readRegularFileText(filePath, { maxBytes = MAX_FILE_BYTES, allowMissing = false, baseRoot } = {}) {
  const resolvedFile = path.resolve(filePath);
  assertNoSymlinksUnderRoot(baseRoot ?? path.dirname(resolvedFile), resolvedFile, {
    createDirs: false,
  });

  let fd;
  try {
    fd = fs.openSync(resolvedFile, READ_OPEN_FLAGS);
  } catch (err) {
    if (err?.code === 'ENOENT' && allowMissing) {
      return null;
    }
    if (err?.code === 'ENOENT') {
      throw new Error(`File not found: ${resolvedFile}`);
    }
    if (err?.code === 'ELOOP') {
      throw new Error(`Refusing to read symbolic link: ${resolvedFile}`);
    }
    throw err;
  }

  try {
    const stat = fs.fstatSync(fd);
    if (!stat.isFile()) {
      throw new Error(`Not a regular file: ${resolvedFile}`);
    }
    if (stat.size > maxBytes) {
      throw new Error(`File exceeds ${maxBytes} bytes: ${resolvedFile}`);
    }

    const chunks = [];
    let total = 0;
    const chunkBuf = Buffer.alloc(Math.min(65_536, maxBytes + 1));
    while (true) {
      const toRead = Math.min(chunkBuf.length, maxBytes + 1 - total);
      const bytesRead = fs.readSync(fd, chunkBuf, 0, toRead, null);
      if (bytesRead === 0) {
        break;
      }
      total += bytesRead;
      if (total > maxBytes) {
        throw new Error(`File exceeds ${maxBytes} bytes: ${resolvedFile}`);
      }
      chunks.push(Buffer.from(chunkBuf.subarray(0, bytesRead)));
    }
    return Buffer.concat(chunks, total).toString('utf8');
  } finally {
    fs.closeSync(fd);
  }
}

function scanJsonStringEnd(src, quoteStart) {
  let escaped = false;
  for (let i = quoteStart + 1; i < src.length; i += 1) {
    const ch = src[i];
    if (escaped) {
      escaped = false;
    } else if (ch === '\\') {
      escaped = true;
    } else if (ch === '"') {
      return i;
    }
  }
  return src.length - 1;
}

function stripJsoncDetailed(rawInput) {
  const raw = rawInput.startsWith('\uFEFF') ? rawInput.slice(1) : rawInput;
  const commentFreeChunks = [];
  let chunkStart = 0;
  let hasComments = false;

  for (let i = 0; i < raw.length; i += 1) {
    const ch = raw[i];
    if (ch === '"') {
      i = scanJsonStringEnd(raw, i);
      continue;
    }
    if (ch === '/' && raw[i + 1] === '/') {
      hasComments = true;
      commentFreeChunks.push(raw.slice(chunkStart, i));
      i += 2;
      while (i < raw.length && raw[i] !== '\n' && raw[i] !== '\r') {
        i += 1;
      }
      chunkStart = i;
      continue;
    }
    if (ch === '/' && raw[i + 1] === '*') {
      hasComments = true;
      commentFreeChunks.push(raw.slice(chunkStart, i));
      i += 2;
      let closed = false;
      while (i < raw.length) {
        if (raw[i] === '*' && raw[i + 1] === '/') {
          i += 1;
          closed = true;
          break;
        }
        if (raw[i] === '\n' || raw[i] === '\r') {
          commentFreeChunks.push(raw[i]);
        }
        i += 1;
      }
      if (!closed) {
        throw new SyntaxError('Unterminated block comment in JSONC.');
      }
      chunkStart = i + 1;
    }
  }
  commentFreeChunks.push(raw.slice(chunkStart));
  const withoutComments = commentFreeChunks.join('');

  // Strip trailing commas before closing `}` or `]` outside strings.
  const cleanedChunks = [];
  chunkStart = 0;
  for (let i = 0; i < withoutComments.length; i += 1) {
    const ch = withoutComments[i];
    if (ch === '"') {
      i = scanJsonStringEnd(withoutComments, i);
      continue;
    }
    if (ch === ',') {
      let j = i + 1;
      while (j < withoutComments.length && /\s/.test(withoutComments[j])) {
        j += 1;
      }
      if (withoutComments[j] === '}' || withoutComments[j] === ']') {
        cleanedChunks.push(withoutComments.slice(chunkStart, i));
        chunkStart = i + 1;
      }
    }
  }
  cleanedChunks.push(withoutComments.slice(chunkStart));

  return { text: cleanedChunks.join(''), hasComments };
}

export function stripJsonc(raw) {
  return stripJsoncDetailed(String(raw)).text;
}

export function readJsoncFile(filePath, { baseRoot, maxBytes = MAX_FILE_BYTES } = {}) {
  const raw = readRegularFileText(filePath, { maxBytes, allowMissing: true, baseRoot });
  if (raw === null) {
    return { exists: false, data: {}, hasComments: false, raw: '' };
  }

  let parsed;
  let hasComments = false;
  try {
    const stripped = stripJsoncDetailed(raw);
    hasComments = stripped.hasComments;
    parsed = JSON.parse(stripped.text);
  } catch (err) {
    throw new Error(`Failed to parse settings file "${filePath}" as JSONC: ${err.message}`);
  }

  if (!isPlainObject(parsed)) {
    throw new Error(`Expected top-level JSON object in "${filePath}".`);
  }
  if (Object.hasOwn(parsed, 'extraKnownMarketplaces') && !isPlainObject(parsed.extraKnownMarketplaces)) {
    throw new Error(
      `Expected "extraKnownMarketplaces" to be a JSON object in "${filePath}".`
    );
  }
  if (Object.hasOwn(parsed, 'enabledPlugins') && !isPlainObject(parsed.enabledPlugins)) {
    throw new Error(`Expected "enabledPlugins" to be a JSON object in "${filePath}".`);
  }

  return { exists: true, data: parsed, hasComments, raw };
}

function assertNotSymlinkIfExists(targetPath, label) {
  try {
    const stat = fs.lstatSync(targetPath);
    if (stat.isSymbolicLink()) {
      throw new Error(`Refusing to use symbolic link ${label}: ${targetPath}`);
    }
    if (!stat.isFile()) {
      throw new Error(`Expected regular file for ${label}: ${targetPath}`);
    }
    return true;
  } catch (err) {
    if (err?.code === 'ENOENT') {
      return false;
    }
    throw err;
  }
}

function validateWriteTargetReady(filePath, { baseRoot, createDirs = false, dirMode } = {}) {
  const resolvedFile = path.resolve(filePath);
  assertNoSymlinksUnderRoot(baseRoot ?? path.dirname(resolvedFile), resolvedFile, {
    createDirs,
    dirMode,
  });
  const bakPath = `${resolvedFile}.bak`;
  const bakExists = assertNotSymlinkIfExists(bakPath, 'backup file');
  return { resolvedFile, bakPath, bakExists };
}

export function writeJsonAtomic(
  filePath,
  data,
  {
    baseRoot,
    isUserSettings = false,
    mode,
    backupIfComments = false,
    hasComments = false,
    rawBefore = null,
    dryRun = false,
  } = {}
) {
  const fileMode = mode ?? (isUserSettings ? 0o600 : 0o644);
  const dirMode = isUserSettings ? 0o700 : undefined;
  const serialized = `${JSON.stringify(data, null, 2)}\n`;
  const { resolvedFile, bakPath, bakExists } = validateWriteTargetReady(filePath, {
    baseRoot,
    createDirs: !dryRun,
    dirMode,
  });

  if (dryRun) {
    return {
      written: false,
      dryRun: true,
      serialized,
      backupPath: null,
      backupCreated: false,
    };
  }

  let backupCreated = false;
  let createdBackupPath = null;
  if (backupIfComments && hasComments && !bakExists) {
    const backupContent =
      typeof rawBefore === 'string'
        ? rawBefore
        : readRegularFileText(resolvedFile, { baseRoot, allowMissing: true });
    if (typeof backupContent === 'string') {
      let bakFd;
      try {
        bakFd = fs.openSync(bakPath, WRITE_EXCL_FLAGS, fileMode);
        fs.writeFileSync(bakFd, backupContent, 'utf8');
        if (process.platform !== 'win32') {
          fs.fchmodSync(bakFd, fileMode);
        }
        backupCreated = true;
        createdBackupPath = bakPath;
      } catch (err) {
        if (err?.code !== 'EEXIST') {
          throw err;
        }
      } finally {
        if (bakFd !== undefined) {
          fs.closeSync(bakFd);
        }
      }
    }
  }

  const dir = path.dirname(resolvedFile);
  const tmpName = `.${path.basename(resolvedFile)}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  const tmpPath = path.join(dir, tmpName);
  let fd;
  try {
    fd = fs.openSync(tmpPath, WRITE_EXCL_FLAGS, fileMode);
    fs.writeFileSync(fd, serialized, 'utf8');
    if (process.platform !== 'win32') {
      fs.fchmodSync(fd, fileMode);
    }
    try {
      fs.fsyncSync(fd);
    } catch {
      // Some filesystems do not support fsync on regular files; atomic rename still proceeds.
    }
    fs.closeSync(fd);
    fd = undefined;

    assertNotSymlinkIfExists(resolvedFile, 'settings file');
    fs.renameSync(tmpPath, resolvedFile);
  } catch (err) {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch {
        // Ignore close error on cleanup path.
      }
    }
    try {
      fs.unlinkSync(tmpPath);
    } catch {
      // Ignore cleanup error if temp file was never created or already renamed.
    }
    throw err;
  }

  return {
    written: true,
    dryRun: false,
    serialized,
    backupPath: createdBackupPath,
    backupCreated,
  };
}

function findPluginManifest(resolvedSourceDir, realSourceDir) {
  for (const relCandidate of MANIFEST_CANDIDATES) {
    const candidate = path.join(resolvedSourceDir, relCandidate);
    try {
      assertNoSymlinksUnderRoot(resolvedSourceDir, candidate, { createDirs: false });
      const lstat = fs.lstatSync(candidate);
      if (!lstat.isSymbolicLink() && lstat.isFile()) {
        const realCandidate = fs.realpathSync(candidate);
        const realRel = path.relative(realSourceDir, realCandidate);
        if (!realRel.startsWith('..') && !path.isAbsolute(realRel)) {
          return candidate;
        }
      }
    } catch (err) {
      if (err?.code !== 'ENOENT') {
        throw err;
      }
    }
  }
  return null;
}

export function loadMarketplace(repoRoot = DEFAULT_REPO_ROOT) {
  const resolvedRoot = path.resolve(repoRoot);
  let rootStat;
  try {
    rootStat = fs.lstatSync(resolvedRoot);
  } catch (err) {
    throw new Error(`Repository directory not found: ${resolvedRoot} (${err.message})`);
  }
  if (rootStat.isSymbolicLink()) {
    throw new Error(`Refusing to use symbolic link repository root: ${resolvedRoot}`);
  }
  if (!rootStat.isDirectory()) {
    throw new Error(`Expected repository directory at: ${resolvedRoot}`);
  }

  const realRepoRoot = fs.realpathSync(resolvedRoot);
  const manifestPath = path.join(resolvedRoot, '.github', 'plugin', 'marketplace.json');
  const raw = readRegularFileText(manifestPath, { baseRoot: resolvedRoot, allowMissing: false });

  let parsed;
  try {
    parsed = JSON.parse(raw);
  } catch (err) {
    throw new Error(`Failed to parse marketplace manifest "${manifestPath}": ${err.message}`);
  }

  if (!isPlainObject(parsed)) {
    throw new Error(`Expected JSON object in marketplace manifest "${manifestPath}".`);
  }
  if (typeof parsed.name !== 'string' || !parsed.name.trim()) {
    throw new Error(`Marketplace manifest "${manifestPath}" is missing a valid "name".`);
  }
  if (!Array.isArray(parsed.plugins)) {
    throw new Error(`Marketplace manifest "${manifestPath}" is missing a "plugins" array.`);
  }

  const seenNames = new Set();
  const plugins = parsed.plugins.map((entry, idx) => {
    if (!isPlainObject(entry)) {
      throw new Error(`Invalid plugin entry at index ${idx} in "${manifestPath}".`);
    }
    if (typeof entry.name !== 'string' || !PLUGIN_NAME_PATTERN.test(entry.name)) {
      throw new Error(`Invalid plugin name "${String(entry.name)}" in "${manifestPath}".`);
    }
    if (seenNames.has(entry.name)) {
      throw new Error(`Duplicate plugin name "${entry.name}" in "${manifestPath}".`);
    }
    seenNames.add(entry.name);

    if (typeof entry.source !== 'string' || !entry.source.trim()) {
      throw new Error(`Plugin "${entry.name}" is missing a valid "source" path.`);
    }
    if (path.isAbsolute(entry.source)) {
      throw new Error(
        `Plugin "${entry.name}" source "${entry.source}" must be relative to the repository root.`
      );
    }

    const sourceSegments = entry.source.replace(/\\/g, '/').split('/');
    if (sourceSegments.includes('..')) {
      throw new Error(
        `Plugin "${entry.name}" source "${entry.source}" escapes the repository root.`
      );
    }

    const resolvedSource = path.resolve(resolvedRoot, entry.source);
    const rel = path.relative(resolvedRoot, resolvedSource);
    if (rel.startsWith('..') || path.isAbsolute(rel)) {
      throw new Error(
        `Plugin "${entry.name}" source "${entry.source}" resolves outside "${resolvedRoot}".`
      );
    }

    let sourceStat;
    try {
      sourceStat = fs.lstatSync(resolvedSource);
    } catch (err) {
      throw new Error(
        `Plugin "${entry.name}" source directory not found: "${resolvedSource}" (${err.message})`
      );
    }
    if (sourceStat.isSymbolicLink() || !sourceStat.isDirectory()) {
      throw new Error(
        `Plugin "${entry.name}" source "${resolvedSource}" must be a non-symlink directory.`
      );
    }

    const realSource = fs.realpathSync(resolvedSource);
    const realRel = path.relative(realRepoRoot, realSource);
    if (realRel.startsWith('..') || path.isAbsolute(realRel)) {
      throw new Error(
        `Plugin "${entry.name}" source "${resolvedSource}" escapes repository root via symlink.`
      );
    }

    const manifestFile = findPluginManifest(resolvedSource, realSource);
    if (!manifestFile) {
      throw new Error(
        `Plugin "${entry.name}" at "${resolvedSource}" does not contain a valid regular-file plugin manifest.`
      );
    }

    const isRootBundle = rel === '';
    return {
      name: entry.name,
      source: entry.source,
      resolvedSource,
      manifestFile,
      isRootBundle,
      version: typeof entry.version === 'string' ? entry.version : null,
      description: typeof entry.description === 'string' ? entry.description : '',
    };
  });

  return {
    name: parsed.name.trim(),
    manifestPath,
    repoRoot: resolvedRoot,
    plugins,
  };
}

export function validateAlias(alias, publishedName) {
  const effective = alias ?? `${publishedName}-local`;
  if (typeof effective !== 'string' || !ALIAS_PATTERN.test(effective)) {
    throw new Error(
      `Invalid --alias "${String(effective)}". Alias must match ${ALIAS_PATTERN.source}.`
    );
  }
  if (effective === publishedName) {
    throw new Error(
      `Refusing to use --alias "${effective}" because it collides with published marketplace "${publishedName}".`
    );
  }
  return effective;
}

export function computeDirectoryPath(repoRoot, targetDir, selfContained = false) {
  const resolvedRepo = path.resolve(repoRoot);
  if (!selfContained) {
    return resolvedRepo;
  }
  const realRepo = tryRealpath(resolvedRepo);
  const realTarget = tryRealpath(path.resolve(targetDir));
  if (realRepo === realTarget) {
    return '.';
  }
  const repoRootPrefix = path.parse(realRepo).root.toLowerCase();
  const targetRootPrefix = path.parse(realTarget).root.toLowerCase();
  if (repoRootPrefix === targetRootPrefix) {
    const rel = path.relative(realTarget, realRepo);
    if (!rel) {
      return '.';
    }
    return rel.split(path.sep).join('/');
  }
  return resolvedRepo;
}

export function isLocalSettingsIgnored(targetDir) {
  const resolvedTarget = path.resolve(targetDir);
  const gitignorePath = path.join(resolvedTarget, '.gitignore');
  let raw;
  try {
    raw = readRegularFileText(gitignorePath, { baseRoot: resolvedTarget, allowMissing: true });
  } catch {
    return { jsonIgnored: false, bakIgnored: false, allIgnored: false };
  }
  if (!raw) {
    return { jsonIgnored: false, bakIgnored: false, allIgnored: false };
  }

  const lines = raw
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith('#'));

  const sharedPatterns = new Set([
    '.github/copilot/',
    '/.github/copilot/',
    '.github/copilot/*',
    '/.github/copilot/*',
    '.github/copilot/settings.local.*',
    '/.github/copilot/settings.local.*',
    '.github/copilot/settings.local.json*',
    '/.github/copilot/settings.local.json*',
  ]);
  const jsonPatterns = new Set([
    ...sharedPatterns,
    '.github/copilot/settings.local.json',
    '/.github/copilot/settings.local.json',
    'settings.local.json',
  ]);
  const bakPatterns = new Set([
    ...sharedPatterns,
    '.github/copilot/settings.local.json.bak',
    '/.github/copilot/settings.local.json.bak',
    'settings.local.json.bak',
    '*.bak',
  ]);

  let jsonIgnored = false;
  let bakIgnored = false;
  for (const line of lines) {
    if (jsonPatterns.has(line)) {
      jsonIgnored = true;
    }
    if (bakPatterns.has(line)) {
      bakIgnored = true;
    }
  }

  return { jsonIgnored, bakIgnored, allIgnored: jsonIgnored && bakIgnored };
}

function checkGitignoreWarning(targetDir, warnings) {
  const status = isLocalSettingsIgnored(targetDir);
  if (!status.allIgnored) {
    const missing = [];
    if (!status.jsonIgnored) {
      missing.push('.github/copilot/settings.local.json');
    }
    if (!status.bakIgnored) {
      missing.push('.github/copilot/settings.local.json.bak');
    }
    warnings.push(
      `Target repository "${path.resolve(targetDir)}" does not ignore ${missing.join(' and ')} in .gitignore. Add them so personal local overrides and backups are not committed.`
    );
  }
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
  if (Object.hasOwn(parent, key) && isPlainObject(parent[key]) && Object.keys(parent[key]).length === 0) {
    delete parent[key];
  }
}

function assertAliasMatchesOrForce(existingEntry, alias, repoRoot, settingsBaseDir, force, action) {
  if (!existingEntry) {
    return;
  }
  const source = existingEntry?.source;
  const isDirectory = isPlainObject(source) && source.source === 'directory' && typeof source.path === 'string';
  if (!isDirectory) {
    if (!force) {
      throw new Error(
        `Refusing to ${action} alias "${alias}" because it is currently registered with a non-directory source (${JSON.stringify(source)}). Pass --force to override or choose a distinct --alias.`
      );
    }
    return;
  }

  const resolvedExisting = path.isAbsolute(source.path)
    ? path.resolve(source.path)
    : path.resolve(settingsBaseDir, source.path);
  const existingReal = tryRealpath(resolvedExisting);
  const currentReal = tryRealpath(path.resolve(repoRoot));
  if (existingReal !== currentReal && !force) {
    throw new Error(
      `Refusing to ${action} alias "${alias}" because it points to a different repository checkout ("${resolvedExisting}" vs "${path.resolve(repoRoot)}"). Pass --force to override or choose a distinct --alias.`
    );
  }
}

function validateTargetDir(targetDir) {
  const resolved = path.resolve(targetDir);
  let stat;
  try {
    stat = fs.lstatSync(resolved);
  } catch (err) {
    throw new Error(`Target directory not found: "${resolved}" (${err.message})`);
  }
  if (stat.isSymbolicLink()) {
    throw new Error(`Refusing to use symbolic link target directory: "${resolved}"`);
  }
  if (!stat.isDirectory()) {
    throw new Error(`Expected directory at --target "${resolved}".`);
  }
  return resolved;
}

function resolveRequestedPlugins(marketplace, pluginNames, { mode = 'install' } = {}) {
  if (!Array.isArray(pluginNames) || pluginNames.length === 0) {
    throw new Error(
      `Specify at least one plugin name or "all". Available plugins: ${marketplace.plugins.map((p) => p.name).join(', ')}`
    );
  }

  const byName = new Map(marketplace.plugins.map((p) => [p.name, p]));
  const focused = marketplace.plugins.filter((p) => !p.isRootBundle);
  const hasAll = pluginNames.includes('all');

  const resolved = [];
  const seen = new Set();
  const addPlugin = (plugin) => {
    if (!seen.has(plugin.name)) {
      seen.add(plugin.name);
      resolved.push(plugin);
    }
  };

  for (const name of pluginNames) {
    if (name === 'all') {
      const list = mode === 'install' ? focused : marketplace.plugins;
      for (const plugin of list) {
        addPlugin(plugin);
      }
      continue;
    }
    const found = byName.get(name);
    if (!found) {
      throw new Error(
        `Unknown plugin "${name}" in marketplace "${marketplace.name}". Available plugins: ${marketplace.plugins.map((p) => p.name).join(', ')}`
      );
    }
    addPlugin(found);
  }

  if (mode === 'install' && hasAll && resolved.length === 0) {
    throw new Error(`Marketplace "${marketplace.name}" has no focused (non-root) plugins to install.`);
  }

  return { selected: resolved, hasAll };
}

function assertMutualExclusion(marketplace, alias, selectedPlugins, existingEnabled = {}) {
  const byName = new Map(marketplace.plugins.map((p) => [p.name, p]));
  const suffix = `@${alias}`;
  const resultingNames = new Set(selectedPlugins.map((p) => p.name));

  for (const [key, value] of Object.entries(existingEnabled)) {
    if (value === true && key.endsWith(suffix)) {
      const name = key.slice(0, -suffix.length);
      if (byName.has(name)) {
        resultingNames.add(name);
      }
    }
  }

  const rootNames = [];
  const focusedNames = [];
  for (const name of resultingNames) {
    const plugin = byName.get(name);
    if (plugin?.isRootBundle) {
      rootNames.push(name);
    } else if (plugin) {
      focusedNames.push(name);
    }
  }

  if (rootNames.length > 0 && focusedNames.length > 0) {
    throw new Error(
      `Cannot combine root bundle "${rootNames.join(', ')}" with focused plugin(s) (${focusedNames.join(', ')}) under alias "${alias}". Choose either "${rootNames[0]}" alone or focused plugins (uninstall conflicting plugins first).`
    );
  }
}

function setDirectoryMarketplaceEntry(data, { alias, repoRoot, settingsBaseDir, directoryPath, force }) {
  const extra = ensurePlainObjectProp(data, 'extraKnownMarketplaces');
  if (Object.hasOwn(extra, alias)) {
    assertAliasMatchesOrForce(extra[alias], alias, repoRoot, settingsBaseDir, force, 'overwrite');
  }
  extra[alias] = {
    source: {
      source: 'directory',
      path: directoryPath,
    },
  };
  return extra;
}

function commitSettingsEdit(
  settingsPath,
  data,
  readState,
  { baseRoot, isUserSettings, dryRun, edits, warnings }
) {
  const writeRes = writeJsonAtomic(settingsPath, data, {
    baseRoot,
    isUserSettings,
    backupIfComments: true,
    hasComments: readState.hasComments,
    rawBefore: readState.raw,
    dryRun,
  });
  edits.push({ path: settingsPath, ...writeRes });
  if (readState.hasComments) {
    warnings.push(
      `Comments in "${settingsPath}" are not preserved when rewriting JSON${writeRes.backupCreated ? ` (backup saved to "${writeRes.backupPath}")` : ''}.`
    );
  }
  return writeRes;
}

function countRemainingLocalEnabled(enabledPlugins, alias) {
  const suffix = `@${alias}`;
  let count = 0;
  for (const [key, value] of Object.entries(enabledPlugins)) {
    if (key.endsWith(suffix) && value === true) {
      count += 1;
    }
  }
  return count;
}

function restoreShadowedPublished(
  enabled,
  { pluginNames, rootNames, publishedName, alias, isUser }
) {
  let changed = false;
  for (const name of pluginNames) {
    if (rootNames.includes(name)) {
      continue;
    }
    const pubKey = `${name}@${publishedName}`;
    if (isUser) {
      if (enabled[pubKey] === false) {
        enabled[pubKey] = true;
        changed = true;
      }
    } else if (Object.hasOwn(enabled, pubKey)) {
      delete enabled[pubKey];
      changed = true;
    }
  }

  if (countRemainingLocalEnabled(enabled, alias) === 0) {
    for (const rootName of rootNames) {
      const rootPubKey = `${rootName}@${publishedName}`;
      if (isUser) {
        if (enabled[rootPubKey] === false) {
          enabled[rootPubKey] = true;
          changed = true;
        }
      } else if (Object.hasOwn(enabled, rootPubKey)) {
        delete enabled[rootPubKey];
        changed = true;
      }
    }
  }

  return changed;
}

export function addLocalMarketplace({
  repoRoot = DEFAULT_REPO_ROOT,
  scope = 'user',
  targetDir,
  alias,
  selfContained = false,
  force = false,
  dryRun = false,
  env = process.env,
} = {}) {
  if (scope !== 'user' && scope !== 'repo') {
    throw new Error(`Invalid --scope "${scope}" for marketplace add. Expected "user" or "repo".`);
  }
  if (selfContained && scope !== 'repo') {
    throw new Error('--self-contained can only be used with --scope repo.');
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const warnings = [];
  const edits = [];

  const writeToRepo = scope === 'repo' && selfContained;
  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const copilotHome = getCopilotHome(env);
  const settingsPath = writeToRepo
    ? getRepoLocalSettingsPath(resolvedTarget)
    : getUserSettingsPath(env);
  const baseRoot = writeToRepo ? resolvedTarget : copilotHome;

  const readState = readJsoncFile(settingsPath, { baseRoot });
  const dirPath = computeDirectoryPath(marketplace.repoRoot, resolvedTarget, writeToRepo);
  setDirectoryMarketplaceEntry(readState.data, {
    alias: mpAlias,
    repoRoot: marketplace.repoRoot,
    settingsBaseDir: writeToRepo ? resolvedTarget : copilotHome,
    directoryPath: dirPath,
    force,
  });

  commitSettingsEdit(settingsPath, readState.data, readState, {
    baseRoot,
    isUserSettings: !writeToRepo,
    dryRun,
    edits,
    warnings,
  });

  if (writeToRepo) {
    checkGitignoreWarning(resolvedTarget, warnings);
  }

  return {
    marketplace,
    alias: mpAlias,
    scope,
    selfContained,
    settingsPath,
    directoryPath: dirPath,
    edits,
    warnings,
  };
}

export function installLocalPlugins({
  repoRoot = DEFAULT_REPO_ROOT,
  pluginNames,
  scope = 'user',
  targetDir,
  alias,
  selfContained = false,
  disablePublished = false,
  suppressInRepo = false,
  force = false,
  dryRun = false,
  env = process.env,
} = {}) {
  if (scope !== 'user' && scope !== 'repo') {
    throw new Error(`Invalid --scope "${scope}" for install. Expected "user" or "repo".`);
  }
  if (selfContained && scope !== 'repo') {
    throw new Error('--self-contained can only be used with --scope repo.');
  }
  if (suppressInRepo && scope !== 'user') {
    throw new Error('--suppress-in-repo can only be used with --scope user.');
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const { selected } = resolveRequestedPlugins(marketplace, pluginNames, { mode: 'install' });
  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const rootPlugins = marketplace.plugins.filter((p) => p.isRootBundle);
  const copilotHome = getCopilotHome(env);
  const userSettingsPath = getUserSettingsPath(env);
  const repoSettingsPath = getRepoLocalSettingsPath(resolvedTarget);
  const pubTargets = new Set([
    ...selected.map((p) => `${p.name}@${marketplace.name}`),
    ...rootPlugins.map((p) => `${p.name}@${marketplace.name}`),
  ]);
  const edits = [];
  const warnings = [];

  if (scope === 'user') {
    const userRead = readJsoncFile(userSettingsPath, { baseRoot: copilotHome });
    const enabled = ensurePlainObjectProp(userRead.data, 'enabledPlugins');
    assertMutualExclusion(marketplace, mpAlias, selected, enabled);
    const extra = setDirectoryMarketplaceEntry(userRead.data, {
      alias: mpAlias,
      repoRoot: marketplace.repoRoot,
      settingsBaseDir: copilotHome,
      directoryPath: marketplace.repoRoot,
      force,
    });

    // Pre-validate checkout suppression target before committing user settings.
    let checkoutSettingsPath;
    let checkoutRead;
    if (suppressInRepo) {
      checkoutSettingsPath = getRepoLocalSettingsPath(marketplace.repoRoot);
      checkoutRead = readJsoncFile(checkoutSettingsPath, { baseRoot: marketplace.repoRoot });
      validateWriteTargetReady(checkoutSettingsPath, { baseRoot: marketplace.repoRoot });
    }
    validateWriteTargetReady(userSettingsPath, { baseRoot: copilotHome });

    for (const plugin of selected) {
      enabled[`${plugin.name}@${mpAlias}`] = true;
    }

    const hasPublishedMarketplace = Object.hasOwn(extra, marketplace.name);
    if (disablePublished) {
      for (const pubSpec of pubTargets) {
        if (
          Object.hasOwn(enabled, pubSpec) &&
          (enabled[pubSpec] === true || (hasPublishedMarketplace && enabled[pubSpec] !== false))
        ) {
          enabled[pubSpec] = false;
        }
      }
    } else {
      const activePub = [...pubTargets].filter((pubSpec) => enabled[pubSpec] === true);
      if (activePub.length > 0) {
        warnings.push(
          `Published plugin(s) ${activePub.join(', ')} are also enabled in user settings. Re-run with --disable-published to avoid duplicate agents and skills.`
        );
      }
    }

    commitSettingsEdit(userSettingsPath, userRead.data, userRead, {
      baseRoot: copilotHome,
      isUserSettings: true,
      dryRun,
      edits,
      warnings,
    });

    if (suppressInRepo) {
      const repoEnabled = ensurePlainObjectProp(checkoutRead.data, 'enabledPlugins');
      for (const plugin of selected) {
        repoEnabled[`${plugin.name}@${mpAlias}`] = false;
      }
      commitSettingsEdit(checkoutSettingsPath, checkoutRead.data, checkoutRead, {
        baseRoot: marketplace.repoRoot,
        isUserSettings: false,
        dryRun,
        edits,
        warnings,
      });
      checkGitignoreWarning(marketplace.repoRoot, warnings);
    }
  } else {
    // --scope repo (hybrid or --self-contained)
    const repoRead = readJsoncFile(repoSettingsPath, { baseRoot: resolvedTarget });
    const repoEnabled = ensurePlainObjectProp(repoRead.data, 'enabledPlugins');
    assertMutualExclusion(marketplace, mpAlias, selected, repoEnabled);

    let userRead = null;
    if (selfContained) {
      setDirectoryMarketplaceEntry(repoRead.data, {
        alias: mpAlias,
        repoRoot: marketplace.repoRoot,
        settingsBaseDir: resolvedTarget,
        directoryPath: computeDirectoryPath(marketplace.repoRoot, resolvedTarget, true),
        force,
      });
    } else {
      userRead = readJsoncFile(userSettingsPath, { baseRoot: copilotHome });
      setDirectoryMarketplaceEntry(userRead.data, {
        alias: mpAlias,
        repoRoot: marketplace.repoRoot,
        settingsBaseDir: copilotHome,
        directoryPath: marketplace.repoRoot,
        force,
      });
      validateWriteTargetReady(userSettingsPath, { baseRoot: copilotHome });
    }
    validateWriteTargetReady(repoSettingsPath, { baseRoot: resolvedTarget });

    for (const plugin of selected) {
      repoEnabled[`${plugin.name}@${mpAlias}`] = true;
    }

    if (disablePublished) {
      for (const pubSpec of pubTargets) {
        repoEnabled[pubSpec] = false;
      }
    } else {
      const userEnabled =
        userRead && isPlainObject(userRead.data.enabledPlugins) ? userRead.data.enabledPlugins : {};
      const activePub = [...pubTargets].filter(
        (pubSpec) =>
          repoEnabled[pubSpec] === true ||
          (repoEnabled[pubSpec] !== false && userEnabled[pubSpec] === true)
      );
      if (activePub.length > 0) {
        warnings.push(
          `Published plugin(s) ${activePub.join(', ')} are active. Re-run with --disable-published to avoid duplicate agents and skills.`
        );
      }
    }

    if (userRead) {
      commitSettingsEdit(userSettingsPath, userRead.data, userRead, {
        baseRoot: copilotHome,
        isUserSettings: true,
        dryRun,
        edits,
        warnings,
      });
    }

    commitSettingsEdit(repoSettingsPath, repoRead.data, repoRead, {
      baseRoot: resolvedTarget,
      isUserSettings: false,
      dryRun,
      edits,
      warnings,
    });

    checkGitignoreWarning(resolvedTarget, warnings);

    if (tryRealpath(resolvedTarget) === tryRealpath(marketplace.repoRoot)) {
      warnings.push(
        'Enabling local plugins inside the hve-core checkout itself may duplicate agents, skills, and canvases already loaded by .vscode/settings.json and .github/extensions/. Consider targeting another repository with --target <other-repo> or using --scope user --suppress-in-repo.'
      );
    }
  }

  return {
    marketplace,
    alias: mpAlias,
    scope,
    selfContained,
    targetDir: resolvedTarget,
    selected,
    edits,
    warnings,
  };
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
  if (scope !== 'user' && scope !== 'repo' && scope !== 'all') {
    throw new Error(`Invalid --scope "${scope}" for uninstall. Expected "user", "repo", or "all".`);
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const { selected, hasAll } = resolveRequestedPlugins(marketplace, pluginNames, {
    mode: 'uninstall',
  });
  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const rootNames = marketplace.plugins.filter((p) => p.isRootBundle).map((p) => p.name);
  const copilotHome = getCopilotHome(env);
  const suffix = `@${mpAlias}`;
  const edits = [];
  const warnings = [];
  const removed = [];

  const cleanSettingsFile = (settingsPath, baseRoot, isUser, { suppressionOnly = false } = {}) => {
    const readState = readJsoncFile(settingsPath, { baseRoot });
    if (!readState.exists || !isPlainObject(readState.data.enabledPlugins)) {
      return;
    }

    const enabled = readState.data.enabledPlugins;
    let changed = false;
    const removedNames = [];

    const keysToCheck = hasAll
      ? Object.keys(enabled).filter((key) => key.endsWith(suffix))
      : selected.map((plugin) => `${plugin.name}${suffix}`).filter((key) => Object.hasOwn(enabled, key));

    for (const key of keysToCheck) {
      if (suppressionOnly && enabled[key] !== false) {
        continue;
      }
      const name = key.slice(0, -suffix.length);
      delete enabled[key];
      removed.push({ path: settingsPath, key });
      removedNames.push(name);
      changed = true;
    }

    if (restorePublished && !suppressionOnly) {
      const targetNames = hasAll ? [...new Set(removedNames)] : selected.map((p) => p.name);
      if (
        restoreShadowedPublished(enabled, {
          pluginNames: targetNames,
          rootNames,
          publishedName: marketplace.name,
          alias: mpAlias,
          isUser,
        })
      ) {
        changed = true;
      }
    }

    pruneEmptyObject(readState.data, 'enabledPlugins');

    if (changed) {
      commitSettingsEdit(settingsPath, readState.data, readState, {
        baseRoot,
        isUserSettings: isUser,
        dryRun,
        edits,
        warnings,
      });
    }
  };

  if (scope === 'user' || scope === 'all') {
    cleanSettingsFile(getUserSettingsPath(env), copilotHome, true);
  }
  if (scope === 'repo' || scope === 'all') {
    cleanSettingsFile(getRepoLocalSettingsPath(resolvedTarget), resolvedTarget, false);
  }
  if (
    scope === 'user' ||
    (scope === 'all' && tryRealpath(resolvedTarget) !== tryRealpath(marketplace.repoRoot))
  ) {
    cleanSettingsFile(getRepoLocalSettingsPath(marketplace.repoRoot), marketplace.repoRoot, false, {
      suppressionOnly: true,
    });
  }

  return {
    marketplace,
    alias: mpAlias,
    scope,
    targetDir: resolvedTarget,
    removed,
    edits,
    warnings,
  };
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
    throw new Error(
      `Invalid --scope "${scope}" for marketplace remove. Expected "user", "repo", or "all".`
    );
  }

  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const rootNames = marketplace.plugins.filter((p) => p.isRootBundle).map((p) => p.name);
  const copilotHome = getCopilotHome(env);
  const suffix = `@${mpAlias}`;
  const edits = [];
  const warnings = [];

  const cleanFile = (settingsPath, baseRoot, isUser, { suppressionOnly = false } = {}) => {
    const readState = readJsoncFile(settingsPath, { baseRoot });
    if (!readState.exists) {
      return;
    }

    const { data } = readState;
    let changed = false;
    if (
      !suppressionOnly &&
      isPlainObject(data.extraKnownMarketplaces) &&
      Object.hasOwn(data.extraKnownMarketplaces, mpAlias)
    ) {
      assertAliasMatchesOrForce(
        data.extraKnownMarketplaces[mpAlias],
        mpAlias,
        marketplace.repoRoot,
        isUser ? copilotHome : baseRoot,
        force,
        'remove'
      );
      delete data.extraKnownMarketplaces[mpAlias];
      pruneEmptyObject(data, 'extraKnownMarketplaces');
      changed = true;
    }

    if (isPlainObject(data.enabledPlugins)) {
      const enabled = data.enabledPlugins;
      const removedNames = [];
      for (const key of Object.keys(enabled)) {
        if (!key.endsWith(suffix)) {
          continue;
        }
        if (suppressionOnly && enabled[key] !== false) {
          continue;
        }
        removedNames.push(key.slice(0, -suffix.length));
        delete enabled[key];
        changed = true;
      }

      if (restorePublished && !suppressionOnly) {
        if (
          restoreShadowedPublished(enabled, {
            pluginNames: [...new Set(removedNames)],
            rootNames,
            publishedName: marketplace.name,
            alias: mpAlias,
            isUser,
          })
        ) {
          changed = true;
        }
      }

      pruneEmptyObject(data, 'enabledPlugins');
    }

    if (changed) {
      commitSettingsEdit(settingsPath, data, readState, {
        baseRoot,
        isUserSettings: isUser,
        dryRun,
        edits,
        warnings,
      });
    }
  };

  if (scope === 'user' || scope === 'all') {
    cleanFile(getUserSettingsPath(env), copilotHome, true);
  }
  if (scope === 'repo' || scope === 'all') {
    cleanFile(getRepoLocalSettingsPath(resolvedTarget), resolvedTarget, false);
  }
  if (
    scope === 'user' ||
    (scope === 'all' && tryRealpath(resolvedTarget) !== tryRealpath(marketplace.repoRoot))
  ) {
    cleanFile(getRepoLocalSettingsPath(marketplace.repoRoot), marketplace.repoRoot, false, {
      suppressionOnly: true,
    });
  }

  warnings.push(
    `Note: Other repositories previously configured with --target <other-repo> may still hold "<plugin>@${mpAlias}" entries in their .github/copilot/settings.local.json.`
  );

  return {
    marketplace,
    alias: mpAlias,
    scope,
    targetDir: resolvedTarget,
    edits,
    warnings,
  };
}

export function getStatus({
  repoRoot = DEFAULT_REPO_ROOT,
  targetDir,
  alias,
  env = process.env,
} = {}) {
  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);
  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const copilotHome = getCopilotHome(env);

  const userSettingsPath = getUserSettingsPath(env);
  const repoSettingsPath = getRepoLocalSettingsPath(resolvedTarget);

  const userData = readJsoncFile(userSettingsPath, { baseRoot: copilotHome }).data;
  const repoData = readJsoncFile(repoSettingsPath, { baseRoot: resolvedTarget }).data;

  const userMarketplace =
    isPlainObject(userData.extraKnownMarketplaces) &&
    Object.hasOwn(userData.extraKnownMarketplaces, mpAlias)
      ? userData.extraKnownMarketplaces[mpAlias]
      : null;
  const repoMarketplace =
    isPlainObject(repoData.extraKnownMarketplaces) &&
    Object.hasOwn(repoData.extraKnownMarketplaces, mpAlias)
      ? repoData.extraKnownMarketplaces[mpAlias]
      : null;

  const userEnabled = isPlainObject(userData.enabledPlugins) ? userData.enabledPlugins : {};
  const repoEnabled = isPlainObject(repoData.enabledPlugins) ? repoData.enabledPlugins : {};

  const plugins = marketplace.plugins.map((p) => {
    const localSpec = `${p.name}@${mpAlias}`;
    const pubSpec = `${p.name}@${marketplace.name}`;
    return {
      name: p.name,
      source: p.source,
      isRootBundle: p.isRootBundle,
      version: p.version,
      description: p.description,
      localSpec,
      userEnabled: Object.hasOwn(userEnabled, localSpec) ? userEnabled[localSpec] : null,
      repoEnabled: Object.hasOwn(repoEnabled, localSpec) ? repoEnabled[localSpec] : null,
      publishedUserEnabled: Object.hasOwn(userEnabled, pubSpec) ? userEnabled[pubSpec] : null,
      publishedRepoEnabled: Object.hasOwn(repoEnabled, pubSpec) ? repoEnabled[pubSpec] : null,
    };
  });

  return {
    marketplace: {
      name: marketplace.name,
      alias: mpAlias,
      repoRoot: marketplace.repoRoot,
      manifestPath: marketplace.manifestPath,
    },
    user: {
      settingsPath: userSettingsPath,
      registered: Boolean(userMarketplace),
      source: userMarketplace?.source ?? null,
    },
    repo: {
      targetDir: resolvedTarget,
      settingsPath: repoSettingsPath,
      registered: Boolean(repoMarketplace),
      source: repoMarketplace?.source ?? null,
    },
    plugins,
  };
}

export function resolveCopilotBinary({ env = process.env, platform = process.platform } = {}) {
  const pathEnv = env?.PATH ?? env?.Path ?? '';
  if (typeof pathEnv !== 'string' || !pathEnv.trim()) {
    return null;
  }

  // Only inspect absolute PATH entries; never resolve relative segments or cwd (CWE-427).
  const dirs = pathEnv
    .split(path.delimiter)
    .map((entry) => entry.trim().replace(/^"(.*)"$/, '$1'))
    .filter((entry) => entry.length > 0 && path.isAbsolute(entry));

  // On Windows, resolve only native executable binaries (.exe) to avoid shell-shim (.cmd/.bat) execution.
  const candidates = platform === 'win32' ? ['copilot.exe'] : ['copilot'];

  for (const dir of dirs) {
    for (const fileName of candidates) {
      const fullPath = path.join(dir, fileName);
      try {
        const stat = fs.statSync(fullPath);
        if (!stat.isFile()) {
          continue;
        }
        if (platform !== 'win32') {
          fs.accessSync(fullPath, fs.constants.X_OK);
        }
        return fullPath;
      } catch {
        // Candidate missing or non-executable; try next PATH directory.
      }
    }
  }

  return null;
}

export function verifyWithCli({
  repoRoot = DEFAULT_REPO_ROOT,
  pluginName,
  targetDir,
  alias,
  env = process.env,
  copilotBin,
  execFileSyncFn = childProcess.execFileSync,
  timeoutMs = DEFAULT_CLI_TIMEOUT_MS,
  maxBuffer = DEFAULT_CLI_MAX_BUFFER,
} = {}) {
  const marketplace = loadMarketplace(repoRoot);
  const mpAlias = validateAlias(alias, marketplace.name);

  if (pluginName !== undefined && pluginName !== null) {
    const known = marketplace.plugins.some((p) => p.name === pluginName);
    if (!known) {
      throw new Error(
        `Unknown plugin "${pluginName}" in marketplace "${marketplace.name}". Available plugins: ${marketplace.plugins.map((p) => p.name).join(', ')}`
      );
    }
  }

  const resolvedTarget = validateTargetDir(targetDir || marketplace.repoRoot);
  const repoSettingsPath = getRepoLocalSettingsPath(resolvedTarget);
  const suppressedPlugins = [];
  const repoEnabledLocal = [];
  const repoData = readJsoncFile(repoSettingsPath, { baseRoot: resolvedTarget }).data;
  const repoEnabled = isPlainObject(repoData.enabledPlugins) ? repoData.enabledPlugins : {};
  const suffix = `@${mpAlias}`;
  for (const [key, val] of Object.entries(repoEnabled)) {
    if (!key.endsWith(suffix)) {
      continue;
    }
    const name = key.slice(0, -suffix.length);
    if (pluginName && name !== pluginName) {
      continue;
    }
    if (val === false) {
      suppressedPlugins.push(key);
    } else if (val === true) {
      repoEnabledLocal.push(key);
    }
  }

  const resolvedBin = copilotBin ?? resolveCopilotBinary({ env });
  if (!resolvedBin) {
    throw new Error(
      'Copilot CLI ("copilot") was not found on PATH. Install GitHub Copilot CLI or verify plugins inside VS Code / GitHub Copilot App.'
    );
  }

  const execOpts = {
    cwd: resolvedTarget,
    env,
    encoding: 'utf8',
    stdio: ['pipe', 'pipe', 'pipe'],
    timeout: timeoutMs,
    maxBuffer,
    shell: false,
    windowsHide: true,
  };

  let rawPlugins;
  try {
    rawPlugins = execFileSyncFn(resolvedBin, ['plugin', 'list', '--json'], execOpts);
  } catch (err) {
    const detail = stripVTControlCharacters(String(err?.stderr || err?.message || err)).trim();
    throw new Error(`"copilot plugin list --json" failed in "${resolvedTarget}": ${detail}`);
  }

  let parsedPlugins;
  try {
    parsedPlugins = JSON.parse(rawPlugins);
  } catch (err) {
    throw new Error(`"copilot plugin list --json" returned invalid JSON: ${err.message}`);
  }

  const pluginList = Array.isArray(parsedPlugins)
    ? parsedPlugins
    : isPlainObject(parsedPlugins) && Array.isArray(parsedPlugins.plugins)
      ? parsedPlugins.plugins
      : null;

  if (!pluginList) {
    throw new Error('"copilot plugin list --json" returned an unexpected JSON shape.');
  }

  const matching = pluginList.filter(
    (entry) =>
      isPlainObject(entry) &&
      entry.marketplace === mpAlias &&
      entry.source === 'live' &&
      (!Object.hasOwn(entry, 'enabled') || entry.enabled === true) &&
      (!pluginName || entry.name === pluginName)
  );

  if (matching.length === 0) {
    const suppressionHint =
      suppressedPlugins.length > 0
        ? ` Plugin(s) ${suppressedPlugins.join(', ')} are suppressed in "${repoSettingsPath}" (via --suppress-in-repo). Re-run verify with --target <other-repo> to test live discovery outside this checkout.`
        : repoEnabledLocal.length > 0
          ? ` Note: "${repoSettingsPath}" enables ${repoEnabledLocal.join(', ')}, but Copilot CLI ignores .github/copilot/settings.local.json until "${resolvedTarget}" is trusted in Copilot CLI.`
          : '';
    const targetDesc = pluginName ? `"${pluginName}@${mpAlias}"` : `any live plugin under "${mpAlias}"`;
    throw new Error(
      `Copilot CLI did not discover ${targetDesc} with source "live" in "${resolvedTarget}".${suppressionHint}`
    );
  }

  let skillsOutput = '';
  try {
    skillsOutput = stripVTControlCharacters(
      String(execFileSyncFn(resolvedBin, ['skill', 'list'], execOpts) ?? '')
    );
  } catch (err) {
    const detail = stripVTControlCharacters(String(err?.stderr || err?.message || err)).trim();
    throw new Error(`"copilot skill list" failed in "${resolvedTarget}": ${detail}`);
  }

  return {
    alias: mpAlias,
    copilotBin: resolvedBin,
    targetDir: resolvedTarget,
    matching,
    suppressedPlugins,
    skillsOutput,
  };
}

export function parseCliArgs(argv, env = process.env) {
  let parsed;
  try {
    parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      strict: true,
      options: {
        help: { type: 'boolean', short: 'h', default: false },
        'dry-run': { type: 'boolean', default: env?.npm_config_dry_run === 'true' },
        json: { type: 'boolean', default: false },
        'self-contained': { type: 'boolean', default: false },
        'disable-published': { type: 'boolean', default: false },
        'restore-published': { type: 'boolean', default: false },
        'suppress-in-repo': { type: 'boolean', default: false },
        force: { type: 'boolean', default: false },
        scope: { type: 'string' },
        target: { type: 'string' },
        alias: { type: 'string' },
        repo: { type: 'string' },
      },
    });
  } catch (err) {
    if (
      err?.code === 'ERR_PARSE_ARGS_INVALID_OPTION_VALUE' ||
      err?.code === 'ERR_PARSE_ARGS_OPTION_VALUE_REQUIRED'
    ) {
      throw new Error(`${err.message} (option requires a value).`);
    }
    throw err;
  }

  const { values, positionals } = parsed;
  for (const name of ['scope', 'target', 'alias', 'repo']) {
    if (values[name] !== undefined && (values[name] === '' || values[name].startsWith('-'))) {
      throw new Error(`Option --${name} requires a value.`);
    }
  }

  const flags = {
    help: values.help,
    dryRun: values['dry-run'],
    json: values.json,
    selfContained: values['self-contained'],
    disablePublished: values['disable-published'],
    restorePublished: values['restore-published'],
    suppressInRepo: values['suppress-in-repo'],
    force: values.force,
    ...(values.scope !== undefined ? { scope: values.scope } : {}),
    ...(values.target !== undefined ? { target: values.target } : {}),
    ...(values.alias !== undefined ? { alias: values.alias } : {}),
    ...(values.repo !== undefined ? { repo: values.repo } : {}),
  };

  return { positionals, flags };
}

function formatState(value) {
  if (value === true) return 'enabled';
  if (value === false) return 'disabled';
  return '-';
}

function printWarnings(warnings) {
  for (const warning of warnings ?? []) {
    console.warn(`Warning: ${warning}`);
  }
}

function printDryRunOrEdits(edits, dryRun) {
  if (dryRun) {
    if (edits.length === 0) {
      console.log('[dry-run] No settings files would be modified.');
      return;
    }
    for (const edit of edits) {
      console.log(`[dry-run] Would write ${edit.path}:`);
      process.stdout.write(edit.serialized);
    }
    return;
  }

  if (edits.length === 0) {
    console.log('No settings files were modified.');
    return;
  }
  for (const edit of edits) {
    console.log(`Updated ${edit.path}`);
    if (edit.backupCreated && edit.backupPath) {
      console.log(`Saved backup ${edit.backupPath}`);
    }
  }
}

function formatStatusText(status) {
  const lines = [];
  lines.push(`Marketplace: ${status.marketplace.name} (local alias: ${status.marketplace.alias})`);
  lines.push(`Checkout:    ${status.marketplace.repoRoot}`);
  lines.push(
    `User marketplace: ${status.user.registered ? `registered (${status.user.source?.path ?? status.user.source?.source})` : 'not registered'} [${status.user.settingsPath}]`
  );
  lines.push(
    `Repo marketplace: ${status.repo.registered ? `registered (${status.repo.source?.path ?? status.repo.source?.source})` : 'not registered'} [${status.repo.settingsPath}]`
  );
  lines.push('');
  lines.push('Plugins:');
  for (const plugin of status.plugins) {
    const kind = plugin.isRootBundle ? 'root bundle' : 'focused';
    const localUser = formatState(plugin.userEnabled);
    const localRepo = plugin.repoEnabled === false ? 'suppressed' : formatState(plugin.repoEnabled);
    const pubUser = formatState(plugin.publishedUserEnabled);
    const pubRepo = formatState(plugin.publishedRepoEnabled);
    lines.push(
      `  - ${plugin.name} (${kind}, ${plugin.source}) | local user=${localUser}, repo=${localRepo} | published user=${pubUser}, repo=${pubRepo}`
    );
  }
  return lines.join('\n');
}

function runCli(argv = process.argv.slice(2), env = process.env) {
  const { positionals, flags } = parseCliArgs(argv, env);
  if (flags.help || positionals.length === 0) {
    console.log(USAGE);
    return 0;
  }

  const [cmd, ...rest] = positionals;
  const repoRoot = flags.repo ? path.resolve(flags.repo) : DEFAULT_REPO_ROOT;

  if (cmd === 'list') {
    const status = getStatus({
      repoRoot,
      targetDir: flags.target,
      alias: flags.alias,
      env,
    });
    if (flags.json) {
      console.log(JSON.stringify(status, null, 2));
    } else {
      console.log(formatStatusText(status));
    }
    return 0;
  }

  if (cmd === 'marketplace') {
    const [subcmd, ...extraArgs] = rest;
    if (extraArgs.length > 0) {
      throw new Error(`Unexpected extra arguments for "marketplace ${subcmd}": ${extraArgs.join(' ')}`);
    }
    if (subcmd === 'add') {
      const res = addLocalMarketplace({
        repoRoot,
        scope: flags.scope ?? 'user',
        targetDir: flags.target,
        alias: flags.alias,
        selfContained: flags.selfContained,
        force: flags.force,
        dryRun: flags.dryRun,
        env,
      });
      printDryRunOrEdits(res.edits, flags.dryRun);
      printWarnings(res.warnings);
      return 0;
    }
    if (subcmd === 'remove') {
      const res = removeLocalMarketplace({
        repoRoot,
        scope: flags.scope ?? 'all',
        targetDir: flags.target,
        alias: flags.alias,
        restorePublished: flags.restorePublished,
        force: flags.force,
        dryRun: flags.dryRun,
        env,
      });
      printDryRunOrEdits(res.edits, flags.dryRun);
      printWarnings(res.warnings);
      return 0;
    }
    throw new Error(
      `Unknown marketplace subcommand "${String(subcmd ?? '')}". Expected "add" or "remove".`
    );
  }

  if (cmd === 'install') {
    const res = installLocalPlugins({
      repoRoot,
      pluginNames: rest,
      scope: flags.scope ?? 'user',
      targetDir: flags.target,
      alias: flags.alias,
      selfContained: flags.selfContained,
      disablePublished: flags.disablePublished,
      suppressInRepo: flags.suppressInRepo,
      force: flags.force,
      dryRun: flags.dryRun,
      env,
    });
    printDryRunOrEdits(res.edits, flags.dryRun);
    printWarnings(res.warnings);
    return 0;
  }

  if (cmd === 'uninstall') {
    const res = uninstallLocalPlugins({
      repoRoot,
      pluginNames: rest,
      scope: flags.scope ?? 'user',
      targetDir: flags.target,
      alias: flags.alias,
      restorePublished: flags.restorePublished,
      dryRun: flags.dryRun,
      env,
    });
    printDryRunOrEdits(res.edits, flags.dryRun);
    printWarnings(res.warnings);
    return 0;
  }

  if (cmd === 'verify') {
    if (rest.length > 1) {
      throw new Error(`"verify" accepts at most one plugin name; got: ${rest.join(' ')}`);
    }
    const res = verifyWithCli({
      repoRoot,
      pluginName: rest[0],
      targetDir: flags.target,
      alias: flags.alias,
      env,
    });
    console.log(`Live plugins discovered under "${res.alias}" in ${res.targetDir}:`);
    for (const plugin of res.matching) {
      console.log(`  - ${plugin.name}@${plugin.marketplace} (source=${plugin.source})`);
    }
    if (res.skillsOutput.trim()) {
      console.log('');
      console.log('Discovered skills:');
      console.log(res.skillsOutput.trimEnd());
    }
    return 0;
  }

  throw new Error(`Unknown command "${cmd}". Run with --help to see available commands.`);
}

const isEntryPoint =
  process.argv[1] && tryRealpath(process.argv[1]) === tryRealpath(fileURLToPath(import.meta.url));

if (isEntryPoint) {
  try {
    process.exitCode = runCli();
  } catch (err) {
    console.error(`Error: ${err instanceof Error ? err.message : String(err)}`);
    process.exitCode = 1;
  }
}
