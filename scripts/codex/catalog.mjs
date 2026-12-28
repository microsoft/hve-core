// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { lstatSync, readFileSync, realpathSync } from 'node:fs';
import { join, posix, resolve } from 'node:path';
import { braceExpand } from 'minimatch';
import { parseDocument, stringify } from 'yaml';

const CONTENT_ROOT = '.hve-codex/content';
const CATALOG_PATH = '.hve-codex/catalog.json';
const RUNTIME_PATH = '.hve-codex/runtime/rules.mjs';
const MAX_METADATA_BYTES = 64 * 1024;
const MAX_FILE_BYTES = 64 * 1024 * 1024;
const MAX_CONTENT_BYTES = 256 * 1024 * 1024;
const MAX_COMPONENTS = 4096;
const CACHE_PARTS = new Set([
  '.git', 'node_modules', '.venv', 'venv', '__pycache__', '.pytest_cache',
  '.ruff_cache', '.mypy_cache', '.cache', '.DS_Store',
]);
const HOST_LIMITS = [
  { id: 'scoped-instructions', status: 'agent-mediated', detail: 'Compiled globs select rules; the agent must read them. Codex does not enforce applyTo.' },
  { id: 'permissions', status: 'host-owned', detail: 'Canonical tools are opaque provenance, not Codex tool permissions. Codex sandbox and approvals remain authoritative.' },
  { id: 'models', status: 'host-owned', detail: 'Native roles inherit the Codex model. Copilot model and reasoning metadata is retained, not applied.' },
  { id: 'role-activation', status: 'instruction-mediated', detail: 'Explicit-only native agent invocation is an instruction-level restriction, not a Codex loader permission.' },
  { id: 'skill-visibility', status: 'not-equivalent', detail: 'Codex explicit-only skill policy is projected; canonical user-invocable visibility has no equivalent mapping.' },
  { id: 'host-ui', status: 'unsupported', detail: 'Copilot extension and canvas packages are preserved for reference, not registered or executed. Use authored text fallbacks.' },
  { id: 'external-services', status: 'not-provisioned', detail: 'MCP services, credentials, package dependencies, browsers, and other runtimes require separate authorized setup.' },
  { id: 'installer', status: 'adapted', detail: 'The installer entry uses the Codex adapter rather than executing the preserved Copilot installer.' },
];

const compare = (left, right) => left < right ? -1 : left > right ? 1 : 0;
const hash = (value) => createHash('sha256').update(value).digest('hex');
const installed = (path) => `${CONTENT_ROOT}/${path}`;

function safePath(path) {
  if (typeof path !== 'string' || !path || /[\\:\u0000-\u001f\u007f]/u.test(path)
      || path.split('/').some((part) => !part || part === '.' || part === '..')) {
    throw new Error(`Unsafe POSIX source path: ${JSON.stringify(path)}`);
  }
  return path;
}

function text(value, label, max = 1024) {
  if (typeof value !== 'string' || !value.trim() || value.length > max
      || /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(value)) {
    throw new Error(`Invalid ${label}: expected nonempty text of at most ${max} characters.`);
  }
  return value;
}

function jsonMetadata(value, label, depth = 0) {
  if (depth > 32) throw new Error(`Metadata nesting limit exceeded in ${label}`);
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return;
  if (typeof value === 'number' && Number.isFinite(value)) return;
  if (Array.isArray(value)) {
    for (const child of value) jsonMetadata(child, label, depth + 1);
  } else if (value && Object.getPrototypeOf(value) === Object.prototype) {
    for (const [key, child] of Object.entries(value)) {
      if (['__proto__', 'prototype', 'constructor'].includes(key)) {
        throw new Error(`Unsafe metadata key in ${label}`);
      }
      jsonMetadata(child, label, depth + 1);
    }
  } else {
    throw new Error(`Non-JSON metadata in ${label}`);
  }
}

function frontmatter(content, path) {
  const value = new TextDecoder('utf-8', { fatal: true }).decode(content);
  const match = /^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/u.exec(value);
  if (!match || Buffer.byteLength(match[1]) > MAX_METADATA_BYTES) {
    throw new Error(`Missing or oversized YAML frontmatter in ${path}`);
  }
  const document = parseDocument(match[1], { uniqueKeys: true, strict: true });
  if (document.errors.length || document.warnings.length) {
    throw new Error(`Invalid YAML frontmatter in ${path}: ${[...document.errors, ...document.warnings].map((item) => item.message).join('; ')}`);
  }
  const metadata = document.toJS({ maxAliasCount: 0 });
  if (!metadata || Array.isArray(metadata) || typeof metadata !== 'object') {
    throw new Error(`Expected a frontmatter mapping in ${path}`);
  }
  jsonMetadata(metadata, path);
  text(metadata.description, `description in ${path}`);
  for (const flag of ['user-invocable', 'disable-model-invocation']) {
    if (Object.hasOwn(metadata, flag) && typeof metadata[flag] !== 'boolean') {
      throw new Error(`Invalid ${flag} in ${path}: expected a boolean.`);
    }
  }
  return { metadata, body: value.slice(match[0].length).trim() };
}

function readTrackedSource(sourceRoot) {
  const root = realpathSync(resolve(sourceRoot));
  const git = (args) => execFileSync('git', ['-C', root, ...args], {
    encoding: 'utf8', maxBuffer: 16 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe'],
  });
  if (realpathSync(git(['rev-parse', '--show-toplevel']).trim()) !== root) {
    throw new Error('sourceRoot must be the Git repository root.');
  }
  const tracked = new Map();
  for (const record of git(['ls-files', '--stage', '-z']).split('\0').filter(Boolean)) {
    const match = /^(\d+) [a-f0-9]+ (\d)\t([\s\S]+)$/u.exec(record);
    if (!match || match[2] !== '0') throw new Error('Resolve the Git index conflicts before projecting.');
    tracked.set(match[3], match[1]);
  }
  const cache = new Map();
  const checked = new Set();
  let totalBytes = 0;
  function read(path) {
    safePath(path);
    if (cache.has(path)) return cache.get(path);
    const mode = tracked.get(path);
    if (mode !== '100644' && mode !== '100755') {
      throw new Error(`Source must be a tracked regular file (no symlinks or submodules): ${path}`);
    }
    const parts = path.split('/');
    let full = root;
    for (let index = 0; index < parts.length; index += 1) {
      full = join(full, parts[index]);
      if (checked.has(full)) continue;
      const stat = lstatSync(full);
      if (stat.isSymbolicLink() || (index < parts.length - 1 ? !stat.isDirectory() : !stat.isFile())) {
        throw new Error(`Unsafe source filesystem entry: ${path}`);
      }
      if (index === parts.length - 1 && stat.size > MAX_FILE_BYTES) throw new Error(`Source file size limit exceeded: ${path}`);
      checked.add(full);
    }
    const content = readFileSync(full);
    totalBytes += content.length;
    if (totalBytes > MAX_CONTENT_BYTES) throw new Error('Source package size limit exceeded.');
    const file = { content, mode: mode === '100755' ? 0o755 : 0o644 };
    cache.set(path, file);
    return file;
  }
  let commit = null;
  try { commit = git(['rev-parse', '--verify', 'HEAD']).trim(); } catch { /* An indexed fixture need not have a commit. */ }
  return { tracked, read, commit };
}

function memberPaths(manifest, kind) {
  const values = manifest[kind];
  if (!Array.isArray(values) || values.length > MAX_COMPONENTS) {
    throw new Error(`Invalid manifest ${kind}: expected a bounded path array.`);
  }
  const directory = kind === 'rules' ? 'instructions' : kind;
  const seen = new Set();
  for (const value of values) {
    safePath(value);
    const parts = value.split('/');
    if (parts[0] !== 'plugins' || !/^[a-z0-9]+(?:-[a-z0-9]+)*$/u.test(parts[1])
      || parts[2] !== directory || parts.length !== (kind === 'extensions' ? 3 : 4)
        || parts.some((part) => CACHE_PARTS.has(part))) {
      throw new Error(`Expected a package-scoped ${kind} path: ${value}`);
    }
    if ((kind === 'agents' && !value.endsWith('.agent.md')) || (kind === 'rules' && !value.endsWith('.instructions.md'))) {
      throw new Error(`Invalid ${kind} member: ${value}`);
    }
    if (seen.has(value.toLowerCase())) throw new Error(`Duplicate ${kind} member: ${value}`);
    seen.add(value.toLowerCase());
  }
  return [...values].sort(compare);
}

function nativeName(value) {
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/u.test(value) || value.length > 64) {
    throw new Error(`Invalid or oversized native alias: ${value}`);
  }
  return value;
}

function splitPatterns(value) {
  text(value, 'applyTo', 8192);
  const patterns = [];
  const stack = [];
  let start = 0;
  let escaped = false;
  for (let index = 0; index < value.length; index += 1) {
    const char = value[index];
    if (escaped) { escaped = false; continue; }
    if (char === '\\') { escaped = true; continue; }
    if ('{[('.includes(char)) stack.push(char);
    else if ('}])'.includes(char)) {
      if (stack.pop() !== { '}': '{', ']': '[', ')': '(' }[char]) throw new Error(`Unbalanced applyTo glob: ${value}`);
    } else if (char === ',' && stack.length === 0) {
      patterns.push(value.slice(start, index).trim());
      start = index + 1;
    }
  }
  if (stack.length || escaped) throw new Error(`Unbalanced applyTo glob: ${value}`);
  patterns.push(value.slice(start).trim());
  if (patterns.length > 128 || patterns.some((pattern) => !pattern || pattern.length > 4096
      || pattern.startsWith('/') || pattern.startsWith('!') || pattern.startsWith('#')
      || /^[A-Za-z]:/u.test(pattern) || pattern.split('/').includes('..'))) {
    throw new Error(`Invalid applyTo glob list: ${value}`);
  }
  return [...new Set(patterns)].sort(compare);
}

function ruleMatchers(patterns) {
  const limit = 1024;
  return patterns.flatMap((pattern) => {
    const expansions = braceExpand(pattern, { braceExpandMax: limit + 1 });
    if (expansions.length > limit) throw new Error(`applyTo glob exceeds ${limit} expansions: ${pattern}`);
    return expansions.map((expanded) => expanded.split('/').map((part) => part === '**' ? part : `_${part}`).join('/'));
  });
}

function roleDescription({ name, description }) {
  const labeled = `Select the ${name} role in the current conversation. ${description}`;
  return labeled.length <= 1024 ? labeled : description;
}

function markdown(metadata, body) {
  return `---\n${stringify(metadata, { lineWidth: 0 })}---\n\n${body.trim()}\n`;
}

function hostGuidance(personal) {
  const selector = personal ? 'node "${CODEX_HOME:-$HOME/.codex}/.hve-codex/runtime/rules.mjs"' : 'node .hve-codex/runtime/rules.mjs';
  return [
    personal
      ? 'The active project is the consumer. Keep all task files and `.copilot-tracking/` there. Resolve HVE resources and catalog results from the Codex profile (`$CODEX_HOME`, default `~/.codex`), never from the project. Run the selector from the project root.'
      : 'Resolve all paths from the installed consumer root containing `.hve-codex/catalog.json`.',
    `Use \`${selector} --name "<original-name>"\` for unchanged HVE skill, agent, or instruction names; activate the returned entryPath and resolve bundled resources from resourceRoot.`,
    `Before reading or editing task files, select their rules with \`${selector} --path <consumer-relative-path>\` (repeat --path for several files) and read each returned contentPath.`,
    'Canonical artifact reads under `plugins/` map beneath `.hve-codex/content/`; work products and user-file edits remain in the consumer.',
    'Codex owns model selection, sandbox, approvals, and available tools. Canonical tool configuration is opaque metadata, not equivalent permissions.',
    'Copilot canvas UI is unavailable; use an authored text fallback. External tools, MCP services, credentials, and script dependencies are not provisioned.',
    'Stop and report missing prerequisites or authorization instead of claiming completion. Do not run scripts or install dependencies merely because they are bundled.',
  ].join('\n\n');
}

function installerBody() {
  return [
    '# HVE Core Codex installation',
    '## Goal',
    'Install, inspect, update, or remove the HVE Codex adapter for one project or the current user without changing personal Codex settings or unrelated files.',
    '## Stop rules',
    'Require an explicit installation scope and authorization before mutation. Stop on ownership conflicts, missing prerequisites, or an unavailable adapter checkout; report the precise blocker.',
    '## Procedure',
    'This entry replaces the Copilot installer workflow for Codex. Do not activate or execute the preserved Copilot installer scripts, plugin installation, or VS Code settings routes.',
    'Use a user-selected HVE source checkout containing `scripts/codex/cli.mjs`; do not infer a source location from the installed catalog.',
    'Use `--global` for the active Codex profile or `--target <consumer>` for one project. From the source checkout, replace `<scope>` with that choice in each command. Inspect with `npm run codex:doctor -- <scope>`. Preview an authorized install or update with `npm run codex:install -- <scope> --dry-run`, then repeat without `--dry-run`. Remove only through `npm run codex:uninstall -- <scope>` after authorization.',
    'Do not restore source dependencies automatically. Validate with doctor and report its result, remaining host limitations, and any restart needed for Codex discovery.',
  ].join('\n\n');
}

const rpiPhases = {
  research: 'research', plan: 'plan', 'plan-critique': 'critique', implement: 'implement',
  review: 'review', refine: 'refine', challenger: 'challenge', walkthrough: 'walkthrough',
};

function skillEntry(skill, personal) {
  const goal = skill.phase
    ? `Run only the requested RPI phase with \`phase=${skill.phase}\`. Keep the user's task and options. Stop at this phase's handoff; do not advance to another phase.`
    : `Carry out the ${skill.name} workflow within the requested scope. Completion requires its stated outputs and validation evidence.`;
  const handoff = skill.name === 'rpi'
    ? '\n\nFor a multi-phase request that stops before implementation, follow the orchestration reference. After the Plan gates pass, persist `mode: manual`, `active_phase: Plan`, `status: active` and `session_status: stopped`. Set `next_action` to wait for direct approval of this plan. Do not mark the task completed or start implementation on a generic resume.'
    : '';
  const body = skill.adaptation === 'codex-installer'
    ? installerBody()
    : `# ${skill.nativeName}\n\n## Goal\n\n${goal}${handoff}\n\n## Load the workflow\n\nRead \`${skill.contentPath}\` and follow its body. Its original frontmatter is provenance, not Codex configuration. Resolve bundled links and scripts from \`${skill.resourceRoot}\`.`;
  return markdown({ name: skill.nativeName, description: skill.description }, `${body}\n\n## Host boundaries\n\n${hostGuidance(personal)}`);
}

function roleInstructions(agent, skillByName, bodies, personal) {
  const sections = [
    `# ${agent.name}`,
    '## Goal and stop rules',
    'Complete the requested role task within the authorized scope and return its required evidence and limitations. Stop when prerequisites or authority are missing; do not substitute an unsupported host feature or claim unperformed work.',
    agent.explicitOnly ? 'Activate this role only with an explicit user request, including a parent dispatch carrying that authorization; otherwise stop.' : '',
    '## Host boundaries',
    hostGuidance(personal),
    `Role resource root: \`${agent.resourceRoot}\`. Original role: \`${agent.contentPath}\`.`,
    'Delegate only when the role and caller allow it; give each delegate a bounded task, write scope, and return contract. If required isolation is unavailable, report the blocker.',
  ];
  for (const name of agent.preloads) {
    const skill = skillByName.get(name);
    sections.push(`## Declared preload: ${name}`, `Native entry: \`${skill.entryPath}\`. Resource root: \`${skill.resourceRoot}\`.`,
      skill.adaptation === 'codex-installer' ? installerBody() : bodies.get(skill.sourcePath));
  }
  sections.push('## Canonical role instructions', bodies.get(agent.sourcePath));
  return sections.filter(Boolean).join('\n\n');
}

function tomlString(value) {
  return JSON.stringify(value).replaceAll('\u007f', '\\u007f');
}

/**
 * Compile tracked manifest members into consumer-relative files without writing
 * an installation, changing canonical content, or recording a source-root path.
 */
export function buildProjection({ sourceRoot, scope = 'project' } = {}) {
  if (!['project', 'global'].includes(scope)) throw new Error('Unknown Codex installation scope.');
  const personal = scope === 'global';
  const skillsPath = personal ? 'skills' : '.agents/skills';
  const agentsPath = personal ? 'agents' : '.codex/agents';
  if (typeof sourceRoot !== 'string' || !sourceRoot) throw new Error('sourceRoot is required.');
  const source = readTrackedSource(sourceRoot);
  const manifestFile = source.read('plugin.json');
  const manifest = JSON.parse(manifestFile.content.toString('utf8'));
  text(manifest.name, 'manifest name');
  text(manifest.version, 'manifest version');
  if ((manifest.commands !== undefined && (!Array.isArray(manifest.commands) || manifest.commands.length))
      || Object.hasOwn(manifest, 'hooks')) {
    throw new Error('Manifest commands or hooks are unsupported; update the adapter before projecting them.');
  }
  const members = Object.fromEntries(['skills', 'agents', 'rules', 'extensions'].map((kind) => [kind, memberPaths(manifest, kind)]));
  const files = new Map();
  const casePaths = new Set();
  const bodies = new Map();
  const aliases = new Set();
  function add(path, content, mode = 0o644) {
    safePath(path);
    if (casePaths.has(path.toLowerCase())) throw new Error(`Projected path collision: ${path}`);
    casePaths.add(path.toLowerCase());
    files.set(path, { content: Buffer.isBuffer(content) ? content : Buffer.from(content), mode });
  }
  function alias(name) {
    nativeName(name);
    if (aliases.has(name)) throw new Error(`Native alias collision: ${name}`);
    aliases.add(name);
    return name;
  }
  const packageRoots = [...members.skills, ...members.extensions];
  const copyPaths = new Set(['plugin.json', ...members.agents, ...members.rules]);
  for (const path of source.tracked.keys()) {
    if (/^(?:LICENSE(?:[.-][^/]+)?|THIRD-PARTY-NOTICES(?:\.[^/]+)?)$/u.test(path)
        || packageRoots.some((root) => path.startsWith(`${root}/`))) {
      if (!path.split('/').some((part) => CACHE_PARTS.has(part)) && !/\.py[co]$/u.test(path)) copyPaths.add(path);
    }
  }
  if (copyPaths.size > 20000) throw new Error('Source file-count limit exceeded.');
  for (const path of [...copyPaths].sort(compare)) {
    const file = source.read(path);
    add(installed(path), file.content, file.mode);
  }
  const catalog = {
    schemaVersion: 1,
    ...(personal ? { scope } : {}),
    source: {
      name: manifest.name, version: manifest.version, commit: source.commit,
      manifestPath: installed('plugin.json'), manifestSha256: hash(manifestFile.content),
      contentSha256: hash([...files].map(([path, file]) => `${path}\0${file.mode}\0${hash(file.content)}\n`).join('')),
    },
    contentRoot: CONTENT_ROOT,
    runtimePath: RUNTIME_PATH,
    skills: [], phaseSkills: [], agents: [], rules: [], extensions: [],
    lookup: { skills: {}, agents: {}, rules: {} },
    limits: HOST_LIMITS.map((limit) => ({ ...limit })),
  };
  function record(kind, entry) {
    if (Object.hasOwn(catalog.lookup[kind], entry.name)) throw new Error(`Duplicate original ${kind} name: ${entry.name}`);
    if (['__proto__', 'constructor', 'prototype'].includes(entry.name)) throw new Error(`Unsafe original name: ${entry.name}`);
    catalog[entry.phase ? 'phaseSkills' : kind].push(entry);
    catalog.lookup[kind][entry.name] = {
      name: entry.name, nativeName: entry.nativeName ?? null, entryPath: entry.entryPath,
      contentPath: entry.contentPath, resourceRoot: entry.resourceRoot,
      ...(entry.phase ? { phase: entry.phase } : {}),
      ...(kind === 'agents' ? { roleSkill: entry.roleSkill, roleSkillPath: entry.roleSkillPath, preloads: entry.preloads } : {}),
    };
  }
  function addSkill(entry) {
    record('skills', entry);
    add(entry.entryPath, skillEntry(entry, personal));
    add(`${posix.dirname(entry.entryPath)}/agents/openai.yaml`, stringify({ policy: { allow_implicit_invocation: !entry.explicitOnly } }));
  }
  for (const root of members.skills) {
    const path = `${root}/SKILL.md`;
    const { metadata, body } = frontmatter(source.read(path).content, path);
    text(metadata.name, `skill name in ${path}`, 60);
    const name = alias(metadata.name.startsWith('hve-') ? metadata.name : `hve-${metadata.name}`);
    const adaptation = metadata.name === 'hve-setup' ? 'codex-installer' : null;
    const entry = {
      name: metadata.name, nativeName: name,
      description: adaptation ? 'Install, inspect, update, or remove HVE for one project or the current Codex profile. Use for Codex adoption, not Copilot installation.' : metadata.description,
      sourcePath: path, contentPath: installed(path), resourceRoot: installed(root),
      entryPath: `${skillsPath}/${name}/SKILL.md`,
      explicitOnly: metadata['disable-model-invocation'] === true,
      userInvocable: metadata['user-invocable'] !== false,
      adaptation, metadata,
    };
    bodies.set(path, body);
    addSkill(entry);
    if (entry.name === 'rpi') {
      for (const [suffix, phase] of Object.entries(rpiPhases)) {
        const shortcut = alias(`hve-rpi-${suffix}`);
        addSkill({
          name: `rpi-${suffix}`, nativeName: shortcut, phase, explicitOnly: true, userInvocable: true,
          description: `Run only the RPI ${phase} phase and stop at its handoff.`,
          entryPath: `${skillsPath}/${shortcut}/SKILL.md`, contentPath: entry.contentPath, resourceRoot: entry.resourceRoot,
        });
      }
    }
  }
  const skillByName = new Map(catalog.skills.map((skill) => [skill.name, skill]));
  for (const path of members.agents) {
    const { metadata, body } = frontmatter(source.read(path).content, path);
    text(metadata.name, `agent name in ${path}`, 128);
    if (!/^[A-Za-z0-9][A-Za-z0-9 ._-]*$/u.test(metadata.name)) throw new Error(`Invalid agent name in ${path}`);
    const slug = metadata.name.toLowerCase().replace(/[^a-z0-9]+/gu, '-').replace(/^-|-$/gu, '');
    const name = nativeName(`hve-${slug}`);
    if (catalog.agents.some((agent) => agent.nativeName === name)) throw new Error(`Native agent alias collision: ${name}`);
    const preloads = metadata.skills ?? [];
    if (!Array.isArray(preloads) || preloads.length > MAX_COMPONENTS || preloads.some((preload) => typeof preload !== 'string' || !skillByName.has(preload))) {
      throw new Error(`Unresolved or invalid skill preload in ${path}`);
    }
    if (new Set(preloads).size !== preloads.length) throw new Error(`Duplicate skill preload in ${path}`);
    const roleSkill = metadata['user-invocable'] !== false ? alias(`hve-agent-${slug}`) : null;
    const entry = {
      name: metadata.name, nativeName: name, description: metadata.description,
      sourcePath: path, contentPath: installed(path), resourceRoot: installed(posix.dirname(path)),
      entryPath: `${agentsPath}/${name}.toml`, roleSkill,
      roleSkillPath: roleSkill ? `${skillsPath}/${roleSkill}/SKILL.md` : null,
      explicitOnly: metadata['disable-model-invocation'] === true,
      userInvocable: metadata['user-invocable'] !== false, preloads, metadata,
    };
    bodies.set(path, body);
    record('agents', entry);
    const instructions = roleInstructions(entry, skillByName, bodies, personal);
    add(entry.entryPath, `name = ${tomlString(name)}\ndescription = ${tomlString(metadata.description)}\ndeveloper_instructions = ${tomlString(instructions)}\n`);
    if (roleSkill) {
      add(entry.roleSkillPath, markdown({
        name: roleSkill, description: roleDescription(metadata),
      }, `# ${roleSkill}\n\n## Goal\n\nRun the ${metadata.name} role in this conversation, not as an automatic delegation.\n\nRead \`${entry.entryPath}\` and follow its \`developer_instructions\`, including the embedded declared preloads. Do not spawn the role merely to select it.\n\n## Host boundaries and stop rules\n\n${hostGuidance(personal)}`));
      add(`${skillsPath}/${roleSkill}/agents/openai.yaml`, stringify({ policy: { allow_implicit_invocation: false } }));
    }
  }
  for (const path of members.rules) {
    const { metadata } = frontmatter(source.read(path).content, path);
    const patterns = splitPatterns(metadata.applyTo);
    record('rules', {
      name: posix.basename(path), description: metadata.description, sourcePath: path,
      contentPath: installed(path), entryPath: installed(path), resourceRoot: installed(posix.dirname(path)),
      applyTo: metadata.applyTo, patterns, matchers: ruleMatchers(patterns), metadata,
    });
  }
  for (const path of members.extensions) {
    const resources = [...copyPaths].filter((file) => file.startsWith(`${path}/`));
    if (!resources.length) throw new Error(`Empty or untracked host extension: ${path}`);
    catalog.extensions.push({
      name: posix.basename(path), sourcePath: path, resourceRoot: installed(path),
      status: 'unsupported-host-ui', files: resources.sort(compare).map(installed),
    });
  }
  catalog.counts = {
    skills: catalog.skills.length, phaseSkills: catalog.phaseSkills.length, agents: catalog.agents.length, rules: catalog.rules.length,
    extensions: catalog.extensions.length, roleSkills: catalog.agents.filter((agent) => agent.roleSkill).length,
    contentFiles: copyPaths.size,
  };
  const bridge = personal ? null : readFileSync(new URL('./templates/bridge.md', import.meta.url), 'utf8')
    .split(/\r?\n## Attribution\r?\n/u)[0].trimEnd() + '\n';
  add(RUNTIME_PATH, readFileSync(new URL('./runtime/rules.mjs', import.meta.url)));
  const serialized = `${JSON.stringify(catalog, null, 2)}\n`;
  if (Buffer.byteLength(serialized) > 16 * 1024 * 1024) throw new Error('Catalog size limit exceeded.');
  add(CATALOG_PATH, serialized);
  return { files: new Map([...files].sort(([left], [right]) => compare(left, right))), bridge, catalog };
}
