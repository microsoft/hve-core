// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { badge, button, chip, confidenceMeta, DECISION_STATUS, EXECUTION_SUBAGENT_META, EXECUTION_TARGET_META, FEEDBACK_KIND, FEEDBACK_STATE, fullTime, h, icon, idChip, idTag, ISOLATION_META, known, OPTIONAL_SKILL_ORDER, OPTIONAL_SKILL_UI, optionalRailCircle, optionalSkillStatusMeta, partialRepeatPhases, PHASE_META, plural, PREF_EXECUTION_PHASE, PREF_PHASE_GROUPS, RAIL_PHASES, relTime, sr, timeEl } from './dom.mjs';
import { renderInline, renderMarkdown } from './markdown.mjs';
import { evidenceSource } from './source-view.mjs';

/** Shared components: rows with margins, editing, evidence, traces, and decision cards. */

/** Rows whose margins render decision cards, by phase. */
const DECISION_MARGIN_ROWS = Object.freeze({
    research: /^F\d{1,3}$/,
    plan: /^P\d{2}(?:-T\d{2})?$/,
    implement: /^DS-\d{3}$/,
    review: /^(?:RV|RF)-\d{3}$/,
});

/** Rows that list the decisions a phase's artifact records, by phase. */
export const DECISION_ROWS = Object.freeze({ research: 'research-decisions', plan: 'plan-decisions' });

/** True when a decision margin or Decisions row with this ID can render in a phase view that has started. */
export function rendersDecisionMargin(ctx, rowId) {
    if (typeof rowId !== 'string') return false;
    return Object.entries(DECISION_MARGIN_ROWS).some(([phase, pattern]) => {
        const status = ctx.data.session.phases[phase]?.status;
        if (status === 'upcoming' || status === 'skipped') return false;
        return rowId === DECISION_ROWS[phase] || (pattern.test(rowId) && Boolean(ctx.find(rowId)));
    });
}

/** Decisions with no rendered margin or Decisions row are shown as full cards in the steering panel instead. */
export const hasMarginHome = (ctx, decision) => rendersDecisionMargin(ctx, decision?.anchor?.rowId);

/** Native disclosure whose open state survives re-renders. */
export function disclosure(ctx, key, className, summary, ...content) {
    return h('details', { class: className, open: ctx.ui.openDetails.has(key), ontoggle: (event) => ctx.act.setDetailsOpen(key, event.target.open) }, h('summary', { text: summary, dataset: { key: `summary-${key}` } }), content);
}

/** Page-local information detail; changing it does not change the session or send input. */
export function presentationControl(ctx) {
    return h('label', { class: 'presentation-control' }, h('span', { text: 'View' }),
        h('select', { 'aria-label': 'Information detail', dataset: { key: 'presentation' }, onchange: (event) => ctx.act.setPresentation(event.target.value) },
            h('option', { value: 'focused', selected: ctx.ui.presentation !== 'full', text: 'Focused' }),
            h('option', { value: 'full', selected: ctx.ui.presentation === 'full', text: 'Full detail' })));
}

/** Opens a containing focused row before navigation or editor focus, retaining its expansion. */
export function revealRow(element, act) {
    const section = element?.closest('.row[data-disclosure]');
    if (!section) return;
    act.setDetailsOpen(section.dataset.disclosure, true);
    section.classList.remove('is-folded');
    section.querySelector('.row-text').hidden = false;
    const margin = section.querySelector('.row-margin');
    if (margin) margin.hidden = false;
    section.querySelector('.row-toggle')?.setAttribute('aria-expanded', 'true');
}

/**
 * A disclosure that builds its content only while open, for long artifact text. Its summary
 * is an h4, so the section is reachable by heading and its own headings nest below it.
 */
function lazyDisclosure(ctx, key, className, summary, build) {
    const open = ctx.ui.openDetails.has(key);
    return h('details', { class: className, open, ontoggle: (event) => {
        const details = event.target;
        ctx.act.setDetailsOpen(key, details.open);
        if (details.open && details.children.length < 2) details.append(build());
    } }, h('summary', { dataset: { key: `summary-${key}` } }, h('h4', { class: 'summary-heading', text: summary })), open ? build() : null);
}

/** Markdown with navigable IDs; `label` names the text's section for its table regions. */
export const md = (ctx, text, label, baseDir) => renderMarkdown(text ?? '', {
    resolveId: (id) => Boolean(ctx.resolve(id)),
    navigate: ctx.act.navigate,
    label,
    ...(typeof baseDir === 'string' ? { baseDir, openSource: ctx.act.openSource } : {}),
});

/**
 * One line of inline Markdown with navigable IDs, for table cells and short fields. `doc`
 * names the phase whose artifact the text comes from, so its relative links open as sources.
 *
 * @param {any} ctx
 * @param {string | null | undefined} text
 * @param {{ doc?: string, shortUrls?: boolean }} [options]
 */
export function mdInline(ctx, text, options = {}) {
    const baseDir = options.doc ? artifactDir(ctx, options.doc) : undefined;
    return renderInline(text ?? '', {
        resolveId: (id) => Boolean(ctx.resolve(id)),
        navigate: ctx.act.navigate,
        shortUrls: Boolean(options.shortUrls),
        ...(typeof baseDir === 'string' ? { baseDir, openSource: ctx.act.openSource } : {}),
    });
}

/** The workspace folder of a phase's artifact in a real session, so its relative links open as sources. */
export function artifactDir(ctx, doc) {
    if (ctx.data.session.source?.kind !== 'rpi') return undefined;
    const artifact = ctx.data.session.phases?.[doc]?.artifact;
    return typeof artifact === 'string' && artifact.includes('/') ? artifact.slice(0, artifact.lastIndexOf('/')) : undefined;
}

/** Kinds shown elsewhere: answers and overrides on their decision cards, suggested edits beside their section. */
const NOT_NOTES = new Set(['answer', 'override', 'edit']);

/** Feedback notes anchored to any of these rows, except dismissed ones; a saved item of a removed kind shows as a note too. */
// An earlier document is read-only: its row IDs can repeat the current document's, so no notes show on it.
export const notesFor = (ctx, rowIds) => (ctx.readOnly ? [] : ctx.data.session.feedback).filter((item) => item.target && rowIds.includes(item.target.id) && !NOT_NOTES.has(item.kind) && item.state !== 'dismissed');

const slug = (text) => String(text).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 60);

/** Sections of a phase's files that no other row shows, each collapsed and rendered as written. */
export function recordSections(ctx, phase) {
    return (ctx.data.session.records?.[phase] ?? []).map((record) => lazyDisclosure(ctx, `record-${phase}-${slug(record.heading)}`, 'record', record.heading,
        () => h('div', { class: 'prose record-body' }, md(ctx, record.markdown, record.heading, artifactDir(ctx, phase)))));
}

/**
 * A phase's record row for the sections its files hold beyond what the view shows, or null.
 *
 * @param {any} ctx
 * @param {'plan' | 'implement' | 'review'} phase
 * @param {string} title
 */
export function recordRow(ctx, phase, title) {
    const sections = recordSections(ctx, phase);
    if (!sections.length) return null;
    return row(ctx, { id: `${phase}-record`, idLabel: null, title, level: 2, body: [h('p', { class: 'meta', text: "Other sections of this phase's files, as written." }), ...sections] });
}

/**
 * A phase's Decisions row: the decisions its artifact records, as cards, or null when it
 * records none.
 *
 * @param {any} ctx
 * @param {'research' | 'plan'} phase
 */
export function decisionsRow(ctx, phase) {
    const rowId = DECISION_ROWS[phase];
    const decisions = ctx.data.session.decisions.filter((decision) => decision.anchor?.rowId === rowId);
    if (!decisions.length) return null;
    const waiting = decisions.filter((decision) => decision.status === 'needs-input').length;
    const notes = notesFor(ctx, [rowId]);
    return row(ctx, {
        id: rowId, idLabel: null, title: 'Decisions', level: 2,
        secondary: waiting === 0,
        badges: [waiting ? badge({ icon: 'hand', label: `${waiting} ${waiting === 1 ? 'needs' : 'need'} you`, tone: 'attention' }) : chip(plural(decisions.length, 'decision'), 'muted')],
        actions: rowActions(ctx, { rowId }),
        body: [
            h('p', { class: 'meta', text: `Recorded in the ${phase === 'plan' ? 'plan' : 'research'} file. Answer or override one here; the agent reads your input and updates the file.` }),
            h('ul', { class: 'decision-grid', 'aria-label': `${PHASE_META[phase].label} decisions` }, decisions.map((decision) => h('li', null, decisionCard(ctx, decision)))),
            notes.length ? h('div', { class: 'decision-notes' }, notes.map((item) => marginNote(ctx, item))) : null,
        ],
    });
}

/**
 * A document row: header, text column, and a margin for that row's annotations.
 *
 * @param {any} ctx
 * @param {{ id: string, idLabel?: string, title: string, badges?: any[], actions?: any[], body: any[], margin?: any[], className?: string, level?: number, secondary?: boolean }} spec
 */
export function row(ctx, spec) {
    const titleId = `row-${spec.id}-title`;
    const given = (spec.margin ?? []).filter(Boolean);
    // Comments on a part of this row show beside it, even in rows that list no notes of their own.
    const shown = new Set(given.map((element) => element.dataset?.item).filter(Boolean));
    const partNotes = notesFor(ctx, [spec.id]).filter((item) => item.target?.part && !shown.has(item.id)).map((item) => marginNote(ctx, item));
    const margin = [...given, ...partNotes];
    const section = h('section', {
        class: ['row', margin.length ? 'has-margin' : null, spec.className, ctx.ui.highlight === spec.id ? 'is-highlight' : null],
        id: `row-${spec.id}`,
        dataset: { row: spec.id },
        tabindex: '-1',
        'aria-labelledby': titleId,
    },
    h('div', { class: 'row-main' },
        h('header', { class: 'row-head' },
            h('div', { class: 'row-heading' },
                spec.idLabel === null ? null : h('span', { class: 'id-chip', text: spec.idLabel ?? spec.id }),
                h('h3', { class: ['row-title', spec.level === 2 ? 'is-major' : null], id: titleId, text: spec.title }),
                (spec.badges ?? []).length ? h('span', { class: 'row-badges' }, spec.badges) : null),
            (spec.actions ?? []).length ? h('span', { class: 'row-actions' }, spec.actions) : null),
        h('div', { class: 'row-text' }, spec.body)),
    margin.length ? h('aside', { class: 'row-margin', 'aria-label': `Notes for ${spec.idLabel ?? spec.id}` }, margin) : null);
    const needsInput = Array.from(section.querySelectorAll('.decision')).some((card) => card.classList.contains('is-needs-input'));
    // An open form stays exposed even if its row would otherwise be supporting detail.
    if (spec.secondary && ctx.ui.presentation !== 'full' && !needsInput && !section.querySelector('textarea')) {
        const key = `row:${ctx.ui.phase}:${spec.id}`;
        const open = ctx.ui.openDetails.has(key);
        const body = section.querySelector('.row-text');
        const aside = section.querySelector('.row-margin');
        body.setAttribute('id', `row-${spec.id}-body`);
        body.hidden = !open;
        if (aside) {
            aside.setAttribute('id', `row-${spec.id}-margin`);
            aside.hidden = !open;
        }
        section.dataset.disclosure = key;
        if (!open) section.classList.add('is-folded');
        const heading = section.querySelector('.row-title');
        heading.textContent = '';
        heading.appendChild(h('button', {
            type: 'button', class: 'row-toggle', dataset: { key: `row-toggle-${spec.id}` },
            'aria-expanded': String(open),
            'aria-controls': `row-${spec.id}-body${aside ? ` row-${spec.id}-margin` : ''}`,
            onclick: () => ctx.act.toggleRow(key),
        }, icon('chevron'), h('span', { text: spec.title })));
    }
    return section;
}

/** Row actions, shown while the row is hovered or holds focus: Suggest an edit, Comment, and optional Ask the agent. */
export function rowActions(ctx, { sectionId, rowId, ask = false }) {
    const items = [];
    if (ctx.readOnly) return items;
    if (sectionId && ctx.data.session.sections[sectionId]) {
        items.push(button('Suggest an edit', { iconName: 'pencil', hideLabel: true, onClick: () => ctx.act.startEdit(sectionId), attrs: { 'aria-keyshortcuts': ctx.ui.shortcuts ? 'e' : undefined, 'data-key': `edit-section-${rowId}` } }));
    }
    items.push(button('Comment', { iconName: 'message', hideLabel: true, onClick: () => ctx.act.anchorComposer(rowId), attrs: { 'aria-keyshortcuts': ctx.ui.shortcuts ? 'c' : undefined, 'data-key': `comment-${rowId}` } }));
    if (ask) {
        items.push(button('Ask the agent', { iconName: 'sparkle', hideLabel: true, onClick: () => ctx.act.anchorComposer(rowId) }));
    }
    return items;
}

/** How long an Updated mark stays after the agent changes a section's text. */
export const UPDATED_WINDOW_MS = 10 * 60 * 1000;

/**
 * "Updated" with the time, for a section whose text the agent changed in the last ten
 * minutes after the canvas first read it, or null.
 *
 * @param {any} ctx
 * @param {string | undefined} sectionId
 */
export function updatedMark(ctx, sectionId) {
    const section = sectionId ? ctx.data.session.sections[sectionId] : null;
    if (!section || !(section.revision > 1) || !section.updatedAt) return null;
    const age = ctx.now - Date.parse(section.updatedAt);
    if (!(age >= 0 && age < UPDATED_WINDOW_MS)) return null;
    return h('span', { class: 'badge tone-agent updated-mark' }, icon('pencil'), 'Updated ', timeEl(section.updatedAt, ctx.now));
}

/** True for an unsent item you queued for the agent's next checkpoint; other loops' summaries carry a flag. */
export const queuedForAgent = (item) => Boolean(item.queuedForAgentAt ?? item.queuedForAgent);

/** Items you have not sent or queued yet, apart from any being sent right now or left uncertain. */
export const pendingItems = (ctx) => ctx.data.session.feedback.filter((item) => item.state === 'queued' && !isSending(ctx, item) && !isUncertain(item) && !queuedForAgent(item));

/** Items you queued for the agent that it has not collected yet, apart from any left uncertain. */
export const agentQueueItems = (ctx) => ctx.data.session.feedback.filter((item) => item.state === 'queued' && !isSending(ctx, item) && !isUncertain(item) && queuedForAgent(item));

/** Status of the shown task in its session tree, or from its own state. */
const shownStatus = (ctx) => ctx.data.session.followUps?.tree?.tasks.find((task) => task.shown)?.status ?? (ctx.data.session.session.status === 'completed' ? 'completed' : null);

/**
 * Unsent items across the session, grouped by task: the shown task first, then the other
 * tasks in tree order, each listing items not sent yet before items queued for the agent.
 * Other tasks' items are summaries from the server.
 *
 * @param {any} ctx
 * @returns {{ taskId: string, title: string, status: string | null, shown: boolean, items: any[] }[]}
 */
export function sessionPending(ctx) {
    const { session } = ctx.data;
    const groups = [{ taskId: session.task.id, title: session.task.title, status: shownStatus(ctx), shown: true, items: [...pendingItems(ctx), ...agentQueueItems(ctx)] }];
    for (const task of ctx.data.otherTasks ?? []) {
        const items = [...task.pending.filter((item) => !queuedForAgent(item)), ...task.pending.filter(queuedForAgent)];
        if (items.length) groups.push({ taskId: task.taskId, title: task.title, status: task.status, shown: false, items });
    }
    return groups.filter((group) => group.items.length);
}

/** The items Send now delivers, as `{ taskId, id }` in the order the dialog lists them. */
export const sendItems = (ctx) => sessionPending(ctx).flatMap((group) => group.items.map((item) => ({ taskId: group.taskId, id: item.id })));

/** How many items across the session wait for you to send or queue them. */
export const waitingCount = (ctx) => sessionPending(ctx).reduce((sum, group) => sum + group.items.filter((item) => !queuedForAgent(item)).length, 0);

/** Suggestions for a section that are waiting to be sent, with the agent, or read back. */
const openSuggestions = (ctx, sectionId) => ctx.data.session.feedback.filter((item) => item.kind === 'edit' && item.target?.id === sectionId && ['queued', 'sent', 'interpreted'].includes(item.state));

/**
 * Section Markdown as its source has it, any suggestions for it, the editor when this
 * section is being edited, or null when the section was never recorded.
 */
export function sectionBody(ctx, sectionId) {
    const section = ctx.data.session.sections[sectionId];
    if (!section) {
        return null;
    }
    if (!ctx.readOnly && ctx.ui.editing?.sectionId === sectionId) {
        return editor(ctx, section);
    }
    const suggestions = ctx.readOnly ? [] : openSuggestions(ctx, sectionId);
    const body = h('div', { class: 'prose' }, md(ctx, section.markdown, undefined, artifactDir(ctx, section.doc)));
    return suggestions.length ? h('div', { class: 'section-with-suggestions' }, body, suggestions.map((item) => suggestionCallout(ctx, section, item))) : body;
}

/** One suggested edit beside the section it changes: its state, its line changes, and what the person can do with it. */
function suggestionCallout(ctx, section, item) {
    const sending = isSending(ctx, item);
    const pending = item.state === 'queued' && !sending;
    const moved = Number.isInteger(item.section?.revision) && item.section.revision !== section.revision;
    const where = ctx.data.session.source?.kind === 'rpi' ? 'The file' : 'The document';
    const status = pending
        ? `Waits in Review and send. ${where} changes when the agent applies it.`
        : item.state === 'interpreted' ? 'The agent read it back and has not made the change yet. Correct it if it misunderstood you.' : `${where} changes when the agent applies it.`;
    const titleId = `suggestion-${item.id}-t`;
    const changes = typeof item.section?.diff === 'string'
        ? diffView(item.section.diff, `Your changes to ${section.title}`)
        : h('div', { class: 'prose suggestion-text' }, md(ctx, item.section?.markdown ?? ''));
    return h('section', { class: ['suggestion', `is-${item.state}`], 'aria-labelledby': titleId, dataset: { item: item.id } },
        h('header', { class: 'suggestion-head' },
            icon('pencil', { className: 'tone-user-fg' }),
            h('h4', { class: 'suggestion-title', id: titleId, text: 'Your suggested edit' }),
            badge(sending ? SENDING : FEEDBACK_STATE[item.state]),
            Number.isFinite(item.section?.added) ? h('span', { class: 'meta', text: `+${item.section.added} −${item.section.removed}` }) : null),
        h('p', { class: 'meta', text: status }),
        moved ? h('p', { class: 'suggestion-moved' }, icon('alert', { className: 'tone-attention-fg' }), h('span', { text: 'This section changed after you made this suggestion. Check that it still fits.' })) : null,
        changes,
        item.section?.diffTruncated ? h('p', { class: 'meta', text: 'Showing the first part of a long change; the agent receives all of it.' }) : null,
        item.interpretation ? voice('agent', 'Agent understood', [h('p', { text: item.interpretation.text }), item.interpretation.effect ? h('p', { class: 'effect' }, icon('arrow-right'), item.interpretation.effect) : null], { reveal: ctx.ui.revealed.has(item.id) }) : null,
        pending ? h('div', { class: 'btn-row' },
            button('Edit suggestion', { iconName: 'pencil', attrs: { 'data-key': `edit-suggestion-${item.id}` }, onClick: () => ctx.act.startEdit(section.id) }),
            button('Remove', { iconName: 'x', attrs: { 'data-key': `remove-suggestion-${item.id}` }, onClick: () => ctx.act.transition(item.id, 'dismissed') })) : null,
        item.state === 'interpreted' ? readBackActions(ctx, item, 'card') : null);
}

/**
 * Unified diff lines with a marker and a spoken prefix on every added and removed line, or
 * null when there are none.
 *
 * @param {string} text
 * @param {string} label
 */
export function diffView(text, label) {
    const lines = (text || '').split('\n').filter((line, index, all) => line !== '' || index < all.length - 1);
    if (!lines.length) return null;
    return h('div', { class: 'diff', role: 'region', tabindex: '0', 'aria-label': label },
        lines.map((line) => {
            const type = line.startsWith('@@') ? 'hunk' : line.startsWith('+') ? 'add' : line.startsWith('-') ? 'del' : 'ctx';
            const marker = type === 'add' ? '+' : type === 'del' ? '−' : type === 'hunk' ? '' : ' ';
            return h('div', { class: ['diff-line', `is-${type}`] },
                type === 'add' ? sr('Added: ') : type === 'del' ? sr('Removed: ') : null,
                h('span', { class: 'diff-marker', 'aria-hidden': 'true', text: marker }),
                h('span', { class: 'diff-code', text: type === 'hunk' ? line : line.slice(1) }));
        }));
}

function editor(ctx, section) {
    const state = ctx.ui.editing;
    const textareaId = `edit-${section.id}`;
    const showPreview = state.mode === 'preview';
    const updating = Boolean(state.suggestionId);
    const tabs = h('div', { class: 'edit-tabs', role: 'tablist', 'aria-label': `Suggest an edit to ${section.title}` },
        ['write', 'preview'].map((mode) => h('button', {
            type: 'button', role: 'tab', class: 'edit-tab', 'aria-selected': String(state.mode === mode), tabindex: state.mode === mode ? '0' : '-1',
            onclick: () => ctx.act.setEditMode(mode),
            onkeydown: (event) => {
                if ((event.key === 'ArrowRight' || event.key === 'ArrowLeft') && !event.altKey && !event.ctrlKey && !event.metaKey) {
                    ctx.act.setEditMode(mode === 'write' ? 'preview' : 'write');
                }
            },
        }, mode === 'write' ? 'Write' : 'Preview')));
    const area = h('textarea', { id: textareaId, class: 'edit-area', rows: String(Math.min(18, Math.max(6, state.draft.split('\n').length + 2))), spellcheck: 'true', oninput: (event) => ctx.act.setDraft(event.target.value) });
    area.value = state.draft;
    const conflict = state.conflict
        ? h('div', { class: 'notice tone-attention', role: 'alert', tabindex: '-1', id: `conflict-${section.id}` },
            h('p', { class: 'notice-title' }, icon('alert'), 'This section changed while you were editing.'),
            state.compare ? h('div', { class: 'compare' },
                h('div', null, h('h4', { text: 'The section now' }), h('div', { class: 'prose' }, md(ctx, state.conflict.markdown))),
                h('div', null, h('h4', { text: 'Your suggestion' }), h('div', { class: 'prose' }, md(ctx, state.draft)))) : null,
            h('div', { class: 'btn-row' },
                button(state.compare ? 'Hide comparison' : 'Compare', { onClick: () => ctx.act.toggleCompare() }),
                button('Keep my suggestion', { kind: 'primary', onClick: () => ctx.act.keepMine() }),
                button('Start from the new text', { onClick: () => ctx.act.useTheirs() })))
        : null;
    return h('div', { class: 'editor' },
        conflict,
        tabs,
        showPreview ? h('div', { class: 'prose preview-pane', role: 'tabpanel', 'aria-label': 'Preview' }, md(ctx, state.draft)) : h('div', { role: 'tabpanel', 'aria-label': 'Write' }, h('label', { class: 'visually-hidden', for: textareaId, text: `Your version of ${section.title}, in Markdown` }), area),
        state.confirmDiscard
            ? h('div', { class: 'notice tone-attention discard-confirm', role: 'group', 'aria-labelledby': `discard-${section.id}` },
                h('p', { class: 'notice-title', id: `discard-${section.id}` }, icon('alert'), 'Discard your unsaved changes?'),
                h('div', { class: 'btn-row' },
                    button('Keep editing', { kind: 'primary', attrs: { 'data-key': 'keep-editing' }, onClick: () => ctx.act.keepEditing() }),
                    button('Discard changes', { attrs: { 'data-key': 'discard-changes' }, onClick: () => ctx.act.cancelEdit() })))
            : h('div', { class: 'btn-row' },
                button(state.saving ? 'Saving' : updating ? 'Update suggestion' : 'Add suggestion', { kind: 'primary', iconName: 'check', disabled: state.saving, attrs: { 'data-key': 'save-edit' }, onClick: () => ctx.act.saveEdit() }),
                button('Cancel', { attrs: { 'data-key': 'cancel-edit' }, onClick: () => ctx.act.requestCancelEdit() }),
                h('span', { class: 'meta', text: `Your suggestion waits in Review and send. ${ctx.data.session.source?.kind === 'rpi' ? 'The file' : 'The document'} changes when the agent applies it.` })));
}

/** Evidence chips with an expandable detail list directly below them. */
export function evidenceChips(ctx, rowKey, ids) {
    if (!ids?.length) {
        return null;
    }
    const regionId = `ev-${rowKey}`;
    const open = ids.filter((id) => ctx.ui.openEvidence.has(`${rowKey}:${id}`));
    const chips = h('div', { class: 'evidence-chips' }, h('span', { class: 'meta', text: 'Evidence' }),
        ids.map((id) => {
            const expanded = ctx.ui.openEvidence.has(`${rowKey}:${id}`);
            return h('button', {
                type: 'button', class: ['id-chip', 'is-link', 'evidence-chip', expanded ? 'is-open' : null], 'aria-expanded': String(expanded), 'aria-controls': regionId,
                dataset: { preview: id }, onclick: () => ctx.act.toggleEvidence(rowKey, id),
            }, id, icon('file', { className: 'icon-inline chip-icon' }));
        }));
    const details = h('div', { class: 'evidence-details', id: regionId, hidden: open.length === 0 },
        open.map((id) => {
            const item = ctx.find(id);
            if (!item) return h('p', { class: 'meta', text: `${id} is not in the evidence log.` });
            return h('div', { class: 'evidence-detail' },
                h('p', null, idChip(id, ctx.act.navigate), ' ', mdInline(ctx, item.claim, { doc: 'research' })),
                h('div', { class: 'evidence-meta' },
                    evidenceSource(ctx, item),
                    h('span', { class: 'evidence-facts' },
                        item.confidence ? badge(confidenceMeta(item.confidence), { prefix: 'Confidence', strong: true }) : null,
                        item.retrieved ? h('span', { class: 'meta', text: `Retrieved ${item.retrieved}` }) : null)));
        }));
    return h('div', { class: 'evidence' }, chips, details);
}

/** Linear trace: question to finding to decision to task to change to review finding. */
export function traceStrip(ctx, id) {
    const chain = (ctx.data.view.traces[id] ?? []).filter((step) => ctx.find(step));
    if (chain.length < 2) {
        return null;
    }
    return h('nav', { class: 'trace', 'aria-label': `Trace for ${id}` },
        h('span', { class: 'trace-label' }, icon('nodes'), 'Trace'),
        h('ol', null, chain.map((step, index) => h('li', null,
            index > 0 ? icon('chevron', { className: 'trace-sep' }) : null,
            step === id ? h('span', { class: 'id-chip is-current', 'aria-current': 'location', text: step }) : idChip(step, ctx.act.navigate)))));
}

/** One voice in the read-back exchange. */
export function voice(kind, label, children, options = {}) {
    return h('div', { class: ['voice', `voice-${kind}`, options.reveal ? 'is-reveal' : null] },
        h('p', { class: 'voice-label' }, icon(kind === 'agent' ? 'sparkle' : 'person'), label, options.meta ? h('span', { class: 'meta', text: ` · ${options.meta}` }) : null, options.reveal ? h('span', { class: 'badge tone-accent new-badge', text: 'New' }) : null),
        h('div', { class: 'voice-body' }, children));
}

/** The choice that answers in the person's own words; it is never one of the decision's options. */
export const OWN_ANSWER = 'your-own';

function optionList(ctx, decision, name, selected, onChange, exclude, own = null) {
    const ownId = `${name}-${OWN_ANSWER}`;
    const ownChoice = own ? h('label', { class: ['option', 'option-own', selected === OWN_ANSWER ? 'is-selected' : null], for: ownId },
        h('input', { type: 'radio', name, id: ownId, value: OWN_ANSWER, checked: selected === OWN_ANSWER, onchange: () => onChange(OWN_ANSWER) }),
        h('span', { class: 'option-body' }, h('span', { class: 'option-label', text: own.label }), h('span', { class: 'option-consequence', text: own.hint }))) : null;
    return h('fieldset', { class: 'options' },
        h('legend', { class: 'visually-hidden', text: decision.question || decision.title }),
        decision.options.filter((option) => option.id !== exclude).map((option) => {
            const id = `${name}-${option.id}`;
            const input = h('input', { type: 'radio', name, id, value: option.id, checked: selected === option.id, onchange: () => onChange(option.id) });
            return h('label', { class: ['option', selected === option.id ? 'is-selected' : null], for: id },
                input,
                h('span', { class: 'option-body' },
                    h('span', { class: 'option-label' }, option.label, option.recommended ? h('span', { class: 'badge tone-accent rec-tag' }, icon('sparkle'), 'Recommended') : null),
                    option.consequence ? h('span', { class: 'option-consequence', text: option.consequence }) : null,
                    option.recommended && option.why ? h('span', { class: 'option-why', text: `Why: ${option.why}` }) : null));
        }),
        ownChoice);
}

/**
 * Decision card for every status: needs input, answered with read-back, agent decided
 * with override, and resolved. A decision without options takes an answer in the user's
 * words; an agent decision without alternatives takes an override in the user's words.
 *
 * @param {any} ctx
 * @param {any} decision
 */
export function decisionCard(ctx, decision) {
    const session = ctx.data.session;
    const feedback = decision.feedbackId ? session.feedback.find((item) => item.id === decision.feedbackId) : null;
    const chosen = decision.options.find((option) => option.id === decision.chosen);
    const initial = { optionId: decision.options.find((o) => o.recommended)?.id ?? null, note: '' };
    const draft = ctx.ui.decisionDrafts.get(decision.id) ?? initial;
    // Handlers read the stored draft so a note typed before choosing an option is kept.
    const update = (patch) => ctx.act.setDecisionDraft(decision.id, { ...(ctx.ui.decisionDrafts.get(decision.id) ?? initial), ...patch });
    const current = () => ctx.ui.decisionDrafts.get(decision.id) ?? initial;
    const head = h('header', { class: 'card-head' },
        icon('signpost', { className: 'card-icon' }),
        h('span', { class: 'id-chip', text: decision.ref ?? decision.id }),
        h('h4', { class: 'card-title', text: decision.title }),
        badge(known(DECISION_STATUS, decision.status)));
    const owner = h('p', { class: 'card-owner meta' }, decision.owner === 'user' ? 'Your decision' : "The agent's decision", ` · ${PHASE_META[decision.phase]?.label ?? decision.phase}`);
    const parts = [head, owner];
    const evidence = evidenceChips(ctx, `dec-${decision.id}`, decision.evidence);
    const submitKey = `submit-${decision.id}`;
    // In an earlier document, a decision shows what was decided, without answering or overriding.
    if (ctx.readOnly) {
        parts.push(
            decision.question && decision.question !== decision.title ? h('p', { class: 'card-question', text: decision.question }) : null,
            chosen ? h('p', { class: 'resolved-line' }, icon('check', { className: 'tone-success-fg' }), h('span', null, 'Chosen: ', h('strong', { text: chosen.label }))) : null,
            decision.rationale ? h('p', null, mdInline(ctx, decision.rationale, { doc: decision.phase })) : null,
            evidence);
        return withLabel(h('article', { class: ['card', 'decision', `is-${decision.status}`], id: `card-${decision.id}`, dataset: { item: decision.id }, tabindex: '-1' }, parts.filter(Boolean)), decision);
    }

    if (decision.status === 'needs-input') {
        const name = `decision-${decision.id}`;
        const noteId = `${name}-note`;
        const hasOptions = decision.options.length > 0;
        const ownWords = !hasOptions || draft.optionId === OWN_ANSWER;
        parts.push(
            decision.question && decision.question !== decision.title ? h('p', { class: 'card-question', text: decision.question }) : null,
            decision.context ? h('div', { class: 'card-context prose' }, md(ctx, decision.context)) : null,
            hasOptions ? optionList(ctx, decision, name, draft.optionId, (optionId) => update({ optionId }), undefined, { label: 'Your own answer', hint: 'Write it in the box below.' }) : null,
            evidence,
            decision.impact ? h('p', { class: 'card-impact' }, icon('arrow-right'), h('span', null, h('strong', { text: 'If you answer: ' }), mdInline(ctx, decision.impact, { doc: decision.phase }))) : null,
            h('label', { class: 'field-label', for: noteId, text: ownWords ? 'Your answer' : 'Add a note (optional)' }),
            h('textarea', { id: noteId, class: 'note', rows: ownWords ? '3' : '2', 'aria-required': ownWords ? 'true' : undefined, oninput: (event) => update({ note: event.target.value }) }, draft.note),
            h('div', { class: 'btn-row' },
                button('Answer', { kind: 'primary', iconName: 'check', disabled: ownWords ? !draft.note.trim() : !draft.optionId, attrs: { 'data-key': submitKey, 'data-needs-text': ownWords ? 'true' : undefined }, onClick: () => ctx.act.answer(decision.id, 'answer', ownWords ? { optionId: null, note: current().note } : current()) }),
                h('span', { class: 'meta', text: 'Waits in Review and send' })));
    } else if (decision.status === 'decided' || decision.status === 'override-pending') {
        const overriding = ctx.ui.overrides.has(decision.id);
        const pending = decision.status === 'override-pending' ? feedback : null;
        // While an override waits, the agent's own choice stays on the card above it.
        const agentChoice = pending?.previousChosen !== undefined && pending?.previousChosen !== null ? decision.options.find((option) => option.id === pending.previousChosen) : chosen;
        const said = [
            agentChoice && agentChoice.label !== decision.title ? h('p', null, h('strong', { text: agentChoice.label })) : null,
            decision.rationale ? h('p', null, mdInline(ctx, decision.rationale, { doc: decision.phase })) : null,
        ].filter(Boolean);
        parts.push(said.length ? voice('agent', 'Agent decided', said) : null, evidence);
        const alternatives = decision.options.filter((option) => option.id !== agentChoice?.id);
        if (pending) {
            parts.push(readBack(ctx, decision, pending, 'Your override'));
        } else if (overriding) {
            const name = `override-${decision.id}`;
            const noteId = `${name}-note`;
            const ownWords = alternatives.length === 0 || draft.optionId === OWN_ANSWER;
            parts.push(
                alternatives.length ? h('p', { class: 'card-question', text: 'Choose a different option, or say what to do instead:' }) : null,
                alternatives.length ? optionList(ctx, decision, name, draft.optionId === decision.chosen ? null : draft.optionId, (optionId) => update({ optionId }), decision.chosen, { label: 'Something else', hint: 'Say what the agent should do instead in the box below.' }) : null,
                h('label', { class: 'field-label', for: noteId, text: ownWords ? 'What should the agent do instead?' : 'Why (optional)' }),
                h('textarea', { id: noteId, class: 'note', rows: ownWords ? '3' : '2', 'aria-required': ownWords ? 'true' : undefined, oninput: (event) => update({ note: event.target.value }) }, draft.note),
                h('div', { class: 'btn-row' },
                    button('Save override', { kind: 'primary', disabled: ownWords ? !draft.note.trim() : !draft.optionId || draft.optionId === decision.chosen, attrs: { 'data-key': submitKey, 'data-needs-text': ownWords ? 'true' : undefined }, onClick: () => ctx.act.answer(decision.id, 'override', ownWords ? { optionId: null, note: current().note } : current()) }),
                    button('Cancel', { onClick: () => ctx.act.toggleOverride(decision.id) })));
        } else {
            parts.push(h('div', { class: 'btn-row' }, button('Override', { iconName: 'undo', attrs: { 'data-key': `override-${decision.id}` }, onClick: () => ctx.act.toggleOverride(decision.id) })));
        }
    } else if (decision.status === 'answered' && feedback) {
        parts.push(readBack(ctx, decision, feedback, 'You'));
    } else {
        const history = feedback ? readBack(ctx, decision, feedback, 'You', { compact: true }) : null;
        const outcome = chosen?.label ?? (feedback?.text ? `“${feedback.text}”` : null);
        parts.push(h('p', { class: 'resolved-line' }, icon('check', { className: 'tone-success-fg' }), h('span', null, outcome ? ['Resolved: ', h('strong', { text: outcome })] : 'Resolved', decision.impact ? [' · ', mdInline(ctx, decision.impact, { doc: decision.phase })] : '')),
            history ? disclosure(ctx, `history-${decision.id}`, 'history', 'How this was decided', history) : null,
            feedback && (feedback.state === 'applied' || feedback.state === 'interpreted') ? readBackActions(ctx, feedback, 'card') : null);
    }
    return withLabel(h('article', { class: ['card', 'decision', `is-${decision.status}`], id: `card-${decision.id}`, dataset: { item: decision.id }, tabindex: '-1' }, parts), decision);
}

function withLabel(article, decision) {
    const title = article.querySelector('.card-title');
    if (title) {
        title.id = `card-${decision.id}-t`;
        article.setAttribute('aria-labelledby', title.id);
    }
    return article;
}

/** The two-voice read-back for a decision's answer or override. */
export function readBack(ctx, decision, feedback, youLabel, options = {}) {
    const origin = feedback.kind === 'correction' ? ctx.data.session.feedback.find((item) => item.id === feedback.correctionOf) : null;
    const chosen = decision.options.find((option) => option.id === (feedback.optionId ?? origin?.optionId));
    const fresh = ctx.ui.revealed.has(feedback.id);
    const parts = [];
    if (origin && !options.compact) {
        parts.push(disclosure(ctx, `exchange-${origin.id}`, 'history', 'Earlier exchange', readBack(ctx, decision, origin, origin.kind === 'override' ? 'Your override' : 'You', { compact: true })));
    }
    parts.push(origin
        ? voice('user', 'Your correction', [chosen ? h('p', null, 'For ', h('strong', { text: chosen.label })) : null, h('p', { text: `“${feedback.text}”` })], { meta: FEEDBACK_STATE[feedback.state]?.label })
        : voice('user', youLabel, [chosen?.label ?? feedback.optionLabel ? h('p', null, h('strong', { text: chosen?.label ?? feedback.optionLabel })) : null, feedback.text ? h('p', { text: `“${feedback.text}”` }) : null], { meta: FEEDBACK_STATE[feedback.state]?.label }));
    if (feedback.interpretation) {
        parts.push(voice('agent', 'Agent understood', [h('p', { text: feedback.interpretation.text }), feedback.interpretation.effect ? h('p', { class: 'effect' }, icon('arrow-right'), feedback.interpretation.effect) : null], { reveal: fresh }));
    } else if (!options.compact && (feedback.state === 'queued' || feedback.state === 'sent')) {
        const words = feedback.state === 'queued'
            ? queuedForAgent(feedback) ? 'Queued for the agent. It collects this at its next checkpoint.' : 'Not sent yet. It goes to the agent when you send or queue it with Review and send.'
            : feedback.pickedUpAt ? 'The agent has it and will read back how it understood this.' : 'Sent. The agent will read back how it understood this.';
        parts.push(h('p', { class: 'waiting meta' }, icon(stageOf(ctx, feedback).badge.icon), words));
        if (feedback.state === 'queued') {
            const overriding = (origin ?? feedback).kind === 'override';
            parts.push(h('div', { class: 'btn-row' }, button(overriding ? 'Edit override' : 'Edit answer', { iconName: 'pencil', onClick: () => ctx.act.editAnswer(decision.id, feedback, origin) })));
        }
    }
    if (!options.compact && (feedback.state === 'interpreted' || feedback.state === 'applied')) {
        parts.push(readBackActions(ctx, feedback, 'card'));
    }
    return h('div', { class: 'readback' }, parts);
}

/** A comment or other feedback shown in a row margin. */
export function marginNote(ctx, item) {
    const kind = FEEDBACK_KIND[item.kind] ?? FEEDBACK_KIND.comment;
    return h('article', { class: ['card', 'note-card'], dataset: { item: item.id } },
        h('header', { class: 'card-head' }, icon(kind.icon, { className: 'card-icon' }), h('span', { class: 'id-chip', text: item.id }), h('h4', { class: 'card-title', text: kind.label }), badge(FEEDBACK_STATE[item.state])),
        item.target?.quote ? h('blockquote', { class: 'note-quote' }, item.target.part ? h('span', { class: 'note-part', text: `${item.target.part.charAt(0).toUpperCase()}${item.target.part.slice(1)}` }) : null, h('span', { text: item.target.quote })) : null,
        voice('user', 'You', h('p', { text: item.text }), { meta: null }),
        item.interpretation ? voice('agent', 'Agent understood', [h('p', { text: item.interpretation.text }), item.interpretation.effect ? h('p', { class: 'effect' }, icon('arrow-right'), item.interpretation.effect) : null], { reveal: ctx.ui.revealed.has(item.id) }) : null,
        item.state === 'interpreted' || item.state === 'applied' ? readBackActions(ctx, item, 'card') : null,
        item.createdAt ? h('p', { class: 'meta' }, timeEl(item.createdAt, ctx.now)) : null);
}

/**
 * Correct this, for an item the agent read back, or the prefilled correction field when it is
 * open here. A correction is a new item that names the one it corrects and waits to be sent.
 *
 * @param {any} ctx
 * @param {any} item feedback item the agent read back
 * @param {'card' | 'row'} where the decision card or margin note, or the steering feedback row
 */
function readBackActions(ctx, item, where) {
    const open = ctx.ui.corrections.get(item.id);
    if (open && open.where === where) {
        const fieldId = `${where === 'row' ? 'steer-correct' : 'correct'}-${item.id}`;
        return h('div', { class: 'correction' },
            h('label', { class: 'field-label', for: fieldId, text: 'What did you mean?' }),
            h('textarea', { id: fieldId, class: 'note', rows: '3', oninput: (event) => ctx.act.setCorrection(item.id, event.target.value) }, open.text),
            h('div', { class: 'btn-row' },
                button('Save correction', { kind: 'primary', iconName: 'check', attrs: { 'data-key': `send-correction-${item.id}` }, onClick: () => ctx.act.transition(item.id, 'corrected', { correction: ctx.ui.corrections.get(item.id)?.text ?? '' }) }),
                button('Cancel', { attrs: { 'data-key': `cancel-correction-${item.id}` }, onClick: () => ctx.act.toggleCorrection(item.id, null) })));
    }
    return h('div', { class: 'btn-row' },
        button('Correct this', { iconName: 'undo', title: `Tell the agent what you meant by ${item.id}; the correction waits in Review and send`, attrs: { 'data-key': `correct-${where}-${item.id}` }, onClick: () => ctx.act.toggleCorrection(item.id, item.text ?? '', where) }));
}

/** Simple accessible table inside a scrollable well. */
export function table(caption, headers, rows, options = {}) {
    return h('div', { class: 'table-well', tabindex: '0', role: 'region', 'aria-label': `${caption} table` },
        h('table', { class: ['data-table', options.className] },
            h('caption', { class: 'visually-hidden', text: caption }),
            h('thead', null, h('tr', null, headers.map((header) => h('th', { scope: 'col', text: header })))),
            h('tbody', null, rows.map((cells) => h('tr', null, cells.map((cell) => h('td', null, cell)))))));
}

/** Matches the model's holds: a send holds its items for up to 10 minutes, and a handoff to another session until it settles. */
const isSending = (ctx, item) => item.state === 'queued' && (Boolean(item.handoff) || (Boolean(item.deliveringSince) && ctx.now - Date.parse(item.deliveringSince) < 10 * 60 * 1000));
/** Matches HANDOFF_HOLD_MS in lib/model.mjs: after an hour, a handoff that no canvas confirmed can be discarded. */
const HANDOFF_HOLD_MS = 60 * 60 * 1000;
/** Matches the model's expired handoffs: still held, so never sent again from here, and only discarded. */
const isHandoffExpired = (ctx, item) => item.state === 'queued' && Boolean(item.handoff) && Boolean(item.deliveringSince) && ctx.now - Date.parse(item.deliveringSince) >= HANDOFF_HOLD_MS;
/** Matches the model's uncertain items: a queued item whose delivery may have reached its session. Such items are only discarded. */
const isUncertain = (item) => item.state === 'queued' && Boolean(item.deliveryUncertainAt);
/** A sent item that this canvas's session relayed through its chat, and that the chat's agent has not picked up yet. */
const isRelayPending = (item, own) => item.state === 'sent' && item.route === 'relay' && !item.pickedUpAt && Boolean(own) && item.relayedVia === own;
const SENDING = Object.freeze({ icon: 'send', label: 'Sending', tone: 'accent' });
const NOT_CONFIRMED = Object.freeze({ icon: 'alert', label: 'Not confirmed', tone: 'attention' });
const QUEUED = Object.freeze({ icon: 'clock', label: 'Queued for the agent', tone: 'agent' });
const HAS_IT = Object.freeze({ icon: 'sparkle', label: 'The agent has it', tone: 'agent' });
const MAY_HAVE_BEEN_SENT = Object.freeze({ icon: 'alert', label: 'May have been sent', tone: 'attention' });
const DELIVERY_WORDS = Object.freeze({ send: 'as a chat message', queue: 'collected by the agent', attach: 'attached to a message' });
const PICKUP_WORDS = Object.freeze({ steering: 'at its next step', idle: 'in a new turn', queued: 'after its turn', collected: 'collected from the canvas' });
/** How a sent item reached its session: straight to the session's canvas, or relayed through this chat or the sending session's chat. */
function routeWords(ctx, item) {
    if (item.route === 'inbox') return 'direct to its session';
    if (item.route !== 'relay') return null;
    return item.relayedVia && item.relayedVia === ctx.data.ownSessionId ? 'relayed through this chat' : "relayed through the sending session's chat";
}

/**
 * The chat that may hold an uncertain item's message, in words: this chat, the chat of the session
 * the canvas sends to, another session's chat, or, when unknown, the chat it went to.
 *
 * @param {any} data the page state
 * @param {string | null | undefined} chat the Copilot session ID the item records
 */
function uncertainChat(data, chat) {
    if (!chat) return 'the chat it went to';
    if (chat === data.ownSessionId) return 'this chat';
    if (chat === data.delivery?.sessionId) return `the chat in ${routeName(data.delivery)}`;
    return `the chat in session ${String(chat).slice(0, 8)}`;
}
/** How long another session's canvas has to take a hand-off before this chat's agent forwards it. Matches the server's claim window. */
const CLAIM_WINDOW_SECONDS = 20;
const joinWords = (...parts) => parts.filter(Boolean).join(', ') || null;

/**
 * Where an item is and since when: its badge, the time it got there, and a few words on how.
 * Not sent, Queued for the agent, Sent, The agent has it, then Read back, Corrected, or Removed.
 * An item whose delivery may have reached its session shows May have been sent until it is discarded,
 * and a handoff that no canvas confirmed within its hold shows Not confirmed.
 *
 * @param {any} ctx
 * @param {any} item
 * @returns {{ badge: { icon: string, label: string, tone: string }, at: string | null, words: string | null }}
 */
export function stageOf(ctx, item) {
    if (isUncertain(item)) return { badge: MAY_HAVE_BEEN_SENT, at: item.deliveryUncertainAt, words: `check ${uncertainChat(ctx.data, item.uncertainIn)}; not sent again` };
    if (isHandoffExpired(ctx, item)) return { badge: NOT_CONFIRMED, at: item.deliveringSince, words: 'handed off; no canvas has confirmed it' };
    if (isSending(ctx, item)) return { badge: SENDING, at: item.deliveringSince, words: null };
    if (item.state === 'queued') {
        return queuedForAgent(item)
            ? { badge: QUEUED, at: item.queuedForAgentAt ?? null, words: "for the agent's next checkpoint" }
            : { badge: FEEDBACK_STATE.queued, at: item.updatedAt ?? item.createdAt ?? null, words: null };
    }
    if (item.state === 'sent') {
        const route = routeWords(ctx, item);
        return item.pickedUpAt
            ? { badge: HAS_IT, at: item.pickedUpAt, words: joinWords(PICKUP_WORDS[item.pickedUpHow], route) }
            : { badge: FEEDBACK_STATE.sent, at: item.sentAt ?? item.updatedAt ?? null, words: joinWords(DELIVERY_WORDS[item.delivery], route) };
    }
    if (item.state === 'interpreted') return { badge: FEEDBACK_STATE.interpreted, at: item.interpretation?.at ?? item.updatedAt ?? null, words: 'the change is not made yet' };
    if (item.state === 'corrected') {
        const follow = ctx.data.session.feedback.find((entry) => entry.correctionOf === item.id);
        return { badge: FEEDBACK_STATE.corrected, at: item.updatedAt ?? null, words: follow ? `your correction is ${follow.id}` : null };
    }
    return { badge: FEEDBACK_STATE[item.state] ?? FEEDBACK_STATE.queued, at: item.updatedAt ?? item.createdAt ?? null, words: null };
}

const SKILL_VERB = Object.freeze({ request: 'Request', disable: 'Disable', skip: 'Skip' });

/** Clean, non-wrapping summary for workflow directive feedback items (drops redundant `(rpi-*)` tags). */
export function directiveSummary(item) {
    if (item.kind === 'skill-control' && item.skill) {
        const meta = OPTIONAL_SKILL_UI[item.skill];
        const verb = SKILL_VERB[item.action] ?? 'Disable';
        return { title: `${meta?.label ?? item.skill}: ${verb}`, detail: '' };
    }
    if (item.kind === 'workflow-pref' && item.phase) {
        const phaseLabel = PHASE_META[item.phase]?.label ?? item.phase;
        const parts = [];
        if (item.executionTarget) parts.push(EXECUTION_TARGET_META[item.executionTarget]?.label ?? item.executionTarget);
        if (item.subagents) parts.push(EXECUTION_SUBAGENT_META[item.subagents]?.label ?? item.subagents);
        const title = parts.length ? `${phaseLabel}: ${parts.join(', ')}` : `${phaseLabel} preference`;
        const detail = [item.model ? `Model: ${item.model}` : null, item.note || null].filter(Boolean).join(' · ');
        return { title, detail };
    }
    if (item.kind === 'save-instructions' && item.destination) {
        const dest = item.destination === 'agents-md' ? 'AGENTS.md' : 'RPI skill';
        return { title: `Save to ${dest}`, detail: item.summary ?? '' };
    }
    return null;
}

/** What a feedback item is about, as the steering panel and the send dialog name it. */
function feedbackTarget(ctx, item) {
    if (!item.target) return null;
    const decision = item.target.type === 'decision' ? ctx.data.session.decisions.find((candidate) => candidate.id === item.target.id) : null;
    // A namespaced decision such as plan.D1 shows its artifact ID and phase.
    const scoped = decision?.ref && decision.ref !== decision.id ? { label: decision.ref } : {};
    const section = item.target.type === 'section' ? ctx.data.session.sections[item.target.id] : null;
    if (section) {
        return h('span', null, ' to ', h('strong', { text: section.title }), ` in ${PHASE_META[section.doc]?.label ?? section.doc}`, item.target.part ? `, ${item.target.part}` : null);
    }
    // A plain ID names its phase in parentheses, as other loops' items do in Review and send.
    const phase = scoped.label ? null : PHASE_META[item.target.phase]?.label ?? null;
    return h('span', null, ' about ', ctx.resolve(item.target.id) ? idChip(item.target.id, ctx.act.navigate, scoped) : h('span', { class: 'id-chip', text: scoped.label ?? item.target.id }), scoped.label ? ` in ${PHASE_META[decision.phase]?.label ?? decision.phase}` : null, phase ? ` (${phase})` : null, item.target.part ? `, ${item.target.part}` : null);
}

/** Matches EDITABLE_KINDS in lib/model.mjs: kinds whose words change here; the rest change where they were made. */
const EDITABLE_KINDS = new Set(['comment', 'task-request', 'correction', 'answer', 'override', 'skill-control', 'workflow-pref', 'save-instructions']);

/** A second press within this time is a double click, not a decision. */
export const CONFIRM_GUARD_MS = 500;

/**
 * What a press on a second-press button does: the first press arms it, a press inside the guard
 * after arming is ignored, and a later press confirms.
 *
 * @param {{ key: string, at: number } | null | undefined} armed The button armed now, if any.
 * @param {string} key The pressed button's key.
 * @param {number} now The press time in milliseconds.
 * @returns {'arm' | 'ignore' | 'confirm'}
 */
export function confirmPress(armed, key, now) {
    if (armed?.key !== key) return 'arm';
    return now - armed.at < CONFIRM_GUARD_MS ? 'ignore' : 'confirm';
}

/**
 * A button that acts on a deliberate second press. The first press arms it: it becomes a
 * question that names what goes, in the danger tone, and keeps focus. The app ignores
 * presses for half a second after arming and repeated keys, and disarms it after four
 * seconds, on Escape, or when focus leaves it.
 *
 * @param {any} ctx
 * @param {{ key: string, label: string, armedLabel: string, hideLabel?: boolean, onConfirm: () => unknown }} options
 */
export function confirmButton(ctx, { key, label, armedLabel, hideLabel = false, onConfirm }) {
    const armed = ctx.ui.confirm?.key === key;
    const compact = hideLabel && !armed;
    return h('button', {
        type: 'button',
        class: ['btn', 'btn-confirm', armed ? 'is-armed' : null, compact ? 'btn-icon' : null],
        dataset: { key },
        title: compact ? label : undefined,
        onclick: () => ctx.act.pressConfirm(key, onConfirm, armedLabel),
        onkeydown: (event) => {
            if (event.repeat && (event.key === 'Enter' || event.key === ' ')) {
                event.preventDefault();
            } else if (event.key === 'Escape' && armed) {
                event.preventDefault();
                event.stopPropagation();
                ctx.act.disarmConfirm(key);
            }
        },
        onblur: () => {
            if (armed) ctx.act.confirmBlurred(key);
        },
    }, icon('trash'), compact ? sr(label) : h('span', { text: armed ? armedLabel : label }));
}

/** Where an item is edited inline: the Review and send dialog or Your feedback. */
const editingHere = (ctx, where, taskId, item) => {
    const edit = ctx.ui.feedbackEdit;
    return Boolean(edit) && edit.where === where && edit.taskId === taskId && edit.id === item.id;
};

/** The inline editor for an unsent item's words, with Save and Cancel. */
function feedbackEditor(ctx, where, taskId, item) {
    const edit = ctx.ui.feedbackEdit;
    const base = `${where === 'dialog' ? 'review' : 'fb'}-edit-${taskId}-${item.id}`;
    const fieldId = `${base}-text`;
    const directiveKind = item.kind === 'skill-control' || item.kind === 'workflow-pref' || item.kind === 'save-instructions';
    const withOption = directiveKind || ((item.kind === 'answer' || item.kind === 'override') && Boolean(item.optionLabel));
    return h('div', { class: 'fb-editor' },
        h('label', { class: 'field-label', for: fieldId, text: directiveKind ? `Note for ${item.id} (optional)` : withOption ? `Why, for ${item.id} (optional)` : `Words of ${item.id}` }),
        h('textarea', { id: fieldId, class: 'note', rows: '3', 'aria-invalid': edit.error ? 'true' : undefined, 'aria-describedby': edit.error ? `${base}-error` : undefined, oninput: (event) => ctx.act.setFeedbackDraft(event.target.value) }, edit.text),
        edit.error ? h('p', { class: 'field-error', id: `${base}-error` }, icon('alert'), h('span', { text: `Not saved: ${edit.error} Your words are kept.` })) : null,
        h('div', { class: 'btn-row' },
            button(edit.saving ? 'Saving' : 'Save', { kind: 'primary', iconName: 'check', disabled: edit.saving, attrs: { 'data-key': `${base}-save` }, onClick: () => ctx.act.saveFeedbackEdit() }),
            button('Cancel', { attrs: { 'data-key': `${base}-cancel` }, onClick: () => ctx.act.cancelFeedbackEdit() })));
}

/**
 * Go to, Edit, and Discard for an item: Go to when it is about something in the canvas,
 * Edit and Discard while it has not been sent. `group` is its loop.
 *
 * @param {any} ctx
 * @param {'dialog' | 'steer'} where
 * @param {{ taskId: string, title: string, shown: boolean }} group
 * @param {any} item a feedback item, or another loop's summary of one
 */
export function feedbackActions(ctx, where, group, item) {
    const keyOf = (name) => (where === 'dialog' ? `review-${name}-${group.taskId}-${item.id}` : `fb-${name}-${item.id}`);
    // An item whose delivery may have reached its session, or whose handoff expired, is never sent again, so its only action is to discard it.
    if (isUncertain(item) || isHandoffExpired(ctx, item)) {
        return [confirmButton(ctx, { key: keyOf('discard'), label: 'Discard', armedLabel: `Discard ${item.id}?`, onConfirm: () => ctx.act.discardFeedback([{ taskId: group.taskId, id: item.id }]) })];
    }
    const reachable = Boolean(item.target?.id);
    // Another loop's summaries list only unsent items, so they carry no state.
    const unsent = item.state === undefined || (item.state === 'queued' && !isSending(ctx, item));
    const editable = group.shown ? EDITABLE_KINDS.has(item.kind) : item.editable === true;
    const elsewhere = group.shown ? '' : ` in ${group.title}`;
    const actions = [];
    if (reachable) {
        actions.push(button(`Go to ${item.id}`, { iconName: 'go-to', hideLabel: true, title: `Go to what ${item.id} is about${elsewhere}`, attrs: { 'data-key': keyOf('goto') }, onClick: () => ctx.act.goToFeedback(group.taskId, item) }));
    }
    // A suggested edit changes in its section's editor; a saved item of a kind the canvas no longer creates has nowhere to change.
    if (unsent && (editable || item.kind === 'edit')) {
        actions.push(button(`Edit ${item.id}`, { iconName: 'pencil', hideLabel: true, title: editable ? `Change the words of ${item.id}` : `Edit ${item.id} where you made it${elsewhere}`, attrs: { 'data-key': keyOf('edit') }, onClick: () => (editable ? ctx.act.startFeedbackEdit(where, group.taskId, item) : ctx.act.editInPlace(group.taskId, item)) }));
    }
    if (unsent) {
        actions.push(confirmButton(ctx, { key: keyOf('discard'), label: `Discard ${item.id}`, armedLabel: `Discard ${item.id}?`, hideLabel: true, onConfirm: () => ctx.act.discardFeedback([{ taskId: group.taskId, id: item.id }]) }));
    }
    return actions;
}

function feedbackRow(ctx, item, group) {
    const kind = FEEDBACK_KIND[item.kind] ?? FEEDBACK_KIND.comment;
    const actions = [];
    const sending = isSending(ctx, item);
    const queued = item.state === 'queued' && !sending && !isUncertain(item) && queuedForAgent(item);
    const editing = editingHere(ctx, 'steer', group.taskId, item);
    let readBack = null;
    if (queued) {
        actions.push(button('Take back', { iconName: 'undo', title: `Keep ${item.id} here instead of giving it to the agent at its next checkpoint`, attrs: { 'data-key': `take-back-${item.id}` }, onClick: () => ctx.act.takeBack(group.taskId, item) }));
    }
    if (item.state === 'interpreted' || item.state === 'applied') {
        if (item.target?.type === 'decision') {
            actions.push(button('Correct this', { iconName: 'undo', title: `Correct ${item.id} on its decision card; the correction waits in Review and send`, attrs: { 'data-key': `correct-row-${item.id}` }, onClick: () => ctx.act.openDecisionCorrection(item) }));
        } else {
            readBack = readBackActions(ctx, item, 'row');
        }
    }
    const stage = stageOf(ctx, item);
    const tools = feedbackActions(ctx, 'steer', group, item);
    const directive = directiveSummary(item);
    // An item that may have been sent, or whose handoff expired, has one labeled action, which sits with the row's buttons; the others are icon buttons beside the stage chip.
    const labeled = (isUncertain(item) || isHandoffExpired(ctx, item)) && !editing ? tools : [];
    const iconTools = labeled.length ? [] : tools;
    return h('li', { class: 'fb-item', dataset: { item: item.id } },
        h('div', { class: 'fb-head' },
            icon(kind.icon),
            directive
                ? h('span', { class: 'fb-kind fb-directive' }, h('strong', { text: directive.title }))
                : h('span', { class: 'fb-kind' }, kind.label, feedbackTarget(ctx, item)),
            badge(stage.badge),
            iconTools.length && !editing ? h('span', { class: 'fb-tools' }, iconTools) : null),
        directive?.detail ? h('p', { class: 'fb-text meta', text: excerpt(directive.detail, 160) }) : null,
        item.optionLabel ? h('p', { class: 'fb-text' }, h('strong', { text: item.optionLabel })) : null,
        editing ? feedbackEditor(ctx, 'steer', group.taskId, item) : item.text ? h('p', { class: 'fb-text', text: excerpt(item.text, 160) }) : null,
        item.interpretation ? h('p', { class: 'fb-interp' }, icon('sparkle'), h('span', { text: item.interpretation.text })) : null,
        h('p', { class: 'fb-meta meta' }, h('span', { class: 'id-chip', text: item.id }), ' ', timeEl(stage.at, ctx.now), stage.words ? ` · ${stage.words}` : ''),
        actions.length || labeled.length ? h('div', { class: 'btn-row' }, actions, labeled) : null,
        readBack);
}

const excerpt = (text, max) => (text.length > max ? `${text.slice(0, max - 1)}…` : text);

function steerSection(id, title, count, content, options = {}) {
    return h('section', { class: ['steer-section', options.className], 'aria-labelledby': `steer-${id}`, dataset: options.row ? { row: options.row } : undefined, tabindex: options.row ? '-1' : undefined },
        h('h3', { class: 'steer-title', id: `steer-${id}` }, options.iconName ? icon(options.iconName) : null, title, count !== null ? h('span', { class: 'count', text: String(count) }) : null),
        content);
}

/**
 * Isolation badge and concise model/effort chips for fresh-context execution (`critique`, `review`, or `refine`).
 *
 * @param {any} ctx
 * @param {'critique' | 'review' | 'refine'} scope
 */
export function freshContextBadges(ctx, scope) {
    const meta = ctx.data.session.executionMetadata;
    if (!meta) return [];
    const mode = scope === 'critique' ? meta.critiqueIsolation : scope === 'refine' ? meta.refineIsolation : meta.reviewIsolation;
    const isolation = mode && ISOLATION_META[mode] ? badge(ISOLATION_META[mode], { title: ISOLATION_META[mode].tip }) : null;
    const matches = (run) => {
        const skill = String(run?.skill ?? '').toLowerCase();
        const phase = String(run?.phase ?? '').toLowerCase();
        if (scope === 'critique') return skill.includes('critique') || (skill === 'rpi' && phase.includes('critique'));
        if (scope === 'refine') return skill.includes('refine') || (skill === 'rpi' && phase.includes('refine'));
        return skill === 'rpi-review' || (skill === 'rpi' && (phase === 'review' || phase === 'acceptance review'));
    };
    const seen = new Set();
    const runChips = [];
    for (const run of (meta.subagentRuns ?? []).filter(matches)) {
        const parts = [run.model, run.reasoningEffort, run.contextTier && run.contextTier !== 'default' ? run.contextTier : null].filter(Boolean);
        if (!parts.length) continue;
        const label = parts.join(' · ');
        if (seen.has(label)) continue;
        seen.add(label);
        const detail = [
            run.agent ? `Agent: ${run.agent}` : null,
            run.skill ? `Skill: ${run.skill}` : null,
            run.model ? `Model: ${run.model}` : null,
            run.reasoningEffort ? `Reasoning: ${run.reasoningEffort}` : null,
            run.contextTier ? `Context: ${run.contextTier}` : null,
            typeof run.isolated === 'boolean' ? (run.isolated ? 'Isolated fresh context' : 'Shared context') : null,
        ].filter(Boolean).join(' · ');
        runChips.push(h('span', { class: ['badge', 'tone-muted', 'subagent-chip'], title: detail || label }, icon('sparkle'), label));
    }
    return [isolation, ...runChips].filter(Boolean);
}

/**
 * Effective execution plan for one phase, overlaying any queued/sent `workflow-pref` directive on top of `session.executionPlan`.
 *
 * @param {any} ctx
 * @param {string} phase
 */
export function effectiveExecutionPlan(ctx, phase) {
    const base = ctx.data.session.executionPlan?.[phase] ?? { target: 'current-session', subagents: 'auto', model: null, note: null };
    const pending = ctx.data.view?.pendingWorkflowPrefs?.[phase] ?? null;
    return {
        target: pending?.target ?? base.target ?? 'current-session',
        subagents: pending?.subagents ?? base.subagents ?? 'auto',
        model: pending?.model !== undefined ? pending.model : (base.model ?? null),
        note: pending?.note !== undefined ? pending.note : (base.note ?? null),
        pending,
    };
}

/**
 * Clickable execution-plan preference buttons for a phase's context bar:
 * - Target button (`New session` / `Coordinator`) when non-default -> jumps to Execution select
 * - Subagents posture button (`Auto subagents` / `Always subagents` / `No subagents`) carrying any preferred model in its tooltip -> jumps to Subagents select
 * - `Custom instruction` button carrying the full phase instruction in its tooltip -> jumps to Phase instruction textarea
 *
 * @param {any} ctx
 * @param {string} phase
 */
export function executionPlanBadges(ctx, phase) {
    const plan = effectiveExecutionPlan(ctx, phase);
    const pending = Boolean(plan.pending);
    const badges = [];
    const prefButton = (meta, { title, key, field }) => h('button', {
        type: 'button',
        class: ['badge', 'badge-btn', `tone-${meta.tone}`],
        title: `${title} · Click to edit in Workflow preferences`,
        'aria-label': `${meta.label}: click to edit in Workflow preferences`,
        dataset: { key, prefField: field },
        onclick: () => ctx.act.openWorkflowPrefPhase?.(phase, field),
    }, icon(meta.icon), meta.label);

    if (plan.target && plan.target !== 'current-session') {
        const meta = EXECUTION_TARGET_META[plan.target];
        if (meta) {
            badges.push(prefButton(
                pending && plan.pending.target ? { ...meta, tone: 'user' } : meta,
                { title: pending && plan.pending.target ? `${meta.label} (pending)` : meta.tip, key: 'context-target', field: 'target' },
            ));
        }
    }
    const subKey = plan.subagents && EXECUTION_SUBAGENT_META[plan.subagents] ? plan.subagents : 'auto';
    const subMeta = EXECUTION_SUBAGENT_META[subKey];
    const subPending = pending && (plan.pending.subagents || plan.pending.model !== undefined);
    const subTip = [
        subMeta.tip,
        plan.model ? `Preferred model: ${plan.model}` : null,
        subPending ? '(pending)' : null,
    ].filter(Boolean).join(' · ');
    badges.push(prefButton(
        subPending ? { ...subMeta, tone: 'user' } : subMeta,
        { title: subTip, key: 'context-subagents', field: 'subagents' },
    ));
    if (plan.note) {
        const notePending = pending && plan.pending.note !== undefined;
        badges.push(prefButton(
            { icon: 'pencil', label: 'Custom instruction', tone: notePending ? 'user' : 'attention' },
            { title: `Phase instruction: ${plan.note}${notePending ? ' (pending)' : ''}`, key: 'context-instruction', field: 'note' },
        ));
    }
    return badges;
}

/**
 * Anchored Source file popover content: full unwrapped artifact path, Updated timestamp,
 * Copy path button, and optional Open in editor button.
 *
 * @param {any} ctx
 * @param {{ artifact?: string | null, updatedAt?: string | null }} record
 */
export function sourcePopoverContent(ctx, record) {
    const editor = ctx.data.editor ?? null;
    const isRpi = ctx.data.session.source?.kind === 'rpi';
    const full = record.updatedAt ? fullTime(record.updatedAt) : null;
    return [
        h('h3', { class: 'menu-title', id: 'sourcePopoverTitle', tabindex: '-1', text: 'Source file' }),
        record.artifact ? h('code', { class: 'source-popover-path', text: record.artifact }) : h('p', { class: 'meta', text: 'No artifact file recorded for this phase yet.' }),
        record.updatedAt
            ? h('p', { class: 'meta source-popover-updated', title: isRpi ? `The file last changed ${full}. The canvas reads it again whenever it changes.` : full },
                'Updated ', relTime(record.updatedAt, ctx.now), full ? ` · ${full}` : null)
            : null,
        record.artifact
            ? h('div', { class: 'btn-row source-popover-actions' },
                button('Copy path', { iconName: 'copy', attrs: { 'data-key': 'source-copy-path' }, onClick: () => ctx.act.copy(record.artifact) }),
                editor && isRpi ? button(`Open in ${editor.name}`, { iconName: 'file-code', attrs: { 'data-key': 'source-open-editor' }, onClick: () => ctx.act.openInEditor(record.artifact, null) }) : null)
            : null,
    ].filter(Boolean);
}

/**
 * One optional phase control rendered as a compact row inside Workflow preferences or contextual Plan/Review cards.
 *
 * @param {any} ctx
 * @param {string} skillKey
 * @param {{ prefix?: string }} [options]
 */
export function optionalSkillControl(ctx, skillKey, options = {}) {
    const meta = OPTIONAL_SKILL_UI[skillKey];
    if (!meta) return null;
    const { prefix = '' } = options;
    const entry = ctx.data.session.optionalSkills?.[skillKey] ?? { status: 'skipped', decidedBy: 'default', reason: null };
    const pending = ctx.data.view?.pendingSkillControls?.[skillKey] ?? null;
    const statusMeta = optionalSkillStatusMeta(entry);
    const reason = entry.reason || meta.summary;
    const artifacts = ctx.data.session.source?.artifacts ?? {};
    const isRpi = ctx.data.session.source?.kind === 'rpi';

    let pendingBadge = null;
    const actions = [];
    const sending = Boolean(pending) && isSending(ctx, pending);
    if (sending) {
        pendingBadge = badge(SENDING, { title: 'Sending optional phase directive to the agent' });
    } else if (!ctx.readOnly && pending?.state === 'queued') {
        const verb = SKILL_VERB[pending.action] ?? 'Disable';
        const where = pending.queuedForAgent ? "queued for the agent's next checkpoint" : 'waits in Review and send';
        const badgeMeta = pending.action === 'request'
            ? { icon: 'person', label: 'Pending: Request', tone: 'user' }
            : pending.action === 'skip'
                ? { icon: 'dash-circle', label: 'Pending: Skip', tone: 'attention' }
                : { icon: 'slash-circle', label: 'Pending: Disable', tone: 'attention' };
        pendingBadge = badge(badgeMeta, { title: `${meta.label}: ${verb} ${where}` });
        actions.push(button('Undo', {
            iconName: 'undo',
            className: 'skill-btn',
            title: `Undo pending ${pending.action} for ${meta.label}`,
            attrs: { 'data-key': `${prefix}skill-undo-${skillKey}`, 'aria-label': `Undo pending ${pending.action} for ${meta.label}` },
            onClick: () => ctx.act.undoSkillControl(skillKey, pending.id),
        }));
    } else if (pending && (pending.state === 'sent' || pending.state === 'interpreted')) {
        const verb = SKILL_VERB[pending.action] ?? 'Disable';
        pendingBadge = badge(
            { icon: 'send', label: `Sent: ${verb}`, tone: 'accent' },
            { title: 'Sent to the agent; waiting for state update' },
        );
    } else if (!ctx.readOnly) {
        if (entry.status === 'running') {
            actions.push(button('Skip', {
                iconName: 'dash-circle',
                className: 'skill-btn',
                title: `Skip active ${meta.label}`,
                attrs: { 'data-key': `${prefix}skill-skip-${skillKey}`, 'aria-label': `Skip ${meta.label}` },
                onClick: () => ctx.act.toggleOptionalSkill(skillKey, 'skip'),
            }));
        } else if (entry.status === 'skipped') {
            actions.push(button('Request', {
                iconName: 'plus',
                className: 'skill-btn',
                title: `Request ${meta.label}`,
                attrs: { 'data-key': `${prefix}skill-request-${skillKey}`, 'aria-label': `Request ${meta.label}` },
                onClick: () => ctx.act.toggleOptionalSkill(skillKey, 'request'),
            }));
        } else if (entry.status === 'disabled') {
            actions.push(button('Enable', {
                iconName: 'plus',
                className: 'skill-btn',
                title: `Enable ${meta.label}`,
                attrs: { 'data-key': `${prefix}skill-request-${skillKey}`, 'aria-label': `Enable ${meta.label}` },
                onClick: () => ctx.act.toggleOptionalSkill(skillKey, 'request'),
            }));
        } else if (entry.status === 'included' || entry.status === 'requested') {
            actions.push(button('Disable', {
                iconName: 'slash-circle',
                className: 'skill-btn',
                title: `Disable ${meta.label}`,
                attrs: { 'data-key': `${prefix}skill-disable-${skillKey}`, 'aria-label': `Disable ${meta.label}` },
                onClick: () => ctx.act.toggleOptionalSkill(skillKey, 'disable'),
            }));
        }
    }
    if (!sending) {
        if (skillKey === 'challenger' && artifacts.challenge) {
            actions.push(button('View', {
                iconName: 'file',
                className: 'skill-btn',
                title: `View ${artifacts.challenge}`,
                attrs: { 'data-key': `${prefix}skill-view-${skillKey}`, 'aria-label': 'View Challenge artifact' },
                onClick: () => ctx.act.openSource(artifacts.challenge, null),
            }));
        } else if (skillKey === 'research' && entry.status === 'completed' && ctx.ui.phase !== 'research') {
            actions.push(button('View', {
                iconName: 'go-to',
                className: 'skill-btn',
                attrs: { 'data-key': `${prefix}skill-view-${skillKey}`, 'aria-label': 'View Research phase' },
                onClick: () => ctx.act.setPhase('research'),
            }));
        } else if (skillKey === 'plan_critique' && entry.status === 'completed' && ctx.ui.phase !== 'plan') {
            actions.push(button('View', {
                iconName: 'go-to',
                className: 'skill-btn',
                attrs: { 'data-key': `${prefix}skill-view-${skillKey}`, 'aria-label': 'View Critique' },
                onClick: () => ctx.act.navigate('critique', 'plan'),
            }));
        } else if (skillKey === 'refine') {
            const hasRefinementSection = Boolean(ctx.data.session.sections?.['refinement-summary']);
            const hasRefinementPass = Boolean(ctx.data.session.review?.passes?.refinement);
            const hasRefineArtifact = Boolean(artifacts.refinement) || (entry.status === 'completed' && (hasRefinementSection || hasRefinementPass));
            if (hasRefineArtifact) {
                const openFile = !hasRefinementSection && Boolean(artifacts.refinement) && (isRpi || !hasRefinementPass);
                actions.push(button('View', {
                    iconName: openFile ? 'file' : 'go-to',
                    className: 'skill-btn',
                    title: openFile ? `View ${artifacts.refinement}` : 'View Refinement assessment',
                    attrs: { 'data-key': `${prefix}skill-view-${skillKey}`, 'aria-label': openFile ? 'View Refine artifact' : 'View Refine in Review' },
                    onClick: () => (openFile
                        ? ctx.act.openSource(artifacts.refinement, null)
                        : ctx.act.navigate(hasRefinementSection ? 'refinement-summary' : 'review-summary', 'review')),
                }));
            }
        }
    }

    const tooltip = [
        `${meta.label}: ${statusMeta.label}`,
        entry.reason ? `Reason: ${entry.reason}` : meta.summary,
    ].join(' — ');

    return h('div', {
        class: ['skill-row', `is-${entry.status}`, pending ? 'is-pending' : null],
        dataset: { skill: skillKey, skillStatus: entry.status },
        title: tooltip,
    },
    h('div', { class: 'skill-row-main' },
        h('div', { class: 'skill-row-top' },
            icon(meta.icon, { className: 'skill-chip-icon' }),
            h('span', { class: 'skill-chip-name', text: meta.label }),
            pendingBadge ?? badge(statusMeta, { title: entry.reason ?? undefined })),
        h('p', { class: 'skill-row-reason meta', text: reason })),
    actions.length ? h('div', { class: 'skill-chip-actions' }, actions) : null);
}

/**
 * Prominent Request research action bar rendered inside the Research phase view (works in any active phase).
 * Queues a `skill-control` (`skill: 'research'`, `action: 'request'`) with an optional topic note and notes
 * when already-completed downstream phases (`Plan`, `Implement`) will update with new findings.
 *
 * @param {any} ctx
 */
export function researchRequestBar(ctx) {
    if (ctx.readOnly) return null;
    const { session, view } = ctx.data;
    const entry = session.optionalSkills?.research ?? { status: 'skipped', decidedBy: 'default', reason: null };
    const pending = view?.pendingSkillControls?.research ?? null;
    const repeating = partialRepeatPhases(session, view);
    const circle = optionalRailCircle(entry, { pendingAction: pending?.action ?? null, updating: repeating.has('research') });
    const sending = Boolean(pending) && isSending(ctx, pending);
    const completedBefore = entry.status === 'completed' || session.phases?.research?.status === 'done' || session.phases?.research?.status === 'provided';
    const downstreamDone = ['plan', 'implement'].filter((p) => {
        const s = session.phases?.[p]?.status;
        return s === 'done' || s === 'provided';
    }).map((p) => PHASE_META[p].label);
    const topicVal = ctx.ui.researchTopic ?? '';
    const isPendingRequest = !sending && pending?.state === 'queued' && pending.action === 'request';

    const submit = (event) => {
        event.preventDefault();
        const topic = (ctx.ui.researchTopic ?? '').trim();
        const cascade = downstreamDone.length ? `Update ${downstreamDone.join(' and ')} with new findings as needed.` : '';
        const note = [topic, cascade].filter(Boolean).join(' ');
        ctx.act.toggleOptionalSkill('research', 'request', note);
        ctx.ui.researchTopic = '';
    };

    return h('section', { class: ['research-request-bar', isPendingRequest ? 'is-pending' : null], 'aria-label': 'Request research' },
        h('div', { class: 'research-request-head' },
            h('span', { class: 'research-request-status' },
                icon(circle.icon, { className: `tone-${circle.tone}-fg` }),
                h('strong', { text: completedBefore ? 'Research completed' : 'Research' }),
                badge(isPendingRequest ? { icon: 'person', label: 'Pending: Request', tone: 'user' } : sending ? SENDING : optionalSkillStatusMeta(entry))),
            downstreamDone.length
                ? h('span', { class: 'meta research-request-cascade', text: `Requesting research will update completed ${downstreamDone.join(' & ')} with new findings.` })
                : null),
        isPendingRequest
            ? h('div', { class: 'btn-row research-request-actions' },
                pending.text ? h('span', { class: 'meta', text: pending.text }) : null,
                button('Undo request', {
                    iconName: 'undo',
                    className: 'skill-btn',
                    attrs: { 'data-key': 'research-req-undo' },
                    onClick: () => ctx.act.undoSkillControl('research', pending.id),
                }))
            : h('form', { class: 'research-request-form', onsubmit: submit },
                h('input', {
                    type: 'text',
                    id: 'research-request-topic',
                    class: 'pref-input research-request-input',
                    value: topicVal,
                    placeholder: 'Topic or question to investigate (optional)…',
                    'aria-label': 'Topic or question to investigate',
                    oninput: (event) => { ctx.ui.researchTopic = event.target.value; },
                }),
                h('button', {
                    type: 'submit',
                    class: 'btn btn-primary',
                    disabled: sending,
                    dataset: { key: 'research-request-btn' },
                }, icon('search'), h('span', { text: completedBefore ? 'Request more research' : 'Request research' }))));
}

/** Debounce delay in milliseconds for filtering the Workflow preferences Model combobox. */
export const MODEL_FILTER_DEBOUNCE_MS = 150;

const compareModels = (a, b) => a.localeCompare(b, undefined, { numeric: true, sensitivity: 'base' });

/**
 * Returns the deduplicated, alphanumerically sorted optional model suggestions available to
 * the canvas (from `open_canvas` / `set_models`, `state.json`, workspace catalog, or seen runs).
 *
 * @param {any} ctx
 * @returns {string[]}
 */
export function availableModelsOf(ctx) {
    const session = ctx.data?.session;
    const raw = [
        ...(ctx.data?.availableModels ?? []),
        ...(session?.availableModels ?? []),
        ...Object.values(session?.executionPlan ?? {}).map((entry) => entry?.model),
        ...(session?.executionMetadata?.subagentRuns ?? []).map((run) => run?.model),
    ];
    return [...new Set(raw.filter((value) => typeof value === 'string' && value.trim()).map((value) => value.trim()))].sort(compareModels);
}

/**
 * Filters a sorted model list by case-insensitive substring match while preserving alphanumeric order.
 *
 * @param {string[]} models
 * @param {string} query
 * @returns {string[]}
 */
export function filterModels(models, query) {
    const sorted = [...new Set(models.filter((value) => typeof value === 'string' && value.trim()).map((value) => value.trim()))].sort(compareModels);
    const needle = String(query ?? '').trim().toLowerCase();
    if (!needle) return sorted;
    return sorted.filter((model) => model.toLowerCase().includes(needle));
}

const PHASE_CARD_TONE = Object.freeze({
    plan: 'accent',
    implement: 'teal',
    review: 'agent',
    followup: 'attention',
    research: 'user',
});

/**
 * Summarizes active and pending workflow & optional-phase preferences as structured cards
 * for the collapsible Workflow preferences drawer and as plain lines for Save directives.
 * When `draftOverride` is passed (for example by `saveWorkflowInstructions`), its edited
 * phase replaces any active/pending line for that phase so at most one line is emitted per phase.
 *
 * @param {any} ctx
 * @param {{ phase?: string, target?: string, subagents?: string, model?: string, note?: string } | null} [draftOverride]
 */
export function collectWorkflowPreferences(ctx, draftOverride = null) {
    const { session, view } = ctx.data;
    const pendingSkills = view?.pendingSkillControls ?? {};
    const pendingPrefs = view?.pendingWorkflowPrefs ?? {};
    const pendingSaves = view?.pendingSaveInstructions ?? {};
    const items = [];
    const lines = [];
    const phasesWithOverrides = new Set();

    for (const key of OPTIONAL_SKILL_ORDER) {
        const meta = OPTIONAL_SKILL_UI[key];
        const pending = pendingSkills[key];
        const entry = session.optionalSkills?.[key];
        if (pending) {
            const verb = SKILL_VERB[pending.action] ?? 'Disable';
            const label = `${meta.label}: ${verb}`;
            items.push({
                kind: 'skill-control',
                id: pending.id,
                key,
                label,
                badgeLabel: meta.label,
                icon: meta.icon,
                tone: 'user',
                chips: [verb],
                note: pending.text || null,
                status: pending.state === 'queued' ? 'pending' : 'sent',
                undoable: pending.state === 'queued' && !isSending(ctx, pending),
            });
            lines.push(`${meta.label}: ${pending.desiredStatus}${pending.text ? ` (${pending.text})` : ''}`);
        } else if (entry && (entry.decidedBy === 'user' || entry.decidedBy === 'canvas')) {
            const statusLabel = optionalSkillStatusMeta(entry).label;
            items.push({
                kind: 'optional-active',
                key,
                label: `${meta.label}: ${statusLabel}`,
                badgeLabel: meta.label,
                icon: meta.icon,
                tone: 'muted',
                chips: [statusLabel],
                note: entry.reason || null,
                status: 'active',
                undoable: false,
            });
            lines.push(`${meta.label}: ${entry.status}${entry.reason ? ` (${entry.reason})` : ''}`);
        }
    }

    for (const phase of RAIL_PHASES) {
        const phaseMeta = PHASE_META[phase];
        const phaseLabel = phaseMeta?.label ?? phase;
        const pending = pendingPrefs[phase];
        const current = session.executionPlan?.[phase];
        const chipsOf = (entry) => {
            const chips = [];
            if (entry.target && entry.target !== 'current-session') chips.push(EXECUTION_TARGET_META[entry.target]?.label ?? entry.target);
            if (entry.subagents && entry.subagents !== 'auto') chips.push(EXECUTION_SUBAGENT_META[entry.subagents]?.label ?? entry.subagents);
            if (entry.subagents !== 'none' && entry.model?.trim?.()) chips.push(`Model: ${entry.model.trim()}`);
            return chips;
        };
        let phaseLine = null;
        if (pending) {
            phasesWithOverrides.add(phase);
            const chips = chipsOf(pending);
            const note = pending.note || null;
            const summaryParts = [...chips, ...(note ? [note] : [])];
            const label = `${phaseLabel}: ${summaryParts.join(', ') || 'Updated'}`;
            items.push({
                kind: 'workflow-pref',
                id: pending.id,
                phase,
                label,
                badgeLabel: phaseLabel,
                icon: phaseMeta?.icon ?? 'sliders',
                tone: PHASE_CARD_TONE[phase] ?? 'accent',
                chips: chips.length ? chips : ['Updated'],
                note,
                status: pending.state === 'queued' ? 'pending' : 'sent',
                undoable: pending.state === 'queued' && !isSending(ctx, pending),
            });
            phaseLine = label;
        } else if (current) {
            const chips = chipsOf(current);
            const note = current.note || null;
            if (chips.length || note) {
                phasesWithOverrides.add(phase);
                const summaryParts = [...chips, ...(note ? [note] : [])];
                const label = `${phaseLabel}: ${summaryParts.join(', ')}`;
                items.push({
                    kind: 'plan-active',
                    phase,
                    label,
                    badgeLabel: phaseLabel,
                    icon: phaseMeta?.icon ?? 'sliders',
                    tone: PHASE_CARD_TONE[phase] ?? 'accent',
                    chips,
                    note,
                    status: 'active',
                    undoable: false,
                });
                phaseLine = label;
            }
        }
        if (draftOverride && draftOverride.phase === phase) {
            const draftChips = chipsOf(draftOverride);
            const draftNote = draftOverride.note?.trim() || null;
            const draftParts = [...draftChips, ...(draftNote ? [draftNote] : [])];
            phaseLine = draftParts.length ? `${phaseLabel}: ${draftParts.join(', ')}` : null;
        }
        if (phaseLine) lines.push(phaseLine);
    }

    for (const dest of ['agents-md', 'rpi-skill']) {
        const save = pendingSaves[dest];
        if (!save) continue;
        const label = `Save to ${dest === 'agents-md' ? 'AGENTS.md' : 'RPI skill'}`;
        items.push({
            kind: 'save-instructions',
            id: save.id,
            destination: dest,
            label,
            badgeLabel: label,
            icon: dest === 'agents-md' ? 'file' : 'sparkle',
            tone: 'accent',
            chips: [],
            note: save.summary || null,
            status: save.state === 'queued' ? 'pending' : 'sent',
            undoable: save.state === 'queued' && !isSending(ctx, save),
        });
    }

    const pendingCount = items.filter((entry) => entry.status === 'pending').length;
    const activeCount = items.filter((entry) => entry.status === 'active').length;
    return { items, lines, pendingCount, activeCount, phasesWithOverrides };
}

/**
 * Editable, debounced, alphanumerically sorted Model combobox. Works seamlessly as a plain
 * freeform text input when no model suggestions are available, or opens a filterable listbox
 * on typing (debounced 150ms) or clicking the dropdown toggle.
 */
function modelCombobox(ctx, draft, models, { disabled = false, patchDraft } = {}) {
    const comboState = ctx.ui.modelCombo ?? { open: false, query: draft.model ?? '', activeIndex: -1 };
    const initialOpen = !disabled && Boolean(comboState.open && models.length > 0);
    const initialFiltered = initialOpen ? filterModels(models, comboState.query ?? draft.model ?? '') : [];
    const hasModels = models.length > 0;
    let open = initialOpen && initialFiltered.length > 0;
    let filtered = open ? initialFiltered : [];
    let activeIndex = open ? Math.min(comboState.activeIndex ?? -1, filtered.length - 1) : -1;

    const clearDebounce = () => {
        if (typeof window !== 'undefined' && ctx.ui.modelComboTimer) {
            window.clearTimeout(ctx.ui.modelComboTimer);
            ctx.ui.modelComboTimer = 0;
        }
    };
    clearDebounce();

    if (disabled && comboState.open) {
        ctx.ui.modelCombo = { open: false, query: '', activeIndex: -1 };
    }

    const updateModel = (value) => patchDraft({ model: value }, false);

    const listEl = h('ul', {
        id: 'pref-model-list',
        class: 'model-combo-list',
        role: 'listbox',
        'aria-label': 'Available models',
        hidden: !open,
    });

    const disabledTip = 'Model applies only when subagents are used';
    const inputEl = h('input', {
        type: 'text',
        id: 'pref-model',
        class: 'pref-input model-combo-input',
        role: 'combobox',
        'aria-autocomplete': 'list',
        'aria-expanded': String(open),
        'aria-controls': 'pref-model-list',
        autocomplete: 'off',
        disabled: disabled || undefined,
        'aria-disabled': disabled ? 'true' : undefined,
        title: disabled ? disabledTip : undefined,
        value: draft.model ?? '',
        placeholder: disabled ? 'Not used with No subagents' : 'e.g. model ID',
    });

    const toggleBtn = hasModels
        ? h('button', {
            type: 'button',
            class: 'model-combo-toggle',
            tabindex: '-1',
            disabled: disabled || undefined,
            'aria-disabled': disabled ? 'true' : undefined,
            title: disabled ? disabledTip : undefined,
            'aria-label': 'Show available models',
            'aria-expanded': String(open),
            'aria-controls': 'pref-model-list',
            dataset: { key: 'pref-model-toggle' },
        }, icon('chevron', { className: 'model-combo-chev' }))
        : null;

    const syncUiState = () => {
        ctx.ui.modelCombo = { open, query: inputEl.value ?? '', activeIndex };
    };

    const selectModel = (model) => {
        if (disabled) return;
        clearDebounce();
        inputEl.value = model;
        updateModel(model);
        renderList([], false, -1);
    };

    const renderList = (items, nextOpen, nextIndex) => {
        filtered = items;
        open = Boolean(!disabled && nextOpen && items.length > 0);
        activeIndex = open && nextIndex >= 0 && nextIndex < items.length ? nextIndex : -1;
        listEl.hidden = !open;
        inputEl.setAttribute('aria-expanded', String(open));
        if (toggleBtn) toggleBtn.setAttribute('aria-expanded', String(open));
        if (activeIndex >= 0) inputEl.setAttribute('aria-activedescendant', `pref-model-opt-${activeIndex}`);
        else inputEl.removeAttribute('aria-activedescendant');
        while (listEl.firstChild) listEl.removeChild(listEl.firstChild);
        if (open) {
            items.forEach((model, index) => {
                const selected = (inputEl.value ?? '').trim().toLowerCase() === model.toLowerCase();
                const option = h('li', {
                    id: `pref-model-opt-${index}`,
                    class: ['model-combo-option', index === activeIndex ? 'is-active' : null, selected ? 'is-selected' : null],
                    role: 'option',
                    'aria-selected': String(selected),
                    dataset: { model },
                    onmousedown: (event) => {
                        event.preventDefault();
                    },
                    onclick: () => selectModel(model),
                }, h('span', { class: 'model-combo-name', text: model }), selected ? icon('check', { className: 'model-combo-check' }) : null);
                listEl.appendChild(option);
            });
        }
        syncUiState();
    };

    if (open) renderList(filtered, true, activeIndex);

    inputEl.addEventListener('input', (event) => {
        if (disabled) return;
        const value = event.target.value;
        updateModel(value);
        if (!hasModels) return;
        if (typeof window !== 'undefined') {
            clearDebounce();
            ctx.ui.modelComboTimer = window.setTimeout(() => {
                ctx.ui.modelComboTimer = 0;
                if (!inputEl.isConnected || inputEl.disabled || ctx.ui.prefDraft?.subagents === 'none') return;
                const matches = filterModels(models, inputEl.value);
                renderList(matches, matches.length > 0, matches.length > 0 ? 0 : -1);
            }, MODEL_FILTER_DEBOUNCE_MS);
        } else {
            const matches = filterModels(models, value);
            renderList(matches, matches.length > 0, matches.length > 0 ? 0 : -1);
        }
    });

    inputEl.addEventListener('keydown', (event) => {
        if (disabled || !hasModels) return;
        if (event.key === 'ArrowDown') {
            event.preventDefault();
            if (!open) {
                const matches = filterModels(models, inputEl.value);
                renderList(matches.length ? matches : models, true, 0);
            } else if (filtered.length) {
                renderList(filtered, true, (activeIndex + 1) % filtered.length);
            }
        } else if (event.key === 'ArrowUp') {
            event.preventDefault();
            if (!open) {
                const matches = filterModels(models, inputEl.value);
                const list = matches.length ? matches : models;
                renderList(list, true, list.length - 1);
            } else if (filtered.length) {
                renderList(filtered, true, (activeIndex - 1 + filtered.length) % filtered.length);
            }
        } else if (event.key === 'Enter' && open && activeIndex >= 0 && filtered[activeIndex]) {
            event.preventDefault();
            selectModel(filtered[activeIndex]);
        } else if (event.key === 'Escape' && open) {
            event.preventDefault();
            event.stopPropagation();
            renderList([], false, -1);
        }
    });

    if (toggleBtn) {
        toggleBtn.addEventListener('mousedown', (event) => event.preventDefault());
        toggleBtn.addEventListener('click', () => {
            if (disabled) return;
            clearDebounce();
            if (open) {
                renderList([], false, -1);
            } else {
                const matches = filterModels(models, inputEl.value);
                const exactMatch = models.some((model) => model.toLowerCase() === (inputEl.value ?? '').trim().toLowerCase());
                const shown = !exactMatch && matches.length ? matches : models;
                renderList(shown, true, shown.indexOf((inputEl.value ?? '').trim()));
                inputEl.focus?.();
            }
        });
    }

    const wrap = h('div', {
        class: ['model-combo', hasModels ? 'has-models' : null, disabled ? 'is-disabled' : null],
        dataset: { hasModels: String(hasModels), disabled: String(disabled) },
        onfocusout: (event) => {
            const next = event.relatedTarget;
            if (open && (!next || !wrap.contains(next))) renderList([], false, -1);
        },
    },
    h('div', { class: 'model-combo-control' }, inputEl, toggleBtn),
    listEl);

    return wrap;
}

/**
 * Collapsible Workflow preferences section rendered directly above Steer in the right panel.
 * Collapsed by default; separates the target Phase selector from the per-phase settings,
 * includes an editable debounced Model combobox, structured Active & pending phase cards,
 * and clearly styled Save to AGENTS.md / Save to RPI skill action buttons.
 *
 * @param {any} ctx
 */
export function workflowPreferencesPanel(ctx) {
    const open = ctx.ui.openDetails.has('workflow-prefs');
    const summaryData = collectWorkflowPreferences(ctx);
    const { session, view } = ctx.data;
    const repeating = partialRepeatPhases(session, view);
    const selectedKey = ctx.ui.prefDraft?.selected ?? ctx.ui.prefDraft?.phase ?? ctx.ui.phase ?? 'plan';
    const isOptionalSelected = OPTIONAL_SKILL_ORDER.includes(selectedKey);
    const execPhase = PREF_EXECUTION_PHASE[selectedKey] ?? 'plan';
    const effective = effectiveExecutionPlan(ctx, execPhase);
    const draft = ctx.ui.prefDraft?.selected === selectedKey
        ? ctx.ui.prefDraft
        : { selected: selectedKey, phase: execPhase, target: effective.target, subagents: effective.subagents, model: effective.model ?? '', note: effective.note ?? '' };
    const selectedLabel = isOptionalSelected ? OPTIONAL_SKILL_UI[selectedKey].label : (PHASE_META[selectedKey]?.label ?? selectedKey);
    const execPhaseLabel = PHASE_META[execPhase]?.label ?? execPhase;
    const models = availableModelsOf(ctx);

    const countBadge = summaryData.pendingCount > 0
        ? chip(plural(summaryData.pendingCount, 'change'), 'user')
        : summaryData.activeCount > 0
            ? chip(`${summaryData.activeCount} active`, 'teal')
            : null;

    const currentDraft = () => (ctx.ui.prefDraft?.selected === selectedKey ? ctx.ui.prefDraft : draft);
    const patchDraft = (patch, rerender = true) => ctx.act.patchWorkflowPrefDraft(patch, rerender);
    const modelDisabled = draft.subagents === 'none';
    const hasQueuedPref = view?.pendingWorkflowPrefs?.[execPhase]?.state === 'queued';

    const phaseStrip = h('div', { class: 'pref-phase-picker' },
        PREF_PHASE_GROUPS.map((group) => h('div', { class: 'pref-phase-group' },
            h('span', { class: 'pref-section-label', id: `prefGroup-${group.id}`, text: group.id === 'core' ? 'Core phases' : 'Optional phases' }),
            h('div', { class: 'pref-phase-tabs', role: 'group', 'aria-labelledby': `prefGroup-${group.id}` },
                group.keys.map((key) => {
                    const selected = key === selectedKey;
                    const isOpt = group.id === 'optional';
                    const optEntry = isOpt ? (session.optionalSkills?.[key] ?? { status: 'skipped', decidedBy: 'default', reason: null }) : null;
                    const optPending = isOpt ? (view?.pendingSkillControls?.[key] ?? null) : null;
                    const circle = isOpt ? optionalRailCircle(optEntry, { pendingAction: optPending?.action ?? null, updating: key === 'research' && repeating.has('research') }) : null;
                    const label = isOpt ? OPTIONAL_SKILL_UI[key].label : PHASE_META[key].label;
                    const hasOverride = isOpt
                        ? Boolean(optPending || (optEntry && (optEntry.decidedBy === 'user' || optEntry.decidedBy === 'canvas')))
                        : summaryData.phasesWithOverrides.has(key);
                    return h('button', {
                        type: 'button',
                        class: ['pref-phase-tab', selected ? 'is-selected' : null, hasOverride ? 'has-override' : null, isOpt ? 'is-optional-tab' : null],
                        'aria-pressed': String(selected),
                        dataset: { key: `pref-phase-${key}`, prefPhase: key },
                        title: isOpt ? `${label}: ${circle.label} — ${circle.tip}` : `Edit preferences for ${label}${hasOverride ? ' (customized)' : ''}`,
                        onclick: () => ctx.act.selectWorkflowPrefPhase(key),
                    },
                    isOpt
                        ? icon(circle.icon, { className: `pref-phase-tab-icon tone-${circle.tone}-fg` })
                        : icon(PHASE_META[key].icon, { className: 'pref-phase-tab-icon' }),
                    h('span', { text: label }),
                    !isOpt && hasOverride ? h('span', { class: 'pref-phase-dot', 'aria-hidden': 'true' }) : null);
                })))));

    const activeCards = summaryData.items.length
        ? h('div', { class: 'workflow-prefs-active' },
            h('h4', { class: 'group-title', text: 'Active & pending' }),
            h('ul', { class: 'pref-summary-list', 'aria-label': 'Active and pending workflow preferences' },
                summaryData.items.map((item) => {
                    const clickTarget = item.phase ?? item.key ?? null;
                    const phaseTag = clickTarget
                        ? h('button', {
                            type: 'button',
                            class: ['pref-phase-pill', `tone-${item.tone}`],
                            dataset: { key: `pref-edit-${clickTarget}`, prefPhase: clickTarget },
                            title: `Load ${item.badgeLabel} settings into the editor above`,
                            onclick: () => ctx.act.selectWorkflowPrefPhase(clickTarget),
                        }, icon(item.icon), h('span', { text: item.badgeLabel }))
                        : h('span', { class: ['pref-phase-pill', `tone-${item.tone}`] }, icon(item.icon), h('span', { text: item.badgeLabel }));
                    const statusPill = item.status === 'pending'
                        ? chip('Pending', 'user')
                        : item.status === 'sent'
                            ? chip('Sent', 'accent')
                            : chip('Active', 'teal');
                    return h('li', {
                        class: ['pref-card', `is-${item.status}`, item.phase ? 'is-phase-card' : null],
                        dataset: item.phase ? { prefCardPhase: item.phase } : item.key ? { prefCardSkill: item.key } : undefined,
                    },
                    h('div', { class: 'pref-card-head' },
                        phaseTag,
                        h('span', { class: 'pref-card-head-trail' },
                            statusPill,
                            item.undoable ? button('Undo', {
                                iconName: 'undo',
                                className: 'skill-btn',
                                attrs: { 'data-key': `pref-undo-${item.id}` },
                                onClick: () => ctx.act.undoWorkflowItem(item.id, item.label),
                            }) : null)),
                    item.chips?.length
                        ? h('div', { class: 'pref-card-chips' }, item.chips.map((text) => h('span', { class: 'pref-setting-chip', text })))
                        : null,
                    item.note
                        ? h('p', { class: 'pref-card-note', text: item.note })
                        : null);
                })))
        : null;

    const optionalControlBlock = isOptionalSelected
        ? h('div', { class: 'pref-opt-control' }, optionalSkillControl(ctx, selectedKey, { prefix: 'prefs-' }))
        : null;

    const body = h('div', { class: 'workflow-prefs-body' },
        h('p', { class: 'meta workflow-prefs-scope', text: 'Changes apply to this session / coordinator unless saved below.' }),
        phaseStrip,
        h('form', {
            class: 'workflow-prefs-form',
            onsubmit: (event) => {
                event.preventDefault();
                const form = event.currentTarget ?? event.target;
                const live = currentDraft();
                const readField = (id, fallback) => {
                    const el = form?.querySelector?.(`#${id}`);
                    return el && typeof el.value === 'string' ? el.value : fallback;
                };
                const subagents = readField('pref-subagents', live.subagents);
                ctx.act.queueWorkflowPref({
                    ...live,
                    target: readField('pref-target', live.target),
                    subagents,
                    model: subagents === 'none' ? '' : readField('pref-model', live.model ?? ''),
                    note: readField('pref-note', live.note ?? ''),
                });
            },
        },
        h('fieldset', { class: 'pref-editor' },
            h('legend', { class: 'pref-editor-legend', text: `Settings for ${selectedLabel}` }),
            optionalControlBlock,
            isOptionalSelected && execPhase !== selectedKey
                ? h('p', { class: 'meta pref-parent-note', text: `Execution settings apply to ${execPhaseLabel}:` })
                : null,
            h('div', { class: 'pref-grid' },
                h('label', { class: 'pref-field' },
                    h('span', { class: 'pref-label', text: 'Execution' }),
                    h('select', {
                        id: 'pref-target',
                        class: 'pref-select',
                        dataset: { key: 'pref-target' },
                        onchange: (event) => patchDraft({ target: event.target.value }, true),
                    }, [
                        ['current-session', 'This session'],
                        ['new-session', 'New session'],
                        ['coordinator', 'Coordinator'],
                    ].map(([value, label]) => h('option', { value, selected: value === draft.target, text: label })))),
                h('label', { class: 'pref-field' },
                    h('span', { class: 'pref-label', text: 'Subagents' }),
                    h('select', {
                        id: 'pref-subagents',
                        class: 'pref-select',
                        dataset: { key: 'pref-subagents' },
                        onchange: (event) => patchDraft({ subagents: event.target.value }, true),
                    }, [
                        ['auto', 'Auto subagents'],
                        ['use', 'Always subagents'],
                        ['none', 'No subagents'],
                    ].map(([value, label]) => h('option', { value, selected: value === draft.subagents, text: label }))))),
            h('div', { class: ['pref-field', modelDisabled ? 'is-disabled' : null] },
                h('label', { class: 'pref-label', for: 'pref-model', text: 'Model (optional)' }),
                modelCombobox(ctx, draft, models, { disabled: modelDisabled, patchDraft })),
            h('label', { class: 'pref-field' },
                h('span', { class: 'pref-label', text: 'Phase instruction (optional)' }),
                h('textarea', {
                    id: 'pref-note',
                    class: 'note pref-note',
                    rows: '2',
                    placeholder: 'Special instruction for this phase…',
                    oninput: (event) => patchDraft({ note: event.target.value }, false),
                }, draft.note ?? '')),
            h('div', { class: 'btn-row pref-actions' },
                h('button', { type: 'submit', class: 'btn btn-primary skill-btn', dataset: { key: 'pref-queue' } },
                    icon(hasQueuedPref ? 'check' : 'plus'),
                    h('span', { text: `${hasQueuedPref ? 'Update' : 'Queue'} ${execPhaseLabel} preference` }))))),
        activeCards,
        h('div', { class: 'workflow-prefs-save' },
            h('p', { class: 'pref-save-title', text: 'Make permanent (optional)' }),
            h('p', { class: 'meta', text: 'Queues an agent instruction to save these preferences without modifying files directly.' }),
            h('div', { class: 'btn-row pref-save-actions' },
                button('Save to AGENTS.md', { iconName: 'file', className: 'btn-action', attrs: { 'data-key': 'save-agents-md' }, onClick: () => ctx.act.saveWorkflowInstructions('agents-md') }),
                button('Save to RPI skill', { iconName: 'sparkle', className: 'btn-action', attrs: { 'data-key': 'save-rpi-skill' }, onClick: () => ctx.act.saveWorkflowInstructions('rpi-skill') }))));

    return h('details', {
        class: 'workflow-prefs',
        id: 'workflowPrefs',
        open,
        dataset: { taskId: ctx.data.session.id, renderedOpen: String(open) },
        ontoggle: (event) => {
            if (!event.target.isConnected) return;
            event.target.dataset.renderedOpen = String(event.target.open);
            ctx.act.setDetailsOpen('workflow-prefs', event.target.open);
        },
    },
    h('summary', { class: 'workflow-prefs-summary', dataset: { key: 'summary-workflow-prefs' } },
        icon('sliders', { className: 'workflow-prefs-icon' }),
        h('span', { class: 'workflow-prefs-title', text: 'Workflow preferences' }),
        countBadge),
    body);
}

/**
 * The steering panel: needs your input, decided by the agent, your feedback, and add input,
 * always in that order.
 *
 * @param {any} ctx
 */
export function steerPanel(ctx) {
    const { session, view } = ctx.data;
    const phaseLabel = (phase) => PHASE_META[phase]?.label ?? phase;
    const decisionOf = (id) => session.decisions.find((decision) => decision.id === id);
    const steerCard = (decision) => h('li', { class: 'steer-card' }, decisionCard(ctx, decision));
    const refOf = (id) => decisionOf(id)?.ref ?? id;
    const needs = h('ul', { class: 'steer-list' },
        view.needsYou.map((item) => (hasMarginHome(ctx, decisionOf(item.id)) ? h('li', null,
            h('button', { type: 'button', class: 'steer-link', dataset: { key: `needs-${item.id}` }, onclick: () => ctx.act.navigate(item.id) },
                icon('hand', { className: 'tone-attention-fg' }), h('span', { class: 'steer-link-text' }, idTag(refOf(item.id), 'go-to'), ' ', item.title), h('span', { class: 'meta', text: phaseLabel(item.phase) }))) : steerCard(decisionOf(item.id)))));
    const needsCount = view.needsYou.length;
    // Recorded decisions show as two counts, the agent's and yours, each going to the first such
    // decision, in the viewed phase when it has one. A decision with no row to sit beside keeps its card.
    const agentDecisions = view.decidedByAgent.map((item) => decisionOf(item.id)).filter(Boolean);
    const yourDecisions = session.decisions.filter((decision) => decision.owner === 'user' && decision.status !== 'needs-input');
    const homeOf = (list) => list.filter((decision) => hasMarginHome(ctx, decision));
    const firstOf = (list) => list.find((decision) => decision.phase === ctx.ui.phase) ?? list[0];
    const countLink = (key, list, iconName, tone, words) => {
        const homed = homeOf(list);
        if (!homed.length) return null;
        const target = firstOf(homed);
        return h('li', null, h('button', { type: 'button', class: 'steer-link', dataset: { key }, title: `Go to ${refOf(target.id)}, the first of them`, onclick: () => ctx.act.navigate(target.id) },
            icon(iconName, { className: `tone-${tone}-fg` }), h('span', { class: 'steer-link-text', text: words(homed.length) }), idTag(refOf(target.id), 'go-to')));
    };
    const homeless = agentDecisions.filter((decision) => !hasMarginHome(ctx, decision));
    // The count matches what the section lists: both counts, plus the agent's cards.
    const decidedCount = agentDecisions.length + homeOf(yourDecisions).length;
    const decided = h('ul', { class: 'steer-list' },
        countLink('decided-agent', agentDecisions, 'sparkle', 'agent', (count) => `${plural(count, 'decision')} the agent recorded`),
        countLink('decided-yours', yourDecisions, 'person', 'user', (count) => `${plural(count, 'decision')} you made`),
        homeless.map((decision) => steerCard(decision)));

    const pending = pendingItems(ctx);
    const agentQueue = agentQueueItems(ctx);
    const expired = session.feedback.filter((item) => isHandoffExpired(ctx, item));
    const inFlight = session.feedback.filter((item) => item.state === 'sent' || item.state === 'interpreted' || (isSending(ctx, item) && !isHandoffExpired(ctx, item)));
    const uncertain = session.feedback.filter(isUncertain);
    const earlier = session.feedback.filter((item) => ['applied', 'corrected', 'dismissed'].includes(item.state));
    const loop = { taskId: session.task.id, title: session.task.title, shown: true };
    const feedback = h('div', null,
        pending.length
            ? [h('h4', { class: 'group-title', text: `Not sent yet (${pending.length})` }), h('ul', { class: 'fb-list' }, pending.map((item) => feedbackRow(ctx, item, loop)))]
            : h('p', { class: 'empty', text: agentQueue.length ? 'Nothing waits for you to send. What you queued is below.' : 'Nothing waiting to send. Your answers, comments, and suggested edits collect here until you send or queue them with Review and send at the top of the canvas.' }),
        agentQueue.length ? [h('h4', { class: 'group-title', text: `Queued for the agent (${agentQueue.length})` }), h('p', { class: 'meta group-hint', text: 'The agent collects these at its next checkpoint: when it changes phase, finishes a task, asks you something, or ends its turn.' }), h('ul', { class: 'fb-list' }, agentQueue.map((item) => feedbackRow(ctx, item, loop)))] : null,
        inFlight.length ? [h('h4', { class: 'group-title', text: `With the agent (${inFlight.length})` }), h('ul', { class: 'fb-list' }, inFlight.map((item) => feedbackRow(ctx, item, loop)))] : null,
        uncertain.length ? [h('h4', { class: 'group-title', text: `May have been sent (${uncertain.length})` }), h('p', { class: 'meta group-hint', text: `Check ${uncertainWhere(ctx.data) ?? 'the chat each item names'} before you discard these. They are not sent again.` }), h('ul', { class: 'fb-list' }, uncertain.map((item) => feedbackRow(ctx, item, loop)))] : null,
        expired.length ? [h('h4', { class: 'group-title', text: `Not confirmed (${expired.length})` }), h('p', { class: 'meta group-hint', text: 'These went to another session over an hour ago, and no canvas has confirmed them. They still go out, once, if a canvas of either session runs again. Discard any you no longer want sent.' }), h('ul', { class: 'fb-list' }, expired.map((item) => feedbackRow(ctx, item, loop)))] : null,
        earlier.length ? disclosure(ctx, 'earlier-feedback', 'earlier', `Feedback history (${earlier.length})`, h('ul', { class: 'fb-list' }, earlier.slice().reverse().map((item) => feedbackRow(ctx, item, loop)))) : null);

    return [
        steerSection('needs', 'Needs your input', needsCount, needsCount ? needs : h('p', { class: 'empty', text: 'Nothing needs you right now. Decisions the agent asks you about appear here.' }), { iconName: 'hand', className: needsCount ? 'has-items' : null }),
        steerSection('decided', 'Recorded decisions', decidedCount, decidedCount ? decided : h('p', { class: 'empty', text: 'No recorded decisions yet.' }), { iconName: 'sparkle' }),
        steerSection('feedback', 'Your feedback', pending.length + agentQueue.length + inFlight.length + uncertain.length + expired.length, feedback, { iconName: 'inbox' }),
        steerSection('add', 'Add input', null, composer(ctx), { iconName: 'plus' }),
    ].filter(Boolean);
}

function composer(ctx) {
    const state = ctx.ui.composer;
    const textId = 'composer-text';
    const anchor = state.anchor ? ctx.find(state.anchor) : null;
    return h('form', { class: 'composer', onsubmit: (event) => {
        event.preventDefault();
        ctx.act.submitComposer();
    } },
    state.anchor
        ? h('div', { class: 'anchor-box' },
            h('p', { class: 'anchor-chip' }, icon('anchor'), 'About ', h('span', { class: 'id-chip', text: state.anchor }), (anchor?.title ?? state.title) ? h('span', { class: 'anchor-title', title: anchor?.title ?? state.title, text: ` ${anchor?.title ?? state.title}` }) : null,
                state.part ? h('span', { class: 'anchor-part', text: `, ${state.part}` }) : null,
                button('Remove anchor', { iconName: 'x', hideLabel: true, attrs: { 'data-key': 'remove-anchor' }, onClick: () => ctx.act.setComposer({ anchor: null }) })),
            state.quote ? h('blockquote', { class: 'anchor-quote' }, sr('Quote: '), state.quote) : null)
        : h('p', { class: 'meta', text: 'Tip: hover a paragraph, list item, or table row and choose its comment button, or right-click it, to anchor your input to that part.' }),
    h('label', { class: 'visually-hidden', for: textId, text: 'Your input' }),
    h('textarea', {
        id: textId,
        class: 'note',
        rows: '3',
        placeholder: 'Your comment for the agent: a question, context, or something to research.',
        'aria-invalid': state.error ? 'true' : undefined,
        'aria-describedby': state.error ? 'composer-error composer-hint' : 'composer-hint',
        oninput: (event) => ctx.act.setComposer({ text: event.target.value }, false),
        onkeydown: (event) => {
            if (event.key === 'Enter' && !event.shiftKey && !event.isComposing && !event.ctrlKey && !event.metaKey && !event.altKey) {
                event.preventDefault();
                if (ctx.ui.composer.text.trim()) ctx.act.submitComposer();
            }
        },
    }, state.text),
    state.error ? h('p', { class: 'field-error', id: 'composer-error' }, icon('alert'), h('span', { text: `Not added: ${state.error} Your text is kept.` })) : null,
    h('div', { class: 'btn-row' }, h('button', { type: 'submit', class: 'btn btn-primary', disabled: !state.text.trim(), dataset: { key: 'composer-submit' } }, icon('plus'), h('span', { text: 'Add comment' }))),
    h('p', { id: 'composer-hint', class: 'meta', text: 'Press Enter to add or Shift+Enter for a newline. What you add waits in Your feedback until you send or queue it with Review and send.' }));
}

/** Shown in the dialog after a send found that where the items go had changed; the route line gives where now. */
export const ROUTE_CHANGED_NOTE = 'Where these items go has changed. Check where they go below, then send again.';

/** The session a route sends to, as its tree names it or by its short ID; a generic name when no route is known. */
export function routeName(route) {
    if (route?.sessionName) return route.sessionName;
    return route?.sessionId ? `session ${String(route.sessionId).slice(0, 8)}` : 'the other session';
}

/** Where Send now takes the items, in words: straight to another session's canvas, or relayed through this chat. Null when they stay in this canvas's own chat. */
export function routeSentence(route) {
    if (route?.kind === 'inbox') return `Goes straight to the agent in ${routeName(route)} through its canvas. If that canvas does not take them within ${CLAIM_WINDOW_SECONDS} seconds, this chat's agent forwards them instead.`;
    if (route?.kind === 'relay') return `Goes to this chat's agent, which forwards them to ${routeName(route)}. No canvas is running for that session.`;
    return null;
}

/** How many chat messages Send now takes for a preview: one for the canvas's own chat, or one for each task of a hand-off. */
const messageCount = (preview) => (Array.isArray(preview?.messages) && preview.messages.length > 0 ? preview.messages.length : 1);

/** What the dialog's route-dependent wording is built from, so the dialog is rebuilt when it changes. */
export const sendShape = (preview) => JSON.stringify([preview?.route?.kind ?? 'own', routeName(preview?.route ?? null), messageCount(preview)]);

/**
 * What Send now does, in words, after its name: the canvas's own chat, another session's canvas, or this
 * chat's agent, which forwards the items. A hand-off sends one chat message for each task, and each one
 * starts with the canvas's handle as the chat shows it.
 *
 * @param {any} preview the preview the dialog shows, or null while it is prepared
 * @param {{ handle?: string | null, items: number }} options the canvas handle and the number of items
 * @returns {string}
 */
function sendNowWords(preview, { handle, items }) {
    const name = `RPI canvas${handle ? ` ${handle}` : ''}`;
    const route = preview?.route ?? null;
    const message = messageCount(preview) > 1 ? 'one chat message for each task, each' : 'one chat message';
    if (route?.kind === 'inbox') return ` gives the items to the canvas in ${routeName(route)}, which hands them to its agent as ${message} starting with “${name} in session”.`;
    if (route?.kind === 'relay') return ` gives this chat's agent ${message} starting with “${name} has”, which asks it to forward them to ${routeName(route)}.`;
    return ` gives ${items === 1 ? 'it' : 'them'} to the agent at its next step, even mid-task, as one chat message that starts with “${name}”.`;
}

/** The hint under the message box: where a note goes with each route, and what Queue does with it. */
function noteHint(preview) {
    const route = preview?.route ?? null;
    if (route?.kind === 'inbox') return `With Send now, it goes to the agent in ${routeName(route)} as a comment with your items. With Queue, it waits with your items as a comment.`;
    if (route?.kind === 'relay') return `With Send now, it goes to this chat's agent as a comment with your items, which forwards them to ${routeName(route)}. With Queue, it waits with your items as a comment.`;
    return 'With Send now, it shows in the chat above the line that names this canvas. With Queue, it waits with your items as a comment.';
}

/** A route as a short phrase that follows "they now go", for the announcement that it changed. */
const routeShort = (route) => {
    if (route?.kind === 'inbox') return `to the agent in ${routeName(route)}, through its canvas`;
    if (route?.kind === 'relay') return `to this chat's agent, to forward to ${routeName(route)}`;
    return "to this chat's agent";
};

/** The route block of the dialog: the note when the route changed, then where Send now takes the items. */
export function routeBlock(route, note) {
    const sentence = routeSentence(route);
    return [
        note ? h('div', { class: 'notice tone-attention', id: 'send-route-note' }, h('p', { class: 'notice-title' }, icon('alert'), note)) : null,
        sentence ? h('p', { class: 'send-route-line' }, icon('nodes'), h('span', { text: sentence })) : null,
    ].filter(Boolean);
}

/** What a hand-off announces, by route: items handed to another session's canvas, or sent to this chat's agent to forward. */
export function handAnnouncement(result) {
    const count = (result.handedOff ?? []).reduce((sum, hand) => sum + hand.ids.length, 0);
    if (result.route?.kind === 'relay') return `Sent ${plural(count, 'item')} to this chat's agent to forward to ${routeName(result.route)}.`;
    return `Handed ${plural(count, 'item')} to the canvas in ${routeName(result.route)}. If it does not take them within ${CLAIM_WINDOW_SECONDS} seconds, this chat's agent forwards them.`;
}

/**
 * What a send announces when its preview was out of date: the list, where the items go, or both.
 *
 * @param {{ listChanged: boolean, routeMoved: boolean, route: any, verb: 'send' | 'queue' }} change
 */
export function staleAnnouncement({ listChanged, routeMoved, route, verb }) {
    const where = `they now go ${routeShort(route)}`;
    if (routeMoved && listChanged) return `Your items changed, and where they go has changed: ${where}. Check the list, then ${verb} again.`;
    if (routeMoved) return `Where these items go has changed: ${where}. Check it, then ${verb} again.`;
    return `Your items changed since this opened. Check the list, then ${verb} again.`;
}

/**
 * The request body Review and send posts: the previewed items and digest, the mode, the message,
 * and for Send now the route the preview showed, so the server refuses a send that would go elsewhere.
 *
 * @param {any} preview the preview the dialog shows
 * @param {{ taskId: string, id: string }[]} items
 * @param {'send' | 'queue'} mode
 * @param {string} note the message the person typed
 */
export function deliveryRequest(preview, items, mode, note) {
    const route = mode === 'send' ? preview?.route?.kind : undefined;
    return { items, digest: preview.digest, mode, ...(note.trim() ? { note } : {}), ...(route ? { route } : {}) };
}

const itemKey = (entry) => `${entry.taskId}:${entry.id}`;

/** The items of the shown task that match `test`, then the IDs that each other task's summary lists under `key`, as `{ taskId, id }`. */
function sessionFeedback(data, test, key) {
    const shown = (data.session.feedback ?? []).filter(test).map((item) => ({ taskId: data.session.task.id, id: item.id }));
    const others = (data.otherTasks ?? []).flatMap((task) => (task[key] ?? []).map((id) => ({ taskId: task.taskId, id })));
    return [...shown, ...others];
}

/** Items that this canvas's session relayed and its chat's agent has not taken yet, across the session's tasks. */
const relayedFeedback = (data) => sessionFeedback(data, (item) => isRelayPending(item, data.ownSessionId), 'relayed');

/**
 * Where the uncertain items of the shown session may be, in words, when they all name one chat;
 * null when they name several or none.
 *
 * @param {any} data the page state
 */
function uncertainWhere(data) {
    const chats = new Set([
        ...(data.session.feedback ?? []).filter(isUncertain).map((item) => item.uncertainIn ?? null),
        ...(data.otherTasks ?? []).flatMap((task) => (task.uncertain?.length ? task.uncertainIn ?? [null] : [])),
    ]);
    return chats.size === 1 ? uncertainChat(data, [...chats][0]) : null;
}

/** Items whose delivery may have reached their session, across the session's tasks. */
export const uncertainFeedback = (data) => sessionFeedback(data, isUncertain, 'uncertain');

/**
 * The announcement for items whose delivery may have reached their session since the page last
 * showed the session; null when there are none new.
 *
 * @param {any} previous the state the page showed before, or null
 * @param {any} next the state it shows now
 */
export function uncertainAnnouncement(previous, next) {
    const before = new Set(previous ? uncertainFeedback(previous).map(itemKey) : []);
    const fresh = uncertainFeedback(next).filter((entry) => !before.has(itemKey(entry)));
    if (!fresh.length) return null;
    const where = uncertainWhere(next);
    return `${plural(fresh.length, 'item')} may already have been sent. Check ${where ?? 'the chat each item names'}; ${fresh.length === 1 ? 'it is' : 'they are'} not sent again.`;
}

/**
 * The announcement for items that this canvas's session relayed through its chat since the page last showed the
 * session, in the relay note's words: a hand-off that the other session's canvas did not take in time, or one that
 * went straight to the relay. Items in `known`, as `taskId:id`, were announced when they were sent, so they are left
 * out. Null when there are none new.
 *
 * @param {any} previous the state the page showed before, or null
 * @param {any} next the state it shows now
 * @param {Set<string>} [known]
 */
export function relayAnnouncement(previous, next, known = new Set()) {
    const before = new Set(previous ? relayedFeedback(previous).map(itemKey) : []);
    const fresh = relayedFeedback(next).filter((entry) => !before.has(itemKey(entry)) && !known.has(itemKey(entry)));
    if (!fresh.length) return null;
    return `Relayed to ${routeName(next.delivery ?? null)}: ${plural(fresh.length, 'item')} went to this chat's agent, which forwards ${fresh.length === 1 ? 'it' : 'them'}.`;
}

/** A status-area note for a delivery notice: its icon, its text, and its controls. */
function deliveryNote(key, tone, iconName, text, controls) {
    return h('div', { class: ['status-note', 'notice', `tone-${tone}`], dataset: { note: key } }, icon(iconName, { className: 'status-note-icon' }), h('p', { class: 'status-note-text', text }), controls);
}

/**
 * The delivery notices that the status area shows above its other notes. Items that this canvas
 * relayed through this chat show until the chat's agent takes them, and can be dismissed until
 * the set of relayed items changes. Items whose delivery may have reached their session show until
 * they are discarded, and offer Discard.
 *
 * @param {any} ctx
 */
export function deliveryNotices(ctx) {
    const notices = [];
    const name = routeName(ctx.data.delivery ?? null);
    const relayed = relayedFeedback(ctx.data);
    if (relayed.length) {
        const signature = `relay:${relayed.map(itemKey).sort().join(',')}`;
        if (!ctx.ui.dismissedNotices?.has(signature)) {
            notices.push(deliveryNote(signature, 'accent', 'send', `Relayed to ${name}: ${plural(relayed.length, 'item')} went to this chat's agent, which forwards ${relayed.length === 1 ? 'it' : 'them'}.`,
                button('Dismiss relay note', { iconName: 'x', hideLabel: true, title: 'Dismiss this note', attrs: { 'data-key': 'dismiss-relay' }, onClick: () => ctx.act.dismissDeliveryNotice(signature) })));
        }
    }
    const uncertain = uncertainFeedback(ctx.data);
    if (uncertain.length) {
        const where = uncertainWhere(ctx.data);
        notices.push(deliveryNote('uncertain', 'attention', 'alert', `May have been sent: ${plural(uncertain.length, 'item')}. Check ${where ?? 'the chat each item names'}. ${uncertain.length === 1 ? 'It is' : 'They are'} not sent again, so you can discard ${uncertain.length === 1 ? 'it' : 'them'} once you have checked.`,
            confirmButton(ctx, { key: 'notice-discard-uncertain', label: `Discard ${plural(uncertain.length, 'item')}`, armedLabel: `Discard ${plural(uncertain.length, 'item')}?`, onConfirm: () => ctx.act.discardFeedback(uncertain) })));
    }
    return notices;
}

/**
 * Content of the Review and send dialog: every loop's unsent items under their loop, each
 * with Go to, Edit, and Discard, then an optional message, the exact text, the route Send now
 * takes, Send, Discard all, and Close. With nothing waiting it explains how to add something instead.
 *
 * @param {any} ctx
 */
export function reviewSheet(ctx) {
    const groups = sessionPending(ctx);
    const pending = groups.flatMap((group) => group.items);
    const send = ctx.ui.send;
    const handle = ctx.data.canvas?.handle;
    const rpi = ctx.data.session.source?.kind === 'rpi';
    const head = h('div', { class: 'dialog-head' },
        h('h2', { id: 'sendSheetTitle', tabindex: '-1' }, icon('send'), 'Review and send'),
        h('button', { type: 'button', class: 'icon-btn', 'data-close': '', dataset: { key: 'send-close' } }, icon('x'), sr('Close')));
    const from = handle ? ['Canvas ', h('code', { class: 'canvas-handle', text: handle })] : ['This canvas'];
    if (!pending.length) {
        return [head,
            h('p', { class: 'send-intro' }, ...from, ' has nothing waiting to send.'),
            h('p', { text: 'Add something first, then review and send it all here:' }),
            h('ul', { class: 'send-howto' },
                h('li', { text: 'Answer a decision the agent asks you, or override one it made.' }),
                h('li', { text: 'Request, skip, or disable optional phases from the phase rail, the Research tab, or Workflow preferences, and configure per-phase execution in Workflow preferences.' }),
                h('li', { text: 'Comment on a row, or suggest an edit to its text.' }),
                h('li', { text: 'Write a comment under Add input: a question, context, or something to research.' })),
            h('div', { class: 'btn-row' }, button('Close', { attrs: { 'data-close': '', 'data-key': 'send-cancel' } }))];
    }
    const noun = plural(pending.length, 'item');
    const loops = groups.length;
    const fresh = pending.filter((item) => !queuedForAgent(item)).length;
    const busy = send.sending ? send.busy ?? 'send' : null;
    const them = (count) => (count === 1 ? 'it' : 'them');
    const routeNodes = routeBlock(send.preview?.route, send.routeNote);
    return [head,
        h('p', { class: 'send-intro' }, ...from, ` has ${pending.length === 1 ? 'this item' : `these ${pending.length} items`}${loops > 1 ? ` from ${loops} loops of this session` : ''} for the agent. Check each one: go to it, change its words, or discard it. The agent ${rpi ? (loops > 1 ? "changes each loop's files" : "changes the task's files") : 'makes the changes'} and reads back how it understood each item.`),
        ...groups.map((group) => reviewGroup(ctx, group)),
        h('label', { class: 'field-label', for: 'send-note', text: 'Message to the agent (optional)' }),
        h('textarea', { id: 'send-note', class: 'note', rows: '3', 'aria-describedby': 'send-note-hint', oninput: (event) => ctx.act.setSendNote(event.target.value) }, send.note),
        h('p', { class: 'meta', id: 'send-note-hint', text: noteHint(send.preview) }),
        h('details', { class: 'send-exact' },
            h('summary', { text: messageCount(send.preview) > 1 ? 'Exact messages Send now delivers' : 'Exact message Send now delivers' }),
            h('pre', { class: 'preview-text', id: 'send-preview', tabindex: '0', text: send.preview?.prompt ?? 'Preparing the message…' })),
        send.error ? h('div', { class: 'notice tone-danger', role: 'alert', id: 'send-error' }, h('p', { class: 'notice-title' }, icon('alert'), send.error)) : null,
        h('div', { class: 'send-route', id: 'send-route', hidden: routeNodes.length === 0 }, routeNodes),
        h('ul', { class: 'send-modes', id: 'send-modes', dataset: { sendShape: sendShape(send.preview) } },
            h('li', null, icon('send'), h('span', null, h('strong', { text: 'Send now' }), sendNowWords(send.preview, { handle, items: pending.length }))),
            h('li', null, icon('clock'), h('span', null, h('strong', { text: 'Queue' }), fresh
                ? ` keeps ${fresh === pending.length ? them(fresh) : `the ${plural(fresh, 'item')} not queued yet`} here until the agent's next checkpoint: when it changes phase, finishes a task, asks you something, or ends its turn. You can take ${them(fresh)} back until then.`
                : ' is done: everything here waits for the agent\'s next checkpoint. Send now gives it to the agent sooner.'))),
        h('div', { class: 'btn-row send-actions' },
            button(busy === 'send' ? 'Sending' : 'Send now', { kind: 'primary', iconName: 'send', disabled: send.sending || !send.preview, attrs: { 'data-key': 'send-confirm', id: 'send-confirm', 'aria-describedby': 'send-modes send-route' }, onClick: () => ctx.act.send('send') }),
            fresh ? button(busy === 'queue' ? 'Queueing' : 'Queue', { iconName: 'clock', disabled: send.sending || !send.preview, attrs: { 'data-key': 'send-queue', id: 'send-queue', 'aria-describedby': 'send-modes' }, onClick: () => ctx.act.send('queue') }) : null,
            confirmButton(ctx, { key: 'send-discard-all', label: 'Discard all', armedLabel: loops > 1 ? `Discard all ${noun} from ${loops} loops?` : `Discard all ${noun}?`, onConfirm: () => ctx.act.discardAll() }),
            button('Close', { attrs: { 'data-close': '', 'data-key': 'send-cancel' } }))].filter(Boolean);
}

/** One loop's items in Review and send, headed by the loop's title, status, and ID. */
function reviewGroup(ctx, group) {
    const headingId = `send-group-${group.taskId}`;
    return h('section', { class: 'send-group', 'aria-labelledby': headingId },
        h('h3', { class: 'send-group-title', id: headingId, tabindex: '-1' },
            h('span', { class: 'send-group-name', text: group.title }),
            group.shown ? h('span', { class: 'badge tone-accent' }, icon('eye'), 'Shown') : null,
            badge(known(TASK_STATUS, group.status))),
        h('p', { class: 'meta send-group-meta' }, h('code', { text: group.taskId }), group.status === 'completed' ? ' · This loop is completed, so these items go to the agent as follow-up work for the session.' : ''),
        h('ul', { class: 'send-list', 'aria-label': `Items for ${group.title}` }, group.items.map((item) => reviewRow(ctx, group, item))));
}

/** One unsent item: its ID, kind, what it is about, its words, and Go to, Edit, and Discard. */
function reviewRow(ctx, group, item) {
    const kind = FEEDBACK_KIND[item.kind] ?? FEEDBACK_KIND.comment;
    const editing = editingHere(ctx, 'dialog', group.taskId, item);
    const directive = group.shown ? directiveSummary(item) : null;
    const isRemoteDirective = !group.shown && (item.kind === 'skill-control' || item.kind === 'workflow-pref' || item.kind === 'save-instructions') && Boolean(item.label);
    const heading = directive
        ? h('strong', { text: directive.title })
        : isRemoteDirective
            ? h('strong', { text: item.label })
            : [kind.label, group.shown ? feedbackTarget(ctx, item) : item.about ? h('span', null, ` about ${item.about}`) : null];
    const lines = item.kind === 'edit' && Number.isFinite(item.section?.added) ? `${plural(item.section.added, 'line')} added, ${item.section.removed} removed` : null;
    return h('li', { class: 'send-item', dataset: { reviewItem: `${group.taskId}:${item.id}` } },
        icon(kind.icon, { className: 'send-item-icon' }),
        h('div', { class: 'send-item-text' },
            h('p', { class: 'send-item-kind' }, h('span', { class: 'id-chip', text: item.id }), ' ', heading, queuedForAgent(item) ? [' ', badge(QUEUED)] : null),
            directive?.detail ? h('p', { class: 'meta', text: directive.detail }) : null,
            item.optionLabel ? h('p', { class: 'send-item-option' }, h('strong', { text: item.optionLabel })) : null,
            editing ? feedbackEditor(ctx, 'dialog', group.taskId, item) : item.text ? h('p', { class: 'send-item-words', text: item.text }) : null,
            lines ? h('p', { class: 'meta', text: lines }) : null),
        editing ? null : h('div', { class: 'send-item-actions' }, feedbackActions(ctx, 'dialog', group, item)));
}

/**
 * File preview sheet content with a symbol-marked diff and file actions. A change from an
 * earlier, read-only changes record offers no way to ask the agent about it.
 *
 * @param {any} ctx
 * @param {any} change
 * @param {any} file
 */
export function filePreview(ctx, change, file) {
    const real = ctx.data.session.source?.kind === 'rpi';
    const editor = real ? ctx.data.editor ?? null : null;
    const kindTone = { added: 'success', modified: 'accent', deleted: 'danger', renamed: 'muted' }[file.kind] ?? 'muted';
    const counted = Number.isFinite(file.additions) && Number.isFinite(file.deletions);
    const diff = diffView(file.diff, `Changes in ${file.path}`)
        ?? h('p', { class: 'empty', text: counted ? 'No diff was recorded for this file. The changes record lists it with its line counts.' : real ? 'No diff was recorded for this file. Show the file to see its current content.' : 'No diff was recorded for this file.' });
    return [
        h('div', { class: 'dialog-head' },
            h('h2', { id: 'fileSheetTitle', class: 'sheet-title' }, icon('file'), h('code', { text: file.path })),
            h('button', { type: 'button', class: 'icon-btn', 'data-close': '' }, icon('x'), sr('Close'))),
        h('p', { class: 'sheet-meta' }, h('span', { class: ['badge', `tone-${kindTone}`], text: file.kind }), counted ? ` +${file.additions} −${file.deletions}` : '', ' · ', h('span', { class: 'id-chip', text: change.id }), ` ${change.title}`, change.taskId ? [' · ', h('span', { class: 'id-chip', text: change.taskId })] : null),
        diff,
        h('div', { class: 'btn-row' },
            button('Copy path', { iconName: 'copy', onClick: () => ctx.act.copy(file.path) }),
            ctx.readOnly ? null : button('Ask the agent about this change', { iconName: 'message', onClick: () => ctx.act.anchorComposer(change.id, true) }),
            real && file.kind !== 'deleted' ? button('Show the file', { iconName: 'file', onClick: () => ctx.act.openSource(file.path, null) }) : null,
            editor && file.kind !== 'deleted' && !/\.code-workspace$/i.test(file.path) ? button(`Open in ${editor.name}`, { iconName: 'file-code', onClick: () => ctx.act.openInEditor(file.path, null) }) : null),
    ];
}

/** Status of a task in the session tree, in words and with an icon. */
export const TASK_STATUS = Object.freeze({
    completed: { icon: 'check-circle', label: 'Completed', tone: 'success' },
    running: { icon: 'active', label: 'Running', tone: 'accent' },
    stopped: { icon: 'pause', label: 'Stopped', tone: 'muted' },
});


/**
 * The session's tasks as nested lists, parent first, in the order the reader built them.
 * The shown task is marked; other tasks offer Show when the canvas reads real tracking files.
 * A task that continues a parent in another session folder names it above its card, with a Show.
 *
 * @param {any} ctx
 * @param {{ label: string, keyPrefix: string, onShow?: (task: any) => void }} options
 */
export function sessionTree(ctx, options) {
    const { tree } = ctx.data.session.followUps;
    const switchable = ctx.data.session.source?.kind === 'rpi';
    const root = h('ol', { class: 'session-tree', 'aria-label': options.label });
    const stack = [root];
    let last = null;
    const show = (task) => (options.onShow ? options.onShow(task) : ctx.act.showTask({ statePath: task.statePath }));
    const agentPath = ctx.data.follow?.agent?.statePath ?? null;
    for (const task of tree.tasks) {
        const depth = Math.max(0, Math.min(task.depth, stack.length));
        while (stack.length > depth + 1) stack.pop();
        if (depth === stack.length && last) {
            const nested = h('ol', { class: 'session-tree-level' });
            last.append(nested);
            stack.push(nested);
        }
        const status = known(TASK_STATUS, task.status) ?? { icon: 'info', label: task.status ?? 'Unknown', tone: 'muted' };
        last = h('li', { class: ['tree-task', task.shown ? 'is-shown' : null], dataset: { task: task.id } },
            task.continues ? h('p', { class: 'tree-continues meta' }, `Continues ${task.continues.title} from another session `,
                switchable ? button('Show', { iconName: 'arrow-right', attrs: { 'aria-label': `Show ${task.continues.title}, from another session`, 'data-key': `${options.keyPrefix}-continues-${task.id}` }, onClick: () => show(task.continues) }) : null) : null,
            h('div', { class: 'tree-card' },
                badge(status),
                h('strong', { class: 'tree-title', text: task.title }),
                h('code', { class: 'tree-id', text: task.id }),
                task.statePath && task.statePath === agentPath ? h('span', { class: 'badge tone-agent tree-agent', title: 'Where the agent works; Follow agent goes here' }, icon('sparkle'), 'Agent') : null,
                task.shown
                    ? h('span', { class: 'badge tone-accent tree-shown' }, icon('eye'), 'Shown')
                    : switchable && task.statePath
                        ? button('Show', { iconName: 'arrow-right', attrs: { 'aria-label': `Show ${task.title}`, 'data-key': `${options.keyPrefix}-show-${task.id}` }, onClick: () => show(task) })
                        : null));
        stack[stack.length - 1].append(last);
    }
    return root;
}

/** The note for a session's canvas that did not open. */
export const failedPanel = (title, reason) => ({ tone: 'danger', icon: 'alert', text: `Opening a canvas for ${title} failed: ${String(reason).replace(/\.$/, '')}.` });

/**
 * What an open-panel result says, in words: the note's tone and icon, and its text. A wait names the
 * session only when the agent was asked about that same session; otherwise it names no session.
 *
 * @param {{ outcome: string, retryAfterMs?: number, sameSession?: boolean, reason?: string }} result
 * @param {string} title the session the caller names
 */
export function panelOutcome(result, title) {
    switch (result.outcome) {
        case 'opened': return { tone: 'accent', icon: 'panel', text: `Opened a canvas for ${title} in a new panel.` };
        case 'focused': return { tone: 'accent', icon: 'panel', text: `Focused the canvas for ${title}, which was already open in a panel.` };
        case 'asked': return { tone: 'accent', icon: 'message', text: `Asked the agent to open a canvas for ${title}. Look for the line in the chat.` };
        case 'wait': return { tone: 'attention', icon: 'info', text: `The agent was just asked to open a canvas for ${result.sameSession ? title : 'another session'}. Wait ${plural(Math.max(1, Math.ceil(result.retryAfterMs / 1000)), 'second')}, then try again.` };
        default: return failedPanel(title, result.reason ?? 'the request was not sent');
    }
}

/** Why a session the conversation started has no RPI work to show, in words. */
const PROBLEM_WORDS = Object.freeze({
    'no-rpi': 'No RPI work yet',
    'not-found': 'Not on this machine',
    'no-workspace': 'Records no workspace folder',
    'no-tracking': 'Its workspace has no .copilot-tracking folder',
});

/** A session's name in the picker: its name, or the first eight characters of its ID. */
export const sessionLabel = (entry) => entry.name ?? `Session ${entry.sessionId.slice(0, 8)}`;

/**
 * One row of the picker. A session with no RPI work says why and offers no controls. Otherwise the row has
 * Show here, unless the canvas already shows the session, and Open in new panel; both name the session.
 *
 * @param {any} entry
 * @param {boolean} shown the canvas shows this session
 * @param {{ idPrefix: string, onShow: (entry: any) => void, onOpen: (ref: { session: string, title: string }) => void }} options
 */
function sessionRow(entry, shown, options) {
    const name = sessionLabel(entry);
    const where = [entry.repository, entry.branch].filter(Boolean).join(' · ');
    const you = entry.own ? badge({ icon: 'message', label: 'This chat', tone: 'accent' }) : null;
    const title = h('strong', { class: 'copilot-session-title', text: name });
    const place = where ? h('p', { class: 'meta', text: where }) : null;
    if (!entry.task) {
        return h('li', { class: 'copilot-session', dataset: { session: entry.sessionId } },
            h('div', { class: 'copilot-session-card' },
                title,
                place,
                h('p', { class: 'meta copilot-reason' }, icon('info'), h('span', { text: PROBLEM_WORDS[entry.problem] ?? PROBLEM_WORDS['no-rpi'] })),
                you ? h('div', { class: 'copilot-session-facts' }, you) : null));
    }
    const phase = PHASE_META[entry.task.phase]?.label ?? 'Phase not recorded';
    const status = known(TASK_STATUS, entry.task.status)?.label ?? entry.task.status;
    const id = entry.sessionId;
    return h('li', { class: 'copilot-session', dataset: { session: id } },
        h('div', { class: 'copilot-session-card' },
            title,
            place,
            h('p', { class: 'meta copilot-task', text: [entry.task.title, phase, status].join(' · ') }),
            h('div', { class: 'copilot-session-facts' },
                you,
                shown ? badge({ icon: 'eye', label: 'Shown', tone: 'accent' }) : null,
                entry.live ? badge({ icon: 'live', label: 'Canvas running', tone: 'success' }) : badge({ icon: 'live-off', label: 'No canvas running', tone: 'muted' })),
            h('div', { class: 'btn-row' },
                shown ? null : button('Show here', { iconName: 'arrow-right', onClick: () => options.onShow(entry), attrs: { 'aria-label': `Show here: ${name}`, 'data-key': `${options.idPrefix}-show-${id}` } }),
                button('Open in new panel', { iconName: 'panel', onClick: () => options.onOpen({ session: id, title: name }), attrs: { 'aria-label': `Open in new panel: ${name}`, 'data-key': `${options.idPrefix}-open-${id}` } }))));
}

/**
 * What a Refresh of the picker found, in words for the polite announcer: the failure, that no session has RPI
 * work, or how many sessions each group lists.
 *
 * @param {{ list: { sessions: any[] } | null, error: string | null }} outcome
 */
export function pickerAnnouncement({ list, error }) {
    if (error) return `Sessions could not be listed: ${error}`;
    const sessions = list?.sessions ?? [];
    if (!sessions.length) return 'No sessions with RPI work were found on this machine.';
    const started = sessions.filter((entry) => entry.mine).length;
    const others = sessions.length - started;
    const parts = [
        started ? `${plural(started, 'session')} this chat started` : null,
        others ? `${plural(others, started ? 'other session' : 'session')} with RPI work` : null,
    ].filter(Boolean);
    return `Listed ${parts.join(' and ')}.`;
}

/**
 * The RPI sessions this conversation can show, as a group. It lists the sessions the conversation started
 * first, then the other local sessions with RPI work. Each row names the session, its repository and branch,
 * its task with phase and status in words, whether its canvas runs, and whether it is this chat or the one the
 * canvas shows. Refresh fetches the list again. `model.note` is the outcome of the last Open in new panel and
 * `model.showError` the failure of the last Show here; both show at the foot of the group.
 *
 * @param {{
 *   loading: boolean, error: string | null, list: { sessions: any[], skipped: number } | null,
 *   shown: string | null, showError: string | null, note: { tone: string, icon: string, text: string } | null,
 * }} model
 * @param {{ idPrefix: string, title: string, headingClass: string, onShow: (entry: any) => void, onOpen: (ref: { session: string, title: string }) => void, onRefresh: () => void }} options
 */
export function copilotSessionsPicker(model, options) {
    const { idPrefix, title, headingClass } = options;
    const titleId = `${idPrefix}-copilot-title`;
    const sessions = model.list?.sessions ?? [];
    const group = (key, heading, entries) => [
        h('h4', { id: `${idPrefix}-${key}`, class: 'copilot-list-title', text: heading }),
        h('ul', { class: 'copilot-session-list', 'aria-labelledby': `${idPrefix}-${key}` }, entries.map((entry) => sessionRow(entry, entry.sessionId === model.shown, options))),
    ];
    const started = sessions.filter((entry) => entry.mine);
    const others = sessions.filter((entry) => !entry.mine);
    return h('div', { class: 'copilot-sessions', role: 'group', 'aria-labelledby': titleId },
        h('div', { class: 'copilot-head' },
            h('h3', { id: titleId, class: headingClass, text: title }),
            button('Refresh', { iconName: 'loop', onClick: options.onRefresh, attrs: { 'data-key': `${idPrefix}-sessions-refresh`, 'aria-disabled': model.loading ? 'true' : undefined } })),
        model.loading ? h('p', { class: 'meta copilot-status', text: 'Looking for sessions…' }) : null,
        model.error ? h('p', { class: 'field-error' }, icon('alert'), h('span', { text: `Sessions could not be listed: ${model.error}` })) : null,
        model.list && !model.loading && sessions.length === 0 ? h('p', { class: 'meta', text: 'No sessions with RPI work were found on this machine.' }) : null,
        started.length ? group('started', 'Sessions this chat started', started) : null,
        others.length ? group('others', 'Other sessions with RPI work', others) : null,
        // The page announces a failed Show here once, when it happens, so the text that stays is not an alert.
        model.showError ? h('p', { class: 'field-error' }, icon('alert'), h('span', { text: model.showError })) : null,
        model.note ? h('p', { class: ['copilot-note', 'notice', `tone-${model.note.tone}`] }, icon(model.note.icon, { className: 'status-note-icon' }), h('span', { text: model.note.text })) : null);
}

/**
 * The session menu's content, in order: the session's name and follow state, its loops as a tree, the
 * Copilot sessions group when the page passes its picker, then the workspace's other sessions for a real
 * session, and the menu's note. A real session's other sessions come from the page.
 *
 * @param {any} ctx
 * @param {{ following: boolean, onShow?: (task: any) => void, picker?: { model: any, onShow: (entry: any) => void, onOpen: (ref: any) => void, onRefresh: () => void } }} options
 */
export function sessionMenuNodes(ctx, options) {
    const { session } = ctx.data;
    const { tree } = session.followUps;
    const rpi = session.source?.kind === 'rpi';
    const where = [tree.key, rpi ? (options.following ? 'following the agent' : 'not following the agent') : 'sample session'].filter(Boolean).join(' · ');
    return [
        h('h2', { class: 'menu-title session-menu-title', id: 'sessionMenuTitle', tabindex: '-1' }, icon('nodes'), tree.name ? `Session: ${tree.name}` : 'This session'),
        h('p', { class: 'meta session-menu-where', text: where }),
        h('h3', { class: 'menu-subtitle', text: 'Loops in this session' }),
        sessionTree(ctx, { label: `Loops in ${tree.name ?? 'this session'}, parent first`, keyPrefix: 'menu', onShow: options.onShow }),
        options.picker ? copilotSessionsPicker(options.picker.model, { idPrefix: 'menu', title: 'Copilot sessions', headingClass: 'menu-subtitle', onShow: options.picker.onShow, onOpen: options.picker.onOpen, onRefresh: options.picker.onRefresh }) : null,
        ...(rpi ? [h('h3', { class: 'menu-subtitle', text: 'Other sessions' }), h('div', { id: 'sessionList' })] : []),
        h('p', { class: 'menu-note', text: rpi ? 'Choosing a loop, or a session under Other sessions, stops following the agent; choose Follow agent at the top to catch up with it.' : 'The sample has no other loops to show. Choose a session above to show its RPI work instead.' }),
    ].filter(Boolean);
}
