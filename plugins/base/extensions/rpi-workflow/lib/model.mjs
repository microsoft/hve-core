// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

/**
 * Session model for the RPI Workflow canvas: shape validation, mutations shared by the
 * page and agent actions, delivery text composition, and the derived view the UI renders.
 * Every mutation returns a new session object and never mutates its input.
 */

import { createHash } from 'node:crypto';

import { unifiedDiff } from './textdiff.mjs';

export const SESSION_FORMAT = 'hve-core-rpi-workflow.session';
export const SESSION_VERSION = 1;
export const PHASES = Object.freeze(['research', 'plan', 'implement', 'review', 'followup']);
export const PHASE_LABELS = Object.freeze({ research: 'Research', plan: 'Plan', implement: 'Implement', review: 'Review', followup: 'Follow-up' });
export const PHASE_STATUSES = Object.freeze(['done', 'active', 'upcoming', 'paused', 'blocked', 'skipped', 'provided']);
export const TASK_STATUSES = Object.freeze(['todo', 'in-progress', 'paused', 'done', 'blocked']);
export const DECISION_STATUSES = Object.freeze(['needs-input', 'answered', 'decided', 'override-pending', 'resolved']);
export const FEEDBACK_KINDS = Object.freeze(['answer', 'override', 'comment', 'edit', 'correction', 'task-request', 'skill-control', 'workflow-pref', 'save-instructions']);
export const FEEDBACK_STATES = Object.freeze(['draft', 'queued', 'sent', 'interpreted', 'applied', 'corrected', 'dismissed']);
export const DELIVERY_MODES = Object.freeze(['queue', 'attach', 'send']);
export const DISCOVERY_KINDS = Object.freeze(['local', 'annotation', 'follow-up', 'plan-change']);
export const VALIDATION_STATUSES = Object.freeze(['passed', 'failed', 'skipped', 'unavailable']);
export const SEVERITIES = Object.freeze(['critical', 'high', 'medium', 'low']);
export const OPTIONAL_SKILLS = Object.freeze(['challenger', 'research', 'plan_critique', 'refine']);
export const OPTIONAL_SKILL_STATUSES = Object.freeze(['included', 'requested', 'disabled', 'skipped', 'running', 'completed']);
export const OPTIONAL_SKILL_DECIDED_BY = Object.freeze(['agent', 'user', 'canvas', 'default']);
export const OPTIONAL_SKILL_ACTIONS = Object.freeze(['request', 'disable', 'skip']);
export const EXECUTION_TARGETS = Object.freeze(['current-session', 'new-session', 'coordinator']);
export const EXECUTION_SUBAGENTS = Object.freeze(['auto', 'use', 'none']);
export const SAVE_DESTINATIONS = Object.freeze(['agents-md', 'rpi-skill']);
export const LOCATION_STATUSES = Object.freeze(['file', 'folder', 'missing', 'outside', 'hidden', 'external']);
export const ISOLATION_MODES = Object.freeze(['fresh-subagent', 'fresh-session', 'inline']);
export const FINDING_ROUTES = Object.freeze(['implement', 'plan', 'research', 'follow-up', 'none', 'rpi-implement', 'rpi-plan', 'rpi-research']);

export const OPTIONAL_SKILL_META = Object.freeze({
    challenger: Object.freeze({ label: 'Challenge', skill: 'rpi', skillPhase: 'challenge', summary: 'Grill assumptions', phase: 'plan' }),
    research: Object.freeze({ label: 'Research', skill: 'rpi', skillPhase: 'research', summary: 'Deep investigation', phase: 'research' }),
    plan_critique: Object.freeze({ label: 'Critique', skill: 'rpi', skillPhase: 'critique', summary: 'Fresh-context plan check', phase: 'plan' }),
    refine: Object.freeze({ label: 'Refine', skill: 'rpi', skillPhase: 'refine', summary: 'Subtractive review pass', phase: 'review' }),
});

/** Allowed feedback transitions; anything else is rejected with `invalid_transition`. */
export const FEEDBACK_TRANSITIONS = Object.freeze({
    draft: Object.freeze(['queued', 'dismissed']),
    queued: Object.freeze(['sent', 'dismissed']),
    sent: Object.freeze(['interpreted', 'applied']),
    interpreted: Object.freeze(['applied', 'corrected']),
    corrected: Object.freeze([]),
    applied: Object.freeze(['corrected']),
    dismissed: Object.freeze([]),
});

export const LIMITS = Object.freeze({
    title: 200,
    text: 4000,
    markdown: 60000,
    feedbackItems: 500,
    activity: 200,
    listItems: 400,
});

const ID_RE = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,79}$/;
const SECTION_ID_RE = /^[a-z0-9][a-z0-9._-]{0,79}$/;
/** Copilot session IDs are UUIDs, and each local session keeps its files in a folder named by one. */
const COPILOT_SESSION_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Returns true for a syntactically valid Copilot session ID, in either case.
 *
 * @param {unknown} value
 * @returns {value is string}
 */
export function isCopilotSessionId(value) {
    return typeof value === 'string' && COPILOT_SESSION_RE.test(value);
}

/** Error with a stable code that the server and actions map to responses. */
export class ModelError extends Error {
    /**
     * @param {string} code
     * @param {string} message
     */
    constructor(code, message) {
        super(message);
        this.code = code;
    }
}

const fail = (code, message) => {
    throw new ModelError(code, message);
};

const own = (object, key) => object !== null && typeof object === 'object' && Object.prototype.hasOwnProperty.call(object, key);

/**
 * Returns a trimmed string within bounds or throws `invalid_input`.
 *
 * @param {unknown} value
 * @param {string} field
 * @param {{ max?: number, optional?: boolean, allowEmpty?: boolean }} [options]
 * @returns {string | undefined}
 */
export function text(value, field, options = {}) {
    const { max = LIMITS.text, optional = false, allowEmpty = false } = options;
    if (value === undefined || value === null) {
        if (optional) {
            return undefined;
        }
        fail('invalid_input', `${field} is required.`);
    }
    if (typeof value !== 'string') {
        fail('invalid_input', `${field} must be a string.`);
    }
    const trimmed = value.trim();
    if (!allowEmpty && trimmed.length === 0) {
        if (optional) {
            return undefined;
        }
        fail('invalid_input', `${field} must not be empty.`);
    }
    if (trimmed.length > max) {
        fail('invalid_input', `${field} must be at most ${max} characters.`);
    }
    return trimmed;
}

/**
 * @param {unknown} value
 * @param {string} field
 * @returns {string}
 */
export function identifier(value, field) {
    if (typeof value !== 'string' || !ID_RE.test(value)) {
        fail('invalid_input', `${field} must be an ID such as D2 or P02-T01.`);
    }
    return value;
}

/**
 * @template {string} T
 * @param {unknown} value
 * @param {readonly T[]} allowed
 * @param {string} field
 * @returns {T}
 */
export function oneOf(value, allowed, field) {
    if (typeof value !== 'string' || !allowed.includes(/** @type {T} */ (value))) {
        fail('invalid_input', `${field} must be one of: ${allowed.join(', ')}.`);
    }
    return /** @type {T} */ (value);
}

const clone = (value) => structuredClone(value);

/** Default optional-skill map when no overrides or agent decisions exist yet. */
export function defaultOptionalSkills() {
    return Object.fromEntries(OPTIONAL_SKILLS.map((key) => [key, { status: 'skipped', decidedBy: 'default', reason: null }]));
}

/** Default execution metadata when isolation and subagent runs are unrecorded. */
export function defaultExecutionMetadata() {
    return { reviewIsolation: null, critiqueIsolation: null, refineIsolation: null, subagentRuns: [] };
}

/** Default execution plan for one phase. */
export function defaultExecutionPlanEntry() {
    return { target: 'current-session', subagents: 'auto', model: null, note: null };
}

/** Default per-phase execution plan when no overrides are recorded. */
export function defaultExecutionPlan() {
    return Object.fromEntries(PHASES.map((phase) => [phase, defaultExecutionPlanEntry()]));
}

/**
 * Normalizes a per-phase execution plan from snake_case or camelCase state objects.
 *
 * @param {unknown} raw
 */
export function normalizeExecutionPlan(raw) {
    const base = defaultExecutionPlan();
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return base;
    for (const [rawKey, entry] of Object.entries(raw)) {
        const key = String(rawKey).trim().toLowerCase() === 'follow-up' ? 'followup' : String(rawKey).trim().toLowerCase();
        if (!PHASES.includes(key) || !entry || typeof entry !== 'object' || Array.isArray(entry)) continue;
        const targetRaw = typeof entry.target === 'string' ? entry.target.trim().toLowerCase() : null;
        const subagentsRaw = typeof entry.subagents === 'string' ? entry.subagents.trim().toLowerCase() : null;
        base[key] = {
            target: targetRaw && EXECUTION_TARGETS.includes(targetRaw) ? targetRaw : base[key].target,
            subagents: subagentsRaw && EXECUTION_SUBAGENTS.includes(subagentsRaw) ? subagentsRaw : base[key].subagents,
            model: typeof entry.model === 'string' && entry.model.trim() ? entry.model.trim() : null,
            note: typeof entry.note === 'string' && entry.note.trim() ? entry.note.trim() : null,
        };
    }
    return base;
}

/**
 * Normalizes an optional-skills map from camelCase or snake_case into canonical entries.
 *
 * @param {unknown} raw
 */
export function normalizeOptionalSkills(raw) {
    const base = defaultOptionalSkills();
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return base;
    for (const key of OPTIONAL_SKILLS) {
        const entry = raw[key];
        if (!entry || typeof entry !== 'object' || Array.isArray(entry)) continue;
        const status = typeof entry.status === 'string' && OPTIONAL_SKILL_STATUSES.includes(entry.status.toLowerCase()) ? entry.status.toLowerCase() : base[key].status;
        const decidedRaw = entry.decidedBy ?? entry.decided_by;
        const decidedBy = typeof decidedRaw === 'string' && OPTIONAL_SKILL_DECIDED_BY.includes(decidedRaw.toLowerCase()) ? decidedRaw.toLowerCase() : base[key].decidedBy;
        const reason = typeof entry.reason === 'string' && entry.reason.trim() ? entry.reason.trim() : null;
        base[key] = { status, decidedBy, reason };
    }
    return base;
}

/**
 * Normalizes execution metadata from camelCase or snake_case into canonical fields.
 *
 * @param {unknown} raw
 */
export function normalizeExecutionMetadata(raw) {
    const base = defaultExecutionMetadata();
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return base;
    const mode = (value) => (typeof value === 'string' && ISOLATION_MODES.includes(value.toLowerCase()) ? value.toLowerCase() : null);
    base.reviewIsolation = mode(raw.reviewIsolation ?? raw.review_isolation);
    base.critiqueIsolation = mode(raw.critiqueIsolation ?? raw.critique_isolation);
    base.refineIsolation = mode(raw.refineIsolation ?? raw.refine_isolation);
    const runs = Array.isArray(raw.subagentRuns) ? raw.subagentRuns : Array.isArray(raw.subagent_runs) ? raw.subagent_runs : [];
    base.subagentRuns = runs
        .filter((entry) => entry && typeof entry === 'object' && !Array.isArray(entry))
        .map((entry) => ({
            phase: typeof entry.phase === 'string' && entry.phase.trim() ? entry.phase.trim() : null,
            skill: typeof entry.skill === 'string' && entry.skill.trim() ? entry.skill.trim() : null,
            agent: typeof entry.agent === 'string' && entry.agent.trim() ? entry.agent.trim() : null,
            model: typeof entry.model === 'string' && entry.model.trim() ? entry.model.trim() : null,
            reasoningEffort: typeof (entry.reasoningEffort ?? entry.reasoning_effort) === 'string' && (entry.reasoningEffort ?? entry.reasoning_effort).trim() ? (entry.reasoningEffort ?? entry.reasoning_effort).trim() : null,
            contextTier: typeof (entry.contextTier ?? entry.context_tier) === 'string' && (entry.contextTier ?? entry.context_tier).trim() ? (entry.contextTier ?? entry.context_tier).trim() : null,
            isolated: typeof entry.isolated === 'boolean' ? entry.isolated : null,
        }));
    return base;
}

/**
 * Brings a stored document from an earlier canvas version up to the current shape, for
 * fields that changed without a version change. A session tree replaced `followUps.lineage`,
 * so a document without one gets a tree holding only its own task.
 *
 * @param {any} doc parsed session document; upgraded in place
 * @returns {any} the same document
 */
export function upgradeSession(doc) {
    const followUps = doc?.followUps;
    if (followUps && typeof followUps === 'object' && !Array.isArray(followUps) && !followUps.tree) {
        const task = doc.task && typeof doc.task === 'object' ? doc.task : {};
        const meta = doc.session && typeof doc.session === 'object' ? doc.session : {};
        const status = meta.status === 'completed' ? 'completed' : meta.sessionStatus === 'running' ? 'running' : 'stopped';
        const id = typeof task.id === 'string' && task.id ? task.id : doc.id;
        const title = typeof task.title === 'string' && task.title ? task.title : id;
        followUps.tree = { key: null, date: null, name: title, tasks: [{ id, title, status, depth: 0, statePath: null, parent: null, shown: true, continues: null }] };
        delete followUps.lineage;
    }
    if (doc && typeof doc === 'object' && !Array.isArray(doc)) {
        doc.optionalSkills = normalizeOptionalSkills(doc.optionalSkills);
        doc.executionPlan = normalizeExecutionPlan(doc.executionPlan);
        doc.executionMetadata = normalizeExecutionMetadata(doc.executionMetadata);
    }
    return doc;
}

/**
 * Validates the stored shape. Returns the session or throws `storage_corrupt` or
 * `storage_unsupported` so callers can report the file instead of overwriting it.
 *
 * @param {unknown} doc
 * @returns {any}
 */
export function validateSession(doc) {
    if (!doc || typeof doc !== 'object' || Array.isArray(doc)) {
        fail('storage_corrupt', 'Session data is not an object.');
    }
    if (doc.format !== SESSION_FORMAT) {
        fail('storage_corrupt', 'Session data has an unrecognized format marker.');
    }
    if (doc.version !== SESSION_VERSION) {
        fail('storage_unsupported', `Session data version ${String(doc.version)} is not supported.`);
    }
    if (typeof doc.id !== 'string' || !ID_RE.test(doc.id) || !Number.isInteger(doc.revision) || doc.revision < 0) {
        fail('storage_corrupt', 'Session data is missing its ID or revision.');
    }
    for (const key of ['task', 'session', 'phases', 'sections', 'research', 'plan', 'implementation', 'review', 'followUps']) {
        if (!doc[key] || typeof doc[key] !== 'object' || Array.isArray(doc[key])) {
            fail('storage_corrupt', `Session data is missing ${key}.`);
        }
    }
    for (const key of ['decisions', 'feedback', 'links']) {
        if (!Array.isArray(doc[key])) {
            fail('storage_corrupt', `Session data is missing ${key}.`);
        }
    }
    for (const phase of PHASES) {
        if (!own(doc.phases, phase)) {
            fail('storage_corrupt', `Session data is missing the ${phase} phase.`);
        }
    }
    if (doc.optionalSkills !== undefined) {
        if (!doc.optionalSkills || typeof doc.optionalSkills !== 'object' || Array.isArray(doc.optionalSkills)) {
            fail('storage_corrupt', 'Session data optionalSkills must be an object.');
        }
        for (const key of OPTIONAL_SKILLS) {
            if (own(doc.optionalSkills, key)) {
                const entry = doc.optionalSkills[key];
                const invalidDecidedBy = entry?.decidedBy !== undefined && !OPTIONAL_SKILL_DECIDED_BY.includes(entry.decidedBy);
                if (!entry || typeof entry !== 'object' || Array.isArray(entry) || !OPTIONAL_SKILL_STATUSES.includes(entry.status) || invalidDecidedBy) {
                    fail('storage_corrupt', `Session data optionalSkills.${key} has an invalid shape.`);
                }
            }
        }
    }
    if (doc.executionPlan !== undefined) {
        if (!doc.executionPlan || typeof doc.executionPlan !== 'object' || Array.isArray(doc.executionPlan)) {
            fail('storage_corrupt', 'Session data executionPlan must be an object.');
        }
        for (const phase of PHASES) {
            if (own(doc.executionPlan, phase)) {
                const entry = doc.executionPlan[phase];
                const badTarget = entry?.target !== undefined && !EXECUTION_TARGETS.includes(entry.target);
                const badSubagents = entry?.subagents !== undefined && !EXECUTION_SUBAGENTS.includes(entry.subagents);
                if (!entry || typeof entry !== 'object' || Array.isArray(entry) || badTarget || badSubagents) {
                    fail('storage_corrupt', `Session data executionPlan.${phase} has an invalid shape.`);
                }
            }
        }
    }
    if (doc.executionMetadata !== undefined) {
        if (!doc.executionMetadata || typeof doc.executionMetadata !== 'object' || Array.isArray(doc.executionMetadata)) {
            fail('storage_corrupt', 'Session data executionMetadata must be an object.');
        }
        for (const field of ['reviewIsolation', 'critiqueIsolation', 'refineIsolation']) {
            const value = doc.executionMetadata[field];
            if (value !== undefined && value !== null && !ISOLATION_MODES.includes(value)) {
                fail('storage_corrupt', `Session data executionMetadata.${field} has an invalid value.`);
            }
        }
        if (doc.executionMetadata.subagentRuns !== undefined && !Array.isArray(doc.executionMetadata.subagentRuns)) {
            fail('storage_corrupt', 'Session data executionMetadata.subagentRuns must be a list.');
        }
    }
    if (Array.isArray(doc.research?.evidence)) {
        for (const item of doc.research.evidence) {
            if (item?.locations === undefined) continue;
            if (!Array.isArray(item.locations)) {
                fail('storage_corrupt', 'Session data research evidence locations must be a list.');
            }
            for (const loc of item.locations) {
                const badStatus = loc?.status !== undefined && !LOCATION_STATUSES.includes(loc.status);
                const badRepo = loc?.repo !== undefined && loc.repo !== null && typeof loc.repo !== 'string';
                if (!loc || typeof loc !== 'object' || typeof loc.path !== 'string' || badStatus || badRepo) {
                    fail('storage_corrupt', 'Session data research evidence location has an invalid shape.');
                }
            }
        }
    }
    return doc;
}

/**
 * Applies a mutation to a copy, bumps the revision, and stamps the time.
 *
 * @param {any} session
 * @param {string} now ISO timestamp
 * @param {(draft: any) => unknown} change
 * @returns {{ session: any, result: unknown }}
 */
export function mutate(session, now, change) {
    const draft = clone(session);
    const result = change(draft);
    draft.revision = session.revision + 1;
    draft.updatedAt = now;
    return { session: draft, result };
}

function nextPlainId(items, prefix) {
    let max = 0;
    for (const item of items) {
        const match = typeof item?.id === 'string' ? item.id.match(new RegExp(`^${prefix}(\\d+)$`)) : null;
        if (match) {
            max = Math.max(max, Number(match[1]));
        }
    }
    return `${prefix}${max + 1}`;
}

function nextId(items, prefix, width = 3) {
    let max = 0;
    for (const item of items) {
        const match = typeof item?.id === 'string' ? item.id.match(new RegExp(`^${prefix}-(\\d+)$`)) : null;
        if (match) {
            max = Math.max(max, Number(match[1]));
        }
    }
    return `${prefix}-${String(max + 1).padStart(width, '0')}`;
}

/**
 * Finds an item with a matching ID in a list without trusting prototype keys.
 *
 * @param {any[]} list
 * @param {string} id
 */
function byId(list, id) {
    return Array.isArray(list) ? list.find((item) => item && typeof item === 'object' && item.id === id) : undefined;
}

/** The Decisions row of a phase, which comments can anchor to. */
export const DECISIONS_ROWS = Object.freeze({ 'research-decisions': 'research', 'plan-decisions': 'plan' });

/**
 * Rows the phase views show that are not items or sections themselves, so a comment can
 * anchor to them or to a part of them. A section's row resolves as its section first.
 */
export const VIEW_ROWS = Object.freeze({
    'research-summary': { phase: 'research', title: 'Summary' },
    'research-unknowns': { phase: 'research', title: 'What you may not know' },
    questions: { phase: 'research', title: 'Questions' },
    'research-recommendation': { phase: 'research', title: 'Recommendation and alternatives' },
    risks: { phase: 'research', title: 'Risks and open questions' },
    record: { phase: 'research', title: 'Research record' },
    'plan-summary': { phase: 'plan', title: 'Summary' },
    'change-map': { phase: 'plan', title: 'Change map' },
    requirements: { phase: 'plan', title: 'Requirements' },
    critique: { phase: 'plan', title: 'Critique' },
    'plan-record': { phase: 'plan', title: 'Plan record' },
    now: { phase: 'implement', title: 'Now' },
    board: { phase: 'implement', title: 'Task board' },
    'implement-phases': { phase: 'implement', title: 'Phases and tasks' },
    'implement-map': { phase: 'implement', title: 'Change map' },
    changes: { phase: 'implement', title: 'Changes' },
    discoveries: { phase: 'implement', title: 'Discoveries and plan updates' },
    alignment: { phase: 'implement', title: 'Business alignment' },
    validation: { phase: 'implement', title: 'Validation and blockers' },
    'implement-record': { phase: 'implement', title: 'Implementation record' },
    'review-summary': { phase: 'review', title: 'Assessment' },
    'refinement-summary': { phase: 'review', title: 'Refinement assessment' },
    history: { phase: 'review', title: 'Decision history' },
    'review-validation': { phase: 'review', title: 'Validation evidence' },
    'review-record': { phase: 'review', title: 'Review record' },
    'followup-summary': { phase: 'followup', title: 'Summary' },
    followups: { phase: 'followup', title: 'Ranked follow-ups' },
    'session-loops': { phase: 'followup', title: 'Loops in this session' },
});

/** Locates any addressable item by ID across the session. */
export function findItem(session, id) {
    if (Object.prototype.hasOwnProperty.call(DECISIONS_ROWS, id)) {
        const phase = DECISIONS_ROWS[id];
        return { type: 'decisions-row', item: { id, title: `${PHASE_LABELS[phase]} decisions`, phase } };
    }
    const pools = [
        ['question', session.research.questions],
        ['finding', session.research.findings],
        ['evidence', session.research.evidence],
        ['lane', session.research.lanes],
        ['decision', session.decisions],
        ['requirement', session.plan.requirements],
        ['critique', session.plan.critique?.findings],
        ['change', session.implementation.changes],
        ['discovery', session.implementation.discoveries],
        ['alignment', session.implementation.alignment],
        ['review-finding', session.review.findings],
        ['review-event', session.review.history],
        ['follow-up', session.followUps.items],
        ['feedback', session.feedback],
    ];
    for (const [type, list] of pools) {
        const found = byId(list, id);
        if (found) {
            return { type, item: found };
        }
    }
    for (const phase of session.plan.phases ?? []) {
        if (phase.id === id) {
            return { type: 'plan-phase', item: phase };
        }
        const task = byId(phase.tasks, id);
        if (task) {
            return { type: 'task', item: task, phase };
        }
    }
    if (own(session.sections, id)) {
        return { type: 'section', item: session.sections[id] };
    }
    if (own(VIEW_ROWS, id)) {
        return { type: 'row', item: { id, ...VIEW_ROWS[id] } };
    }
    return null;
}

/** Phase that owns an item, used for navigation and needs-you counts. */
export function phaseOf(session, id) {
    const found = findItem(session, id);
    if (!found) {
        return null;
    }
    switch (found.type) {
        case 'question':
        case 'finding':
        case 'evidence':
        case 'lane':
            return 'research';
        case 'requirement':
        case 'critique':
        case 'plan-phase':
            return 'plan';
        case 'task':
            return session.session.activePhase === 'implement' || found.item.status !== 'todo' ? 'implement' : 'plan';
        case 'change':
        case 'discovery':
        case 'alignment':
            return 'implement';
        case 'review-finding':
        case 'review-event':
            return 'review';
        case 'follow-up':
            return 'followup';
        case 'decision':
            return found.item.phase;
        case 'decisions-row':
            return found.item.phase;
        case 'section':
            return found.item.doc;
        case 'row':
            return found.item.phase;
        default:
            return null;
    }
}

function targetFor(session, input) {
    if (input === undefined || input === null) {
        return null;
    }
    if (typeof input !== 'object' || Array.isArray(input)) {
        fail('invalid_input', 'target must be an object.');
    }
    const id = identifier(input.id, 'target.id');
    const found = findItem(session, id);
    if (!found) {
        fail('not_found', `No item ${id} exists in this session.`);
    }
    // A part of the item, such as "paragraph 2", and a quote of that part's text.
    const part = text(input.part, 'target.part', { max: 80, optional: true });
    const quote = text(typeof input.quote === 'string' ? input.quote.replace(/\s+/g, ' ') : input.quote, 'target.quote', { max: 300, optional: true });
    return { id, type: found.type, phase: phaseOf(session, id), ...(part ? { part } : {}), ...(quote ? { quote } : {}) };
}

function pushHistory(item, state, by, now) {
    item.history = Array.isArray(item.history) ? item.history : [];
    item.history.push({ state, by, at: now });
}

function capFeedback(draft) {
    if (draft.feedback.length >= LIMITS.feedbackItems) {
        fail('limit_reached', `A session holds at most ${LIMITS.feedbackItems} feedback items.`);
    }
}

/**
 * Creates a feedback item from the page or an action.
 *
 * @param {any} session
 * @param {{ kind: string, text?: string, target?: { id: string } | string, optionId?: string, state?: string, correctionOf?: string, skill?: string, action?: string, phase?: string, subagents?: string, model?: string | null, note?: string | null, destination?: string, summary?: string, items?: string[] }} input
 * @param {string} now
 */
export function createFeedback(session, input, now) {
    if (!input || typeof input !== 'object') {
        fail('invalid_input', 'Feedback input must be an object.');
    }
    const kind = oneOf(input.kind, FEEDBACK_KINDS, 'kind');
    const state = input.state === undefined ? 'queued' : oneOf(input.state, ['draft', 'queued'], 'state');
    const target = kind === 'workflow-pref' ? null : targetFor(session, input.target);
    const needsText = !['answer', 'override', 'skill-control', 'workflow-pref', 'save-instructions'].includes(kind);
    const body = text(input.text, 'text', { optional: !needsText });
    const skill = kind === 'skill-control' ? oneOf(input.skill, OPTIONAL_SKILLS, 'skill') : undefined;
    const action = kind === 'skill-control' ? oneOf(input.action, OPTIONAL_SKILL_ACTIONS, 'action') : undefined;
    let pref = null;
    if (kind === 'workflow-pref') {
        const phase = oneOf(input.phase, PHASES, 'phase');
        const executionTarget = input.target === undefined || input.target === null ? undefined : oneOf(input.target, EXECUTION_TARGETS, 'target');
        const subagents = input.subagents === undefined || input.subagents === null ? undefined : oneOf(input.subagents, EXECUTION_SUBAGENTS, 'subagents');
        const model = input.model === undefined ? undefined : input.model === null ? null : text(input.model, 'model', { max: 120, optional: true }) ?? null;
        const note = input.note === undefined ? undefined : input.note === null ? null : text(input.note, 'note', { max: LIMITS.title * 2, optional: true }) ?? null;
        if (executionTarget === undefined && subagents === undefined && model === undefined && note === undefined && !body) {
            fail('invalid_input', 'A workflow preference must specify target, subagents, model, note, or text.');
        }
        pref = { phase, executionTarget, subagents, model, note };
    }
    let save = null;
    if (kind === 'save-instructions') {
        const destination = oneOf(input.destination, SAVE_DESTINATIONS, 'destination');
        const summary = text(input.summary, 'summary', { max: LIMITS.text });
        let items = [];
        if (input.items !== undefined) {
            if (!Array.isArray(input.items) || input.items.length > 40) {
                fail('invalid_input', 'items must be a list of up to 40 preference strings.');
            }
            items = input.items.map((entry, idx) => text(entry, `items[${idx}]`, { max: LIMITS.title * 2 }));
        }
        save = { destination, summary, items };
    }
    return mutate(session, now, (draft) => {
        capFeedback(draft);
        const item = { id: nextId(draft.feedback, 'FB'), kind, state, target, text: body ?? '', createdAt: now, updatedAt: now, history: [] };
        if (kind === 'skill-control') {
            // Supersede any unsent, unclaimed directive for the same skill so contradictory toggles never queue together.
            for (const prior of draft.feedback) {
                if (prior.kind === 'skill-control' && prior.skill === skill && prior.state === 'queued' && !isClaimed(prior, now) && !isDeliveryUncertain(prior)) {
                    prior.state = 'dismissed';
                    prior.updatedAt = now;
                    pushHistory(prior, 'dismissed', 'user', now);
                }
            }
            item.skill = skill;
            item.action = action;
            item.desiredStatus = action === 'request' ? 'requested' : action === 'skip' ? 'skipped' : 'disabled';
            item.phase = OPTIONAL_SKILL_META[skill].phase;
        }
        if (kind === 'workflow-pref' && pref) {
            for (const prior of draft.feedback) {
                if (prior.kind === 'workflow-pref' && prior.phase === pref.phase && prior.state === 'queued' && !isClaimed(prior, now) && !isDeliveryUncertain(prior)) {
                    prior.state = 'dismissed';
                    prior.updatedAt = now;
                    pushHistory(prior, 'dismissed', 'user', now);
                }
            }
            item.phase = pref.phase;
            if (pref.executionTarget !== undefined) item.executionTarget = pref.executionTarget;
            if (pref.subagents !== undefined) item.subagents = pref.subagents;
            if (pref.model !== undefined) item.model = pref.model;
            if (pref.note !== undefined) item.note = pref.note;
        }
        if (kind === 'save-instructions' && save) {
            for (const prior of draft.feedback) {
                if (prior.kind === 'save-instructions' && prior.destination === save.destination && prior.state === 'queued' && !isClaimed(prior, now) && !isDeliveryUncertain(prior)) {
                    prior.state = 'dismissed';
                    prior.updatedAt = now;
                    pushHistory(prior, 'dismissed', 'user', now);
                }
            }
            item.destination = save.destination;
            item.summary = save.summary;
            item.items = save.items;
        }
        if (kind === 'answer' || kind === 'override') {
            if (!target || target.type !== 'decision') {
                fail('invalid_input', `${kind} feedback must target a decision.`);
            }
            const decision = byId(draft.decisions, target.id);
            if (kind === 'answer' && decision.owner !== 'user') {
                fail('invalid_state', `Decision ${decision.id} is owned by the agent; use an override.`);
            }
            if (kind === 'override' && decision.chosen !== undefined) {
                // Kept so withdrawing the override restores the agent's choice.
                item.previousChosen = decision.chosen;
            }
            if (input.optionId === undefined || input.optionId === null) {
                // In the user's words, whether or not the decision lists options.
                if (!body) {
                    fail('invalid_input', kind === 'answer' ? 'An answer without an option needs text.' : 'An override needs an option or text that says what to do instead.');
                }
                delete decision.chosen;
            } else {
                const optionId = identifier(input.optionId, 'optionId');
                const option = byId(decision.options, optionId);
                if (!option) {
                    fail('not_found', `Decision ${decision.id} has no option ${optionId}.`);
                }
                item.optionId = optionId;
                item.optionLabel = option.label;
                decision.chosen = optionId;
            }
            decision.status = kind === 'answer' ? 'answered' : 'override-pending';
            decision.feedbackId = item.id;
        }
        if (input.correctionOf !== undefined) {
            item.correctionOf = identifier(input.correctionOf, 'correctionOf');
        }
        pushHistory(item, state, 'user', now);
        draft.feedback.push(item);
        return item;
    });
}

/**
 * Moves a feedback item along the lifecycle.
 *
 * @param {any} session
 * @param {string} feedbackId
 * @param {string} to
 * @param {{ by?: 'user' | 'agent', interpretation?: { text: string, effect?: string }, correction?: string, delivery?: string }} [extra]
 * @param {string} now
 */
export function transitionFeedback(session, feedbackId, to, extra = {}, now = new Date().toISOString()) {
    const id = identifier(feedbackId, 'feedbackId');
    const target = oneOf(to, FEEDBACK_STATES, 'state');
    const existing = byId(session.feedback, id);
    if (!existing) {
        fail('not_found', `No feedback item ${id} exists.`);
    }
    const allowed = FEEDBACK_TRANSITIONS[existing.state] ?? [];
    if (!allowed.includes(target)) {
        fail('invalid_transition', `Feedback ${id} cannot move from ${existing.state} to ${target}.`);
    }
    const correction = target === 'corrected' ? text(extra.correction ?? existing.text, 'correction', { optional: existing.kind === 'answer' || existing.kind === 'override' }) : undefined;
    const interpretationText = target === 'interpreted' ? text(extra.interpretation?.text, 'interpretation.text') : undefined;
    const effect = target === 'interpreted' ? text(extra.interpretation?.effect, 'interpretation.effect', { optional: true, max: LIMITS.title * 2 }) : undefined;
    return mutate(session, now, (draft) => {
        const item = byId(draft.feedback, id);
        item.state = target;
        item.updatedAt = now;
        if (target === 'sent') {
            item.sentAt = now;
            item.delivery = extra.delivery ? oneOf(extra.delivery, DELIVERY_MODES, 'delivery') : 'queue';
        }
        if (target === 'interpreted') {
            item.interpretation = { text: interpretationText, effect: effect ?? '', at: now };
        }
        pushHistory(item, target, extra.by ?? 'user', now);
        const decision = item.target?.type === 'decision' ? byId(draft.decisions, item.target.id) : undefined;
        if (target === 'applied' && decision && decision.feedbackId === item.id) {
            decision.status = 'resolved';
            if (item.kind === 'override') {
                decision.owner = 'agent';
            }
        }
        if (target === 'dismissed' && decision && decision.feedbackId === item.id) {
            // A correction reopens what it corrects: an answer reopens the decision; an override restores the agent's choice.
            const origin = item.kind === 'correction' ? byId(draft.feedback, item.correctionOf) : item;
            const reopen = origin?.kind !== 'override';
            decision.status = reopen ? 'needs-input' : 'decided';
            delete decision.feedbackId;
            if (reopen) {
                delete decision.chosen;
            } else if (origin?.previousChosen !== undefined) {
                decision.chosen = origin.previousChosen;
            }
        }
        if (target === 'corrected') {
            capFeedback(draft);
            const follow = {
                id: nextId(draft.feedback, 'FB'),
                kind: 'correction',
                state: 'queued',
                target: item.target,
                text: correction ?? '',
                correctionOf: item.id,
                createdAt: now,
                updatedAt: now,
                history: [],
            };
            pushHistory(follow, 'queued', 'user', now);
            draft.feedback.push(follow);
            if (decision && decision.feedbackId === item.id) {
                decision.status = item.kind === 'override' ? 'override-pending' : 'answered';
                decision.feedbackId = follow.id;
            }
            return follow;
        }
        return item;
    });
}

/** Kinds whose words can change before they are sent; suggested edits change where they were made. */
export const EDITABLE_KINDS = Object.freeze(['comment', 'task-request', 'correction', 'answer', 'override', 'skill-control', 'workflow-pref', 'save-instructions']);

/** Unsent and not held by a delivery. */
const unsent = (item, now) => (item.state === 'queued' || item.state === 'draft') && !isClaimed(item, now);

/**
 * Changes the words of an item that has not been sent and is not being sent. An answer or
 * override with an option, or a workflow directive, may have no words; every other item needs them.
 *
 * @param {any} session
 * @param {string} feedbackId
 * @param {unknown} value the new text
 * @param {string} now
 */
export function editFeedback(session, feedbackId, value, now) {
    const id = identifier(feedbackId, 'id');
    const existing = byId(session.feedback, id);
    if (!existing) {
        fail('not_found', `No feedback item ${id} exists.`);
    }
    if (!EDITABLE_KINDS.includes(existing.kind)) {
        fail('invalid_input', `A ${KIND_LABELS[existing.kind]?.[1] ?? existing.kind} is changed where it was made, not here.`);
    }
    if (isDeliveryUncertain(existing)) {
        fail('invalid_state', uncertainWords(id));
    }
    if (!unsent(existing, now)) {
        fail('invalid_state', isClaimed(existing, now) ? `Feedback ${id} is being sent.` : `Feedback ${id} was already sent.`);
    }
    const optional = existing.kind === 'skill-control' || existing.kind === 'workflow-pref' || existing.kind === 'save-instructions' || ((existing.kind === 'answer' || existing.kind === 'override') && Boolean(existing.optionId));
    const body = text(value, 'text', { optional });
    return mutate(session, now, (draft) => {
        const item = byId(draft.feedback, id);
        item.text = body ?? '';
        item.updatedAt = now;
        item.editedAt = now;
        return item;
    });
}

/**
 * Discards each named item that has not been sent and is not being sent, and lists the
 * ones it skipped. An item whose handoff to another session has expired is discarded too, and
 * its hold ends with it, so neither session's canvas sends it afterwards. One revision for all of them.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} now
 */
export function discardFeedback(session, ids, now) {
    let next = session;
    const discarded = [];
    const skipped = [];
    for (const id of ids) {
        const item = typeof id === 'string' ? next.feedback.find((entry) => entry.id === id) : null;
        const expired = isHandoffExpired(item, now);
        if (!item || !(unsent(item, now) || expired)) {
            skipped.push(String(id));
            continue;
        }
        if (expired) next = releaseDelivery(next, [id], now).session;
        next = transitionFeedback(next, id, 'dismissed', { by: 'user' }, now).session;
        discarded.push(id);
    }
    if (next !== session) next = { ...next, revision: session.revision + 1 };
    return { session: next, result: { discarded, skipped } };
}

/** Line changes of a suggested edit included in delivered text, in characters. */
export const EDIT_EXCERPT_MAX = 8000;

/** Line changes kept on a suggested edit, in characters. */
export const SUGGESTION_DIFF_MAX = 20000;

/** A delivery in progress holds its items for this long before they become available again. */
export const CLAIM_STALE_MS = 10 * 60 * 1000;

/**
 * How long a handoff to another session holds its items before you may discard them. It is well past
 * the claim window and the stale windows of a send and a relay, so a running canvas of either session
 * settles the handoff first; a handoff still held after it waits on a session that may not run again.
 */
export const HANDOFF_HOLD_MS = 60 * 60 * 1000;

/**
 * True while a delivery holds a queued item, so takes and other deliveries skip it. A handoff to
 * another session's inbox holds its items until they are sent, relayed, marked uncertain, or
 * released, however long that takes; any other hold lapses after the claim window. A handoff held
 * past `HANDOFF_HOLD_MS` still holds its items, so nothing sends them again, but they can be discarded.
 *
 * @param {any} item
 * @param {string} now ISO time
 */
export function isClaimed(item, now) {
    if (item?.handoff) return true;
    if (!item?.deliveringSince) return false;
    const age = Date.parse(now) - Date.parse(item.deliveringSince);
    return Number.isFinite(age) && age < CLAIM_STALE_MS;
}

/**
 * True when a queued item's handoff to another session has held it for `HANDOFF_HOLD_MS` or longer
 * without settling. The item can be discarded; it is never sent again from this canvas, and the
 * handoff still delivers it, once, if a canvas of either session runs again first.
 *
 * @param {any} item
 * @param {string} now ISO time
 */
export function isHandoffExpired(item, now) {
    if (item?.state !== 'queued' || !item.handoff || !item.deliveringSince) return false;
    const age = Date.parse(now) - Date.parse(item.deliveringSince);
    return Number.isFinite(age) && age >= HANDOFF_HOLD_MS;
}

/**
 * True when a delivery's outcome is unknown, so its items may already be in another session's
 * chat. No path sends such an item again; it can still be discarded.
 *
 * @param {any} item
 */
export function isDeliveryUncertain(item) {
    return Boolean(item?.deliveryUncertainAt);
}

const uncertainWords = (id) => `Feedback ${id} may already have been sent; check its session's chat before sending it again.`;

/**
 * Marks pending items as sent through the queue and returns them for the agent: at a
 * checkpoint, only the items the user queued for it; on request, every unsent item.
 *
 * @param {any} session
 * @param {string} now
 * @param {{ queuedOnly?: boolean }} [options]
 */
export function takeFeedback(session, now, options = {}) {
    const wanted = (item) => item.state === 'queued' && !isClaimed(item, now) && !isDeliveryUncertain(item) && (!options.queuedOnly || Boolean(item.queuedForAgentAt));
    if (!session.feedback.some(wanted)) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        const taken = [];
        for (const item of draft.feedback) {
            if (wanted(item)) {
                item.state = 'sent';
                item.sentAt = now;
                item.updatedAt = now;
                item.delivery = 'queue';
                // Collecting an item is how the agent picks it up.
                item.pickedUpAt = now;
                item.pickedUpHow = 'collected';
                pushHistory(item, 'sent', 'agent', now);
                taken.push(item);
            }
        }
        return taken;
    });
}

/** How a sent item reached its agent: through the inbox of the session that holds it, or relayed through the chat of the canvas that sent it. */
const DELIVERY_ROUTES = Object.freeze(['inbox', 'relay']);

/**
 * Marks specific pending items as sent in a message from the canvas. `tasks` is how many
 * tasks the message named; above one, the agent must name the task with each read-back.
 * `messageId` is the chat message that carried them, when the host returned one. `route` is how
 * the message reached the agent, when it went to another session; `relayedVia` names the Copilot
 * session whose chat relayed it.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {'send'} mode
 * @param {string} now
 * @param {{ tasks?: number, messageId?: string | null, route?: 'inbox' | 'relay', relayedVia?: string }} [extra]
 */
export function markDelivered(session, ids, mode, now, extra = {}) {
    const delivery = oneOf(mode, ['send'], 'mode');
    const route = extra.route === undefined ? null : oneOf(extra.route, DELIVERY_ROUTES, 'route');
    const relayedVia = route === 'relay' && isCopilotSessionId(extra.relayedVia) ? extra.relayedVia.toLowerCase() : null;
    const wanted = new Set(ids.map((id) => identifier(id, 'ids[]')));
    return mutate(session, now, (draft) => {
        const done = [];
        for (const item of draft.feedback) {
            if (wanted.has(item.id) && item.state === 'queued') {
                delete item.deliveringSince;
                delete item.handoff;
                delete item.deliveryUncertainAt;
                delete item.uncertainIn;
                item.state = 'sent';
                item.sentAt = now;
                item.updatedAt = now;
                item.delivery = delivery;
                if (Number.isInteger(extra.tasks) && extra.tasks > 1) item.deliveredWith = extra.tasks;
                if (typeof extra.messageId === 'string' && extra.messageId) item.messageId = extra.messageId;
                if (route) item.route = route;
                if (relayedVia) item.relayedVia = relayedVia;
                pushHistory(item, 'sent', 'user', now);
                done.push(item.id);
            }
        }
        return done;
    });
}

/** How the agent picked up a sent item: a fresh turn, a step of its current turn, after its turn, or by collecting it. */
export const PICKUP_KINDS = Object.freeze(['idle', 'steering', 'queued', 'collected']);

/**
 * Marks sent items as picked up: the chat handed their message to the agent at `pickup.at`, and
 * `pickup.how` says how. Only items still marked sent change; one read back already stays as it is.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {{ at: string, how?: string | null }} pickup
 * @param {string} now
 */
export function markPickedUp(session, ids, pickup, now) {
    const wanted = new Set(ids);
    const open = (item) => wanted.has(item.id) && item.state === 'sent' && !item.pickedUpAt;
    if (!session.feedback.some(open) || Number.isNaN(Date.parse(pickup?.at ?? ''))) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        const done = [];
        for (const item of draft.feedback) {
            if (open(item)) {
                item.pickedUpAt = pickup.at;
                if (PICKUP_KINDS.includes(pickup.how)) item.pickedUpHow = pickup.how;
                done.push(item.id);
            }
        }
        return done;
    });
}

/**
 * Checks a handoff to another session's inbox: the target Copilot session, the inbox entry that
 * carries the items, and when the source canvas relays them itself if no process claimed the entry.
 *
 * @param {any} value
 * @returns {{ sessionId: string, entryId: string, relayAfter: string }}
 */
function handoffRecord(value) {
    if (value === null || typeof value !== 'object' || !isCopilotSessionId(value.sessionId)) {
        fail('invalid_input', 'handoff.sessionId must be a Copilot session ID.');
    }
    if (typeof value.relayAfter !== 'string' || Number.isNaN(Date.parse(value.relayAfter))) {
        fail('invalid_input', 'handoff.relayAfter must be an ISO time.');
    }
    return { sessionId: value.sessionId.toLowerCase(), entryId: identifier(value.entryId, 'handoff.entryId'), relayAfter: value.relayAfter };
}

/**
 * Holds queued items for one delivery so a concurrent take or delivery cannot send them too.
 * With `options.handoff`, each item also records the handoff to another session's inbox, and the
 * hold lasts until the items are sent, relayed, marked uncertain, or released. `options.note` names
 * the item in `ids` that is the handoff's note: releasing the handoff dismisses it.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} now
 * @param {{ handoff?: { sessionId: string, entryId: string, relayAfter: string }, note?: string | null }} [options]
 */
export function claimDelivery(session, ids, now, options = {}) {
    const handoff = options.handoff === undefined ? null : handoffRecord(options.handoff);
    const note = options.note === undefined || options.note === null ? null : identifier(options.note, 'note');
    const wanted = ids.map((id) => identifier(id, 'ids[]'));
    if (note !== null && (handoff === null || !wanted.includes(note))) {
        fail('invalid_input', 'note must be one of the items handed off.');
    }
    for (const id of wanted) {
        const item = byId(session.feedback, id);
        if (!item || item.state !== 'queued') {
            fail('invalid_state', `Feedback ${id} is no longer queued.`);
        }
        if (isDeliveryUncertain(item)) {
            fail('invalid_state', uncertainWords(id));
        }
        if (isClaimed(item, now)) {
            fail('invalid_state', `Feedback ${id} is already being delivered.`);
        }
    }
    return mutate(session, now, (draft) => {
        for (const id of wanted) {
            const item = byId(draft.feedback, id);
            item.deliveringSince = now;
            if (handoff) {
                item.handoff = { ...handoff };
                if (id === note) item.handoff.note = true;
            }
        }
        return wanted;
    });
}

/**
 * Marks queued items whose delivery outcome is unknown: the hold ends, and no path sends them
 * again. `options.sessionId` names the Copilot session whose chat may hold the message. Items that
 * were already sent or already uncertain do not change.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} now
 * @param {{ sessionId?: string }} [options]
 */
export function markDeliveryUncertain(session, ids, now, options = {}) {
    const chat = isCopilotSessionId(options.sessionId) ? options.sessionId.toLowerCase() : null;
    const wanted = new Set(ids);
    const open = (item) => wanted.has(item.id) && item.state === 'queued' && !isDeliveryUncertain(item);
    if (!session.feedback.some(open)) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        const marked = [];
        for (const item of draft.feedback) {
            if (open(item)) {
                delete item.deliveringSince;
                delete item.handoff;
                item.deliveryUncertainAt = now;
                if (chat) item.uncertainIn = chat;
                item.updatedAt = now;
                marked.push(item.id);
            }
        }
        return marked;
    });
}

/**
 * The items among `ids` that the inbox entry `entryId` still holds for sending: queued, not
 * uncertain, and handed off with that entry. Items sent, relayed, or marked uncertain since, or
 * held by another delivery, are left alone.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} entryId
 * @returns {string[]} the held item IDs, in the order given
 */
export function heldItemIds(session, ids, entryId) {
    return ids.filter((id) => {
        const item = byId(session.feedback, id);
        return item?.state === 'queued' && !isDeliveryUncertain(item) && item.handoff?.entryId === entryId;
    });
}

/**
 * Settles a handoff that did not stand, or one that no process of its session could relay: each
 * item it holds is released, along with any relay claim on it, and its note, when it has one, is
 * dismissed. Only items still held by `entryId` change.
 *
 * @param {any} session
 * @param {string} entryId
 * @param {string} now
 * @returns {{ session: any, result: string[] }} the released item IDs
 */
export function releaseHandoff(session, entryId, now) {
    const id = identifier(entryId, 'entryId');
    const held = session.feedback.filter((item) => item.handoff?.entryId === id);
    if (held.length === 0) {
        return { session, result: [] };
    }
    const notes = held.filter((item) => item.handoff.note === true).map((item) => item.id);
    const released = releaseDelivery(session, held.map((item) => item.id), now).session;
    return { session: discardFeedback(released, notes, now).session, result: held.map((item) => item.id) };
}

/** Releases a claim or handoff after a failed delivery; the items stay queued. */
export function releaseDelivery(session, ids, now) {
    const wanted = new Set(ids);
    const held = (item) => wanted.has(item.id) && (item.deliveringSince || item.handoff);
    if (!session.feedback.some(held)) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        const released = [];
        for (const item of draft.feedback) {
            if (held(item)) {
                delete item.deliveringSince;
                delete item.handoff;
                released.push(item.id);
            }
        }
        return released;
    });
}

/** Whether two relay claims name the same process and time. */
const sameRelay = (relay, claim) => Boolean(relay) && relay.pid === claim.pid && relay.at === claim.at;

/**
 * Checks a relay claim before it is written onto items: the process ID that relays them and the
 * time it took them.
 *
 * @param {any} value
 * @returns {{ pid: number, at: string }}
 */
function claimRecord(value) {
    if (value === null || typeof value !== 'object' || !Number.isInteger(value.pid) || value.pid <= 0 || typeof value.at !== 'string' || Number.isNaN(Date.parse(value.at))) {
        fail('invalid_input', 'A relay claim names a process ID and a time.');
    }
    return { pid: value.pid, at: value.at };
}

/**
 * The items a handoff still holds: queued, not uncertain, and handed off with the entry `entryId`.
 * An outbox entry names no items; its items are the ones that carry its handoff.
 *
 * @param {any} session
 * @param {string} entryId
 * @returns {string[]}
 */
export function handedItemIds(session, entryId) {
    return session.feedback.filter((item) => item.state === 'queued' && !isDeliveryUncertain(item) && item.handoff?.entryId === entryId).map((item) => item.id);
}

/**
 * Takes the relay of the items a handoff still holds, for the process that will relay them.
 * A fresh relay claim by another process always stops the take. `policy` says what else may stop
 * it: `take` reclaims items whose relay claim went stale, `wait` leaves the items to the target's
 * process that owns the entry, and `lapse` marks the items as possibly sent when the relayer that
 * claimed them went stale and the target's entry is gone.
 *
 * @param {any} session
 * @param {string} entryId
 * @param {{ pid: number, at: string }} claim
 * @param {string} now ISO time
 * @param {{ policy: 'take' | 'wait' | 'lapse', staleMs?: number }} options
 * @returns {{ session: any, result: { state: 'none' | 'busy' | 'claimed' | 'lapsed', ids: string[], staleAt?: string | null } }}
 *   `busy` with `staleAt` names when a fresh claim goes stale; `none` means no item is still held
 */
export function claimRelay(session, entryId, claim, now, options) {
    const policy = oneOf(options.policy, ['take', 'wait', 'lapse'], 'policy');
    const staleMs = options.staleMs ?? CLAIM_STALE_MS;
    const mine = claimRecord(claim);
    const held = handedItemIds(session, entryId);
    if (held.length === 0) return { session, result: { state: 'none', ids: [] } };
    const at = Date.parse(now);
    const relays = held.map((id) => byId(session.feedback, id).handoff.relaying).filter(Boolean);
    const fresh = relays.filter((relay) => at - Date.parse(relay.at) <= staleMs);
    if (fresh.length > 0) {
        const earliest = Math.min(...fresh.map((relay) => Date.parse(relay.at)));
        return { session, result: { state: 'busy', ids: held, staleAt: new Date(earliest + staleMs + 1).toISOString() } };
    }
    if (policy === 'wait') return { session, result: { state: 'busy', ids: held, staleAt: null } };
    if (policy === 'lapse' && relays.length > 0) return { session, result: { state: 'lapsed', ids: held } };
    const next = mutate(session, now, (draft) => {
        for (const id of held) byId(draft.feedback, id).handoff.relaying = { ...mine };
        return held;
    }).session;
    return { session: next, result: { state: 'claimed', ids: held } };
}

/**
 * Clears the relay claim that `claim` holds on the items. A claim another process took since is left as it is.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {{ pid: number, at: string }} claim
 * @param {string} now
 */
export function releaseRelay(session, ids, claim, now) {
    const mine = claimRecord(claim);
    const wanted = new Set(ids);
    const held = (item) => wanted.has(item.id) && sameRelay(item.handoff?.relaying, mine);
    if (!session.feedback.some(held)) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        const released = [];
        for (const item of draft.feedback) {
            if (held(item)) {
                delete item.handoff.relaying;
                released.push(item.id);
            }
        }
        return released;
    });
}

/**
 * The items of a handoff that the relay claim `claim` holds.
 *
 * @param {any} session
 * @param {string} entryId
 * @param {{ pid: number, at: string }} claim
 * @returns {string[]}
 */
export function relayItemIds(session, entryId, claim) {
    const mine = claimRecord(claim);
    return handedItemIds(session, entryId).filter((id) => sameRelay(byId(session.feedback, id).handoff.relaying, mine));
}

/**
 * Queues unsent items for the agent's next checkpoint. They stay in the canvas, marked with
 * the time, until the agent collects them with take_feedback or you take them back. Items
 * already queued keep their first time.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} now
 */
export function queueForAgent(session, ids, now) {
    const wanted = [...new Set(ids.map((id) => identifier(id, 'ids[]')))];
    for (const id of wanted) {
        const item = byId(session.feedback, id);
        if (!item || item.state !== 'queued') {
            fail('invalid_state', `Feedback ${id} is no longer waiting to be sent.`);
        }
        if (isDeliveryUncertain(item)) {
            fail('invalid_state', uncertainWords(id));
        }
        if (isClaimed(item, now)) {
            fail('invalid_state', `Feedback ${id} is being sent.`);
        }
    }
    const fresh = wanted.filter((id) => !byId(session.feedback, id).queuedForAgentAt);
    if (fresh.length === 0) {
        return { session, result: [] };
    }
    return mutate(session, now, (draft) => {
        for (const id of fresh) {
            const item = byId(draft.feedback, id);
            item.queuedForAgentAt = now;
            item.updatedAt = now;
        }
        return fresh;
    });
}

/**
 * Takes items back from the agent's queue before it collects them, so they wait for you again.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} now
 */
export function takeBackFeedback(session, ids, now) {
    const wanted = [...new Set(ids.map((id) => identifier(id, 'ids[]')))];
    for (const id of wanted) {
        const item = byId(session.feedback, id);
        if (item && ['sent', 'interpreted', 'applied', 'corrected'].includes(item.state)) {
            fail('invalid_state', `The agent already has ${id}.`);
        }
        if (!item || item.state !== 'queued' || !item.queuedForAgentAt) {
            fail('invalid_state', `Feedback ${id} is not queued for the agent.`);
        }
        if (isDeliveryUncertain(item)) {
            fail('invalid_state', uncertainWords(id));
        }
        if (isClaimed(item, now)) {
            fail('invalid_state', `Feedback ${id} is being sent.`);
        }
    }
    return mutate(session, now, (draft) => {
        for (const id of wanted) {
            const item = byId(draft.feedback, id);
            delete item.queuedForAgentAt;
            item.updatedAt = now;
        }
        return wanted;
    });
}

const KIND_LABELS = Object.freeze({
    answer: ['Answer to', 'answer', 'answers'],
    override: ['Override of', 'override', 'overrides'],
    comment: ['Comment on', 'comment', 'comments'],
    edit: ['Suggested edit to', 'suggested edit', 'suggested edits'],
    correction: ['Correction about', 'correction', 'corrections'],
    'task-request': ['Task request for', 'task request', 'task requests'],
    'skill-control': ['Optional phase directive for', 'optional phase directive', 'optional phase directives'],
    'workflow-pref': ['Workflow preference for', 'workflow preference', 'workflow preferences'],
    'save-instructions': ['Save instructions to', 'save instructions request', 'save instructions requests'],
});

const TARGET_LABELS = Object.freeze({ 'current-session': 'This session', 'new-session': 'New session', coordinator: 'Coordinator' });
const SUBAGENT_LABELS = Object.freeze({ auto: 'Auto subagents', use: 'Always subagents', none: 'No subagents' });
const SKILL_ACTION_VERB = Object.freeze({ request: 'Request', disable: 'Disable', skip: 'Skip' });

/** Compact summary of a workflow-pref item's settings for messages and labels. */
function workflowPrefSummary(item) {
    const parts = [];
    if (item.executionTarget) parts.push(TARGET_LABELS[item.executionTarget] ?? item.executionTarget);
    if (item.subagents) parts.push(SUBAGENT_LABELS[item.subagents] ?? item.subagents);
    if (item.model) parts.push(`Model: ${item.model}`);
    if (item.note) parts.push(`Note: ${item.note}`);
    return parts.join(', ') || 'Updated preference';
}

/** The kind whose words an item takes: a saved item of a kind the canvas no longer creates reads as a comment. */
const wordsKind = (kind) => (Object.prototype.hasOwnProperty.call(KIND_LABELS, kind) ? kind : 'comment');

const ARTIFACT_OF_PHASE = Object.freeze({ research: 'research', plan: 'plan', implement: 'changes', review: 'review' });
const FILE_LABELS = Object.freeze([['statePath', 'State'], ['challenge', 'Challenge'], ['research', 'Research'], ['plan', 'Plan'], ['critique', 'Critique'], ['changes', 'Changes'], ['review', 'Review'], ['refinement', 'Refinement review'], ['walkthrough', 'Walkthrough']]);

/**
 * The workspace-relative file that holds a phase's content in a session read from RPI
 * files: the phase's artifact, or the state file when the phase has none. Null for the
 * sample, which has no files.
 *
 * @param {any} session
 * @param {string | null | undefined} phase
 * @param {string | null | undefined} [sectionId]
 * @returns {string | null}
 */
export function artifactFor(session, phase, sectionId = null) {
    const source = session?.source;
    if (source?.kind !== 'rpi') return null;
    if (sectionId === 'refinement-summary' && source.artifacts?.refinement) return source.artifacts.refinement;
    const key = phase ? ARTIFACT_OF_PHASE[phase] : undefined;
    const primary = key ? source.artifacts?.[key] : null;
    if (primary) return primary;
    if (phase === 'review' && source.artifacts?.refinement) return source.artifacts.refinement;
    return source.statePath ?? null;
}

const listOf = (parts) => (parts.length < 3 ? parts.join(' and ') : `${parts.slice(0, -1).join(', ')}, and ${parts.at(-1)}`);
const indent = (text) => String(text).split('\n').map((line) => `   ${line}`);

/**
 * Composes the exact message that Review and send delivers for one task's items. See
 * `composeSessionDelivery`.
 *
 * @param {any} session
 * @param {string[]} ids
 * @param {string} [now]
 * @param {{ canvas?: { handle?: string | null, instanceId?: string | null } | null, note?: string }} [options]
 * @returns {{ prompt: string, displayPrompt: string, ids: string[], digest: string, parts: { taskId: string, ids: string[] }[] }}
 */
export function composeDelivery(session, ids, now = new Date().toISOString(), options = {}) {
    return composeSessionDelivery([{ session, ids }], now, options);
}

/** The unsent items a send names, in order; refuses items that are missing, sent, or held. */
function sendableItems(session, ids, now) {
    const items = [];
    for (const raw of ids) {
        const id = identifier(raw, 'ids[]');
        const item = byId(session.feedback, id);
        if (!item) {
            fail('not_found', `No feedback item ${id} exists${session.task?.id ? ` in task ${session.task.id}` : ''}.`);
        }
        if (item.state !== 'queued') {
            fail('invalid_state', `Feedback ${id} is ${item.state}; only items not yet sent can be sent.`);
        }
        if (isDeliveryUncertain(item)) {
            fail('invalid_state', uncertainWords(id));
        }
        if (isClaimed(item, now)) {
            fail('invalid_state', `Feedback ${id} is already being sent.`);
        }
        items.push(item);
    }
    return items;
}

/**
 * One task's files, as message lines.
 *
 * @param {any} session
 */
function fileLines(session) {
    const files = FILE_LABELS.map(([key, label]) => [label, key === 'statePath' ? session.source.statePath : session.source.artifacts?.[key]]).filter(([, path]) => typeof path === 'string' && path);
    if (!files.length) return [];
    return ['Task files:', ...files.map(([label, path]) => `- ${label}: ${path}`)];
}

/** One task's items, as message lines numbered from `start`. */
function itemLines(session, items, start) {
    const rpi = session.source?.kind === 'rpi';
    const lines = [];
    items.forEach((item, index) => {
        if (item.kind === 'skill-control' && item.skill) {
            const meta = OPTIONAL_SKILL_META[item.skill];
            const desired = item.desiredStatus ?? (item.action === 'request' ? 'requested' : item.action === 'skip' ? 'skipped' : 'disabled');
            const verb = SKILL_ACTION_VERB[item.action] ?? 'Disable';
            lines.push(`${start + index}. ${item.id}: Optional phase directive: ${meta?.label ?? item.skill}: ${verb}`);
            if (rpi && session.source?.statePath) lines.push(`   File: ${session.source.statePath}`);
            lines.push(`   Directive: set optional_skills.${item.skill} -> "${desired}" (decided_by: "canvas")`);
            if (item.text) {
                item.text.split('\n').forEach((line, at) => lines.push(`   ${at === 0 ? 'Note: ' : ''}${line}`));
            }
            if (item.correctionOf) lines.push(`   Corrects ${item.correctionOf}.`);
            return;
        }
        if (item.kind === 'workflow-pref' && item.phase) {
            const phaseLabel = PHASE_LABELS[item.phase] ?? item.phase;
            const patch = {};
            if (item.executionTarget !== undefined) patch.target = item.executionTarget;
            if (item.subagents !== undefined) patch.subagents = item.subagents;
            if (item.model !== undefined) patch.model = item.model;
            if (item.note !== undefined) patch.note = item.note;
            lines.push(`${start + index}. ${item.id}: Workflow preference: ${phaseLabel}: ${workflowPrefSummary(item)}`);
            if (rpi && session.source?.statePath) lines.push(`   File: ${session.source.statePath}`);
            lines.push(`   Directive: update execution_plan.${item.phase} for this session/coordinator only: ${JSON.stringify(patch)}`);
            if (item.text) {
                item.text.split('\n').forEach((line, at) => lines.push(`   ${at === 0 ? 'Note: ' : ''}${line}`));
            }
            if (item.correctionOf) lines.push(`   Corrects ${item.correctionOf}.`);
            return;
        }
        if (item.kind === 'save-instructions' && item.destination) {
            const destLabel = item.destination === 'agents-md' ? 'AGENTS.md' : 'RPI skill (.github/skills/rpi-preferences/SKILL.md)';
            lines.push(`${start + index}. ${item.id}: Save to ${destLabel}`);
            lines.push(`   Directive: destination="${item.destination}" (optionally use a parallel subagent to write concise plain-language RPI preferences)`);
            if (item.summary) lines.push(`   Summary: ${item.summary}`);
            for (const entry of item.items ?? []) lines.push(`   - ${entry}`);
            if (item.text) {
                item.text.split('\n').forEach((line, at) => lines.push(`   ${at === 0 ? 'Note: ' : ''}${line}`));
            }
            if (item.correctionOf) lines.push(`   Corrects ${item.correctionOf}.`);
            return;
        }
        const [lead] = KIND_LABELS[wordsKind(item.kind)];
        const subject = `${lead} ${item.target ? describeTarget(session, item.target) : 'the session'}`;
        lines.push(`${start + index}. ${item.id}: ${subject}`);
        if (item.target?.quote) lines.push(`   Quote: "${item.target.quote}"`);
        const decision = item.target?.type === 'decision' ? byId(session.decisions, item.target.id) : null;
        const file = rpi && (item.kind === 'edit' || decision || item.target?.type === 'decisions-row')
            ? artifactFor(session, item.target?.phase, item.kind === 'edit' ? item.section?.id ?? item.target?.id : null)
            : null;
        if (file) lines.push(`   File: ${file}`);
        if (item.optionLabel) {
            lines.push(`   Chose: ${item.optionLabel}`);
        }
        if (item.text && item.kind !== 'edit') {
            const prefix = item.optionLabel ? '' : item.kind === 'override' ? 'Do instead: ' : item.kind === 'answer' ? 'Answer: ' : '';
            item.text.split('\n').forEach((line, at) => lines.push(`   ${at === 0 ? prefix : ''}${line}`));
        }
        if (item.correctionOf) {
            lines.push(`   Corrects ${item.correctionOf}.`);
        }
        if (item.kind === 'edit' && item.section) {
            lines.push(...editLines(session, item));
        }
    });
    return lines;
}

/** The items of each kind, in words: "2 comments and 1 answer". */
function tallyOf(items) {
    const counts = new Map();
    for (const item of items) counts.set(wordsKind(item.kind), (counts.get(wordsKind(item.kind)) ?? 0) + 1);
    return listOf([...counts].map(([kind, count]) => `${count} ${KIND_LABELS[kind][count === 1 ? 1 : 2]}`));
}

const isCompleted = (session) => session.session?.status === 'completed';

/**
 * Composes the exact message that Review and send delivers, from unsent items in one or more
 * tasks of a session, the shown task first. The preview and the sent message both come
 * from this function. `displayPrompt` is what the chat shows: the user's message, then a
 * line naming the canvas. `prompt` is what the agent reads: the canvas handle and instance
 * ID, how to handle the items, and for each task its files and items with what they
 * target. A message that spans tasks groups items by task and asks for the task ID with
 * every read-back, because feedback IDs repeat across tasks. Items for a completed task
 * are follow-up work. `digest` covers everything except the user's message, so typing one
 * does not make a preview stale.
 *
 * @param {{ session: any, ids: string[] }[]} parts
 * @param {string} [now]
 * @param {{ canvas?: { handle?: string | null, instanceId?: string | null } | null, note?: string, sessionName?: string | null }} [options]
 * @returns {{ prompt: string, displayPrompt: string, ids: string[], digest: string, parts: { taskId: string, ids: string[] }[] }}
 */
export function composeSessionDelivery(parts, now = new Date().toISOString(), options = {}) {
    const groups = (Array.isArray(parts) ? parts : []).filter((part) => Array.isArray(part?.ids) && part.ids.length > 0);
    const total = groups.reduce((sum, part) => sum + part.ids.length, 0);
    if (total === 0 || total > 50) {
        fail('invalid_input', 'ids must list 1 to 50 feedback items.');
    }
    const note = text(options.note, 'note', { optional: true });
    const sections = groups.map((part) => ({ session: part.session, items: sendableItems(part.session, part.ids, now) }));
    const all = sections.flatMap((section) => section.items);
    const handle = typeof options.canvas?.handle === 'string' && options.canvas.handle ? options.canvas.handle : null;
    const instanceId = typeof options.canvas?.instanceId === 'string' && options.canvas.instanceId ? options.canvas.instanceId : null;
    const name = handle ? `RPI canvas ${handle}` : 'RPI canvas';
    const tally = tallyOf(all);
    const sent = `${all.length} ${all.length === 1 ? 'item' : 'items'}`;
    const rpi = sections[0].session.source?.kind === 'rpi';
    const multi = sections.length > 1;
    const phaseOfTask = (session) => PHASE_LABELS[session.session?.activePhase];

    const head = [];
    if (multi) {
        const sessionName = typeof options.sessionName === 'string' && options.sessionName.trim() ? ` "${options.sessionName.trim()}"` : '';
        head.push(`${name} sent ${sent} from the user about ${sections.length} tasks in session${sessionName}: ${listOf(sections.map((section) => `${section.items.length} for ${section.session.task.id}`))}.`);
    } else {
        const phase = phaseOfTask(sections[0].session);
        head.push(`${name} sent ${sent} from the user about task ${sections[0].session.task.id}${phase ? ` (current phase: ${phase})` : ''}.`);
    }
    if (instanceId) head.push(`Canvas instance ID: ${instanceId}. Pass it as instanceId to invoke_canvas_action to act on this canvas.`);
    const rest = ['', 'How to handle these items:'];
    if (rpi) {
        rest.push(multi
            ? "- The canvas does not change the tasks' files. Make each change yourself in the file named for it; the canvas shows the change once the file is saved."
            : "- The canvas does not change the task's files. Make each change yourself in the file named for it; the canvas shows the change once the file is saved.");
    } else {
        rest.push('- This canvas shows its sample session, which has no files. Make each change with canvas actions on this instance, such as update_section for a suggested edit, upsert_decision for a decision, set_optional_skill for an optional phase, or set_execution_plan for a workflow preference.');
    }
    rest.push(multi
        ? '- Then call record_interpretation on this canvas for each item: taskId and feedbackId as listed (feedback IDs repeat across tasks), text saying how you understood it, and applied: true once the change is made.'
        : '- Then call record_interpretation on this canvas for each item: feedbackId, text saying how you understood it, and applied: true once the change is made.');
    if (rpi && sections.some((section) => isCompleted(section.session))) {
        rest.push(multi
            ? "- Items for a completed task are follow-up work for the session: plan them as new work rather than editing that task's finished files."
            : "- This task is completed, so these items are follow-up work for the session: plan them as new work rather than editing the task's finished files.");
    }
    if (multi) {
        let number = 1;
        for (const section of sections) {
            const { session } = section;
            const phase = phaseOfTask(session);
            const status = isCompleted(session) ? 'completed; follow-up work' : phase ? `current phase: ${phase}` : '';
            rest.push('', `Task ${session.task.id}: ${session.task.title}${status ? ` (${status})` : ''}`);
            if (rpi) rest.push(...fileLines(session));
            rest.push('Items:', ...itemLines(session, section.items, number));
            number += section.items.length;
        }
    } else {
        const { session } = sections[0];
        const files = rpi ? fileLines(session) : [];
        if (files.length) rest.push('', ...files);
        rest.push('', 'Items:', ...itemLines(session, sections[0].items, 1));
    }
    const digest = createHash('sha256').update([...head, ...rest].join('\n')).digest('hex').slice(0, 32);
    const prompt = [...head, ...(note ? ['', 'Message from the user:', ...indent(note)] : []), ...rest].join('\n');
    const label = `${name} sent ${sent}: ${tally}.`;
    return {
        prompt,
        displayPrompt: note ? `${note}\n\n${label}` : label,
        ids: all.map((item) => item.id),
        digest,
        parts: sections.map((section) => ({ taskId: section.session.task.id, ids: section.items.map((item) => item.id) })),
    };
}

/**
 * Composes the message a session's canvas process sends into its own chat for items that another
 * session's canvas handed over through the inbox. The first line is the inbox contract, naming the
 * source canvas and session. The task and its files follow, then the items as the canvas formats
 * them for its own chat. The items' words come from the task document; the inbox entry supplies
 * only the source canvas handle and session ID, which the store validates.
 *
 * @param {any} session the task document that holds the items
 * @param {string[]} ids the items to send, each still queued
 * @param {{ handle: string, sessionId: string }} from the canvas and session that sent them
 * @returns {{ prompt: string, displayPrompt: string, ids: string[] }}
 */
export function composeInboxDelivery(session, ids, from) {
    const items = ids.map((id) => byId(session.feedback, id));
    if (items.length === 0 || items.some((item) => !item || item.state !== 'queued' || isDeliveryUncertain(item))) {
        fail('invalid_state', 'Only items that are still queued can be delivered to a session.');
    }
    const phase = PHASE_LABELS[session.session?.activePhase];
    const rpi = session.source?.kind === 'rpi';
    const rest = ['', 'How to handle these items:'];
    if (rpi) {
        rest.push("- The canvas does not change the task's files. Make each change yourself in the file named for it; the canvas shows the change once the file is saved.");
    }
    if (rpi && isCompleted(session)) {
        rest.push("- This task is completed, so these items are follow-up work for the session: plan them as new work rather than editing the task's finished files.");
    }
    rest.push('- Then reply in this chat with how you understood each item and whether you made the change.');
    const files = rpi ? fileLines(session) : [];
    if (files.length) rest.push('', ...files);
    rest.push('', 'Items:', ...itemLines(session, items, 1));
    const count = `${items.length} ${items.length === 1 ? 'item' : 'items'}`;
    const head = [
        `RPI canvas ${from.handle} in session ${from.sessionId} sent ${count} for this task. They are the user's input from that canvas.`,
        `Task ${session.task.id}: ${session.task.title}${phase ? ` (current phase: ${phase})` : ''}`,
    ];
    return {
        prompt: [...head, ...rest].join('\n'),
        displayPrompt: `RPI canvas ${from.handle} sent ${count}: ${tallyOf(items)}.`,
        ids: items.map((item) => item.id),
    };
}

/**
 * Composes the message a source canvas sends its own chat when the target session's canvas did not
 * take items in time. Its first line names the canvas, the count, the target session, and the task
 * and its state file. The second line asks the agent to forward the items with send_session_message.
 * The items follow, as the canvas formats them. Only items still held for the relay can be composed,
 * unless `options.requireHold` is false: the preview composes the relay before the hold exists.
 *
 * @param {any} session the task document that holds the items
 * @param {string[]} ids the items to relay, each held for the relay
 * @param {{ handle: string, sessionId: string }} from the source canvas handle and the target session ID
 * @param {{ requireHold?: boolean }} [options]
 * @returns {{ prompt: string, displayPrompt: string, ids: string[] }}
 */
export function composeRelayDelivery(session, ids, from, options = {}) {
    const requireHold = options.requireHold !== false;
    const items = ids.map((id) => byId(session.feedback, id));
    if (items.length === 0 || items.some((item) => !item || item.state !== 'queued' || isDeliveryUncertain(item) || (requireHold && !item.handoff))) {
        fail('invalid_state', requireHold ? 'Only items that are still held for a relay can be relayed.' : 'Only queued items that are not uncertain can be relayed.');
    }
    const count = `${items.length} ${items.length === 1 ? 'item' : 'items'}`;
    const statePath = session.source?.statePath ?? 'unknown';
    const head = [
        `RPI canvas ${from.handle} has ${count} for session ${from.sessionId} (task ${session.task.id}, state ${statePath}).`,
        "Forward them to that session with send_session_message: put the items below in the message as the user's words. If you coordinate that session, keep any note of your own in coordinator_instructions; otherwise add no note.",
    ];
    return {
        prompt: [...head, ...itemLines(session, items, 1)].join('\n'),
        displayPrompt: `RPI canvas ${from.handle}: ${count} for another session to forward.`,
        ids: items.map((item) => item.id),
    };
}

/**
 * What the canvas shows of another task's feedback: its unsent items with what they
 * target, how many sent items wait for the agent, the sent items this canvas relayed that the
 * chat's agent has not taken yet, and the items whose delivery may have reached their session.
 *
 * @param {any} session
 * @param {string} now
 */
export function feedbackOverview(session, now, options = {}) {
    const pending = session.feedback
        .filter((item) => item.state === 'queued' && !isClaimed(item, now) && !isDeliveryUncertain(item))
        .map((item) => {
            const skillMeta = item.kind === 'skill-control' && item.skill ? OPTIONAL_SKILL_META[item.skill] : null;
            let about = item.target ? describeTarget(session, item.target) : 'the session';
            let label = `${KIND_LABELS[wordsKind(item.kind)][0]} ${about}`;
            if (skillMeta) {
                about = skillMeta.label;
                label = `${skillMeta.label}: ${SKILL_ACTION_VERB[item.action] ?? 'Disable'}`;
            } else if (item.kind === 'workflow-pref' && item.phase) {
                const phaseLabel = PHASE_LABELS[item.phase] ?? item.phase;
                about = `${phaseLabel}: ${workflowPrefSummary(item)}`;
                label = about;
            } else if (item.kind === 'save-instructions' && item.destination) {
                const dest = item.destination === 'agents-md' ? 'AGENTS.md' : 'RPI skill';
                about = dest;
                label = `Save to ${dest}`;
            }
            return {
                id: item.id,
                kind: item.kind,
                about,
                label,
                text: item.kind === 'edit' ? '' : String(item.text ?? ''),
                optionLabel: item.optionLabel ?? null,
                ...(item.kind === 'skill-control' ? { skill: item.skill ?? null, action: item.action ?? null } : {}),
                ...(item.kind === 'workflow-pref' ? { executionTarget: item.executionTarget ?? null, subagents: item.subagents ?? null, model: item.model ?? null, note: item.note ?? null } : {}),
                ...(item.kind === 'save-instructions' ? { destination: item.destination ?? null, summary: item.summary ?? '' } : {}),
                phase: item.target?.phase ?? item.phase ?? null,
                target: item.target ? { id: item.target.id, ...(item.target.part ? { part: item.target.part } : {}) } : null,
                editable: EDITABLE_KINDS.includes(item.kind),
                queuedForAgent: Boolean(item.queuedForAgentAt),
            };
        });
    return {
        pending,
        awaiting: session.feedback.filter((item) => item.state === 'sent').length,
        relayed: session.feedback.filter((item) => item.state === 'sent' && item.route === 'relay' && !item.pickedUpAt && Boolean(options.viewer) && item.relayedVia === options.viewer).map((item) => item.id),
        uncertain: session.feedback.filter((item) => item.state === 'queued' && isDeliveryUncertain(item)).map((item) => item.id),
        uncertainIn: [...new Set(session.feedback.filter((item) => item.state === 'queued' && isDeliveryUncertain(item)).map((item) => item.uncertainIn ?? null))],
    };
}

/** A suggested edit in delivered text: its base, then its line changes or, for edits saved before suggestions, its text. */
function editLines(session, item) {
    const { section } = item;
    const current = session.sections?.[section.id];
    const lines = [];
    if (typeof section.diff === 'string') {
        const changed = current && current.revision !== section.revision ? '; the section has changed since' : '';
        lines.push(`   Made against revision ${section.revision} of the section${changed}. Change these lines:`, '   ~~~diff');
        const cut = section.diff.lastIndexOf('\n', EDIT_EXCERPT_MAX);
        const shown = section.diff.length > EDIT_EXCERPT_MAX ? section.diff.slice(0, cut > 0 ? cut : EDIT_EXCERPT_MAX) : section.diff;
        lines.push(...indent(shown), '   ~~~');
        if (shown.length < section.diff.length || section.diffTruncated) {
            lines.push(`   (The change continues. get_state with detail "full" returns feedback item ${item.id} with the whole suggested text in section.markdown.)`);
        }
        return lines;
    }
    lines.push("   The user's version of the section:", '   ~~~markdown', ...indent(section.markdown ?? ''), '   ~~~');
    if (section.truncated) {
        lines.push(`   (First ${EDIT_EXCERPT_MAX} characters.)`);
    }
    return lines;
}

function describeTarget(session, target) {
    const found = findItem(session, target.id);
    const title = found?.item?.title ?? found?.item?.text ?? '';
    const phase = target.phase ? PHASE_LABELS[target.phase] : null;
    const name = title ? `${target.id} "${title.length > 80 ? `${title.slice(0, 79)}...` : title}"` : target.id;
    const where = phase ? `${name} (${phase})` : name;
    return target.part ? `${where}, ${target.part}` : where;
}

/**
 * Records the agent's read-back for a sent item, or applies it directly.
 *
 * @param {any} session
 * @param {{ feedbackId: string, text?: string, effect?: string, applied?: boolean }} input
 * @param {string} now
 */
export function recordInterpretation(session, input, now) {
    if (!input || typeof input !== 'object') {
        fail('invalid_input', 'Interpretation input must be an object.');
    }
    // A read-back applies the item unless the agent says it has not made the change yet.
    if (input.applied !== false) {
        const interpreted = input.text ? transitionFeedback(session, input.feedbackId, 'interpreted', { by: 'agent', interpretation: { text: input.text, effect: input.effect } }, now).session : session;
        return transitionFeedback(interpreted, input.feedbackId, 'applied', { by: 'agent' }, now);
    }
    return transitionFeedback(session, input.feedbackId, 'interpreted', { by: 'agent', interpretation: { text: input.text, effect: input.effect } }, now);
}

/**
 * Records the user's suggested edit to one section. The section keeps its text: the
 * suggestion is a pending feedback item, one per section, holding the suggested Markdown
 * and its line changes against the revision the user saw, until the agent applies it.
 * Suggesting the current text withdraws a pending suggestion.
 *
 * @param {any} session
 * @param {{ sectionId: string, markdown: string, baseRevision: number }} input
 * @param {string} now
 * @returns {{ session: any, result: { conflict: boolean, section?: any, feedbackId?: string, withdrawn?: string, unchanged?: boolean } }}
 */
export function suggestEdit(session, input, now) {
    const sectionId = requireSection(session, input?.sectionId);
    const markdown = text(input?.markdown, 'markdown', { max: LIMITS.markdown, allowEmpty: true });
    if (!Number.isInteger(input?.baseRevision) || input.baseRevision < 0) {
        fail('invalid_input', 'baseRevision must be a non-negative integer.');
    }
    const current = session.sections[sectionId];
    if (current.revision !== input.baseRevision) {
        return { session, result: { conflict: true, section: clone(current) } };
    }
    const pending = pendingSuggestion(session, sectionId);
    if (pending && isClaimed(pending, now)) {
        fail('invalid_state', 'This suggestion is being sent. Change it after it reaches the agent.');
    }
    if (current.markdown === markdown) {
        if (!pending) {
            return { session, result: { conflict: false, unchanged: true } };
        }
        const withdrawn = transitionFeedback(session, pending.id, 'dismissed', { by: 'user' }, now);
        return { session: withdrawn.session, result: { conflict: false, withdrawn: pending.id } };
    }
    const diff = unifiedDiff(current.markdown, markdown);
    const cut = diff.text.length > SUGGESTION_DIFF_MAX ? diff.text.lastIndexOf('\n', SUGGESTION_DIFF_MAX) : -1;
    const suggestion = {
        id: sectionId,
        title: current.title,
        revision: current.revision,
        markdown,
        diff: diff.text.length > SUGGESTION_DIFF_MAX ? diff.text.slice(0, cut > 0 ? cut : SUGGESTION_DIFF_MAX) : diff.text,
        diffTruncated: diff.text.length > SUGGESTION_DIFF_MAX,
        added: diff.added,
        removed: diff.removed,
    };
    const summary = `Suggested edit to "${current.title}": ${diff.added} ${diff.added === 1 ? 'line' : 'lines'} added, ${diff.removed} removed.`;
    return mutate(session, now, (draft) => {
        let item = pending ? byId(draft.feedback, pending.id) : null;
        if (item) {
            item.section = suggestion;
            item.text = summary;
            item.updatedAt = now;
        } else {
            capFeedback(draft);
            item = {
                id: nextId(draft.feedback, 'FB'),
                kind: 'edit',
                state: 'queued',
                target: { id: sectionId, type: 'section', phase: current.doc },
                text: summary,
                section: suggestion,
                createdAt: now,
                updatedAt: now,
                history: [],
            };
            pushHistory(item, 'queued', 'user', now);
            draft.feedback.push(item);
        }
        return { conflict: false, feedbackId: item.id };
    });
}

/** The section's suggestion that has not been sent, if any. */
export function pendingSuggestion(session, sectionId) {
    return session.feedback.find((item) => item.kind === 'edit' && item.state === 'queued' && item.target?.id === sectionId) ?? null;
}

/**
 * Agent edit of a section, such as applying a suggestion on the sample. Bumps the
 * revision, so an open editor sees a conflict and older suggestions show the change.
 *
 * @param {any} session
 * @param {{ sectionId: string, markdown: string, title?: string }} input
 * @param {string} now
 */
export function agentEditSection(session, input, now) {
    const sectionId = sectionKey(input?.sectionId);
    const markdown = text(input?.markdown, 'markdown', { max: LIMITS.markdown, allowEmpty: true });
    const title = text(input?.title, 'title', { max: LIMITS.title, optional: true });
    return mutate(session, now, (draft) => {
        const section = draft.sections[sectionId];
        section.markdown = markdown;
        if (title) {
            section.title = title;
        }
        section.revision += 1;
        section.editedBy = 'agent';
        section.updatedAt = now;
        return clone(section);
    });
}

function sectionKey(value) {
    if (typeof value !== 'string' || !SECTION_ID_RE.test(value)) {
        fail('invalid_input', 'sectionId must be a section ID such as research-summary.');
    }
    return value;
}

/** Ensures a section ID exists before an edit. */
export function requireSection(session, sectionId) {
    const key = sectionKey(sectionId);
    if (!own(session.sections, key)) {
        fail('not_found', `No section ${key} exists.`);
    }
    return key;
}

/**
 * Creates or updates a decision. `owner: user` asks for input; `owner: agent` records an
 * agent decision the user may override.
 *
 * @param {any} session
 * @param {any} input
 * @param {string} now
 */
export function upsertDecision(session, input, now) {
    if (!input || typeof input !== 'object') {
        fail('invalid_input', 'Decision input must be an object.');
    }
    const existing = input.id !== undefined ? byId(session.decisions, identifier(input.id, 'id')) : undefined;
    const owner = input.owner !== undefined ? oneOf(input.owner, ['user', 'agent'], 'owner') : existing?.owner ?? fail('invalid_input', 'owner is required for a new decision.');
    const phase = input.phase !== undefined ? oneOf(input.phase, PHASES, 'phase') : existing?.phase ?? session.session.activePhase;
    const title = text(input.title, 'title', { max: LIMITS.title, optional: Boolean(existing) }) ?? existing.title;
    const question = text(input.question, 'question', { optional: Boolean(existing) || owner === 'agent' }) ?? existing?.question ?? '';
    const context = text(input.context, 'context', { optional: true }) ?? existing?.context ?? '';
    const impact = text(input.impact, 'impact', { max: LIMITS.title * 2, optional: true }) ?? existing?.impact ?? '';
    const rationale = text(input.rationale, 'rationale', { optional: true }) ?? existing?.rationale ?? '';
    let options = existing?.options ?? [];
    if (input.options !== undefined) {
        if (!Array.isArray(input.options) || input.options.length < 1 || input.options.length > 6) {
            fail('invalid_input', 'options must list 1 to 6 choices.');
        }
        options = input.options.map((option, index) => ({
            id: option?.id !== undefined ? identifier(option.id, `options[${index}].id`) : String.fromCharCode(97 + index),
            label: text(option?.label, `options[${index}].label`, { max: LIMITS.title }),
            consequence: text(option?.consequence, `options[${index}].consequence`, { optional: true }) ?? '',
            recommended: option?.recommended === true,
            why: text(option?.why, `options[${index}].why`, { optional: true }) ?? '',
        }));
    }
    if (options.length === 0) {
        fail('invalid_input', 'A decision needs at least one option.');
    }
    const chosen = input.chosen !== undefined ? identifier(input.chosen, 'chosen') : existing?.chosen;
    if (chosen !== undefined && !byId(options, chosen)) {
        fail('not_found', `chosen ${chosen} is not one of the options.`);
    }
    if (owner === 'agent' && chosen === undefined) {
        fail('invalid_input', 'An agent decision must name the chosen option.');
    }
    const evidence = input.evidence !== undefined ? idList(input.evidence, 'evidence') : existing?.evidence ?? [];
    const anchor = input.anchor !== undefined ? anchorFor(session, input.anchor) : existing?.anchor ?? null;
    return mutate(session, now, (draft) => {
        let decision = existing ? byId(draft.decisions, existing.id) : undefined;
        if (!decision) {
            decision = { id: input.id ?? nextPlainId(draft.decisions, 'D'), createdAt: now };
            draft.decisions.push(decision);
        }
        Object.assign(decision, { phase, owner, title, question, context, impact, rationale, options, evidence, anchor, updatedAt: now });
        if (chosen !== undefined) {
            decision.chosen = chosen;
        }
        decision.status = owner === 'agent' ? 'decided' : decision.status === 'answered' || decision.status === 'resolved' ? decision.status : 'needs-input';
        if (input.status !== undefined) {
            decision.status = oneOf(input.status, DECISION_STATUSES, 'status');
        }
        return decision;
    });
}

function idList(value, field) {
    if (!Array.isArray(value) || value.length > 40) {
        fail('invalid_input', `${field} must be a list of up to 40 IDs.`);
    }
    return value.map((id, index) => identifier(id, `${field}[${index}]`));
}

function anchorFor(session, input) {
    if (input === null) {
        return null;
    }
    const rowId = identifier(input?.rowId, 'anchor.rowId');
    if (!findItem(session, rowId)) {
        fail('not_found', `No row ${rowId} exists.`);
    }
    return { phase: phaseOf(session, rowId), rowId };
}

/**
 * Updates session-level state.
 *
 * @param {any} session
 * @param {{ activePhase?: string, status?: string, sessionStatus?: string, mode?: string, nextAction?: string, phaseStatus?: Record<string, string> }} patch
 * @param {string} now
 */
export function updateSession(session, patch, now) {
    if (!patch || typeof patch !== 'object') {
        fail('invalid_input', 'Session patch must be an object.');
    }
    const next = {};
    if (patch.activePhase !== undefined) next.activePhase = oneOf(patch.activePhase, PHASES, 'activePhase');
    if (patch.status !== undefined) next.status = oneOf(patch.status, ['active', 'blocked', 'completed'], 'status');
    if (patch.sessionStatus !== undefined) next.sessionStatus = oneOf(patch.sessionStatus, ['running', 'stopped'], 'sessionStatus');
    if (patch.mode !== undefined) next.mode = oneOf(patch.mode, ['automatic', 'manual'], 'mode');
    if (patch.nextAction !== undefined) next.nextAction = text(patch.nextAction, 'nextAction', { max: LIMITS.title * 2 });
    const phaseStatus = {};
    if (patch.phaseStatus !== undefined) {
        if (!patch.phaseStatus || typeof patch.phaseStatus !== 'object') {
            fail('invalid_input', 'phaseStatus must map phases to statuses.');
        }
        for (const [phase, status] of Object.entries(patch.phaseStatus)) {
            phaseStatus[oneOf(phase, PHASES, 'phaseStatus key')] = oneOf(status, PHASE_STATUSES, `phaseStatus.${phase}`);
        }
    }
    return mutate(session, now, (draft) => {
        Object.assign(draft.session, next);
        for (const [phase, status] of Object.entries(phaseStatus)) {
            draft.phases[phase].status = status;
        }
        if (next.activePhase) {
            draft.phases[next.activePhase].status = phaseStatus[next.activePhase] ?? 'active';
        }
        return draft.session;
    });
}

/**
 * Updates a plan task's status and optional guidance note.
 *
 * @param {any} session
 * @param {{ taskId: string, status?: string, note?: string, decisionId?: string | null }} input
 * @param {string} now
 */
export function updateTask(session, input, now) {
    const taskId = identifier(input?.taskId, 'taskId');
    const found = findItem(session, taskId);
    if (!found || found.type !== 'task') {
        fail('not_found', `No task ${taskId} exists.`);
    }
    const status = input.status !== undefined ? oneOf(input.status, TASK_STATUSES, 'status') : undefined;
    const note = text(input.note, 'note', { optional: true });
    const decisionId = input.decisionId === null ? null : input.decisionId !== undefined ? identifier(input.decisionId, 'decisionId') : undefined;
    return mutate(session, now, (draft) => {
        const task = findItem(draft, taskId).item;
        if (status) {
            task.status = status;
            if (status === 'in-progress') {
                draft.implementation.current = { taskId, startedAt: now };
            } else if (draft.implementation.current?.taskId === taskId) {
                draft.implementation.current = null;
            }
        }
        if (note) {
            task.guidance = [...(task.guidance ?? []), note];
        }
        if (decisionId !== undefined) {
            if (decisionId === null) {
                delete task.decisionId;
            } else {
                task.decisionId = decisionId;
            }
        }
        const phase = draft.plan.phases.find((candidate) => candidate.tasks.some((t) => t.id === taskId));
        if (phase) {
            phase.status = phase.tasks.every((t) => t.status === 'done') ? 'done' : phase.tasks.some((t) => t.status !== 'todo') ? 'in-progress' : 'todo';
        }
        return task;
    });
}

function fileList(value) {
    if (!Array.isArray(value) || value.length > 60) {
        fail('invalid_input', 'files must be a list of up to 60 files.');
    }
    return value.map((file, index) => ({
        path: text(file?.path, `files[${index}].path`, { max: 400 }),
        kind: oneOf(file?.kind, ['added', 'modified', 'deleted', 'renamed'], `files[${index}].kind`),
        additions: Number.isInteger(file?.additions) && file.additions >= 0 ? file.additions : 0,
        deletions: Number.isInteger(file?.deletions) && file.deletions >= 0 ? file.deletions : 0,
        diff: text(file?.diff, `files[${index}].diff`, { max: LIMITS.markdown, optional: true, allowEmpty: true }) ?? '',
    }));
}

function validationList(value) {
    if (value === undefined) {
        return [];
    }
    if (!Array.isArray(value) || value.length > 40) {
        fail('invalid_input', 'validation must be a list of up to 40 checks.');
    }
    return value.map((check, index) => ({
        check: text(check?.check, `validation[${index}].check`, { max: LIMITS.title }),
        status: oneOf(check?.status, VALIDATION_STATUSES, `validation[${index}].status`),
        summary: text(check?.summary, `validation[${index}].summary`, { optional: true }) ?? '',
    }));
}

/** Records a completed-work entry tied to a plan task. */
export function recordChange(session, input, now) {
    const taskId = identifier(input?.taskId, 'taskId');
    if (findItem(session, taskId)?.type !== 'task') {
        fail('not_found', `No task ${taskId} exists.`);
    }
    const entry = {
        taskId,
        title: text(input.title, 'title', { max: LIMITS.title }),
        behavior: text(input.behavior, 'behavior'),
        files: fileList(input.files ?? []),
        validation: validationList(input.validation),
    };
    return mutate(session, now, (draft) => {
        const change = { id: nextId(draft.implementation.changes, 'CH'), ...entry, at: now };
        draft.implementation.changes.push(change);
        return change;
    });
}

/** Records an implementation discovery, optionally with a plan update. */
export function recordDiscovery(session, input, now) {
    const entry = {
        kind: oneOf(input?.kind, DISCOVERY_KINDS, 'kind'),
        title: text(input?.title, 'title', { max: LIMITS.title }),
        detail: text(input?.detail, 'detail'),
        taskId: input?.taskId !== undefined ? identifier(input.taskId, 'taskId') : null,
        decisionId: input?.decisionId !== undefined ? identifier(input.decisionId, 'decisionId') : null,
        planUpdate: null,
    };
    if (input?.planUpdate !== undefined) {
        entry.planUpdate = {
            area: text(input.planUpdate?.area, 'planUpdate.area', { max: LIMITS.title }),
            before: text(input.planUpdate?.before, 'planUpdate.before', { allowEmpty: true }),
            after: text(input.planUpdate?.after, 'planUpdate.after', { allowEmpty: true }),
        };
    }
    return mutate(session, now, (draft) => {
        const discovery = { id: nextId(draft.implementation.discoveries, 'DS'), ...entry, at: now };
        draft.implementation.discoveries.push(discovery);
        return discovery;
    });
}

/** Appends an activity line, shown on the agent's task card and in its preview, keeping the newest entries. */
export function recordActivity(session, input, now) {
    const line = {
        text: text(input?.text, 'text', { max: LIMITS.title * 2 }),
        kind: input?.kind !== undefined ? oneOf(input.kind, ['read', 'edit', 'run', 'test', 'think', 'note'], 'kind') : 'note',
        at: now,
    };
    return mutate(session, now, (draft) => {
        draft.implementation.activity.push(line);
        if (draft.implementation.activity.length > LIMITS.activity) {
            draft.implementation.activity.splice(0, draft.implementation.activity.length - LIMITS.activity);
        }
        return line;
    });
}

/** Creates or updates a review finding and its decision state. */
export function updateFinding(session, input, now) {
    const id = identifier(input?.id, 'id');
    const existing = byId(session.review.findings, id);
    const fields = {};
    if (input.severity !== undefined || !existing) fields.severity = oneOf(input.severity, SEVERITIES, 'severity');
    for (const key of ['title', 'summary', 'expected', 'observed', 'impact', 'resolution']) {
        if (input[key] !== undefined || (!existing && key === 'title')) {
            fields[key] = text(input[key], key, { max: key === 'title' ? LIMITS.title : LIMITS.text });
        }
    }
    if (input.route !== undefined) fields.route = oneOf(input.route, FINDING_ROUTES, 'route');
    if (input.decision !== undefined) fields.decision = oneOf(input.decision, ['proposed', 'accepted', 'rejected', 'deferred', 'resolved'], 'decision');
    if (input.related !== undefined) fields.related = idList(input.related, 'related');
    return mutate(session, now, (draft) => {
        let finding = byId(draft.review.findings, id);
        if (!finding) {
            finding = { id, kind: /^RF-\d{3}$/.test(id) ? 'refinement' : 'acceptance', summary: '', expected: '', observed: '', impact: '', resolution: '', route: 'implement', decision: 'proposed', related: [] };
            draft.review.findings.push(finding);
        }
        Object.assign(finding, fields, { updatedAt: now });
        if (fields.decision) {
            const eventPrefix = /^RF-\d{3}$/.test(id) ? 'FD' : 'RD';
            draft.review.history.push({ id: nextId(draft.review.history, eventPrefix), subject: id, status: fields.decision, owner: 'agent', rationale: text(input.rationale, 'rationale', { optional: true }) ?? '', at: now });
        }
        return finding;
    });
}

/** Creates or updates a research lane (a research subagent run the agent is tracking). */
export function trackResearchLane(session, input, now) {
    const status = oneOf(input?.status, ['queued', 'running', 'done', 'cancelled'], 'status');
    const existing = input?.id !== undefined ? byId(session.research.lanes, identifier(input.id, 'id')) : undefined;
    const question = text(input?.question, 'question', { optional: Boolean(existing) }) ?? existing?.question;
    const summary = text(input?.summary, 'summary', { optional: true });
    const origin = input?.origin !== undefined ? identifier(input.origin, 'origin') : existing?.origin ?? null;
    const findingId = input?.findingId !== undefined ? identifier(input.findingId, 'findingId') : existing?.findingId ?? null;
    const effort = input?.effort !== undefined ? oneOf(input.effort, ['low', 'medium', 'high', 'xhigh', 'max'], 'effort') : existing?.effort ?? 'max';
    return mutate(session, now, (draft) => {
        let lane = existing ? byId(draft.research.lanes, existing.id) : undefined;
        if (!lane) {
            lane = { id: input?.id ?? nextPlainId(draft.research.lanes, 'L'), createdAt: now };
            draft.research.lanes.push(lane);
        }
        Object.assign(lane, { question, status, origin, findingId, effort, updatedAt: now });
        if (summary !== undefined) {
            lane.summary = summary;
        }
        return lane;
    });
}

/**
 * Updates one optional skill entry, honoring user/canvas overrides so agent updates cannot
 * overwrite explicit user/canvas "requested" or "disabled" decisions.
 *
 * @param {any} session
 * @param {{ skill: string, status: string, decidedBy?: string, reason?: string | null }} input
 * @param {string} now
 */
export function setOptionalSkill(session, input, now) {
    if (!input || typeof input !== 'object') {
        fail('invalid_input', 'Optional skill input must be an object.');
    }
    const skill = oneOf(input.skill, OPTIONAL_SKILLS, 'skill');
    const status = oneOf(input.status, OPTIONAL_SKILL_STATUSES, 'status');
    const decidedBy = input.decidedBy === undefined ? 'agent' : oneOf(input.decidedBy, OPTIONAL_SKILL_DECIDED_BY, 'decidedBy');
    const current = normalizeOptionalSkills(session.optionalSkills)[skill];
    const reason = input.reason === undefined
        ? current.reason
        : input.reason === null ? null : text(input.reason, 'reason', { max: LIMITS.title * 2, optional: true }) ?? null;
    const userLocked = (current.decidedBy === 'user' || current.decidedBy === 'canvas') && (current.status === 'requested' || current.status === 'disabled' || current.status === 'skipped');
    if (decidedBy === 'agent' && userLocked) {
        const progressesRequest = current.status === 'requested' && (status === 'running' || status === 'completed');
        if (!progressesRequest) {
            fail('invalid_state', `optional_skills.${skill} is ${current.status} by ${current.decidedBy} and cannot be overwritten by the agent.`);
        }
    }
    return mutate(session, now, (draft) => {
        draft.optionalSkills = normalizeOptionalSkills(draft.optionalSkills);
        draft.optionalSkills[skill] = { status, decidedBy, reason };
        return clone(draft.optionalSkills[skill]);
    });
}

/**
 * Updates one phase's execution plan (session/coordinator target, subagent mode, model, or note).
 *
 * @param {any} session
 * @param {{ phase: string, target?: string, subagents?: string, model?: string | null, note?: string | null }} input
 * @param {string} now
 */
export function setExecutionPlan(session, input, now) {
    if (!input || typeof input !== 'object') {
        fail('invalid_input', 'Execution plan input must be an object.');
    }
    const phase = oneOf(input.phase, PHASES, 'phase');
    const current = normalizeExecutionPlan(session.executionPlan)[phase];
    const target = input.target === undefined ? current.target : oneOf(input.target, EXECUTION_TARGETS, 'target');
    const subagents = input.subagents === undefined ? current.subagents : oneOf(input.subagents, EXECUTION_SUBAGENTS, 'subagents');
    const model = input.model === undefined
        ? current.model
        : input.model === null ? null : text(input.model, 'model', { max: 120, optional: true }) ?? null;
    const note = input.note === undefined
        ? current.note
        : input.note === null ? null : text(input.note, 'note', { max: LIMITS.title * 2, optional: true }) ?? null;
    return mutate(session, now, (draft) => {
        draft.executionPlan = normalizeExecutionPlan(draft.executionPlan);
        draft.executionPlan[phase] = { target, subagents, model, note };
        return clone(draft.executionPlan[phase]);
    });
}

/**
 * Derives what the UI renders beyond raw data: needs-you and agent-decided lists,
 * feedback grouped by state, pending optional-skill controls, pending workflow preferences,
 * per-phase counts, progress, and the trace index.
 *
 * @param {any} session
 */
export function deriveView(session) {
    const needsYou = session.decisions
        .filter((decision) => decision.owner === 'user' && decision.status === 'needs-input')
        .map((decision) => ({ id: decision.id, phase: decision.phase, title: decision.title, anchor: decision.anchor }));
    const decidedByAgent = session.decisions
        .filter((decision) => decision.owner === 'agent' && (decision.status === 'decided' || decision.status === 'override-pending'))
        .map((decision) => ({ id: decision.id, phase: decision.phase, title: decision.title, status: decision.status }));
    // Read-backs need no confirmation; they are listed so the page can announce new ones.
    const readBacks = session.feedback.filter((item) => (item.state === 'interpreted' || item.state === 'applied') && item.interpretation).map((item) => item.id);
    const feedbackByState = Object.fromEntries(FEEDBACK_STATES.map((state) => [state, session.feedback.filter((item) => item.state === state).map((item) => item.id)]));
    const pendingSkillControls = {};
    const pendingWorkflowPrefs = {};
    const pendingSaveInstructions = {};
    const planNow = normalizeExecutionPlan(session.executionPlan);
    for (const item of session.feedback) {
        if (!['queued', 'sent', 'interpreted'].includes(item.state)) continue;
        if (isDeliveryUncertain(item)) continue;
        if (item.kind === 'skill-control' && item.skill && OPTIONAL_SKILLS.includes(item.skill)) {
            const desiredStatus = item.desiredStatus ?? (item.action === 'request' ? 'requested' : item.action === 'skip' ? 'skipped' : 'disabled');
            const currentStatus = session.optionalSkills?.[item.skill]?.status;
            // Once the file/state already reflects a sent directive, clear the overlay so live status and controls show.
            const satisfied = (item.state === 'sent' || item.state === 'interpreted')
                && (currentStatus === desiredStatus || (item.action === 'request' && (currentStatus === 'running' || currentStatus === 'completed')));
            if (satisfied) continue;
            pendingSkillControls[item.skill] = {
                id: item.id,
                action: item.action,
                desiredStatus,
                state: item.state,
                text: item.text ?? '',
                queuedForAgent: Boolean(item.queuedForAgentAt),
                deliveringSince: item.deliveringSince ?? null,
                handoff: Boolean(item.handoff),
            };
        } else if (item.kind === 'workflow-pref' && item.phase && PHASES.includes(item.phase)) {
            const current = planNow[item.phase];
            const satisfied = (item.state === 'sent' || item.state === 'interpreted')
                && (item.executionTarget === undefined || current.target === item.executionTarget)
                && (item.subagents === undefined || current.subagents === item.subagents)
                && (item.model === undefined || current.model === item.model)
                && (item.note === undefined || current.note === item.note);
            if (satisfied) continue;
            pendingWorkflowPrefs[item.phase] = {
                id: item.id,
                phase: item.phase,
                target: item.executionTarget,
                subagents: item.subagents,
                model: item.model,
                note: item.note,
                state: item.state,
                text: item.text ?? '',
                queuedForAgent: Boolean(item.queuedForAgentAt),
                deliveringSince: item.deliveringSince ?? null,
                handoff: Boolean(item.handoff),
            };
        } else if (item.kind === 'save-instructions' && item.destination && SAVE_DESTINATIONS.includes(item.destination)) {
            pendingSaveInstructions[item.destination] = {
                id: item.id,
                destination: item.destination,
                summary: item.summary ?? '',
                items: item.items ?? [],
                state: item.state,
                queuedForAgent: Boolean(item.queuedForAgentAt),
                deliveringSince: item.deliveringSince ?? null,
                handoff: Boolean(item.handoff),
            };
        }
    }
    const needsYouByPhase = Object.fromEntries(PHASES.map((phase) => [phase, 0]));
    for (const item of needsYou) {
        needsYouByPhase[item.phase] = (needsYouByPhase[item.phase] ?? 0) + 1;
    }
    const tasks = (session.plan.phases ?? []).flatMap((phase) => phase.tasks ?? []);
    const progress = { done: tasks.filter((task) => task.status === 'done').length, total: tasks.length };
    return {
        needsYou,
        decidedByAgent,
        readBacks,
        feedbackByState,
        pendingSkillControls,
        pendingWorkflowPrefs,
        pendingSaveInstructions,
        needsYouByPhase,
        attentionCount: needsYou.length,
        progress,
        traces: buildTraces(session),
    };
}

// Rows whose anchored decision follows from them, and task rows a decision shapes.
const DECISION_SOURCE_ROW_RE = /^(?:Q\d{1,3}|F\d{1,3}|DS-\d{3}|(?:RV|RF)-\d{3})$/;
const TASK_ROW_RE = /^P\d{2}-T\d{2}$/;

/**
 * Reference pairs read from the session's own fields: question to finding; a research finding
 * or decision to each plan task that cites it in its Requirements, ahead of the task's other
 * links, so a change's trace runs back through its task to the research; a decision's
 * anchor (a question, finding, discovery, or review finding row leads to the decision, and
 * the decision leads to an anchored task); the decision a task waits on; task to change
 * and discovery, changes first because they are a task's main outcome; discovery to its
 * decision; and change to review finding (related). Decision evidence cites sources, not
 * trace items, so it adds no pairs.
 *
 * @param {any} session
 * @returns {[string, string][]}
 */
export function referenceLinks(session) {
    const pairs = [];
    for (const question of session.research?.questions ?? []) {
        for (const finding of question.findings ?? []) pairs.push([question.id, finding]);
    }
    const researchIds = new Set([...(session.research?.findings ?? []).map((finding) => finding.id), ...(session.decisions ?? []).filter((decision) => decision.phase === 'research').map((decision) => decision.id)]);
    for (const phase of session.plan?.phases ?? []) {
        for (const task of phase.tasks) {
            for (const id of task.research ?? []) if (researchIds.has(id)) pairs.push([id, task.id]);
        }
    }
    for (const decision of session.decisions ?? []) {
        const row = decision.anchor?.rowId;
        if (row && DECISION_SOURCE_ROW_RE.test(row)) pairs.push([row, decision.id]);
        else if (row && TASK_ROW_RE.test(row)) pairs.push([decision.id, row]);
    }
    for (const phase of session.plan?.phases ?? []) {
        for (const task of phase.tasks) {
            if (task.decisionId) pairs.push([task.decisionId, task.id]);
        }
    }
    for (const change of session.implementation?.changes ?? []) {
        if (change.taskId) pairs.push([change.taskId, change.id]);
    }
    for (const discovery of session.implementation?.discoveries ?? []) {
        if (discovery.taskId) pairs.push([discovery.taskId, discovery.id]);
        if (discovery.decisionId) pairs.push([discovery.id, discovery.decisionId]);
    }
    for (const finding of session.review?.findings ?? []) {
        for (const related of finding.related ?? []) {
            if (/^CH-\d{3}$/.test(related)) pairs.push([related, finding.id]);
        }
    }
    return pairs;
}

/**
 * Builds a linear trace for every linked ID: walk back along first links to the earliest
 * ancestor, then forward along the child with the longest path onward, so a strip shows the
 * fullest lineage. Pairs come from reference fields, plus explicit `links` for connections no
 * field records; explicit pairs come first, so they win ties. Work the agent records joins its
 * task's trace through those fields.
 */
export function buildTraces(session) {
    const forward = new Map();
    const backward = new Map();
    const known = new Set();
    for (const link of [...(session.links ?? []), ...referenceLinks(session)]) {
        if (!Array.isArray(link) || link.length !== 2) {
            continue;
        }
        const [from, to] = link;
        if (known.has(`${from}>${to}`)) {
            continue;
        }
        known.add(`${from}>${to}`);
        if (!forward.has(from)) forward.set(from, []);
        if (!backward.has(to)) backward.set(to, []);
        forward.get(from).push(to);
        backward.get(to).push(from);
    }
    const depth = new Map();
    const depthOf = (id, visiting = new Set()) => {
        if (depth.has(id)) return depth.get(id);
        if (visiting.has(id)) return 0;
        visiting.add(id);
        let best = 0;
        for (const next of forward.get(id) ?? []) best = Math.max(best, 1 + depthOf(next, visiting));
        visiting.delete(id);
        depth.set(id, best);
        return best;
    };
    const traces = {};
    const ids = new Set([...forward.keys(), ...backward.keys()]);
    for (const id of ids) {
        const chain = [id];
        const seen = new Set(chain);
        let cursor = id;
        while (backward.has(cursor)) {
            const previous = backward.get(cursor)[0];
            if (seen.has(previous)) break;
            chain.unshift(previous);
            seen.add(previous);
            cursor = previous;
        }
        cursor = id;
        for (;;) {
            const options = (forward.get(cursor) ?? []).filter((candidate) => !seen.has(candidate));
            if (options.length === 0) break;
            const next = options.reduce((best, candidate) => (depthOf(candidate) > depthOf(best) ? candidate : best));
            chain.push(next);
            seen.add(next);
            cursor = next;
        }
        traces[id] = chain;
    }
    return traces;
}
