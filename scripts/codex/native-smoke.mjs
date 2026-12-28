// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { mkdir, mkdtemp, readFile, readdir, realpath, rm, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { isAbsolute, join, relative, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { gunzipSync, zstdDecompressSync } from 'node:zlib';
import { buildProjection } from './catalog.mjs';
import { installProjection } from './installation.mjs';

export function observeAssembly(request, expected, childThread) {
  const messages = (request.input ?? []).filter(item => item.type === 'message' || item.role);
  const text = items => items.flatMap(item => typeof item.content === 'string' ? [item.content] : (item.content ?? []).map(part => part.text ?? '')).join('\n');
  const input = text(messages);
  const developer = [request.instructions ?? '', text(messages.filter(item => ['system', 'developer'].includes(item.role)))].join('\n');
  const delegated = childThread && messages.some(item => item.role === 'user' && text([item]).trim() === expected.childTask);
  return {
    bootstrap: input.includes(expected.bridge) || developer.includes(expected.bridge),
    explicitSkill: input.includes(expected.skillMarker),
    role: delegated && developer.includes('## Canonical role instructions') && developer.includes(expected.roleBody),
    preload: delegated && developer.includes(expected.preloadBody),
  };
}

async function localProvider(projection) {
  const { catalog } = projection;
  const skill = catalog.phaseSkills.find(item => item.name === 'rpi-plan');
  const role = catalog.agents.find(item => item.name === 'Privacy Control Assessor');
  assert.ok(skill && role?.preloads.includes('privacy'), 'Expected the planning shortcut and a privacy-preloaded role.');
  const canonical = async file => (await readFile(new URL(`../../${file}`, import.meta.url), 'utf8')).replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n/u, '').trim();
  const expected = { bridge: projection.bridge?.trim() ?? 'node "${CODEX_HOME:-$HOME/.codex}/.hve-codex/runtime/rules.mjs" --path',
    skillMarker: 'Run only the requested RPI phase with `phase=plan`.',
    roleBody: await canonical('plugins/trust-and-safety/agents/privacy-control-assessor.agent.md'),
    preloadBody: await canonical('plugins/trust-and-safety/skills/privacy/SKILL.md'),
    childTask: `Return the word ready for ${randomUUID()}. Do not call tools.` };
  assert.ok(expected.roleBody && expected.preloadBody);
  const evidence = { bootstrap: false, explicitSkill: false, role: false, preload: false, requests: 0 };
  let dispatchSent = false;
  let parentId;
  const children = new Set();
  const observations = [];
  let toolsSeen = [];
  let finish;
  let fail;
  const observed = new Promise((accept, reject) => { finish = accept; fail = reject; });
  observed.catch(() => {});
  const reconcile = () => {
    for (const { ids, rootSignals, childSignals } of observations) {
      const attributed = ids.some(id => children.has(id) && id !== parentId);
      const signals = attributed ? childSignals : rootSignals;
      for (const [signal, seen] of Object.entries(signals)) evidence[signal] ||= seen;
    }
    if (evidence.bootstrap && evidence.explicitSkill && evidence.role && evidence.preload) finish();
  };
  const server = createServer(async (req, res) => {
    try {
      if (req.method !== 'POST' || !req.url?.endsWith('/responses')) { res.writeHead(404).end(); return; }
      const chunks = [];
      let size = 0;
      for await (const chunk of req) {
        size += chunk.length;
        if (size > 16 * 1024 * 1024) throw new Error('Local fixture request too large.');
        chunks.push(chunk);
      }
      let body = Buffer.concat(chunks);
      const options = { maxOutputLength: 32 * 1024 * 1024 };
      if (req.headers['content-encoding'] === 'zstd') body = zstdDecompressSync(body, options);
      if (req.headers['content-encoding'] === 'gzip') body = gunzipSync(body, options);
      const request = JSON.parse(body.toString('utf8'));
      evidence.requests++;
      const contextHeaders = Object.entries(req.headers).filter(([name]) => /session|thread|conversation|subagent|codex|turn|window/u.test(name));
      const ids = contextHeaders.flatMap(([, value]) => String(value).match(/[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}/giu) ?? []);
      observations.push({ ids, headerNames: contextHeaders.map(([name]) => name), rootSignals: observeAssembly(request, expected, false), childSignals: observeAssembly(request, expected, true) });
      const tools = (request.tools ?? []).flatMap(tool => tool.type === 'namespace'
        ? (tool.tools ?? []).map(item => ({ ...item, namespace: tool.name })) : [tool]);
      toolsSeen = tools.map(tool => tool.name ?? tool.type);
      const spawnTool = tools.find(tool => tool.name === 'spawn_agent');
      let item;
      if (!dispatchSent && spawnTool) {
        dispatchSent = true;
        item = { type: 'function_call', id: 'fc_hve', call_id: 'call_hve', name: spawnTool.name,
          ...(spawnTool.namespace ? { namespace: spawnTool.namespace } : {}),
          arguments: JSON.stringify({ agent_type: role.nativeName, message: expected.childTask }) };
      } else {
        item = { id: `msg_${evidence.requests}`, type: 'message', role: 'assistant', status: 'completed', content: [{ type: 'output_text', text: 'Ready.', annotations: [] }] };
      }
      const response = { id: `resp_hve_${evidence.requests}`, object: 'response', status: 'completed', output: [item], usage: { input_tokens: 1, output_tokens: 1, total_tokens: 2 } };
      const events = [{ type: 'response.created', response: { ...response, status: 'in_progress', output: [] } },
        { type: 'response.output_item.added', output_index: 0, item }, { type: 'response.output_item.done', output_index: 0, item }, { type: 'response.completed', response }];
      res.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-cache' });
      res.end(events.map((event, index) => `event: ${event.type}\ndata: ${JSON.stringify({ ...event, sequence_number: index })}\n\n`).join(''));
      reconcile();
    } catch (error) { res.writeHead(400).end(); fail(error); }
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  return { url: `http://127.0.0.1:${server.address().port}/v1`, evidence, skill,
    setParent(id) { parentId = id; },
    notification({ method, params }) {
      const thread = params?.thread;
      const lineage = thread?.source?.subAgent?.thread_spawn;
      if (method === 'thread/started' && lineage?.parent_thread_id === parentId && lineage.agent_role === role.nativeName) children.add(thread.id);
      const item = params?.item;
      if (method === 'item/completed' && params.threadId === parentId && item?.type === 'collabAgentToolCall' && item.tool === 'spawnAgent' && item.status === 'completed') {
        for (const id of item.receiverThreadIds ?? []) children.add(id);
      }
      reconcile();
    },
    async verify() {
      const timer = setTimeout(() => fail(new Error(`Native assembly not observed: ${JSON.stringify(evidence)}. Children: ${children.size}; request diagnostics: ${JSON.stringify(observations.map(item => ({ headers: item.headerNames, childId: item.ids.some(id => children.has(id)), roleWithNonce: item.childSignals.role, preloadWithNonce: item.childSignals.preload })))}; tools: ${toolsSeen.join(', ')}`)), 15000);
      try { await observed; } finally { clearTimeout(timer); }
    },
    async close() { const closed = once(server, 'close'); server.close(); server.closeAllConnections(); await closed; },
  };
}

function client(binary, cwd, env, notification) {
  const child = spawn(binary, ['app-server', '--listen', 'stdio://'], { cwd, env, stdio: 'pipe' });
  const closed = once(child, 'close');
  const pending = new Map();
  let sequence = 0;
  let diagnostic = '';
  child.stderr.setEncoding('utf8').on('data', chunk => { diagnostic = (diagnostic + chunk).slice(-2000); });
  const lines = createInterface({ input: child.stdout });
  const send = value => child.stdin.write(`${JSON.stringify(value)}\n`);
  lines.on('line', line => {
    let message;
    try { message = JSON.parse(line); } catch { return; }
    if (message.method && message.id === undefined) { notification(message); return; }
    if (message.method && message.id !== undefined) {
      send({ id: message.id, error: { code: -32601, message: 'Interactive requests not supported by smoke fixture.' } });
    } else if (pending.has(message.id)) {
      const { accept, reject, timer } = pending.get(message.id);
      pending.delete(message.id);
      clearTimeout(timer);
      if (message.error) reject(new Error(message.error.message)); else accept(message.result);
    }
  });
  const rejectAll = error => {
    for (const { reject, timer } of pending.values()) { clearTimeout(timer); reject(error); }
    pending.clear();
  };
  closed.then(() => rejectAll(new Error('Codex app-server closed.')), rejectAll);
  child.stdin.on('error', rejectAll);
  return {
    notify: method => send({ method }),
    rpc(method, params) {
      return new Promise((accept, reject) => {
        const id = ++sequence;
        const timer = setTimeout(() => { pending.delete(id); reject(new Error(`Timed out: ${method}. ${diagnostic}`)); }, 20000);
        pending.set(id, { accept, reject, timer });
        send({ id, method, params });
      });
    },
    async close() {
      child.stdin.end();
      const term = setTimeout(() => child.kill('SIGTERM'), 400);
      const kill = setTimeout(() => child.kill('SIGKILL'), 2000);
      try { await closed; } finally { clearTimeout(term); clearTimeout(kill); lines.close(); }
    },
  };
}

async function main() {
  const { values } = parseArgs({ options: { codex: { type: 'string' }, global: { type: 'boolean' } } });
  const scope = values.global ? 'global' : 'project';
  if (!values.codex || !isAbsolute(values.codex)) throw new Error('Supply --codex /absolute/path/to/codex.');
  const binary = await realpath(values.codex);
  const work = await realpath(await mkdtemp(join(tmpdir(), 'hve-native-')));
  let app;
  let provider;
  try {
    const cwd = join(work, 'consumer');
    const home = join(work, 'home');
    const codexHome = join(home, '.codex');
    await mkdir(codexHome, { recursive: true });
    await mkdir(cwd);
    const env = { HOME: home, CODEX_HOME: codexHome, PATH: '/usr/bin:/bin', TMPDIR: work,
      GIT_CONFIG_NOSYSTEM: '1', HTTP_PROXY: 'http://127.0.0.1:1', HTTPS_PROXY: 'http://127.0.0.1:1', ALL_PROXY: 'http://127.0.0.1:1', NO_PROXY: '127.0.0.1,localhost' };
    execFileSync('git', ['init', '-q', cwd], { env, cwd, timeout: 10000 });
    const version = execFileSync(binary, ['--version'], { env, cwd, encoding: 'utf8', timeout: 10000 }).trim();
    const projection = buildProjection({ sourceRoot: resolve(import.meta.dirname, '../..'), scope });
    const installation = values.global ? codexHome : cwd;
    if (values.global) {
      execFileSync(process.execPath, [join(import.meta.dirname, 'cli.mjs'), 'install', '--global'], { cwd, env, timeout: 60000 });
      assert.deepEqual(await readdir(cwd), ['.git']);
    } else {
      await installProjection({ targetRoot: cwd, projection });
    }
    provider = await localProvider(projection);
    await writeFile(join(codexHome, 'config.toml'), `model = "gpt-5.4"\nmodel_provider = "fixture"\nweb_search = "disabled"\ncheck_for_update_on_startup = false\nsandbox_mode = "read-only"\napproval_policy = "never"\n[model_providers.fixture]\nname = "Local fixture"\nwire_api = "responses"\nbase_url = ${JSON.stringify(provider.url)}\nrequires_openai_auth = false\n[features]\nmulti_agent = true\n[analytics]\nenabled = false\n[projects.${JSON.stringify(cwd)}]\ntrust_level = "trusted"\n`);
    app = client(binary, cwd, env, provider.notification);
    await app.rpc('initialize', { clientInfo: { name: 'hve_codex_smoke', version: '1' }, capabilities: { experimentalApi: true } });
    app.notify('initialized');
    const { data } = await app.rpc('skills/list', { cwds: [cwd], forceReload: true });
    const entry = data.find(item => item.cwd === cwd);
    assert.ok(entry, 'Codex did not return the requested consumer.');
    assert.deepEqual(entry.errors, [], 'Native skill loader errors');
    const discovered = entry.skills.filter(skill => skill.name.startsWith('hve-'));
    const expected = [...projection.catalog.skills, ...projection.catalog.phaseSkills].map(skill => `${skill.nativeName}:${skill.entryPath}`);
    expected.push(
      ...projection.catalog.agents.filter(agent => agent.roleSkill).map(agent => `${agent.roleSkill}:${agent.roleSkillPath}`));
    assert.deepEqual(discovered.map(skill => `${skill.name}:${relative(installation, skill.path)}`).sort(), expected.sort());
    assert.ok(discovered.every(skill => skill.enabled), 'Disabled HVE entry');
    await app.rpc('config/read', { cwd, includeLayers: true });
    console.log(JSON.stringify({ version, scope, discovered: discovered.length, loaderErrors: entry.errors.length, evidence: 'native discovery' }));
    const { thread } = await app.rpc('thread/start', { cwd, modelProvider: 'fixture', ephemeral: true, sandbox: 'read-only', approvalPolicy: 'never' });
    provider.setParent(thread.id);
    const skill = discovered.find(candidate => candidate.name === provider.skill.nativeName);
    await app.rpc('turn/start', { threadId: thread.id, input: [{ type: 'text', text: 'Run the local compatibility check.' }, { type: 'skill', name: skill.name, path: skill.path }] });
    await provider.verify();
    console.log(JSON.stringify({ version, evidence: 'native assembly with local deterministic provider', ...provider.evidence }));
  } finally {
    try { await app?.close(); } finally { try { await provider?.close(); } finally { await rm(work, { recursive: true, force: true }); } }
  }
}

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  try { await main(); } catch (error) { console.error(`HVE native check: ${error.message}`); process.exitCode = 1; }
}
