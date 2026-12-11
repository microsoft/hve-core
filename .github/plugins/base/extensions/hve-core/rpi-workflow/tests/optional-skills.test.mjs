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
                walkthrough: { status: 'completed', decided_by: 'canvas', reason: 'Walked through tile cache' },
            },
            execution_metadata: {
                review_isolation: 'fresh-subagent',
                critique_isolation: 'fresh-session',
                refine_isolation: 'inline',
                subagent_runs: [
                    { phase: 'Plan', skill: 'rpi-plan-critique', agent: 'general-purpose', model: 'claude-sonnet-5', reasoning_effort: 'high', context_tier: 'default', isolated: true },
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
        assert.equal(session.optionalSkills.walkthrough.status, 'completed');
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
        assert.equal(session.optionalSkills.walkthrough.status, 'skipped');
        assert.deepEqual(session.executionMetadata, { reviewIsolation: null, critiqueIsolation: null, refineIsolation: null, subagentRuns: [] });
    });

    it('warns on malformed optional_skills and execution_metadata without crashing', () => {
        const bad = parseState({
            task_id: 'bad',
            optional_skills: { refine: { status: 'mystery', decided_by: 'robot' } },
            execution_metadata: { review_isolation: 'quantum', subagent_runs: 'nope' },
        });
        assert.ok(bad.warnings.some((w) => /optional_skills\.refine.*status/.test(w)));
        assert.ok(bad.warnings.some((w) => /optional_skills\.refine.*decided_by/.test(w)));
        assert.ok(bad.warnings.some((w) => /review_isolation/.test(w)));
        assert.ok(bad.warnings.some((w) => /subagent_runs is not a list/.test(w)));
    });

    it('upgrades partial stored optionalSkills and rejects invalid decidedBy or isolation modes', () => {
        const doc = buildScenario('plan', Date.parse(NOW));
        doc.optionalSkills = { refine: { status: 'included', decidedBy: 'agent', reason: 'Keep' } };
        delete doc.executionMetadata;
        const upgraded = upgradeSession(doc);
        assert.deepEqual(Object.keys(upgraded.optionalSkills), [...OPTIONAL_SKILLS]);
        assert.equal(upgraded.optionalSkills.refine.reason, 'Keep');
        assert.equal(upgraded.optionalSkills.challenger.status, 'skipped');
        assert.deepEqual(upgraded.executionMetadata.subagentRuns, []);
        assert.doesNotThrow(() => validateSession(upgraded));

        const badDecided = structuredClone(upgraded);
        badDecided.optionalSkills.refine.decidedBy = 'robot';
        assert.throws(() => validateSession(badDecided), (error) => error instanceof ModelError && error.code === 'storage_corrupt');

        const badIso = structuredClone(upgraded);
        badIso.executionMetadata.reviewIsolation = 'quantum';
        assert.throws(() => validateSession(badIso), (error) => error instanceof ModelError && error.code === 'storage_corrupt');
    });
});

describe('skill-control feedback lifecycle, delivery, and actions', () => {
    it('creates, edits, supersedes, undoes, formats, and delivers skill-control directives', () => {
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
        session = editFeedback(session, fbId, 'Only run rpi-review.', NOW).session;
        assert.equal(session.feedback.find((item) => item.id === fbId).text, 'Only run rpi-review.');
        session = editFeedback(session, fbId, '', NOW).session;
        assert.equal(session.feedback.find((item) => item.id === fbId).text, '');

        // Request challenger too
        const requested = createFeedback(session, { kind: 'skill-control', skill: 'challenger', action: 'request', text: 'Check assumptions on retries.' }, NOW);
        session = requested.session;

        // Composed delivery unambiguously names optional_skills.<key> -> requested|disabled (decided_by: "canvas")
        const delivery = composeDelivery(session, [fbId, requested.result.id], NOW, { canvas: { handle: 'K7QF', instanceId: 'i1' } });
        assert.match(delivery.prompt, /Optional skill directive: Disable Refine \(rpi-refine\)/);
        assert.match(delivery.prompt, /Directive: set optional_skills\.refine -> "disabled" \(decided_by: "canvas"\)/);
        assert.match(delivery.prompt, /Optional skill directive: Request Challenge \(rpi-challenger\)/);
        assert.match(delivery.prompt, /Directive: set optional_skills\.challenger -> "requested" \(decided_by: "canvas"\)/);
        assert.match(delivery.prompt, /Note: Check assumptions on retries\./);
        assert.match(delivery.displayPrompt, /2 optional skill directives/);

        // Superseding an unsent directive for the same skill dismisses the prior one
        const flipped = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'request' }, NOW);
        session = flipped.session;
        assert.equal(session.feedback.find((item) => item.id === fbId).state, 'dismissed');
        assert.equal(deriveView(session).pendingSkillControls.refine.id, flipped.result.id);

        // Undo dismisses it cleanly
        session = transitionFeedback(session, flipped.result.id, 'dismissed', { by: 'user' }, NOW).session;
        assert.equal(deriveView(session).pendingSkillControls.refine, undefined);
    });

    it('protects user/canvas optional_skills overrides from being overwritten by agent updates', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        session = setOptionalSkill(session, { skill: 'refine', status: 'disabled', decidedBy: 'canvas', reason: 'User opted out' }, NOW).session;
        assert.equal(session.optionalSkills.refine.status, 'disabled');
        assert.throws(
            () => setOptionalSkill(session, { skill: 'refine', status: 'included', decidedBy: 'agent', reason: 'Trying to re-enable' }, NOW),
            (error) => error instanceof ModelError && error.code === 'invalid_state',
        );
        // Canvas/user can re-enable it, and agent may progress a requested skill to running/completed
        session = setOptionalSkill(session, { skill: 'walkthrough', status: 'requested', decidedBy: 'canvas', reason: 'User asked' }, NOW).session;
        assert.throws(
            () => setOptionalSkill(session, { skill: 'walkthrough', status: 'skipped', decidedBy: 'agent' }, NOW),
            (error) => error instanceof ModelError && error.code === 'invalid_state',
        );
        session = setOptionalSkill(session, { skill: 'walkthrough', status: 'running', decidedBy: 'agent' }, NOW).session;
        assert.equal(session.optionalSkills.walkthrough.status, 'running');
        assert.equal(session.optionalSkills.walkthrough.reason, 'User asked', 'omitting reason preserves existing rationale');
        session = setOptionalSkill(session, { skill: 'walkthrough', status: 'completed', decidedBy: 'agent', reason: null }, NOW).session;
        assert.equal(session.optionalSkills.walkthrough.reason, null, 'explicit null clears rationale');
    });

    it('clears sent pendingSkillControls once optionalSkills satisfies the directive and hides Undo while sending', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        const made = createFeedback(session, { kind: 'skill-control', skill: 'walkthrough', action: 'request' }, NOW);
        session = made.session;
        const id = made.result.id;

        // While claimed for delivery, UI shows Sending and hides Undo so user cannot trigger a 409
        const claimed = claimDelivery(session, [id], NOW).session;
        const claimedHtml = html(components.optionalSkillControl(makeContext(claimed, 'implement'), 'walkthrough', { variant: 'chip' }));
        assert.match(textOf(claimedHtml), /Sending/);
        assert.doesNotMatch(claimedHtml, /skill-undo-walkthrough/);

        // Once sent, pending overlay shows Sent: Request until state reflects the directive
        const sent = markDelivered(session, [id], 'send', NOW).session;
        assert.equal(deriveView(sent).pendingSkillControls.walkthrough.state, 'sent');

        // When state.json updates to requested, running, or completed without record_interpretation, overlay clears
        for (const status of ['requested', 'running', 'completed']) {
            const progressed = { ...sent, optionalSkills: { ...sent.optionalSkills, walkthrough: { status, decidedBy: 'canvas', reason: null } } };
            assert.equal(deriveView(progressed).pendingSkillControls.walkthrough, undefined, `clears Sent overlay when status is ${status}`);
        }
    });

    it('exposes optionalSkills in get_state, structured skill-control fields in take_feedback, and set_optional_skill on sample', async () => {
        const store = createStore({ root: path.join(tmp, 'actions') });
        await store.create(buildScenario('implement', Date.parse(NOW)));
        const server = { url: 'http://127.0.0.1:1/?k=t', address: 'http://127.0.0.1:1/', editor: null, clientInfo: null, streamClients: 1, focus: () => ({ delivered: true }), notifyReload: () => {} };
        const handlers = createActionHandlers({ getInstance: () => ({ server, sessionId: SCENARIO_ID, instanceId: 'i1', handle: 'K7QF' }), store, makeError });
        const call = (name, input) => handlers[name]({ instanceId: 'i1', input });

        const state = await call('get_state', {});
        assert.equal(state.optionalSkills.refine.status, 'included');
        assert.equal(state.executionMetadata.critiqueIsolation, 'fresh-subagent');

        await store.update(SCENARIO_ID, (s) => createFeedback(s, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW), { by: 'user' });
        const taken = await call('take_feedback', {});
        const directive = taken.items.find((item) => item.kind === 'skill-control');
        assert.equal(directive.skill, 'refine');
        assert.equal(directive.action, 'disable');
        assert.equal(directive.desiredStatus, 'disabled');

        const updated = await call('set_optional_skill', { skill: 'refine', status: 'disabled', decidedBy: 'canvas', reason: 'Disabled via canvas' });
        assert.equal(updated.optionalSkills.refine.status, 'disabled');
        assert.equal(updated.optionalSkills.refine.decidedBy, 'canvas');

        await call('record_interpretation', { feedbackId: directive.id, text: 'Disabled optional_skills.refine.', effect: 'Refinement will be skipped' });
        const afterState = await store.load(SCENARIO_ID);
        assert.equal(afterState.feedback.find((item) => item.id === directive.id).state, 'applied');
        assert.equal(deriveView(afterState).pendingSkillControls.refine, undefined);
        store.close();
    });

    it('rejects set_optional_skill with source_managed on RPI file-backed canvases', async () => {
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
        store.close();
    });
});

describe('UI rendering for optional phases, skills bar, contextual controls, and fresh-context badges', () => {
    it('renders all 5 optional skills with Request, Enable, Disable, and Pending+Undo buttons', () => {
        let session = buildScenario('implement', Date.parse(NOW));
        session = setOptionalSkill(session, { skill: 'walkthrough', status: 'disabled', decidedBy: 'canvas', reason: 'Not needed yet' }, NOW).session;
        const bar = components.optionalSkillsBar(makeContext(session, 'implement'));
        const out = html(bar);
        const text = textOf(out);
        assert.match(text, /Optional phases &amp; skills/);
        for (const label of ['Challenge', 'Research', 'Plan critique', 'Refine', 'Walkthrough']) {
            assert.ok(text.includes(label), `includes ${label}`);
        }
        // challenger (skipped) -> Request
        assert.match(out, /data-key="skill-request-challenger"[^>]*aria-label="Request Challenge \(rpi-challenger\)"/);
        // refine (included by agent) -> Included by agent badge + Disable button
        assert.match(text, /Included by agent/);
        assert.match(out, /data-key="skill-disable-refine"[^>]*aria-label="Disable Refine \(rpi-refine\)"/);
        // walkthrough (disabled) -> Enable button
        assert.match(out, /data-key="skill-request-walkthrough"[^>]*aria-label="Enable Walkthrough \(rpi-walkthrough\)"/);

        // Queue a pending disable on refine and verify Pending: Disable + Undo + Review and send item
        session = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW).session;
        const pendingCtx = makeContext(session, 'implement');
        const pendingOut = html(components.optionalSkillsBar(pendingCtx));
        assert.match(textOf(pendingOut), /1 change pending/);
        assert.match(textOf(pendingOut), /Pending: Disable/);
        assert.match(pendingOut, /data-key="skill-undo-refine"/);
        assert.ok(components.waitingCount(pendingCtx) >= 1, 'increments Review and send waiting count');

        // Review and send sheet shows the optional skill directive clearly
        const sheetOut = textOf(html(components.reviewSheet(pendingCtx)));
        assert.match(sheetOut, /Optional skill\s*:\s*Disable Refine\s*\(\s*rpi-refine\s*\)/);
    });

    it('renders contextual Plan and Review optional-skill cards and non-duplicated fresh-context badges', () => {
        const planSession = buildScenario('plan', Date.parse(NOW));
        const planNodes = planView.renderView(makeContext(planSession, 'plan'));
        const planHtml = html(planNodes);
        const planText = textOf(planHtml);
        assert.match(planText, /Optional planning skills/);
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

        // Verify freshContextBadges only matches exact scope skills (excludes rpi-plan from critique and rpi-walkthrough from review)
        const scoped = structuredClone(reviewSession);
        scoped.executionMetadata.subagentRuns = [
            { phase: 'Plan', skill: 'rpi-plan', agent: 'general-purpose', model: 'wrong-plan-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Plan', skill: 'rpi-plan-critique', agent: 'general-purpose', model: 'right-critique-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
            { phase: 'Review', skill: 'rpi-walkthrough', agent: 'general-purpose', model: 'wrong-walkthrough-model', reasoningEffort: 'low', contextTier: 'default', isolated: true },
            { phase: 'Review', skill: 'rpi-review', agent: 'general-purpose', model: 'right-review-model', reasoningEffort: 'high', contextTier: 'default', isolated: true },
        ];
        const critiqueText = textOf(html(components.freshContextBadges(makeContext(scoped, 'plan'), 'critique')));
        assert.match(critiqueText, /right-critique-model/);
        assert.doesNotMatch(critiqueText, /wrong-plan-model/);
        const reviewBadgeText = textOf(html(components.freshContextBadges(makeContext(scoped, 'review'), 'review')));
        assert.match(reviewBadgeText, /right-review-model/);
        assert.doesNotMatch(reviewBadgeText, /wrong-walkthrough-model/);

        // Completed plan_critique offers View in #skillsBar when outside Plan, and omits it on Plan
        const implBar = html(components.optionalSkillsBar(makeContext(buildScenario('implement', Date.parse(NOW)), 'implement')));
        assert.match(implBar, /data-key="skill-view-plan_critique"/);
        const planBar = html(components.optionalSkillsBar(makeContext(planSession, 'plan')));
        assert.doesNotMatch(planBar, /data-key="skill-view-plan_critique"/);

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
        const pill = components.optionalSkillControl(ctx, 'refine', { compact: true });
        const keyOf = (el) => el.dataset?.key ?? el.getAttribute?.('data-key');
        const disableBtn = elements(pill).find((el) => keyOf(el) === 'skill-disable-refine');
        assert.ok(disableBtn);
        disableBtn.listeners.click.forEach((fn) => fn());
        assert.deepEqual(calls, [['toggle', 'refine', 'disable']]);

        session = createFeedback(session, { kind: 'skill-control', skill: 'refine', action: 'disable' }, NOW).session;
        const pendingCtx = makeContext(session, 'implement');
        pendingCtx.act = ctx.act;
        const pendingPill = components.optionalSkillControl(pendingCtx, 'refine', { compact: true });
        const undoBtn = elements(pendingPill).find((el) => keyOf(el) === 'skill-undo-refine');
        assert.ok(undoBtn);
        undoBtn.listeners.click.forEach((fn) => fn());
        assert.equal(calls.length, 2);
        assert.equal(calls[1][0], 'undo');
        assert.equal(calls[1][1], 'refine');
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
            assert.match(delivered[0].prompt, /Optional skill directive: Disable Refine \(rpi-refine\)/);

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
