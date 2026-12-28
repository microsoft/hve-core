// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { observeAssembly } from '../native-smoke.mjs';

const expected = { bridge: 'Unique root block', skillMarker: 'Unique skill body', roleBody: 'Original role body',
  preloadBody: 'Original full preload text', childTask: 'Unique child task' };
const all = Object.values(expected).join('\n');
const absent = { bootstrap: false, explicitSkill: false, role: false, preload: false };

test('tool advertisements and tool output do not count as assembled instructions', () => {
  assert.deepEqual(observeAssembly({ tools: [{ description: all }], input: [{ type: 'function_call_output', output: all }] }, expected, true), absent);
});

test('role and preload require delegated developer context, not a quoted user message or role title alone', () => {
  const input = [{ role: 'user', content: all }];
  assert.deepEqual(observeAssembly({ input }, expected, true), { ...absent, bootstrap: true, explicitSkill: true });
  const childInput = [...input, { role: 'user', content: expected.childTask }];
  const instructions = `## Canonical role instructions\n${expected.roleBody}\n${expected.preloadBody}`;
  assert.equal(observeAssembly({ instructions, input: childInput }, expected, false).preload, false);
  assert.equal(observeAssembly({ instructions, input }, expected, true).role, false);
  assert.equal(observeAssembly({ instructions: instructions.slice(0, -4), input: childInput }, expected, true).preload, false);
  assert.deepEqual(observeAssembly({ instructions, input: childInput }, expected, true), { bootstrap: true, explicitSkill: true, role: true, preload: true });
});
