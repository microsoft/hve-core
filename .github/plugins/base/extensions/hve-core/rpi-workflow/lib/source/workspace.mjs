// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { createHash } from 'node:crypto';
import { constants as fsConstants } from 'node:fs';
import fs from 'node:fs/promises';
import path from 'node:path';

import { buildTraces, ModelError } from '../model.mjs';
import { assembleSession, lineageStatusOf, mergeImport, withoutDispositions } from './assemble.mjs';
import { titleOf, parseDocument } from './markdown.mjs';
import { ARTIFACT_KINDS, artifactKind, parseArtifact, parseState } from './parse.mjs';
import { buildTree, humanizeSlug } from './tree.mjs';
import { checkWorkspacePath, FileError, resolveWorkspaceFile } from '../workspace-files.mjs';

/**
 * Finds and reads RPI sessions in a workspace. Every read stays inside the workspace's
 * `.copilot-tracking` folder: paths come from input and from agent-written state files,
 * so each one is resolved, checked against the real path of that folder, refused when it
 * is a symlink, limited to `.md` and `.json` files, and capped in size. State files must
 * also sit in a session folder: `.copilot-tracking/rpi-sessions/<date>/<session>/`.
 */

export class SourceError extends ModelError {}

export const TRACKING_DIR = '.copilot-tracking';
export const SESSIONS_DIR = 'rpi-sessions';
export const MAX_FILE_BYTES = 2 * 1024 * 1024;
const MAX_MODEL_CATALOG_BYTES = 512 * 1024;
const MAX_MODEL_CATALOG_CACHE = 32;
const MODEL_CATALOG_REL = path.join('scripts', 'linting', 'model-catalog.json');
/** @type {Map<string, string[]>} */
const MODEL_CATALOG_CACHE = new Map();

/**
 * Optionally reads active model IDs from `<root>/scripts/linting/model-catalog.json` when present
 * as a small regular file inside the workspace root; silently returns `[]` otherwise.
 * Trust-boundary checks run before memoization, and the cache key includes `realTarget`, `mtimeMs`,
 * and `size` so edits, deletions, or symlink replacements invalidate immediately.
 *
 * @param {string | null | undefined} root
 * @param {{ fs?: Partial<typeof fs> }} [options]
 * @returns {Promise<string[]>}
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
            .map((entry) => entry.id.trim()))];
        if (MODEL_CATALOG_CACHE.size >= MAX_MODEL_CATALOG_CACHE) {
            MODEL_CATALOG_CACHE.delete(MODEL_CATALOG_CACHE.keys().next().value);
        }
        MODEL_CATALOG_CACHE.set(key, models);
        return [...models];
    } catch {
        return [];
    }
}
const MAX_STATE_FILES = 2000;
const STATE_FILE_RE = /-state\.json$/;
const ARTIFACT_KEYS = ['research', 'plan', 'critique', 'changes', 'review', 'refinement'];
const SKIPPED_SHOWN = 5;

const toPosix = (value) => value.split(path.sep).join('/');
const normalizeLink = (value) => (value ? toPosix(path.normalize(value)).replace(/^\.\//, '') : value);
const inside = (base, target) => {
    const relative = path.relative(base, target);
    return relative !== '' && !relative.startsWith('..') && !path.isAbsolute(relative);
};

/**
 * Inspects candidate workspace directories for a real (non-symlinked) `.copilot-tracking` folder.
 * Distinguishes an absent `.copilot-tracking` folder (`ENOENT`) in an existing real directory
 * (`kind: 'waiting'`) from a symlinked/non-directory tracking path or missing candidate
 * (`kind: 'unavailable'`).
 *
 * @param {(string | null | undefined)[]} candidates
 * @param {{ fs?: Partial<typeof fs> }} [options]
 * @returns {Promise<{ kind: 'ready', workspace: { root: string, tracking: string } } | { kind: 'waiting', workspaceRoot: string, detail: string } | { kind: 'unavailable', tried: string[], hasInvalidTracking: boolean }>}
 */
export async function inspectTrackingCandidates(candidates, options = {}) {
    const api = options.fs ? { ...fs, ...options.fs } : fs;
    const tried = [];
    let hasInvalidTracking = false;
    let waiting = null;
    for (const candidate of candidates) {
        if (typeof candidate !== 'string' || !path.isAbsolute(candidate) || tried.includes(candidate)) continue;
        tried.push(candidate);
        const tracking = path.join(candidate, TRACKING_DIR);
        let stat = null;
        let enoent = false;
        try {
            stat = await api.lstat(tracking);
        } catch (error) {
            enoent = error?.code === 'ENOENT';
        }
        if (stat?.isDirectory()) {
            const root = await api.realpath(candidate);
            return { kind: 'ready', workspace: { root, tracking: await api.realpath(tracking) } };
        }
        if (stat) {
            hasInvalidTracking = true;
            continue;
        }
        if (enoent && !waiting) {
            const dirStat = await api.stat(candidate).catch(() => null);
            if (dirStat?.isDirectory()) {
                const realRoot = await api.realpath(candidate).catch(() => null);
                if (realRoot) waiting = { kind: 'waiting', workspaceRoot: realRoot, detail: tracking };
            }
        }
    }
    if (!hasInvalidTracking && waiting) return waiting;
    return { kind: 'unavailable', tried, hasInvalidTracking };
}

/**
 * Inspects candidate workspace roots, distinguishing an absent `.copilot-tracking` folder in an
 * existing real workspace directory (`kind: 'waiting'`) from symlinked/non-directory tracking paths
 * or non-existent candidates (which throw `SourceError('source_unavailable', ...)`).
 *
 * @param {(string | null | undefined)[]} candidates Usually the open request's working directory, then the process working directory.
 * @returns {Promise<{ kind: 'ready', workspace: { root: string, tracking: string } } | { kind: 'waiting', workspaceRoot: string, detail: string }>}
 */
export async function inspectWorkspace(candidates) {
    const result = await inspectTrackingCandidates(candidates);
    if (result.kind === 'ready' || result.kind === 'waiting') return result;
    throw new SourceError('source_unavailable', `No ${TRACKING_DIR} folder was found in ${result.tried.length ? result.tried.join(' or ') : 'the session working directory'}.`);
}

/**
 * Resolves the workspace root: the first candidate that contains a real (not linked)
 * `.copilot-tracking` folder.
 *
 * @param {(string | null | undefined)[]} candidates Usually the open request's working directory, then the process working directory.
 * @returns {Promise<{ root: string, tracking: string }>}
 */
export async function resolveWorkspace(candidates) {
    const result = await inspectWorkspace(candidates);
    if (result.kind === 'ready') return result.workspace;
    const tried = [...new Set(candidates.filter((candidate) => typeof candidate === 'string' && path.isAbsolute(candidate)))];
    throw new SourceError('source_unavailable', `No ${TRACKING_DIR} folder was found in ${tried.length ? tried.join(' or ') : 'the session working directory'}.`);
}

/**
 * Checks a path and returns its facts without reading it.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} target Workspace-relative or absolute path.
 */
export async function inspectContained(workspace, target) {
    if (typeof target !== 'string' || !target.trim()) {
        throw new SourceError('source_invalid', 'A file path is required.');
    }
    const absolute = path.resolve(workspace.root, target);
    if (!/\.(md|json)$/i.test(absolute)) {
        throw new SourceError('source_invalid', `${target} is not a Markdown or JSON file.`);
    }
    const stat = await fs.lstat(absolute).catch((error) => {
        throw new SourceError(error?.code === 'ENOENT' ? 'source_not_found' : 'source_invalid', `${target} could not be read.`);
    });
    if (stat.isSymbolicLink() || !stat.isFile()) {
        throw new SourceError('source_invalid', `${target} is not a regular file.`);
    }
    const real = await fs.realpath(absolute);
    if (!inside(workspace.tracking, real)) {
        throw new SourceError('source_outside', `${target} is outside ${TRACKING_DIR}.`);
    }
    if (stat.size > MAX_FILE_BYTES) {
        throw new SourceError('source_too_large', `${target} is larger than ${MAX_FILE_BYTES / 1024 / 1024} MB.`);
    }
    return { path: toPosix(path.relative(workspace.root, real)), absolute: real, size: stat.size, mtimeMs: stat.mtimeMs };
}

/**
 * Reads a contained file as text.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} target
 */
export async function readContained(workspace, target) {
    const facts = await inspectContained(workspace, target);
    const text = await fs.readFile(facts.absolute, 'utf8');
    return { ...facts, text };
}

/** Size and modification time as a change key, or `missing`. */
export async function signatureOf(workspace, target) {
    try {
        const facts = await inspectContained(workspace, target);
        return `${facts.size}:${facts.mtimeMs}`;
    } catch {
        return 'missing';
    }
}

async function listDir(dir) {
    return fs.readdir(dir, { withFileTypes: true }).catch(() => []);
}

/**
 * The session a state path belongs to: `<date>/<session>` and its parts, or null when the
 * path is not in a session folder.
 *
 * @param {string} statePath Workspace-relative path.
 */
export function sessionOf(statePath) {
    const parts = String(statePath).split('/');
    const at = parts.lastIndexOf(SESSIONS_DIR);
    if (at < 0 || parts.length - at !== 4) return null;
    const [date, folder] = parts.slice(at + 1, at + 3);
    return { key: `${date}/${folder}`, date, folder };
}

/**
 * Checks a state path: a contained `*-state.json` regular file in a session folder.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} target Workspace-relative or absolute path.
 */
export async function inspectState(workspace, target) {
    if (typeof target === 'string' && target.trim() && !STATE_FILE_RE.test(target.trim())) {
        throw new SourceError('source_invalid', `${target} is not an RPI state file; state files end in -state.json.`);
    }
    const facts = await inspectContained(workspace, target);
    const segments = path.relative(path.join(workspace.tracking, SESSIONS_DIR), facts.absolute).split(path.sep);
    if (segments[0] === '..' || path.isAbsolute(segments.join(path.sep))) {
        throw new SourceError('source_outside', `${target} is outside ${TRACKING_DIR}/${SESSIONS_DIR}.`);
    }
    if (segments.length !== 3) {
        throw new SourceError('source_outside', `${target} is not in a session folder, ${TRACKING_DIR}/${SESSIONS_DIR}/<date>/<session>/.`);
    }
    return facts;
}

/**
 * Every state file in a session folder, newest first, and the state files the canvas
 * skips because they sit directly in a date folder (the layout before session folders).
 * Links and files that are too large are left out.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @returns {Promise<{ states: { path: string, mtimeMs: number, size: number, session: string }[], skipped: string[] }>}
 */
export async function scanStates(workspace) {
    const base = path.join(workspace.tracking, SESSIONS_DIR);
    const states = [];
    const skipped = [];
    for (const day of await listDir(base)) {
        if (!day.isDirectory()) continue;
        for (const entry of await listDir(path.join(base, day.name))) {
            const absolute = path.join(base, day.name, entry.name);
            if (entry.isFile() && STATE_FILE_RE.test(entry.name)) {
                skipped.push(toPosix(path.relative(workspace.root, absolute)));
                continue;
            }
            if (!entry.isDirectory()) continue;
            for (const file of await listDir(absolute)) {
                if (!file.isFile() || !STATE_FILE_RE.test(file.name) || states.length >= MAX_STATE_FILES) continue;
                const target = path.join(absolute, file.name);
                const stat = await fs.lstat(target).catch(() => null);
                if (stat?.isFile() && stat.size <= MAX_FILE_BYTES) {
                    states.push({ path: toPosix(path.relative(workspace.root, target)), mtimeMs: stat.mtimeMs, size: stat.size, session: `${day.name}/${entry.name}` });
                }
            }
        }
    }
    states.sort((a, b) => b.mtimeMs - a.mtimeMs || a.path.localeCompare(b.path));
    return { states, skipped: skipped.sort() };
}

/**
 * Every state file in a session folder, newest first.
 *
 * @param {{ root: string, tracking: string }} workspace
 */
export async function listStates(workspace) {
    return (await scanStates(workspace)).states;
}

/**
 * Reads and normalizes a state file, which must sit in a session folder. Link paths come
 * back normalized to workspace-relative POSIX form.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} statePath
 */
export async function loadState(workspace, statePath) {
    const facts = await inspectState(workspace, statePath);
    const text = await fs.readFile(facts.absolute, 'utf8');
    let raw;
    try {
        raw = JSON.parse(text);
    } catch {
        throw new SourceError('source_invalid', `${facts.path} is not valid JSON.`);
    }
    const state = parseState(raw);
    if (state.parent) state.parent = { ...state.parent, statePath: normalizeLink(state.parent.statePath) };
    state.children = state.children.map((link) => ({ ...link, statePath: normalizeLink(link.statePath) }));
    return { path: facts.path, mtimeMs: facts.mtimeMs, size: facts.size, state };
}

/** Readable states for scan entries, newest first; unreadable ones are skipped. */
async function loadAll(workspace, entries) {
    const loaded = [];
    for (const entry of entries) {
        const state = await loadState(workspace, entry.path).catch(() => null);
        if (state?.state.taskId) loaded.push(state);
    }
    return loaded;
}

/**
 * Resolves a task reference to its state file. `current` is the most recently changed
 * task whose session is running, or the most recently changed task when no session runs;
 * a task ID is the newest state file for that task.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} ref
 */
export async function resolveTask(workspace, ref) {
    const states = await loadAll(workspace, await listStates(workspace));
    const warnings = [];
    if (ref === 'current') {
        const pick = states.find((entry) => entry.state.sessionStatus?.toLowerCase() === 'running') ?? states[0];
        if (!pick) throw new SourceError('source_not_found', `No RPI session state was found in ${TRACKING_DIR}/${SESSIONS_DIR}.`);
        return { statePath: pick.path, taskId: pick.state.taskId, warnings };
    }
    const matches = states.filter((entry) => entry.state.taskId === ref);
    if (!matches.length) throw new SourceError('source_not_found', `No RPI session state for task ${ref} was found.`);
    if (matches.length > 1) warnings.push(`Task ${ref} has ${matches.length} state files; showing the newest, ${matches[0].path}.`);
    return { statePath: matches[0].path, taskId: ref, warnings };
}

/**
 * Resolves a state path given as input.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} statePath
 */
export async function resolveState(workspace, statePath) {
    const loaded = await loadState(workspace, statePath);
    if (!loaded.state.taskId) throw new SourceError('source_invalid', `${loaded.path} has no task_id.`);
    return { statePath: loaded.path, taskId: loaded.state.taskId, warnings: [] };
}

async function titleFor(workspace, state) {
    for (const key of ['plan', 'research']) {
        const target = state.artifacts[key];
        if (!target) continue;
        const file = await readContained(workspace, target).catch(() => null);
        const title = file ? titleOf(parseDocument(file.text.slice(0, 4096))).replace(/^[^:]*:\s*/, '').trim() : '';
        if (title && artifactKind(file.text.slice(0, 4096)) === key) return title;
    }
    return state.taskId;
}

/** A readable name for a session: its first task's title, unless that is just the task ID. */
async function nameFromTask(workspace, loaded, folder) {
    if (!loaded) return humanizeSlug(folder);
    const title = await titleFor(workspace, loaded.state);
    return title && title !== loaded.state.taskId ? title : humanizeSlug(folder);
}

/**
 * Every session folder in the workspace, most recently changed first, and the state files
 * skipped because they are not in a session folder.
 *
 * @param {{ root: string, tracking: string }} workspace
 */
export async function listSessions(workspace) {
    const { states, skipped } = await scanStates(workspace);
    const groups = new Map();
    for (const entry of states) {
        if (!groups.has(entry.session)) groups.set(entry.session, []);
        groups.get(entry.session).push(entry);
    }
    const sessions = [];
    for (const [key, entries] of groups) {
        const [date, folder] = key.split('/');
        const loaded = await loadAll(workspace, entries);
        const named = loaded.find((entry) => entry.state.sessionName);
        const running = loaded.find((entry) => lineageStatusOf(entry.state) === 'running') ?? null;
        const first = loaded.filter((entry) => !entry.state.parent).at(-1) ?? loaded.at(-1) ?? null;
        sessions.push({
            key,
            date,
            folder,
            name: named?.state.sessionName ?? await nameFromTask(workspace, first, folder),
            tasks: entries.length,
            running: running ? { taskId: running.state.taskId, title: await titleFor(workspace, running.state), statePath: running.path } : null,
            changedAt: new Date(Math.max(...entries.map((entry) => entry.mtimeMs))).toISOString(),
        });
    }
    return { sessions: sessions.sort((a, b) => b.changedAt.localeCompare(a.changedAt) || a.key.localeCompare(b.key)), skipped };
}

/**
 * The session the task belongs to: its folder, name, and every task in it as a tree, with
 * a warning for each link that could not be followed.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {Awaited<ReturnType<typeof loadState>>} self
 * @param {Awaited<ReturnType<typeof scanStates>>} [scan]
 */
export async function sessionTreeOf(workspace, self, scan) {
    const where = /** @type {{ key: string, date: string, folder: string }} */ (sessionOf(self.path));
    const { states } = scan ?? await scanStates(workspace);
    const warnings = [];
    const members = [];
    for (const entry of states.filter((item) => item.session === where.key)) {
        let loaded = entry.path === self.path ? self : null;
        if (!loaded) {
            try {
                loaded = await loadState(workspace, entry.path);
            } catch (error) {
                warnings.push(error instanceof Error ? error.message : `${entry.path} could not be read.`);
                continue;
            }
        }
        members.push({ path: loaded.path, mtimeMs: loaded.mtimeMs, state: loaded.state, title: await titleFor(workspace, loaded.state) ?? loaded.path, status: lineageStatusOf(loaded.state) });
    }
    if (!members.some((member) => member.path === self.path)) {
        members.push({ path: self.path, mtimeMs: self.mtimeMs, state: self.state, title: await titleFor(workspace, self.state) ?? self.path, status: lineageStatusOf(self.state) });
    }
    const outside = new Map();
    for (const member of members) {
        const target = member.state.parent?.statePath;
        if (!target || outside.has(target) || members.some((item) => item.path === target)) continue;
        try {
            const parent = await loadState(workspace, target);
            outside.set(target, { id: parent.state.taskId ?? parent.path, title: await titleFor(workspace, parent.state) ?? parent.path, statePath: parent.path, session: sessionOf(parent.path)?.key ?? '', status: lineageStatusOf(parent.state) });
        } catch (error) {
            outside.set(target, { error: error instanceof Error ? error.message : 'unreadable' });
        }
    }
    const tree = buildTree({ members, shownPath: self.path, outside });
    const named = [...members].sort((a, b) => b.mtimeMs - a.mtimeMs).find((member) => member.state.sessionName);
    const first = tree.tasks.find((task) => task.depth === 0);
    const firstMember = first ? members.find((member) => member.path === first.statePath) : null;
    const name = self.state.sessionName ?? named?.state.sessionName ?? (firstMember && firstMember.title !== firstMember.state.taskId ? firstMember.title : humanizeSlug(where.folder));
    return { key: where.key, date: where.date, folder: where.folder, name, tasks: tree.tasks, warnings: [...warnings, ...tree.warnings] };
}

/** One warning naming state files the canvas skips, or none. */
export function skippedWarning(skipped) {
    if (!skipped.length) return [];
    const shown = skipped.slice(0, SKIPPED_SHOWN).join(', ');
    const more = skipped.length > SKIPPED_SHOWN ? `, and ${skipped.length - SKIPPED_SHOWN} more` : '';
    return [`${skipped.length === 1 ? 'A state file is' : `${skipped.length} state files are`} not in a session folder, so the canvas skips ${skipped.length === 1 ? 'it' : 'them'}: ${shown}${more}. Move each into ${TRACKING_DIR}/${SESSIONS_DIR}/<date>/<session>/.`];
}

/**
 * Branch and `owner/repo` from the git directory's `HEAD` and the `origin` remote, when they are
 * small regular files; null when there is no readable `HEAD`. A `.git` folder is the git
 * directory. A `.git` file is a linked worktree's `gitdir:` pointer: its `HEAD` is in that
 * directory, and the remote's `config` is in the common directory named by its `commondir` file.
 *
 * @param {string} root
 */
export async function readGit(root) {
    // Reads through one handle, so the type and size checks describe the file that is read.
    // O_NOFOLLOW refuses a linked file as it opens; where the platform lacks it, a link is
    // refused after opening.
    const small = async (target, limit) => {
        let handle;
        try {
            handle = await fs.open(target, fsConstants.O_RDONLY | (fsConstants.O_NOFOLLOW ?? 0));
        } catch {
            return null;
        }
        try {
            const stat = await handle.stat();
            if (!stat.isFile() || stat.size > limit) return null;
            if (fsConstants.O_NOFOLLOW === undefined && (await fs.lstat(target)).isSymbolicLink()) return null;
            return await handle.readFile('utf8');
        } catch {
            return null;
        } finally {
            await handle.close();
        }
    };
    const dotGit = path.join(root, '.git');
    const entry = await fs.stat(dotGit).catch(() => null);
    let gitDir;
    if (entry?.isDirectory()) {
        gitDir = dotGit;
    } else if (entry?.isFile()) {
        const pointer = /^gitdir:[ \t]*(.+?)\s*$/m.exec((await small(dotGit, 4096)) ?? '')?.[1];
        if (!pointer) return null;
        gitDir = path.resolve(root, pointer);
    } else {
        return null;
    }
    const head = await small(path.join(gitDir, 'HEAD'), 4096);
    if (head === null) return null;
    const ref = /^ref:\s*refs\/heads\/(.+)$/m.exec(head)?.[1]?.trim();
    const branch = ref ?? (/^[0-9a-f]{40}/.exec(head.trim())?.[0].slice(0, 12) ?? null);
    const commondir = await small(path.join(gitDir, 'commondir'), 4096);
    const commonDir = commondir?.trim() ? path.resolve(gitDir, commondir.trim()) : gitDir;
    const config = await small(path.join(commonDir, 'config'), 65536);
    const remote = config ? /\[remote "origin"\][^[]*?\burl\s*=\s*(\S+)/.exec(config)?.[1] : null;
    const repository = remote ? /(?:github\.com|dev\.azure\.com|gitlab\.com)[:/](.+?)(?:\.git)?\/?$/.exec(remote)?.[1] ?? null : null;
    return { repository, branch };
}

const STORE_ID_MAX = 80;

/**
 * Store ID for a task's document in one workspace: `rpi-` plus the task ID, then a short hash of
 * the workspace root, so one task ID in two workspaces keeps two documents. A task ID that had to
 * be cleaned or shortened also carries a hash of itself. The ID stays within the store's pattern
 * and length.
 *
 * @param {string} taskId
 * @param {string} root the workspace root's real path
 */
export function storeIdFor(taskId, root) {
    const suffix = `-${createHash('sha256').update(String(root)).digest('hex').slice(0, 10)}`;
    const clean = String(taskId).toLowerCase().replace(/[^a-z0-9-]+/g, '-').replace(/^-+|-+$/g, '');
    const room = STORE_ID_MAX - 'rpi-'.length - suffix.length;
    if (clean === taskId && clean.length <= room) return `rpi-${clean}${suffix}`;
    const taskHash = createHash('sha256').update(String(taskId)).digest('hex').slice(0, 8);
    return `rpi-${clean.slice(0, room - taskHash.length - 1).replace(/-+$/, '')}-${taskHash}${suffix}`;
}

const MAX_SOURCE_CHECKS = 200;

/** Whether a cited location is a readable file, a folder, missing, outside the workspace, or hidden. */
async function locationStatus(root, target) {
    const normalized = typeof target === 'string' ? target.trim().replace(/\\/g, '/') : '';
    if (normalized.startsWith('/') || /^[A-Za-z]:\//.test(normalized)) {
        return 'outside';
    }
    try {
        checkWorkspacePath(target);
    } catch (error) {
        return error instanceof FileError && error.code === 'source_blocked' ? 'hidden' : error instanceof FileError && error.code === 'source_outside' ? 'outside' : 'missing';
    }
    try {
        await resolveWorkspaceFile(root, target);
        return 'file';
    } catch (error) {
        const code = error instanceof FileError ? error.code : 'source_not_found';
        if (code === 'source_too_large' || code === 'source_binary') return 'file';
        if (code === 'source_blocked') return 'hidden';
        if (code === 'source_outside') return 'outside';
        if (code === 'source_invalid') return await fs.stat(path.resolve(root, target)).then((stat) => (stat.isDirectory() ? 'folder' : 'missing'), () => 'missing');
        return 'missing';
    }
}

/**
 * Marks each code evidence location with its status and returns one problem per evidence ID
 * that cites a plain local path missing from the workspace, checking at most 200 locations.
 * Cross-repo (`repo`-prefixed) and external (`outside`) citations are marked `external` without warnings;
 * missing local-looking paths inside an evidence item that already cites an external repo inherit that repo.
 *
 * @param {{ root: string }} workspace
 * @param {any} session assembled canvas document
 */
export async function checkSourceLocations(workspace, session) {
    const problems = [];
    let checks = 0;
    for (const item of session.research?.evidence ?? []) {
        const locations = item.locations ?? [];
        const itemRepo = locations.find((location) => typeof location.repo === 'string' && location.repo.trim())?.repo.trim() ?? null;
        const missing = [];
        for (const location of locations) {
            if (checks >= MAX_SOURCE_CHECKS) return problems;
            if (typeof location.repo === 'string' && location.repo.trim()) {
                location.status = 'external';
                continue;
            }
            checks += 1;
            const status = await locationStatus(workspace.root, location.path);
            if (status === 'outside') {
                location.status = 'external';
            } else if (status === 'missing' && itemRepo) {
                location.repo = itemRepo;
                location.status = 'external';
            } else {
                location.status = status;
                if (status === 'missing') missing.push(location.path);
            }
        }
        if (missing.length) {
            const named = missing.length > 2 ? `${missing.slice(0, -1).join(', ')}, and ${missing.at(-1)}` : missing.join(' and ');
            problems.push(`Research: ${item.id} cites ${named}, which ${missing.length === 1 ? 'is not a file' : 'are not files'} in this workspace; code evidence cites workspace-relative paths.`);
        }
    }
    return problems;
}

/** The phase that shows each kind of document the canvas offers to switch between; critiques show with their plan. */
const DOCUMENT_PHASES = Object.freeze({ research: 'research', plan: 'plan', changes: 'implement', review: 'review' });

/** The files a task's view reads: its state, the current work's documents, optional skill pointers, and every document the state lists. */
function watchedFiles(statePath, state) {
    return [...new Set([statePath, ...ARTIFACT_KINDS.map((key) => state.artifacts[key]), ...ARTIFACT_KINDS.flatMap((key) => state.documents[key] ?? [])].filter(Boolean))];
}

/**
 * Reads every document the state lists other than the current work's, each numbered by its
 * place in its kind's list. A document that cannot be read or is another kind becomes a warning.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {ReturnType<typeof parseState>} state
 * @param {string[]} warnings
 */
async function readEarlier(workspace, state, warnings) {
    const earlier = Object.fromEntries(ARTIFACT_KEYS.map((key) => [key, []]));
    for (const key of ARTIFACT_KEYS) {
        for (const [index, target] of state.documents[key].entries()) {
            if (target === state.artifacts[key]) continue;
            let file;
            try {
                file = await readContained(workspace, target);
            } catch (error) {
                const message = error instanceof Error ? error.message : 'could not be read.';
                warnings.push(message.includes(target) ? message : `${target}: ${message}`);
                continue;
            }
            const parsed = parseArtifact(file.text);
            if (parsed?.kind === key) earlier[key].push({ n: index + 1, path: file.path, mtimeMs: file.mtimeMs, parsed });
            else warnings.push(`${file.path} is listed in documents.${key} but is not a ${key} artifact.`);
        }
    }
    return earlier;
}

/** How each kind's file name ends after its work's name; a critique or review of the same work may repeat with a number. */
const NAME_SUFFIX = Object.freeze({
    research: /-research$/,
    plan: /-plan$/,
    critique: /-plan-critique(?:-\d+)?$/,
    changes: /-changes$/,
    review: /-review(?:-\d+)?$/,
    refinement: /-refinement(?:-review)?(?:-\d+)?$/,
    challenge: /-challenge(?:-\d+)?$/,
    walkthrough: /-(?:walkthrough|decisions)(?:-\d+)?$/,
});

const OPTIONAL_DOC_KEYS = Object.freeze(['challenge', 'walkthrough']);

const REVIEW_PASS_SUFFIX = Object.freeze({
    review: /-review(?:-(\d+))?$/,
    refinement: /-refinement(?:-review)?(?:-(\d+))?$/,
});

function reviewPassOf(target, key) {
    const suffix = REVIEW_PASS_SUFFIX[key];
    if (!suffix) return null;
    const base = target.split('/').pop().replace(/\.md$/i, '');
    const hit = suffix.exec(base);
    return hit ? Number(hit[1] ?? 1) : 1;
}

/**
 * A document's work name: its file name without the folder, `.md`, and its kind's suffix, so
 * `task-board-polish-plan.md`, `task-board-polish-changes.md`, and `task-board-polish-review-2.md`
 * all name `task-board-polish`. A trailing number on a research document or plan stays in the name.
 *
 * @param {string} target workspace-relative path
 * @param {'research' | 'plan' | 'critique' | 'changes' | 'review' | 'refinement'} key
 */
export function documentName(target, key) {
    const base = target.split('/').pop().replace(/\.md$/i, '');
    return base.replace(NAME_SUFFIX[key], '') || base;
}

/** IDs a research document or plan holds, from the session or an earlier document's snapshot. */
const DOCUMENT_IDS = Object.freeze({
    research: (part) => [...(part.research?.questions ?? []), ...(part.research?.findings ?? []), ...(part.research?.evidence ?? []), ...part.decisions].map((item) => item.id),
    plan: (part) => [...(part.plan?.phases ?? []).flatMap((phase) => [phase.id, ...phase.tasks.map((task) => task.id)]), ...(part.plan?.requirements ?? []).map((item) => item.id), ...part.decisions.map((item) => item.id)],
});

/**
 * Says which IDs appear in more than one research document or plan, naming the documents. Inside
 * a document, links go to its own IDs first; elsewhere, to the current one, else the newer.
 * Changes records and reviews restart their IDs by design.
 */
function repeatedIdWarnings(session) {
    const warnings = [];
    for (const key of Object.keys(DOCUMENT_IDS)) {
        const where = new Map();
        for (const entry of session.documents[key]) {
            const part = entry.current ? { [key]: session[key], decisions: session.decisions.filter((decision) => decision.phase === key) } : entry.snapshot;
            if (!part) continue;
            for (const id of new Set(DOCUMENT_IDS[key](part))) where.set(id, [...(where.get(id) ?? []), entry.name]);
        }
        const repeated = [...where].filter(([, names]) => names.length > 1);
        if (!repeated.length) continue;
        const shown = repeated.slice(0, 8).map(([id, names]) => `${id} (${names.join(' and ')})`);
        const more = repeated.length > 8 ? `, and ${repeated.length - 8} more` : '';
        const noun = key === 'research' ? 'research document' : 'plan';
        warnings.push(`${key === 'research' ? 'Research' : 'Plan'}: ${repeated.length === 1 ? 'an ID appears' : `${repeated.length} IDs appear`} in more than one ${noun}: ${shown.join('; ')}${more}. Inside a ${noun}, links go to its own IDs first; elsewhere, to the current ${noun} when it holds the ID, else to the newer one.`);
    }
    return warnings;
}

/**
 * Reads optional skill documents (`challenge` and `walkthrough`) declared in state.json so
 * `session.documents` surfaces them alongside core phase documents without affecting core snapshots.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {ReturnType<typeof parseState>} state
 * @param {string[]} warnings
 */
async function readOptionalDocuments(workspace, state, warnings) {
    const out = {};
    const declared = new Set(state.declaredDocuments ?? []);
    const iso = (ms) => (Number.isFinite(ms) ? new Date(ms).toISOString() : null);
    for (const key of OPTIONAL_DOC_KEYS) {
        const list = state.documents[key] ?? [];
        if (!list.length && !declared.has(key)) continue;
        const entries = [];
        for (const [index, target] of list.entries()) {
            const n = index + 1;
            const current = target === state.artifacts[key];
            try {
                const file = await readContained(workspace, target);
                const rawTitle = titleOf(parseDocument(file.text.slice(0, 4096))).replace(/^[^:]*:\s*/, '').trim();
                entries.push({ n, path: file.path, name: documentName(file.path, key), title: rawTitle || null, updatedAt: iso(file.mtimeMs), current });
            } catch (error) {
                if (current && error instanceof SourceError && error.code === 'source_not_found' && String(state.status ?? '').trim().toLowerCase() !== 'completed') {
                    continue;
                }
                const message = error instanceof Error ? error.message : 'could not be read.';
                warnings.push(message.includes(target) ? message : `${target}: ${message}`);
                entries.push({ n, path: target, name: documentName(target, key), title: null, updatedAt: null, current, missing: true });
            }
        }
        out[key] = entries;
    }
    return out;
}

const ARTIFACT_PHASE_RANK = Object.freeze({ research: 0, plan: 1, critique: 1, changes: 2, review: 3, refinement: 3 });
const ACTIVE_PHASE_RANK = Object.freeze({ research: 0, plan: 1, implement: 2, review: 3, followup: 4, 'follow-up': 4 });

/** True when a not-yet-written pre-recorded `artifact_paths.<key>` belongs to the current or an upcoming phase on a non-completed task. */
function isPendingArtifact(state, key) {
    if (String(state.status ?? '').trim().toLowerCase() === 'completed') return false;
    const artifactRank = ARTIFACT_PHASE_RANK[key];
    if (artifactRank === undefined) return true;
    const activeKey = String(state.activePhase ?? '').trim().toLowerCase();
    const activeRank = ACTIVE_PHASE_RANK[activeKey] ?? 0;
    if (key === 'research' && activeRank <= 1) return true;
    return artifactRank >= activeRank;
}

/**
 * Reads a task's state, the current work's artifacts, and every other document the state lists,
 * and assembles its canvas document: the current work's document of each kind, with each other
 * research document, plan, changes record, and review as a snapshot in `documents`, by phase.
 * Artifact read problems become warnings; a state file that cannot be read throws.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string} statePath
 * @param {string} now ISO timestamp
 */
export async function loadTask(workspace, statePath, now) {
    const self = await loadState(workspace, statePath);
    const files = { state: { path: self.path, mtimeMs: self.mtimeMs } };
    const artifacts = {};
    const mismatched = [];
    const warnings = [];
    for (const key of ARTIFACT_KEYS) {
        const target = self.state.artifacts[key];
        if (!target) continue;
        let file;
        try {
            file = await readContained(workspace, target);
        } catch (error) {
            if (error instanceof SourceError && error.code === 'source_not_found' && isPendingArtifact(self.state, key)) {
                continue;
            }
            const message = error instanceof Error ? error.message : 'could not be read.';
            warnings.push(message.includes(target) ? message : `${target}: ${message}`);
            continue;
        }
        const parsed = parseArtifact(file.text);
        if (parsed?.kind === key) {
            artifacts[key] = parsed;
            files[key] = { path: file.path, mtimeMs: file.mtimeMs };
        } else {
            mismatched.push({ key, path: file.path, kind: parsed?.kind ?? null });
            if (!(key === 'research' && parsed?.kind)) warnings.push(`${file.path} is not a ${key} artifact.`);
        }
    }
    const earlier = await readEarlier(workspace, self.state, warnings);
    // Findings number on across the listed research documents, the current work's included.
    const findingCounts = self.state.documents.research.map((target, index) => (target === self.state.artifacts.research
        ? artifacts.research?.findings.length ?? 0
        : earlier.research.find((entry) => entry.n === index + 1)?.parsed.findings.length ?? 0));
    const findingsBefore = (n) => findingCounts.slice(0, n - 1).reduce((sum, count) => sum + count, 0);
    const currentAt = self.state.documents.research.indexOf(self.state.artifacts.research);
    const findingOffset = currentAt > 0 ? findingsBefore(currentAt + 1) : 0;
    if (earlier.research.length < self.state.documents.research.filter((target) => target !== self.state.artifacts.research).length) {
        warnings.push('An earlier research document could not be read, so finding numbers after it may not match the files.');
    }
    const scan = await scanStates(workspace);
    const tree = await sessionTreeOf(workspace, self, scan);
    const input = {
        id: storeIdFor(self.state.taskId, workspace.root),
        state: self.state,
        artifacts,
        mismatched,
        statePath: self.path,
        files,
        tree,
        git: await readGit(workspace.root),
        root: workspace.root,
        now,
    };
    const assembled = assembleSession({ ...input, findingOffset });
    const optionalDocs = await readOptionalDocuments(workspace, self.state, warnings);
    assembled.session.documents = { ...earlierDocuments({ state: self.state, artifacts, files, earlier, input, findingOffset, findingsBefore }), ...optionalDocs };
    const sourceProblems = await checkSourceLocations(workspace, assembled.session);
    assembled.session.source.warnings = [...warnings, ...assembled.session.source.warnings, ...repeatedIdWarnings(assembled.session), ...sourceProblems, ...tree.warnings, ...skippedWarning(scan.skipped)];
    const watched = watchedFiles(self.path, self.state);
    return { session: assembled.session, warnings: assembled.session.source.warnings, watched, statePath: self.path, taskId: self.state.taskId, tree };
}

/**
 * The session's documents by phase, in the order the state lists them: the current work's marked
 * `current`, and each earlier one with a snapshot of how it reads. An earlier document is
 * assembled with its own work's other documents, found by name, as a stopped session, so no task
 * is in progress and no current blocker shows. Documents of one work share an assembly.
 *
 * @param {{ state: any, artifacts: Record<string, any>, files: Record<string, any>, earlier: Record<string, any[]>, input: any, findingOffset: number, findingsBefore: (n: number) => number }} context
 */
function earlierDocuments({ state, artifacts, files, earlier, input, findingOffset, findingsBefore }) {
    const listed = Object.fromEntries(ARTIFACT_KEYS.map((key) => [key, state.documents[key].map((target, index) => {
        const n = index + 1;
        const name = documentName(target, key);
        const pass = reviewPassOf(target, key);
        if (target === state.artifacts[key]) return { key, n, name, pass, current: true, parsed: artifacts[key] ?? null, path: files[key]?.path ?? target, mtimeMs: files[key]?.mtimeMs ?? null };
        const entry = earlier[key].find((item) => item.n === n);
        return { key, n, name, pass, current: false, parsed: entry?.parsed ?? null, path: entry?.path ?? target, mtimeMs: entry?.mtimeMs ?? null };
    })]));
    // A work's document of a kind is the last listed one with its name; earlier reviews and refinements pair by pass number.
    const ofWork = (key, name) => listed[key].filter((doc) => doc.name === name && doc.parsed).at(-1) ?? null;
    const isReviewKind = (key) => key === 'review' || key === 'refinement';
    const ofEarlierReviewPass = (key, name, pass) => listed[key].filter((doc) => !doc.current && doc.name === name && doc.pass === pass && doc.parsed).at(-1) ?? null;
    const stopped = withoutDispositions({ ...state, activePhase: 'Follow-up', sessionStatus: 'stopped', blockers: [] });
    const assemblies = new Map();
    const assembleWork = (doc) => {
        const parts = Object.fromEntries(ARTIFACT_KEYS.map((key) => [
            key,
            key === doc.key
                ? doc
                : isReviewKind(doc.key) && isReviewKind(key)
                    ? ofEarlierReviewPass(key, doc.name, doc.pass)
                    : ofWork(key, doc.name),
        ]));
        const cacheKey = `${doc.name}\n${ARTIFACT_KEYS.map((key) => parts[key]?.n ?? 0).join(',')}`;
        if (!assemblies.has(cacheKey)) {
            const used = Object.entries(parts).filter(([, part]) => part);
            const session = assembleSession({
                ...input,
                state: stopped,
                artifacts: Object.fromEntries(used.map(([key, part]) => [key, part.parsed])),
                mismatched: [],
                files: { state: input.files.state, ...Object.fromEntries(used.map(([key, part]) => [key, { path: part.path, mtimeMs: part.mtimeMs }])) },
                findingOffset: parts.research ? (parts.research.current ? findingOffset : findingsBefore(parts.research.n)) : 0,
            }).session;
            assemblies.set(cacheKey, { session, parts, traces: buildTraces(session) });
        }
        return assemblies.get(cacheKey);
    };
    const iso = (ms) => (Number.isFinite(ms) ? new Date(ms).toISOString() : null);
    const toDocEntry = (phase, doc, n) => {
        const prefix = doc.key === 'refinement' && doc.parsed?.title ? `Refinement: ${doc.parsed.title}` : doc.parsed?.title || null;
        const entry = { n, path: doc.path, name: doc.name, title: prefix, updatedAt: iso(doc.mtimeMs), current: doc.current, workTitle: ofWork('plan', doc.name)?.parsed.title || null };
        if (doc.current) return entry;
        if (!doc.parsed) return { ...entry, missing: true };
        const { session, parts, traces } = assembleWork(doc);
        return { ...entry, snapshot: snapshotOf(phase, session, traces, parts) };
    };
    const byPhase = Object.fromEntries(Object.entries(DOCUMENT_PHASES).map(([key, phase]) => [phase, listed[key].map((doc) => toDocEntry(phase, doc, doc.n))]));
    if (listed.refinement.length) {
        const hasCurrentReview = byPhase.review.some((entry) => entry.current);
        const pairedEarlier = new Set(listed.review.filter((doc) => !doc.current && doc.parsed).map((doc) => `${doc.name}\n${doc.pass}`));
        const extra = listed.refinement.filter((doc) => (doc.current ? !hasCurrentReview : !pairedEarlier.has(`${doc.name}\n${doc.pass}`)));
        const offset = byPhase.review.length;
        byPhase.review.push(...extra.map((doc, index) => toDocEntry('review', doc, offset + index + 1)));
    }
    return byPhase;
}

/** What an earlier document's view shows, from its work's assembled session; trace strips sit on these IDs. */
const SNAPSHOT_PARTS = Object.freeze({
    research: (session) => ({ research: session.research, ids: [...session.research.questions, ...session.research.findings].map((item) => item.id) }),
    plan: (session) => ({ plan: session.plan, ids: [] }),
    implement: (session) => ({ implementation: session.implementation, ids: [...session.plan.phases.flatMap((phase) => phase.tasks), ...session.implementation.changes, ...session.implementation.discoveries].map((item) => item.id) }),
    review: (session) => ({ review: session.review, ids: session.review.findings.map((finding) => finding.id) }),
});

/**
 * An earlier document's snapshot: its phase's part, sections, decisions, status, other sections,
 * and traces. A changes record names its plan's place in the Plan list, or null when no plan
 * carries its name, instead of carrying a copy of the plan.
 *
 * @param {'research' | 'plan' | 'implement' | 'review'} phase
 * @param {any} session the work's assembled session
 * @param {Record<string, string[]>} traces
 * @param {Record<string, any>} parts the work's documents by kind
 */
function snapshotOf(phase, session, traces, parts) {
    const { ids, ...part } = SNAPSHOT_PARTS[phase](session);
    const ownTraces = Object.fromEntries([...new Set([...ids, ...session.decisions.filter((decision) => decision.phase === phase).map((decision) => decision.id)])].filter((id) => traces[id]).map((id) => [id, traces[id]]));
    return {
        ...part,
        sections: Object.fromEntries(Object.entries(session.sections).filter(([, section]) => section.doc === phase)),
        decisions: session.decisions.filter((decision) => decision.phase === phase),
        record: session.phases[phase],
        records: session.records[phase],
        traces: ownTraces,
        ...(phase === 'implement' ? { pairedPlan: parts.plan?.n ?? null } : {}),
    };
}

/**
 * One string that changes whenever a watched file, a state file in the session, or the
 * set of skipped state files changes.
 *
 * @param {{ root: string, tracking: string }} workspace
 * @param {string[]} watched
 * @param {string | null} [sessionKey] `<date>/<session>`; every session when omitted.
 */
export async function sourceSignature(workspace, watched, sessionKey) {
    const parts = [];
    for (const target of watched) parts.push(`${target}=${await signatureOf(workspace, target)}`);
    const { states, skipped } = await scanStates(workspace);
    for (const entry of states) if (!sessionKey || entry.session === sessionKey) parts.push(`${entry.path}@${entry.size}:${entry.mtimeMs}`);
    for (const entry of skipped) parts.push(`skipped:${entry}`);
    return createHash('sha256').update(parts.join('\n')).digest('hex');
}

/**
 * Writes a loaded task into the store: creates the document on first import, otherwise
 * merges, attributed to the source so the user's change count does not move.
 *
 * @param {ReturnType<typeof import('../store.mjs').createStore>} store
 * @param {{ session: any }} loaded
 * @param {string} now
 */
export async function importIntoStore(store, loaded, now) {
    const existing = await store.load(loaded.session.id).catch(() => undefined);
    if (!existing) {
        try {
            return { session: await store.create(loaded.session), changed: true };
        } catch (error) {
            if (!(error instanceof ModelError) || error.code !== 'scenario_exists') throw error;
        }
    }
    const result = await store.update(loaded.session.id, (current) => ({ session: mergeImport(current, loaded.session, now), result: null }), { by: 'source' });
    return { session: result.session, changed: result.changed };
}

/**
 * Follows one task's files and the state files of its session. `importNow` reads and
 * imports immediately (on open or a task switch). While started, each tick compares the
 * files' signature with the one last imported; a new signature is imported only once it
 * repeats on the next tick, so a file the agent is still writing is not read half-written.
 * A failed import keeps the stored document and records a warning on it; the next
 * successful import clears the warning. `onImport` runs after every successful import.
 *
 * @param {{
 *   store: ReturnType<typeof import('../store.mjs').createStore>,
 *   workspace: { root: string, tracking: string },
 *   statePath: string,
 *   intervalMs?: number,
 *   now?: () => string,
 *   log?: (message: string) => void,
 *   onImport?: (loaded: Awaited<ReturnType<typeof loadTask>>) => void | Promise<void>,
 * }} options
 */
export function createFollower(options) {
    const { store, workspace, statePath } = options;
    const intervalMs = options.intervalMs ?? 1500;
    const now = options.now ?? (() => new Date().toISOString());
    const log = options.log ?? (() => {});
    const sessionKey = sessionOf(statePath)?.key ?? null;
    let watched = [statePath];
    let documentId = null;
    let imported = null;
    let pending = null;
    let timer = null;
    let busy = null;

    async function load(signature) {
        const loaded = await loadTask(workspace, statePath, now());
        watched = loaded.watched;
        documentId = loaded.session.id;
        const result = await importIntoStore(store, loaded, now());
        imported = signature;
        try {
            await options.onImport?.(loaded);
        } catch (error) {
            log(`Following the session failed: ${error instanceof Error ? error.message : 'error'}`);
        }
        return { ...result, loaded };
    }

    async function recordFailure(error, signature) {
        imported = signature ?? imported;
        const message = `The session files could not be read; showing the last good version. ${error instanceof Error ? error.message : ''}`.trim();
        log(message);
        if (!documentId) return;
        await store.update(documentId, (current) => (current.source?.warnings?.[0] === message
            ? { session: current, result: null }
            : { session: { ...current, revision: current.revision + 1, updatedAt: now(), source: { ...current.source, warnings: [message, ...(current.source?.warnings ?? [])] } }, result: null }), { by: 'source' }).catch(() => {});
    }

    async function tick() {
        const signature = await sourceSignature(workspace, watched, sessionKey);
        if (signature === imported) {
            pending = null;
            return false;
        }
        if (signature !== pending) {
            pending = signature;
            return false;
        }
        try {
            await load(signature);
            return true;
        } catch (error) {
            await recordFailure(error, signature);
            return false;
        } finally {
            pending = null;
        }
    }

    const serial = (run) => {
        const next = (busy ?? Promise.resolve()).then(run, run);
        busy = next.catch(() => {});
        return next;
    };

    return {
        get documentId() {
            return documentId;
        },

        /** Reads and imports now; throws when the task cannot be loaded. */
        importNow() {
            return serial(async () => {
                const self = await loadState(workspace, statePath);
                watched = watchedFiles(self.path, self.state);
                return load(await sourceSignature(workspace, watched, sessionKey));
            });
        },

        /**
         * Re-checks watched files and immediately re-imports if anything changed on disk,
         * so callers like get_state never see stale snapshots when polling is inactive.
         */
        refreshIfChanged() {
            return serial(async () => {
                const signature = await sourceSignature(workspace, watched, sessionKey);
                if (signature === imported) return false;
                try {
                    const self = await loadState(workspace, statePath);
                    watched = watchedFiles(self.path, self.state);
                    const freshSignature = await sourceSignature(workspace, watched, sessionKey);
                    await load(freshSignature);
                    pending = null;
                    return true;
                } catch (error) {
                    await recordFailure(error, signature);
                    return false;
                }
            });
        },

        /** One polling step; resolves true when it imported. */
        tick() {
            return serial(tick);
        },

        start() {
            if (timer) return;
            timer = setInterval(() => {
                this.tick().catch((error) => log(`Following the session failed: ${error instanceof Error ? error.message : 'error'}`));
            }, intervalMs);
            timer.unref?.();
        },

        stop() {
            clearInterval(timer);
            timer = null;
        },

        get running() {
            return timer !== null;
        },
    };
}
