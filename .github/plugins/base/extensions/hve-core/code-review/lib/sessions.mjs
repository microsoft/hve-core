// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { check, ReviewError } from '../../../../skills/coding-standards/code-review/scripts/lib/model.mjs';

export const MAX_SESSIONS = 50;
export const MAX_MODELS = 200;
const SESSION_STATE_DIR = 'session-state';
export const WORKSPACE_FILE = 'workspace.yaml';
const MAX_WORKSPACE_BYTES = 64 * 1024;
const MAX_MODEL_CATALOG_BYTES = 512 * 1024;
const MAX_MODEL_CATALOG_CACHE = 32;
const MAX_DISCOVERY_ENTRIES = 500;
const KEY_RE = /^([A-Za-z_][A-Za-z0-9_-]*):(?:\s(.*))?$/;
const COPILOT_SESSION_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE_DIR_RE = /^\d{4}-\d{2}-\d{2}$/;
const REVIEW_DIR_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/;
const MODEL_CATALOG_REL = path.join('scripts', 'linting', 'model-catalog.json');
/** @type {Map<string, string[]>} */
const MODEL_CATALOG_CACHE = new Map();

/** True when `value` is a canonical Copilot session UUID. */
export function isCopilotSessionId(value) {
    return typeof value === 'string' && COPILOT_SESSION_RE.test(value);
}

/** Alphanumeric comparator for model IDs (`gemini-4-carbon`, `gemini-4-hydrogen`, `gemini-4-neon`). */
export const compareModelIds = (a, b) => a.localeCompare(b, undefined, { numeric: true, sensitivity: 'base' });

/** Normalizes an optional list of Copilot session IDs: deduplicated and lowercased in given order. */
export function sessionListOf(value) {
    check(Array.isArray(value) && value.every(isCopilotSessionId), 'sessions must be a list of Copilot session IDs (UUIDs).', 'invalid_input');
    check(value.length <= MAX_SESSIONS, `sessions lists at most ${MAX_SESSIONS} Copilot sessions.`, 'invalid_input');
    return [...new Set(value.map((entry) => entry.toLowerCase()))];
}

/** Normalizes an optional list of model IDs: trimmed, deduplicated, and alphanumerically sorted. */
export function modelListOf(value) {
    check(Array.isArray(value) && value.every((item) => typeof item === 'string' && item.trim().length > 0 && item.trim().length <= 120 && !/[\n\r\u2028\u2029\0]/.test(item)),
        'models must be a list of non-empty single-line model ID strings.', 'invalid_input');
    check(value.length <= MAX_MODELS, `models lists at most ${MAX_MODELS} model IDs.`, 'invalid_input');
    return [...new Set(value.map((item) => item.trim()))].sort(compareModelIds);
}

function inside(base, target) {
    const relative = path.relative(base, target);
    return relative !== '' && relative.split(path.sep)[0] !== '..' && !path.isAbsolute(relative);
}

/** Resolves the local Copilot `session-state` root directory. */
export function resolveSessionStateRoot(options = {}) {
    const env = options.env ?? process.env;
    const workspacePath = options.workspacePath;
    if (typeof workspacePath === 'string' && workspacePath.length > 0) {
        const normalized = path.resolve(workspacePath);
        const parent = path.dirname(normalized);
        if (path.basename(parent) === SESSION_STATE_DIR && isCopilotSessionId(path.basename(normalized))) {
            return { root: parent, source: 'workspace' };
        }
    }
    if (typeof env.COPILOT_HOME === 'string' && env.COPILOT_HOME.length > 0) {
        return { root: path.join(env.COPILOT_HOME, SESSION_STATE_DIR), source: 'COPILOT_HOME' };
    }
    return { root: path.join(options.homedir ?? os.homedir(), '.copilot', SESSION_STATE_DIR), source: 'home' };
}

function scalarOf(raw) {
    if (raw === '' || raw === '~' || raw === 'null') return null;
    if (raw === 'true') return true;
    if (raw === 'false') return false;
    if (raw.length >= 2 && raw.startsWith("'") && raw.endsWith("'")) return raw.slice(1, -1).replace(/''/g, "'");
    if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
        try {
            return JSON.parse(raw);
        } catch {
            return raw.slice(1, -1);
        }
    }
    return raw;
}

/** Parses top-level `key: value` lines from a Copilot `workspace.yaml`. */
export function parseWorkspaceYaml(text) {
    /** @type {Record<string, string | boolean | null>} */
    const values = {};
    for (const line of String(text).replace(/\r\n?/g, '\n').split('\n')) {
        const match = KEY_RE.exec(line);
        if (match) values[match[1]] = scalarOf((match[2] ?? '').trim());
    }
    return values;
}

async function readSmallFile(api, file) {
    const stat = await api.lstat(file).catch(() => null);
    if (!stat?.isFile() || stat.isSymbolicLink() || stat.size > MAX_WORKSPACE_BYTES) return null;
    return api.readFile(file, 'utf8').catch(() => null);
}

/** Reads local Copilot session folders under one `session-state` root with containment checks. */
export function sessionFolderReader(options = {}) {
    const api = { ...fs, ...options.fs };
    const stateRoot = options.root ?? resolveSessionStateRoot(options).root;
    /** @type {Promise<string | null> | undefined} */
    let realRoot;
    return {
        async read(sessionId) {
            if (!isCopilotSessionId(sessionId)) {
                throw new ReviewError('session_invalid', 'session must be a Copilot session ID (a UUID).');
            }
            const id = sessionId.toLowerCase();
            realRoot ??= api.realpath(stateRoot).catch(() => null);
            const root = await realRoot;
            const folder = root ? await api.realpath(path.join(stateRoot, id)).catch(() => null) : null;
            if (!folder) throw new ReviewError('session_not_found', `No Copilot session ${id} was found in ${stateRoot}.`);
            if (!inside(root, folder)) throw new ReviewError('session_invalid', `Copilot session ${id} is outside ${stateRoot}.`);
            const yamlPath = path.join(folder, WORKSPACE_FILE);
            const text = await readSmallFile(api, yamlPath);
            if (text === null) throw new ReviewError('session_no_workspace', `Copilot session ${id} has no readable ${WORKSPACE_FILE}.`);
            return { id, yamlPath, meta: parseWorkspaceYaml(text) };
        },
    };
}

/**
 * Verifies a workspace directory and inspects `.copilot-tracking/reviews/code-reviews`.
 * Strictly rejects symlinked or non-directory tracking path segments; distinguishes an absent
 * tracking tree (`kind: 'waiting'`) from an invalid path.
 */
export async function inspectWorkspaceTracking(workspaceRoot, options = {}) {
    const api = { ...fs, ...options.fs };
    check(typeof workspaceRoot === 'string' && path.isAbsolute(workspaceRoot), 'The host must supply the workspace working directory.', 'workspace_unavailable');
    const wsStat = await api.stat(workspaceRoot).catch(() => null);
    check(wsStat?.isDirectory(), 'Workspace directory does not exist.', 'workspace_unavailable');
    const realRoot = await api.realpath(workspaceRoot);
    const segments = ['.copilot-tracking', 'reviews', 'code-reviews'];
    let current = realRoot;
    for (const part of segments) {
        current = path.join(current, part);
        let stat = null;
        try {
            stat = await api.lstat(current);
        } catch (error) {
            if (error?.code === 'ENOENT') {
                return { kind: 'waiting', repository: realRoot, detail: current };
            }
            throw error;
        }
        check(!stat.isSymbolicLink(), `Symlink access refused: ${part}.`, 'path_outside');
        check(stat.isDirectory(), `${part} must be a directory.`, 'invalid_path');
        const realCurrent = await api.realpath(current);
        check(inside(realRoot, realCurrent), `${part} escaped the workspace root.`, 'path_outside');
    }
    return { kind: 'ready', repository: realRoot, reviewsRoot: current };
}

/** Inspects a local Copilot session's workspace, allowing an absent `.copilot-tracking` folder as waiting while rejecting symlinks. */
export async function inspectSessionWorkspace(sessionId, options = {}) {
    const api = { ...fs, ...options.fs };
    const session = await sessionFolderReader(options).read(sessionId);
    const { id, meta } = session;
    const candidates = [...new Set([meta.git_root, meta.cwd].filter((value) => typeof value === 'string' && path.isAbsolute(value)))];
    if (!candidates.length) {
        throw new ReviewError('session_no_workspace', `Copilot session ${id} records no workspace folder.`);
    }
    let waiting = null;
    let firstError = null;
    for (const candidate of candidates) {
        try {
            const inspected = await inspectWorkspaceTracking(candidate, { fs: api });
            if (inspected.kind === 'ready') return { ...inspected, session };
            if (!waiting) waiting = { ...inspected, session };
        } catch (error) {
            if (error?.code === 'path_outside' || error?.code === 'invalid_path') throw error;
            firstError ??= error;
        }
    }
    if (waiting) return waiting;
    throw firstError ?? new ReviewError('session_no_workspace', `Copilot session ${id} workspace folder could not be opened.`);
}

/**
 * Finds the most recently updated `review-state.json` under `.copilot-tracking/reviews/code-reviews/`.
 * Ignores symlinks and returns a workspace-relative POSIX path, or `null` when none exists yet.
 */
export async function findLatestReviewState(reviewsRoot, options = {}) {
    const api = { ...fs, ...options.fs };
    const dates = await api.readdir(reviewsRoot).catch(() => []);
    const candidates = [];
    let seen = 0;
    for (const dateDir of dates) {
        if (!DATE_DIR_RE.test(dateDir)) continue;
        const datePath = path.join(reviewsRoot, dateDir);
        const dateStat = await api.lstat(datePath).catch(() => null);
        if (!dateStat || dateStat.isSymbolicLink() || !dateStat.isDirectory()) continue;
        const reviews = await api.readdir(datePath).catch(() => []);
        for (const reviewDir of reviews) {
            if (++seen > MAX_DISCOVERY_ENTRIES) break;
            if (!REVIEW_DIR_RE.test(reviewDir)) continue;
            const dirPath = path.join(datePath, reviewDir);
            const dirStat = await api.lstat(dirPath).catch(() => null);
            if (!dirStat || dirStat.isSymbolicLink() || !dirStat.isDirectory()) continue;
            const statePath = path.join(dirPath, 'review-state.json');
            const stateStat = await api.lstat(statePath).catch(() => null);
            if (!stateStat || stateStat.isSymbolicLink() || !stateStat.isFile()) continue;
            candidates.push({
                relative: `.copilot-tracking/reviews/code-reviews/${dateDir}/${reviewDir}/review-state.json`,
                mtimeMs: stateStat.mtimeMs,
            });
        }
        if (seen > MAX_DISCOVERY_ENTRIES) break;
    }
    if (!candidates.length) return null;
    candidates.sort((left, right) => right.mtimeMs - left.mtimeMs || right.relative.localeCompare(left.relative));
    return candidates[0].relative;
}

/** Lists local Copilot sessions (optionally filtered to `sessionIds`) and their Code Review readiness. */
export async function listCopilotSessions(options = {}) {
    const api = { ...fs, ...options.fs };
    const stateRoot = options.root ?? resolveSessionStateRoot(options).root;
    let ids = options.sessionIds ? [...options.sessionIds] : null;
    if (!ids) {
        const entries = await api.readdir(stateRoot).catch(() => []);
        const valid = [];
        for (const name of entries) {
            if (!isCopilotSessionId(name)) continue;
            const stat = await api.lstat(path.join(stateRoot, name)).catch(() => null);
            if (!stat || stat.isSymbolicLink() || !stat.isDirectory()) continue;
            valid.push({ id: name.toLowerCase(), mtimeMs: stat.mtimeMs });
        }
        valid.sort((left, right) => right.mtimeMs - left.mtimeMs);
        ids = valid.slice(0, MAX_SESSIONS).map((entry) => entry.id);
    }
    const sessions = [];
    for (const id of ids) {
        try {
            const inspected = await inspectSessionWorkspace(id, { ...options, root: stateRoot, fs: api });
            const latest = inspected.kind === 'ready' ? await findLatestReviewState(inspected.reviewsRoot, { fs: api }) : null;
            const meta = inspected.session.meta;
            sessions.push({
                id,
                summary: typeof meta.summary === 'string' && meta.summary.trim() ? meta.summary.trim() : null,
                branch: typeof meta.branch === 'string' && meta.branch.trim() ? meta.branch.trim() : null,
                repository: typeof meta.repository === 'string' && meta.repository.trim() ? meta.repository.trim() : path.basename(inspected.repository),
                workspaceRoot: inspected.repository,
                hasReview: Boolean(latest),
                statePath: latest,
                waiting: !latest,
                current: Boolean(options.currentSessionId && options.currentSessionId.toLowerCase() === id),
            });
        } catch {
            // Skip inaccessible or invalid session entries in the picker listing.
        }
    }
    return { sessions, skipped: Math.max(0, ids.length - sessions.length) };
}

/**
 * Optionally reads active model IDs from `<root>/scripts/linting/model-catalog.json` when present
 * as a small regular file inside the workspace root; silently returns `[]` otherwise.
 * Trust-boundary checks run before memoization, and the cache key includes `realTarget`, `mtimeMs`,
 * and `size` so edits, deletions, or symlink replacements invalidate immediately.
 */
export async function readWorkspaceModels(root, options = {}) {
    if (typeof root !== 'string' || !path.isAbsolute(root)) return [];
    const api = options.fs ? { ...fs, ...options.fs } : fs;
    const target = path.join(root, MODEL_CATALOG_REL);
    try {
        const stat = await api.lstat(target);
        if (stat.isSymbolicLink() || !stat.isFile() || stat.size > MAX_MODEL_CATALOG_BYTES) return [];
        const realRoot = await api.realpath(root);
        const realTarget = await api.realpath(target);
        if (!inside(realRoot, realTarget)) return [];
        const key = `${realTarget}\0${stat.mtimeMs}\0${stat.size}`;
        const cached = MODEL_CATALOG_CACHE.get(key);
        if (cached) return [...cached];
        const raw = JSON.parse(await api.readFile(realTarget, 'utf8'));
        const list = Array.isArray(raw?.models) ? raw.models : [];
        const models = [...new Set(list
            .filter((entry) => entry && typeof entry.id === 'string' && entry.id.trim() && !/^(deprecated|retired)$/i.test(String(entry.status ?? '')))
            .map((entry) => entry.id.trim()))].sort(compareModelIds);
        if (MODEL_CATALOG_CACHE.size >= MAX_MODEL_CATALOG_CACHE) {
            MODEL_CATALOG_CACHE.delete(MODEL_CATALOG_CACHE.keys().next().value);
        }
        MODEL_CATALOG_CACHE.set(key, models);
        return [...models];
    } catch {
        return [];
    }
}
