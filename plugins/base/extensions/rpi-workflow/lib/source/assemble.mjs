// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { createHash } from 'node:crypto';

import { parseFlowchart } from '../../ui/flowchart.mjs';
import {
    defaultOptionalSkills,
    normalizeExecutionMetadata,
    normalizeExecutionPlan,
    OPTIONAL_SKILLS,
    PHASES,
    SESSION_FORMAT,
    SESSION_VERSION,
    validateSession,
} from '../model.mjs';
import { idsIn, inlineMarkdown, labelKey, linksIn, listItems, plainText } from './markdown.mjs';
import { sourceLocations } from './locations.mjs';
import { stateDecision } from './parse.mjs';

/**
 * Builds a canvas session document from one task's parsed RPI artifacts. Every list the
 * views read is present, every status word is mapped into the canvas vocabulary (unknown
 * words map to a neutral value and add a warning), and section IDs use the keys the views
 * render. Times the artifacts do not record stay absent.
 */

const TASK_ID = /^P\d{2}-T\d{2}$/;
const PHASE_NAMES = { research: 'research', plan: 'plan', implement: 'implement', implementation: 'implement', review: 'review', 'follow-up': 'followup', followup: 'followup' };
const PHASE_TITLES = { research: 'Research', plan: 'Plan', implement: 'Changes', review: 'Review', followup: 'Follow-up' };
const pad = (n) => String(n).padStart(3, '0');
const fingerprint = (value) => createHash('sha256').update(typeof value === 'string' ? value : JSON.stringify(value)).digest('hex').slice(0, 24);
const NONE_RE = /^(?:none|none yet|not applicable|n\/a)\.?$/i;
const UUID_IN_TEXT = /\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/i;
/** Decisions that record how a phase's work was done. They describe the work's current documents only. */
const DISPOSITION_NAMES = Object.freeze(['Research disposition', 'Plan disposition']);

/** Canvas phase key for a state's phase name, or null. */
export const phaseKey = (value) => PHASE_NAMES[labelKey(value)] ?? null;

/** The earliest-mentioned state wins, so "Evidence-backed for X; partially supported for Y" reads as evidence-backed. */
export function evidenceStateOf(text) {
    const value = String(text ?? '').toLowerCase();
    const candidates = [
        ['evidence-backed', /evidence[- ]backed/],
        ['partially-supported', /partial/],
        ['hypothesis', /hypothes|conjectur/],
        ['weakened', /weaken|disprov/],
        ['unresolved', /unresolved/],
    ].map(([state, re]) => [state, value.search(re)]).filter(([, at]) => at >= 0).sort((a, b) => a[1] - b[1]);
    return candidates[0]?.[0] ?? null;
}

export function confidenceOf(text) {
    const match = /^(very high|medium-high|medium-low|high|medium|low)\b/i.exec(plainText(text));
    return match ? match[1].toLowerCase() : null;
}

export function questionStatusOf(text) {
    const value = labelKey(text);
    if (value.startsWith('answered')) return 'answered';
    if (value.startsWith('blocked')) return 'blocked';
    return 'open';
}

export function alternativeOf(text) {
    return /^(selected|rejected|deferred|viable)/i.exec(labelKey(text))?.[1].toLowerCase() ?? 'viable';
}

export function priorityOf(text) {
    const value = labelKey(text);
    if (/^(h|high|critical)\b/.test(value)) return 'H';
    if (/^(l|low)\b/.test(value)) return 'L';
    return 'M';
}

/** Validation status, or null when the text names none. */
export function validationOf(text) {
    const value = labelKey(text);
    if (/^pass|^ok\b|^succeeded/.test(value)) return 'passed';
    if (/fail/.test(value)) return 'failed';
    if (/^skip/.test(value)) return 'skipped';
    if (/unavailable|not run|n\/a|blocked/.test(value)) return 'unavailable';
    return null;
}

export function severityOf(text) {
    const value = labelKey(text);
    return ['critical', 'high', 'medium', 'low'].includes(value) ? value : 'low';
}

export function routeOf(text) {
    const value = labelKey(text);
    if (value.includes('implement')) return 'implement';
    if (value.includes('plan')) return 'plan';
    if (value.includes('research')) return 'research';
    if (value.includes('follow')) return 'follow-up';
    return 'none';
}

/** Review finding decision for a history status, or null when the status is not one. */
export function findingDecisionOf(text) {
    const value = labelKey(text);
    if (/^accept/.test(value)) return 'accepted';
    if (/^reject/.test(value)) return 'rejected';
    if (/^defer/.test(value)) return 'deferred';
    if (/^(resolv|fixed|closed)/.test(value)) return 'resolved';
    if (/^propos/.test(value)) return 'proposed';
    return null;
}

/** A critique lens's status. `direct`, from records written before lens progress, means finished. */
export function lensStatusOf(text) {
    const value = labelKey(text);
    if (/^(?:queued|pending|not started)$/.test(value)) return 'queued';
    if (/^(?:in[ -]progress|running)$/.test(value)) return 'in progress';
    if (value.startsWith('partial')) return 'partial';
    if (value.startsWith('blocked')) return 'blocked';
    if (/^(?:not produced|missing|empty|failed)/.test(value)) return 'not produced';
    if (/^(?:needs clarification|clarification)/.test(value)) return 'needs clarification';
    if (/^(?:complete|completed|done|finished|direct)$/.test(value)) return 'complete';
    return 'unknown';
}

export function critiqueDispositionOf(text) {
    const value = labelKey(text);
    if (value.startsWith('resolv')) return 'resolved';
    if (value.startsWith('accept')) return 'accepted with risk';
    if (value.startsWith('supersed')) return 'superseded';
    return 'open';
}

export function alignmentOf(text) {
    const value = labelKey(text);
    return ['divergence-confirmed', 'source-gap', 'pending-decision'].find((key) => value.includes(key)) ?? 'clarification';
}

export function readinessOf(text) {
    const value = labelKey(text);
    if (/not ready|blocked|needs clarification/.test(value)) return 'not-ready';
    return /\bready\b/.test(value) ? 'ready' : 'not-ready';
}

/** Status of a decision row: needs the user, decided by the agent, or settled. */
function decisionStatusOf(status, owner) {
    const value = labelKey(status);
    if (/unresolved|input requested|needs input/.test(value) || (owner === 'user' && /propos/.test(value))) return 'needs-input';
    if (/defer/.test(value)) return 'resolved';
    return owner === 'agent' ? 'decided' : 'resolved';
}

const truncate = (text, max) => (text.length > max ? `${text.slice(0, max - 1)}…` : text);

/**
 * The research findings and decisions a task's Requirements cite after the word "research",
 * such as "Research D10: …" or "research F18, D19", in order. Other IDs there are plan IDs.
 *
 * @param {string | undefined} block
 */
export function researchCitations(block) {
    const ids = [];
    const items = listItems(block ?? '');
    for (const item of items.length ? items : [block ?? '']) {
        for (const match of plainText(item).matchAll(/\bresearch\b([^:;\n]*)/gi)) {
            for (const id of idsIn(match[1], /^[FD]\d{1,3}$/)) if (!ids.includes(id)) ids.push(id);
        }
    }
    return ids;
}
const realItems = (block) => listItems(block).filter((item) => !NONE_RE.test(plainText(item)));
const joinedText = (block) => plainText(realItems(block).join(' ')) || plainText(block);

/** Node IDs a Mermaid flowchart declares. */
function nodeIds(source) {
    const ids = new Set();
    for (const line of String(source ?? '').split('\n')) {
        const match = /^\s*([A-Za-z][\w-]*)\s*\[/.exec(line);
        if (match) ids.add(match[1]);
    }
    return ids;
}

/** Nodes a phase highlights: backticked IDs in "Highlighted work", else non-`new` class members in its diagram. */
function highlightedNodes(phase, afterNodes) {
    const named = [...String(phase.highlighted ?? '').matchAll(/`([A-Za-z][\w-]*)`/g)].map((match) => match[1]).filter((id) => afterNodes.has(id));
    if (named.length) return named;
    const classed = [];
    for (const line of String(phase.diagram ?? '').split('\n')) {
        const match = /^\s*class\s+([\w,-]+)\s+([\w-]+)\s*$/.exec(line);
        if (match && match[2] !== 'new') classed.push(...match[1].split(',').filter((id) => afterNodes.has(id)));
    }
    return [...new Set(classed)];
}

const CHANGE_CLASSES = ['new', 'changed', 'removed'];

/**
 * Each phase's parts from the tags in After and Before, After's order first, so a part the plan
 * removes counts for its phase. Null when no part carries a tag, as in plans written with phase
 * diagrams. Warns once about each tag naming a phase the plan lacks and each part marked as a
 * change without a tag.
 *
 * @param {{ phases: { id: string }[], before: string | null, after: string | null }} plan
 * @param {string[]} warnings
 * @returns {Record<string, string[]> | null}
 */
export function taggedPhaseParts(plan, warnings) {
    const known = new Set(plan.phases.map((phase) => phase.id));
    const parts = new Map(plan.phases.map((phase) => [phase.id, []]));
    const problems = new Map();
    let tagged = false;
    for (const [name, source] of [['After', plan.after], ['Before', plan.before]]) {
        let graph = null;
        try {
            graph = source ? parseFlowchart(source) : null;
        } catch {
            continue;
        }
        if (!graph) continue;
        const tags = [...graph.nodes.values(), ...graph.groups].filter((item) => item.tag);
        if (tags.length) tagged = true;
        for (const item of tags) {
            for (const phase of item.tag.phases) {
                if (!known.has(phase)) problems.set(`${item.id}:${phase}`, `Plan: the ${name} diagram tags ${item.id} with ${phase}, which is not a phase in this plan.`);
                else if (graph.nodes.has(item.id) && !parts.get(phase).includes(item.id)) parts.get(phase).push(item.id);
            }
        }
        for (const node of graph.nodes.values()) {
            if (!node.tag && CHANGE_CLASSES.some((kind) => node.classes.has(kind))) problems.set(`${node.id}:untagged`, `Plan: the ${name} diagram marks ${node.id} as a change but gives it no tag naming its phases.`);
        }
    }
    if (!tagged) return null;
    warnings.push(...problems.values());
    return Object.fromEntries(parts);
}

function lower(value) {
    return typeof value === 'string' && value.trim() ? value.trim().toLowerCase() : null;
}

/**
 * Lineage status for a task state: completed, running, or stopped.
 *
 * @param {{ status: string | null, sessionStatus: string | null }} state
 */
/** The first http or https address in text, without trailing punctuation such as `;` or an unmatched `)`. */
export function bareUrl(text) {
    const match = /https?:\/\/[^\s<>\]]{1,2000}/.exec(String(text ?? ''));
    if (!match) return null;
    let url = match[0];
    let open = 0;
    let close = 0;
    for (const ch of url) {
        if (ch === '(') open += 1;
        else if (ch === ')') close += 1;
    }
    for (;;) {
        const last = url.at(-1);
        if (last && '.,;:!?\'"`'.includes(last)) {
            url = url.slice(0, -1);
        } else if (last === ')' && close > open) {
            url = url.slice(0, -1);
            close -= 1;
        } else {
            return url;
        }
    }
}

export function lineageStatusOf(state) {
    if (lower(state.status) === 'completed') return 'completed';
    return lower(state.sessionStatus) === 'running' ? 'running' : 'stopped';
}

/**
 * The session tree stored on the document. Without a reader-built tree, the session holds
 * only this task.
 *
 * @param {{ key: string | null, date: string | null, name: string | null, tasks: any[] } | null} tree
 * @param {ReturnType<typeof import('./parse.mjs').parseState>} state
 * @param {string} statePath
 * @param {string} title
 */
function sessionTree(tree, state, statePath, title) {
    if (tree) {
        return {
            key: tree.key ?? null,
            date: tree.date ?? null,
            name: tree.name ?? state.sessionName ?? null,
            tasks: tree.tasks.map((task) => ({ id: task.id, title: task.title, status: task.status, depth: task.depth, statePath: task.statePath, parent: task.parent, shown: task.shown, continues: task.continues ?? null })),
        };
    }
    return {
        key: null,
        date: null,
        name: state.sessionName ?? null,
        tasks: [{ id: state.taskId, title, status: lineageStatusOf(state), depth: 0, statePath, parent: null, shown: true, continues: null }],
    };
}

/**
 * A state for a document its work did not produce, such as an earlier document of the session.
 * The work's dispositions describe its current documents, so this state keeps none.
 *
 * @param {ReturnType<typeof import('./parse.mjs').parseState>} state
 */
export function withoutDispositions(state) {
    const names = new Set(DISPOSITION_NAMES.map(labelKey));
    return { ...state, decisions: state.decisions.filter((item) => !names.has(labelKey(item.decision))) };
}

/**
 * The Source section of a phase the user or another session provided: where its work came
 * from, then the decision's evidence as recorded. The evidence is state text, so the canvas
 * renders it with the other text of a section, never as HTML.
 *
 * @param {string} subject How the sentence starts, such as `Research`.
 * @param {{ evidence: string } | null} decision The phase's disposition decision.
 * @param {boolean} [withPlan] Research that came with a provided plan, whose evidence starts with `Came with the provided plan`.
 */
function providedSource(subject, decision, withPlan = false) {
    const evidence = (decision?.evidence ?? '').trim();
    const session = UUID_IN_TEXT.exec(evidence)?.[0];
    const sessionFrom = session ? `session ${session.slice(0, 8)}` : null;
    let sentence;
    if (withPlan && /^came with the provided plan/i.test(evidence)) {
        const from = sessionFrom ? `from ${sessionFrom}` : /\buser\b/i.test(evidence) ? 'the user supplied' : '';
        sentence = `${subject} came with the plan${from ? ` ${from}` : ''}.`;
    } else {
        const from = sessionFrom ?? (/\buser\b/i.test(evidence) ? 'the user' : 'the user or another session');
        sentence = `${subject} came from ${from}.`;
    }
    return [sentence, inlineMarkdown(evidence)].filter(Boolean).join('\n\n');
}

/**
 * @typedef {object} AssembleInput
 * @property {string} id Session document ID.
 * @property {ReturnType<typeof import('./parse.mjs').parseState>} state
 * @property {{ research?: any, plan?: any, critique?: any, changes?: any, review?: any, refinement?: any }} artifacts Parsed artifacts whose kind matches their state key.
 * @property {{ key: string, path: string, kind: string | null }[]} [mismatched] State paths whose artifact is another kind, such as reused research.
 * @property {string} statePath Workspace-relative state path.
 * @property {Record<string, { path: string, mtimeMs: number } | undefined>} [files] File facts by state key, plus `state`.
 * @property {{ key: string | null, date: string | null, name: string | null, tasks: import('./tree.mjs').TreeTask[] } | null} [tree] The task's session.
 * @property {{ repository: string | null, branch: string | null } | null} [git]
 * @property {string | null} [root] Absolute workspace root.
 * @property {number} [findingOffset] How many findings the session's earlier research documents hold; this document's findings count on from there.
 * @property {string} now ISO timestamp.
 */

/**
 * Builds a validated canvas session document for one task.
 *
 * @param {AssembleInput} input
 * @returns {{ session: any, warnings: string[] }}
 */
export function assembleSession(input) {
    const { state, artifacts = {}, mismatched = [], files = {}, tree = null, git = null, root = null, now } = input;
    const { research, plan, critique, changes, review, refinement } = artifacts;
    // Findings are numbered in order across the session's research documents.
    const findingOffset = Number.isInteger(input.findingOffset) && input.findingOffset > 0 ? input.findingOffset : 0;
    const taskTitle = plan?.title || changes?.title || review?.title || refinement?.title || research?.title || state.taskId;
    const warnings = [...state.warnings];
    for (const parsed of [research, plan, critique, changes, review, refinement]) {
        if (parsed) warnings.push(...parsed.warnings.map((text) => `${PHASE_TITLES[parsed.kind === 'critique' ? 'plan' : parsed.kind === 'changes' ? 'implement' : parsed.kind === 'refinement' ? 'review' : parsed.kind] ?? parsed.kind}: ${text}`));
    }
    const at = (key) => (files[key]?.mtimeMs ? new Date(files[key].mtimeMs).toISOString() : null);
    const sections = {};
    const addSection = (id, doc, title, markdown, key) => {
        if (typeof markdown === 'string' && markdown.trim()) {
            sections[id] = { id, doc, title, markdown, revision: 1, editedBy: 'agent', updatedAt: at(key) ?? now, sourceHash: fingerprint(markdown) };
        }
    };

    // Research
    const researchDir = typeof files?.research?.path === 'string' ? files.research.path.split('/').slice(0, -1).join('/') : '';
    const evidence = (research?.evidence ?? []).map((row) => {
        const link = linksIn(row.source)[0];
        const url = link?.href ?? bareUrl(row.source);
        const web = row.id.startsWith('W');
        const locations = web ? [] : sourceLocations(row.source, researchDir);
        return {
            id: row.id,
            kind: web ? 'web' : 'code',
            claim: inlineMarkdown(row.claim),
            source: inlineMarkdown(row.source),
            ...(locations.length ? { locations } : {}),
            ...(url && /^https?:\/\//.test(url) ? { url } : {}),
            ...(/^\d{4}-\d{2}-\d{2}/.test(row.retrieved) ? { retrieved: row.retrieved.slice(0, 10) } : {}),
            confidence: lower(row.confidence) ?? 'not recorded',
        };
    });
    const evidenceIds = new Set(evidence.map((item) => item.id));
    if (research) {
        // Citations the evidence log does not list are reported, not dropped silently.
        const missing = new Map();
        const cite = (where, ids) => {
            for (const id of ids ?? []) {
                if (evidenceIds.has(id)) continue;
                if (!missing.has(id)) missing.set(id, new Set());
                missing.get(id).add(where);
            }
        };
        research.findings.forEach((finding, index) => cite(`F${findingOffset + index + 1}`, finding.evidence));
        research.decisions.forEach((row) => cite(row.id, row.evidence));
        research.alternatives.forEach((row) => cite('the alternatives', row.evidence));
        if (missing.size) {
            const listed = [...missing].slice(0, 12).map(([id, where]) => `${id} (${[...where].join(', ')})`);
            const more = missing.size > 12 ? `, and ${missing.size - 12} more` : '';
            warnings.push(`Research: ${missing.size === 1 ? 'A citation points' : `${missing.size} citations point`} at evidence the log does not list: ${listed.join('; ')}${more}.`);
        }
    }
    const findings = (research?.findings ?? []).map((finding, index) => {
        const title = finding.title.replace(/^F\d+\s*[:—–-]\s*/i, '').trim() || finding.title;
        const state = evidenceStateOf(finding.evidenceState);
        if (!state && finding.evidenceState) warnings.push(`Research: finding "${truncate(title, 60)}" has an unrecognized evidence state.`);
        addSection(`finding-f${findingOffset + index + 1}`, 'research', title, finding.body, 'research');
        return { id: `F${findingOffset + index + 1}`, title, state: state ?? 'unresolved', confidence: confidenceOf(finding.confidence), questions: finding.questions, evidence: finding.evidence };
    });
    const researchProvided = lower(stateDecision(state, 'Research disposition')?.status) === 'provided';
    const planProvided = lower(stateDecision(state, 'Plan disposition')?.status) === 'provided';
    const researchReused = !research && !researchProvided && (/reused|satisfied/i.test(stateDecision(state, 'Research disposition')?.status ?? '') || mismatched.some((item) => item.key === 'research'));
    if (research) {
        addSection('research-summary', 'research', 'Summary', research.summary, 'research');
        addSection('research-unknowns', 'research', 'What you may not know', research.unknowns, 'research');
        addSection('research-recommendation', 'research', 'Recommendation', research.recommendation, 'research');
    } else if (researchReused) {
        const reused = mismatched.find((item) => item.key === 'research')?.path ?? state.artifacts.research;
        const note = stateDecision(state, 'Research disposition')?.evidence;
        addSection('research-summary', 'research', 'Summary', [`This task reused existing evidence instead of running new research${reused ? `: \`${reused}\`` : ''}.`, note ? `\n${note}` : ''].join(''), 'research');
    } else if (researchProvided) {
        addSection('research-summary', 'research', 'Summary', 'This task has no research document of its own; its research came with the provided plan. The Source section says where it came from.', 'research');
    }
    if (researchProvided) addSection('research-source', 'research', 'Source', providedSource('Research', stateDecision(state, 'Research disposition'), true), 'state');

    // Plan
    const active = phaseKey(state.activePhase) ?? (review || refinement ? 'review' : changes ? 'implement' : plan ? 'plan' : research ? 'research' : 'plan');
    const running = lower(state.sessionStatus) === 'running';
    const allTasks = (plan?.phases ?? []).flatMap((phase) => phase.tasks);
    const currentTask = active === 'implement' && running ? allTasks.find((task) => !task.checked)?.id ?? null : null;
    const afterNodes = nodeIds(plan?.after);
    const taggedParts = plan?.after ? taggedPhaseParts(plan, warnings) : null;
    // A Before or After diagram the canvas cannot draw shows as source; say which line stopped it.
    for (const [name, source] of [['Before', plan?.before], ['After', plan?.after]]) {
        if (!source) continue;
        try {
            parseFlowchart(source);
        } catch (error) {
            warnings.push(`Plan: the ${name} diagram is shown as source. ${error instanceof Error ? error.message : 'It could not be read.'}`);
        }
    }
    const planPhases = (plan?.phases ?? []).map((phase) => {
        const tasks = phase.tasks.map((task) => {
            const sectionId = `task-${task.id.toLowerCase()}`;
            const parts = [task.details];
            if (task.requirements) parts.push('**Requirements**', task.requirements);
            if (realItems(task.references).length) parts.push('**References**', task.references);
            addSection(sectionId, 'plan', `${task.id}: ${task.title}`, parts.filter(Boolean).join('\n\n'), 'plan');
            const guidance = realItems(task.guidance).map(plainText);
            return {
                id: task.id,
                title: task.title,
                goals: joinedText(task.goals),
                requirements: idsIn(task.requirements, /^N?FR-\d{3}$/),
                research: researchCitations(task.requirements),
                details: realItems(task.details).map(plainText),
                dependencies: idsIn(task.dependencies, /^P\d{2}(?:-T\d{2})?$/),
                references: realItems(task.references).map(plainText),
                status: task.checked ? 'done' : task.id === currentTask ? 'in-progress' : 'todo',
                sectionId,
                ...(guidance.length ? { guidance } : {}),
            };
        });
        const status = tasks.length
            ? tasks.every((task) => task.status === 'done') ? 'done' : tasks.some((task) => task.status !== 'todo') ? 'in-progress' : 'todo'
            : phase.checked ? 'done' : 'todo';
        return { id: phase.id, title: phase.title, goals: joinedText(phase.goals), status, tasks };
    });
    const dispositions = new Map((plan?.critique.dispositions ?? []).map((row) => [row.finding, row]));
    const critiqueSkipped = /skip/i.test(plan?.critique.status ?? '') || /^skip/i.test(plan?.critique.setting ?? '');
    // A critique whose execution is still `started` runs only while the task's session runs.
    const critiqueStarted = /^started$/i.test(critique?.execution || plan?.critique.status || '');
    const verdictOf = (text) => /\b(Pass|Revise|Blocked|Block|Fail)\b/i.exec(plainText(text))?.[1] ?? null;
    if (plan) {
        addSection('plan-summary', 'plan', 'Summary', plan.summary, 'plan');
        addSection('plan-unknowns', 'plan', 'What you may not know', plan.unknowns, 'plan');
    }
    if (planProvided) addSection('plan-source', 'plan', 'Source', providedSource('The plan', stateDecision(state, 'Plan disposition')), 'state');

    // Implementation
    const changeList = (changes?.entries ?? []).map((entry, index) => ({
        id: `CH-${pad(index + 1)}`,
        taskId: entry.taskId,
        title: entry.title,
        behavior: entry.behavior,
        files: entry.files.map((path) => ({ path, kind: 'changed', additions: null, deletions: null, diff: '' })),
        validation: [],
        validationText: entry.validation,
        related: entry.ids.filter((id) => id !== entry.taskId),
        at: null,
    }));
    const discoveries = [
        ...(changes?.planUpdates ?? []).map((update) => ({ kind: 'plan-change', title: update.title, detail: plainText(update.markdown), taskId: idsIn(`${update.title} ${update.area} ${update.markdown}`, TASK_ID)[0] ?? null })),
        ...(changes?.followUps ?? [])
            .filter((item) => !/^canonical plan list:/i.test(plainText(item)))
            .map((item) => ({ kind: 'follow-up', title: truncate(plainText(item), 120), detail: plainText(item).length > 120 ? plainText(item) : '', taskId: idsIn(item, TASK_ID)[0] ?? null })),
    ].map((item, index) => ({ id: `DS-${pad(index + 1)}`, decisionId: null, planUpdate: null, at: null, ...item }));
    const validationRows = (rows, source) => rows.map((row) => {
        const status = validationOf(row.status);
        if (!status) warnings.push(`${source}: validation "${truncate(row.check, 60)}" has an unrecognized status "${row.status}".`);
        return { check: row.check, scope: row.scope ?? '', status: status ?? 'unavailable', summary: inlineMarkdown(row.summary) };
    });
    const blockers = [...(changes?.blockers ?? []), ...state.blockers.map((item) => item.summary)].filter(Boolean).map((text, index) => ({
        id: `B${index + 1}`,
        taskId: idsIn(text, TASK_ID)[0] ?? null,
        text: plainText(text),
        owner: '',
        clear: '',
    }));
    if (changes) addSection('changes-summary', 'implement', 'Summary', changes.summary, 'changes');

    // Review (acceptance review and subtractive refinement review)
    const history = [...(review?.history ?? []), ...(refinement?.history ?? [])].map((event) => ({
        id: event.id,
        subject: event.subject,
        status: event.status,
        owner: event.owner,
        rationale: inlineMarkdown(event.rationale),
        at: null,
    }));
    const decisionFor = (findingId, events, pattern) => {
        const hit = (events ?? []).findLast((event) => idsIn(event.subject, pattern).includes(findingId) && findingDecisionOf(event.status));
        return hit ? findingDecisionOf(hit.status) : 'proposed';
    };
    const toReviewFinding = (finding, kind, expectedField, observedField, events, pattern) => ({
        id: finding.id,
        kind,
        ...(finding.dimension ? { dimension: finding.dimension } : {}),
        severity: severityOf(finding.severity),
        title: finding.title,
        summary: '',
        expected: inlineMarkdown(finding[expectedField]),
        observed: finding[observedField],
        impact: inlineMarkdown(finding.impact),
        resolution: inlineMarkdown(finding.resolution),
        route: routeOf(finding.destination),
        decision: decisionFor(finding.id, events, pattern),
        related: finding.related,
    });
    const combinedReviewExecution = () => {
        const passes = [review, refinement].filter(Boolean);
        if (!passes.length) return null;
        const values = passes.map((pass) => plainText(pass.execution ?? ''));
        if (values.some((val) => /^blocked/i.test(val))) return 'Blocked';
        if (values.some((val) => /^not produced/i.test(val))) return 'Not produced';
        if (values.some((val) => /^started$/i.test(val))) return 'started';
        if (values.some((val) => /^partial/i.test(val))) return 'Partial';
        if (values.every((val) => /^complete/i.test(val))) return 'Complete';
        return 'Partial';
    };
    const combinedReviewValidation = () => {
        const seen = new Set();
        const merged = [];
        for (const row of [...validationRows(review?.validation ?? [], 'Review'), ...validationRows(refinement?.validation ?? [], 'Refinement review')]) {
            const key = `${row.check}\n${row.scope}\n${row.status}`;
            if (seen.has(key)) continue;
            seen.add(key);
            merged.push(row);
        }
        return merged;
    };
    const summaryBody = (pass) => [pass.summary, pass.unknowns ? `**What you may not know**\n\n${pass.unknowns}` : ''].filter(Boolean).join('\n\n');
    if (review) addSection('review-summary', 'review', refinement ? 'Acceptance assessment' : 'Assessment', summaryBody(review), 'review');
    if (refinement) addSection(review ? 'refinement-summary' : 'review-summary', 'review', review ? 'Refinement assessment' : 'Assessment', summaryBody(refinement), 'refinement');
    const followupNote = [review?.disposition, refinement?.disposition].filter(Boolean).join('\n\n') || state.nextAction?.action || '';
    addSection('followup-summary', 'followup', 'Follow-up', followupNote, 'state');

    // Decisions
    const toDecision = (row, phase, prefix) => {
        let owner = /^user/i.test(row.owner) ? 'user' : 'agent';
        const status = decisionStatusOf(row.status, owner);
        if (status === 'needs-input') owner = 'user';
        const label = truncate(plainText(row.item), 200);
        const settled = status !== 'needs-input';
        const rationale = inlineMarkdown(row.rationale);
        // A detail block supplies the question, context, and options; a settled answer that starts with an option's letter picks it.
        const blockOptions = (row.block?.options ?? []).map((option) => ({ id: option.id, label: option.label, ...(option.recommended ? { recommended: true } : {}) }));
        const picked = settled && blockOptions.length ? blockOptions.find((option) => option.id === /^\(?([A-Z])(?:[):]|\s|$)/.exec(rationale)?.[1]) : null;
        const options = settled
            ? (picked ? blockOptions : [{ id: 'a', label: /defer/i.test(row.status) ? `Deferred: ${label}` : label }])
            : blockOptions;
        const decision = {
            id: `${prefix}${row.id}`,
            ref: row.id,
            phase,
            owner,
            status,
            title: label,
            question: settled ? '' : row.block?.question || rationale || label,
            context: settled ? '' : row.block?.context ?? '',
            rationale: settled ? (picked ? rationale.replace(/^\(?[A-Z](?:[):]\s*|\s+)/, '') : rationale) : '',
            impact: inlineMarkdown(row.impact),
            evidence: row.evidence.filter((id) => evidenceIds.has(id)),
            anchor: { phase, rowId: `${phase}-decisions` },
            options,
            ...(settled ? { chosen: picked?.id ?? 'a' } : {}),
            origin: 'artifact',
        };
        return { ...decision, base: fingerprint(decision) };
    };
    const decisions = [
        ...(research?.decisions ?? []).map((row) => toDecision(row, 'research', '')),
        ...(plan?.decisions ?? []).map((row) => toDecision(row, 'plan', 'plan.')),
    ];

    // Optional skills: infer backward-compatible defaults from legacy decisions/artifacts, then overlay explicit state.optionalSkills.
    const optionalSkills = defaultOptionalSkills();
    if (state.artifacts.challenge) {
        optionalSkills.challenger = { status: 'completed', decidedBy: 'agent', reason: null };
    }
    if (research) {
        const researchReady = !research.readiness || readinessOf(research.readiness) === 'ready';
        const researchRunning = active === 'research' && running && !researchReady;
        optionalSkills.research = { status: researchRunning ? 'running' : researchReady ? 'completed' : 'included', decidedBy: 'agent', reason: researchReady ? null : 'Research not ready' };
    } else if (active === 'research') {
        optionalSkills.research = { status: running ? 'running' : 'included', decidedBy: 'agent', reason: null };
    } else if (researchReused) {
        optionalSkills.research = { status: 'skipped', decidedBy: 'agent', reason: stateDecision(state, 'Research disposition')?.evidence || 'Reused existing evidence' };
    } else if (researchProvided) {
        optionalSkills.research = { status: 'completed', decidedBy: 'user', reason: 'Provided research' };
    } else if (state.artifacts.research) {
        optionalSkills.research = { status: 'completed', decidedBy: 'agent', reason: null };
    }
    const critiqueDecision = lower(stateDecision(state, 'Planning critique')?.status);
    const critiqueExec = lower(critique?.execution || plan?.critique.status);
    const critiqueComplete = Boolean(critique) && (/^complete/i.test(critiqueExec) || (!critiqueExec && Boolean(critique.verdict) && !/^unavailable$/i.test(critique.verdict)));
    if (critiqueStarted) {
        optionalSkills.plan_critique = { status: running ? 'running' : 'included', decidedBy: 'agent', reason: running ? null : 'Critique interrupted before completion' };
    } else if (critiqueComplete) {
        optionalSkills.plan_critique = { status: 'completed', decidedBy: 'agent', reason: null };
    } else if (critique) {
        optionalSkills.plan_critique = { status: 'included', decidedBy: 'agent', reason: critique.execution || 'Critique incomplete' };
    } else if (critiqueSkipped || (critiqueDecision && /^skip/.test(critiqueDecision))) {
        optionalSkills.plan_critique = { status: 'skipped', decidedBy: 'agent', reason: stateDecision(state, 'Planning critique')?.evidence || null };
    } else if (critiqueDecision && /^(standard|deep)$/.test(critiqueDecision)) {
        optionalSkills.plan_critique = { status: 'included', decidedBy: 'agent', reason: `Setting: ${critiqueDecision}` };
    }
    const reviewDecision = lower(stateDecision(state, 'Review step')?.status);
    const refinementExec = lower(refinement?.execution);
    if (refinement) {
        if (/^started$/i.test(refinementExec)) {
            optionalSkills.refine = { status: running ? 'running' : 'included', decidedBy: 'agent', reason: running ? null : 'Refinement interrupted before completion' };
        } else if (/^complete/i.test(refinementExec)) {
            optionalSkills.refine = { status: 'completed', decidedBy: 'agent', reason: null };
        } else {
            optionalSkills.refine = { status: 'included', decidedBy: 'agent', reason: refinement.execution || 'Refinement incomplete' };
        }
    } else if (reviewDecision && (/^run$/i.test(reviewDecision) || /(?:^|\+)(?:rpi-)?refine(?:\+|$)/.test(reviewDecision))) {
        optionalSkills.refine = { status: 'included', decidedBy: 'agent', reason: stateDecision(state, 'Review step')?.evidence || `Review step: ${reviewDecision}` };
    } else if (reviewDecision && /^(?:(?:rpi-)?review|skip)$/.test(reviewDecision)) {
        optionalSkills.refine = { status: 'skipped', decidedBy: 'agent', reason: stateDecision(state, 'Review step')?.evidence || null };
    }
    if (state.optionalSkills) {
        for (const key of OPTIONAL_SKILLS) {
            const explicit = state.optionalSkills[key];
            if (!explicit) continue;
            optionalSkills[key] = {
                status: explicit.status ?? optionalSkills[key].status,
                decidedBy: explicit.decidedBy ?? optionalSkills[key].decidedBy,
                reason: explicit.reason ?? optionalSkills[key].reason,
            };
        }
    }
    const executionPlan = normalizeExecutionPlan(state.executionPlan);
    const executionMetadata = normalizeExecutionMetadata(state.executionMetadata);

    // Phases
    const activeIndex = PHASES.indexOf(active);
    const completed = lower(state.status) === 'completed';
    const reviewDelegated = lower(stateDecision(state, 'Review disposition')?.status) === 'delegated';
    const reviewSkipped = !review && !refinement && /skip/i.test(stateDecision(state, 'Review step')?.status ?? '');
    const explicitRefineSelected = Boolean(
        (reviewDecision && /(?:^|\+)(?:rpi-)?refine(?:\+|$)/.test(reviewDecision))
        || (state.optionalSkills?.refine && ['included', 'requested', 'running'].includes(state.optionalSkills.refine.status)),
    );
    const acceptanceSelected = Boolean(reviewDecision && /^(?:rpi-)?review(?:\+(?:rpi-)?refine)?$/.test(reviewDecision));
    const changesComplete = /^complete/i.test(changes?.status?.status ?? '');
    // A phase other than the agent's shows the status its document records, so a phase the agent
    // left keeps its content when the agent moves back. Review never falls back to done from position alone.
    const recorded = (text, index) => (text ? (readinessOf(text) === 'ready' ? 'done' : 'active') : index < activeIndex ? 'done' : 'active');
    const documentStatus = (phase, index) => {
        switch (phase) {
            case 'research': return research ? recorded(research.readiness, index) : null;
            case 'plan': return plan ? recorded(plan.readiness, index) : null;
            case 'implement': {
                if (!changes) return null;
                const status = changes.status?.status ?? '';
                if (!status) return index < activeIndex ? 'done' : 'active';
                return changesComplete ? 'done' : /^blocked/i.test(status) ? 'blocked' : 'active';
            }
            case 'review': {
                if (!review && !refinement) {
                    if (reviewDelegated) return running ? 'active' : 'paused';
                    return null;
                }
                const execution = combinedReviewExecution() ?? '';
                if (/^(?:blocked|not produced)/i.test(execution)) return 'blocked';
                if (/^(?:started|partial)/i.test(execution) || !/^complete/i.test(execution)) {
                    return running ? 'active' : 'paused';
                }
                if (!review && acceptanceSelected) {
                    return running ? 'active' : 'paused';
                }
                if (!refinement && (optionalSkills.refine.status === 'requested' || optionalSkills.refine.status === 'running' || (explicitRefineSelected && optionalSkills.refine.status === 'included'))) {
                    return running ? 'active' : 'paused';
                }
                return 'done';
            }
            case 'followup': return completed || ((review || refinement || (reviewSkipped && changesComplete)) && state.followUps.length > 0) ? 'done' : null;
            default: return null;
        }
    };
    const providedPhase = (phase) => (phase === 'research' && researchProvided) || (phase === 'plan' && planProvided);
    // The agent's phase shows In progress while the session runs in it, and Provided once the session stops there.
    const phaseStatus = (phase, index) => {
        if (index === activeIndex) {
            if (lower(state.status) === 'blocked') return 'blocked';
            if (phase === 'review' && documentStatus(phase, index) === 'blocked') return 'blocked';
            if (providedPhase(phase) && !running) return 'provided';
            if (completed && (phase !== 'followup' || !running)) return 'done';
            return 'active';
        }
        if (providedPhase(phase)) return 'provided';
        if (phase === 'research') {
            if (researchReused) return 'skipped';
            if (!research) {
                const opt = optionalSkills.research.status;
                if (opt === 'requested' || opt === 'included') return 'upcoming';
                if (opt === 'skipped' || opt === 'disabled' || !state.artifacts.research) return 'skipped';
            }
        }
        if (phase === 'review') {
            if (reviewSkipped) return 'skipped';
            return documentStatus(phase, index) ?? 'upcoming';
        }
        return documentStatus(phase, index) ?? (index < activeIndex ? 'done' : 'upcoming');
    };
    const reviewUpdated = () => {
        const times = [files.review?.mtimeMs, files.refinement?.mtimeMs].filter(Number.isFinite);
        return times.length ? new Date(Math.max(...times)).toISOString() : null;
    };
    const artifactPath = { research: state.artifacts.research, plan: state.artifacts.plan, implement: state.artifacts.changes, review: state.artifacts.review ?? state.artifacts.refinement, followup: input.statePath };
    const updated = { research: at('research'), plan: at('plan'), implement: at('changes'), review: reviewUpdated(), followup: at('state') };
    const phases = Object.fromEntries(PHASES.map((phase, index) => [phase, { title: PHASE_TITLES[phase], artifact: artifactPath[phase] ?? null, status: phaseStatus(phase, index), updatedAt: updated[phase] }]));

    const session = {
        format: SESSION_FORMAT,
        version: SESSION_VERSION,
        id: input.id,
        revision: 1,
        updatedAt: now,
        source: {
            kind: 'rpi',
            root,
            taskId: state.taskId,
            statePath: input.statePath,
            artifacts: { ...state.artifacts },
            importedAt: now,
            warnings,
        },
        task: {
            id: state.taskId,
            title: taskTitle,
            repository: git?.repository ?? null,
            branch: git?.branch ?? null,
            parent: state.parent?.taskId ?? null,
        },
        session: {
            mode: lower(state.mode) ?? 'manual',
            activePhase: active,
            status: lower(state.status) ?? 'active',
            sessionStatus: lower(state.sessionStatus) ?? 'stopped',
            nextAction: state.nextAction?.action || '',
            participation: {
                research: stateDecision(state, 'Research decision participation')?.status ?? null,
                plan: stateDecision(state, 'Planning decision participation')?.status ?? null,
                review: stateDecision(state, 'Review decision participation')?.status ?? null,
                followup: stateDecision(state, 'Follow-up decision participation')?.status ?? null,
            },
            boundary: stateDecision(state, 'Automatic progression boundary')?.status ?? null,
        },
        phases,
        optionalSkills,
        executionPlan,
        executionMetadata,
        ...(state.availableModels?.length ? { availableModels: [...state.availableModels] } : {}),
        sections,
        research: {
            questions: (research?.questions ?? []).map((question) => ({ id: question.id, text: inlineMarkdown(question.text), status: questionStatusOf(question.status), findings: findings.filter((finding) => finding.questions.includes(question.id)).map((finding) => finding.id) })),
            findings,
            evidence,
            alternatives: (research?.alternatives ?? []).map((row) => ({ option: row.option, benefits: inlineMarkdown(row.benefits), costs: inlineMarkdown(row.costs), evidence: row.evidence, disposition: alternativeOf(row.disposition) })),
            risks: (research?.risks ?? []).map((row, index) => ({ id: `R${index + 1}`, priority: priorityOf(row.priority), type: row.type, text: inlineMarkdown(row.text), impact: inlineMarkdown(row.impact), action: inlineMarkdown(row.action), owner: row.owner })),
            lanes: [],
            readiness: research?.readiness ? { status: readinessOf(research.readiness), text: inlineMarkdown(research.readiness) } : null,
        },
        plan: plan
            ? {
                phases: planPhases,
                requirements: plan.requirements.map((row) => ({ id: row.id, kind: row.kind, text: inlineMarkdown(row.text) })),
                diagram: plan.after ? { before: plan.before, after: plan.after, walkthrough: plan.walkthrough ?? '', phaseNodes: taggedParts ?? Object.fromEntries(plan.phases.map((phase) => [phase.id, highlightedNodes(phase, afterNodes)])), tagged: Boolean(taggedParts) } : null,
                critique: critique || plan.critique.status || plan.critique.setting
                    ? {
                        status: critique?.execution || plan.critique.status || 'Not recorded',
                        run: critiqueStarted ? (running ? 'running' : 'stopped') : null,
                        verdict: critiqueStarted ? null : critiqueSkipped && !critique ? 'Skipped' : critique?.verdict || verdictOf(plan.critique.latest) || 'Not recorded',
                        lenses: (critique?.lenses ?? []).map((row) => {
                            const status = lensStatusOf(row.status);
                            if (status === 'unknown') {
                                warnings.push(`Critique: lens "${truncate(row.lens, 60)}" has an unrecognized status "${row.status}".`);
                            }
                            return { lens: row.lens, status };
                        }),
                        setting: (plan.critique.setting || critique?.depth || 'not recorded').split(';')[0].trim(),
                        findings: (critique?.findings ?? []).map((finding) => ({
                            id: finding.id,
                            severity: severityOf(finding.severity),
                            title: finding.title,
                            disposition: critiqueDispositionOf(dispositions.get(finding.id)?.disposition),
                            related: finding.related,
                            response: inlineMarkdown(dispositions.get(finding.id)?.response ?? ''),
                        })),
                    }
                    : null,
                readiness: plan.readiness ? { status: readinessOf(plan.readiness), text: inlineMarkdown(plan.readiness) } : null,
            }
            : { phases: [], requirements: [], diagram: null, critique: null, readiness: null },
        implementation: {
            current: currentTask ? { taskId: currentTask, startedAt: null } : null,
            activity: [],
            changes: changeList,
            discoveries,
            alignment: (changes?.alignment ?? []).map((entry, index) => ({ id: `AL-${pad(index + 1)}`, source: entry.source, document: entry.document, status: entry.status, requirement: entry.requirement, owner: entry.owner, marker: entry.marker, change: plainText(entry.change), why: plainText(entry.why), decision: entry.decision, alignment: alignmentOf(entry.alignment) })),
            validation: validationRows(changes?.validation ?? [], 'Changes'),
            blockers,
        },
        review: review || refinement
            ? {
                execution: combinedReviewExecution(),
                outcome: review?.outcome || refinement?.outcome || null,
                depth: review?.depth || refinement?.depth || null,
                passes: {
                    acceptance: review ? { execution: review.execution || null, outcome: review.outcome || null, depth: review.depth || null, findings: review.findings.length, artifact: state.artifacts.review ?? null } : null,
                    refinement: refinement ? { execution: refinement.execution || null, outcome: refinement.outcome || null, depth: refinement.depth || null, findings: refinement.findings.length, artifact: state.artifacts.refinement ?? null } : null,
                },
                findings: [
                    ...(review?.findings ?? []).map((finding) => toReviewFinding(finding, 'acceptance', 'expected', 'observed', review.history, /^RV-\d{3}$/)),
                    ...(refinement?.findings ?? []).map((finding) => toReviewFinding(finding, 'refinement', 'current', 'rework', refinement.history, /^RF-\d{3}$/)),
                ],
                history,
                validation: combinedReviewValidation(),
            }
            : { execution: null, outcome: null, depth: null, findings: [], history: [], validation: [] },
        followUps: {
            items: state.followUps.map((item) => ({
                rank: item.rank,
                id: `FU-${item.rank}`,
                title: plainText(item.task),
                rationale: inlineMarkdown(item.rationale),
                evidence: item.evidence,
                required: /^required/i.test(item.rationale.trim()),
                status: /assigned to child/i.test(item.task) ? 'in-progress' : 'proposed',
            })),
            tree: sessionTree(tree, state, input.statePath, taskTitle),
        },
        records: {
            research: research?.other ?? [],
            plan: [...(plan?.other ?? []), ...(critique?.other ?? []).map((record) => ({ ...record, heading: `Critique: ${record.heading}` }))],
            implement: changes?.other ?? [],
            review: [...(review?.other ?? []), ...(refinement?.other ?? []).map((record) => ({ ...record, heading: review ? `Refinement: ${record.heading}` : record.heading }))],
            followup: [],
        },
        decisions,
        feedback: [],
        links: [],
    };
    return { session: validateSession(session), warnings };
}

/** JSON with sorted keys, so key order never counts as a change. */
function stable(value) {
    if (Array.isArray(value)) return `[${value.map(stable).join(',')}]`;
    if (value && typeof value === 'object') {
        return `{${Object.keys(value).filter((key) => value[key] !== undefined).sort().map((key) => `${JSON.stringify(key)}:${stable(value[key])}`).join(',')}}`;
    }
    return JSON.stringify(value) ?? 'null';
}

/** The document without fields that change on every import, for change detection. */
function comparable(session) {
    const { revision: _revision, updatedAt: _updatedAt, ...rest } = session;
    return stable({ ...rest, source: { ...rest.source, importedAt: null } });
}

/**
 * Merges a fresh import into the stored document. Document data comes from the import;
 * what the person added in the canvas stays:
 * feedback, research lanes, activity, decisions created in the canvas, and
 * the change count. A section whose source text is unchanged keeps the stored version,
 * including a saved edit still waiting for the agent; a changed section takes the new
 * text and a higher revision, so an open editor sees a conflict on save. An imported
 * decision whose imported content is unchanged keeps its stored answer state. Returns
 * `stored` itself when nothing changed, so the store writes nothing.
 *
 * @param {any | null | undefined} stored
 * @param {any} imported
 * @param {string} now ISO timestamp.
 */
export function mergeImport(stored, imported, now) {
    if (!stored) return imported;
    const sections = {};
    for (const [id, fresh] of Object.entries(imported.sections)) {
        const previous = Object.prototype.hasOwnProperty.call(stored.sections, id) ? stored.sections[id] : null;
        // Text a user edited before edits became suggestions gives way to the file.
        if (previous && previous.sourceHash === fresh.sourceHash && previous.editedBy !== 'user') {
            sections[id] = previous;
        } else {
            sections[id] = previous ? { ...fresh, revision: (previous.revision ?? 0) + 1, updatedAt: now } : fresh;
        }
    }
    const storedDecisions = new Map(stored.decisions.map((decision) => [decision.id, decision]));
    const decisions = imported.decisions.map((fresh) => {
        const previous = storedDecisions.get(fresh.id);
        return previous && previous.origin === 'artifact' && previous.base === fresh.base ? previous : fresh;
    });
    const importedIds = new Set(imported.decisions.map((decision) => decision.id));
    decisions.push(...stored.decisions.filter((decision) => decision.origin !== 'artifact' && !importedIds.has(decision.id)));
    const merged = {
        ...imported,
        ...(stored.scenario ? { scenario: stored.scenario } : {}),
        revision: stored.revision,
        updatedAt: stored.updatedAt,
        sections,
        research: { ...imported.research, lanes: stored.research?.lanes ?? [] },
        implementation: { ...imported.implementation, activity: stored.implementation?.activity ?? [] },
        decisions,
        feedback: stored.feedback,
    };
    if (comparable(merged) === comparable(stored)) return stored;
    return validateSession({ ...merged, revision: stored.revision + 1, updatedAt: now });
}
