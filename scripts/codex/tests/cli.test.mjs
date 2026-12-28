// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdir, mkdtemp, readFile, readdir, rename, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { test } from 'node:test';

const cli = resolve(import.meta.dirname, '../cli.mjs');
const run = (...args) => spawnSync(process.execPath, [cli, ...args], { encoding: 'utf8', timeout: 90000, maxBuffer: 8 * 1024 * 1024 });
function data(...args) {
  const result = run(...args, '--json');
  assert.equal(result.status, 0, result.stderr || result.error?.message);
  return JSON.parse(result.stdout);
}

test('invalid commands, unsupported flags, and implicit mutation targets fail', () => {
  for (const args of [[], ['missing'], ['install'], ['uninstall'], ['doctor', '--dry-run'], ['catalog', '--target', '.']]) {
    assert.equal(run(...args).status, 1);
  }
});

test('a project-local installation refuses personal homes and custom Codex profiles', async (context) => {
  const home = await mkdtemp(join(tmpdir(), 'hve-profile-'));
  context.after(() => rm(home, { recursive: true, force: true }));
  const profile = join(home, 'custom-profile');
  await mkdir(profile);
  for (const target of [home, profile]) {
    const result = spawnSync(process.execPath, [cli, 'install', '--target', target], {
      encoding: 'utf8', env: { ...process.env, HOME: home, USERPROFILE: home, CODEX_HOME: profile },
    });
    assert.equal(result.status, 1);
    assert.match(result.stderr, /personal home or Codex configuration/);
  }
  assert.deepEqual(await readdir(home), ['custom-profile']);
  assert.deepEqual(await readdir(profile), []);
});

test('global installation only owns HVE files and resolves resources outside a project', async (context) => {
  const home = await mkdtemp(join(tmpdir(), 'hve-global-'));
  context.after(() => rm(home, { recursive: true, force: true }));
  const profile = join(home, 'custom profile');
  const project = join(home, 'consumer');
  const standalone = join(profile, 'skills/hve-rpi');
  await mkdir(standalone, { recursive: true });
  await mkdir(project);
  await writeFile(join(standalone, 'SKILL.md'), 'Standalone');
  await writeFile(join(profile, 'AGENTS.md'), 'User instructions');
  await writeFile(join(profile, 'config.toml'), '# Profile settings');
  const options = { cwd: project, encoding: 'utf8', timeout: 90000, env: { ...process.env, HOME: home, USERPROFILE: home, CODEX_HOME: profile } };
  const execute = (...args) => spawnSync(process.execPath, [cli, ...args, '--json'], options);
  const globalCommand = (command, ...args) => {
    const result = execute(command, '--global', ...args);
    assert.equal(result.status, 0, result.stderr || result.error?.message);
    return JSON.parse(result.stdout);
  };
  assert.equal(execute('install', '--global', '--target', project).status, 1);
  assert.match(execute('install', '--global').stderr, /Unowned file collision/);
  assert.equal(await readFile(join(standalone, 'SKILL.md'), 'utf8'), 'Standalone');
  await rename(standalone, join(home, 'backup'));
  const preview = globalCommand('install', '--dry-run');
  assert.deepEqual(await readdir(profile), ['AGENTS.md', 'config.toml', 'skills']);
  assert.equal(globalCommand('install').changed, preview.changed);
  assert.equal(globalCommand('install').changed, 0);
  const report = globalCommand('doctor');
  assert.equal(report.scope, 'global');
  assert.equal(report.bridge, null);
  assert.deepEqual(report.counts, data('catalog').counts);
  const runtime = join(profile, '.hve-codex/runtime/rules.mjs');
  const query = spawnSync(process.execPath, [runtime, '--name', 'rpi-research', '--path', 'docs/intro.md'], options);
  assert.equal(query.status, 0, query.stderr);
  const { matches, rules } = JSON.parse(query.stdout);
  assert.equal(matches[0].entryPath, 'skills/hve-rpi-research/SKILL.md');
  assert.ok(rules.some(rule => rule.name === 'markdown.instructions.md'));
  const wrapper = await readFile(join(profile, matches[0].entryPath), 'utf8');
  assert.ok(wrapper.includes('CODEX_HOME') && wrapper.includes(matches[0].contentPath));
  assert.match(wrapper, /phase=research/);
  assert.match(await readFile(join(profile, matches[0].contentPath), 'utf8'), /^name: rpi$/m);
  const role = join(profile, 'agents/hve-privacy-control-assessor.toml');
  assert.ok((await readFile(role, 'utf8')).includes('Declared preload: privacy'));
  assert.deepEqual(await readdir(project), []);
  assert.equal(execute('install', '--target', project).status, 0);
  const original = await readFile(role);
  await writeFile(role, 'Edited role');
  assert.equal(execute('doctor', '--global').status, 1);
  assert.equal(execute('uninstall', '--global').status, 1);
  await writeFile(role, original);
  assert.ok(globalCommand('uninstall', '--dry-run').dryRun);
  assert.ok(globalCommand('doctor').ok);
  assert.equal(globalCommand('uninstall').files, report.files);
  assert.equal(execute('doctor', '--target', project).status, 0);
  assert.deepEqual(await readdir(profile), ['AGENTS.md', 'config.toml', 'skills']);
  assert.deepEqual(await readdir(join(profile, 'skills')), []);
  assert.equal(await readFile(join(profile, 'AGENTS.md'), 'utf8'), 'User instructions');
  assert.equal(await readFile(join(profile, 'config.toml'), 'utf8'), '# Profile settings');
});

test('a teammate can preview, install, diagnose, select rules, detect drift and remove the real catalog', async (context) => {
  const target = await mkdtemp(join(tmpdir(), 'hve-cli-'));
  context.after(() => rm(target, { recursive: true, force: true }));
  const args = ['--target', target];
  assert.equal(run('doctor', ...args).status, 1);
  assert.ok(data('install', ...args, '--dry-run').changed > 0);
  assert.deepEqual(await readdir(target), []);
  const installed = data('install', ...args);
  assert.ok(installed.files > 0);
  const doctor = data('doctor', ...args);
  assert.deepEqual(doctor.counts, data('catalog').counts);
  assert.equal(doctor.files, installed.files);
  assert.equal(data('install', ...args).changed, 0);
  assert.ok(data('rules', ...args, '--path', 'docs/intro.md').some(rule => rule.name === 'markdown.instructions.md'));
  assert.equal(run('rules', ...args).status, 1);
  assert.equal(data('uninstall', ...args, '--dry-run').dryRun, true);
  const drift = join(target, '.agents/skills/hve-rpi/SKILL.md');
  const original = await readFile(drift);
  await writeFile(drift, 'Local edit');
  const failed = run('doctor', ...args, '--json');
  assert.equal(failed.status, 1);
  assert.ok(JSON.parse(failed.stdout).issues.some(issue => issue.includes('hve-rpi/SKILL.md')));
  await writeFile(drift, original);
  assert.equal(data('uninstall', ...args).files, installed.files);
  assert.deepEqual(await readdir(target), []);
});
