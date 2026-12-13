// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';
import { captureReview } from '../../../../skills/coding-standards/code-review/scripts/lib/snapshot.mjs';
import { schedule, updateContext } from '../../../../skills/coding-standards/code-review/scripts/lib/operations.mjs';
import { openReview } from '../lib/model.mjs';
import { readWorkspaceModels } from '../lib/sessions.mjs';
import { createCanvasServer } from '../lib/server.mjs';
import { createRegistry } from '../lib/lifecycle.mjs';
import { invokeAction } from '../lib/actions.mjs';

async function fixture(t) {
    const repository = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-review-server-'));
    const capture = await captureReview(repository, { kind: 'selected', selection: [{ path: 'example.js', startLine: 1, endLine: 1, text: '<em>literal text</em>' }] });
    const source = await openReview(repository, { state: `${capture.relative}/review-state.json` });
    const record = { source, focus: null, server: null };
    record.server = createCanvasServer(record, { pollMs: 20, log: () => {} });
    await record.server.start();
    t.after(async () => {
        await record.server.stop();
        await fs.rm(repository, { recursive: true, force: true });
    });
    const response = await fetch(record.server.url);
    const html = await response.text();
    const token = /name="review-token" content="([^"]+)"/.exec(html)[1];
    return { record, capture, response, html, headers: { 'X-Review-Token': token } };
}

describe('contained canvas transport', () => {
    it('requires an instance token, rejects foreign origins/methods, and serves only declared assets', async (t) => {
        const { record, response, headers } = await fixture(t);
        const url = record.server.url;
        assert.match(response.headers.get('content-security-policy'), /style-src 'self'/);
        assert.equal(new URL(url).search, '');
        assert.equal((await fetch(`${url}api/state`)).status, 401);
        assert.equal((await fetch(`${url}api/state`, { headers: { ...headers, Origin: 'https://example.invalid' } })).status, 403);
        assert.equal((await fetch(`${url}api/state`, { headers, method: 'DELETE' })).status, 405);
        assert.equal((await fetch(`${url}outside.json`, { headers })).status, 404);
        for (const asset of ['map.mjs', 'diagram.mjs']) {
            const served = await fetch(`${url}${asset}`);
            assert.equal(served.status, 200);
            assert.match(served.headers.get('content-type'), /text\/javascript/);
            assert.match(served.headers.get('content-security-policy'), /style-src 'self'/);
        }
        assert.equal((await fetch(`${url}api/evidence?file=missing&snapshot=${record.source.state.snapshotId}`, { headers })).status, 404);
        assert.equal(record.server.polling, false);
    });

    it('validates appearance changes and renders them into the next page shell', async (t) => {
        const { record, headers, html } = await fixture(t);
        const post = (body) => fetch(`${record.server.url}api/preferences`, { method: 'POST', headers: { ...headers, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
        assert.match(html, /data-theme="(system|light|dark)" data-contrast="(standard|more)"/);
        assert.equal((await post({ theme: 'sepia' })).status, 400);
        assert.equal((await post({ theme: 'dark', font: 'large' })).status, 400);
        assert.deepEqual(await (await post({ theme: 'dark', contrast: 'more' })).json(), { theme: 'dark', contrast: 'more' });
        const next = await (await fetch(record.server.url)).text();
        assert.match(next, /data-theme="dark" data-contrast="more"/);
        assert.equal((await post({ theme: 'system', contrast: 'standard' })).status, 200);
    });

    it('retains benign markup as source text and does not expose a publication action', async (t) => {
        const { record, headers, html } = await fixture(t);
        assert.equal(html.includes('<em>literal text</em>'), false);
        const response = await fetch(`${record.server.url}api/evidence?file=file-1&snapshot=${record.source.state.snapshotId}`, { headers });
        assert.equal((await response.json()).lines[0].text, '<em>literal text</em>');
        const forbidden = await fetch(`${record.server.url}api/feedback`, {
            method: 'POST', headers: { ...headers, 'Content-Type': 'application/json' }, body: JSON.stringify({ action: 'publish', input: {} }),
        });
        assert.equal(forbidden.status, 400);
        const malformed = await fetch(`${record.server.url}api/feedback`, {
            method: 'POST', headers: { ...headers, 'Content-Type': 'application/json' }, body: '{',
        });
        assert.equal(malformed.status, 400);
    });

    it('polls only with a subscriber and reports a corrupt source as stale without an outcome', async (t) => {
        const { record, headers, capture } = await fixture(t);
        const controller = new AbortController();
        t.after(() => controller.abort());
        const events = await fetch(`${record.server.url}api/events`, { headers, signal: controller.signal });
        const reader = events.body.getReader();
        await reader.read();
        assert.equal(record.server.polling, true);
        await schedule(capture, 0, { perspectives: ['functional'], scope: { profile: 'basic', depth: 'basic', mode: 'sweep', rationale: 'Fixture review' } });
        await reader.read();
        const updated = await (await fetch(`${record.server.url}api/state`, { headers })).json();
        assert.equal(updated.revision, 1);
        await fs.writeFile(path.join(capture.root, 'review-state.json'), JSON.stringify({ ...record.source.state, schemaVersion: 99 }));
        const stale = await (await fetch(`${record.server.url}api/state`, { headers })).json();
        assert.equal(stale.stale, true);
        assert.equal(stale.outcome, null);
        assert.equal(stale.warning.code, 'unsupported_schema');
        await reader.cancel();
        controller.abort();
        await record.server.stop();
        assert.equal(record.server.polling, false);
        assert.equal(record.server.listening, false);
    });

    it('validates actions, preserves the current source on a bad reconnect, and keeps drafts private', async (t) => {
        const { record } = await fixture(t);
        const registry = createRegistry();
        await registry.open('test-panel', async () => record);
        t.after(() => registry.closeAll());
        const call = (actionName, input) => invokeAction(registry, { instanceId: 'test-panel', actionName, input });
        const before = await call('get_state', {});
        await call('focus_item', { kind: 'file', id: 'file-1' });
        const after = await call('get_state', {});
        assert.deepEqual(after.areas, before.areas);
        assert.equal(after.focus.id, 'file-1');
        await assert.rejects(call('show_review', { state: '../outside/review-state.json' }), /uniquely identified/);
        assert.equal((await call('get_state', {})).reviewId, before.reviewId);
        await assert.rejects(call('get_state', { hidden: true }), /unsupported field/);
        assert.equal(Object.hasOwn(after.feedback, 'items'), false);
    });
    it('serves reasons and the change map and focuses a recorded reason', async (t) => {
        const { record, headers, capture } = await fixture(t);
        const reasons = [{ id: 'R1', title: 'Show literal text', why: 'The agent reads the selection as display text.', fileIds: ['file-1'], hunkIds: [] }];
        await updateContext(capture, 0, { reasons });
        const page = await (await fetch(`${record.server.url}api/state`, { headers })).json();
        assert.deepEqual(page.reasons, reasons);
        assert.equal(page.changeMap, null);
        const registry = createRegistry();
        await registry.open('reason-panel', async () => record);
        t.after(() => registry.closeAll());
        const focus = (id) => invokeAction(registry, { instanceId: 'reason-panel', actionName: 'focus_item', input: { kind: 'reason', id } });
        await focus('R1');
        assert.equal(record.focus.kind, 'reason');
        await assert.rejects(focus('R7'), /not present/);
    });

    it('routes reviewer requests, dismissal, and restore, and focuses a reviewer', async (t) => {
        const { record, headers } = await fixture(t);
        const post = async (action, input) => {
            const response = await fetch(`${record.server.url}api/feedback`, { method: 'POST', headers: { ...headers, 'Content-Type': 'application/json' }, body: JSON.stringify({ action, input }) });
            return { status: response.status, body: await response.json() };
        };
        const requested = await post('request-reviewer', { revision: 0, perspective: 'sssc', text: 'Add the SSSC reviewer to this review.' });
        assert.equal(requested.status, 200);
        const itemId = requested.body.items[0].id;
        assert.equal((await post('request-reviewer', { revision: requested.body.revision, perspective: 'sssc' })).status, 409);
        const dismissed = await post('dismiss', { revision: requested.body.revision, ids: [itemId] });
        assert.equal(dismissed.body.items[0].status, 'dismissed');
        const restored = await post('restore', { revision: dismissed.body.revision, ids: [itemId] });
        assert.equal(restored.body.items[0].status, 'queued');
        assert.equal((await post('unqueue', { revision: restored.body.revision, ids: [itemId] })).body.items[0].status, 'draft');
        const registry = createRegistry();
        await registry.open('reviewer-panel', async () => record);
        t.after(() => registry.closeAll());
        await invokeAction(registry, { instanceId: 'reviewer-panel', actionName: 'focus_item', input: { kind: 'perspective', id: 'privacy' } });
        assert.deepEqual([record.focus.kind, record.focus.id], ['perspective', 'privacy']);
    });

    it('auto-connects from waiting state via get_state (pageConnected=false) and SSE, and returns clean offline focus reason', async (t) => {
        const workspace = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-review-auto-'));
        t.after(() => fs.rm(workspace, { recursive: true, force: true }));
        const source = await openReview(workspace, {});
        const record = { source, focus: null, sessions: undefined, models: undefined, sessionOptions: undefined, server: null };
        record.server = createCanvasServer(record, { pollMs: 20, log: () => {} });
        const registry = createRegistry();
        await registry.open('waiting-panel', async () => record);
        t.after(() => registry.closeAll());
        const call = (actionName, input) => invokeAction(registry, { instanceId: 'waiting-panel', actionName, input });

        const waitingState = await call('get_state', {});
        assert.equal(waitingState.waiting, true);
        assert.equal(waitingState.reason, 'waiting-for-review');
        assert.equal(waitingState.pageConnected, false);
        await assert.rejects(call('focus_item', { kind: 'file', id: 'file-1' }), /Waiting for Code Review/);

        // Capture writes review-state.json while no UI page is connected -> get_state refreshes from disk & auto-connects.
        const captured = await captureReview(workspace, { kind: 'selected', selection: [{ path: 'hello.js', startLine: 1, endLine: 1, text: 'hi();' }] });
        const liveState = await call('get_state', {});
        assert.equal(liveState.waiting, false);
        assert.equal(liveState.reviewId, captured.state.reviewId);
        assert.equal(liveState.pageConnected, false);

        // focus_item while offline returns { delivered: false, reason }.
        const offlineFocus = await call('focus_item', { kind: 'file', id: 'file-1' });
        assert.equal(offlineFocus.delivered, false);
        assert.match(offlineFocus.reason, /No canvas page is connected/);

        // Connect an SSE subscriber -> focus_item now reports delivered: true.
        const html = await (await fetch(record.server.url)).text();
        const token = /name="review-token" content="([^"]+)"/.exec(html)[1];
        const controller = new AbortController();
        t.after(() => controller.abort());
        const events = await fetch(`${record.server.url}api/events`, { headers: { 'X-Review-Token': token }, signal: controller.signal });
        const reader = events.body.getReader();
        await reader.read();
        const onlineFocus = await call('focus_item', { kind: 'file', id: 'file-1' });
        assert.equal(onlineFocus.delivered, true);
        await reader.cancel();
        controller.abort();
    });

    it('supports set_models, workspace model-catalog discovery, set_sessions, /api/sessions, and preference feedback actions', async (t) => {
        const sessionStateRoot = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-session-root-'));
        const wsA = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-ws-a-'));
        const wsB = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-ws-b-'));
        t.after(async () => {
            await fs.rm(sessionStateRoot, { recursive: true, force: true });
            await fs.rm(wsA, { recursive: true, force: true });
            await fs.rm(wsB, { recursive: true, force: true });
        });
        const idA = '11111111-1111-4111-8111-111111111111';
        const idB = '22222222-2222-4222-8222-222222222222';
        await fs.mkdir(path.join(sessionStateRoot, idA), { recursive: true });
        await fs.mkdir(path.join(sessionStateRoot, idB), { recursive: true });
        await fs.writeFile(path.join(sessionStateRoot, idA, 'workspace.yaml'), `cwd: ${wsA}\nsummary: Review A\nbranch: feat/a\n`);
        await fs.writeFile(path.join(sessionStateRoot, idB, 'workspace.yaml'), `cwd: ${wsB}\nsummary: Review B\nbranch: feat/b\n`);
        await fs.mkdir(path.join(wsA, 'scripts', 'linting'), { recursive: true });
        await fs.writeFile(path.join(wsA, 'scripts', 'linting', 'model-catalog.json'), JSON.stringify({
            models: [{ id: 'gpt-6.2-sol', status: 'active' }, { id: 'old-model', status: 'deprecated' }],
        }));
        await captureReview(wsA, { kind: 'selected', selection: [{ path: 'a.js', startLine: 1, endLine: 1, text: 'a();' }] });

        const sessionOptions = { root: sessionStateRoot };
        const source = await openReview(wsA, { session: idA }, sessionOptions);
        const record = { source, focus: null, sessions: [idA, idB], models: ['gemini-4-neon'], sessionOptions, server: null };
        record.server = createCanvasServer(record, { pollMs: 20, log: () => {} });
        const registry = createRegistry();
        await registry.open('coord-panel', async () => record);
        t.after(() => registry.closeAll());

        const call = (actionName, input) => invokeAction(registry, { instanceId: 'coord-panel', actionName, input });
        const setRes = await call('set_models', { models: ['claude-sonnet-5.5', 'gemini-4-neon'] });
        assert.equal(setRes.models, 2);
        const stateSummary = await call('get_state', {});
        assert.deepEqual(stateSummary.availableModels, ['claude-sonnet-5.5', 'gemini-4-neon', 'gpt-6.2-sol']);

        const html = await (await fetch(record.server.url)).text();
        const token = /name="review-token" content="([^"]+)"/.exec(html)[1];
        const headers = { 'X-Review-Token': token, 'Content-Type': 'application/json' };
        const sessionsRes = await (await fetch(`${record.server.url}api/sessions`, { headers })).json();
        assert.deepEqual(sessionsRes.sessions.map((s) => [s.id, s.hasReview, s.waiting]), [
            [idA, true, false],
            [idB, false, true],
        ]);

        // Route review-pref and save-instructions via /api/feedback.
        const prefRes = await (await fetch(`${record.server.url}api/feedback`, {
            method: 'POST', headers,
            body: JSON.stringify({ action: 'review-pref', input: { revision: 0, scope: 'functional', target: 'new-session', subagents: 'use', model: 'gemini-4-neon', note: 'Check edge cases' } }),
        })).json();
        assert.equal(prefRes.items[0].kind, 'review-pref');
        const saveRes = await (await fetch(`${record.server.url}api/feedback`, {
            method: 'POST', headers,
            body: JSON.stringify({ action: 'save-instructions', input: { revision: prefRes.revision, destination: 'agents-md', summary: 'Persist functional preferences.' } }),
        })).json();
        assert.equal(saveRes.items[1].kind, 'save-instructions');

        // Switch to waiting session B via /api/show-session.
        const switched = await (await fetch(`${record.server.url}api/show-session`, {
            method: 'POST', headers, body: JSON.stringify({ session: idB }),
        })).json();
        assert.equal(switched.waiting, true);
        assert.equal(switched.boundSession, idB);

        const setSessionsRes = await call('set_sessions', { sessions: [idA] });
        assert.equal(setSessionsRes.sessions, 1);
    });

    it('memoizes readWorkspaceModels by real path, mtime, and size while preserving symlink checks', async (t) => {
        const ws = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-models-cache-'));
        const outside = await fs.mkdtemp(path.join(os.tmpdir(), 'hve-models-out-'));
        t.after(async () => {
            await fs.rm(ws, { recursive: true, force: true });
            await fs.rm(outside, { recursive: true, force: true });
        });
        const catalogDir = path.join(ws, 'scripts', 'linting');
        const catalogPath = path.join(catalogDir, 'model-catalog.json');
        await fs.mkdir(catalogDir, { recursive: true });
        await fs.writeFile(catalogPath, JSON.stringify({ models: [{ id: 'gpt-6.2-sol', status: 'ga' }] }));

        let reads = 0;
        const trackedFs = {
            readFile: async (...args) => {
                reads += 1;
                return fs.readFile(...args);
            },
        };
        assert.deepEqual(await readWorkspaceModels(ws, { fs: trackedFs }), ['gpt-6.2-sol']);
        assert.deepEqual(await readWorkspaceModels(ws, { fs: trackedFs }), ['gpt-6.2-sol']);
        assert.equal(reads, 1, 'second unchanged read should hit the memoization cache');

        // Mutating the catalog changes size/mtime and invalidates the cache immediately.
        await fs.writeFile(catalogPath, JSON.stringify({ models: [{ id: 'gpt-6.2-sol', status: 'ga' }, { id: 'gemini-4-neon', status: 'ga' }] }));
        assert.deepEqual(await readWorkspaceModels(ws, { fs: trackedFs }), ['gemini-4-neon', 'gpt-6.2-sol']);
        assert.equal(reads, 2);

        // Replacing with a symlink is still rejected before cache lookup.
        const outsideFile = path.join(outside, 'model-catalog.json');
        await fs.writeFile(outsideFile, JSON.stringify({ models: [{ id: 'escaped-model', status: 'ga' }] }));
        await fs.rm(catalogPath);
        await fs.symlink(outsideFile, catalogPath);
        assert.deepEqual(await readWorkspaceModels(ws, { fs: trackedFs }), []);
    });
});
