// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { inspectInstallation, installProjection, removeInstallation } from '../installation.mjs';

async function fixture(t) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-codex-install-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  return root;
}

function projection(value = 'original', extra = true) {
  const files = new Map([
    ['.agents/skills/hve-example/SKILL.md', { content: Buffer.from(value), mode: 0o644 }],
    ['.hve-codex/content/example.md', { content: Buffer.from('resource'), mode: 0o644 }],
  ]);
  if (extra) files.set('.codex/agents/hve-example.toml', { content: Buffer.from('name = "hve-example"'), mode: 0o644 });
  return { files, bridge: 'Read the HVE catalog before using HVE skills.', catalog: { source: { version: '1' } } };
}

async function exists(file) {
  try {
    await fs.access(file);
    return true;
  } catch (error) {
    if (error.code === 'ENOENT') return false;
    throw error;
  }
}

test('install, repeat, update and uninstall preserve original instructions and unrelated files', async (t) => {
  const targetRoot = await fixture(t);
  const instructions = 'Project rules\r\nKeep CRLF.\r\n';
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), instructions);
  await fs.writeFile(path.join(targetRoot, 'user.txt'), 'untouched');
  const first = await installProjection({ targetRoot, projection: projection() });
  assert.ok(first.changed > 0);
  assert.equal((await inspectInstallation({ targetRoot })).ok, true);
  assert.equal((await installProjection({ targetRoot, projection: projection() })).changed, 0);
  await fs.appendFile(path.join(targetRoot, 'AGENTS.md'), 'New user direction.\n');
  await installProjection({ targetRoot, projection: projection('updated', false) });
  assert.equal(await fs.readFile(path.join(targetRoot, '.agents/skills/hve-example/SKILL.md'), 'utf8'), 'updated');
  assert.equal(await exists(path.join(targetRoot, '.codex/agents/hve-example.toml')), false);
  await removeInstallation({ targetRoot });
  assert.equal(await fs.readFile(path.join(targetRoot, 'AGENTS.md'), 'utf8'), instructions + 'New user direction.\n');
  assert.equal(await fs.readFile(path.join(targetRoot, 'user.txt'), 'utf8'), 'untouched');
  assert.equal((await inspectInstallation({ targetRoot })).installed, false);
});

test('dry runs do not create or change files', async (t) => {
  const targetRoot = await fixture(t);
  const result = await installProjection({ targetRoot, projection: projection(), dryRun: true });
  assert.ok(result.changed > 0);
  assert.deepEqual(await fs.readdir(targetRoot), []);
  await installProjection({ targetRoot, projection: projection() });
  const state = await fs.readFile(path.join(targetRoot, '.hve-codex/install-state.json'));
  await removeInstallation({ targetRoot, dryRun: true });
  assert.deepEqual(await fs.readFile(path.join(targetRoot, '.hve-codex/install-state.json')), state);
});

test('updating preserves instruction order and uninstall preserves existing empty directories', async (context) => {
  const targetRoot = await fixture(context);
  const existing = path.join(targetRoot, '.agents/skills');
  await fs.mkdir(existing, { recursive: true });
  const bridge = path.join(targetRoot, 'AGENTS.md');
  await fs.writeFile(bridge, 'Before.\n');
  await installProjection({ targetRoot, projection: projection() });
  await fs.appendFile(bridge, 'After.\n');
  const update = projection('v2');
  update.bridge = 'Updated guidance.';
  await installProjection({ targetRoot, projection: update });
  const text = await fs.readFile(bridge, 'utf8');
  assert.ok(text.indexOf('Updated guidance.') < text.indexOf('After.'));
  await removeInstallation({ targetRoot });
  assert.deepEqual(await fs.readdir(existing), []);
  assert.equal(await fs.readFile(bridge, 'utf8'), 'Before.\nAfter.\n');
});

test('unowned collisions are found before any generated writes', async (t) => {
  const targetRoot = await fixture(t);
  await fs.mkdir(path.join(targetRoot, '.codex/agents'), { recursive: true });
  await fs.writeFile(path.join(targetRoot, '.codex/agents/hve-example.toml'), 'user agent');
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /Unowned file collision/);
  assert.equal(await exists(path.join(targetRoot, '.agents')), false);
  assert.equal(await exists(path.join(targetRoot, '.hve-codex')), false);
  assert.equal(await fs.readFile(path.join(targetRoot, '.codex/agents/hve-example.toml'), 'utf8'), 'user agent');
});

test('changed owned files and changed bridge block are not overwritten or removed', async (t) => {
  const targetRoot = await fixture(t);
  await installProjection({ targetRoot, projection: projection() });
  const owned = path.join(targetRoot, '.agents/skills/hve-example/SKILL.md');
  await fs.writeFile(owned, 'local edit');
  assert.equal((await inspectInstallation({ targetRoot })).ok, false);
  await assert.rejects(installProjection({ targetRoot, projection: projection('new') }), /local changes/);
  await assert.rejects(removeInstallation({ targetRoot }), /local changes/);
  await fs.writeFile(owned, 'original');
  const bridge = path.join(targetRoot, 'AGENTS.md');
  await fs.writeFile(bridge, (await fs.readFile(bridge, 'utf8')).replace('Read the HVE', 'Changed HVE'));
  await assert.rejects(removeInstallation({ targetRoot }), /instruction block was changed/);
});

test('root override is respected and later shadowing is reported', async (t) => {
  const targetRoot = await fixture(t);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.override.md'), 'Override rules.');
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), 'Base untouched.');
  assert.equal((await installProjection({ targetRoot, projection: projection() })).bridge, 'AGENTS.override.md');
  await removeInstallation({ targetRoot });
  assert.equal(await fs.readFile(path.join(targetRoot, 'AGENTS.override.md'), 'utf8'), 'Override rules.');
  await fs.unlink(path.join(targetRoot, 'AGENTS.override.md'));
  await installProjection({ targetRoot, projection: projection() });
  await fs.writeFile(path.join(targetRoot, 'AGENTS.override.md'), 'New override');
  assert.match((await inspectInstallation({ targetRoot })).issues.join('\n'), /shadows/);
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /shadows/);
});

test('an empty override does not hide existing effective instructions', async (t) => {
  const targetRoot = await fixture(t);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.override.md'), ' \n');
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), 'Effective user rules.');
  assert.equal((await installProjection({ targetRoot, projection: projection() })).bridge, 'AGENTS.md');
  assert.equal((await inspectInstallation({ targetRoot })).ok, true);
  assert.equal(await fs.readFile(path.join(targetRoot, 'AGENTS.override.md'), 'utf8'), ' \n');
});

test('invalid text and projected file/directory collisions fail without mutation', async (t) => {
  const targetRoot = await fixture(t);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), Buffer.from([0xff, 0xfe]));
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /valid UTF-8/);
  await fs.unlink(path.join(targetRoot, 'AGENTS.md'));
  for (const extra of ['.hve-codex/content', '.hve-codex/content/EXAMPLE.md']) {
    const bad = projection();
    bad.files.set(extra, { content: Buffer.from('collision'), mode: 0o644 });
    await assert.rejects(installProjection({ targetRoot, projection: bad }), /collision|also a directory/);
    assert.deepEqual(await fs.readdir(targetRoot), []);
  }
});

test('unsafe paths, symlink ancestors and tampered ownership paths are refused', async (t) => {
  const targetRoot = await fixture(t);
  const outside = await fixture(t);
  const bad = projection();
  bad.files.set('../outside', { content: Buffer.from('bad'), mode: 0o644 });
  await assert.rejects(installProjection({ targetRoot, projection: bad }), /Unsafe/);
  await fs.symlink(outside, path.join(targetRoot, '.agents'), 'dir');
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /Symlink/);
  assert.deepEqual(await fs.readdir(outside), []);
  await fs.unlink(path.join(targetRoot, '.agents'));
  await installProjection({ targetRoot, projection: projection() });
  const stateFile = path.join(targetRoot, '.hve-codex/install-state.json');
  const state = JSON.parse(await fs.readFile(stateFile, 'utf8'));
  state.files['../outside'] = Object.values(state.files)[0];
  await fs.writeFile(stateFile, JSON.stringify(state));
  await assert.rejects(removeInstallation({ targetRoot }), /Unsafe/);
});

test('a write failure rolls back generated files and preserves pre-existing instructions', async (t) => {
  const targetRoot = await fixture(t);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), 'User instructions');
  const rename = fs.rename.bind(fs);
  let calls = 0;
  const mocked = t.mock.method(fs, 'rename', async (...args) => {
    if (++calls === 3) throw new Error('Injected write failure');
    return rename(...args);
  });
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /Injected write failure/);
  mocked.mock.restore();
  assert.deepEqual(await fs.readdir(targetRoot), ['AGENTS.md']);
  assert.equal(await fs.readFile(path.join(targetRoot, 'AGENTS.md'), 'utf8'), 'User instructions');
});

test('uninstall preserves unknown files inside adapter directories and removes only owned files', async (t) => {
  const targetRoot = await fixture(t);
  await installProjection({ targetRoot, projection: projection() });
  await fs.writeFile(path.join(targetRoot, '.hve-codex/notes.txt'), 'user notes');
  await removeInstallation({ targetRoot });
  assert.equal(await fs.readFile(path.join(targetRoot, '.hve-codex/notes.txt'), 'utf8'), 'user notes');
  assert.equal(await exists(path.join(targetRoot, 'AGENTS.md')), false);
});

test('concurrent operations, oversized instructions and orphan markers fail explicitly', async (t) => {
  const targetRoot = await fixture(t);
  const lock = path.join(targetRoot, '.hve-codex-install.lock');
  await fs.writeFile(lock, 'other operation');
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /stale lock/);
  assert.equal(await fs.readFile(lock, 'utf8'), 'other operation');
  await fs.unlink(lock);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), 'x'.repeat(32768));
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /32 KiB/);
  await fs.writeFile(path.join(targetRoot, 'AGENTS.md'), '<!-- BEGIN HVE CORE CODEX -->');
  await assert.rejects(installProjection({ targetRoot, projection: projection() }), /without ownership state/);
});
