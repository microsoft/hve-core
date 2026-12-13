// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

// Pure view logic for the Code Review canvas. Vocabularies mirror the RPI Workflow
// canvas style guide: every status pairs an icon and a word with its tone.

export const EXECUTION = {
    pending: { label: 'Not started', icon: 'circle', tone: 'muted' },
    in_progress: { label: 'In progress', icon: 'active', tone: 'accent' },
    completed: { label: 'Done', icon: 'check-circle', tone: 'success' },
    reviewed: { label: 'Reviewed', icon: 'check-circle', tone: 'success' },
    blocked: { label: 'Blocked', icon: 'alert', tone: 'danger' },
    unavailable: { label: 'Unavailable', icon: 'slash-circle', tone: 'muted' },
    skipped: { label: 'Skipped', icon: 'dash-circle', tone: 'muted' },
    stale: { label: 'Stale', icon: 'clock', tone: 'attention' },
};

export const STAGE_STATUS = {
    done: { label: 'Done', icon: 'check-circle', tone: 'success', tip: 'Completed' },
    repeating: { label: 'Updating', icon: 'check-slash', tone: 'success', tip: 'Completed earlier — reopened for requested non-functional review' },
    active: { label: 'In progress', icon: 'active', tone: 'accent', tip: 'In progress' },
    upcoming: { label: 'Not started', icon: 'circle', tone: 'muted', tip: 'Not started yet' },
    blocked: { label: 'Needs attention', icon: 'alert', tone: 'danger', tip: 'Blocked or needs attention' },
};

export const SEVERITY = {
    Critical: { label: 'Critical', icon: 'alert-fill', tone: 'danger', rank: 0 },
    High: { label: 'High', icon: 'alert', tone: 'danger', rank: 1 },
    Medium: { label: 'Medium', icon: 'alert', tone: 'severe', rank: 2 },
    Low: { label: 'Low', icon: 'info', tone: 'muted', rank: 3 },
};

export const DISPOSITION = {
    proposed: { label: 'Being checked', icon: 'active', tone: 'accent' },
    accepted: { label: 'Accepted', icon: 'shield-check', tone: 'success' },
    disputed: { label: 'Disputed', icon: 'half', tone: 'attention' },
    deferred: { label: 'Deferred', icon: 'clock', tone: 'muted' },
    rejected: { label: 'Rejected', icon: 'x-circle', tone: 'muted' },
};

export const OUTCOME = {
    approve: { label: 'Approve', icon: 'check-circle', tone: 'success' },
    approve_with_comments: { label: 'Approve with comments', icon: 'info', tone: 'attention' },
    request_changes: { label: 'Request changes', icon: 'x-circle', tone: 'danger' },
    none: { label: 'No outcome yet', icon: 'dash-circle', tone: 'muted' },
};

export const FILE_STATUS = {
    A: { label: 'Added', icon: 'plus', tone: 'success' },
    M: { label: 'Modified', icon: 'diff', tone: 'accent' },
    D: { label: 'Deleted', icon: 'dash', tone: 'danger' },
    R: { label: 'Renamed', icon: 'arrow-right', tone: 'accent' },
    C: { label: 'Copied', icon: 'copy', tone: 'accent' },
    T: { label: 'Type changed', icon: 'info', tone: 'muted' },
};

export const TARGET_KIND = {
    pr: 'Pull request', branch: 'Branch comparison', local: 'Local changes', commit: 'Commit', selected: 'Selected code',
};

export const VECTORS = Object.freeze(['functional', 'security', 'rai', 'sssc', 'performance', 'privacy', 'accessibility']);

export const VECTOR = Object.freeze({
    functional: Object.freeze({ id: 'functional', label: 'functional', title: 'Functional review', icon: 'code', tone: 'accent' }),
    security: Object.freeze({ id: 'security', label: 'security', title: 'Security review', icon: 'shield-check', tone: 'danger' }),
    rai: Object.freeze({ id: 'rai', label: 'rai', title: 'Responsible AI review', icon: 'sparkle', tone: 'attention' }),
    sssc: Object.freeze({ id: 'sssc', label: 'sssc', title: 'Supply chain security review', icon: 'branch', tone: 'severe' }),
    performance: Object.freeze({ id: 'performance', label: 'performance', title: 'Performance review', icon: 'active', tone: 'accent' }),
    privacy: Object.freeze({ id: 'privacy', label: 'privacy', title: 'Privacy review', icon: 'eye', tone: 'user' }),
    accessibility: Object.freeze({ id: 'accessibility', label: 'accessibility', title: 'Accessibility review', icon: 'hand', tone: 'muted' }),
});

/**
 * Every review perspective with its vector pill, label, group, and consolidated reference inside the
 * code-review skill. Functional perspectives run by default; non-functional vectors stay strictly
 * opt-in (per area or across all areas) until requested.
 */
export const REVIEWERS = Object.freeze([
    { perspective: 'functional', vector: 'functional', label: 'Functional', group: 'functional', reference: 'references/functional.md', summary: 'Contribution bar, bugs and side effects, refactored paths, APIs/SDKs, abstractions, and unneeded edge cases' },
    { perspective: 'standards', vector: 'functional', label: 'Standards', group: 'functional', reference: 'references/standards.md', summary: 'Repository instructions and language/domain skills with provenance' },
    { perspective: 'readiness', vector: 'functional', label: 'Readiness', group: 'functional', reference: 'references/readiness.md', summary: 'PR packaging, validation evidence, and changed documentation' },
    { perspective: 'security', vector: 'security', label: 'Security', group: 'non-functional', reference: 'references/security.md', summary: 'Trust boundaries, auth, secrets, and exploitable weaknesses (opt-in)' },
    { perspective: 'rai', vector: 'rai', label: 'RAI', group: 'non-functional', reference: 'references/specialist.md', summary: 'Model calls, prompts, human oversight, disclosure, and misuse paths (opt-in)' },
    { perspective: 'sssc', vector: 'sssc', label: 'SSSC', group: 'non-functional', reference: 'references/specialist.md', summary: 'Dependencies, lockfiles, SHA pinning, workflows, and checksums (opt-in)' },
    { perspective: 'performance', vector: 'performance', label: 'Performance', group: 'non-functional', reference: 'references/specialist.md', summary: 'Complexity growth, blocking I/O, memory retention, and SLO budgets (opt-in)' },
    { perspective: 'privacy', vector: 'privacy', label: 'Privacy', group: 'non-functional', reference: 'references/specialist.md', summary: 'Personal data collection, logging, storage, retention, and deletion (opt-in)' },
    { perspective: 'accessibility', vector: 'accessibility', label: 'Accessibility', group: 'non-functional', reference: 'references/accessibility.md', summary: 'Keyboard, focus, semantics, and WCAG/ARIA barriers (opt-in)' },
].map((entry) => Object.freeze(entry)));

export const PERSPECTIVE = Object.freeze({
    ...Object.fromEntries(REVIEWERS.map((entry) => [entry.perspective, entry.label])), context: 'Context', investigation: 'Investigation',
});

export const FEEDBACK_KIND = {
    comment: 'Comment', 'review-next': 'Review next', explain: 'Explain', investigate: 'Investigate',
    dispute: 'Dispute finding', draft: 'Comment draft', 'add-reviewer': 'Add reviewer',
    'disable-reviewer': 'Disable reviewer', 'review-pref': 'Review preference', 'save-instructions': 'Save preferences',
};

export const PREF_TARGET_META = Object.freeze({
    'current-session': Object.freeze({ label: 'This session', short: null, icon: 'nodes', tone: 'muted' }),
    'new-session': Object.freeze({ label: 'New session', short: 'New session', icon: 'nodes', tone: 'accent' }),
    coordinator: Object.freeze({ label: 'Coordinator', short: 'Coordinator', icon: 'nodes', tone: 'accent' }),
});

export const PREF_SUBAGENT_META = Object.freeze({
    auto: Object.freeze({ label: 'Auto subagents', short: 'Auto subagents', icon: 'sparkle', tone: 'muted' }),
    use: Object.freeze({ label: 'Always subagents', short: 'Always subagents', icon: 'sparkle', tone: 'accent' }),
    none: Object.freeze({ label: 'No subagents', short: 'No subagents', icon: 'dash-circle', tone: 'muted' }),
});

export const PREF_GROUPS = Object.freeze([
    Object.freeze({ id: 'functional', label: 'Core functional', keys: Object.freeze(['functional', 'standards', 'readiness']) }),
    Object.freeze({ id: 'non-functional', label: 'Opt-in non-functional', keys: Object.freeze(['security', 'rai', 'sssc', 'performance', 'privacy', 'accessibility']) }),
]);

const ATTENTION = new Set(['blocked', 'unavailable', 'skipped', 'stale']);
const RETAINED = new Set(['proposed', 'accepted', 'disputed', 'deferred']);

export function fileLabel(file) {
    if (file.status === 'R' || file.status === 'C') return `${file.oldPath} -> ${file.newPath}`;
    return `${file.newPath ?? file.oldPath}${file.status === 'D' ? ' (deleted)' : ''}`;
}

export function splitPath(value) {
    const text = String(value ?? '');
    const at = text.lastIndexOf('/');
    return at < 0 ? { dir: '', name: text } : { dir: text.slice(0, at + 1), name: text.slice(at + 1) };
}

export function fileStatus(file) {
    return FILE_STATUS[file.status] ?? { label: file.status, icon: 'info', tone: 'muted' };
}

export function fileStats(file) {
    let additions = 0;
    let deletions = 0;
    for (const hunk of file.hunks ?? []) {
        additions += hunk.newLines?.length ?? 0;
        deletions += hunk.oldLines?.length ?? 0;
    }
    return { additions, deletions };
}

/** Derives the stage rail from recorded state only; nothing infers where the agent is. */
export function stages(view) {
    const required = (view.workItems ?? []).filter((item) => item.required);
    const nonFunctionalSet = new Set(REVIEWERS.filter((entry) => entry.group === 'non-functional').map((entry) => entry.perspective));
    const functionalWork = required.filter((item) => !nonFunctionalSet.has(item.perspective));
    const nonFunctionalWork = required.filter((item) => nonFunctionalSet.has(item.perspective));
    const functionalDone = functionalWork.length > 0 && functionalWork.every((item) => item.status === 'completed');
    const pendingNfRequests = (view.feedback?.items ?? []).some((item) => item.kind === 'add-reviewer'
        && nonFunctionalSet.has(item.target?.id) && item.target?.snapshotId === view.snapshotId && ['queued', 'sent'].includes(item.status));
    const openNfWork = nonFunctionalWork.some((item) => ['pending', 'in_progress'].includes(item.status));
    const proposed = view.findings.filter((finding) => finding.disposition === 'proposed').length;
    let review = 'upcoming';
    if (required.some((item) => ATTENTION.has(item.status))) review = 'blocked';
    else if (functionalDone && (openNfWork || pendingNfRequests)) review = 'repeating';
    else if (required.length && required.every((item) => item.status === 'completed') && proposed === 0) review = 'done';
    else if (required.length || view.findings.length) review = 'active';
    let outcome = 'upcoming';
    if (view.outcome && !view.stale) outcome = 'done';
    else if (view.status === 'incomplete') outcome = 'blocked';
    const reviewed = view.areas.filter((area) => area.status === 'reviewed').length;
    const checking = proposed ? `, ${proposed} being checked` : '';
    const detail = review === 'repeating'
        ? `${reviewed} of ${view.areas.length} areas reviewed — updating for requested non-functional review`
        : view.areas.length ? `${reviewed} of ${view.areas.length} areas reviewed${checking}` : 'Not scheduled';
    return [
        { id: 'capture', label: 'Capture', icon: 'file', status: view.stale ? 'blocked' : 'done', detail: `${view.files.length} ${view.files.length === 1 ? 'file' : 'files'}` },
        { id: 'review', label: 'Review', icon: 'code', status: review, detail },
        { id: 'outcome', label: 'Outcome', icon: 'flag', status: outcome, detail: (OUTCOME[view.stale ? 'none' : view.outcome ?? 'none'] ?? OUTCOME.none).label },
    ];
}

/**
 * The board's lanes, in order. In progress also holds areas whose required work is blocked,
 * unavailable, skipped, or stale; those cards carry a marker instead of a lane of their own.
 */
export const LANES = Object.freeze([
    Object.freeze({ id: 'pending', title: 'Needs review', icon: 'circle', tone: 'muted', statuses: Object.freeze(['pending']) }),
    Object.freeze({ id: 'active', title: 'In progress', icon: 'active', tone: 'accent', statuses: Object.freeze(['in_progress', 'blocked', 'unavailable', 'skipped', 'stale']) }),
    Object.freeze({ id: 'reviewed', title: 'Reviewed', icon: 'check-circle', tone: 'success', statuses: Object.freeze(['reviewed']) }),
]);

/** True for an area whose required work cannot finish as recorded. */
export function needsAttention(area) {
    return ATTENTION.has(area.status);
}

/**
 * Each lane with its areas in review order, the one card it shows, and how many hidden cards
 * need attention. Needs review shows the next area; In progress shows the area the agent points
 * into, else the first that needs attention, else the first; Reviewed shows the selected area,
 * else the last.
 *
 * @param {{ areas: any[] }} view
 * @param {{ agentAreaId?: string | null, selectedAreaId?: string | null }} [options]
 */
export function boardLanes(view, { agentAreaId = null, selectedAreaId = null } = {}) {
    return LANES.map((lane) => {
        const areas = view.areas.filter((area) => lane.statuses.includes(area.status));
        let card = null;
        if (lane.id === 'pending') card = areas[0] ?? null;
        else if (lane.id === 'active') card = areas.find((area) => area.id === agentAreaId) ?? areas.find(needsAttention) ?? areas[0] ?? null;
        else card = areas.find((area) => area.id === selectedAreaId) ?? areas.at(-1) ?? null;
        const hidden = areas.filter((area) => area !== card && needsAttention(area)).length;
        return { ...lane, areas, card, hidden };
    });
}

/**
 * Findings grouped for the Review stage: one group per severity holding retained findings,
 * then Set aside for rejected ones. Critical and High start open. Each group keeps ID order, so a
 * finding stays put while the agent checks it.
 */
export function findingGroups(findings) {
    const byId = (left, right) => String(left.id).localeCompare(String(right.id));
    const groups = Object.keys(SEVERITY).map((severity) => ({
        id: severity.toLowerCase(), label: severity, severity, open: ['Critical', 'High'].includes(severity),
        findings: findings.filter((finding) => finding.disposition !== 'rejected' && finding.severity === severity).sort(byId),
    }));
    groups.push({ id: 'set-aside', label: 'Set aside', severity: null, open: false, findings: findings.filter((finding) => finding.disposition === 'rejected').sort(bySeverity) });
    return groups.filter((group) => group.findings.length);
}

/** Required work per perspective: areas checked, areas in progress, and areas that need attention. */
export function perspectiveProgress(view) {
    const required = (view.workItems ?? []).filter((item) => item.required);
    return [...new Set(required.map((item) => item.perspective))].map((perspective) => {
        const items = required.filter((item) => item.perspective === perspective);
        const areaIds = [...new Set(items.flatMap((item) => item.areaIds))];
        const state = (areaId) => {
            const covering = items.filter((item) => item.areaIds.includes(areaId));
            if (covering.some((item) => ATTENTION.has(item.status))) return 'attention';
            if (covering.every((item) => item.status === 'completed')) return 'done';
            return covering.some((item) => item.status !== 'pending') ? 'active' : 'pending';
        };
        const states = areaIds.map(state);
        return {
            perspective, total: areaIds.length,
            done: states.filter((value) => value === 'done').length,
            active: states.filter((value) => value === 'active').length,
            attention: states.filter((value) => value === 'attention').length,
        };
    });
}

/**
 * Findings the reader has not been shown yet, against the IDs already shown, with a severity
 * summary such as "1 Critical, 2 High" for the button that reveals them. `fresh` lists the held IDs
 * that were not held before, so an arrival is announced once even after the reader revealed
 * another finding.
 *
 * @param {any[]} findings
 * @param {Set<string>} shown
 * @param {Set<string>} [before] IDs held at the previous check; every held ID is fresh without it
 */
export function arrivals(findings, shown, before = new Set()) {
    const held = findings.filter((finding) => !shown.has(finding.id));
    const serious = ['Critical', 'High'].map((severity) => [severity, held.filter((finding) => finding.severity === severity && finding.disposition !== 'rejected').length])
        .filter(([, count]) => count).map(([severity, count]) => `${count} ${severity}`);
    const ids = held.map((finding) => finding.id);
    return { ids, count: held.length, summary: serious.join(', '), fresh: ids.filter((id) => !before.has(id)) };
}

/**
 * Which narrowing would hide any of the given findings: the reason lens, the area scope, the vector
 * filter, or a combination. Revealing findings clears only the narrowing that hides them.
 *
 * @param {{ findings: any[], areas: any[], files: any[], workItems?: any[], reasons?: any[] }} view
 * @param {string[]} ids
 * @param {{ reasonId?: string | null, areaId?: string | null, vector?: string | null }} [narrowing]
 * @returns {{ reason: boolean, area: boolean, vector: boolean }}
 */
export function hidingNarrowing(view, ids, { reasonId = null, areaId = null, vector = null } = {}) {
    const hides = (options) => {
        const kept = new Set(findingsFor(view, options).map((finding) => finding.id));
        return ids.some((id) => !kept.has(id));
    };
    return {
        reason: Boolean(reasonId) && hides({ reasonId }),
        area: Boolean(areaId) && hides({ areaId }),
        vector: Boolean(vector) && hides({ vector }),
    };
}

/**
 * What each reason explains, mirroring the report: a hunk belongs to the reason that claims it,
 * else to the reason that claims its file; a file without hunks counts by file. `byFile` lists each
 * file's reasons in first-hunk order with their hunk counts, using `null` for unexplained hunks.
 */
export function reasonCoverage(view) {
    const claimedHunk = new Map();
    const claimedFile = new Map();
    for (const reason of view.reasons ?? []) {
        for (const fileId of reason.fileIds) claimedFile.set(fileId, reason.id);
        for (const hunkId of reason.hunkIds) claimedHunk.set(hunkId, reason.id);
    }
    const totals = new Map((view.reasons ?? []).map((reason) => [reason.id, { files: new Set(), hunks: 0 }]));
    const byFile = {};
    const byHunk = {};
    const open = { files: [], hunks: 0 };
    for (const file of view.files) {
        const segments = new Map();
        if (!file.hunks.length) {
            const reasonId = claimedFile.get(file.id) ?? null;
            segments.set(reasonId, 0);
            if (reasonId) totals.get(reasonId).files.add(file.id);
            else open.files.push(file.id);
        }
        for (const hunk of file.hunks) {
            const reasonId = claimedHunk.get(hunk.id) ?? claimedFile.get(file.id) ?? null;
            byHunk[hunk.id] = reasonId;
            segments.set(reasonId, (segments.get(reasonId) ?? 0) + 1);
            if (reasonId) {
                totals.get(reasonId).files.add(file.id);
                totals.get(reasonId).hunks += 1;
            } else open.hunks += 1;
        }
        if (file.hunks.length && segments.has(null)) open.files.push(file.id);
        byFile[file.id] = [...segments].map(([reasonId, hunks]) => ({ reasonId, hunks }));
    }
    return {
        reasons: (view.reasons ?? []).map((reason) => ({ id: reason.id, files: totals.get(reason.id).files.size, hunks: totals.get(reason.id).hunks })),
        unexplained: { files: open.files.length, hunks: open.hunks, fileIds: open.files },
        byFile, byHunk,
    };
}

/** The reason selection that stands for changes no reason explains. */
export const NOT_EXPLAINED = 'not-explained';

/**
 * Files a reason explains in whole or in part, in snapshot order. `NOT_EXPLAINED` gives the files
 * with any change no reason explains.
 *
 * @param {any} view
 * @param {string} reasonId
 * @param {ReturnType<typeof reasonCoverage>} [coverage]
 * @returns {string[]}
 */
export function reasonFiles(view, reasonId, coverage = reasonCoverage(view)) {
    const want = reasonId === NOT_EXPLAINED ? null : reasonId;
    return view.files.filter((file) => (coverage.byFile[file.id] ?? []).some((segment) => segment.reasonId === want)).map((file) => file.id);
}

/**
 * Findings narrowed to a reason, an area, or a vector. A line anchor belongs to its hunk's reason;
 * a file anchor belongs to every reason that explains part of the file. Metadata anchors match neither.
 * `NOT_EXPLAINED` narrows to findings on changes no reason explains.
 *
 * @param {any} view
 * @param {{ reasonId?: string | null, areaId?: string | null, vector?: string | null }} filter
 */
export function findingsFor(view, { reasonId = null, areaId = null, vector = null } = {}) {
    if (!reasonId && !areaId && !vector) return view.findings;
    const area = areaId ? view.areas.find((entry) => entry.id === areaId) : null;
    const coverage = reasonId ? reasonCoverage(view) : null;
    const want = reasonId === NOT_EXPLAINED ? null : reasonId;
    const matchesReason = (anchor) => {
        if (!anchor.fileId) return false;
        if (anchor.hunkId) return coverage.byHunk[anchor.hunkId] === want;
        return (coverage.byFile[anchor.fileId] ?? []).some((segment) => segment.reasonId === want);
    };
    return view.findings.filter((finding) =>
        (!vector || findingVectors(view, finding).includes(vector))
        && (!reasonId && !areaId || finding.anchors.some((anchor) =>
            (!area || area.fileIds.includes(anchor.fileId)) && (!reasonId || matchesReason(anchor)))));
}

/** @type {[string, RegExp][]} */
const COMMENT_VECTOR_PATTERNS = [
    ['security', /\b(xss|csrf|sqli|injection|cve-\d+|auth(?:entication|orization)|privilege escalation|secret|credential|exploit|vulnerability)\b/i],
    ['sssc', /\b(supply[- ]chain|\bsssc\b|sbom|slsa|sigstore|cosign|sha[- ]?pin|lockfile|provenance|checksum)\b/i],
    ['rai', /\b(responsible ai|\brai\b|prompt injection|hallucination|guardrail|content[- ]safety|model output|human oversight)\b/i],
    ['privacy', /\b(privacy|\bpii\b|personal data|gdpr|ccpa|consent|data retention|minimization)\b/i],
    ['performance', /\b(latency|throughput|n\+1|memory leak|blocking i\/o|\bslo\b|p95|p99|quadratic)\b/i],
];

/** Canonical vector pills for a finding, derived from explicit `finding.vector` and its source work items. */
export function findingVectors(view, finding) {
    const vectors = [];
    if (finding?.vector && VECTOR[finding.vector]) vectors.push(finding.vector);
    for (const source of finding?.sources ?? []) {
        const perspective = perspectiveOf(view, source);
        const mapped = REVIEWERS.find((entry) => entry.perspective === perspective)?.vector ?? null;
        if (mapped && !vectors.includes(mapped)) vectors.push(mapped);
    }
    return vectors.length ? vectors : ['functional'];
}

/** Canonical vector pill for a discussion comment, using recorded `comment.vector` first and falling back deterministically. */
export function commentVector(view, comment) {
    if (comment?.vector && VECTOR[comment.vector]) return comment.vector;
    if (comment?.replyTo) {
        const parent = (view?.discussion?.items ?? []).find((entry) => entry.id === comment.replyTo);
        if (parent?.vector && VECTOR[parent.vector]) return parent.vector;
    }
    const body = String(comment?.body ?? '');
    for (const [vector, pattern] of COMMENT_VECTOR_PATTERNS) {
        if (pattern.test(body)) return vector;
    }
    return 'functional';
}

/** Canonical vector pill for a user feedback item based on its target. */
export function feedbackVector(view, item) {
    if (item?.target?.kind === 'perspective') return REVIEWERS.find((entry) => entry.perspective === item.target.id)?.vector ?? 'functional';
    if (item?.target?.kind === 'finding') {
        const finding = (view?.findings ?? []).find((entry) => entry.id === item.target.id);
        return finding ? findingVectors(view, finding)[0] : 'functional';
    }
    if (item?.target?.kind === 'comment') {
        const comment = (view?.discussion?.items ?? []).find((entry) => entry.id === item.target.id);
        return comment ? commentVector(view, comment) : 'functional';
    }
    return 'functional';
}

/** Non-zero counts per vector in canonical `VECTORS` order for findings or comments. */
export function vectorCounts(view, items, kind = 'finding') {
    return VECTORS.map((vector) => [
        vector,
        items.filter((item) => kind === 'comment' ? commentVector(view, item) === vector : findingVectors(view, item).includes(vector)).length,
    ]).filter(([, value]) => value > 0);
}

/**
 * Status of every opt-in non-functional vector for a specific area (`areaId`) or across all areas (`null`),
 * so the user can request e.g. `security` on one area and `sssc` + `rai` on another area.
 */
export function areaNonFunctional(view, areaId = null) {
    const work = (view.workItems ?? []).filter((item) => item.status !== 'stale');
    const allAreas = (view.areas ?? []).map((area) => area.id);
    const openRequests = (view.feedback?.items ?? []).filter((item) => item.kind === 'add-reviewer'
        && item.target.kind === 'perspective' && item.target.snapshotId === view.snapshotId && ['draft', 'queued', 'sent'].includes(item.status));
    return REVIEWERS.filter((entry) => entry.group === 'non-functional').map((entry) => {
        const items = work.filter((item) => item.perspective === entry.perspective);
        const runningAreaIds = [...new Set(items.flatMap((item) => item.areaIds))];
        const uncoveredAreaIds = allAreas.filter((id) => !runningAreaIds.includes(id));
        const mine = openRequests.filter((item) => item.target.id === entry.perspective);
        if (areaId) {
            const areaWork = items.find((item) => item.areaIds.includes(areaId)) ?? null;
            const request = mine.find((item) => item.areaIds?.includes(areaId)) ?? mine.find((item) => !item.areaIds?.length) ?? null;
            const availability = areaWork ? 'running' : request ? { draft: 'drafted', queued: 'queued', sent: 'sent' }[request.status] : 'available';
            return { ...entry, areaId, work: areaWork, request, runningAreaIds, uncoveredAreaIds, availability };
        }
        const fullyCovered = allAreas.length > 0 ? uncoveredAreaIds.length === 0 : items.length > 0;
        const request = mine.find((item) => !item.areaIds?.length)
            ?? (uncoveredAreaIds.length > 0 && uncoveredAreaIds.every((id) => mine.some((item) => item.areaIds?.includes(id))) ? mine[0] : null);
        const availability = fullyCovered ? 'running' : request ? { draft: 'drafted', queued: 'queued', sent: 'sent' }[request.status] : 'available';
        return { ...entry, areaId: null, work: null, request, requests: mine, runningAreaIds, uncoveredAreaIds, availability };
    });
}

export function isRetained(finding) {
    return RETAINED.has(finding.disposition);
}

export function isMarked(feedback, field, target) {
    return (feedback?.[field] ?? []).some((entry) => entry.kind === target.kind && entry.id === target.id && entry.snapshotId === target.snapshotId);
}

/** Retained Critical and High findings you have not marked seen, highest severity first. */
export function needsYou(view) {
    return view.findings
        .filter((finding) => isRetained(finding) && ['Critical', 'High'].includes(finding.severity)
            && !isMarked(view.feedback, 'seen', { kind: 'finding', id: finding.id, snapshotId: view.snapshotId }))
        .sort(bySeverity)
        .map((finding) => ({ kind: 'finding', id: finding.id, stage: 'review', label: finding.claim, severity: finding.severity }));
}

export function bySeverity(left, right) {
    return (SEVERITY[left.severity]?.rank ?? 9) - (SEVERITY[right.severity]?.rank ?? 9) || String(left.id).localeCompare(String(right.id));
}

export function feedbackState(item) {
    if (item.status === 'draft') return { label: 'Draft', icon: 'pencil', tone: 'muted' };
    if (item.status === 'queued') return { label: 'Not sent', icon: 'inbox', tone: 'accent' };
    if (item.status === 'interpreted') return { label: 'Read back', icon: 'check', tone: 'success' };
    if (item.status === 'dismissed') return { label: 'Dismissed', icon: 'x', tone: 'muted' };
    if (item.delivery?.status === 'failed') return { label: 'Not delivered', icon: 'alert', tone: 'danger' };
    if (item.delivery?.status === 'collected') return { label: 'The agent has it', icon: 'sparkle', tone: 'agent' };
    return { label: 'Sent', icon: 'send', tone: 'accent' };
}

/**
 * True when a feedback target still names something in this review. A target on an earlier
 * snapshot, or on a reason, finding, or area the agent has since removed, is gone.
 */
export function targetPresent(view, target) {
    if (target.snapshotId !== view.snapshotId) return false;
    const present = {
        review: () => target.id === view.reviewId,
        area: () => view.areas.some((area) => area.id === target.id),
        reason: () => (view.reasons ?? []).some((reason) => reason.id === target.id),
        file: () => view.files.some((file) => file.id === target.id),
        hunk: () => view.files.some((file) => file.hunks.some((hunk) => hunk.id === target.id)),
        finding: () => view.findings.some((finding) => finding.id === target.id),
        comment: () => view.discussion.items.some((comment) => comment.id === target.id),
        perspective: () => REVIEWERS.some((entry) => entry.perspective === target.id),
    }[target.kind];
    return Boolean(present?.());
}

/** How a reviewer's work stands, as an icon, a word, and a tone. */
export const REVIEWER_STATUS = {
    pending: { label: 'Not started', icon: 'circle', tone: 'muted' },
    active: { label: 'In progress', icon: 'active', tone: 'accent' },
    done: { label: 'Done', icon: 'check-circle', tone: 'success' },
    'not-applicable': { label: 'Not applicable', icon: 'dash-circle', tone: 'muted' },
    attention: { label: 'Needs attention', icon: 'alert', tone: 'danger' },
};

/** Where a reviewer that is not running stands: requested, suggested, ruled out, or simply available. */
export const AVAILABILITY = {
    drafted: { label: 'Request drafted', icon: 'pencil', tone: 'muted' },
    queued: { label: 'Requested, not sent', icon: 'inbox', tone: 'accent' },
    sent: { label: 'The agent has the request', icon: 'sparkle', tone: 'agent' },
    suggested: { label: 'Suggested', icon: 'bulb', tone: 'attention' },
    'not-needed': { label: 'Not needed', icon: 'dash-circle', tone: 'muted' },
    available: { label: 'Not added', icon: 'plus', tone: 'muted' },
};

/**
 * The review as five ordered steps, each naming the tasks that act in it, from recorded state only.
 * Functional review runs by default; non-functional vectors remain strictly opt-in until requested
 * (per area or across all areas). With `shown`, findings the reader has not been shown yet stay out
 * of every count.
 *
 * @param {any} view
 * @param {Set<string> | null} [shown]
 */
export function reviewFlow(view, shown = null) {
    const work = (view.workItems ?? []).filter((item) => item.status !== 'stale');
    const allAreaIds = (view.areas ?? []).map((area) => area.id);
    const findings = view.findings.filter((finding) => !shown || shown.has(finding.id));
    const decisions = new Map((view.reviewers ?? []).map((entry) => [entry.perspective, entry]));
    const requests = (view.feedback?.items ?? []).filter((item) => item.kind === 'add-reviewer' && item.target.kind === 'perspective');
    const reviewers = REVIEWERS.map((entry) => {
        const items = work.filter((item) => item.perspective === entry.perspective);
        const decision = decisions.get(entry.perspective) ?? null;
        const mine = requests.filter((item) => item.target.id === entry.perspective);
        const openRequests = mine.filter((item) => item.target.snapshotId === view.snapshotId && ['draft', 'queued', 'sent'].includes(item.status));
        const base = { ...entry, decision: decision?.decision ?? null, reason: decision?.reason ?? null, openRequests };
        if (!items.length) {
            const request = openRequests[0] ?? null;
            const availability = request ? { draft: 'drafted', queued: 'queued', sent: 'sent' }[request.status] : decision?.decision === 'suggested' ? 'suggested' : decision?.decision === 'not-needed' ? 'not-needed' : 'available';
            return { ...base, scheduled: false, availability, request, coveredAreaIds: [], uncoveredAreaIds: allAreaIds };
        }
        const areaIds = [...new Set(items.flatMap((item) => item.areaIds))];
        const uncoveredAreaIds = allAreaIds.filter((id) => !areaIds.includes(id));
        const areaState = (areaId) => {
            const covering = items.filter((item) => item.areaIds.includes(areaId));
            if (covering.some((item) => ATTENTION.has(item.status))) return 'attention';
            if (covering.every((item) => item.status === 'completed')) return 'done';
            return covering.some((item) => item.status !== 'pending') ? 'active' : 'pending';
        };
        const states = areaIds.map(areaState);
        let status = 'pending';
        if (states.includes('attention')) status = 'attention';
        else if (states.every((value) => value === 'done')) status = items.every((item) => item.coverage?.notApplicable) ? 'not-applicable' : 'done';
        else if (states.some((value) => value !== 'pending')) status = 'active';
        const ids = new Set(items.map((item) => item.id));
        const found = findings.filter((finding) => isRetained(finding) && finding.sources?.some((source) => ids.has(source)));
        const added = decision ? decision.decision !== 'selected' : false;
        const requested = mine.some((item) => ['sent', 'interpreted'].includes(item.status) || item.dismissedFrom === 'interpreted');
        return {
            ...base, scheduled: true, status, areas: { done: states.filter((value) => value === 'done').length, total: areaIds.length },
            coveredAreaIds: areaIds, uncoveredAreaIds,
            findings: found.length, added: requested ? 'request' : added ? 'later' : null,
        };
    });
    const required = work.filter((item) => item.required);
    const context = work.filter((item) => item.perspective === 'context');
    const investigations = work.filter((item) => item.perspective === 'investigation');
    const open = (items) => items.some((item) => ['pending', 'in_progress'].includes(item.status));
    const proposed = findings.filter((finding) => finding.disposition === 'proposed').length;
    const kept = findings.filter((finding) => finding.disposition !== 'proposed' && isRetained(finding)).length;
    const setAside = findings.filter((finding) => finding.disposition === 'rejected').length;
    const hunks = view.files.reduce((sum, file) => sum + file.hunks.length, 0);
    const comments = view.discussion?.items?.length ?? 0;
    const scheduled = reviewers.filter((entry) => entry.scheduled);
    const nonFunctionalScheduled = scheduled.filter((entry) => entry.group === 'non-functional').length;

    let review = 'upcoming';
    if (required.some((item) => ATTENTION.has(item.status))) review = 'blocked';
    else if (required.length && required.every((item) => item.status === 'completed')) review = 'done';
    else if (required.length) review = 'active';
    let check = 'upcoming';
    if (proposed || open(investigations)) check = 'active';
    else if (review === 'done') check = 'done';
    else if (findings.length) check = 'active';
    let report = 'upcoming';
    if (view.status === 'incomplete') report = 'blocked';
    else if (view.outcome && !view.stale) report = view.artifacts?.report ? 'done' : 'active';
    const compared = [['acceptanceCriteria', 'acceptance criteria'], ['businessAlignment', 'business alignment'], ['securityPlanDrift', 'security plan drift']]
        .filter(([key]) => view.context?.[key]).map(([, label]) => label);
    const comparedWords = compared.length > 1 ? `${compared.slice(0, -1).join(', ')} and ${compared.at(-1)}` : compared[0];
    const count = (value, noun) => `${value} ${noun}${value === 1 ? '' : 's'}`;
    const steps = [
        {
            id: 'capture', label: 'Capture', status: view.stale ? 'blocked' : 'done',
            summary: `${count(view.files.length, 'file')}, ${count(hunks, 'hunk')}${comments ? `, ${count(comments, 'pull request comment')}` : ''}`,
            agents: [{ label: 'Code Review', role: 'Captures the change once, read-only' }],
        },
        {
            id: 'understand', label: 'Understand', status: !view.areas.length ? 'upcoming' : open(context) ? 'active' : 'done',
            summary: [count(view.areas.length, 'area'), count(view.reasons?.length ?? 0, 'reason'), view.changeMap ? 'a change map' : null].filter(Boolean).join(', '),
            agents: [
                { label: 'Code Review', role: 'Groups files into areas and records why they changed' },
                ...(context.length ? [{ label: 'General-purpose task (context)', role: `Area overviews and explanations, ${count(context.length, 'task')}`, status: open(context) ? 'active' : 'done' }] : []),
            ],
        },
        {
            id: 'review', label: 'Review', status: review,
            summary: scheduled.length
                ? `${count(scheduled.length, 'reviewer')} running (${nonFunctionalScheduled ? `${count(nonFunctionalScheduled, 'opt-in non-functional vector')}` : 'functional only'})`
                : 'Functional review prioritized by default; non-functional vectors are opt-in',
            reviewers,
        },
        {
            id: 'check', label: 'Check', status: check,
            summary: findings.length ? `${count(findings.length, 'finding')}: ${kept} kept, ${setAside} set aside${proposed ? `, ${proposed} being checked` : ''}` : 'No findings yet',
            agents: [
                { label: 'Code Review', role: compared.length ? `Checks every claim, then compares ${comparedWords}` : 'Checks every claim before it counts' },
                ...(investigations.length ? [{ label: 'General-purpose task (investigation)', role: `Bounded walkbacks, ${count(investigations.length, 'task')}`, status: open(investigations) ? 'active' : 'done' }] : []),
            ],
        },
        {
            id: 'report', label: 'Report', status: report,
            summary: view.outcome && !view.stale ? `${(OUTCOME[view.outcome] ?? OUTCOME.none).label}${view.artifacts?.report ? ', report saved' : ', report not saved yet'}` : 'Waits for every reviewer and check',
            agents: [{ label: 'Code Review', role: 'Writes the report you edit and approve' }],
        },
    ];
    return { steps, reviewers };
}

export function targetSummary(view) {
    const target = view.target ?? {};
    const title = view.metadata?.fields?.find((field) => field.name === 'title')?.value;
    const provider = target.provider ? `${target.provider.repository}#${target.provider.id}` : null;
    let fallback = TARGET_KIND[target.kind] ?? 'Code review';
    if (target.kind === 'commit' && target.head) fallback = `Commit ${target.head.slice(0, 7)}`;
    else if (target.kind === 'local' && target.localMode) fallback = `Local changes (${target.localMode})`;
    else if (target.kind === 'pr' && provider) fallback = `Pull request ${provider}`;
    return { title: title || fallback, kind: TARGET_KIND[target.kind] ?? target.kind ?? 'Review', provider, base: target.base ?? null, head: target.head ?? null };
}

export function anchorLabel(view, anchor) {
    if (anchor.side === 'metadata' || anchor.field) return `${anchor.field} (PR details)`;
    const file = view.files.find((entry) => entry.id === anchor.fileId);
    const name = file ? splitPath(file.newPath ?? file.oldPath).name : anchor.fileId;
    if (anchor.startLine === null || anchor.startLine === undefined) return name;
    return `${name}:${anchor.startLine}${anchor.endLine && anchor.endLine !== anchor.startLine ? `-${anchor.endLine}` : ''}`;
}

export function perspectiveOf(view, workId) {
    return (view.workItems ?? []).find((item) => item.id === workId)?.perspective ?? null;
}

export function matches(query, ...values) {
    const needle = String(query ?? '').trim().toLowerCase();
    return !needle || values.some((value) => String(value ?? '').toLowerCase().includes(needle));
}

/** Plain label text for compact lists: Markdown-style links keep only their words. */
export function plainText(value) {
    return String(value ?? '').replace(/\[([^\]\n]+)\]\(([^)\s]+)\)/g, '$1');
}

/** Findings and comments anchored to one hunk, for the diff margin. */
/**
 * Findings and comments beside one hunk. With `shown`, findings the reader has not been shown yet
 * stay out, so an arrival never adds a note or a margin column to the diff being read.
 *
 * @param {Set<string> | null} [shown] IDs of findings already shown; null keeps every finding
 */
export function hunkAnnotations(view, file, hunk, shown = null) {
    const findings = view.findings.filter((finding) => (!shown || shown.has(finding.id)) && finding.anchors.some((anchor) => anchor.hunkId === hunk.id));
    const comments = view.discussion.items.filter((comment) => {
        if (comment.outdated || !comment.commit || comment.commit !== view.target.head || comment.line === null) return false;
        if (comment.path !== file.newPath && comment.path !== file.oldPath) return false;
        const side = comment.side;
        return ['old', 'new'].includes(side) && comment.line >= hunk[`${side}Start`] && comment.line < hunk[`${side}Start`] + hunk[`${side}Count`];
    });
    return { findings: findings.sort(bySeverity), comments };
}

/** Findings and comments on one file; `shown` leaves out findings the reader has not been shown yet. */
export function fileAnnotations(view, file, shown = null) {
    return {
        findings: view.findings.filter((finding) => (!shown || shown.has(finding.id)) && finding.anchors.some((anchor) => anchor.fileId === file.id)),
        comments: view.discussion.items.filter((comment) => comment.path && (comment.path === file.newPath || comment.path === file.oldPath)),
    };
}

export function resolveFocus(view, target) {
    const selected = { areaId: null, fileId: null, hunkId: null, findingId: null, commentId: null, metadataField: null, mapped: true, stale: false };
    if (target && target.snapshotId !== view.snapshotId) {
        selected.stale = true;
        selected.mapped = false;
        return selected;
    }
    const kind = target?.kind ?? 'review';
    const key = target?.id;
    if (kind === 'review') {
        selected.areaId = view.areas[0]?.id ?? null;
        selected.fileId = view.areas[0]?.fileIds[0] ?? view.files[0]?.id ?? null;
    } else if (kind === 'area') {
        const area = view.areas.find((entry) => entry.id === key);
        selected.areaId = area?.id ?? null;
        selected.fileId = area?.fileIds[0] ?? null;
    } else if (kind === 'reason') {
        selected.fileId = (view.reasons ?? []).some((reason) => reason.id === key) ? reasonFiles(view, key)[0] ?? null : null;
        selected.mapped = Boolean(selected.fileId);
    } else if (kind === 'file') selected.fileId = view.files.find((entry) => entry.id === key)?.id ?? null;
    else if (kind === 'perspective') {
        const work = (view.workItems ?? []).find((item) => item.perspective === key && item.status !== 'stale');
        selected.areaId = work?.areaIds[0] ?? view.areas[0]?.id ?? null;
        selected.fileId = view.areas.find((area) => area.id === selected.areaId)?.fileIds[0] ?? null;
    } else if (kind === 'hunk') {
        selected.fileId = view.files.find((file) => file.hunks.some((hunk) => hunk.id === key))?.id ?? null;
        selected.hunkId = selected.fileId ? key : null;
    } else if (kind === 'finding') {
        const finding = view.findings.find((entry) => entry.id === key);
        selected.findingId = finding?.id ?? null;
        const anchor = finding?.anchors[0];
        selected.fileId = anchor?.fileId ?? null;
        selected.hunkId = anchor?.hunkId ?? null;
        selected.metadataField = anchor?.field ?? null;
    } else if (kind === 'comment') {
        const comment = view.discussion.items.find((entry) => entry.id === key);
        selected.commentId = comment?.id ?? null;
        const current = comment && !comment.outdated && comment.commit && comment.commit === view.target.head;
        const file = current ? view.files.find((entry) => entry.newPath === comment.path || entry.oldPath === comment.path) : null;
        const hunk = file?.hunks.find((entry) => comment.line !== null && ['old', 'new'].includes(comment.side) &&
            comment.line >= entry[`${comment.side}Start`] && comment.line < entry[`${comment.side}Start`] + entry[`${comment.side}Count`]);
        selected.fileId = file?.id ?? null;
        selected.hunkId = hunk?.id ?? null;
        selected.mapped = Boolean(hunk);
    }
    if (!selected.areaId && selected.fileId) selected.areaId = view.areas.find((area) => area.fileIds.includes(selected.fileId))?.id ?? null;
    return selected;
}

/** The stage a focus target belongs to, so an agent focus request opens the right view. Every focus target lives in Review. */
export function stageFor() {
    return 'review';
}

export function safeWebUrl(value) {
    try {
        const url = new URL(value);
        return ['http:', 'https:'].includes(url.protocol) && !url.username && !url.password ? url.href : null;
    } catch {
        return null;
    }
}

/** Alphanumeric filter for Model combobox suggestions; empty query returns the full sorted list. */
export function filterModels(models, query) {
    const list = Array.isArray(models) ? models : [];
    const needle = String(query ?? '').trim().toLowerCase();
    if (!needle) return list;
    return list.filter((model) => model.toLowerCase().includes(needle));
}

/**
 * Circle status icon vocabulary for a perspective in the Review preferences pill strip:
 * - dotted circle: opt-in vector not scheduled/requested (or disabled)
 * - solid circle: scheduled (pending) or requested
 * - active dot: running
 * - green check: completed on all scheduled areas
 * - green circle-with-slash: completed earlier on some areas, expanding/updating with newly requested areas
 * - alert: blocked/stale/unavailable
 */
export function vectorCircleStatus(view, perspective) {
    const entry = REVIEWERS.find((item) => item.perspective === perspective);
    const work = (view.workItems ?? []).filter((item) => item.perspective === perspective && item.status !== 'stale');
    const feedbackItems = (view.feedback?.items ?? []).filter((item) => item.target?.kind === 'perspective'
        && item.target?.id === perspective && item.target?.snapshotId === view.snapshotId && ['queued', 'sent'].includes(item.status));
    const pendingAdd = feedbackItems.find((item) => item.kind === 'add-reviewer') ?? null;
    const pendingDisable = feedbackItems.find((item) => item.kind === 'disable-reviewer') ?? null;
    if (work.some((item) => ATTENTION.has(item.status))) return { icon: 'alert', tone: 'danger', label: 'Needs attention', tip: 'Blocked or stale work' };
    const completed = work.filter((item) => item.status === 'completed');
    const open = work.filter((item) => ['pending', 'in_progress'].includes(item.status));
    if (completed.length && (open.length || pendingAdd)) {
        return { icon: 'check-slash', tone: 'success', label: 'Updating', tip: 'Completed earlier — expanding to newly requested areas' };
    }
    if (work.length && completed.length === work.length) {
        return { icon: 'check-circle', tone: 'success', label: 'Completed', tip: 'Completed on scheduled areas' };
    }
    if (work.some((item) => item.status === 'in_progress')) {
        return { icon: 'active', tone: 'accent', label: 'In progress', tip: 'Running now' };
    }
    if (work.length || pendingAdd) {
        return { icon: 'circle', tone: 'muted', label: pendingAdd ? 'Requested' : 'Scheduled', tip: pendingAdd ? 'Requested — queued for the agent' : 'Scheduled, not started yet' };
    }
    if (pendingDisable) {
        return { icon: 'dash-circle', tone: 'muted', label: 'Disabled', tip: 'Disabled for this review' };
    }
    return {
        icon: entry?.group === 'non-functional' ? 'dash-circle' : 'circle',
        tone: 'muted',
        label: entry?.group === 'non-functional' ? 'Optional (off)' : 'Not scheduled',
        tip: entry?.group === 'non-functional' ? 'Opt-in non-functional vector (off unless requested)' : 'Not scheduled yet',
    };
}

/** Resolves effective execution preference for a vector/stage: queued/sent `review-pref` > saved `reviewPreferences` > defaults. */
export function effectiveReviewPref(view, scope) {
    const items = (view.feedback?.items ?? []).filter((item) => item.kind === 'review-pref'
        && item.pref?.scope === scope && item.target?.snapshotId === view.snapshotId && ['queued', 'sent'].includes(item.status));
    const pending = items.find((item) => item.status === 'queued') ?? items.at(-1) ?? null;
    if (pending?.pref) {
        return {
            target: pending.pref.target ?? 'current-session',
            subagents: pending.pref.subagents ?? 'auto',
            model: pending.pref.subagents === 'none' ? null : (pending.pref.model ?? null),
            note: pending.pref.note ?? null,
            source: pending.status === 'queued' ? 'pending' : 'sent',
            itemId: pending.id,
        };
    }
    const saved = view.reviewPreferences?.[scope];
    if (saved) {
        const subagents = saved.subagents ?? 'auto';
        return {
            target: saved.target ?? 'current-session',
            subagents,
            model: subagents === 'none' ? null : (saved.model ?? null),
            note: saved.note ?? null,
            source: 'active',
            itemId: null,
        };
    }
    return { target: 'current-session', subagents: 'auto', model: null, note: null, source: 'default', itemId: null };
}

/**
 * Collects active and pending review preferences (reviewer toggles, execution overrides, and save-instructions)
 * for the collapsible Review preferences drawer and its summary badge.
 */
export function collectReviewPreferences(view) {
    const items = [];
    const lines = [];
    const scopesWithOverrides = new Set();
    const feedback = (view.feedback?.items ?? []).filter((item) => item.target?.snapshotId === view.snapshotId && ['queued', 'sent'].includes(item.status));
    const areaTitle = (areaId) => (view.areas ?? []).find((area) => area.id === areaId)?.title ?? areaId;

    for (const entry of REVIEWERS) {
        const scope = entry.perspective;
        const vec = VECTOR[entry.vector] ?? VECTOR.functional;
        const reqs = feedback.filter((item) => (item.kind === 'add-reviewer' || item.kind === 'disable-reviewer') && item.target?.id === scope);
        for (const req of reqs) {
            scopesWithOverrides.add(scope);
            const verb = req.kind === 'add-reviewer' ? 'Request' : 'Disable';
            const areaChips = (req.areaIds ?? []).map(areaTitle);
            const chips = [verb, ...(areaChips.length ? areaChips : ['All areas'])];
            items.push({
                kind: req.kind,
                id: req.id,
                scope,
                badgeLabel: entry.label,
                icon: vec.icon,
                tone: req.kind === 'add-reviewer' ? 'user' : 'muted',
                chips,
                note: req.text || null,
                status: req.status === 'queued' ? 'pending' : 'sent',
                undoable: req.status === 'queued',
            });
            lines.push(`${entry.label}: ${verb}${areaChips.length ? ` (${areaChips.join(', ')})` : ''}`);
        }

        const prefItems = feedback.filter((item) => item.kind === 'review-pref' && item.pref?.scope === scope);
        const pendingPref = prefItems.find((item) => item.status === 'queued') ?? prefItems.at(-1) ?? null;
        const savedPref = view.reviewPreferences?.[scope] ?? null;
        const chipsOf = (pref) => {
            const list = [];
            if (pref.target && pref.target !== 'current-session') list.push(PREF_TARGET_META[pref.target]?.label ?? pref.target);
            if (pref.subagents && pref.subagents !== 'auto') list.push(PREF_SUBAGENT_META[pref.subagents]?.label ?? pref.subagents);
            if (pref.subagents !== 'none' && pref.model) list.push(`Model: ${pref.model}`);
            return list;
        };
        if (pendingPref?.pref) {
            scopesWithOverrides.add(scope);
            const chips = chipsOf(pendingPref.pref);
            const note = pendingPref.pref.note || null;
            const summary = [...chips, ...(note ? [note] : [])].join(', ') || 'Updated';
            items.push({
                kind: 'review-pref',
                id: pendingPref.id,
                scope,
                badgeLabel: entry.label,
                icon: vec.icon,
                tone: vec.tone,
                chips: chips.length ? chips : ['Default settings'],
                note,
                status: pendingPref.status === 'queued' ? 'pending' : 'sent',
                undoable: pendingPref.status === 'queued',
            });
            lines.push(`${entry.label}: ${summary}`);
        } else if (savedPref) {
            const chips = chipsOf(savedPref);
            const note = savedPref.note || null;
            if (chips.length || note) {
                scopesWithOverrides.add(scope);
                items.push({
                    kind: 'pref-active',
                    id: null,
                    scope,
                    badgeLabel: entry.label,
                    icon: vec.icon,
                    tone: vec.tone,
                    chips,
                    note,
                    status: 'active',
                    undoable: false,
                });
                lines.push(`${entry.label}: ${[...chips, ...(note ? [note] : [])].join(', ')}`);
            }
        }
    }

    for (const dest of ['agents-md', 'code-review-skill']) {
        const save = feedback.find((item) => item.kind === 'save-instructions' && item.destination === dest);
        if (!save) continue;
        const label = dest === 'agents-md' ? 'Save to AGENTS.md' : 'Save to Code Review skill';
        items.push({
            kind: 'save-instructions',
            id: save.id,
            scope: null,
            destination: dest,
            badgeLabel: label,
            icon: dest === 'agents-md' ? 'file' : 'sparkle',
            tone: 'accent',
            chips: [],
            note: save.text || null,
            status: save.status === 'queued' ? 'pending' : 'sent',
            undoable: save.status === 'queued',
        });
    }

    const pendingCount = items.filter((entry) => entry.status === 'pending').length;
    const activeCount = items.filter((entry) => entry.status === 'active').length;
    return { items, lines, pendingCount, activeCount, scopesWithOverrides };
}

/**
 * Clickable active/pending preference badges for the context bar so users can see active overrides
 * at a glance and click straight into the corresponding Review preferences field.
 */
export function contextPreferenceBadges(view, scope = 'functional') {
    const pref = effectiveReviewPref(view, scope);
    const label = PERSPECTIVE[scope] ?? scope;
    const badges = [];
    if (pref.target && pref.target !== 'current-session') {
        const meta = PREF_TARGET_META[pref.target];
        badges.push({
            key: 'target', scope, focusField: 'target',
            icon: meta?.icon ?? 'nodes', tone: 'accent',
            label: meta?.short ?? pref.target,
            title: `${label} execution: ${meta?.label ?? pref.target} — click to edit`,
        });
    }
    if ((pref.subagents && pref.subagents !== 'auto') || (pref.subagents !== 'none' && pref.model)) {
        const meta = PREF_SUBAGENT_META[pref.subagents] ?? PREF_SUBAGENT_META.auto;
        const focusField = pref.subagents !== 'none' && pref.model ? 'model' : 'subagents';
        const tipParts = [
            `${label} subagents: ${meta.label}`,
            pref.subagents !== 'none' && pref.model ? `Preferred model: ${pref.model}` : null,
            'Click to edit',
        ].filter(Boolean);
        badges.push({
            key: 'subagents', scope, focusField,
            icon: meta.icon, tone: pref.subagents === 'none' ? 'muted' : 'accent',
            label: meta.short,
            title: tipParts.join(' · '),
        });
    }
    if (pref.note) {
        badges.push({
            key: 'note', scope, focusField: 'note',
            icon: 'pencil', tone: 'user',
            label: 'Custom instruction',
            title: `${label} instruction: ${pref.note} — click to edit`,
        });
    }
    return badges;
}

/** Builds a concise summary of active/pending/draft preferences for `save-instructions`. */
export function buildSaveSummary(view, draft = null) {
    const summary = collectReviewPreferences(view);
    const lines = [...summary.lines];
    if (draft?.scope) {
        const parts = [];
        if (draft.target && draft.target !== 'current-session') parts.push(PREF_TARGET_META[draft.target]?.label ?? draft.target);
        if (draft.subagents && draft.subagents !== 'auto') parts.push(PREF_SUBAGENT_META[draft.subagents]?.label ?? draft.subagents);
        if (draft.subagents !== 'none' && draft.model?.trim()) parts.push(`Model: ${draft.model.trim()}`);
        if (draft.note?.trim()) parts.push(draft.note.trim());
        if (parts.length) {
            const line = `${PERSPECTIVE[draft.scope] ?? draft.scope}: ${parts.join(', ')}`;
            if (!lines.includes(line)) lines.push(line);
        }
    }
    return lines.length
        ? `Save these Code Review preferences permanently: ${lines.join('; ')}.`
        : 'Save the current Code Review preferences as durable defaults for future reviews.';
}
