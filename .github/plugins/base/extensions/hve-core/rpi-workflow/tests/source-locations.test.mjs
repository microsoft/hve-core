// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';

import { sourceLocations } from '../lib/source/locations.mjs';
import { checkSourceLocations } from '../lib/source/workspace.mjs';
import { writeFixtureWorkspace } from './helpers/rpi-fixture.mjs';

describe('reading code evidence locations', () => {
    it('reads a path with its symbol, and several locations split by semicolons', () => {
        assert.deepEqual(sourceLocations('`ui/markdown.mjs` `ID_RE`; ui/app.mjs `resolve`'), [
            { path: 'ui/markdown.mjs', anchor: 'ID_RE' },
            { path: 'ui/app.mjs', anchor: 'resolve' },
        ]);
        assert.deepEqual(sourceLocations('src/inspections/InspectionForm.tsx (useInspectionForm)'), [{ path: 'src/inspections/InspectionForm.tsx', anchor: 'useInspectionForm' }]);
        assert.deepEqual(sourceLocations('package.json scripts'), [{ path: 'package.json', anchor: 'scripts' }]);
        assert.deepEqual(sourceLocations('.github/skills/rpi/rpi/references/research.md Flow step 3'), [{ path: '.github/skills/rpi/rpi/references/research.md', anchor: 'Flow step 3' }]);
    });

    it('resolves a Markdown link against the artifact folder and keeps its fragment', () => {
        assert.deepEqual(sourceLocations('[docs/guide.md](../../../docs/guide.md#flow): the Flow section', '.copilot-tracking/research/2026-01-01'), [{ path: 'docs/guide.md', anchor: '#flow' }]);
        assert.deepEqual(sourceLocations('[lib/a.mjs](../../../lib/a.mjs) `load`', '.copilot-tracking/research/2026-01-01'), [{ path: 'lib/a.mjs', anchor: 'load' }]);
    });

    it('finds no location in a source without a path', () => {
        assert.deepEqual(sourceLocations('find over .copilot-tracking'), []);
        assert.deepEqual(sourceLocations('the read/write split'), []);
        assert.deepEqual(sourceLocations('VS Code 1.144 release notes'), []);
        assert.deepEqual(sourceLocations('https://example.com/a.md'), []);
        assert.deepEqual(sourceLocations('`lib/source/` folder'), [{ path: 'lib/source', anchor: 'folder' }]);
        assert.deepEqual(sourceLocations('scripts/linting/schemas/*-state.schema.json; scripts/tests/a.Tests.ps1'), [{ path: 'scripts/tests/a.Tests.ps1', anchor: null }]);
        assert.deepEqual(sourceLocations('.github/skills/rpi/*/templates H1 lines'), []);
    });

    it('parses repo-prefixed cross-repo citations and comma/and-separated multi-file lists', () => {
        assert.deepEqual(
            sourceLocations('ecolab-npi-phase-1@3fa1ceb:scripts/azure/pilot-directory.py'),
            [{ path: 'scripts/azure/pilot-directory.py', anchor: null, repo: 'ecolab-npi-phase-1@3fa1ceb' }],
        );
        assert.deepEqual(
            sourceLocations('owner/repo@main:src/file.ts `handler`; my-repo:docs/guide.md'),
            [
                { path: 'src/file.ts', anchor: 'handler', repo: 'owner/repo@main' },
                { path: 'docs/guide.md', anchor: null, repo: 'my-repo' },
            ],
        );
        assert.deepEqual(
            sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/identity.ts and ecolab-npi-phase-1@3fa1ceb:src/entrypoints/auth-gate.ts'),
            [
                { path: 'src/adapters/identity.ts', anchor: null, repo: 'ecolab-npi-phase-1@3fa1ceb' },
                { path: 'src/entrypoints/auth-gate.ts', anchor: null, repo: 'ecolab-npi-phase-1@3fa1ceb' },
            ],
        );
        assert.deepEqual(
            sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/teams/bot-auth.ts and src/adapters/teams/bot-connector.ts'),
            [
                { path: 'src/adapters/teams/bot-auth.ts', anchor: null, repo: 'ecolab-npi-phase-1@3fa1ceb' },
                { path: 'src/adapters/teams/bot-connector.ts', anchor: null },
            ],
        );
        assert.deepEqual(
            sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/foundry/agent-orchestrator.ts, src/adapters/foundry/manifests.ts, and scripts/build-teams-package.mjs'),
            [
                { path: 'src/adapters/foundry/agent-orchestrator.ts', anchor: null, repo: 'ecolab-npi-phase-1@3fa1ceb' },
                { path: 'src/adapters/foundry/manifests.ts', anchor: null },
                { path: 'scripts/build-teams-package.mjs', anchor: null },
            ],
        );
        // Never misread URLs or Windows drive letters as repo prefixes
        assert.deepEqual(sourceLocations('https://example.com/repo:src/a.ts'), []);
        const win = sourceLocations('C:\\other-repo\\src\\app.ts');
        assert.deepEqual(win, [{ path: 'C:/other-repo/src/app.ts', anchor: null }]);
        assert.equal(win[0].repo, undefined);
    });
});

describe('reading locations from hostile text', () => {
    it('stays fast on long runs of brackets, commas, and slashes, and reads at most 4,000 characters', () => {
        for (const hostile of ['['.repeat(100000), `${','.repeat(100000)}x`, `a${'/'.repeat(100000)}b.md`, `[x](${'a'.repeat(100000)}`]) {
            const started = Date.now();
            sourceLocations(hostile);
            assert.ok(Date.now() - started < 200, `${hostile.slice(0, 12)}: ${Date.now() - started} ms`);
        }
        assert.deepEqual(sourceLocations(`${'x '.repeat(2000)}; src/late.ts`), []);
        assert.deepEqual(sourceLocations('src/a.ts,,,,'), [{ path: 'src/a.ts', anchor: null }]);
    });
});

describe('checking cited locations', () => {
    let tmp;
    before(async () => {
        tmp = await fs.realpath(await fs.mkdtemp(path.join(os.tmpdir(), 'rpi-workflow-locations-')));
        await writeFixtureWorkspace(path.join(tmp, 'repo'));
        await fs.writeFile(path.join(tmp, 'repo', '.env'), 'TOKEN=x');
    });
    after(async () => {
        await fs.rm(tmp, { recursive: true, force: true });
    });

    it('marks each location and reports one problem per evidence ID with missing paths', async () => {
        const at = (target) => ({ path: target, anchor: null });
        const session = { research: { evidence: [
            { id: 'C1', locations: [at('src/storage/quota.ts')] },
            { id: 'C2', locations: [at('ui/markdown.mjs'), at('src/map'), at('ui/app.mjs')] },
            { id: 'C3', locations: [at('../outside.md')] },
            { id: 'C4', locations: [at('.env')] },
            { id: 'C5', locations: [at('a.md'), at('b.md'), at('c.md')] },
            { id: 'W1' },
        ] } };
        const problems = await checkSourceLocations({ root: path.join(tmp, 'repo') }, session);
        assert.deepEqual(session.research.evidence.slice(0, 4).map((item) => item.locations.map((location) => location.status)), [['file'], ['missing', 'folder', 'missing'], ['external'], ['hidden']]);
        assert.deepEqual(problems, [
            'Research: C2 cites ui/markdown.mjs and ui/app.mjs, which are not files in this workspace; code evidence cites workspace-relative paths.',
            'Research: C5 cites a.md, b.md, and c.md, which are not files in this workspace; code evidence cites workspace-relative paths.',
        ]);
    });

    it('marks cross-repo, inherited-repo, and external-path citations as external with zero warnings', async () => {
        const session = {
            research: {
                evidence: [
                    { id: 'C2', locations: sourceLocations('ecolab-npi-phase-1@3fa1ceb:scripts/azure/pilot-directory.py') },
                    { id: 'C3', locations: sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/identity.ts and ecolab-npi-phase-1@3fa1ceb:src/entrypoints/auth-gate.ts') },
                    { id: 'C4', locations: sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/teams/bot-auth.ts and src/adapters/teams/bot-connector.ts') },
                    { id: 'C5', locations: sourceLocations('ecolab-npi-phase-1@3fa1ceb:src/adapters/foundry/agent-orchestrator.ts, src/adapters/foundry/manifests.ts, and scripts/build-teams-package.mjs') },
                    { id: 'C6', locations: sourceLocations('../other-repo/file.ts; /abs/other-repo/docs/blockers.md') },
                ],
            },
        };
        const problems = await checkSourceLocations({ root: path.join(tmp, 'repo') }, session);
        assert.deepEqual(problems, [], 'zero warnings for external and cross-repo citations');
        for (const item of session.research.evidence) {
            for (const loc of item.locations) {
                assert.equal(loc.status, 'external', `${item.id} ${loc.path}`);
            }
        }
        assert.equal(session.research.evidence[2].locations[1].repo, 'ecolab-npi-phase-1@3fa1ceb', 'missing sibling inherits row repo');
        assert.equal(session.research.evidence[3].locations[2].repo, 'ecolab-npi-phase-1@3fa1ceb');
    });
});
