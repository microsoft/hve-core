// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { check, findingVectors, object } from '../../../../skills/coding-standards/code-review/scripts/lib/model.mjs';
import { openReview, recordInterpretation, takeFeedback, TARGET_KINDS, validateOpenInput, validateTarget } from './model.mjs';
import { MAX_MODELS, MAX_SESSIONS, modelListOf, sessionListOf } from './sessions.mjs';

const schema = (properties, required = []) => ({ type: 'object', properties, required, additionalProperties: false });
export const OPEN_SCHEMA = schema({
    state: { type: 'string', description: 'Optional workspace-relative path to this review\'s review-state.json.' },
    session: { type: 'string', description: 'Optional Copilot session ID (UUID) whose workspace Code Review to display.' },
    sessions: { type: 'array', items: { type: 'string' }, maxItems: MAX_SESSIONS, description: 'Optional list of Copilot session IDs (UUIDs) to show in the session switcher.' },
    models: { type: 'array', items: { type: 'string' }, maxItems: MAX_MODELS, description: 'Optional model ID suggestions for the Review preferences Model combobox.' },
});
export const ACTIONS = [
    { name: 'get_state', description: 'Refresh from disk and summarize review identity, actual coverage, source warnings, and feedback awaiting the agent; private drafts are not returned.', inputSchema: schema({}) },
    { name: 'show_review', description: 'Connect this panel to an explicit review state or Copilot session; existing review data is preserved.', inputSchema: OPEN_SCHEMA },
    { name: 'set_sessions', description: 'Set the Copilot session IDs shown in the canvas session picker. Replaces the list; an empty list clears it.', inputSchema: schema({ sessions: { type: 'array', items: { type: 'string' }, maxItems: MAX_SESSIONS } }, ['sessions']) },
    { name: 'set_models', description: 'Set optional model ID suggestions for the Review preferences Model combobox, sorted alphanumerically. Replaces the list; an empty list clears it.', inputSchema: schema({ models: { type: 'array', items: { type: 'string' }, maxItems: MAX_MODELS } }, ['models']) },
    { name: 'focus_item', description: 'Show an area, reason, captured file/hunk, finding, provider comment, or reviewer (perspective) without changing coverage or disposition.', inputSchema: schema({ kind: { type: 'string', enum: TARGET_KINDS }, id: { type: 'string' } }, ['kind', 'id']) },
    { name: 'take_feedback', description: 'Collect explicitly queued feedback and return sent items awaiting read-back. Deduplicate by review and item ID. Unsent drafts and dismissed items remain private.', inputSchema: schema({ checkpoint: { type: 'boolean', description: 'True at dispatch, completion, and decision checkpoints.' } }) },
    { name: 'record_interpretation', description: 'Read back a sent item after applying it, or use applied=false while the change is still pending. This never updates review coverage or human sign-off.', inputSchema: schema({ feedbackId: { type: 'string' }, text: { type: 'string' }, effect: { type: 'string' }, applied: { type: 'boolean' } }, ['feedbackId', 'text', 'effect']) },
];

const WAITING_NEXT_STEP = 'Waiting for Code Review to write review-state.json; the canvas connects automatically once capture runs, or call show_review.';

function summarizeState(instanceId, record, state, extra = {}) {
    const pageConnected = record.server.subscriberCount > 0;
    if (state.waiting) {
        return {
            instanceId, waiting: true, status: 'waiting', reason: 'waiting-for-review',
            repository: state.repository, state: state.statePath, boundSession: state.boundSession ?? null,
            detail: state.detail ?? null, warning: state.warning ?? null, pageConnected,
            availableModels: state.availableModels ?? [], nextStep: WAITING_NEXT_STEP, ...extra,
        };
    }
    return {
        instanceId, waiting: false, reviewId: state.reviewId, snapshotId: state.snapshotId, revision: state.revision,
        state: state.statePath, status: state.status, outcome: state.outcome, stale: state.stale, warning: state.warning,
        focus: record.focus, pageConnected, boundSession: state.boundSession ?? null,
        areas: state.areas.map((area) => ({ id: area.id, title: area.title, status: area.status, perspectives: area.work.map((work) => ({ id: work.id, perspective: work.perspective, status: work.status })) })),
        files: state.files.slice(0, 50).map((file) => ({ id: file.id, path: file.newPath ?? file.oldPath, status: file.status })),
        findings: state.findings.slice(0, 50).map((finding) => ({ id: finding.id, severity: finding.severity, vectors: findingVectors(state, finding), disposition: finding.disposition })),
        reviewers: state.reviewers,
        reviewPreferences: state.reviewPreferences ?? null,
        availableModels: state.availableModels ?? [],
        totals: { files: state.files.length, findings: state.findings.length, summaryLimit: 50 },
        feedback: { revision: state.feedback.revision, queued: state.feedback.items.filter((item) => item.status === 'queued').length, awaitingInterpretation: state.feedback.items.filter((item) => item.status === 'sent').map((item) => item.id) },
        ...extra,
    };
}

export async function invokeAction(registry, context) {
    const record = registry.get(context.instanceId);
    check(record, 'Open this canvas instance before invoking actions.', 'not_found');
    const input = context.input ?? {};
    if (context.actionName === 'show_review') {
        const parsed = validateOpenInput(input);
        const next = await openReview(context.session?.workingDirectory ?? record.source.repository, input, record.sessionOptions);
        record.source = next;
        record.focus = null;
        if (parsed.sessions !== undefined) record.sessions = parsed.sessions;
        if (parsed.models !== undefined) record.models = parsed.models;
        await record.server.reset();
        const state = await record.server.state();
        return summarizeState(context.instanceId, record, state);
    }
    if (context.actionName === 'set_sessions') {
        object(input, ['sessions'], 'sessions update');
        const sessions = sessionListOf(input.sessions);
        record.sessions = sessions;
        record.server.notify();
        return { sessions: sessions.length };
    }
    if (context.actionName === 'set_models') {
        object(input, ['models'], 'models update');
        const models = modelListOf(input.models);
        record.models = models;
        record.server.notify();
        return { models: models.length };
    }
    if (context.actionName === 'focus_item') {
        object(input, ['kind', 'id'], 'focus');
        const state = await record.server.state();
        check(!state.waiting, 'Waiting for Code Review to write review-state.json before focusing evidence.', 'not_connected');
        check(!state.stale, 'Refresh the invalid source before focusing evidence.', 'stale_target');
        record.focus = validateTarget({ ...input, snapshotId: state.snapshotId }, record.source);
        record.focusRevision = (record.focusRevision ?? 0) + 1;
        record.server.notify();
        const updated = await record.server.state();
        const delivered = record.server.subscriberCount > 0;
        const delivery = delivered
            ? { delivered: true }
            : { delivered: false, reason: 'No canvas page is connected; focus request queued until a page connects.' };
        return summarizeState(context.instanceId, record, updated, delivery);
    }
    if (context.actionName === 'take_feedback') {
        object(input, [], 'feedback checkpoint', ['checkpoint']);
        if (input.checkpoint !== undefined) check(typeof input.checkpoint === 'boolean', 'checkpoint must be boolean.', 'invalid_input');
        const state = await record.server.state();
        check(!state.waiting, 'Waiting for Code Review to write review-state.json before collecting feedback.', 'not_connected');
        const result = await takeFeedback(record.source);
        record.server.notify();
        return { reviewId: record.source.state.reviewId, snapshotId: record.source.state.snapshotId, ...result };
    }
    if (context.actionName === 'record_interpretation') {
        const state = await record.server.state();
        check(!state.waiting, 'Waiting for Code Review to write review-state.json before recording read-back.', 'not_connected');
        const feedback = await recordInterpretation(record.source, input);
        record.server.notify();
        return { reviewId: record.source.state.reviewId, revision: feedback.revision, feedbackId: input.feedbackId, applied: input.applied !== false };
    }
    check(context.actionName === 'get_state', 'Unknown canvas action.', 'invalid_input');
    object(input, [], 'state request');
    const state = await record.server.state();
    return summarizeState(context.instanceId, record, state);
}
