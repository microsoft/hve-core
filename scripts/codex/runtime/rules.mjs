// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { readFileSync } from 'node:fs';
import { posix } from 'node:path';

function assertCatalog(catalog) {
  if (catalog?.schemaVersion !== 1 || !Array.isArray(catalog.rules)) {
    throw new Error('Unsupported HVE Codex catalog; reinstall with a compatible adapter.');
  }
}

function normalizePath(value) {
  if (typeof value !== 'string' || /[\\\u0000-\u001f\u007f]/u.test(value)) {
    throw new Error('Rule paths must be POSIX consumer-relative paths.');
  }
  const path = value.replace(/^(?:\.\/)+/u, '');
  if (!path || path.startsWith('/') || /^[A-Za-z]:/u.test(path)
      || path.split('/').some((part) => !part || part === '.' || part === '..')) {
    throw new Error(`Unsafe consumer-relative rule path: ${JSON.stringify(value)}`);
  }
  return path;
}

/**
 * Select scoped instructions for explicit consumer-relative paths, including
 * files not yet created. Selection is routing, not a permission boundary.
 */
export function selectRules(catalog, paths) {
  assertCatalog(catalog);
  if (!Array.isArray(paths) || paths.length === 0) {
    throw new Error('Supply at least one consumer-relative path.');
  }
  const normalized = [...new Set(paths.map(normalizePath))].sort();
  return [...catalog.rules]
    .sort((left, right) => left.sourcePath < right.sourcePath ? -1 : left.sourcePath > right.sourcePath ? 1 : 0)
    .flatMap((rule) => {
      if (!Array.isArray(rule.matchers) || rule.matchers.length === 0) {
        throw new Error(`Missing compiled matchers for rule ${rule.name}`);
      }
      const matchedPaths = normalized.filter((path) => {
        // Prefix segments on both sides so native globbing includes dotfiles.
        const encoded = path.split('/').map((part) => `_${part}`).join('/');
        return rule.matchers.some((matcher) => posix.matchesGlob(encoded, matcher));
      });
      return matchedPaths.length ? [{ ...rule, matchedPaths }] : [];
    });
}

/** Resolve an unchanged canonical name without relying on the source checkout. */
export function lookupArtifact(catalog, kind, name) {
  assertCatalog(catalog);
  const kinds = { skill: 'skills', agent: 'agents', rule: 'rules' };
  const key = Object.hasOwn(kinds, kind) ? kinds[kind] : undefined;
  if (!key || typeof name !== 'string' || !Object.hasOwn(catalog.lookup?.[key] ?? {}, name)) {
    throw new Error(`Unknown HVE ${kind}: ${name}`);
  }
  return catalog.lookup[key][name];
}

function main(args) {
  const catalog = JSON.parse(readFileSync(new URL('../catalog.json', import.meta.url), 'utf8'));
  const paths = [];
  let name;
  for (let index = 0; index < args.length; index += 2) {
    const option = args[index];
    const value = args[index + 1];
    if (!value || value.startsWith('--')) throw new Error(`Missing value for ${option}`);
    if (option === '--path') paths.push(value);
    else if (option === '--name' && name === undefined) name = value;
    else throw new Error(`Unknown or repeated option: ${option}`);
  }
  if (!paths.length && name === undefined) throw new Error('Usage: rules.mjs [--path <relative-path>]... [--name <original-name>]');
  const rules = paths.length ? selectRules(catalog, paths) : [];
  let result = rules;
  if (name !== undefined) {
    assertCatalog(catalog);
    const matches = ['skill', 'agent', 'rule']
      .filter((kind) => Object.hasOwn(catalog.lookup?.[`${kind}s`] ?? {}, name))
      .map((kind) => ({ kind, ...lookupArtifact(catalog, kind, name) }));
    if (!matches.length) throw new Error(`Unknown HVE name: ${name}`);
    result = { matches, rules };
  }
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
}

if (import.meta.main) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(`HVE Codex rules: ${error.message}\n`);
    process.exitCode = 1;
  }
}
