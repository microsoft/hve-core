// Copyright (c) Microsoft Corporation. Licensed under the MIT License.
(function () {
  'use strict';
  const sources = {
    'hve-readme': {
      title: 'microsoft/hve-core — Repository Overview',
      url: 'https://github.com/microsoft/hve-core/blob/main/README.md',
      note: 'Core positioning, principle ("AI carries the rules, humans keep the judgment"), and adoption caution as of December 7, 2026.'
    },
    'hve-guide': {
      title: 'HVE Guide — AI-Assisted Project Lifecycle & Role Guides',
      url: 'https://microsoft.github.io/hve-core/docs/hve-guide/',
      note: 'Nine-stage lifecycle from Setup through Operations and nine role-specific engineering guides.'
    },
    'rpi-workflow': {
      title: 'RPI Workflow & Canvas Documentation',
      url: 'https://microsoft.github.io/hve-core/docs/rpi/',
      note: 'Research, Plan, Implement, and Review phases, durable .copilot-tracking/ files, and the RPI Workflow canvas.'
    },
    'ai-artifacts': {
      title: 'AI Artifacts Architecture',
      url: 'https://microsoft.github.io/hve-core/docs/architecture/ai-artifacts/',
      note: 'Agent (.agent.md), skill (SKILL.md), and instruction (.instructions.md) contract for the Copilot harness.'
    },
    'plugin-inventory': {
      title: 'HVE Core Plugin Identity & Component Inventory',
      url: 'https://github.com/microsoft/hve-core/blob/main/plugin.json',
      note: 'Deterministic plugin.json v3.2.2 membership (28 agents, 23 subagents, 95 skills, 36 instructions, 3 canvas extensions).'
    },
    'evals-overview': {
      title: 'Evaluations — Vally Architecture & CI Pipeline',
      url: 'https://github.com/microsoft/hve-core/blob/main/evals/README.md',
      note: 'Vally behavioral suites (skill-quality, agent-behavior, agent-conformance, baseline-equivalence), skill-hygiene linting, and fail-closed CI fan-in.'
    },
    'evals-ci': {
      title: 'Evals in CI — Bounded Execution & Cold-Start Budgets',
      url: 'https://microsoft.github.io/hve-core/docs/contributing/evals-ci/',
      note: 'Digest-signed eval plans, isolated COPILOT_HOME, authoritative fan-in, and static cold-start byte budgets.'
    },
    'install-guide': {
      title: 'Installing HVE Core',
      url: 'https://microsoft.github.io/hve-core/docs/getting-started/install/',
      note: 'Copilot plugin, repository defaults (.github/copilot/settings.json), hve-core-installer copy, VS Code extension, and clone routes.'
    }
  };
  const examples = {
    pluginConfig: {
      kind: 'code',
      file: 'Install via plugin or share with your team',
      body: '# 1. Copilot CLI (also discovered by VS Code)\ncopilot plugin marketplace add microsoft/hve-core\ncopilot plugin install hve-core@hve-core\n\n# 2. Or commit .github/copilot/settings.json for your whole team\n{\n  "extraKnownMarketplaces": {\n    "hve-core": { "source": { "source": "github", "repo": "microsoft/hve-core" } }\n  },\n  "enabledPlugins": { "hve-core@hve-core": true }\n}'
    },
    walkthroughRequest: {
      kind: 'composer',
      phase: 'Request',
      state: 'RPI Agent selected',
      title: 'Start a multi-file change with RPI Agent',
      context: 'GitHub Copilot Chat (Copilot harness)',
      body: 'Add webhook signature verification to our payments endpoint. Research existing auth middleware and plan the rollout first.',
      attachments: ['src/routes/webhooks.ts', 'src/middleware/auth.ts'],
      mode: 'RPI Agent',
      insight: 'Scripted example. RPI Agent activates rpi-research before touching production code.'
    },
    walkthroughDecision: {
      kind: 'question',
      phase: 'Decision',
      state: 'Human picks control level',
      title: 'Confirm progression mode before editing code',
      context: 'RPI mode choice',
      body: 'How would you like us to work on this?',
      options: [
        'Handle it end to end',
        'Keep going, but check with me',
        'Research and plan with me',
        'Work through each phase with me'
      ],
      selected: 2,
      insight: 'Choice 3 runs Research and Plan, then stops for a walkthrough before Implementation.'
    },
    walkthroughPlan: {
      kind: 'code',
      file: '.copilot-tracking/plans/2026-12-07/webhook-hmac-plan.md',
      phase: 'Plan & Rules',
      state: 'Standards applied, human gate open',
      title: 'Durable plan with path-scoped rules and human review',
      body: '## P01: Verify HMAC-SHA256 webhook signatures\n- [ ] P01-T01: Add timing-safe signature check in src/middleware/webhookAuth.ts\n- [ ] P01-T02: Reject missing or stale timestamps (>5 min replay window)\n- [ ] P01-T03: Add unit tests for tampered payloads and clock skew\n\n## Human Review Gate\n- [ ] Reviewed and validated by a qualified human reviewer',
      insight: 'Path-scoped instructions load automatically; agents never check human review boxes.'
    },
    walkthroughImplementation: {
      kind: 'implementation',
      phase: 'Implement',
      state: 'Scoped diff + review evidence',
      title: 'Execute approved tasks and record evidence for Review',
      context: 'Scripted rpi-implement output',
      tasks: [
        'Add timing-safe HMAC check',
        'Enforce 5-minute replay window',
        'Run targeted unit tests (passed)'
      ],
      changes: '## Changes\nAdded constant-time signature check.\n\n## Next\nHand off to rpi-review and rpi-refine.',
      file: 'src/middleware/webhookAuth.ts',
      diff: [
        { type: 'context', text: 'export function verifySignature(sig: Buffer, expected: Buffer) {' },
        { type: 'remove', text: '  return sig.toString() === expected.toString();' },
        { type: 'add', text: '  if (sig.length !== expected.length) return false;' },
        { type: 'add', text: '  return crypto.timingSafeEqual(sig, expected);' },
        { type: 'context', text: '}' }
      ],
      insight: 'Fictional diff. Changes and validation results feed directly into rpi-review.'
    }
  };
  const demos = {
    rpiWalkthrough: {
      label: 'RPI workflow walkthrough',
      phases: ['Request', 'Decision', 'Plan & Rules', 'Implement'],
      steps: [
        examples.walkthroughRequest,
        examples.walkthroughDecision,
        examples.walkthroughPlan,
        examples.walkthroughImplementation
      ]
    }
  };
  function moveStep(index, action, length) {
    if (!Number.isInteger(length) || length < 1 || !Number.isInteger(index) || index < 0 || index >= length) {
      throw new Error('Invalid walkthrough state.');
    }
    if (action === 'reset') return 0;
    if (action === 'next') return Math.min(length - 1, index + 1);
    if (action === 'back') return Math.max(0, index - 1);
    throw new Error(`Unknown walkthrough action: ${action}`);
  }
  function diffStats(rows) {
    if (!Array.isArray(rows) || rows.some(row => !['add', 'remove', 'context'].includes(row.type) || typeof row.text !== 'string')) {
      throw new Error('Invalid displayed diff rows.');
    }
    return {
      added: rows.filter(row => row.type === 'add').length,
      removed: rows.filter(row => row.type === 'remove').length
    };
  }
  globalThis.DeckContent = { sources, examples, demos, moveStep, diffStats };
}());
