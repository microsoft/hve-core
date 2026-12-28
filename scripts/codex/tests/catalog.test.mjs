// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtemp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { test } from 'node:test';
import { minimatch } from 'minimatch';
import { parse as parseToml } from 'smol-toml';
import { parse as parseYaml } from 'yaml';
import { buildProjection } from '../catalog.mjs';
import { lookupArtifact, selectRules } from '../runtime/rules.mjs';
import { installProjection } from '../installation.mjs';

const root = resolve(import.meta.dirname, '../../..');

test('every manifest member has a deterministic, portable projection', async () => {
  const manifest = JSON.parse(await readFile(join(root, 'plugin.json')));
  const projected = buildProjection({ sourceRoot: root });
  assert.deepEqual(buildProjection({ sourceRoot: root }), projected);
  const { files, bridge, catalog } = projected;
  for (const kind of ['skills', 'agents', 'rules', 'extensions']) {
    assert.equal(catalog[kind].length, manifest[kind].length);
    assert.equal(catalog.counts[kind], manifest[kind].length);
  }
  assert.ok(!JSON.stringify(catalog).includes(root) && !bridge.includes(root));
  assert.match(bridge, /preserved Copilot installer workflow/);
  assert.doesNotMatch(bridge, /## Attribution|Crafted with precision/);
  assert.ok(!files.has('AGENTS.md') && !files.has('.hve-codex/install-state.json'));
  const setup = lookupArtifact(catalog, 'skill', 'hve-setup');
  assert.equal(setup.nativeName, 'hve-setup');
  assert.match(files.get(setup.entryPath).content.toString(), /npm run codex:install/);
  assert.ok(![...files.keys()].some(path => path.startsWith('.hve-codex/content/plugins/experimentation/')));
  for (const skill of [...catalog.skills, ...catalog.phaseSkills]) {
    assert.ok(files.has(skill.contentPath) && files.has(skill.entryPath));
    const policy = parseYaml(files.get(`${dirname(skill.entryPath)}/agents/openai.yaml`).content.toString());
    assert.equal(policy.policy.allow_implicit_invocation, !skill.explicitOnly);
  }
  for (const agent of catalog.agents) {
    const role = parseToml(files.get(agent.entryPath).content.toString());
    assert.equal(role.name, agent.nativeName);
    assert.equal(role.model, undefined);
    for (const preload of agent.preloads) {
      assert.ok(role.developer_instructions.includes(lookupArtifact(catalog, 'skill', preload).resourceRoot));
    }
  }
  const samples = ['.copilot-tracking/plans/demo.md', 'src/main.py', '.github/workflows/test.yml', 'README.md', 'other.txt'];
  for (const path of samples) {
    const expected = catalog.rules.filter(rule => rule.patterns.some(pattern => minimatch(path, pattern, { dot: true })));
    assert.deepEqual(selectRules(catalog, [path]).map(rule => rule.name), expected.map(rule => rule.name));
  }
});

test('explicit RPI shortcuts select only phases declared by the unified skill', () => {
  const { catalog, files } = buildProjection({ sourceRoot: root });
  const rpi = catalog.skills.find(skill => skill.name === 'rpi');
  const workflow = files.get(rpi.entryPath).content.toString();
  assert.match(workflow, /mode: manual.*active_phase: Plan.*status: active.*session_status: stopped/u);
  assert.match(workflow, /next_action.*direct approval/u);
  const phases = rpi.metadata['argument-hint'].match(/phase=\{([^}]+)\}/u)[1].split('|').filter(phase => phase !== 'full');
  assert.deepEqual(catalog.phaseSkills.map(item => item.phase).sort(), phases.sort());
  for (const phase of phases) {
    const suffix = { critique: 'plan-critique', challenge: 'challenger' }[phase] ?? phase;
    const item = lookupArtifact(catalog, 'skill', `rpi-${suffix}`);
    assert.equal(item.contentPath, rpi.contentPath);
    assert.equal(item.resourceRoot, rpi.resourceRoot);
    assert.equal(item.phase, phase);
    assert.ok(files.get(item.entryPath).content.toString().includes(`phase=${phase}`));
    assert.doesNotMatch(files.get(item.entryPath).content.toString(), /session_status/u);
    assert.equal(parseYaml(files.get(`${dirname(item.entryPath)}/agents/openai.yaml`).content.toString()).policy.allow_implicit_invocation, false);
  }
});

test('canonical references resolve in a detached consumer; invalid declarations are rejected', async (context) => {
  const temporary = await mkdtemp(join(tmpdir(), 'hve-catalog-'));
  context.after(() => rm(temporary, { recursive: true, force: true }));
  const sourceRoot = join(temporary, 'source');
  const targetRoot = join(temporary, 'consumer');
  await Promise.all([mkdir(sourceRoot), mkdir(targetRoot)]);
  const skillRoot = 'plugins/demo/skills';
  const rolePath = 'plugins/base/agents/reader.agent.md';
  const rulePath = 'plugins/demo/instructions/code.instructions.md';
  const source = async (path, text) => {
    const file = join(sourceRoot, path);
    await mkdir(dirname(file), { recursive: true });
    await writeFile(file, text);
  };
  const role = '---\nname: Demo Reader\ndescription: Check a demo\nskills: [reader]\n---\nRead the selected topic.';
  const manifest = { name: 'demo', version: '1', skills: [`${skillRoot}/start`, `${skillRoot}/reader`], agents: [rolePath], rules: [rulePath], extensions: [] };
  await source('plugin.json', JSON.stringify(manifest));
  await source(`${skillRoot}/start/SKILL.md`, '---\nname: start\ndescription: Start a demo\n---\nActivate reader. Delegate to Demo Reader.');
  await source(`${skillRoot}/reader/SKILL.md`, '---\nname: reader\ndescription: Read a topic\n---\nRead [topic](topic.md).');
  await source(`${skillRoot}/reader/topic.md`, 'Installed topic.');
  await source(rolePath, role);
  await source(rulePath, '---\ndescription: Source rules\napplyTo: "**/*.{js,ts}, docs/**"\n---\nCheck code.');
  execFileSync('git', ['init', '-q', sourceRoot]);
  execFileSync('git', ['-C', sourceRoot, 'add', '.']);
  const projection = buildProjection({ sourceRoot });
  assert.equal(projection.catalog.agents[0].contentPath, `.hve-codex/content/${rolePath}`);
  await installProjection({ targetRoot, projection });
  for (const path of ['.github/skills/demo', 'plugins/demo/agents/start', 'plugins/demo/skills', 'plugins/demo/skills/start/nested']) {
    await source('plugin.json', JSON.stringify({ ...manifest, skills: [path] }));
    assert.throws(() => buildProjection({ sourceRoot }), /package-scoped skills/);
  }
  await source('plugin.json', JSON.stringify(manifest));
  await source(rolePath, role.replace('[reader]', '[unknown]'));
  assert.throws(() => buildProjection({ sourceRoot }), /preload/);
  const longDescription = 'Describe the task. '.repeat(52).trim();
  await source(rolePath, role.replace('Check a demo', longDescription));
  const longRole = buildProjection({ sourceRoot });
  const wrapper = longRole.files.get(longRole.catalog.agents[0].roleSkillPath).content.toString();
  assert.equal(parseYaml(wrapper.split('---')[1]).description, longDescription);
  await source(rolePath, role);
  const rangeRule = (end) => `---\ndescription: Range rule\napplyTo: "**/{1..${end}}/code.js"\n---\n`;
  await source(rulePath, rangeRule(1024));
  assert.equal(buildProjection({ sourceRoot }).catalog.rules[0].matchers.length, 1024);
  await source(rulePath, rangeRule(1025));
  assert.throws(() => buildProjection({ sourceRoot }), /exceeds 1024 expansions/);
  await source(rulePath, '---\ndescription: Bad rule\napplyTo: "../outside"\n---\n');
  assert.throws(() => buildProjection({ sourceRoot }), /Invalid applyTo/);
  await rm(sourceRoot, { recursive: true });
  const query = (...args) => JSON.parse(execFileSync(process.execPath, ['.hve-codex/runtime/rules.mjs', ...args], { cwd: targetRoot }));
  const start = query('--name', 'start').matches[0];
  const body = await readFile(join(targetRoot, start.contentPath), 'utf8');
  const [, next, roleName] = /Activate (\w+)\. Delegate to ([^.]+)\./u.exec(body);
  const reader = query('--name', next).matches[0];
  assert.ok((await readFile(join(targetRoot, reader.entryPath), 'utf8')).includes(reader.contentPath));
  assert.equal(await readFile(join(targetRoot, reader.resourceRoot, 'topic.md'), 'utf8'), 'Installed topic.');
  const selected = query('--name', roleName).matches[0];
  assert.ok(parseToml(await readFile(join(targetRoot, selected.entryPath), 'utf8')).developer_instructions.includes('Read [topic](topic.md).'));
  const [matched] = query('--path', '.hidden/a.ts', '--path', 'root.js', '--path', 'root.jsx');
  assert.deepEqual(matched.matchedPaths, ['.hidden/a.ts', 'root.js']);
});
