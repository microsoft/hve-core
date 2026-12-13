// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { describe, it } from 'node:test';
import { REVIEW_PERSPECTIVES } from '../../../../skills/coding-standards/code-review/scripts/lib/model.mjs';
import {
    areaNonFunctional, arrivals, boardLanes, buildSaveSummary, collectReviewPreferences, commentVector, contextPreferenceBadges, DISPOSITION,
    effectiveReviewPref, feedbackState, feedbackVector, fileAnnotations, fileLabel, fileStats, filterModels, findingGroups, findingsFor,
    findingVectors, hidingNarrowing, hunkAnnotations, needsYou, NOT_EXPLAINED, perspectiveProgress, reasonCoverage, reasonFiles, resolveFocus,
    REVIEWERS, reviewFlow, safeWebUrl, STAGE_STATUS, stageFor, stages, targetPresent, targetSummary, VECTOR, vectorCircleStatus, vectorCounts,
} from '../ui/views.mjs';
import { segmented } from '../ui/dom.mjs';

function fixture() {
    return {
        snapshotId: 'snapshot-one', target: { head: 'a'.repeat(40) },
        areas: [{ id: 'area-one', title: 'Changes', status: 'pending', fileIds: ['file-one'] }],
        files: [{ id: 'file-one', status: 'R', oldPath: 'old.js', newPath: 'new.js', hunks: [{ id: 'hunk-one', oldStart: 2, oldCount: 1, newStart: 2, newCount: 1 }] }],
        findings: [{ id: 'finding-one', anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] }],
        discussion: { items: [
            { id: 'current', path: 'new.js', line: 2, side: 'new', commit: 'a'.repeat(40), outdated: false },
            { id: 'old', path: 'old.js', line: 2, side: 'old', commit: 'b'.repeat(40), outdated: true },
            { id: 'timeline', path: null, line: null, side: null, commit: null },
        ] },
    };
}

describe('review view joins', () => {
    it('shows one card per lane and keeps areas that need attention in progress, outside reviewed coverage', () => {
        const view = fixture();
        view.areas = ['pending', 'in_progress', 'reviewed', 'blocked', 'stale', 'unavailable', 'skipped', 'pending-2', 'reviewed-2']
            .map((id) => ({ id, status: id.replace(/-2$/, '') }));
        const lanes = boardLanes(view);
        assert.deepEqual(lanes.map((lane) => lane.id), ['pending', 'active', 'reviewed']);
        const lane = (id, options) => boardLanes(view, options).find((entry) => entry.id === id);
        assert.deepEqual(lane('active').areas.map((area) => area.id), ['in_progress', 'blocked', 'stale', 'unavailable', 'skipped']);
        assert.equal(lane('active').card.id, 'blocked');
        assert.equal(lane('active').hidden, 3);
        assert.equal(lane('active', { agentAreaId: 'in_progress' }).card.id, 'in_progress');
        assert.equal(lane('active', { agentAreaId: 'in_progress' }).hidden, 4);
        assert.equal(lane('pending').card.id, 'pending');
        assert.equal(lane('reviewed').card.id, 'reviewed-2');
        assert.equal(lane('reviewed', { selectedAreaId: 'reviewed' }).card.id, 'reviewed');
        assert.deepEqual(lane('reviewed').areas.map((area) => area.id), ['reviewed', 'reviewed-2']);
        assert.equal(boardLanes({ areas: [] }).every((entry) => entry.card === null && entry.hidden === 0), true);
    });

    it('joins areas, files, hunks, and finding anchors deterministically', () => {
        const view = fixture();
        for (const [kind, id] of [['area', 'area-one'], ['file', 'file-one'], ['hunk', 'hunk-one'], ['finding', 'finding-one']]) {
            const focus = resolveFocus(view, { kind, id, snapshotId: view.snapshotId });
            assert.equal(focus.areaId, 'area-one');
            assert.equal(focus.fileId, 'file-one');
        }
        assert.equal(fileLabel(view.files[0]), 'old.js -> new.js');
        assert.equal(fileLabel({ status: 'D', oldPath: 'deleted.js', newPath: null }), 'deleted.js (deleted)');
    });

    it('keeps an omitted non-text file navigable without inventing line counts', () => {
        const view = fixture();
        view.files.push({ id: 'file-binary', status: 'M', oldPath: 'logo.png', newPath: 'logo.png', omission: 'Binary or non-text content.', hunks: [] });
        view.areas[0].fileIds.push('file-binary');
        const binary = view.files[1];
        assert.deepEqual(fileStats(binary), { additions: 0, deletions: 0 });
        assert.equal(fileLabel(binary), 'logo.png');
        const focus = resolveFocus(view, { kind: 'file', id: 'file-binary', snapshotId: view.snapshotId });
        assert.equal(focus.fileId, 'file-binary');
        assert.equal(focus.hunkId, null);
        assert.equal(focus.mapped, true);
    });

    it('keeps old/unmapped comments available without inventing current anchors', () => {
        const view = fixture();
        assert.equal(resolveFocus(view, { kind: 'comment', id: 'current', snapshotId: view.snapshotId }).hunkId, 'hunk-one');
        for (const id of ['old', 'timeline']) {
            const focus = resolveFocus(view, { kind: 'comment', id, snapshotId: view.snapshotId });
            assert.equal(focus.commentId, id);
            assert.equal(focus.hunkId, null);
            assert.equal(focus.mapped, false);
        }
        const stale = resolveFocus(view, { kind: 'file', id: 'file-one', snapshotId: 'earlier' });
        assert.equal(stale.stale, true);
        assert.equal(stale.fileId, null);
    });

    it('keeps metadata findings separate from source locations and permits only public web schemes', () => {
        const view = fixture();
        view.findings.push({ id: 'metadata', anchors: [{ fileId: null, hunkId: null, field: 'body' }] });
        const focus = resolveFocus(view, { kind: 'finding', id: 'metadata', snapshotId: view.snapshotId });
        assert.equal(focus.metadataField, 'body');
        assert.equal(focus.fileId, null);
        assert.equal(safeWebUrl('https://example.invalid/reference'), 'https://example.invalid/reference');
        assert.equal(safeWebUrl('custom:example'), null);
        assert.equal(safeWebUrl('file:///example'), null);
    });
});

describe('stage rail, attention, and steering views', () => {
    function review(overrides = {}) {
        const view = fixture();
        return Object.assign(view, {
            reviewId: 'review-one', status: 'in_progress', outcome: null, stale: false, metadata: null,
            workItems: [{ id: 'functional-1', perspective: 'functional', required: true, status: 'completed' }],
            feedback: { items: [], bookmarks: [], seen: [] },
            findings: [
                { id: 'low', severity: 'Low', disposition: 'proposed', anchors: [] },
                { id: 'high', severity: 'High', disposition: 'accepted', anchors: [] },
                { id: 'gone', severity: 'Critical', disposition: 'rejected', anchors: [] },
            ],
        }, overrides);
    }
    const status = (view) => Object.fromEntries(stages(view).map((stage) => [stage.id, stage.status]));

    it('derives three stages from recorded work, findings, and outcome only', () => {
        assert.deepEqual(status(review()), { capture: 'done', review: 'active', outcome: 'upcoming' });
        assert.match(stages(review()).find((stage) => stage.id === 'review').detail, /1 being checked/);
        assert.equal(status(review({ workItems: [{ id: 'w', required: true, status: 'blocked' }] })).review, 'blocked');
        assert.equal(status(review({ workItems: [], findings: [] })).review, 'upcoming');
        assert.equal(status(review({ workItems: [] })).review, 'active');
        assert.equal(status(review({ status: 'incomplete' })).outcome, 'blocked');
        assert.deepEqual(status(review({ findings: [], outcome: 'approve', status: 'completed' })), { capture: 'done', review: 'done', outcome: 'done' });
        assert.equal(status(review({ outcome: 'approve', stale: true })).outcome, 'upcoming');
        assert.equal(stageFor(), 'review');
    });

    it('asks for unseen retained High and Critical findings in Review', () => {
        const view = review();
        assert.deepEqual(needsYou(view).map((item) => [item.id, item.stage]), [['high', 'review']]);
        view.feedback.seen.push({ kind: 'finding', id: 'high', snapshotId: view.snapshotId });
        assert.deepEqual(needsYou(view), []);
    });

    it('groups findings by severity, sets rejected ones aside, and keeps ID order while they are checked', () => {
        const view = review();
        view.findings.push({ id: 'high-a', severity: 'High', disposition: 'proposed', anchors: [] }, { id: 'medium', severity: 'Medium', disposition: 'deferred', anchors: [] });
        const groups = findingGroups(view.findings);
        assert.deepEqual(groups.map((group) => [group.id, group.open, group.findings.map((finding) => finding.id)]), [
            ['high', true, ['high', 'high-a']], ['medium', false, ['medium']], ['low', false, ['low']], ['set-aside', false, ['gone']],
        ]);
        assert.equal(DISPOSITION.proposed.label, 'Being checked');
        view.findings.find((finding) => finding.id === 'high-a').disposition = 'accepted';
        assert.deepEqual(findingGroups(view.findings)[0].findings.map((finding) => finding.id), ['high', 'high-a']);
        assert.deepEqual(findingGroups([]), []);
    });

    it('counts checked areas per perspective and holds new findings behind a severity summary', () => {
        const view = review({ workItems: [
            { id: 'functional-1', perspective: 'functional', required: true, status: 'completed', areaIds: ['a'] },
            { id: 'functional-2', perspective: 'functional', required: true, status: 'in_progress', areaIds: ['b'] },
            { id: 'security-3', perspective: 'security', required: true, status: 'blocked', areaIds: ['a'] },
            { id: 'context-4', perspective: 'context', required: false, status: 'pending', areaIds: ['a'] },
        ] });
        assert.deepEqual(perspectiveProgress(view), [
            { perspective: 'functional', total: 2, done: 1, active: 1, attention: 0 },
            { perspective: 'security', total: 1, done: 0, active: 0, attention: 1 },
        ]);
        const shown = new Set(['low']);
        assert.deepEqual(arrivals(view.findings, shown), { ids: ['high', 'gone'], count: 2, summary: '1 High', fresh: ['high', 'gone'] });
        view.findings.push({ id: 'critical', severity: 'Critical', disposition: 'proposed', anchors: [] });
        assert.equal(arrivals(view.findings, shown).summary, '1 Critical, 1 High');
        shown.add('high');
        assert.deepEqual(arrivals(view.findings, shown, new Set(['high', 'gone'])).fresh, ['critical'], 'revealing one held finding does not hide the next arrival');
        assert.deepEqual(arrivals(view.findings, shown, new Set(['gone', 'critical'])).fresh, []);
        assert.equal(arrivals(view.findings, new Set(view.findings.map((finding) => finding.id))).count, 0);
    });

    it('explains hunks by reason, counts what no reason explains, and narrows findings to a reason or area', () => {
        const view = review();
        view.files.push(
            { id: 'file-two', status: 'M', oldPath: 'b.js', newPath: 'b.js', hunks: [{ id: 'hunk-two' }, { id: 'hunk-three' }] },
            { id: 'file-binary', status: 'A', oldPath: null, newPath: 'logo.png', omission: 'Binary.', hunks: [] },
        );
        view.areas = [{ id: 'area-one', fileIds: ['file-one'] }, { id: 'area-two', fileIds: ['file-two', 'file-binary'] }];
        view.reasons = [
            { id: 'R1', fileIds: ['file-one'], hunkIds: ['hunk-two'] },
            { id: 'R2', fileIds: [], hunkIds: ['hunk-three'] },
        ];
        const coverage = reasonCoverage(view);
        assert.deepEqual(coverage.reasons, [{ id: 'R1', files: 2, hunks: 2 }, { id: 'R2', files: 1, hunks: 1 }]);
        assert.deepEqual(coverage.unexplained, { files: 1, hunks: 0, fileIds: ['file-binary'] });
        assert.deepEqual(coverage.byFile['file-two'], [{ reasonId: 'R1', hunks: 1 }, { reasonId: 'R2', hunks: 1 }]);
        assert.equal(coverage.byHunk['hunk-three'], 'R2');
        view.findings = [
            { id: 'line', anchors: [{ fileId: 'file-two', hunkId: 'hunk-three' }] },
            { id: 'file', anchors: [{ fileId: 'file-two', hunkId: null }] },
            { id: 'meta', anchors: [{ fileId: null, hunkId: null, field: 'body' }] },
            { id: 'first', anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
        ];
        assert.deepEqual(findingsFor(view, { reasonId: 'R2' }).map((finding) => finding.id), ['line', 'file']);
        assert.deepEqual(findingsFor(view, { reasonId: 'R1' }).map((finding) => finding.id), ['file', 'first']);
        assert.deepEqual(findingsFor(view, { areaId: 'area-one' }).map((finding) => finding.id), ['first']);
        assert.equal(findingsFor(view, {}).length, 4);
        assert.deepEqual(reasonCoverage({ files: view.files }).unexplained, { files: 3, hunks: 3, fileIds: ['file-one', 'file-two', 'file-binary'] });
        assert.deepEqual(reasonFiles(view, 'R1'), ['file-one', 'file-two']);
        assert.deepEqual(reasonFiles(view, NOT_EXPLAINED), ['file-binary']);
        view.reasons[1].hunkIds = [];
        assert.deepEqual(reasonFiles(view, NOT_EXPLAINED), ['file-two', 'file-binary']);
        assert.deepEqual(findingsFor(view, { reasonId: NOT_EXPLAINED }).map((finding) => finding.id), ['line', 'file']);
        assert.deepEqual(hidingNarrowing(view, ['line', 'first'], { reasonId: NOT_EXPLAINED, areaId: 'area-two' }), { reason: true, area: true, vector: false });
        assert.deepEqual(hidingNarrowing(view, ['line', 'file'], { reasonId: NOT_EXPLAINED, areaId: 'area-two' }), { reason: false, area: false, vector: false });
        assert.deepEqual(hidingNarrowing(view, ['first'], { areaId: 'area-two' }), { reason: false, area: true, vector: false });
        assert.deepEqual(hidingNarrowing(view, ['meta'], {}), { reason: false, area: false, vector: false });
        const focus = (id) => resolveFocus(view, { kind: 'reason', id, snapshotId: view.snapshotId });
        assert.deepEqual([focus('R1').fileId, focus('R1').areaId, focus('R1').mapped], ['file-one', 'area-one', true]);
        assert.deepEqual([focus('R9').fileId, focus('R9').mapped], [null, false]);
    });

    it('labels each feedback lifecycle state without claiming the agent acted', () => {
        const label = (item) => feedbackState(item).label;
        assert.equal(label({ status: 'draft', delivery: null }), 'Draft');
        assert.equal(label({ status: 'queued', delivery: null }), 'Not sent');
        assert.equal(label({ status: 'sent', delivery: { status: 'submitted' } }), 'Sent');
        assert.equal(label({ status: 'sent', delivery: { status: 'collected' } }), 'The agent has it');
        assert.equal(label({ status: 'sent', delivery: { status: 'failed' } }), 'Not delivered');
        assert.equal(label({ status: 'interpreted', delivery: { status: 'collected' } }), 'Read back');
    });

    it('places only current, mapped comments and anchored findings beside a hunk', () => {
        const view = review();
        view.findings.push({ id: 'anchored', severity: 'Medium', disposition: 'accepted', anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] });
        const notes = hunkAnnotations(view, view.files[0], view.files[0].hunks[0]);
        assert.deepEqual(notes.findings.map((finding) => finding.id), ['anchored']);
        assert.deepEqual(notes.comments.map((comment) => comment.id), ['current']);
    });

    it('keeps findings the reader has not been shown out of hunk and file notes', () => {
        const view = review();
        const anchors = [{ fileId: 'file-one', hunkId: 'hunk-one' }];
        view.findings.push({ id: 'seen', severity: 'Medium', disposition: 'accepted', anchors }, { id: 'held', severity: 'High', disposition: 'accepted', anchors });
        const shown = new Set(['seen']);
        const [file] = view.files;
        assert.deepEqual(hunkAnnotations(view, file, file.hunks[0], shown).findings.map((finding) => finding.id), ['seen']);
        assert.deepEqual(fileAnnotations(view, file, shown).findings.map((finding) => finding.id), ['seen']);
        assert.deepEqual(fileAnnotations(view, file).findings.map((finding) => finding.id), ['seen', 'held']);
        assert.equal(hunkAnnotations(view, file, file.hunks[0], new Set()).findings.length, 0);
    });

    it('titles a review from captured metadata, then from its target kind', () => {
        const view = review({ target: { kind: 'pr', provider: { name: 'example', repository: 'org/repo', id: '7' }, base: 'a'.repeat(40), head: 'b'.repeat(40) } });
        assert.equal(targetSummary(view).title, 'Pull request org/repo#7');
        view.metadata = { status: 'complete', fields: [{ name: 'title', value: 'Add export', source: 'provider' }] };
        assert.equal(targetSummary(view).title, 'Add export');
        assert.equal(targetSummary(review({ target: { kind: 'local', localMode: 'staged' } })).title, 'Local changes (staged)');
    });
});

describe('review flow and vectors', () => {
    const work = (id, perspective, status, extra = {}) => ({
        id, perspective, status, required: !['context', 'investigation'].includes(perspective), areaIds: extra.areaIds ?? ['area-one'],
        coverage: { fileIds: [], hunkIds: [], notApplicable: extra.notApplicable ?? null },
    });
    const request = (id, perspective, status, extra = {}) => ({ id, kind: 'add-reviewer', target: { kind: 'perspective', id: perspective, snapshotId: 'snapshot-one' }, status, ...extra });
    function flowView(overrides = {}) {
        const view = fixture();
        return Object.assign(view, {
            reviewId: 'review-one', status: 'in_progress', outcome: null, stale: false, artifacts: { report: null }, context: null, changeMap: null,
            areas: [{ id: 'area-one', status: 'reviewed', fileIds: ['file-one'] }, { id: 'area-two', status: 'in_progress', fileIds: ['file-one'] }],
            reasons: [{ id: 'R1' }],
            workItems: [
                work('functional-1', 'functional', 'completed'), work('functional-2', 'functional', 'in_progress', { areaIds: ['area-two'] }),
                work('security-3', 'security', 'completed', { notApplicable: 'No trust boundary changed.' }),
                work('context-4', 'context', 'in_progress'), work('investigation-5', 'investigation', 'completed'),
            ],
            reviewers: [
                { perspective: 'functional', decision: 'selected', reason: 'Every review checks behavior.' },
                { perspective: 'security', decision: 'not-needed', reason: 'No trust boundary changed.' },
                { perspective: 'privacy', decision: 'suggested', reason: 'The change logs request bodies.' },
                { perspective: 'sssc', decision: 'not-needed', reason: 'No dependency changed.' },
            ],
            feedback: { items: [request('fb-1', 'performance', 'queued', { areaIds: ['area-two'] }), request('fb-2', 'accessibility', 'sent'), request('fb-3', 'rai', 'dismissed', { dismissedFrom: 'queued' })], bookmarks: [], seen: [] },
            findings: [
                { id: 'kept', severity: 'High', disposition: 'accepted', sources: ['functional-1'], anchors: [] },
                { id: 'checking', severity: 'Low', disposition: 'proposed', sources: ['functional-2'], anchors: [] },
                { id: 'aside', severity: 'Low', disposition: 'rejected', sources: ['functional-1'], anchors: [] },
                { id: 'held', severity: 'Medium', disposition: 'accepted', sources: ['functional-1'], anchors: [] },
            ],
        }, overrides);
    }
    const byId = (flow) => Object.fromEntries(flow.reviewers.map((entry) => [entry.perspective, entry]));

    it('orders five steps and names general-purpose tasks from recorded state', () => {
        const flow = reviewFlow(flowView(), new Set(['kept', 'checking', 'aside']));
        assert.deepEqual(flow.steps.map((step) => [step.id, step.status]), [['capture', 'done'], ['understand', 'active'], ['review', 'active'], ['check', 'active'], ['report', 'upcoming']]);
        const [capture, understand, review, check] = flow.steps;
        assert.equal(capture.summary, '1 file, 1 hunk, 3 pull request comments');
        assert.equal(understand.summary, '2 areas, 1 reason');
        assert.deepEqual(understand.agents.map((agent) => agent.label), ['Code Review', 'General-purpose task (context)']);
        assert.equal(review.summary, '2 reviewers running (1 opt-in non-functional vector)');
        assert.equal(check.summary, '3 findings: 1 kept, 1 set aside, 1 being checked');
        assert.deepEqual(check.agents.map((agent) => agent.label), ['Code Review', 'General-purpose task (investigation)']);
    });

    it('reports each reviewer and area-scoped non-functional availability accurately', () => {
        const view = flowView();
        const reviewers = byId(reviewFlow(view, new Set(['kept', 'checking', 'aside'])));
        assert.deepEqual([reviewers.functional.status, reviewers.functional.areas, reviewers.functional.findings], ['active', { done: 1, total: 2 }, 2]);
        assert.deepEqual([reviewers.security.status, reviewers.security.added, reviewers.security.reason], ['not-applicable', 'later', 'No trust boundary changed.']);
        assert.deepEqual([reviewers.performance.scheduled, reviewers.performance.availability, reviewers.performance.request.id], [false, 'queued', 'fb-1']);
        assert.equal(reviewers.accessibility.availability, 'sent');
        assert.deepEqual([reviewers.privacy.availability, reviewers.privacy.reason], ['suggested', 'The change logs request bodies.']);
        assert.equal(reviewers.sssc.availability, 'not-needed');
        assert.equal(reviewers.rai.availability, 'available');
        assert.equal(reviewers.readiness.availability, 'available');
        assert.equal(byId(reviewFlow(view)).functional.findings, 3);

        const areaOneNf = Object.fromEntries(areaNonFunctional(view, 'area-one').map((entry) => [entry.perspective, entry.availability]));
        const areaTwoNf = Object.fromEntries(areaNonFunctional(view, 'area-two').map((entry) => [entry.perspective, entry.availability]));
        assert.equal(areaOneNf.security, 'running');
        assert.equal(areaTwoNf.security, 'available', 'security runs on area-one but remains available to request on area-two');
        assert.equal(areaOneNf.performance, 'available');
        assert.equal(areaTwoNf.performance, 'queued', 'performance was requested specifically for area-two');
        assert.equal(areaOneNf.accessibility, 'sent');
        assert.equal(areaTwoNf.accessibility, 'sent', 'whole-review accessibility request covers both areas');
    });

    it('tags findings, comments, and feedback across all six core vectors and filters by vector', () => {
        for (const key of ['functional', 'security', 'rai', 'sssc', 'performance', 'privacy']) {
            assert.equal(VECTOR[key].label, key);
        }
        const view = flowView({
            workItems: [
                work('standards-1', 'standards', 'completed'),
                work('security-2', 'security', 'completed'),
                work('rai-3', 'rai', 'completed'),
                work('sssc-4', 'sssc', 'completed'),
                work('perf-5', 'performance', 'completed'),
                work('priv-6', 'privacy', 'completed'),
            ],
            findings: [
                { id: 'f-func', severity: 'Medium', disposition: 'accepted', sources: ['standards-1'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
                { id: 'f-sec', severity: 'High', disposition: 'accepted', sources: ['security-2'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
                { id: 'f-rai', severity: 'Medium', disposition: 'accepted', sources: ['rai-3'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
                { id: 'f-sssc', severity: 'High', disposition: 'accepted', sources: ['sssc-4'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
                { id: 'f-perf', severity: 'Low', disposition: 'accepted', sources: ['perf-5'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
                { id: 'f-priv', severity: 'High', disposition: 'accepted', sources: ['priv-6'], anchors: [{ fileId: 'file-one', hunkId: 'hunk-one' }] },
            ],
            discussion: {
                items: [
                    { id: 'c-explicit', body: 'Check this line.', vector: 'rai' },
                    { id: 'c-sec', body: 'Potential SQL injection vulnerability here.' },
                    { id: 'c-sssc', body: 'Verify SHA-pin and lockfile provenance.' },
                    { id: 'c-priv', body: 'Do not log PII without consent.' },
                    { id: 'c-perf', body: 'Watch p99 latency and blocking I/O.' },
                    { id: 'c-func', body: 'Return early when the array is empty.' },
                ],
            },
        });
        assert.deepEqual(view.findings.map((entry) => findingVectors(view, entry)[0]), ['functional', 'security', 'rai', 'sssc', 'performance', 'privacy']);
        assert.deepEqual(vectorCounts(view, view.findings, 'finding'), [
            ['functional', 1], ['security', 1], ['rai', 1], ['sssc', 1], ['performance', 1], ['privacy', 1],
        ]);
        assert.deepEqual(findingsFor(view, { vector: 'sssc' }).map((entry) => entry.id), ['f-sssc']);
        assert.deepEqual(hidingNarrowing(view, ['f-rai'], { vector: 'security' }), { reason: false, area: false, vector: true });
        assert.deepEqual(view.discussion.items.map((comment) => commentVector(view, comment)), ['rai', 'security', 'sssc', 'privacy', 'performance', 'functional']);
        assert.equal(feedbackVector(view, { target: { kind: 'finding', id: 'f-priv' } }), 'privacy');
        assert.equal(feedbackVector(view, { target: { kind: 'perspective', id: 'sssc' } }), 'sssc');
        assert.equal(feedbackVector(view, { target: { kind: 'comment', id: 'c-sec' } }), 'security');
    });

    it('marks a reviewer added at your request and finishes the flow once the report is saved', () => {
        const view = flowView({
            status: 'completed', outcome: 'approve_with_comments', artifacts: { report: 'review.md' },
            workItems: [work('functional-1', 'functional', 'completed'), work('privacy-2', 'privacy', 'completed')],
            feedback: { items: [request('fb-1', 'privacy', 'interpreted')], bookmarks: [], seen: [] },
            findings: [{ id: 'kept', severity: 'Low', disposition: 'accepted', sources: ['privacy-2'], anchors: [] }],
            context: { businessAlignment: { status: 'aligned' } },
        });
        const flow = reviewFlow(view);
        assert.deepEqual(flow.steps.map((step) => step.status), ['done', 'done', 'done', 'done', 'done']);
        assert.equal(flow.steps[4].summary, 'Approve with comments, report saved');
        assert.match(flow.steps[3].agents[0].role, /compares business alignment/);
        assert.deepEqual([byId(flow).privacy.added, byId(flow).privacy.findings], ['request', 1]);
        assert.equal(reviewFlow({ ...view, status: 'incomplete', outcome: null }).steps[4].status, 'blocked');
    });

    it('maps every review perspective to its vector and reference in code-review/SKILL.md', async () => {
        assert.deepEqual(REVIEWERS.map((entry) => entry.perspective).sort(), [...REVIEW_PERSPECTIVES].sort());
        const skill = await fs.readFile(new URL('../../../../skills/coding-standards/code-review/SKILL.md', import.meta.url), 'utf8');
        const rows = skill.slice(skill.indexOf('## Vectors, perspectives, and on-demand references')).split('\n').filter((line) => line.startsWith('|'));
        for (const entry of REVIEWERS) {
            assert.ok(rows.some((row) => row.includes(`\`${entry.perspective}\``) && row.includes(`\`${entry.vector}\``) && row.includes(`(${entry.reference})`)),
                `${entry.perspective} maps to ${entry.vector} and ${entry.reference} in SKILL.md`);
        }
    });

    it('treats a removed reason or an earlier snapshot as gone and any reviewer as present', () => {
        const view = flowView();
        assert.equal(targetPresent(view, { kind: 'reason', id: 'R1', snapshotId: 'snapshot-one' }), true);
        assert.equal(targetPresent(view, { kind: 'reason', id: 'R2', snapshotId: 'snapshot-one' }), false);
        assert.equal(targetPresent(view, { kind: 'file', id: 'file-one', snapshotId: 'snapshot-old' }), false);
        assert.equal(targetPresent(view, { kind: 'perspective', id: 'rai', snapshotId: 'snapshot-one' }), true);
        assert.equal(feedbackState({ status: 'dismissed' }).label, 'Dismissed');
    });
});

describe('canvas card containment and segmented controls', () => {
    function cssDeclarations(css, selector) {
        const stripped = css.replace(/\/\*[\s\S]*?\*\//g, '');
        const declarations = [];
        for (const match of stripped.matchAll(/([^{}@]+)\{([^{}]+)\}/g)) {
            const selectors = match[1].split(',').map((part) => part.trim().replace(/\s+/g, ' '));
            if (selectors.includes(selector)) declarations.push(match[2]);
        }
        return declarations.join('\n');
    }

    it('constrains every single-column grid card and button against horizontal overflow', async () => {
        const css = await fs.readFile(new URL('../ui/styles.css', import.meta.url), 'utf8');
        for (const selector of [
            '.reviewer-card', '.reviewer-grid > li', '.area-nf', '.board-card', '.finding',
            '.note-card', '.comment', '.feedback-item', '.outcome-card', '.flow-body', '.flow-group',
        ]) {
            const decls = cssDeclarations(css, selector);
            assert.match(decls, /grid-template-columns:\s*minmax\(0,\s*1fr\)/, `${selector} must pin its single grid track to minmax(0, 1fr)`);
        }
        const gridDecls = cssDeclarations(css, '.reviewer-grid');
        const minTrack = /minmax\(min\(100%,\s*(\d+)px\),\s*1fr\)/.exec(gridDecls);
        assert.ok(minTrack && Number(minTrack[1]) >= 220, '.reviewer-grid tracks should be at least 220px wide');
        const cardBtn = cssDeclarations(css, '.reviewer-card .btn');
        assert.match(cardBtn, /max-width:\s*100%/);
        assert.match(cardBtn, /min-width:\s*0/);
        assert.match(cssDeclarations(css, '.reviewer-card .btn-text'), /text-overflow:\s*ellipsis/);
        assert.match(cssDeclarations(css, '.nf-pending'), /flex-wrap:\s*wrap/);
    });

    it('styles compact segmented controls, aligned legends, and forced-colors selection', async () => {
        const css = await fs.readFile(new URL('../ui/styles.css', import.meta.url), 'utf8');
        assert.match(cssDeclarations(css, '.segmented.compact label'), /min-height:\s*var\(--cr-control-compact\)/);
        const legend = cssDeclarations(css, '.segmented > legend:not(.visually-hidden)');
        assert.match(legend, /align-items:\s*center/);
        assert.match(legend, /min-height:\s*var\(--cr-control\)/);
        assert.match(cssDeclarations(css, '.segmented.compact > legend:not(.visually-hidden)'), /min-height:\s*var\(--cr-control-compact\)/);
        assert.match(cssDeclarations(css, '.segmented-options'), /flex-wrap:\s*wrap/);
        assert.match(cssDeclarations(css, '.segmented label:has(input:checked)'), /border-color:\s*Highlight/);
    });

    it('builds labeled segmented controls with grouped options, tooltips, and change dispatch', (t) => {
        const prevDocument = globalThis.document;
        const prevNode = globalThis.Node;
        class FakeNode {
            constructor(tag) {
                this.tagName = tag;
                this.className = '';
                this.dataset = {};
                this.attributes = {};
                this.children = [];
                this.listeners = new Map();
            }
            setAttribute(name, value) { this.attributes[name] = value; }
            addEventListener(type, fn) { this.listeners.set(type, fn); }
            append(...nodes) { this.children.push(...nodes); }
        }
        globalThis.Node = FakeNode;
        globalThis.document = {
            createElement: (tag) => new FakeNode(tag),
            createTextNode: (text) => Object.assign(new FakeNode('#text'), { textContent: text }),
        };
        t.after(() => {
            globalThis.document = prevDocument;
            globalThis.Node = prevNode;
        });

        let selected = null;
        const control = segmented({
            legend: 'Request scope', name: 'nfScope', compact: true, withTitle: true, keyPrefix: 'nf-scope',
            value: 'area',
            options: [['area', 'Area: Webhook retry processor'], ['all', 'All areas']],
            onChange: (value) => { selected = value; },
        });
        assert.equal(control.tagName, 'fieldset');
        assert.equal(control.className, 'segmented compact');
        assert.equal(control.children[0].tagName, 'legend');
        assert.equal(control.children[0].children[0].textContent, 'Request scope');
        const optionsGroup = control.children[1];
        assert.equal(optionsGroup.className, 'segmented-options');
        assert.equal(optionsGroup.children.length, 2);
        assert.equal(optionsGroup.children[0].attributes.title, 'Area: Webhook retry processor');
        const secondInput = optionsGroup.children[1].children[0];
        assert.equal(secondInput.dataset.key, 'nf-scope-all');
        secondInput.listeners.get('change')();
        assert.equal(selected, 'all');
    });
});

describe('modernized shell, circle status, and Review preferences helpers', () => {
    it('starts with the left navigator collapsed, overloads Live, folds shortcuts into Appearance, and seals sticky headers', async () => {
        const html = await fs.readFile(new URL('../ui/index.html', import.meta.url), 'utf8');
        const css = await fs.readFile(new URL('../ui/styles.css', import.meta.url), 'utf8');
        assert.match(html, /id="navToggle"[^>]*aria-expanded="false"/);
        assert.match(html, /class="workspace nav-hidden" id="workspace"/);
        assert.match(html, /id="navigator"[^>]*\binert\b/);
        assert.equal(html.includes('id="needsBtn"'), false, 'standalone Needs you button is removed');
        assert.equal(html.includes('id="shortcutsBtn"'), false, 'standalone Shortcuts button is removed');
        assert.match(html, /id="liveBtn"[\s\S]*?id="liveNeedsCount"[^>]*aria-hidden="true"/);
        assert.match(html, /id="appearanceMenu"[\s\S]*?id="shortcutSwitch"[\s\S]*?id="openShortcutsBtn"/);
        assert.match(html, /id="steerPrefs"[\s\S]*?id="steerTitle"/);
        assert.match(html, /id="sourcePopover"/);
        assert.match(html, /id="waitingView"/);
        assert.match(html, /id="i-check-slash"/);
        assert.match(css, /\.context-bar\s*\{[\s\S]*?top:\s*-1px/);
        assert.match(css, /\.context-bar::before\s*\{/);
        assert.match(css, /\.board-dock::before\s*\{/);
        assert.match(css, /\.live-btn\[data-mode="needs"\]\s+\.live-needs-count\s*\{\s*display:\s*none;/);
        assert.match(css, /@media \(max-width: 719px\)[\s\S]*?\.live-btn\[data-mode="needs"\]\s+\.live-needs-count\s*\{\s*display:\s*inline-flex;/);
        assert.match(css, /\.model-combo\.is-disabled\s+\.model-combo-input/);
        assert.match(css, /\.btn-action\s*\{/);

        const appJs = await fs.readFile(new URL('../ui/app.mjs', import.meta.url), 'utf8');
        assert.match(appJs, /ui\.modelComboTimer\s*=\s*window\.setTimeout/);
        assert.match(appJs, /if \(!inputEl\.isConnected \|\| inputEl\.disabled \|\| ui\.prefDraft\?\.subagents === 'none'\) return;/);
        assert.match(appJs, /\$\('sourcePopover'\)\.addEventListener\('focusout'/);
        assert.match(appJs, /\$\('workspace'\)\.addEventListener\('focusin'[\s\S]*?\.review-prefs input[\s\S]*?pauseForInput\(\)/);
        assert.match(appJs, /const disconnected = ui\.live === 'reconnecting' \|\| ui\.live === 'connecting';/);
    });

    it('derives repeating review stage and vector circle statuses cleanly', () => {
        const view = {
            snapshotId: 'snap-1', status: 'in_progress', outcome: null, stale: false,
            areas: [{ id: 'a1', title: 'Auth', status: 'in_progress', fileIds: ['f1'] }, { id: 'a2', title: 'API', status: 'reviewed', fileIds: ['f2'] }],
            files: [{ id: 'f1', hunks: [] }, { id: 'f2', hunks: [] }],
            findings: [],
            workItems: [
                { id: 'f-1', perspective: 'functional', required: true, status: 'completed', areaIds: ['a1'] },
                { id: 'f-2', perspective: 'functional', required: true, status: 'completed', areaIds: ['a2'] },
                { id: 'sec-1', perspective: 'security', required: true, status: 'completed', areaIds: ['a1'] },
                { id: 'sec-2', perspective: 'security', required: true, status: 'in_progress', areaIds: ['a2'] },
            ],
            feedback: {
                items: [
                    { id: 'fb-1', kind: 'add-reviewer', target: { kind: 'perspective', id: 'sssc', snapshotId: 'snap-1' }, status: 'queued', text: 'Add SSSC' },
                ],
                bookmarks: [],
                seen: [],
            },
        };
        const reviewStage = stages(view).find((s) => s.id === 'review');
        assert.equal(reviewStage.status, 'repeating');
        assert.equal(STAGE_STATUS.repeating.icon, 'check-slash');
        assert.equal(vectorCircleStatus(view, 'functional').icon, 'check-circle');
        assert.equal(vectorCircleStatus(view, 'security').icon, 'check-slash');
        assert.equal(vectorCircleStatus(view, 'sssc').icon, 'circle');
        assert.equal(vectorCircleStatus(view, 'rai').icon, 'dash-circle');
    });

    it('resolves effective preferences, clickable context badges, model filtering, and save summaries', () => {
        const view = {
            snapshotId: 'snap-1',
            areas: [{ id: 'a1', title: 'Auth', fileIds: ['f1'] }],
            reviewPreferences: {
                functional: { target: 'new-session', subagents: 'use', model: 'gpt-6.2-sol', note: 'Trace error paths' },
                security: { target: 'current-session', subagents: 'none', model: null, note: null },
            },
            feedback: {
                items: [
                    {
                        id: 'fb-pref', kind: 'review-pref', status: 'queued',
                        target: { kind: 'perspective', id: 'standards', snapshotId: 'snap-1' },
                        pref: { scope: 'standards', target: 'coordinator', subagents: 'auto', model: null, note: 'Check JSDoc' },
                        text: 'Standards pref',
                    },
                    {
                        id: 'fb-save', kind: 'save-instructions', status: 'queued',
                        target: { kind: 'review', id: 'rev-1', snapshotId: 'snap-1' },
                        destination: 'agents-md', text: 'Persist preferences',
                    },
                ],
                bookmarks: [],
                seen: [],
            },
        };
        assert.equal(effectiveReviewPref(view, 'functional').model, 'gpt-6.2-sol');
        assert.equal(effectiveReviewPref(view, 'security').model, null);
        assert.equal(effectiveReviewPref(view, 'standards').target, 'coordinator');
        assert.equal(effectiveReviewPref(view, 'standards').source, 'pending');

        const badges = contextPreferenceBadges(view, 'functional');
        assert.deepEqual(badges.map((b) => [b.key, b.label, b.focusField]), [
            ['target', 'New session', 'target'],
            ['subagents', 'Always subagents', 'model'],
            ['note', 'Custom instruction', 'note'],
        ]);
        assert.match(badges[1].title, /gpt-6\.2-sol/);
        assert.match(badges[2].title, /Trace error paths/);

        const collected = collectReviewPreferences(view);
        assert.equal(collected.pendingCount, 2);
        assert.equal(collected.activeCount, 2);
        assert.ok(collected.scopesWithOverrides.has('functional'));
        assert.ok(collected.scopesWithOverrides.has('standards'));

        assert.deepEqual(filterModels(['claude-sonnet-5.5', 'gemini-4-neon', 'gpt-6.2-sol'], 'GEM'), ['gemini-4-neon']);
        assert.equal(filterModels(['a', 'b'], '').length, 2);
        assert.match(buildSaveSummary(view, { scope: 'rai', target: 'new-session', subagents: 'none', model: 'ignored', note: 'Opt-in only' }), /RAI: New session, No subagents, Opt-in only/);
        const replaced = buildSaveSummary(view, { scope: 'functional', target: 'coordinator', subagents: 'none', model: 'ignored', note: 'Updated note' });
        assert.equal(replaced.match(/Functional:/g)?.length, 1, 'draft override replaces existing scope line without duplicating');
        assert.match(replaced, /Functional: Coordinator, No subagents, Updated note/);
    });
});
