// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';

import { createActionHandlers } from '../lib/actions.mjs';
import {
    claimDelivery,
    composeDelivery,
    createFeedback,
    deriveView,
    editFeedback,
    markDelivered,
    ModelError,
    OPTIONAL_SKILLS,
    setExecutionPlan,
    setOptionalSkill,
    transitionFeedback,
    upgradeSession,
    validateSession,
} from '../lib/model.mjs';
import { buildScenario, SCENARIO_ID } from '../lib/scenario.mjs';
import { assembleSession } from '../lib/source/assemble.mjs';
import { parseCritique, parsePlan, parseRefinement, parseReview, parseState } from '../lib/source/parse.mjs';
import { createCanvasServer } from '../lib/server.mjs';
import { createStore } from '../lib/store.mjs';
import { elements, installFakeDom, serialize } from './helpers/fake-dom.mjs';
import { FIXTURE_NOW, PATHS, PLAN, REFINEMENT, REVIEW, ROOT_STATE } from './helpers/rpi-fixture.mjs';

const NOW = '2026-10-26T12:00:00.000Z';
const html = (nodes) => (Array.isArray(nodes) ? nodes : [nodes]).flat(Infinity).filter(Boolean).map(serialize).join('');
const textOf = (markup) => markup.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim();

class FakeCanvasError extends Error {
    constructor(code, message) {
        super(message);
        this.code = code;
    }
}
const makeError = (code, message) => new FakeCanvasError(code, message);

let tmp;
let restoreDom;
let components;
let dom;
let planView;
let reviewView;
let makeContext;

before(async () => {
    tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'rpi-workflow-optional-skills-'));
    restoreDom = installFakeDom();
    dom = await import('../ui/dom.mjs');
    components = await import('../ui/components.mjs');
    planView = await import('../ui/view-plan.mjs');
    reviewView = await import('../ui/view-review.mjs');
    ({ makeContext } = await import('./helpers/render-views.mjs'));
});

after(async () => {
    restoreDom();
    await fs.rm(tmp, { recursive: true, force: true });
});

describe('optional_skills and execution_metadata parsing and assembly', () => {
    it('parses explicit optional_skills, execution_metadata, and challenge/walkthrough artifact pointers', () => {
        const raw = {
            ...ROOT_STATE,
            active_phase: 'Plan',
            status: 'active',
            session_status: 'running',
            artifact_paths: {
                challenge: '.copilot-tracking/challenges/2026-01-15/trail-maps-challenge.md',
                research: null,
                plan: PATHS.plan,
                critique: null,
                changes: null,
                review: null,
                refinement: null,
                walkthrough: '.copilot-tracking/walkthroughs/2026-01-15/trail-maps-walkthrough.md',
            },
            optional_skills: {
                challenger: { status: 'completed', decided_by: 'user', reason: 'Framed offline sync scope' },
                research: { status: 'skipped', decided_by: 'default', reason: null },
                plan_critique: { status: 'included', decided_by: 'agent', reason: 'Multi-phase plan' },
                refine: { status: 'disabled', decided_by: 'canvas', reason: 'Small targeted fix' },
                // Legacy walkthrough key in optional_skills is ignored without warning
                walkthrough: { status: 'completed', decided_by: 'canvas', reason: 'Legacy state' },
            },
            execution_plan: {
                implement: { target: 'new-session', subagents: 'use', model: 'gemini-4-hydrogen', note: 'Test each task' },
                'follow-up': { target: 'coordinator', subagents: 'none', model: null, note: null },
            },
            execution_metadata: {
                review_isolation: 'fresh-subagent',
                critique_isolation: 'fresh-session',
                refine_isolation: 'inline',
                subagent_runs: [
                    { phase: 'Plan Critique', skill: 'rpi', agent: 'general-purpose', model: 'claude-sonnet-5', reasoning_effort: 'high', context_tier: 'default', isolated: true },
                ],
            },
        };
        const state = parseState(raw);
        assert.deepEqual(state.warnings, []);
        assert.equal(state.artifacts.challenge, '.copilot-tracking/challenges/2026-01-15/trail-maps-challenge.md');
        assert.equal(state.artifacts.walkthrough, '.copilot-tracking/walkthroughs/2026-01-15/trail-maps-walkthrough.md');
        assert.deepEqual(state.documents.challenge, ['.copilot-tracking/challenges/2026-01-15/trail-maps-challenge.md']);
        assert.deepEqual(state.documents.walkthrough, ['.copilot-tracking/walkthroughs/2026-01-15/trail-maps-walkthrough.md']);

        const { session, warnings } = assembleSession({
            id: 'rpi-plan-first',
            state,
            artifacts: { plan: parsePlan(PLAN) },
            statePath: PATHS.rootState,
            now: FIXTURE_NOW,
        });
        assert.deepEqual(warnings, []);
        assert.doesNotThrow(() => validateSession(session));
        // Plan-first task without research marks Research skipped (not done or blocked)
        assert.equal(session.phases.research.status, 'skipped');
        assert.equal(session.phases.plan.status, 'active');
        assert.equal(session.optionalSkills.challenger.status, 'completed');
        assert.equal(session.optionalSkills.research.status, 'skipped');
        assert.equal(session.optionalSkills.plan_critique.status, 'included');
        assert.equal(session.optionalSkills.plan_critique.decidedBy, 'agent');
        assert.equal(session.optionalSkills.refine.status, 'disabled');
        assert.equal(session.optionalSkills.refine.decidedBy, 'canvas');
        assert.equal(session.optionalSkills.walkthrough, undefined, 'walkthrough is no longer a selectable optional phase');
        assert.equal(session.executionPlan.implement.target, 'new-session');
        assert.equal(session.executionPlan.implement.subagents, 'use');
        assert.equal(session.executionPlan.implement.model, 'gemini-4-hydrogen');
        assert.equal(session.executionPlan.implement.note, 'Test each task');
        assert.equal(session.executionPlan.followup.target, 'coordinator');
        assert.equal(session.executionPlan.followup.subagents, 'none');
        assert.equal(session.executionPlan.plan.target, 'current-session');
        assert.equal(session.executionMetadata.reviewIsolation, 'fresh-subagent');
        assert.equal(session.executionMetadata.critiqueIsolation, 'fresh-session');
        assert.equal(session.executionMetadata.refineIsolation, 'inline');
        assert.equal(session.executionMetadata.subagentRuns.length, 1);
        assert.equal(session.executionMetadata.subagentRuns[0].reasoningEffort, 'high');
    });

    it('falls back cleanly for legacy state files without optional_skills or execution_metadata', () => {
        const legacyState = parseState({
            ...ROOT_STATE,
            active_phase: 'Plan',
            status: 'active',
            session_status: 'running',
            artifact_paths: { research: null, plan: PATHS.plan, critique: null, changes: null, review: null },
            confirmed_decisions: [
                { decision: 'Planning critique', status: 'standard', evidence: 'Multi-phase plan' },
                { decision: 'Review step', status: 'rpi-review+rpi-refine', evidence: 'Cross-cutting change' },
            ],
        });
        assert.equal(legacyState.optionalSkills, null);
        assert.equal(legacyState.executionMetadata, null);
        const { session } = assembleSession({
            id: 'rpi-legacy',
            state: legacyState,
            artifacts: { plan: parsePlan(PLAN) },
            statePath: PATHS.rootState,
            now: FIXTURE_NOW,
        });
        assert.equal(session.phases.research.status, 'skipped');
        assert.equal(session.optionalSkills.research.status, 'skipped');
        assert.equal(session.optionalSkills.plan_critique.status, 'included');
        assert.equal(session.optionalSkills.refine.status, 'included');
        assert.equal(session.optionalSkills.challenger.status, 'skipped');
        assert.equal(session.optionalSkills.walkthrough, undefined);
        assert.equal(session.executionPlan.plan.target, 'current-session');
        assert.equal(session.executionPlan.implement.subagents, 'auto');
        assert.deepEqual(session.executionMetadata, { reviewIsolation: null, critiqueIsolation: null, refineIsolation: null, subagentRuns: [] });
    });

    it('warns on malformed optional_skills, execution_plan, and execution_metadata without crashing', () => {
        const bad = parseState({
            task_id: 'bad',
            optional_skills: { refine: { status: 'mystery', decided_by: 'robot' } },
            execution_plan: { implement: { target: 'mars', subagents: 'always' } },
            execution_metadata: { review_isolation: 'quantum', subagent_runs: 'nope' },
        });
        assert.ok(bad.warnings.some((w) => /optional_skills\.refine.*status/.test(w)));
        assert.ok(bad.warnings.some((w) => /optional_skills\.refine.*decided_by/.test(w)));
        assert.ok(bad.warnings.some((w) => /execution_plan\.implement.*target/.test(w)));
        assert.ok(bad.warnings.some((w) => /execution_plan\.implement.*subagents/.test(w)));
        assert.ok(bad.warnings.some((w) => /review_isolation/.test(w)));
        assert.ok(bad.warnings.some((w) => /subagent_runs is not a list/.test(w)));
    });

    it('upgrades partial stored optionalSkills/executionPlan and rejects invalid decidedBy, executionPlan, or isolation modes', () => {
        const doc = buildScenario('plan', Date.parse(NOW));
        doc.optionalSkills = { refine: { status: 'included', decidedBy: 'agent', reason: 'Keep' } };
        delete doc.executionPlan;
        delete doc.executionMetadata;
        const upgraded = upgradeSession(doc);
        assert.deepEqual(Object.keys(upgraded.optionalSkills), [...OPTIONAL_SKILLS]);
        assert.equal(upgraded.optionalSkills.refine.reason, 'Keep');
        assert.equal(upgraded.optionalSkills.challenger.status, 'skipped');
        assert.equal(upgraded.executionPlan.implement.target, 'current-session');
        assert.deepEqual(upgraded.executionMetadata.subagentRuns, []);
        assert.doesNotThrow(() => validateSession(upgraded));

        const badDecided = structuredClone(upgraded);
        badDecided.optionalSkills.refine.decidedBy = 'robot';
        assert.throws(() => validateSession(badDecided), (error) => error instanceof ModelError && error.code === 'storage_corrupt');

        const badPlan = structuredClone(upgraded);
        badPlan.executionPlan.implement.target = 'elsewhere';
        assert.throws(() => validateSession(badPlan), (error) => error instanceof ModelError && error.code === 'storage_corrupt');

        const badIso = structuredClone(upgraded);
        badIso.executionMetadata.reviewIsolation = 'quantum';
        assert.throws(() => validateSession(badIso), (error) => error instanceof ModelError && error.code === 'storage_corrupt');
    });
});

describe('skill-control, workflow-pref, and save-instructions feedback lifecycle, delivery, and actions', () => {
    it('creates, edits, supersedes, undoes, formats, and delivers skill-control directives including skip', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        // Disable agent-included refine
        const disabled = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'disable', text: 'Keep review fast.' }, NOW);
        session = disabled.session;
        const fbId = disabled.result.id;
        assert.equal(disabled.result.skill, 'refine');
        assert.equal(disabled.result.action, 'disable');
        assert.equal(disabled.result.desiredStatus, 'disabled');
        assert.equal(deriveView(session).pendingSkillControls.refine.action, 'disable');

        // Edit optional note (including clearing it)
        session = editFeedback(session, fbId, 'Only run review.', NOW).session;
        assert.equal(session.feedback.find((item) => item.id === fbId).text, 'Only run review.');
        session = editFeedback(session, fbId, '', NOW).session;
        assert.equal(session.feedback.find((item) => item.id === fbId).text, '');

        // Skip active challenger too
        const skipped = createFeedback(session, { kind: 'skill-control', skill: 'challenger', action: 'skip', text: 'Already scoped.' }, NOW);
        session = skipped.session;
        assert.equal(skipped.result.desiredStatus, 'skipped');

        // Composed delivery unambiguously names optional_skills.<key> -> skipped|disabled (decided_by: "canvas")
        const delivery = composeDelivery(session, [fbId, skipped.result.id], NOW, { canvas: { handle: 'K7QF', instanceId: 'i1' } });
        assert.match(delivery.prompt, /Optional phase directive: Refine: Disable/);
        assert.match(delivery.prompt, /Directive: set optional_skills\.refine -> "disabled" \(decided_by: "canvas"\)/);
        assert.match(delivery.prompt, /Optional phase directive: Challenge: Skip/);
        assert.match(delivery.prompt, /Directive: set optional_skills\.challenger -> "skipped" \(decided_by: "canvas"\)/);
        assert.match(delivery.prompt, /Note: Already scoped\./);
        assert.match(delivery.displayPrompt, /2 optional phase directives/);

        // Superseding an unsent directive for the same skill dismisses the prior one
        const flipped = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'request' }, NOW);
        session = flipped.session;
        assert.equal(session.feedback.find((item) => item.id === fbId).state, 'dismissed');
        assert.equal(deriveView(session).pendingSkillControls.refine.id, flipped.result.id);

        // Undo dismisses it cleanly
        session = transitionFeedback(session, flipped.result.id, 'dismissed', { by: 'user' }, NOW).session;
        assert.equal(deriveView(session).pendingSkillControls.refine, undefined);
    });

    it('creates, supersedes, formats, and delivers workflow-pref and save-instructions directives', () => {
        let session = buildScenario('plan', Date.parse(NOW));
        const pref = createFeedback(session, {
            kind: 'workflow-pref',
            phase: 'implement',
            target: 'new-session',
            subagents: 'none',
            model: 'gemini-4-hydrogen',
            note: 'Keep commits small',
        }, NOW);
        session = pref.session;
        assert.equal(pref.result.phase, 'implement');
        assert.equal(pref.result.executionTarget, 'new-session');
        assert.equal(pref.result.subagents, 'none');
        assert.equal(deriveView(session).pendingWorkflowPrefs.implement.target, 'new-session');

        // Supersede same-phase workflow-pref cleanly
        const pref2 = createFeedback(session, { kind: 'workflow-pref', phase: 'implement', target: 'coordinator', subagents: 'use' }, NOW);
        session = pref2.session;
        assert.equal(session.feedback.find((item) => item.id === pref.result.id).state, 'dismissed');

        const saveAgents = createFeedback(session, {
            kind: 'save-instructions',
            destination: 'agents-md',
            summary: 'Save 2 RPI workflow preferences to AGENTS.md',
            items: ['Challenge: requested', 'Implement: Coordinator, Subagents'],
        }, NOW);
        session = saveAgents.session;
        const saveSkill = createFeedback(session, {
            kind: 'save-instructions',
            destination: 'rpi-skill',
            summary: 'Save preferences to repo RPI skill',
            items: ['Critique: disabled'],
        }, NOW);
        session = saveSkill.session;

        const delivery = composeDelivery(session, [pref2.result.id, saveAgents.result.id, saveSkill.result.id], NOW, { canvas: { handle: 'K7QF', instanceId: 'i1' } });
        assert.match(delivery.prompt, /Workflow preference: Implement: Coordinator, Always subagents/);
        assert.match(delivery.prompt, /Directive: update execution_plan\.implement for this session\/coordinator only/);
        assert.match(delivery.prompt, /Save to AGENTS\.md/);
        assert.match(delivery.prompt, /destination="agents-md"/);
        assert.match(delivery.prompt, /Save to RPI skill/);
        assert.match(delivery.prompt, /destination="rpi-skill"/);

        // Sent workflow-pref clears once executionPlan satisfies it
        const sent = markDelivered(session, [pref2.result.id], 'send', NOW).session;
        assert.equal(deriveView(sent).pendingWorkflowPrefs.implement.state, 'sent');
        const applied = setExecutionPlan(sent, { phase: 'implement', target: 'coordinator', subagents: 'use' }, NOW).session;
        assert.equal(deriveView(applied).pendingWorkflowPrefs.implement, undefined);
    });

    it('protects user/canvas optional_skills overrides (including skipped) from being overwritten by agent updates', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        session = setOptionalSkill(session, { skill: 'refine', status: 'disabled', decidedBy: 'canvas', reason: 'User opted out' }, NOW).session;
        assert.equal(session.optionalSkills.refine.status, 'disabled');
        assert.throws(
            () => setOptionalSkill(session, { skill: 'refine', status: 'included', decidedBy: 'agent', reason: 'Trying to re-enable' }, NOW),
            (error) => error instanceof ModelError && error.code === 'invalid_state',
        );
        // Canvas skip lock on challenger
        session = setOptionalSkill(session, { skill: 'challenger', status: 'skipped', decidedBy: 'canvas', reason: 'User skipped' }, NOW).session;
        assert.throws(
            () => setOptionalSkill(session, { skill: 'challenger', status: 'running', decidedBy: 'agent' }, NOW),
            (error) => error instanceof ModelError && error.code === 'invalid_state',
        );
        // Canvas/user can re-enable it, and agent may progress a requested phase to running/completed
        session = setOptionalSkill(session, { skill: 'challenger', status: 'requested', decidedBy: 'canvas', reason: 'User asked' }, NOW).session;
        assert.throws(
            () => setOptionalSkill(session, { skill: 'challenger', status: 'skipped', decidedBy: 'agent' }, NOW),
            (error) => error instanceof ModelError && error.code === 'invalid_state',
        );
        session = setOptionalSkill(session, { skill: 'challenger', status: 'running', decidedBy: 'agent' }, NOW).session;
        assert.equal(session.optionalSkills.challenger.status, 'running');
        assert.equal(session.optionalSkills.challenger.reason, 'User asked', 'omitting reason preserves existing rationale');
        session = setOptionalSkill(session, { skill: 'challenger', status: 'completed', decidedBy: 'agent', reason: null }, NOW).session;
        assert.equal(session.optionalSkills.challenger.reason, null, 'explicit null clears rationale');
    });

    it('clears sent pendingSkillControls once optionalSkills satisfies the directive and hides Undo while sending', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        const made = createFeedback(session, { kind: 'skill-control', skill: 'challenger', action: 'request' }, NOW);
        session = made.session;
        const id = made.result.id;

        // While claimed for delivery, UI shows Sending and hides Undo so user cannot trigger a 409
        const claimed = claimDelivery(session, [id], NOW).session;
        const claimedHtml = html(components.optionalSkillControl(makeContext(claimed, 'implement'), 'challenger'));
        assert.match(textOf(claimedHtml), /Sending/);
        assert.doesNotMatch(claimedHtml, /skill-undo-challenger/);

        // Once sent, pending overlay shows Sent: Request until state reflects the directive
        const sent = markDelivered(session, [id], 'send', NOW).session;
        assert.equal(deriveView(sent).pendingSkillControls.challenger.state, 'sent');

        // When state.json updates to requested, running, or completed without record_interpretation, overlay clears
        for (const status of ['requested', 'running', 'completed']) {
            const progressed = { ...sent, optionalSkills: { ...sent.optionalSkills, challenger: { status, decidedBy: 'canvas', reason: null } } };
            assert.equal(deriveView(progressed).pendingSkillControls.challenger, undefined, `clears Sent overlay when status is ${status}`);
        }
    });

    it('exposes optionalSkills/executionPlan in get_state, all 3 directive shapes in take_feedback, and set_execution_plan on sample', async () => {
        const store = createStore({ root: path.join(tmp, 'actions') });
        await store.create(buildScenario('implement', Date.parse(NOW)));
        const server = { url: 'http://127.0.0.1:1/?k=t', address: 'http://127.0.0.1:1/', editor: null, clientInfo: null, streamClients: 1, focus: () => ({ delivered: true }), notifyReload: () => {} };
        const handlers = createActionHandlers({ getInstance: () => ({ server, sessionId: SCENARIO_ID, instanceId: 'i1', handle: 'K7QF' }), store, makeError });
        const call = (name, input) => handlers[name]({ instanceId: 'i1', input });

        const state = await call('get_state', {});
        assert.equal(state.optionalSkills.refine.status, 'included');
        assert.equal(state.executionPlan.implement.target, 'new-session');
        assert.equal(state.executionMetadata.critiqueIsolation, 'fresh-subagent');

        await store.update(SCENARIO_ID, (s) => createFeedback(s, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW), { by: 'user' });
        await store.update(SCENARIO_ID, (s) => createFeedback(s, { kind: 'workflow-pref', phase: 'review', target: 'coordinator', subagents: 'none', model: 'gemini-4-neon', note: 'Focus on API diff' }, NOW), { by: 'user' });
        await store.update(SCENARIO_ID, (s) => createFeedback(s, { kind: 'save-instructions', destination: 'agents-md', summary: 'Save preferences', items: ['Refine: disabled'] }, NOW), { by: 'user' });
        const taken = await call('take_feedback', {});
        const directive = taken.items.find((item) => item.kind === 'skill-control');
        assert.equal(directive.skill, 'refine');
        assert.equal(directive.action, 'disable');
        assert.equal(directive.desiredStatus, 'disabled');

        const prefItem = taken.items.find((item) => item.kind === 'workflow-pref');
        assert.deepEqual([prefItem.phase, prefItem.target, prefItem.subagents, prefItem.model, prefItem.note], ['review', 'coordinator', 'none', 'gemini-4-neon', 'Focus on API diff']);

        const saveItem = taken.items.find((item) => item.kind === 'save-instructions');
        assert.deepEqual([saveItem.destination, saveItem.summary, saveItem.items], ['agents-md', 'Save preferences', ['Refine: disabled']]);

        const updated = await call('set_optional_skill', { skill: 'refine', status: 'disabled', decidedBy: 'canvas', reason: 'Disabled via canvas' });
        assert.equal(updated.optionalSkills.refine.status, 'disabled');
        assert.equal(updated.optionalSkills.refine.decidedBy, 'canvas');

        const updatedPlan = await call('set_execution_plan', { phase: 'review', target: 'coordinator', subagents: 'none', model: 'gemini-4-neon', note: 'Focus on API diff' });
        assert.equal(updatedPlan.executionPlan.review.target, 'coordinator');
        assert.equal(updatedPlan.executionPlan.review.subagents, 'none');

        await call('record_interpretation', { feedbackId: directive.id, text: 'Disabled optional_skills.refine.', effect: 'Refinement will be skipped' });
        const afterState = await store.load(SCENARIO_ID);
        assert.equal(afterState.feedback.find((item) => item.id === directive.id).state, 'applied');
        assert.equal(deriveView(afterState).pendingSkillControls.refine, undefined);
        store.close();
    });

    it('rejects set_optional_skill and set_execution_plan with source_managed on RPI file-backed canvases', async () => {
        const store = createStore({ root: path.join(tmp, 'managed') });
        const { session } = assembleSession({
            id: 'rpi-managed',
            state: parseState(ROOT_STATE),
            artifacts: { plan: parsePlan(PLAN) },
            statePath: PATHS.rootState,
            now: FIXTURE_NOW,
        });
        await store.create(session);
        const server = { url: 'http://127.0.0.1:1/?k=t', address: 'http://127.0.0.1:1/', editor: null, clientInfo: null, streamClients: 1, focus: () => ({ delivered: true }), notifyReload: () => {} };
        const handlers = createActionHandlers({
            getInstance: () => ({ server, sessionId: session.id, instanceId: 'i1', handle: 'K7QF', source: { kind: 'rpi', taskId: session.task.id } }),
            store,
            makeError,
        });
        await assert.rejects(
            handlers.set_optional_skill({ instanceId: 'i1', input: { skill: 'refine', status: 'disabled', decidedBy: 'canvas' } }),
            (error) => error.code === 'source_managed' && error.message.includes(PATHS.rootState),
        );
        await assert.rejects(
            handlers.set_execution_plan({ instanceId: 'i1', input: { phase: 'implement', target: 'new-session' } }),
            (error) => error.code === 'source_managed' && error.message.includes(PATHS.rootState),
        );
        store.close();
    });
});

describe('UI rendering for optional phases in Workflow preferences, circle vocabulary, Research bar, and fresh-context badges', () => {
    it('renders core + optional phase tabs in Workflow preferences with Request/Skip/Disable/Undo and clean feedback labels', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        session = setOptionalSkill(session, { skill: 'challenger', status: 'running', decidedBy: 'agent', reason: 'Active challenge from AGENTS.md' }, NOW).session;
        const ctx = makeContext(session, 'implement');
        ctx.ui.openDetails.add('workflow-prefs');
        ctx.ui.prefDraft = { selected: 'challenger', phase: 'plan', target: 'current-session', subagents: 'auto', model: '', note: '' };
        const panelHtml = html(components.workflowPreferencesPanel(ctx));
        const panelText = textOf(panelHtml);
        assert.match(panelText, /Core phases/);
        assert.match(panelText, /Optional phases/);
        for (const label of ['Challenge', 'Research', 'Critique', 'Refine']) {
            assert.ok(panelText.includes(label), `includes ${label}`);
        }
        assert.doesNotMatch(panelText, /Walkthrough|Plan critique/, 'Walkthrough removed and Plan critique renamed to Critique');
        assert.match(panelHtml, /data-key="prefs-skill-skip-challenger"[^>]*aria-label="Skip Challenge"/);

        // Selecting refine shows Included by agent + Disable button
        ctx.ui.prefDraft = { selected: 'refine', phase: 'review', target: 'new-session', subagents: 'auto', model: '', note: '' };
        const refineHtml = html(components.workflowPreferencesPanel(ctx));
        assert.match(textOf(refineHtml), /Included by agent/);
        assert.match(refineHtml, /data-key="prefs-skill-disable-refine"[^>]*aria-label="Disable Refine"/);

        // Disabled research -> Enable button
        const disabledResearch = setOptionalSkill(session, { skill: 'research', status: 'disabled', decidedBy: 'canvas', reason: 'Local only' }, NOW).session;
        const resCtx = makeContext(disabledResearch, 'implement');
        resCtx.ui.openDetails.add('workflow-prefs');
        resCtx.ui.prefDraft = { selected: 'research', phase: 'research', target: 'current-session', subagents: 'auto', model: '', note: '' };
        assert.match(html(components.workflowPreferencesPanel(resCtx)), /data-key="prefs-skill-request-research"[^>]*aria-label="Enable Research"/);

        // Queue a pending disable on refine + skip on challenger and verify Pending + Undo + clean non-wrapping feedback labels
        session = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW).session;
        session = createFeedback(session, { kind: 'skill-control', skill: 'challenger', action: 'skip' }, NOW).session;
        const pendingCtx = makeContext(session, 'implement');
        const refineControlOut = html(components.optionalSkillControl(pendingCtx, 'refine'));
        const chalControlOut = html(components.optionalSkillControl(pendingCtx, 'challenger'));
        assert.match(textOf(refineControlOut), /Pending: Disable/);
        assert.match(textOf(chalControlOut), /Pending: Skip/);
        assert.match(refineControlOut, /data-key="skill-undo-refine"/);
        assert.match(chalControlOut, /data-key="skill-undo-challenger"/);
        assert.ok(components.waitingCount(pendingCtx) >= 2, 'increments Review and send waiting count');

        // Both steering panel and Review & send show clean non-wrapping labels without (rpi-*) parentheticals
        const steerOut = textOf(html(components.steerPanel(pendingCtx)));
        assert.match(steerOut, /Refine: Disable/);
        assert.match(steerOut, /Challenge: Skip/);
        assert.doesNotMatch(steerOut, /\(rpi-(?:challenger|refine|plan-critique|research)\)/);

        const sheetOut = textOf(html(components.reviewSheet(pendingCtx)));
        assert.match(sheetOut, /Refine: Disable/);
        assert.match(sheetOut, /Challenge: Skip/);
        assert.doesNotMatch(sheetOut, /\(rpi-(?:challenger|refine|plan-critique|research)\)/);
    });

    it('maps circle-checkmark states, detects partial-repeat phases when Research is requested, and renders Research request bar', () => {
        assert.equal(dom.optionalRailCircle({ status: 'skipped', decidedBy: 'default' }).icon, 'dash-circle', 'dotted circle for optional');
        assert.equal(dom.optionalRailCircle({ status: 'included', decidedBy: 'agent' }).icon, 'circle', 'solid circle for scheduled');
        assert.equal(dom.optionalRailCircle({ status: 'requested', decidedBy: 'user' }).icon, 'circle', 'solid circle for requested');
        assert.equal(dom.optionalRailCircle({ status: 'running', decidedBy: 'agent' }).icon, 'active', 'active dot for running');
        assert.equal(dom.optionalRailCircle({ status: 'completed', decidedBy: 'agent' }).icon, 'check-circle', 'green check for completed');
        assert.equal(dom.optionalRailCircle({ status: 'disabled', decidedBy: 'canvas' }).icon, 'slash-circle', 'slash circle for disabled');
        const updating = dom.optionalRailCircle({ status: 'completed', decidedBy: 'agent' }, { pendingAction: 'request' });
        assert.deepEqual([updating.icon, updating.tone], ['check-slash', 'success'], 'green refresh-arc checkmark when completed earlier & rerunning');

        // Requesting research during Review marks completed Research, Plan, and Implement as partial-repeat (updating)
        let reviewSession = buildScenario('review', Date.parse(NOW));
        reviewSession = createFeedback(reviewSession, { kind: 'skill-control', skill: 'research', action: 'request', text: 'Re-check storage quotas' }, NOW).session;
        const repeating = dom.partialRepeatPhases(reviewSession, deriveView(reviewSession));
        assert.ok(repeating.has('research') && repeating.has('plan') && repeating.has('implement'), 'marks completed research, plan, and implement as partial-repeat');

        // Research request bar renders inside Research view in any phase
        const beforeCtx = makeContext(buildScenario('review', Date.parse(NOW)), 'research');
        const barHtml = html(components.researchRequestBar(beforeCtx));
        assert.match(textOf(barHtml), /Request more research/);
        assert.match(textOf(barHtml), /will update completed Plan &amp; Implement/);
        assert.match(barHtml, /id="research-request-topic"/);

        const afterCtx = makeContext(reviewSession, 'research');
        const afterHtml = html(components.researchRequestBar(afterCtx));
        assert.match(textOf(afterHtml), /Pending: Request/);
        assert.match(afterHtml, /data-key="research-req-undo"/);
    });

    it('keeps ui/index.html shell free of removed bars, uses a distinct #i-check-slash glyph, and keeps reviewSheet copy current', async () => {
        const htmlText = await fs.readFile(new URL('../ui/index.html', import.meta.url), 'utf8');
        assert.doesNotMatch(htmlText, /id="skillsBar"/, 'dedicated Optional phases strip removed');
        assert.doesNotMatch(htmlText, /id="needsBtn"/, 'standalone All clear / Needs you button removed');
        assert.doesNotMatch(htmlText, /id="shortcutsBtn"/, 'standalone Keyboard shortcuts button removed');
        assert.doesNotMatch(htmlText, /role="tablist"[^>]*id="phaseRail"/, 'phaseRail container does not directly wrap non-tab sub-skill controls in role=tablist');
        assert.match(htmlText, /id="appearanceMenu"[\s\S]*id="openShortcutsBtn"[\s\S]*View keyboard shortcuts/, 'shortcuts moved into Appearance & settings menu');
        assert.match(htmlText, /id="liveBtn"[\s\S]*id="liveNeedsCount"/, '#liveBtn carries overloaded needs count slot');

        const checkSlashSymbol = htmlText.match(/<symbol id="i-check-slash"[^>]*>([\s\S]*?)<\/symbol>/)?.[1] ?? '';
        const slashCircleSymbol = htmlText.match(/<symbol id="i-slash-circle"[^>]*>([\s\S]*?)<\/symbol>/)?.[1] ?? '';
        assert.ok(checkSlashSymbol.length > 0 && slashCircleSymbol.length > 0);
        assert.notEqual(checkSlashSymbol, slashCircleSymbol, '#i-check-slash has a distinct non-color shape from #i-slash-circle');
        assert.match(checkSlashSymbol, /M5\.25 8\.5l1\.9 1\.9 3\.6-3\.9/, '#i-check-slash includes a checkmark inside its refresh arc');

        // Empty reviewSheet guidance points to current controls rather than the removed Optional phases bar (RF-005)
        const emptySheetText = textOf(html(components.reviewSheet(makeContext(buildScenario('plan', Date.parse(NOW)), 'plan'))));
        assert.doesNotMatch(emptySheetText, /Optional phases bar/);
        assert.match(emptySheetText, /phase rail, the Research tab, or Workflow preferences/);

        // Source popover heading is programmatically focusable for keepingFocus fallback (RF-003)
        const popoverHtml = html(components.sourcePopoverContent(makeContext(buildScenario('plan', Date.parse(NOW)), 'plan'), { artifact: '.copilot-tracking/plans/sample-plan.md', updatedAt: NOW }));
        assert.match(popoverHtml, /id="sourcePopoverTitle"[^>]*tabindex="-1"/);
    });

    it('renders clickable jump-to-edit executionPlanBadges and Workflow preferences UI', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        const opened = [];
        const ctx = makeContext(session, 'implement');
        ctx.act = { ...ctx.act, openWorkflowPrefPhase: (phase, field) => opened.push([phase, field]) };
        const implNodes = components.executionPlanBadges(ctx, 'implement');
        const implHtml = html(implNodes);
        const implBadges = textOf(implHtml);
        assert.match(implBadges, /New session/);
        assert.match(implBadges, /Always subagents/);
        assert.doesNotMatch(implBadges, /Model: gemini-4-hydrogen/, 'no standalone confusing Model badge in context bar');
        assert.match(implHtml, /Always use subagents · Preferred model: gemini-4-hydrogen · Click to edit in Workflow preferences/, 'preferred model surfaces in Subagents tooltip');
        assert.match(implHtml, /Phase instruction: Run unit tests after each task · Click to edit in Workflow preferences/, 'full instruction surfaces in Custom instruction tooltip');
        for (const node of implNodes) {
            assert.equal(node.localName, 'button', 'preference badges are real clickable buttons');
            node.listeners.click[0]({});
        }
        assert.deepEqual(opened, [['implement', 'target'], ['implement', 'subagents'], ['implement', 'note']], 'clicking each button jumps to its matching editor field');

        const followupHtml = html(components.executionPlanBadges(ctx, 'followup'));
        assert.match(textOf(followupHtml), /Coordinator/);
        assert.match(textOf(followupHtml), /Auto subagents/);

        // Collapsed by default with active count badge
        const collapsed = components.workflowPreferencesPanel(ctx);
        assert.equal(collapsed.getAttribute('open'), null, 'collapsed by default');
        const collapsedText = textOf(html(collapsed));
        assert.match(collapsedText, /Workflow preferences/);
        assert.match(collapsedText, /\d+ active/);

        // Expanded with separated Phase selector, Model combobox, styled Save buttons, and structured Active & pending phase cards
        session = createFeedback(session, { kind: 'workflow-pref', phase: 'review', target: 'new-session', subagents: 'use', model: 'gemini-4-neon', note: 'Strict contract check' }, NOW).session;
        session = createFeedback(session, { kind: 'save-instructions', destination: 'agents-md', summary: 'Save preferences', items: ['Review: New session, Always subagents'] }, NOW).session;
        const expandedCtx = makeContext(session, 'review');
        expandedCtx.ui.openDetails.add('workflow-prefs');
        const expanded = components.workflowPreferencesPanel(expandedCtx);
        const expandedHtml = html(expanded);
        const expandedText = textOf(expandedHtml);
        assert.match(expandedText, /2 changes/);
        assert.match(expandedText, /Core phases/);
        assert.match(expandedText, /Optional phases/);
        assert.match(expandedText, /Settings for Review/);
        assert.match(expandedText, /Auto subagents/);
        assert.match(expandedText, /Always subagents/);
        assert.match(expandedText, /Update Review preference/);
        assert.match(expandedText, /Save to AGENTS\.md/);
        assert.match(expandedText, /Save to RPI skill/);
        assert.match(expandedHtml, /class="btn btn-neutral btn-action"[^>]*data-key="save-agents-md"/, 'Save to AGENTS.md uses filled action button class');
        assert.match(expandedHtml, /class="btn btn-neutral btn-action"[^>]*data-key="save-rpi-skill"/, 'Save to RPI skill uses filled action button class');
        assert.match(expandedHtml, /role="combobox"/, 'Model input is an editable combobox');
        assert.match(expandedHtml, /class="model-combo-toggle"/, 'shows dropdown toggle when models are available');
        assert.match(expandedHtml, /class="pref-card is-pending is-phase-card"/, 'structured phase cards in Active & pending');
        assert.match(expandedHtml, /class="pref-setting-chip">Model: gemini-4-neon<\/span>/, 'structured setting chips inside phase cards');
        assert.match(expandedHtml, /class="pref-card-note">Strict contract check<\/p>/, 'instruction rendered on dedicated readable line');

        // Pending workflow-pref updates executionPlanBadges immediately (model inside Subagents tooltip)
        const revHtml = html(components.executionPlanBadges(expandedCtx, 'review'));
        assert.match(textOf(revHtml), /New session/);
        assert.match(textOf(revHtml), /Always subagents/);
        assert.match(revHtml, /Preferred model: gemini-4-neon/);
        assert.match(textOf(revHtml), /Custom instruction/);

        // Steering panel shows clean labels for workflow-pref and save-instructions
        const steerText = textOf(html(components.steerPanel(expandedCtx)));
        assert.match(steerText, /Review: New session, Always subagents/);
        assert.match(steerText, /Save to AGENTS\.md/);
        assert.match(expandedHtml, /placeholder="e\.g\. model ID"/, 'short non-truncating model placeholder');
        assert.equal(expanded.dataset.renderedOpen, 'true', 'tracks rendered open state for outline navigation persistence');
        assert.equal(expanded.dataset.taskId, session.id);

        // When no model suggestions are supplied, combobox gracefully falls back to a plain freeform text input and shows Queue button when no pending pref exists
        const bare = structuredClone(session);
        bare.availableModels = [];
        for (const p of Object.keys(bare.executionPlan)) bare.executionPlan[p].model = null;
        bare.executionMetadata.subagentRuns = [];
        const bareCtx = makeContext(bare, 'plan');
        bareCtx.ui.openDetails.add('workflow-prefs');
        const bareHtml = html(components.workflowPreferencesPanel(bareCtx));
        assert.match(textOf(bareHtml), /Queue Plan preference/);
        assert.doesNotMatch(bareHtml, /class="model-combo-toggle"/, 'hides dropdown toggle when no model suggestions exist');
        assert.match(bareHtml, /id="pref-model"/, 'freeform model input remains available');
    });

    it('updates live draft across Model and Phase instruction edits, clears Phase instruction on re-queue, and disables Model for No subagents', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        session = setExecutionPlan(session, {
            phase: 'implement',
            target: 'new-session',
            subagents: 'use',
            model: 'gemini-4-hydrogen',
            note: 'use gemini-4-hydrogen only for genuine parallel subagents',
        }, NOW).session;
        // First queue: switch Implement to No subagents while keeping the initial note
        session = createFeedback(session, {
            kind: 'workflow-pref',
            phase: 'implement',
            target: 'new-session',
            subagents: 'none',
            model: null,
            note: 'use gemini-4-hydrogen only for genuine parallel subagents',
        }, NOW).session;

        const submitted = [];
        const makePrefCtx = (s, phase = 'implement') => {
            const c = makeContext(s, phase);
            c.ui.openDetails.add('workflow-prefs');
            c.act = {
                patchWorkflowPrefDraft(patch) {
                    const cur = c.ui.prefDraft ?? {
                        selected: phase,
                        phase,
                        target: components.effectiveExecutionPlan(c, phase).target,
                        subagents: components.effectiveExecutionPlan(c, phase).subagents,
                        model: components.effectiveExecutionPlan(c, phase).model ?? '',
                        note: components.effectiveExecutionPlan(c, phase).note ?? '',
                    };
                    c.ui.prefDraft = { ...cur, ...patch };
                    if (c.ui.prefDraft.subagents === 'none') c.ui.modelCombo = { open: false, query: '', activeIndex: -1 };
                },
                queueWorkflowPref(draft) {
                    submitted.push(draft);
                },
            };
            return c;
        };

        // 1. Editing/clearing Phase instruction after already queueing updates the pending item to note: null
        const c1 = makePrefCtx(session, 'implement');
        const panel1 = components.workflowPreferencesPanel(c1);
        assert.match(textOf(html(panel1)), /Update Implement preference/);
        const noteEl = panel1.querySelector('#pref-note');
        const form1 = elements(panel1).find((n) => n.localName === 'form');
        noteEl.value = '';
        noteEl.listeners.input[0]({ target: noteEl });
        form1.listeners.submit[0]({ preventDefault() {}, currentTarget: form1 });

        assert.equal(submitted.length, 1);
        assert.equal(submitted[0].note, '');
        assert.equal(submitted[0].model, '');
        assert.equal(submitted[0].subagents, 'none');

        // Persisting the cleared note supersedes the prior queued workflow-pref and clears the Pending card note + Custom instruction badge
        session = createFeedback(session, {
            kind: 'workflow-pref',
            phase: submitted[0].phase,
            target: submitted[0].target,
            subagents: submitted[0].subagents,
            model: submitted[0].subagents === 'none' ? null : (submitted[0].model.trim() || null),
            note: submitted[0].note.trim() || null,
        }, NOW).session;
        const queuedImpl = session.feedback.filter((item) => item.kind === 'workflow-pref' && item.phase === 'implement' && item.state === 'queued');
        assert.equal(queuedImpl.length, 1, 'supersedes previous unsent workflow-pref without stacking duplicates');
        assert.equal(queuedImpl[0].note, null);
        assert.equal(queuedImpl[0].model, null);

        const cAfterClear = makePrefCtx(session, 'implement');
        const afterClearHtml = html(components.workflowPreferencesPanel(cAfterClear));
        assert.doesNotMatch(afterClearHtml, /use gemini-4-hydrogen only for genuine parallel subagents/, 'cleared note disappears from Pending card immediately');
        const afterBadgesText = textOf(html(components.executionPlanBadges(cAfterClear, 'implement')));
        assert.doesNotMatch(afterBadgesText, /Custom instruction/, 'Custom instruction badge clears when note is cleared');

        // Re-editing to a non-empty note updates the Pending card with the new text
        const panel2 = components.workflowPreferencesPanel(cAfterClear);
        const noteEl2 = panel2.querySelector('#pref-note');
        const form2 = elements(panel2).find((n) => n.localName === 'form');
        noteEl2.value = 'Run targeted tests only';
        noteEl2.listeners.input[0]({ target: noteEl2 });
        form2.listeners.submit[0]({ preventDefault() {}, currentTarget: form2 });
        assert.equal(submitted[1].note, 'Run targeted tests only');
        session = createFeedback(session, {
            kind: 'workflow-pref',
            phase: submitted[1].phase,
            target: submitted[1].target,
            subagents: submitted[1].subagents,
            model: null,
            note: submitted[1].note,
        }, NOW).session;
        const updatedCardHtml = html(components.workflowPreferencesPanel(makePrefCtx(session, 'implement')));
        assert.match(updatedCardHtml, /class="pref-card-note">Run targeted tests only<\/p>/);

        // 2. Typing in Model and then Phase instruction without re-rendering preserves BOTH edits on submit
        const cSeq = makePrefCtx(session, 'plan');
        cSeq.ui.prefDraft = { selected: 'plan', phase: 'plan', target: 'current-session', subagents: 'auto', model: '', note: '' };
        const seqPanel = components.workflowPreferencesPanel(cSeq);
        const seqModel = seqPanel.querySelector('#pref-model');
        const seqNote = seqPanel.querySelector('#pref-note');
        const seqForm = elements(seqPanel).find((n) => n.localName === 'form');
        seqModel.value = 'claude-sonnet-5.5';
        seqModel.listeners.input[0]({ target: seqModel });
        seqNote.value = 'Verify migration safety first';
        seqNote.listeners.input[0]({ target: seqNote });
        seqForm.listeners.submit[0]({ preventDefault() {}, currentTarget: seqForm });
        const seqSubmitted = submitted.at(-1);
        assert.equal(seqSubmitted.model, 'claude-sonnet-5.5', 'preserves Model edit when Phase instruction is edited afterward without re-render');
        assert.equal(seqSubmitted.note, 'Verify migration safety first', 'preserves Phase instruction edit on submit');

        // 3. Selecting No subagents disables/greys out #pref-model + chevron, closes listbox, sends model: null, and switching back re-enables them
        const cNone = makePrefCtx(session, 'plan');
        cNone.ui.modelCombo = { open: true, query: 'gemini', activeIndex: 0 };
        cNone.ui.prefDraft = { selected: 'plan', phase: 'plan', target: 'new-session', subagents: 'none', model: 'gemini-4-hydrogen', note: '' };
        const nonePanel = components.workflowPreferencesPanel(cNone);
        const noneModel = nonePanel.querySelector('#pref-model');
        const noneToggle = elements(nonePanel).find((n) => n.dataset?.key === 'pref-model-toggle');
        const noneList = nonePanel.querySelector('#pref-model-list');
        const noneForm = elements(nonePanel).find((n) => n.localName === 'form');
        assert.equal(noneModel.hasAttribute('disabled'), true, 'Model input is disabled for No subagents');
        assert.equal(noneModel.getAttribute('aria-disabled'), 'true');
        assert.equal(noneModel.getAttribute('placeholder'), 'Not used with No subagents');
        assert.match(noneModel.getAttribute('title') ?? '', /only when subagents are used/i);
        assert.equal(noneToggle.hasAttribute('disabled'), true, 'Model combobox chevron is disabled for No subagents');
        assert.equal(noneToggle.getAttribute('aria-disabled'), 'true');
        assert.equal(noneList.hasAttribute('hidden'), true, 'Model listbox closes when No subagents is selected');
        assert.equal(cNone.ui.modelCombo.open, false);

        // Submitting with No subagents clears model to empty (-> null) even though draft.model previously held a value
        noneModel.value = 'gemini-4-hydrogen';
        noneForm.listeners.submit[0]({ preventDefault() {}, currentTarget: noneForm });
        assert.equal(submitted.at(-1).model, '', 'submits empty/null model when Subagents is No subagents');

        // Switching back to Auto subagents immediately re-enables #pref-model and chevron
        cNone.ui.prefDraft = { ...cNone.ui.prefDraft, subagents: 'auto' };
        const reEnabledPanel = components.workflowPreferencesPanel(cNone);
        const reEnabledModel = reEnabledPanel.querySelector('#pref-model');
        const reEnabledToggle = elements(reEnabledPanel).find((n) => n.dataset?.key === 'pref-model-toggle');
        assert.equal(reEnabledModel.hasAttribute('disabled'), false, 'Model input re-enables for Auto subagents');
        assert.equal(reEnabledModel.getAttribute('placeholder'), 'e.g. model ID');
        assert.equal(reEnabledToggle.hasAttribute('disabled'), false, 'Model chevron re-enables for Auto subagents');
    });

    it('sorts and filters model suggestions alphanumerically and renders Source file popover content cleanly', () => {
        const models = ['gpt-6.2-sol', 'gemini-4-neon', 'claude-sonnet-5.5', 'gemini-4-carbon', 'gemini-4-hydrogen', 'gpt-6-luna'];
        assert.deepEqual(components.filterModels(models, ''), [
            'claude-sonnet-5.5',
            'gemini-4-carbon',
            'gemini-4-hydrogen',
            'gemini-4-neon',
            'gpt-6-luna',
            'gpt-6.2-sol',
        ]);
        assert.deepEqual(components.filterModels(models, 'gemini'), [
            'gemini-4-carbon',
            'gemini-4-hydrogen',
            'gemini-4-neon',
        ]);
        assert.deepEqual(components.filterModels(models, 'no-such-model'), []);

        const session = buildScenario('plan', Date.parse(NOW));
        const ctx = makeContext(session, 'plan');
        const popHtml = html(components.sourcePopoverContent(ctx, session.phases.plan));
        assert.match(popHtml, /id="sourcePopoverTitle"[^>]*>Source file<\/h3>/);
        assert.match(popHtml, /class="source-popover-path">/);
        assert.match(popHtml, /Updated /);
        assert.match(popHtml, /data-key="source-copy-path"/);
    });

    it('renders Skipped for user/canvas skip, View buttons for Challenge/Refine artifacts, and stable preference counts', () => {
        let session = buildScenario('review', Date.parse(NOW));
        // Add agent-decided running challenge + challenge artifact
        session = setOptionalSkill(session, { skill: 'challenger', status: 'running', decidedBy: 'agent', reason: 'Started by AGENTS.md' }, NOW).session;
        session.source = { kind: 'rpi', artifacts: { challenge: '.copilot-tracking/challenges/2026-12-10/trail-maps-challenge.md', refinement: '.copilot-tracking/reviews/logs/2026-12-10/trail-maps-refinement.md' } };

        // While agent-decided Challenge is running, count excludes agent-decided optional skills (counts only the 3 non-default executionPlan entries)
        const basePrefs = components.collectWorkflowPreferences(makeContext(session, 'review'));
        assert.equal(basePrefs.activeCount, 3, 'counts only non-default executionPlan entries without agent-decided skills');

        // Both Challenge (running with artifact) and Refine (completed with refinement assessment) show View buttons in optionalSkillControl
        const runningChallenge = html(components.optionalSkillControl(makeContext(session, 'review'), 'challenger'));
        const completedRefine = html(components.optionalSkillControl(makeContext(session, 'review'), 'refine'));
        assert.match(runningChallenge, /data-key="skill-view-challenger"[^>]*aria-label="View Challenge artifact"/);
        assert.match(completedRefine, /data-key="skill-view-refine"[^>]*aria-label="View Refine in Review"/);

        // When user/canvas skips Challenge, badge reads "Skipped" (not "Optional"), View remains available, and Active & pending shows "Challenge: Skipped"
        const skipped = setOptionalSkill(session, { skill: 'challenger', status: 'skipped', decidedBy: 'canvas', reason: 'Skipped by user' }, NOW).session;
        const skippedCtx = makeContext(skipped, 'review');
        const skippedControl = html(components.optionalSkillControl(skippedCtx, 'challenger'));
        assert.match(textOf(skippedControl), /Challenge\s+Skipped/);
        assert.match(skippedControl, /data-key="skill-view-challenger"/, 'View stays available on skipped Challenge with artifact');
        const skippedPrefs = components.collectWorkflowPreferences(skippedCtx);
        assert.equal(skippedPrefs.activeCount, 4, 'user/canvas optional override increments active preference count predictably');
        assert.ok(skippedPrefs.items.some((entry) => entry.label === 'Challenge: Skipped'));
    });

    it('renders contextual Plan and Review optional-skill cards and non-duplicated fresh-context badges', () => {
        const planSession = buildScenario('plan', Date.parse(NOW));
        const planNodes = planView.renderView(makeContext(planSession, 'plan'));
        const planHtml = html(planNodes);
        const planText = textOf(planHtml);
        assert.match(planText, /Optional planning phases/);
        assert.match(planText, /Fresh subagent/);
        assert.match(planText, /claude-sonnet-5 · high/);
        assert.equal((planHtml.match(/Fresh subagent/g) ?? []).length, 1, 'Critique isolation badge appears once on the Critique header');
        assert.ok(planNodes.flatMap((node) => elements(node)).some((el) => el.dataset?.skillsContext === 'plan'));
        assert.doesNotMatch(planHtml, /skill-pill/, 'contextual cards use flat .skill-row items without nested cards');

        const reviewSession = buildScenario('review', Date.parse(NOW));
        const reviewNodes = reviewView.renderView(makeContext(reviewSession, 'review'));
        const reviewHtml = html(reviewNodes);
        const reviewText = textOf(reviewHtml);
        assert.match(reviewText, /Optional refinement/);
        assert.match(reviewText, /Fresh subagent/);
        assert.match(reviewText, /claude-sonnet-5 · high/);
        assert.match(reviewText, /claude-sonnet-5 · medium/);
        assert.equal((reviewHtml.match(/Fresh subagent/g) ?? []).length, 2, 'one badge per review pass (acceptance + refinement), never duplicated on the margin card');
        assert.ok(reviewNodes.flatMap((node) => elements(node)).some((el) => el.dataset?.skillsContext === 'review'));

        // Verify freshContextBadges matches both unified rpi phase runs and legacy rpi-* skill names while excluding unrelated phases
        const scoped = structuredClone(reviewSession);
        scoped.executionMetadata.subagentRuns = [
            { phase: 'Plan', skill: 'rpi', agent: 'general-purpose', model: 'wrong-plan-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Plan Critique', skill: 'rpi', agent: 'general-purpose', model: 'right-critique-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
            { phase: 'Walkthrough', skill: 'rpi', agent: 'general-purpose', model: 'wrong-walkthrough-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Review', skill: 'rpi', agent: 'general-purpose', model: 'right-review-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
            { phase: 'Refine', skill: 'rpi', agent: 'general-purpose', model: 'right-refine-model', reasoningEffort: 'medium', contextTier: 'default', isolated: true },
        ];
        const critiqueText = textOf(html(components.freshContextBadges(makeContext(scoped, 'plan'), 'critique')));
        assert.match(critiqueText, /right-critique-model/);
        assert.doesNotMatch(critiqueText, /wrong-plan-model/);
        const reviewBadgeText = textOf(html(components.freshContextBadges(makeContext(scoped, 'review'), 'review')));
        assert.match(reviewBadgeText, /right-review-model/);
        assert.doesNotMatch(reviewBadgeText, /wrong-walkthrough-model/);
        assert.doesNotMatch(reviewBadgeText, /right-refine-model/);
        const refineBadgeText = textOf(html(components.freshContextBadges(makeContext(scoped, 'review'), 'refine')));
        assert.match(refineBadgeText, /right-refine-model/);
        assert.doesNotMatch(refineBadgeText, /right-review-model/);

        // Legacy rpi-* skill names still resolve to the right badges
        scoped.executionMetadata.subagentRuns = [
            { phase: 'Plan', skill: 'rpi-plan', agent: 'general-purpose', model: 'wrong-plan-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Plan', skill: 'rpi-plan-critique', agent: 'general-purpose', model: 'legacy-critique-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
            { phase: 'Review', skill: 'rpi-walkthrough', agent: 'general-purpose', model: 'wrong-walkthrough-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Review', skill: 'rpi-review', agent: 'general-purpose', model: 'legacy-review-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
        ];
        assert.match(textOf(html(components.freshContextBadges(makeContext(scoped, 'plan'), 'critique'))), /legacy-critique-model/);
        assert.doesNotMatch(textOf(html(components.freshContextBadges(makeContext(scoped, 'plan'), 'critique'))), /wrong-plan-model/);
        assert.match(textOf(html(components.freshContextBadges(makeContext(scoped, 'review'), 'review'))), /legacy-review-model/);
        assert.doesNotMatch(textOf(html(components.freshContextBadges(makeContext(scoped, 'review'), 'review'))), /wrong-walkthrough-model/);

        // Completed plan_critique offers View when outside Plan, and omits it on Plan
        const implCritique = html(components.optionalSkillControl(makeContext(buildScenario('implement', Date.parse(NOW)), 'implement'), 'plan_critique'));
        assert.match(implCritique, /data-key="skill-view-plan_critique"/);
        const planCritique = html(components.optionalSkillControl(makeContext(planSession, 'plan'), 'plan_critique'));
        assert.doesNotMatch(planCritique, /data-key="skill-view-plan_critique"/);

        // When refine is included by agent during Review (before refinement completes), Review view shows a live Disable button
        const assembled = assembleSession({
            id: 'rpi-review-only',
            state: parseState({
                ...ROOT_STATE,
                active_phase: 'Review',
                status: 'active',
                session_status: 'running',
                optional_skills: {
                    challenger: { status: 'skipped', decided_by: 'default', reason: null },
                    research: { status: 'skipped', decided_by: 'default', reason: null },
                    plan_critique: { status: 'completed', decided_by: 'agent', reason: null },
                    refine: { status: 'included', decided_by: 'agent', reason: 'Large module split' },
                    walkthrough: { status: 'skipped', decided_by: 'default', reason: null },
                },
                execution_metadata: {
                    review_isolation: 'fresh-session',
                    critique_isolation: 'fresh-subagent',
                    refine_isolation: 'fresh-subagent',
                    subagent_runs: [],
                },
            }),
            artifacts: { plan: parsePlan(PLAN), review: parseReview(REVIEW) },
            statePath: PATHS.rootState,
            now: FIXTURE_NOW,
        }).session;
        const revOnlyHtml = html(reviewView.renderView(makeContext(assembled, 'review')));
        assert.match(textOf(revOnlyHtml), /Fresh session/);
        assert.match(revOnlyHtml, /data-key="review-skill-disable-refine"/);

        // Non-complete Review/Refinement execution renders danger/attention tones even when refinement summary text is absent
        const incompleteReview = structuredClone(assembled);
        incompleteReview.review.passes.acceptance.execution = 'Not produced';
        incompleteReview.review.passes.refinement = { execution: 'Partial', outcome: 'Refinements identified', depth: 'standard', findings: 0, artifact: PATHS.refinement };
        delete incompleteReview.sections['refinement-summary'];
        const incompleteHtml = html(reviewView.renderView(makeContext(incompleteReview, 'review')));
        assert.match(incompleteHtml, /tone-danger[^>]*>.*Execution: Not produced/);
        assert.match(incompleteHtml, /tone-attention[^>]*>.*Execution: Partial/);
        assert.match(textOf(incompleteHtml), /No refinement summary was recorded for this pass\./);
    });

    it('orders the rail Plan-first with Research marked optional', () => {
        assert.deepEqual([...dom.CORE_PHASES], ['plan', 'implement', 'review', 'followup']);
        assert.deepEqual([...dom.RAIL_PHASES], ['plan', 'implement', 'review', 'followup', 'research']);
        assert.equal(dom.PHASE_META.research.optional, true);
        assert.equal(dom.PHASE_META.plan.key, '1');
        assert.equal(dom.PHASE_META.research.key, '5');
        const tab = dom.phaseTabText({ phase: 'research', meta: dom.PHASE_STATUS.skipped, active: false, needs: 0, key: '5', optional: true });
        assert.equal(tab.name, 'Research (optional), Skipped');
        assert.equal(tab.tooltip, 'Research (optional), Skipped (5)');
    });

    it('handles clicking Request and Undo handlers wired into optionalSkillControl', () => {
        const calls = [];
        let session = buildScenario('implement', Date.parse(NOW));
        const ctx = makeContext(session, 'implement');
        ctx.act = { ...ctx.act, toggleOptionalSkill: (skill, action) => calls.push(['toggle', skill, action]), undoSkillControl: (skill, id) => calls.push(['undo', skill, id]) };
        const pill = components.optionalSkillControl(ctx, 'refine');
        const keyOf = (el) => el.dataset?.key ?? el.getAttribute?.('data-key');
        const disableBtn = elements(pill).find((el) => keyOf(el) === 'skill-disable-refine');
        assert.ok(disableBtn);
        disableBtn.listeners.click.forEach((fn) => fn());
        assert.deepEqual(calls, [['toggle', 'refine', 'disable']]);

        session = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW).session;
        const pendingCtx = makeContext(session, 'implement');
        pendingCtx.act = ctx.act;
        const pendingPill = components.optionalSkillControl(pendingCtx, 'refine');
        const undoBtn = elements(pendingPill).find((el) => keyOf(el) === 'skill-undo-refine');
        assert.ok(undoBtn);
        undoBtn.listeners.click.forEach((fn) => fn());
        assert.equal(calls.length, 2);
        assert.equal(calls[1][0], 'undo');
        assert.equal(calls[1][1], 'refine');
    });

    it('cancels and guards detached modelCombobox timers across re-renders and No subagents switches, and deduplicates draft lines in collectWorkflowPreferences', () => {
        const session = buildScenario('implement', Date.parse(NOW));
        const ctx = makeContext(session, 'implement');
        ctx.ui.openDetails.add('workflow-prefs');
        ctx.ui.prefDraft = { selected: 'implement', phase: 'implement', target: 'new-session', subagents: 'use', model: '', note: '' };
        ctx.act = {
            patchWorkflowPrefDraft(patch) {
                ctx.ui.prefDraft = { ...ctx.ui.prefDraft, ...patch };
                if (ctx.ui.prefDraft.subagents === 'none') {
                    ctx.ui.modelCombo = { open: false, query: '', activeIndex: -1 };
                }
            },
        };

        const scheduled = new Map();
        const cleared = [];
        let nextId = 1;
        const prevWindow = globalThis.window;
        globalThis.window = {
            setTimeout(fn) {
                const id = nextId++;
                scheduled.set(id, fn);
                return id;
            },
            clearTimeout(id) {
                cleared.push(id);
                scheduled.delete(id);
            },
        };
        try {
            const panel1 = components.workflowPreferencesPanel(ctx);
            const input1 = panel1.querySelector('#pref-model');
            input1.isConnected = true;
            input1.value = 'gemini';
            input1.listeners.input[0]({ target: input1 });
            assert.equal(scheduled.size, 1, 'schedules one debounced filter timer');
            const [timerId, staleCallback] = [...scheduled.entries()][0];
            assert.equal(ctx.ui.modelComboTimer, timerId);

            // Switch to No subagents and re-render before the 150ms timer fires
            ctx.ui.prefDraft = { ...ctx.ui.prefDraft, subagents: 'none' };
            input1.isConnected = false;
            components.workflowPreferencesPanel(ctx);
            assert.ok(cleared.includes(timerId), 're-render cancels pending debounce timer stored on ctx.ui');
            assert.equal(ctx.ui.modelComboTimer, 0);

            // Even if an already-queued callback executes after detach/disable, guards prevent reopening modelCombo
            staleCallback();
            assert.equal(ctx.ui.modelCombo?.open ?? false, false, 'detached/disabled timer never reopens modelCombo');
        } finally {
            if (prevWindow === undefined) delete globalThis.window;
            else globalThis.window = prevWindow;
        }

        // RF-006: collectWorkflowPreferences with a draft override replaces (never duplicates) the edited phase's line
        const baseLines = components.collectWorkflowPreferences(ctx).lines;
        assert.equal(baseLines.filter((line) => line.startsWith('Implement:')).length, 1);
        const replaced = components.collectWorkflowPreferences(ctx, {
            phase: 'implement',
            target: 'coordinator',
            subagents: 'none',
            model: 'gemini-4-hydrogen',
            note: 'Run locally without subagents',
        });
        const implLines = replaced.lines.filter((line) => line.startsWith('Implement:'));
        assert.deepEqual(implLines, ['Implement: Coordinator, No subagents, Run locally without subagents'], 'replaces existing Implement line and omits disabled model');

        const clearedDraft = components.collectWorkflowPreferences(ctx, {
            phase: 'implement',
            target: 'current-session',
            subagents: 'auto',
            model: '',
            note: '',
        });
        assert.equal(clearedDraft.lines.filter((line) => line.startsWith('Implement:')).length, 0, 'clearing draft to defaults omits the phase line');
    });

    it('renders Refinement-only review with refine isolation badge cleanly', () => {
        const assembled = assembleSession({
            id: 'rpi-refine-only',
            state: parseState({
                ...ROOT_STATE,
                active_phase: 'Review',
                artifact_paths: { ...ROOT_STATE.artifact_paths, review: null, refinement: PATHS.refinement },
                execution_metadata: { refine_isolation: 'fresh-subagent', subagent_runs: [] },
            }),
            artifacts: { plan: parsePlan(PLAN), refinement: parseRefinement(REFINEMENT) },
            statePath: PATHS.rootState,
            now: FIXTURE_NOW,
        }).session;
        const out = textOf(html(reviewView.renderView(makeContext(assembled, 'review'))));
        assert.match(out, /Refinement review/);
        assert.match(out, /Fresh subagent/);
    });
});

describe('HTTP round-trip for optional-skill directives', () => {
    it('accepts skill-control feedback, previews it, and delivers it via Send now', async () => {
        const store = createStore({ root: path.join(tmp, 'http') });
        await store.create(buildScenario('implement', Date.parse(NOW)));
        const delivered = [];
        const server = createCanvasServer({
            store,
            getSessionId: () => SCENARIO_ID,
            getCanvas: () => ({ handle: 'K7QF', instanceId: 'i1' }),
            deliver: async (request) => {
                delivered.push(request);
                return { messageId: 'msg-skill-1' };
            },
            now: () => NOW,
        });
        const url = new URL(await server.start());
        const key = url.searchParams.get('k');
        const post = async (endpoint, body) => {
            const res = await fetch(`http://${url.host}${endpoint}`, {
                method: 'POST',
                headers: { 'content-type': 'application/json', 'x-rw-key': key },
                body: JSON.stringify(body),
            });
            return { status: res.status, json: await res.json() };
        };
        try {
            const created = await post('/api/feedback', { kind: 'skill-control', skill: 'refine', action: 'disable', text: 'Skip subtractive pass' });
            assert.equal(created.status, 200);
            const id = created.json.item.id;
            assert.equal(created.json.item.skill, 'refine');

            const preview = await post('/api/delivery/preview', { items: [{ taskId: SCENARIO_ID, id }] });
            assert.equal(preview.status, 200);
            assert.match(preview.json.prompt, /optional_skills\.refine -> "disabled"/);

            const sent = await post('/api/delivery', { items: [{ taskId: SCENARIO_ID, id }], digest: preview.json.digest, mode: 'send', route: 'own' });
            assert.equal(sent.status, 200);
            assert.deepEqual(sent.json.delivered, [id]);
            assert.equal(delivered.length, 1);
            assert.match(delivered[0].prompt, /Optional phase directive: Refine: Disable/);

            const unfocused = server.focus({ phase: 'plan', itemId: 'P01-T01' });
            assert.equal(unfocused.delivered, false);
            assert.match(unfocused.reason, /No canvas page is connected/i);
        } finally {
            await server.stop();
            store.close();
        }
    });

    it('preserves inline backtick literals in critique finding headings without mangling hyphens', () => {
        const critique = [
            '# RPI Plan Critique: CLI parser',
            '## Metadata',
            '* Critique execution: Complete',
            '## Verdict',
            '* Verdict: Revise',
            '## Findings',
            '<!-- rpi:critique id=PC-001 -->',
            '### PC-001 [Medium]: Reject `--`-prefixed flags safely',
            '* Related IDs: P01-T01',
            '* Concern: Ambiguous option parsing.',
        ].join('\n');
        const parsed = parseCritique(critique);
        assert.equal(parsed.findings[0].title, 'Reject `--`-prefixed flags safely');
    });
});
