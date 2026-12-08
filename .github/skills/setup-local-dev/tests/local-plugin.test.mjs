// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import childProcess from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  DEFAULT_REPO_ROOT,
  MAX_FILE_BYTES,
  addLocalMarketplace,
  computeDirectoryPath,
  getRepoLocalSettingsPath,
  getStatus,
  getUserSettingsPath,
  installLocalPlugins,
  isLocalSettingsIgnored,
  loadMarketplace,
  parseCliArgs,
  readJsoncFile,
  removeLocalMarketplace,
  resolveCopilotBinary,
  stripJsonc,
  uninstallLocalPlugins,
  validateAlias,
  verifyWithCli,
  writeJsonAtomic,
} from '../scripts/local-plugin.mjs';

const TEST_DIR = path.dirname(fileURLToPath(import.meta.url));
const SKILL_DIR = path.resolve(TEST_DIR, '..');
const SCRIPT_PATH = path.join(SKILL_DIR, 'scripts', 'local-plugin.mjs');
const REPO_ROOT = path.resolve(SKILL_DIR, '../../..');

function makeTempDir(t, prefix = 'setup-local-dev-') {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  t.after(() => {
    fs.rmSync(dir, { recursive: true, force: true });
  });
  return dir;
}

function makeEnv(copilotHome, extra = {}) {
  const env = { ...process.env, COPILOT_HOME: copilotHome, ...extra };
  if (!Object.hasOwn(extra, 'npm_config_dry_run')) {
    delete env.npm_config_dry_run;
  }
  return env;
}

function runCliSubprocess(args, { env, cwd } = {}) {
  const mergedEnv = { ...process.env, ...env };
  if (!env || !Object.hasOwn(env, 'npm_config_dry_run')) {
    delete mergedEnv.npm_config_dry_run;
  }
  return childProcess.spawnSync(process.execPath, [SCRIPT_PATH, ...args], {
    env: mergedEnv,
    cwd: cwd ?? SKILL_DIR,
    encoding: 'utf8',
    timeout: 15_000,
  });
}

function writeJson(filePath, value) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`, 'utf8');
}

function createFixtureRepo(
  rootDir,
  {
    name = 'hve-core',
    plugins = [
      { name: 'hve-core', source: '.', version: '1.0.0', description: 'Root bundle' },
      { name: 'hve-base', source: './.github/plugins/base', version: '1.0.0', description: 'Base plugin' },
      { name: 'hve-sdlc', source: './.github/plugins/sdlc', version: '1.0.0', description: 'SDLC plugin' },
      { name: 'hve-sdlc-git', source: './.github/plugins/sdlc-git', version: '1.0.0', description: 'Git plugin' },
      {
        name: 'hve-project-planning',
        source: './.github/plugins/project-planning',
        version: '1.0.0',
        description: 'Planning plugin',
      },
    ],
    gitignore = '.github/copilot/settings.local.json\n.github/copilot/settings.local.json.bak\n',
    skipManifestFor = new Set(),
  } = {}
) {
  fs.mkdirSync(path.join(rootDir, '.github', 'plugin'), { recursive: true });
  writeJson(path.join(rootDir, '.github', 'plugin', 'marketplace.json'), {
    name,
    owner: { name: 'Fixture Owner' },
    metadata: { description: `${name} fixture`, version: '1.0.0' },
    plugins,
  });

  for (const plugin of plugins) {
    if (
      typeof plugin?.source !== 'string' ||
      path.isAbsolute(plugin.source) ||
      plugin.source.split(/[\\/]/).includes('..')
    ) {
      continue;
    }
    const pluginDir = path.resolve(rootDir, plugin.source);
    fs.mkdirSync(pluginDir, { recursive: true });
    if (!skipManifestFor.has(plugin.name)) {
      writeJson(path.join(pluginDir, 'plugin.json'), {
        name: plugin.name,
        version: plugin.version ?? '1.0.0',
        description: plugin.description ?? '',
      });
    }
  }

  if (typeof gitignore === 'string') {
    fs.writeFileSync(path.join(rootDir, '.gitignore'), gitignore, 'utf8');
  }

  return rootDir;
}

function trySymlink(t, target, linkPath, type = 'file') {
  try {
    fs.symlinkSync(target, linkPath, type);
    return true;
  } catch (err) {
    if (process.platform === 'win32' && (err?.code === 'EPERM' || err?.code === 'EACCES')) {
      t.skip('Symlink creation requires elevated privileges on this Windows host');
      return false;
    }
    throw err;
  }
}

function initGitRepo(dir) {
  childProcess.execFileSync('git', ['init', '-q'], {
    cwd: dir,
    stdio: 'ignore',
    timeout: 10_000,
  });
}

function writeTrustedFolders(copilotHome, folders) {
  const expanded = [];
  for (const folder of folders) {
    const resolved = path.resolve(folder);
    expanded.push(resolved);
    try {
      const real = fs.realpathSync(resolved);
      if (real !== resolved) {
        expanded.push(real);
      }
    } catch {
      // Ignore realpath failure on non-existent paths.
    }
  }
  writeJson(path.join(copilotHome, 'config.json'), {
    trusted_folders: [...new Set(expanded)],
  });
}

function runCopilotCli(copilotBin, args, { cwd, env }) {
  return childProcess.execFileSync(copilotBin, args, {
    cwd,
    env,
    encoding: 'utf8',
    stdio: ['pipe', 'pipe', 'pipe'],
    timeout: 30_000,
    maxBuffer: 1024 * 1024,
    shell: false,
    windowsHide: true,
  });
}

describe('stripJsonc', () => {
  it('strips UTF-8 BOM, line comments, block comments, and trailing commas', () => {
    const input = `\uFEFF{
      // top-level line comment
      "url": "https://example.com/a//b/*not-comment*/",
      /* multi-line
         block comment */
      "escaped": "quote \\" // still string /* still */ and slash \\\\", // inline comment
      "list": [
        1,
        "a, ]", // comma inside string stays
        2, /* trailing comment */
      ],
      "nested": {
        "flag": true,
      },
    }`;

    const parsed = JSON.parse(stripJsonc(input));
    assert.deepEqual(parsed, {
      url: 'https://example.com/a//b/*not-comment*/',
      escaped: 'quote " // still string /* still */ and slash \\',
      list: [1, 'a, ]', 2],
      nested: { flag: true },
    });
  });

  it('throws SyntaxError on an unterminated block comment', () => {
    assert.throws(
      () => stripJsonc('{\n  /* never closed\n  "a": 1\n}'),
      (err) => err instanceof SyntaxError && /Unterminated block comment/i.test(err.message)
    );
  });

  it('reads missing and comment-bearing JSONC files via readJsoncFile and writes atomically via writeJsonAtomic', (t) => {
    const tmp = makeTempDir(t);
    const settingsFile = path.join(tmp, 'settings.json');

    const missing = readJsoncFile(settingsFile, { baseRoot: tmp });
    assert.deepEqual(missing, { exists: false, data: {}, hasComments: false, raw: '' });

    const dryRes = writeJsonAtomic(settingsFile, { ok: true }, { baseRoot: tmp, dryRun: true });
    assert.equal(dryRes.written, false);
    assert.equal(dryRes.dryRun, true);
    assert.equal(fs.existsSync(settingsFile), false);

    const writeRes = writeJsonAtomic(
      settingsFile,
      { ok: true },
      { baseRoot: tmp, isUserSettings: true }
    );
    assert.equal(writeRes.written, true);
    assert.deepEqual(readJsoncFile(settingsFile, { baseRoot: tmp }).data, { ok: true });
  });
});

describe('marketplace add and remove', () => {
  it('preserves unrelated keys, marketplaces, and plugins while creating mode-0600 backups once on POSIX', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const copilotHome = path.join(tmp, 'copilot-home');
    const env = makeEnv(copilotHome);
    const settingsPath = getUserSettingsPath(env);
    const bakPath = `${settingsPath}.bak`;

    const initialRaw = `{
      // developer comment
      "theme": "dark",
      "trusted_folders": ["/work/a"],
      "extraKnownMarketplaces": {
        "hve-core": { "source": { "source": "github", "repo": "microsoft/hve-core" } },
        "custom-mp": { "source": { "source": "directory", "path": "/opt/custom" } }
      },
      "enabledPlugins": {
        "hve-base@hve-core": true,
        "helper@custom-mp": true
      }
    }\n`;
    fs.mkdirSync(copilotHome, { recursive: true });
    fs.writeFileSync(settingsPath, initialRaw, 'utf8');

    const addRes = addLocalMarketplace({ repoRoot: repo, env });
    assert.equal(addRes.alias, 'hve-core-local');
    assert.equal(addRes.edits.length, 1);
    assert.equal(addRes.edits[0].backupCreated, true);
    assert.equal(addRes.edits[0].backupPath, bakPath);
    assert.ok(addRes.warnings.some((w) => w.includes('Comments')));
    assert.equal(fs.readFileSync(bakPath, 'utf8'), initialRaw);

    if (process.platform !== 'win32') {
      assert.equal(fs.statSync(bakPath).mode & 0o777, 0o600);
      assert.equal(fs.statSync(settingsPath).mode & 0o777, 0o600);
    }

    const afterAdd = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(afterAdd.theme, 'dark');
    assert.deepEqual(afterAdd.trusted_folders, ['/work/a']);
    assert.deepEqual(afterAdd.extraKnownMarketplaces['hve-core'], {
      source: { source: 'github', repo: 'microsoft/hve-core' },
    });
    assert.deepEqual(afterAdd.extraKnownMarketplaces['custom-mp'], {
      source: { source: 'directory', path: '/opt/custom' },
    });
    assert.deepEqual(afterAdd.extraKnownMarketplaces['hve-core-local'], {
      source: { source: 'directory', path: repo },
    });
    assert.deepEqual(afterAdd.enabledPlugins, {
      'hve-base@hve-core': true,
      'helper@custom-mp': true,
    });

    // Adding comments back and rewriting again must NOT overwrite the existing .bak file.
    fs.writeFileSync(settingsPath, `// second comment\n${JSON.stringify(afterAdd, null, 2)}\n`, 'utf8');
    const secondAdd = addLocalMarketplace({ repoRoot: repo, env });
    assert.equal(secondAdd.edits[0].backupCreated, false);
    assert.equal(fs.readFileSync(bakPath, 'utf8'), initialRaw);

    const remRes = removeLocalMarketplace({ repoRoot: repo, env });
    assert.ok(remRes.warnings.some((w) => w.includes('--target')));

    const afterRemove = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(afterRemove.theme, 'dark');
    assert.deepEqual(afterRemove.trusted_folders, ['/work/a']);
    assert.equal(Object.hasOwn(afterRemove.extraKnownMarketplaces, 'hve-core-local'), false);
    assert.deepEqual(afterRemove.extraKnownMarketplaces['hve-core'], {
      source: { source: 'github', repo: 'microsoft/hve-core' },
    });
    assert.deepEqual(afterRemove.enabledPlugins, {
      'hve-base@hve-core': true,
      'helper@custom-mp': true,
    });
  });

  it('guards against overwriting or removing non-directory and other-checkout aliases without --force', (t) => {
    const tmp = makeTempDir(t);
    const repoA = createFixtureRepo(path.join(tmp, 'repo-a'));
    const repoB = createFixtureRepo(path.join(tmp, 'repo-b'));
    const copilotHome = path.join(tmp, 'copilot-home');
    const env = makeEnv(copilotHome);
    const settingsPath = getUserSettingsPath(env);

    // Non-directory alias collision
    const nonDirConfig = {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'github', repo: 'someone/fork' } },
      },
    };
    writeJson(settingsPath, nonDirConfig);
    const nonDirBytes = fs.readFileSync(settingsPath);

    assert.throws(() => addLocalMarketplace({ repoRoot: repoA, env }), /non-directory source/);
    assert.deepEqual(fs.readFileSync(settingsPath), nonDirBytes);

    assert.throws(() => removeLocalMarketplace({ repoRoot: repoA, env }), /non-directory source/);
    assert.deepEqual(fs.readFileSync(settingsPath), nonDirBytes);

    // Succeeds with --force
    addLocalMarketplace({ repoRoot: repoA, force: true, env });
    assert.deepEqual(JSON.parse(fs.readFileSync(settingsPath, 'utf8')).extraKnownMarketplaces['hve-core-local'], {
      source: { source: 'directory', path: repoA },
    });

    // Different checkout collision on add and remove
    const repoABytes = fs.readFileSync(settingsPath);
    assert.throws(() => addLocalMarketplace({ repoRoot: repoB, env }), /different repository checkout/);
    assert.deepEqual(fs.readFileSync(settingsPath), repoABytes);

    assert.throws(() => removeLocalMarketplace({ repoRoot: repoB, env }), /different repository checkout/);
    assert.deepEqual(fs.readFileSync(settingsPath), repoABytes);

    // Relative "." path inside global user settings must not falsely match marketplace.repoRoot
    writeJson(settingsPath, {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: '.' } },
      },
    });
    assert.throws(() => addLocalMarketplace({ repoRoot: repoA, env }), /different repository checkout/);
    assert.throws(() => removeLocalMarketplace({ repoRoot: repoA, env }), /different repository checkout/);

    // Overwrite and remove succeed with --force
    addLocalMarketplace({ repoRoot: repoB, force: true, env });
    assert.equal(
      JSON.parse(fs.readFileSync(settingsPath, 'utf8')).extraKnownMarketplaces['hve-core-local'].source.path,
      repoB
    );
    removeLocalMarketplace({ repoRoot: repoA, force: true, env });
    const pruned = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.deepEqual(pruned, {});
  });

  it('prunes empty extraKnownMarketplaces and enabledPlugins while preserving unrelated keys', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const copilotHome = path.join(tmp, 'copilot-home');
    const env = makeEnv(copilotHome);
    const settingsPath = getUserSettingsPath(env);

    writeJson(settingsPath, { model: 'gpt-5' });
    installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], env });
    removeLocalMarketplace({ repoRoot: repo, env });

    const finalData = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.deepEqual(finalData, { model: 'gpt-5' });
    assert.equal(Object.hasOwn(finalData, 'extraKnownMarketplaces'), false);
    assert.equal(Object.hasOwn(finalData, 'enabledPlugins'), false);
  });
});

describe('fail-closed error handling', () => {
  it('fails closed with zero writes for malformed JSONC, non-object JSON, oversized files, and bad property shapes', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));

    const badPayloads = [
      { label: 'malformed JSONC', content: '{ "theme": "dark", ', pattern: /Failed to parse settings file/ },
      { label: 'unclosed block comment', content: '{ /* open }', pattern: /Failed to parse settings file/ },
      { label: 'JSON array', content: '["not", "an", "object"]\n', pattern: /Expected top-level JSON object/ },
      { label: 'JSON primitive string', content: '"just a string"\n', pattern: /Expected top-level JSON object/ },
      { label: 'JSON null', content: 'null\n', pattern: /Expected top-level JSON object/ },
      {
        label: 'oversized (>1 MiB)',
        content: `{"pad":"${'a'.repeat(MAX_FILE_BYTES + 16)}"}`,
        pattern: /File exceeds/,
      },
      {
        label: 'non-object extraKnownMarketplaces',
        content: '{"extraKnownMarketplaces": []}\n',
        pattern: /Expected "extraKnownMarketplaces" to be a JSON object/,
      },
      {
        label: 'non-object enabledPlugins',
        content: '{"enabledPlugins": "invalid"}\n',
        pattern: /Expected "enabledPlugins" to be a JSON object/,
      },
    ];

    for (const [idx, tc] of badPayloads.entries()) {
      const copilotHome = path.join(tmp, `home-${idx}`);
      const env = makeEnv(copilotHome);
      const settingsPath = getUserSettingsPath(env);
      fs.mkdirSync(copilotHome, { recursive: true });
      fs.writeFileSync(settingsPath, tc.content, 'utf8');
      const beforeBytes = fs.readFileSync(settingsPath);

      assert.throws(() => addLocalMarketplace({ repoRoot: repo, env }), tc.pattern, tc.label);
      assert.deepEqual(fs.readFileSync(settingsPath), beforeBytes, `${tc.label}: settings unchanged`);
      assert.equal(fs.existsSync(`${settingsPath}.bak`), false, `${tc.label}: no .bak created`);
    }
  });

  it('rejects unknown plugins, colliding aliases, and invalid alias characters without touching settings', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const copilotHome = path.join(tmp, 'copilot-home');
    const env = makeEnv(copilotHome);
    const settingsPath = getUserSettingsPath(env);
    writeJson(settingsPath, { keep: true });
    const beforeBytes = fs.readFileSync(settingsPath);

    assert.throws(
      () => installLocalPlugins({ repoRoot: repo, pluginNames: ['does-not-exist'], env }),
      /Unknown plugin "does-not-exist"/
    );
    assert.throws(
      () => uninstallLocalPlugins({ repoRoot: repo, pluginNames: ['does-not-exist'], env }),
      /Unknown plugin "does-not-exist"/
    );
    assert.throws(
      () => addLocalMarketplace({ repoRoot: repo, alias: 'hve-core', env }),
      /collides with published marketplace "hve-core"/
    );

    for (const badAlias of ['UpperCase', '-starts-dash', 'has space', 'a/b', '', 'a'.repeat(65)]) {
      assert.throws(
        () => validateAlias(badAlias, 'hve-core'),
        /Invalid --alias/,
        `alias "${badAlias}" should fail`
      );
      assert.throws(
        () => addLocalMarketplace({ repoRoot: repo, alias: badAlias, env }),
        /Invalid --alias/,
        `addLocalMarketplace alias "${badAlias}" should fail`
      );
    }

    assert.deepEqual(fs.readFileSync(settingsPath), beforeBytes);
  });

  it('rejects marketplace.json source path escapes and missing or non-regular plugin manifests', (t) => {
    const tmp = makeTempDir(t);

    // Relative .. escape
    const dotDotRepo = createFixtureRepo(path.join(tmp, 'dotdot'), {
      plugins: [{ name: 'escape-plugin', source: '../outside' }],
    });
    assert.throws(() => loadMarketplace(dotDotRepo), /escapes the repository root/);

    // Nested .. escape
    const nestedDotDotRepo = createFixtureRepo(path.join(tmp, 'nested-dotdot'), {
      plugins: [{ name: 'escape-plugin', source: '.github/../../outside' }],
    });
    assert.throws(() => loadMarketplace(nestedDotDotRepo), /escapes the repository root/);

    // Absolute source path
    const absRepo = createFixtureRepo(path.join(tmp, 'abs-source'), {
      plugins: [{ name: 'abs-plugin', source: path.join(tmp, 'elsewhere') }],
    });
    assert.throws(() => loadMarketplace(absRepo), /must be relative to the repository root/);

    // Missing regular-file manifest
    const missingManifestRepo = createFixtureRepo(path.join(tmp, 'missing-manifest'), {
      plugins: [{ name: 'no-manifest', source: './.github/plugins/no-manifest' }],
      skipManifestFor: new Set(['no-manifest']),
    });
    assert.throws(() => loadMarketplace(missingManifestRepo), /does not contain a valid regular-file plugin manifest/);

    // Directory masquerading as plugin.json
    const dirManifestRepo = createFixtureRepo(path.join(tmp, 'dir-manifest'), {
      plugins: [{ name: 'dir-manifest', source: './.github/plugins/dir-manifest' }],
      skipManifestFor: new Set(['dir-manifest']),
    });
    fs.mkdirSync(path.join(dirManifestRepo, '.github', 'plugins', 'dir-manifest', 'plugin.json'), {
      recursive: true,
    });
    assert.throws(() => loadMarketplace(dirManifestRepo), /Not a regular file/);
  });

  it('rejects symlinked settings files, parent directories, backup files, and target directories', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));

    // 1. Symlinked settings.json target
    const decoySettings = path.join(tmp, 'decoy-settings.json');
    fs.writeFileSync(decoySettings, '{"decoy":true}\n', 'utf8');
    const homeWithLinkedFile = path.join(tmp, 'home-linked-file');
    fs.mkdirSync(homeWithLinkedFile, { recursive: true });
    if (!trySymlink(t, decoySettings, path.join(homeWithLinkedFile, 'settings.json'), 'file')) {
      return;
    }
    assert.throws(
      () => addLocalMarketplace({ repoRoot: repo, env: makeEnv(homeWithLinkedFile) }),
      /symbolic link/i
    );
    assert.equal(fs.readFileSync(decoySettings, 'utf8'), '{"decoy":true}\n');

    // 2. Symlinked COPILOT_HOME parent directory
    const realHome = path.join(tmp, 'real-home');
    fs.mkdirSync(realHome, { recursive: true });
    const linkedHome = path.join(tmp, 'linked-home');
    if (!trySymlink(t, realHome, linkedHome, 'dir')) {
      return;
    }
    assert.throws(
      () => addLocalMarketplace({ repoRoot: repo, env: makeEnv(linkedHome) }),
      /symbolic link/i
    );
    assert.equal(fs.existsSync(path.join(realHome, 'settings.json')), false);

    // 3. Symlinked .github/copilot parent directory in target repo
    const targetRepo = path.join(tmp, 'target-repo');
    fs.mkdirSync(path.join(targetRepo, '.github'), { recursive: true });
    const outsideDir = path.join(tmp, 'outside-dir');
    fs.mkdirSync(outsideDir, { recursive: true });
    if (!trySymlink(t, outsideDir, path.join(targetRepo, '.github', 'copilot'), 'dir')) {
      return;
    }
    assert.throws(
      () =>
        installLocalPlugins({
          repoRoot: repo,
          pluginNames: ['hve-base'],
          scope: 'repo',
          targetDir: targetRepo,
          selfContained: true,
          env: makeEnv(path.join(tmp, 'unused-home')),
        }),
      /symbolic link/i
    );
    assert.equal(fs.existsSync(path.join(outsideDir, 'settings.local.json')), false);

    // 4. Symlinked .bak path
    const homeWithLinkedBak = path.join(tmp, 'home-linked-bak');
    fs.mkdirSync(homeWithLinkedBak, { recursive: true });
    const decoyBak = path.join(tmp, 'decoy.bak');
    fs.writeFileSync(decoyBak, 'keep-me\n', 'utf8');
    const settingsWithComments = path.join(homeWithLinkedBak, 'settings.json');
    fs.writeFileSync(settingsWithComments, '// comment\n{"a":1}\n', 'utf8');
    if (!trySymlink(t, decoyBak, `${settingsWithComments}.bak`, 'file')) {
      return;
    }
    assert.throws(
      () => addLocalMarketplace({ repoRoot: repo, env: makeEnv(homeWithLinkedBak) }),
      /symbolic link backup file/i
    );
    assert.equal(fs.readFileSync(decoyBak, 'utf8'), 'keep-me\n');
    assert.equal(fs.readFileSync(settingsWithComments, 'utf8'), '// comment\n{"a":1}\n');

    // 5. Symlinked plugin manifest file inside marketplace
    const linkedManifestRepo = createFixtureRepo(path.join(tmp, 'linked-manifest-repo'), {
      plugins: [{ name: 'sym-plugin', source: './.github/plugins/sym' }],
      skipManifestFor: new Set(['sym-plugin']),
    });
    const externalManifest = path.join(tmp, 'external-plugin.json');
    writeJson(externalManifest, { name: 'sym-plugin', version: '1.0.0' });
    if (
      !trySymlink(
        t,
        externalManifest,
        path.join(linkedManifestRepo, '.github', 'plugins', 'sym', 'plugin.json'),
        'file'
      )
    ) {
      return;
    }
    assert.throws(() => loadMarketplace(linkedManifestRepo), /symbolic link/i);

    // 6. Symlinked --target directory
    const realTarget = path.join(tmp, 'real-target');
    fs.mkdirSync(realTarget, { recursive: true });
    const linkedTarget = path.join(tmp, 'linked-target');
    if (!trySymlink(t, realTarget, linkedTarget, 'dir')) {
      return;
    }
    assert.throws(
      () =>
        installLocalPlugins({
          repoRoot: repo,
          pluginNames: ['hve-base'],
          scope: 'repo',
          targetDir: linkedTarget,
          selfContained: true,
          env: makeEnv(path.join(tmp, 'unused-home-2')),
        }),
      /symbolic link target directory/i
    );
    assert.equal(fs.existsSync(getRepoLocalSettingsPath(realTarget)), false);
  });
});

describe('mutual exclusion and install/uninstall all', () => {
  it('installs only focused non-root plugins for "install all"', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));

    installLocalPlugins({ repoRoot: repo, pluginNames: ['all'], env });
    const data = JSON.parse(fs.readFileSync(getUserSettingsPath(env), 'utf8'));

    assert.equal(data.enabledPlugins['hve-core@hve-core-local'], undefined);
    assert.equal(data.enabledPlugins['hve-base@hve-core-local'], true);
    assert.equal(data.enabledPlugins['hve-sdlc@hve-core-local'], true);
    assert.equal(data.enabledPlugins['hve-sdlc-git@hve-core-local'], true);
    assert.equal(data.enabledPlugins['hve-project-planning@hve-core-local'], true);
  });

  it('fails closed when combining root hve-core with focused plugins in one call or against existing state', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));
    const settingsPath = getUserSettingsPath(env);

    // Single call combining root + focused
    assert.throws(
      () => installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-core', 'hve-base'], env }),
      /Cannot combine root bundle "hve-core" with focused plugin/
    );
    assert.equal(fs.existsSync(settingsPath), false);

    // Single call combining root + all
    assert.throws(
      () => installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-core', 'all'], env }),
      /Cannot combine root bundle "hve-core" with focused plugin/
    );
    assert.equal(fs.existsSync(settingsPath), false);

    // Focused already enabled -> adding root fails closed
    installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], env });
    const afterFocused = fs.readFileSync(settingsPath);
    assert.throws(
      () => installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-core'], env }),
      /Cannot combine root bundle "hve-core" with focused plugin/
    );
    assert.deepEqual(fs.readFileSync(settingsPath), afterFocused);

    // Root already enabled -> adding focused fails closed
    uninstallLocalPlugins({ repoRoot: repo, pluginNames: ['all'], env });
    installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-core'], env });
    const afterRoot = fs.readFileSync(settingsPath);
    assert.throws(
      () => installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], env }),
      /Cannot combine root bundle "hve-core" with focused plugin/
    );
    assert.deepEqual(fs.readFileSync(settingsPath), afterRoot);

    // Repo scope mutual exclusion
    const peerRepo = path.join(tmp, 'peer-repo');
    fs.mkdirSync(peerRepo, { recursive: true });
    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-core'],
      scope: 'repo',
      targetDir: peerRepo,
      selfContained: true,
      env,
    });
    const repoSettingsPath = getRepoLocalSettingsPath(peerRepo);
    const repoBefore = fs.readFileSync(repoSettingsPath);
    assert.throws(
      () =>
        installLocalPlugins({
          repoRoot: repo,
          pluginNames: ['hve-sdlc'],
          scope: 'repo',
          targetDir: peerRepo,
          selfContained: true,
          env,
        }),
      /Cannot combine root bundle "hve-core" with focused plugin/
    );
    assert.deepEqual(fs.readFileSync(repoSettingsPath), repoBefore);
  });

  it('removes all *@<alias> entries and --suppress-in-repo entries on "uninstall all"', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));
    const userSettingsPath = getUserSettingsPath(env);
    const repoSettingsPath = getRepoLocalSettingsPath(repo);

    writeJson(userSettingsPath, {
      enabledPlugins: {
        'keep@other-mp': true,
        'stale-old@hve-core-local': true,
      },
    });
    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base', 'hve-sdlc'],
      scope: 'user',
      suppressInRepo: true,
      env,
    });

    assert.equal(
      JSON.parse(fs.readFileSync(repoSettingsPath, 'utf8')).enabledPlugins['hve-base@hve-core-local'],
      false
    );

    uninstallLocalPlugins({ repoRoot: repo, pluginNames: ['all'], scope: 'user', env });

    const userAfter = JSON.parse(fs.readFileSync(userSettingsPath, 'utf8'));
    assert.deepEqual(userAfter.enabledPlugins, { 'keep@other-mp': true });
    const repoAfter = JSON.parse(fs.readFileSync(repoSettingsPath, 'utf8'));
    assert.deepEqual(repoAfter, {});
  });
});

describe('shadow/restore, suppression, and warnings', () => {
  it('shadows and restores published plugins in user scope without activating uninstalled or unrelated disabled ones', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));
    const settingsPath = getUserSettingsPath(env);

    // Note: hve-sdlc-git@hve-core is absent (never installed); hve-project-planning@hve-core was already false.
    writeJson(settingsPath, {
      extraKnownMarketplaces: {
        'hve-core': { source: { source: 'github', repo: 'microsoft/hve-core' } },
      },
      enabledPlugins: {
        'hve-core@hve-core': true,
        'hve-base@hve-core': true,
        'hve-sdlc@hve-core': true,
        'hve-project-planning@hve-core': false,
      },
    });

    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base', 'hve-sdlc', 'hve-sdlc-git'],
      disablePublished: true,
      env,
    });

    let data = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(data.enabledPlugins['hve-core@hve-core'], false);
    assert.equal(data.enabledPlugins['hve-base@hve-core'], false);
    assert.equal(data.enabledPlugins['hve-sdlc@hve-core'], false);
    assert.equal(data.enabledPlugins['hve-project-planning@hve-core'], false);
    assert.equal(Object.hasOwn(data.enabledPlugins, 'hve-sdlc-git@hve-core'), false);

    // Partial uninstall: restores hve-base@hve-core, keeps root hve-core@hve-core shadowed while others remain.
    uninstallLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      restorePublished: true,
      env,
    });
    data = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(data.enabledPlugins['hve-base@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-core@hve-core'], false);
    assert.equal(data.enabledPlugins['hve-sdlc@hve-core'], false);
    assert.equal(data.enabledPlugins['hve-project-planning@hve-core'], false);

    // Uninstall remaining local plugins: restores hve-sdlc@hve-core and root hve-core@hve-core;
    // never activates absent hve-sdlc-git@hve-core or unrelated disabled hve-project-planning@hve-core.
    uninstallLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-sdlc', 'hve-sdlc-git'],
      restorePublished: true,
      env,
    });
    data = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(data.enabledPlugins['hve-base@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-sdlc@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-core@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-project-planning@hve-core'], false);
    assert.equal(Object.hasOwn(data.enabledPlugins, 'hve-sdlc-git@hve-core'), false);

    // marketplace remove --restore-published behaves identically
    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      disablePublished: true,
      env,
    });
    removeLocalMarketplace({ repoRoot: repo, restorePublished: true, env });
    data = JSON.parse(fs.readFileSync(settingsPath, 'utf8'));
    assert.equal(data.enabledPlugins['hve-base@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-core@hve-core'], true);
    assert.equal(data.enabledPlugins['hve-project-planning@hve-core'], false);
  });

  it('shadows and restores published plugins in repo scope, keeping root shadowed until zero local plugins remain', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const target = path.join(tmp, 'target');
    fs.mkdirSync(target, { recursive: true });
    fs.writeFileSync(
      path.join(target, '.gitignore'),
      '.github/copilot/settings.local.json\n.github/copilot/settings.local.json.bak\n',
      'utf8'
    );
    const env = makeEnv(path.join(tmp, 'copilot-home'));
    const repoSettingsPath = getRepoLocalSettingsPath(target);

    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base', 'hve-sdlc'],
      scope: 'repo',
      targetDir: target,
      disablePublished: true,
      env,
    });

    let repoData = JSON.parse(fs.readFileSync(repoSettingsPath, 'utf8'));
    assert.equal(repoData.enabledPlugins['hve-base@hve-core'], false);
    assert.equal(repoData.enabledPlugins['hve-sdlc@hve-core'], false);
    assert.equal(repoData.enabledPlugins['hve-core@hve-core'], false);

    // Partial uninstall keeps hve-core@hve-core shadowed
    uninstallLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: target,
      restorePublished: true,
      env,
    });
    repoData = JSON.parse(fs.readFileSync(repoSettingsPath, 'utf8'));
    assert.equal(Object.hasOwn(repoData.enabledPlugins, 'hve-base@hve-core'), false);
    assert.equal(repoData.enabledPlugins['hve-sdlc@hve-core'], false);
    assert.equal(repoData.enabledPlugins['hve-core@hve-core'], false);

    // Final uninstall removes remaining overrides and prunes empty enabledPlugins
    uninstallLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-sdlc'],
      scope: 'repo',
      targetDir: target,
      restorePublished: true,
      env,
    });
    repoData = JSON.parse(fs.readFileSync(repoSettingsPath, 'utf8'));
    assert.deepEqual(repoData, {});
  });

  it('writes and cleans --suppress-in-repo entries on selective uninstall and marketplace remove', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));
    const checkoutSettings = getRepoLocalSettingsPath(repo);

    assert.throws(
      () =>
        installLocalPlugins({
          repoRoot: repo,
          pluginNames: ['hve-base'],
          scope: 'repo',
          suppressInRepo: true,
          env,
        }),
      /--suppress-in-repo can only be used with --scope user/
    );

    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base', 'hve-sdlc'],
      scope: 'user',
      suppressInRepo: true,
      env,
    });

    assert.deepEqual(JSON.parse(fs.readFileSync(checkoutSettings, 'utf8')).enabledPlugins, {
      'hve-base@hve-core-local': false,
      'hve-sdlc@hve-core-local': false,
    });

    uninstallLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], scope: 'user', env });
    assert.deepEqual(JSON.parse(fs.readFileSync(checkoutSettings, 'utf8')).enabledPlugins, {
      'hve-sdlc@hve-core-local': false,
    });

    removeLocalMarketplace({ repoRoot: repo, scope: 'user', env });
    assert.deepEqual(JSON.parse(fs.readFileSync(checkoutSettings, 'utf8')), {});

    // RF-001 regression: --scope user must preserve repo-scoped marketplace and enabled: true entries
    writeJson(checkoutSettings, {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: '.' } },
      },
      enabledPlugins: {
        'hve-base@hve-core-local': true,
        'hve-sdlc@hve-core-local': false,
      },
    });
    installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], scope: 'user', env });
    removeLocalMarketplace({ repoRoot: repo, scope: 'user', env });
    assert.deepEqual(JSON.parse(fs.readFileSync(checkoutSettings, 'utf8')), {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: '.' } },
      },
      enabledPlugins: {
        'hve-base@hve-core-local': true,
      },
    });
  });

  it('emits non-fatal warnings for active published overlap, targeting checkout with --scope repo, and marketplace remove', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));

    writeJson(getUserSettingsPath(env), {
      enabledPlugins: { 'hve-base@hve-core': true, 'hve-core@hve-core': true },
    });

    // Active published overlap warning in user scope
    const userRes = installLocalPlugins({ repoRoot: repo, pluginNames: ['hve-base'], env });
    assert.ok(
      userRes.warnings.some(
        (w) => w.includes('hve-base@hve-core') && w.includes('--disable-published')
      )
    );

    // Targeting checkout itself with --scope repo warns about .vscode/settings.json & published overlap
    const repoRes = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-sdlc'],
      scope: 'repo',
      targetDir: repo,
      env,
    });
    assert.ok(
      repoRes.warnings.some(
        (w) => w.includes('.vscode/settings.json') && w.includes('.github/extensions/')
      )
    );
    assert.ok(repoRes.warnings.some((w) => w.includes('--disable-published')));

    // Dangling other-repo reminder on marketplace remove
    const remRes = removeLocalMarketplace({ repoRoot: repo, env });
    assert.ok(
      remRes.warnings.some(
        (w) => w.includes('--target') && w.includes('.github/copilot/settings.local.json')
      )
    );
  });
});

describe('list, dry-run, verifyWithCli, and resolveCopilotBinary', () => {
  it('renders list output in text and machine-readable --json schema', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));

    writeJson(getUserSettingsPath(env), {
      enabledPlugins: { 'hve-base@hve-core': true },
    });
    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'user',
      suppressInRepo: true,
      env,
    });

    const jsonProc = runCliSubprocess(['list', '--repo', repo, '--target', repo, '--json'], { env });
    assert.equal(jsonProc.status, 0, jsonProc.stderr);
    const parsed = JSON.parse(jsonProc.stdout);

    assert.deepEqual(Object.keys(parsed).sort(), ['marketplace', 'plugins', 'repo', 'user']);
    assert.deepEqual(parsed.marketplace, {
      name: 'hve-core',
      alias: 'hve-core-local',
      repoRoot: repo,
      manifestPath: path.join(repo, '.github', 'plugin', 'marketplace.json'),
    });
    assert.equal(parsed.user.settingsPath, getUserSettingsPath(env));
    assert.equal(parsed.user.registered, true);
    assert.deepEqual(parsed.user.source, { source: 'directory', path: repo });
    assert.equal(parsed.repo.targetDir, repo);
    assert.equal(parsed.repo.settingsPath, getRepoLocalSettingsPath(repo));
    assert.equal(parsed.repo.registered, false);
    assert.equal(parsed.repo.source, null);

    const baseEntry = parsed.plugins.find((p) => p.name === 'hve-base');
    assert.deepEqual(baseEntry, {
      name: 'hve-base',
      source: './.github/plugins/base',
      isRootBundle: false,
      version: '1.0.0',
      description: 'Base plugin',
      localSpec: 'hve-base@hve-core-local',
      userEnabled: true,
      repoEnabled: false,
      publishedUserEnabled: true,
      publishedRepoEnabled: null,
    });

    const textProc = runCliSubprocess(['list', '--repo', repo, '--target', repo], { env });
    assert.equal(textProc.status, 0, textProc.stderr);
    assert.match(textProc.stdout, /Marketplace: hve-core \(local alias: hve-core-local\)/);
    assert.match(textProc.stdout, /User marketplace: registered/);
    assert.match(textProc.stdout, /Repo marketplace: not registered/);
    assert.match(textProc.stdout, /hve-core \(root bundle, \.\)/);
    assert.match(
      textProc.stdout,
      /hve-base \(focused, \.\/\.github\/plugins\/base\) \| local user=enabled, repo=suppressed \| published user=enabled, repo=-/
    );

    // Library API matches CLI JSON
    const direct = getStatus({ repoRoot: repo, targetDir: repo, env });
    assert.deepEqual(direct, parsed);
  });

  it('honors --dry-run and npm_config_dry_run=true across all mutating commands with zero writes', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));

    // parseCliArgs dry-run flag, env, key=value syntax, and error handling
    assert.equal(parseCliArgs(['install', 'hve-base'], {}).flags.dryRun, false);
    assert.equal(parseCliArgs(['install', 'hve-base', '--dry-run'], {}).flags.dryRun, true);
    assert.equal(
      parseCliArgs(['install', 'hve-base'], { npm_config_dry_run: 'true' }).flags.dryRun,
      true
    );
    const eqParsed = parseCliArgs(['install', 'hve-base', '--scope=repo', '--alias=custom-local'], {});
    assert.equal(eqParsed.flags.scope, 'repo');
    assert.equal(eqParsed.flags.alias, 'custom-local');
    assert.throws(() => parseCliArgs(['install', '--bogus'], {}), /Unknown option/);
    assert.throws(() => parseCliArgs(['install', '--scope'], {}), /requires a value/);

    // 1. Fresh COPILOT_HOME: marketplace add & install with --dry-run and npm_config_dry_run=true
    const freshHome = path.join(tmp, 'fresh-home');
    const freshEnv = makeEnv(freshHome);

    const addDryFlag = runCliSubprocess(['marketplace', 'add', '--repo', repo, '--dry-run'], {
      env: freshEnv,
    });
    assert.equal(addDryFlag.status, 0, addDryFlag.stderr);
    assert.match(addDryFlag.stdout, /\[dry-run\] Would write/);
    assert.match(addDryFlag.stdout, /"hve-core-local"/);
    assert.equal(fs.existsSync(freshHome), false);

    const installDryEnv = runCliSubprocess(['install', 'hve-base', '--repo', repo], {
      env: makeEnv(freshHome, { npm_config_dry_run: 'true' }),
    });
    assert.equal(installDryEnv.status, 0, installDryEnv.stderr);
    assert.match(installDryEnv.stdout, /\[dry-run\] Would write/);
    assert.match(installDryEnv.stdout, /"hve-base@hve-core-local": true/);
    assert.equal(fs.existsSync(freshHome), false);

    // 2. Existing comment-bearing file: uninstall & marketplace remove write zero bytes and zero .bak
    const existingHome = path.join(tmp, 'existing-home');
    fs.mkdirSync(existingHome, { recursive: true });
    const existingSettings = getUserSettingsPath({ COPILOT_HOME: existingHome });
    const commentedJson = `// preserve untouched\n${JSON.stringify(
      {
        extraKnownMarketplaces: {
          'hve-core-local': { source: { source: 'directory', path: repo } },
        },
        enabledPlugins: {
          'hve-base@hve-core-local': true,
        },
      },
      null,
      2
    )}\n`;
    fs.writeFileSync(existingSettings, commentedJson, 'utf8');
    const originalBytes = fs.readFileSync(existingSettings);

    const uninstallDry = runCliSubprocess(['uninstall', 'hve-base', '--repo', repo, '--dry-run'], {
      env: makeEnv(existingHome),
    });
    assert.equal(uninstallDry.status, 0, uninstallDry.stderr);
    assert.match(uninstallDry.stdout, /\[dry-run\] Would write/);
    assert.deepEqual(fs.readFileSync(existingSettings), originalBytes);
    assert.equal(fs.existsSync(`${existingSettings}.bak`), false);

    const removeDryEnv = runCliSubprocess(['marketplace', 'remove', '--repo', repo], {
      env: makeEnv(existingHome, { npm_config_dry_run: 'true' }),
    });
    assert.equal(removeDryEnv.status, 0, removeDryEnv.stderr);
    assert.match(removeDryEnv.stdout, /\[dry-run\] Would write/);
    assert.deepEqual(fs.readFileSync(existingSettings), originalBytes);
    assert.equal(fs.existsSync(`${existingSettings}.bak`), false);
  });

  it('validates resolveCopilotBinary PATH filtering (ignoring relative/cwd dirs and win32 .cmd shims)', (t) => {
    const tmp = makeTempDir(t);
    const fakeBin = path.join(tmp, 'bin');
    fs.mkdirSync(fakeBin, { recursive: true });

    // Empty PATH
    assert.equal(resolveCopilotBinary({ env: { PATH: '' }, platform: 'linux' }), null);
    assert.equal(resolveCopilotBinary({ env: {}, platform: 'win32' }), null);

    // Relative PATH entries must be ignored even when an executable exists there
    const posixBin = path.join(fakeBin, 'copilot');
    fs.writeFileSync(posixBin, '#!/bin/sh\nexit 0\n', 'utf8');
    const winExe = path.join(fakeBin, 'copilot.exe');
    fs.writeFileSync(winExe, 'stub', 'utf8');
    if (process.platform !== 'win32') {
      fs.chmodSync(posixBin, 0o755);
    }

    const relToBin = path.relative(process.cwd(), fakeBin);
    const relPathEntries = ['.', './nonexistent-bin'];
    if (!path.isAbsolute(relToBin)) {
      relPathEntries.push(relToBin);
    }
    assert.equal(
      resolveCopilotBinary({
        env: { PATH: relPathEntries.join(path.delimiter) },
        platform: process.platform,
      }),
      null
    );

    // On win32, .cmd / .bat shims must be ignored while .exe resolves
    const shimDir = path.join(tmp, 'win-shims');
    fs.mkdirSync(shimDir, { recursive: true });
    fs.writeFileSync(path.join(shimDir, 'copilot.cmd'), '@echo off\r\n', 'utf8');
    fs.writeFileSync(path.join(shimDir, 'copilot.bat'), '@echo off\r\n', 'utf8');
    assert.equal(resolveCopilotBinary({ env: { PATH: shimDir }, platform: 'win32' }), null);
    assert.equal(
      resolveCopilotBinary({
        env: { PATH: [shimDir, fakeBin].join(path.delimiter) },
        platform: 'win32',
      }),
      winExe
    );

    // On POSIX, non-executable copilot files are skipped and executable ones resolve
    if (process.platform !== 'win32') {
      const nonExecDir = path.join(tmp, 'non-exec');
      fs.mkdirSync(nonExecDir, { recursive: true });
      const nonExecFile = path.join(nonExecDir, 'copilot');
      fs.writeFileSync(nonExecFile, '#!/bin/sh\nexit 0\n', 'utf8');
      fs.chmodSync(nonExecFile, 0o644);
      assert.equal(
        resolveCopilotBinary({ env: { PATH: nonExecDir }, platform: process.platform }),
        null
      );
      assert.equal(
        resolveCopilotBinary({
          env: { PATH: [nonExecDir, fakeBin].join(path.delimiter) },
          platform: process.platform,
        }),
        posixBin
      );
    }
  });

  it('handles verifyWithCli missing binary, invalid plugin, suppression guidance, and stubbed CLI output', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'), { PATH: '' });

    // Missing copilot binary
    assert.throws(
      () => verifyWithCli({ repoRoot: repo, env }),
      /Copilot CLI \("copilot"\) was not found on PATH/
    );

    // Invalid [plugin] fails before executing subprocess
    let called = false;
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          pluginName: 'nonexistent-plugin',
          copilotBin: '/fake/copilot',
          execFileSyncFn: () => {
            called = true;
            return '[]';
          },
          env,
        }),
      /Unknown plugin "nonexistent-plugin"/
    );
    assert.equal(called, false);

    // Target checkout suppressed via --suppress-in-repo yields actionable guidance even when CLI lists enabled: false
    writeJson(getRepoLocalSettingsPath(repo), {
      enabledPlugins: { 'hve-base@hve-core-local': false },
    });
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          pluginName: 'hve-base',
          targetDir: repo,
          copilotBin: '/fake/copilot',
          execFileSyncFn: () =>
            JSON.stringify([
              { name: 'hve-base', marketplace: 'hve-core-local', source: 'live', enabled: false },
            ]),
          env,
        }),
      (err) =>
        /did not discover "hve-base@hve-core-local"/.test(err.message) &&
        /--suppress-in-repo/.test(err.message) &&
        /--target <other-repo>/.test(err.message)
    );

    // Non-live plugin is rejected
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          pluginName: 'hve-base',
          copilotBin: '/fake/copilot',
          execFileSyncFn: () =>
            JSON.stringify([{ name: 'hve-base', marketplace: 'hve-core-local', source: 'cache' }]),
          env,
        }),
      /did not discover "hve-base@hve-core-local" with source "live"/
    );

    // RF-001 regression: malformed settings.local.json fails closed before spawning copilot
    const badRepo = path.join(tmp, 'bad-jsonc-target');
    fs.mkdirSync(path.join(badRepo, '.github', 'copilot'), { recursive: true });
    fs.writeFileSync(getRepoLocalSettingsPath(badRepo), '{ broken jsonc', 'utf8');
    let invokedOnBadJson = false;
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          targetDir: badRepo,
          copilotBin: '/fake/copilot',
          execFileSyncFn: () => {
            invokedOnBadJson = true;
            return '[]';
          },
          env,
        }),
      /Failed to parse settings file/
    );
    assert.equal(invokedOnBadJson, false);

    // Invalid JSON output from copilot plugin list --json
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          copilotBin: '/fake/copilot',
          execFileSyncFn: () => 'not-json',
          env,
        }),
      /returned invalid JSON/
    );

    // Successful stubbed verification (supports { plugins: [...] } wrapper and strips ANSI)
    const invocations = [];
    const okRes = verifyWithCli({
      repoRoot: repo,
      pluginName: 'hve-base',
      targetDir: repo,
      copilotBin: '/fake/copilot',
      execFileSyncFn: (bin, args, opts) => {
        invocations.push({ bin, args, opts });
        if (args[0] === 'plugin') {
          return JSON.stringify({
            plugins: [
              { name: 'hve-base', marketplace: 'hve-core-local', source: 'live', enabled: true },
            ],
          });
        }
        return '\x1B[32mrpi-research\x1B[0m\n';
      },
      env,
    });

    assert.equal(okRes.matching.length, 1);
    assert.equal(okRes.matching[0].source, 'live');
    assert.equal(okRes.skillsOutput, 'rpi-research\n');
    assert.equal(invocations.length, 2);
    assert.deepEqual(invocations[0].args, ['plugin', 'list', '--json']);
    assert.deepEqual(invocations[1].args, ['skill', 'list']);
    assert.equal(invocations[0].opts.shell, false);
    assert.equal(invocations[0].opts.cwd, repo);
    assert.ok(invocations[0].opts.timeout > 0);
    assert.ok(invocations[0].opts.maxBuffer > 0);
  });

  it('fails closed in verifyWithCli when target settings.local.json is a symlink without spawning copilot', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'), { PATH: '' });
    const symlinkTargetRepo = path.join(tmp, 'symlink-settings-target');
    fs.mkdirSync(path.join(symlinkTargetRepo, '.github', 'copilot'), { recursive: true });
    const decoyLocal = path.join(tmp, 'decoy-local.json');
    writeJson(decoyLocal, { enabledPlugins: { 'hve-base@hve-core-local': true } });

    if (!trySymlink(t, decoyLocal, getRepoLocalSettingsPath(symlinkTargetRepo), 'file')) {
      return;
    }

    let invoked = false;
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: repo,
          targetDir: symlinkTargetRepo,
          copilotBin: '/fake/copilot',
          execFileSyncFn: () => {
            invoked = true;
            return '[]';
          },
          env,
        }),
      /symbolic link/i
    );
    assert.equal(invoked, false);
  });
});

describe('repo scopes and .gitignore warnings', () => {
  it('supports hybrid --scope repo (global marketplace + target repo settings.local.json)', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'hve-core-checkout'));
    const peerRepo = path.join(tmp, 'peer-app');
    fs.mkdirSync(peerRepo, { recursive: true });
    fs.writeFileSync(
      path.join(peerRepo, '.gitignore'),
      '.github/copilot/settings.local.json\n.github/copilot/settings.local.json.bak\n',
      'utf8'
    );
    const env = makeEnv(path.join(tmp, 'copilot-home'));

    const res = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: peerRepo,
      env,
    });
    assert.deepEqual(res.warnings, []);

    const userData = JSON.parse(fs.readFileSync(getUserSettingsPath(env), 'utf8'));
    assert.deepEqual(userData, {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: repo } },
      },
    });

    const peerData = JSON.parse(fs.readFileSync(getRepoLocalSettingsPath(peerRepo), 'utf8'));
    assert.deepEqual(peerData, {
      enabledPlugins: {
        'hve-base@hve-core-local': true,
      },
    });
  });

  it('leaves user settings untouched in hybrid --scope repo when target repo .bak is a symlink', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'hve-core-checkout'));
    const freshHome = path.join(tmp, 'fresh-hybrid-home');
    const freshEnv = makeEnv(freshHome);
    const badPeer = path.join(tmp, 'bad-peer');
    fs.mkdirSync(path.join(badPeer, '.github', 'copilot'), { recursive: true });
    const decoyBak = path.join(tmp, 'hybrid-decoy.bak');
    fs.writeFileSync(decoyBak, 'keep\n', 'utf8');

    if (!trySymlink(t, decoyBak, `${getRepoLocalSettingsPath(badPeer)}.bak`, 'file')) {
      return;
    }

    assert.throws(
      () =>
        installLocalPlugins({
          repoRoot: repo,
          pluginNames: ['hve-base'],
          scope: 'repo',
          targetDir: badPeer,
          env: freshEnv,
        }),
      /symbolic link backup file/i
    );
    assert.equal(fs.existsSync(getUserSettingsPath(freshEnv)), false);
  });

  it('supports --scope repo --self-contained with "." for same repo and POSIX relative path for peer repo without touching user settings', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'hve-core-checkout'));
    const peerRepo = path.join(tmp, 'peer-app');
    fs.mkdirSync(peerRepo, { recursive: true });
    fs.writeFileSync(path.join(peerRepo, '.gitignore'), '.github/copilot/settings.local.*\n', 'utf8');

    const copilotHome = path.join(tmp, 'copilot-home');
    const env = makeEnv(copilotHome);
    const userSettingsPath = getUserSettingsPath(env);

    // Same repo -> path "."
    assert.equal(computeDirectoryPath(repo, repo, true), '.');
    installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: repo,
      selfContained: true,
      env,
    });
    assert.equal(fs.existsSync(userSettingsPath), false);
    const sameRepoData = JSON.parse(fs.readFileSync(getRepoLocalSettingsPath(repo), 'utf8'));
    assert.deepEqual(sameRepoData, {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: '.' } },
      },
      enabledPlugins: {
        'hve-base@hve-core-local': true,
      },
    });

    // Peer sibling repo -> POSIX relative path "../hve-core-checkout"
    const peerRel = computeDirectoryPath(repo, peerRepo, true);
    assert.equal(peerRel, '../hve-core-checkout');
    assert.equal(peerRel.includes('\\'), false);

    const peerRes = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-sdlc'],
      scope: 'repo',
      targetDir: peerRepo,
      selfContained: true,
      env,
    });
    assert.deepEqual(peerRes.warnings, []);
    assert.equal(fs.existsSync(userSettingsPath), false);
    const peerData = JSON.parse(fs.readFileSync(getRepoLocalSettingsPath(peerRepo), 'utf8'));
    assert.deepEqual(peerData, {
      extraKnownMarketplaces: {
        'hve-core-local': { source: { source: 'directory', path: '../hve-core-checkout' } },
      },
      enabledPlugins: {
        'hve-sdlc@hve-core-local': true,
      },
    });
  });

  it('warns when target .gitignore lacks settings.local.json or settings.local.json.bak and stays silent when both are ignored', (t) => {
    const tmp = makeTempDir(t);
    const repo = createFixtureRepo(path.join(tmp, 'repo'));
    const env = makeEnv(path.join(tmp, 'copilot-home'));

    // 1. Missing .gitignore
    const noGitignore = path.join(tmp, 'no-gitignore');
    fs.mkdirSync(noGitignore, { recursive: true });
    assert.deepEqual(isLocalSettingsIgnored(noGitignore), {
      jsonIgnored: false,
      bakIgnored: false,
      allIgnored: false,
    });
    const w1 = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: noGitignore,
      selfContained: true,
      env,
    }).warnings;
    assert.ok(
      w1.some(
        (w) =>
          w.includes('.github/copilot/settings.local.json') &&
          w.includes('.github/copilot/settings.local.json.bak')
      )
    );

    // 2. Only settings.local.json ignored (missing .bak) + commented-out .bak line
    const jsonOnly = path.join(tmp, 'json-only');
    fs.mkdirSync(jsonOnly, { recursive: true });
    fs.writeFileSync(
      path.join(jsonOnly, '.gitignore'),
      '.github/copilot/settings.local.json\n# .github/copilot/settings.local.json.bak\n',
      'utf8'
    );
    assert.deepEqual(isLocalSettingsIgnored(jsonOnly), {
      jsonIgnored: true,
      bakIgnored: false,
      allIgnored: false,
    });
    const w2 = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: jsonOnly,
      selfContained: true,
      env,
    }).warnings;
    assert.ok(w2.some((w) => w.includes('.github/copilot/settings.local.json.bak')));

    // 3. Both ignored -> no .gitignore warning
    const bothIgnored = path.join(tmp, 'both-ignored');
    fs.mkdirSync(bothIgnored, { recursive: true });
    fs.writeFileSync(
      path.join(bothIgnored, '.gitignore'),
      '.github/copilot/settings.local.json\n.github/copilot/settings.local.json.bak\n',
      'utf8'
    );
    assert.deepEqual(isLocalSettingsIgnored(bothIgnored), {
      jsonIgnored: true,
      bakIgnored: true,
      allIgnored: true,
    });
    const w3 = installLocalPlugins({
      repoRoot: repo,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: bothIgnored,
      selfContained: true,
      env,
    }).warnings;
    assert.equal(
      w3.some((w) => w.includes('.gitignore')),
      false
    );
  });
});

describe('real hve-core catalog discovery', () => {
  it('loads hve-core marketplace.json dynamically with root bundle, focused plugins, valid manifests, and zero -local entries', () => {
    assert.equal(fs.realpathSync(DEFAULT_REPO_ROOT), fs.realpathSync(REPO_ROOT));

    const catalog = loadMarketplace(REPO_ROOT);
    assert.equal(catalog.name, 'hve-core');

    const rootPlugins = catalog.plugins.filter((p) => p.isRootBundle);
    const focusedPlugins = catalog.plugins.filter((p) => !p.isRootBundle);

    assert.equal(rootPlugins.length, 1);
    assert.equal(rootPlugins[0].name, 'hve-core');
    assert.equal(rootPlugins[0].source, '.');
    assert.ok(focusedPlugins.length > 0);

    for (const plugin of catalog.plugins) {
      assert.equal(
        plugin.name.includes('-local'),
        false,
        `Catalog must never expose -local plugin "${plugin.name}"`
      );
      const flags =
        fs.constants.O_RDONLY |
        (typeof fs.constants.O_NOFOLLOW === 'number' ? fs.constants.O_NOFOLLOW : 0);
      const fd = fs.openSync(plugin.manifestFile, flags);
      let rawManifest;
      try {
        const manifestStat = fs.fstatSync(fd);
        assert.equal(manifestStat.isFile(), true);
        rawManifest = fs.readFileSync(fd, 'utf8');
      } finally {
        fs.closeSync(fd);
      }
      const manifest = JSON.parse(rawManifest);
      assert.equal(manifest.name, plugin.name);
    }

    for (const plugin of focusedPlugins) {
      const normalized = plugin.source.replace(/\\/g, '/').replace(/^\.\//, '');
      assert.ok(
        normalized.startsWith('.github/plugins/'),
        `Focused plugin "${plugin.name}" source "${plugin.source}" should live under .github/plugins/`
      );
    }

    // Confirm real repository .gitignore covers both settings.local.json and .bak
    assert.equal(isLocalSettingsIgnored(REPO_ROOT).allIgnored, true);
  });
});

describe('Copilot CLI live E2E integration', { skip: !resolveCopilotBinary() }, () => {
  it('selectively installs hve-sdlc-git@hve-core-local as source="live" with zero installed-plugins copy and surfaces its skills', (t) => {
    const tmp = makeTempDir(t, 'setup-local-dev-e2e-user-');
    const copilotHome = path.join(tmp, 'copilot-home');
    const copilotCache = path.join(tmp, 'copilot-cache');
    const neutralRepo = path.join(tmp, 'neutral-repo');
    fs.mkdirSync(copilotHome, { recursive: true });
    fs.mkdirSync(copilotCache, { recursive: true });
    fs.mkdirSync(neutralRepo, { recursive: true });
    initGitRepo(neutralRepo);

    const env = makeEnv(copilotHome, { COPILOT_CACHE_HOME: copilotCache });

    installLocalPlugins({
      repoRoot: REPO_ROOT,
      pluginNames: ['hve-sdlc-git'],
      scope: 'user',
      env,
    });

    const verified = verifyWithCli({
      repoRoot: REPO_ROOT,
      pluginName: 'hve-sdlc-git',
      targetDir: neutralRepo,
      env,
      timeoutMs: 30_000,
    });

    assert.equal(verified.matching.length, 1);
    assert.equal(verified.matching[0].name, 'hve-sdlc-git');
    assert.equal(verified.matching[0].marketplace, 'hve-core-local');
    assert.equal(verified.matching[0].source, 'live');
    assert.equal(verified.matching[0].enabled, true);

    // Only hve-sdlc-git is enabled among all hve-core-local plugins
    const allPlugins = JSON.parse(
      runCopilotCli(verified.copilotBin, ['plugin', 'list', '--json'], { cwd: neutralRepo, env })
    );
    const enabledLocal = allPlugins.filter(
      (p) => p.marketplace === 'hve-core-local' && p.enabled === true
    );
    assert.deepEqual(
      enabledLocal.map((p) => p.name),
      ['hve-sdlc-git']
    );

    // No plugin files copied into COPILOT_HOME/installed-plugins
    const installedDir = path.join(copilotHome, 'installed-plugins');
    try {
      assert.deepEqual(fs.readdirSync(installedDir), []);
    } catch (err) {
      assert.equal(err.code, 'ENOENT');
    }

    // Skills from hve-sdlc-git are surfaced while skills from unselected plugins are absent
    assert.match(verified.skillsOutput, /\bgit-commit\b/);
    assert.doesNotMatch(verified.skillsOutput, /\brpi-research\b/);
  });

  it('activates a plugin only inside the hybrid --scope repo --target repo and leaves an unrelated repo disabled', (t) => {
    const tmp = makeTempDir(t, 'setup-local-dev-e2e-hybrid-');
    const copilotHome = path.join(tmp, 'copilot-home');
    const copilotCache = path.join(tmp, 'copilot-cache');
    const enabledRepo = path.join(tmp, 'enabled-repo');
    const unrelatedRepo = path.join(tmp, 'unrelated-repo');
    for (const dir of [copilotHome, copilotCache, enabledRepo, unrelatedRepo]) {
      fs.mkdirSync(dir, { recursive: true });
    }
    initGitRepo(enabledRepo);
    initGitRepo(unrelatedRepo);
    writeTrustedFolders(copilotHome, [enabledRepo, unrelatedRepo]);

    const env = makeEnv(copilotHome, { COPILOT_CACHE_HOME: copilotCache });

    installLocalPlugins({
      repoRoot: REPO_ROOT,
      pluginNames: ['hve-sdlc-git'],
      scope: 'repo',
      targetDir: enabledRepo,
      env,
    });

    const active = verifyWithCli({
      repoRoot: REPO_ROOT,
      pluginName: 'hve-sdlc-git',
      targetDir: enabledRepo,
      env,
      timeoutMs: 30_000,
    });
    assert.equal(active.matching.length, 1);
    assert.equal(active.matching[0].source, 'live');
    assert.equal(active.matching[0].enabled, true);
    assert.match(active.skillsOutput, /\bgit-commit\b/);

    // Unrelated repo has hve-sdlc-git disabled, fails verifyWithCli, and does not surface its skills
    assert.throws(
      () =>
        verifyWithCli({
          repoRoot: REPO_ROOT,
          pluginName: 'hve-sdlc-git',
          targetDir: unrelatedRepo,
          env,
          timeoutMs: 30_000,
        }),
      /did not discover "hve-sdlc-git@hve-core-local" with source "live"/
    );
    const unrelatedPlugins = JSON.parse(
      runCopilotCli(active.copilotBin, ['plugin', 'list', '--json'], { cwd: unrelatedRepo, env })
    );
    const unrelatedEnabled = unrelatedPlugins.filter(
      (p) => p.marketplace === 'hve-core-local' && p.enabled === true
    );
    assert.deepEqual(unrelatedEnabled, []);
    const unrelatedSkills = runCopilotCli(active.copilotBin, ['skill', 'list'], {
      cwd: unrelatedRepo,
      env,
    });
    assert.doesNotMatch(unrelatedSkills, /\bgit-commit\b/);
  });

  it('resolves self-contained "." marketplace path even when invoked from a nested plugin subdirectory', (t) => {
    const tmp = makeTempDir(t, 'setup-local-dev-e2e-self-');
    const copilotHome = path.join(tmp, 'copilot-home');
    const copilotCache = path.join(tmp, 'copilot-cache');
    const fixtureRepo = path.join(tmp, 'fixture-repo');
    for (const dir of [copilotHome, copilotCache, fixtureRepo]) {
      fs.mkdirSync(dir, { recursive: true });
    }

    createFixtureRepo(fixtureRepo, {
      name: 'fixture-market',
      plugins: [
        {
          name: 'sample-focus',
          source: './.github/plugins/sample-focus',
          version: '1.0.0',
          description: 'Focused fixture plugin for subdirectory E2E test',
        },
      ],
      skipManifestFor: new Set(['sample-focus']),
    });
    const pluginDir = path.join(fixtureRepo, '.github', 'plugins', 'sample-focus');
    const skillDir = path.join(pluginDir, 'skills', 'hello-focus');
    fs.mkdirSync(skillDir, { recursive: true });
    writeJson(path.join(pluginDir, 'plugin.json'), {
      name: 'sample-focus',
      version: '1.0.0',
      description: 'Focused fixture plugin for subdirectory E2E test',
      skills: ['skills/hello-focus'],
    });
    fs.writeFileSync(
      path.join(skillDir, 'SKILL.md'),
      `---
name: hello-focus
description: Test fixture skill for nested subdirectory resolution
---

# Hello Focus
`,
      'utf8'
    );
    initGitRepo(fixtureRepo);
    writeTrustedFolders(copilotHome, [fixtureRepo]);

    const env = makeEnv(copilotHome, { COPILOT_CACHE_HOME: copilotCache });

    installLocalPlugins({
      repoRoot: fixtureRepo,
      pluginNames: ['sample-focus'],
      scope: 'repo',
      targetDir: fixtureRepo,
      selfContained: true,
      env,
    });

    assert.equal(fs.existsSync(getUserSettingsPath(env)), false);
    const localSettings = JSON.parse(
      fs.readFileSync(getRepoLocalSettingsPath(fixtureRepo), 'utf8')
    );
    assert.equal(localSettings.extraKnownMarketplaces['fixture-market-local'].source.path, '.');

    // Run verify from deeply nested plugin subdirectory inside the temp git repo
    const verified = verifyWithCli({
      repoRoot: fixtureRepo,
      pluginName: 'sample-focus',
      targetDir: skillDir,
      env,
      timeoutMs: 30_000,
    });

    assert.equal(verified.matching.length, 1);
    assert.equal(verified.matching[0].name, 'sample-focus');
    assert.equal(verified.matching[0].marketplace, 'fixture-market-local');
    assert.equal(verified.matching[0].source, 'live');
    assert.equal(verified.matching[0].enabled, true);
    assert.match(verified.skillsOutput, /\bhello-focus\b/);
  });
});
