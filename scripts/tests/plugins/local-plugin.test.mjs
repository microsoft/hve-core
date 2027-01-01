// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';

import {
  DEFAULT_REPO_ROOT,
  addLocalMarketplace,
  getRepoLocalSettingsPath,
  getStatus,
  getUserSettingsPath,
  installLocalPlugins,
  loadMarketplace,
  parseCliArgs,
  readJsoncFile,
  removeLocalMarketplace,
  stripJsonc,
  uninstallLocalPlugins,
} from '../../plugins/local-plugin.mjs';

function makeTempDir(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hve-local-plugin-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  return dir;
}

function createFixtureRepo(t) {
  const repoRoot = makeTempDir(t);
  const catalogDir = path.join(repoRoot, '.github', 'plugin');
  fs.mkdirSync(catalogDir, { recursive: true });
  fs.writeFileSync(
    path.join(catalogDir, 'marketplace.json'),
    JSON.stringify(
      {
        name: 'hve-core',
        plugins: [
          { name: 'hve-core', source: '.', description: 'All plugins' },
          { name: 'hve-base', source: './plugins/base', description: 'Core RPI' },
          { name: 'hve-delivery', source: './plugins/delivery', description: 'Delivery' },
          { name: 'hve-planning', source: './plugins/planning', description: 'Planning' },
          { name: 'hve-trust-and-safety', source: './plugins/trust-and-safety', description: 'Trust and Safety' },
          {
            name: 'hve-experimentation',
            source: './plugins/experimentation',
            description: 'Opt-in experimental skills',
            keywords: ['hve', 'experimentation', 'experimental', 'opt-in'],
          },
        ],
      },
      null,
      2
    )
  );
  return repoRoot;
}

describe('stripJsonc & readJsoncFile', () => {
  it('strips BOM, line/block comments, and trailing commas while preserving URLs in strings', () => {
    const raw = `\uFEFF{\r\n  // header comment\r\n  "url": "https://example.com/*not-a-comment*/",\r\n  /* block */\r\n  "items": [1, 2,],\r\n}\r\n`;
    assert.deepEqual(JSON.parse(stripJsonc(raw)), {
      url: 'https://example.com/*not-a-comment*/',
      items: [1, 2],
    });
  });

  it('returns empty object when file is missing and fails closed on invalid JSONC', (t) => {
    const dir = makeTempDir(t);
    assert.deepEqual(readJsoncFile(path.join(dir, 'missing.json')), { exists: false, data: {} });

    const broken = path.join(dir, 'broken.json');
    fs.writeFileSync(broken, '{ "bad": ');
    assert.throws(() => readJsoncFile(broken), /Failed to parse JSONC/);
  });
});

describe('marketplace add and remove', () => {
  it('registers directory marketplace while preserving unrelated settings and guards alias conflicts', (t) => {
    const repoRoot = createFixtureRepo(t);
    const otherRepo = createFixtureRepo(t);
    const env = { COPILOT_HOME: makeTempDir(t) };
    const userPath = getUserSettingsPath(env);

    fs.mkdirSync(path.dirname(userPath), { recursive: true });
    fs.writeFileSync(userPath, '{ // keep me\n  "theme": "dark",\n}\n');

    addLocalMarketplace({ repoRoot, env });
    const afterAdd = readJsoncFile(userPath).data;
    assert.equal(afterAdd.theme, 'dark');
    assert.deepEqual(afterAdd.extraKnownMarketplaces['hve-core-local'], {
      source: { source: 'directory', path: repoRoot },
    });

    // Rejects overwriting an alias pointing to another checkout without --force.
    assert.throws(() => addLocalMarketplace({ repoRoot: otherRepo, env }), /--force/);
    addLocalMarketplace({ repoRoot: otherRepo, force: true, env });
    assert.equal(
      readJsoncFile(userPath).data.extraKnownMarketplaces['hve-core-local'].source.path,
      otherRepo
    );

    // Rejects colliding with published marketplace name.
    assert.throws(() => addLocalMarketplace({ repoRoot, alias: 'hve-core', env }), /collides/);

    removeLocalMarketplace({ repoRoot: otherRepo, env });
    const afterRemove = readJsoncFile(userPath).data;
    assert.equal(afterRemove.theme, 'dark');
    assert.equal(afterRemove.extraKnownMarketplaces, undefined);
  });
});

describe('install, uninstall, mutual exclusion, and coexistence', () => {
  it('installs focused plugins at user scope with --suppress-in-repo and --disable-published, then restores cleanly', (t) => {
    const repoRoot = createFixtureRepo(t);
    const env = { COPILOT_HOME: makeTempDir(t) };
    const userPath = getUserSettingsPath(env);
    const checkoutPath = getRepoLocalSettingsPath(repoRoot);

    fs.mkdirSync(path.dirname(userPath), { recursive: true });
    fs.writeFileSync(
      userPath,
      JSON.stringify({
        extraKnownMarketplaces: { 'hve-core': { source: { source: 'github', repo: 'microsoft/hve-core' } } },
        enabledPlugins: { 'hve-core@hve-core': true, 'hve-base@hve-core': true },
      })
    );

    installLocalPlugins({
      repoRoot,
      pluginNames: ['hve-base'],
      scope: 'user',
      suppressInRepo: true,
      disablePublished: true,
      env,
    });

    const userData = readJsoncFile(userPath).data;
    assert.equal(userData.enabledPlugins['hve-base@hve-core-local'], true);
    assert.equal(userData.enabledPlugins['hve-base@hve-core'], false);
    assert.equal(userData.enabledPlugins['hve-core@hve-core'], false);
    assert.equal(readJsoncFile(checkoutPath).data.enabledPlugins['hve-base@hve-core-local'], false);

    uninstallLocalPlugins({
      repoRoot,
      pluginNames: ['hve-base'],
      scope: 'user',
      restorePublished: true,
      env,
    });

    const restoredUser = readJsoncFile(userPath).data;
    assert.equal(restoredUser.enabledPlugins['hve-base@hve-core-local'], undefined);
    assert.equal(restoredUser.enabledPlugins['hve-base@hve-core'], true);
    assert.equal(restoredUser.enabledPlugins['hve-core@hve-core'], true);
    assert.equal(readJsoncFile(checkoutPath).data.enabledPlugins, undefined);
  });

  it('keeps the published bundle disabled in a repository until the last overlapping local plugin is removed', (t) => {
    const repoRoot = createFixtureRepo(t);
    const targetDir = makeTempDir(t);
    const env = { COPILOT_HOME: makeTempDir(t) };
    const targetPath = getRepoLocalSettingsPath(targetDir);
    const options = { repoRoot, targetDir, scope: 'repo', env };

    installLocalPlugins({
      ...options,
      pluginNames: ['hve-base', 'hve-delivery', 'hve-experimentation'],
      disablePublished: true,
    });
    uninstallLocalPlugins({ ...options, pluginNames: ['hve-base'], restorePublished: true });

    const remaining = readJsoncFile(targetPath).data.enabledPlugins;
    assert.equal(remaining['hve-base@hve-core-local'], undefined);
    assert.equal(remaining['hve-base@hve-core'], undefined);
    assert.equal(remaining['hve-delivery@hve-core-local'], true);
    assert.equal(remaining['hve-core@hve-core'], false);

    // Naming the bundle does not bring it back while hve-delivery is still active.
    uninstallLocalPlugins({ ...options, pluginNames: ['hve-core'], restorePublished: true });
    assert.equal(readJsoncFile(targetPath).data.enabledPlugins['hve-core@hve-core'], false);

    uninstallLocalPlugins({ ...options, pluginNames: ['hve-delivery'], restorePublished: true });

    const restored = readJsoncFile(targetPath).data.enabledPlugins;
    assert.equal(restored['hve-delivery@hve-core-local'], undefined);
    assert.equal(restored['hve-experimentation@hve-core-local'], true);
    assert.equal(restored['hve-core@hve-core'], undefined);
  });

  it('restores the published bundle when only a plugin from an earlier catalog is still enabled', (t) => {
    const repoRoot = createFixtureRepo(t);
    const env = { COPILOT_HOME: makeTempDir(t) };
    const userPath = getUserSettingsPath(env);

    fs.writeFileSync(
      userPath,
      JSON.stringify({
        enabledPlugins: {
          'hve-base@hve-core-local': true,
          'hve-sdlc@hve-core-local': true,
          'hve-core@hve-core': false,
        },
      })
    );
    uninstallLocalPlugins({ repoRoot, pluginNames: ['hve-base'], restorePublished: true, env });

    const restored = readJsoncFile(userPath).data.enabledPlugins;
    assert.equal(restored['hve-sdlc@hve-core-local'], true);
    assert.equal(restored['hve-core@hve-core'], true);
  });

  it('enforces mutual exclusion between root bundle and core focused plugins and expands "all" to core focused only', (t) => {
    const repoRoot = createFixtureRepo(t);
    const env = { COPILOT_HOME: makeTempDir(t) };

    const dry = installLocalPlugins({ repoRoot, pluginNames: ['all'], dryRun: true, env });
    assert.deepEqual(
      dry.selected.map((p) => p.name),
      ['hve-base', 'hve-delivery', 'hve-planning', 'hve-trust-and-safety']
    );
    assert.equal(readJsoncFile(getUserSettingsPath(env)).exists, false);

    installLocalPlugins({ repoRoot, pluginNames: ['all'], env });
    const enabled = readJsoncFile(getUserSettingsPath(env)).data.enabledPlugins;
    assert.equal(enabled['hve-base@hve-core-local'], true);
    assert.equal(enabled['hve-delivery@hve-core-local'], true);
    assert.equal(enabled['hve-planning@hve-core-local'], true);
    assert.equal(enabled['hve-trust-and-safety@hve-core-local'], true);
    assert.equal(enabled['hve-experimentation@hve-core-local'], undefined);
    assert.equal(enabled['hve-core@hve-core-local'], undefined);

    assert.throws(
      () => installLocalPlugins({ repoRoot, pluginNames: ['hve-core'], env }),
      /Cannot combine root bundle/
    );
  });

  it('allows explicit opt-in installation alone, alongside hve-core, and removes it on uninstall all', (t) => {
    const repoRoot = createFixtureRepo(t);
    const env = { COPILOT_HOME: makeTempDir(t) };
    const userPath = getUserSettingsPath(env);

    // Explicit opt-in install works and does not shadow published hve-core when --disable-published is used.
    fs.mkdirSync(path.dirname(userPath), { recursive: true });
    fs.writeFileSync(
      userPath,
      JSON.stringify({
        extraKnownMarketplaces: { 'hve-core': { source: { source: 'github', repo: 'microsoft/hve-core' } } },
        enabledPlugins: { 'hve-core@hve-core': true, 'hve-experimentation@hve-core': true },
      })
    );

    installLocalPlugins({
      repoRoot,
      pluginNames: ['hve-experimentation'],
      disablePublished: true,
      env,
    });
    let userData = readJsoncFile(userPath).data;
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core-local'], true);
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core'], false);
    assert.equal(userData.enabledPlugins['hve-core@hve-core'], true);

    // Disjoint coexistence: installing hve-core alongside already-enabled hve-experimentation is allowed.
    installLocalPlugins({ repoRoot, pluginNames: ['hve-core'], env });
    userData = readJsoncFile(userPath).data;
    assert.equal(userData.enabledPlugins['hve-core@hve-core-local'], true);
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core-local'], true);

    // Combining hve-core with overlapping core focused plugin is still rejected.
    assert.throws(
      () => installLocalPlugins({ repoRoot, pluginNames: ['hve-base'], env }),
      /Cannot combine root bundle/
    );

    // uninstall all removes both hve-core and opt-in hve-experimentation.
    uninstallLocalPlugins({ repoRoot, pluginNames: ['all'], restorePublished: true, env });
    userData = readJsoncFile(userPath).data;
    assert.equal(userData.enabledPlugins['hve-core@hve-core-local'], undefined);
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core-local'], undefined);
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core'], true);

    // Installing hve-core and hve-experimentation together in one invocation is also allowed.
    installLocalPlugins({ repoRoot, pluginNames: ['hve-core', 'hve-experimentation'], env });
    userData = readJsoncFile(userPath).data;
    assert.equal(userData.enabledPlugins['hve-core@hve-core-local'], true);
    assert.equal(userData.enabledPlugins['hve-experimentation@hve-core-local'], true);

    // Combining hve-core with core focused plugin in one invocation is rejected.
    assert.throws(
      () => installLocalPlugins({ repoRoot, pluginNames: ['hve-core', 'hve-base'], env }),
      /Cannot combine root bundle/
    );
  });

  it('classifies opt-in plugins by source, name, or opt-in/experimental keywords', (t) => {
    const repoRoot = makeTempDir(t);
    const catalogDir = path.join(repoRoot, '.github', 'plugin');
    fs.mkdirSync(catalogDir, { recursive: true });
    fs.writeFileSync(
      path.join(catalogDir, 'marketplace.json'),
      JSON.stringify({
        name: 'hve-core',
        plugins: [
          { name: 'hve-core', source: '.' },
          { name: 'hve-base', source: './plugins/base' },
          { name: 'by-source', source: './plugins/experimentation' },
          { name: 'hve-experimentation', source: './plugins/other' },
          { name: 'by-opt-in-kw', source: './plugins/lab1', keywords: ['opt-in'] },
          { name: 'by-exp-kw', source: './plugins/lab2', keywords: ['experimental'] },
        ],
      })
    );

    const mp = loadMarketplace(repoRoot);
    const byName = new Map(mp.plugins.map((p) => [p.name, p]));
    assert.equal(byName.get('hve-core').isOptIn, false);
    assert.equal(byName.get('hve-base').isOptIn, false);
    assert.equal(byName.get('by-source').isOptIn, true);
    assert.equal(byName.get('hve-experimentation').isOptIn, true);
    assert.equal(byName.get('by-opt-in-kw').isOptIn, true);
    assert.equal(byName.get('by-exp-kw').isOptIn, true);
  });

  it('supports --scope repo targeting an external repository and --dry-run without writing files', (t) => {
    const repoRoot = createFixtureRepo(t);
    const targetRepo = makeTempDir(t);
    const env = { COPILOT_HOME: makeTempDir(t) };

    const dry = installLocalPlugins({
      repoRoot,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: targetRepo,
      dryRun: true,
      env,
    });
    assert.equal(dry.edits.length, 2);
    assert.equal(readJsoncFile(getUserSettingsPath(env)).exists, false);
    assert.equal(readJsoncFile(getRepoLocalSettingsPath(targetRepo)).exists, false);

    const applied = installLocalPlugins({
      repoRoot,
      pluginNames: ['hve-base'],
      scope: 'repo',
      targetDir: targetRepo,
      env,
    });
    assert.ok(applied.warnings.some((w) => w.includes('gitignored')));
    assert.equal(
      readJsoncFile(getRepoLocalSettingsPath(targetRepo)).data.enabledPlugins['hve-base@hve-core-local'],
      true
    );

    const status = getStatus({ repoRoot, targetDir: targetRepo, env });
    assert.equal(status.registered, true);
    const base = status.plugins.find((p) => p.name === 'hve-base');
    assert.equal(base.localRepo, true);
    assert.equal(base.localUser, null);

    removeLocalMarketplace({ repoRoot, targetDir: targetRepo, env });
    assert.equal(readJsoncFile(getRepoLocalSettingsPath(targetRepo)).data.enabledPlugins, undefined);
  });
});

describe('CLI parsing & real hve-core catalog', () => {
  it('parses subcommands and rejects invalid flags', () => {
    assert.equal(parseCliArgs(['marketplace', 'add']).command, 'marketplace add');
    assert.equal(parseCliArgs(['marketplace', 'remove']).command, 'marketplace remove');
    assert.deepEqual(parseCliArgs(['install', 'hve-base', '--dry-run']).args, ['hve-base']);
    assert.throws(() => parseCliArgs(['marketplace', 'unknown']), /Unknown marketplace subcommand/);
    assert.throws(() => parseCliArgs(['unknown']), /Unknown command/);
  });

  it('discovers the real hve-core marketplace catalog', () => {
    const mp = loadMarketplace(DEFAULT_REPO_ROOT);
    assert.equal(mp.name, 'hve-core');
    assert.ok(mp.plugins.some((p) => p.name === 'hve-core' && p.isRootBundle && !p.isOptIn));
    assert.deepEqual(
      mp.plugins.filter((p) => !p.isRootBundle && !p.isOptIn).map((p) => p.name),
      ['hve-base', 'hve-delivery', 'hve-planning', 'hve-trust-and-safety']
    );
    assert.ok(mp.plugins.some((p) => p.name === 'hve-experimentation' && !p.isRootBundle && p.isOptIn));
  });
});
