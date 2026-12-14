// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { constants } from 'node:fs';
import { access, readFile } from 'node:fs/promises';
import { delimiter, join, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { buildProjection } from './catalog.mjs';
import { inspectInstallation, installProjection, removeInstallation } from './installation.mjs';
import { selectRules } from './runtime/rules.mjs';

const sourceRoot = resolve(import.meta.dirname, '../..');
const spec = {
  target: { type: 'string' }, global: { type: 'boolean' }, json: { type: 'boolean' },
  'dry-run': { type: 'boolean' }, path: { type: 'string', multiple: true },
};
const commands = {
  catalog: ['global', 'json'], install: ['target', 'global', 'dry-run', 'json'], doctor: ['target', 'global', 'json'],
  uninstall: ['target', 'global', 'dry-run', 'json'], rules: ['target', 'global', 'path', 'json'],
};
const usage = 'Usage: cli.mjs catalog [--global] | {install,uninstall,doctor,rules} (--global | --target <directory>) [--json]. Use --dry-run for mutations; rules requires --path.';

async function codexOnPath() {
  for (const directory of (process.env.PATH ?? '').split(delimiter).filter(Boolean)) {
    try {
      await access(join(directory, process.platform === 'win32' ? 'codex.exe' : 'codex'), constants.X_OK);
      return true;
    } catch { /* An IDE-bundled binary need not be on PATH. */ }
  }
  return false;
}

function display(value, json) {
  console.log(json ? JSON.stringify(value) : JSON.stringify(value, null, 2));
}

async function main([command, ...args]) {
  if (command === '--help') return console.log(usage);
  if (!Object.hasOwn(commands, command)) throw new Error(usage);
  const options = Object.fromEntries(commands[command].map(name => [name, spec[name]]));
  const { values } = parseArgs({ args, options, allowPositionals: false });
  const targetRoot = values.target;
  const scope = values.global ? 'global' : 'project';
  if (values.global && targetRoot !== undefined) throw new Error('Choose --global or --target, not both.');
  if (command !== 'catalog' && !values.global && !targetRoot?.trim()) throw new Error('Supply --global or an explicit --target directory.');
  const dryRun = values['dry-run'] === true;
  if (command === 'catalog' || command === 'install') {
    const projection = buildProjection({ sourceRoot, scope });
    const { catalog } = projection;
    if (command === 'install') return display(await installProjection({ targetRoot, scope, projection, dryRun }), values.json);
    return display(values.json ? catalog : { source: catalog.source, counts: catalog.counts, limits: catalog.limits }, values.json);
  }
  if (command === 'uninstall') return display(await removeInstallation({ targetRoot, scope, dryRun }), values.json);
  if (command === 'rules' && !values.path?.length) throw new Error('Supply --path <consumer-relative-path>.');
  const inspection = await inspectInstallation({ targetRoot, scope });
  const catalog = inspection.ok ? JSON.parse(await readFile(join(inspection.target, '.hve-codex/catalog.json'), 'utf8')) : null;
  if (command === 'rules') {
    if (!catalog) throw new Error(inspection.issues.join('\n'));
    return display(selectRules(catalog, values.path), values.json);
  }
  display({ ...inspection, counts: catalog?.counts ?? null, limits: catalog?.limits ?? [],
    node: process.version, codexOnPath: await codexOnPath(),
    note: 'Checks installed files and root instructions only. Trust, IDE/CLI discovery, model access and domain tools require separate checks.',
  }, values.json);
  if (!inspection.ok) process.exitCode = 1;
}

try { await main(process.argv.slice(2)); } catch (error) {
  console.error(`HVE Codex: ${error.message}`);
  process.exitCode = 1;
}
