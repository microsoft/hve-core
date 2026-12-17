// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// @ts-check
// Deterministic build-time documentation metadata helpers for Docusaurus.
// Derives canonical topic tags, clean opening summaries, and page-specific
// search keywords strictly from repository paths and parsed document structure
// with zero manual YAML upkeep.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { normalizeTags } from '@docusaurus/utils';

const CURRENT_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(CURRENT_DIR, '../../..');

function resolveTag(tag) {
  const [resolved] = normalizeTags({
    options: { onInlineTags: 'ignore' },
    source: '',
    frontMatterTags: [tag],
    tagsBaseRoutePath: '/docs/tags',
    tagsFile: null,
  });
  return resolved;
}

const SECTION_TAGS = {
  'getting-started': ['getting-started'],
  rpi: ['rpi'],
  agents: ['workflows'],
  'hve-guide': ['hve-guide'],
  'design-thinking': ['design-thinking'],
  plugins: ['plugins'],
  customization: ['customization'],
  contributing: ['contributing'],
  architecture: ['architecture'],
  security: ['security'],
  planning: ['planning'],
  templates: ['templates'],
  'demo-material': ['demo-material'],
  reference: ['reference'],
};

const SUBSECTION_TAGS = {
  'agents/accessibility': 'accessibility',
  'agents/ado-backlog': 'backlog',
  'agents/backlog': 'backlog',
  'agents/code-review': 'code-review',
  'agents/mural': 'mural',
  'agents/project-planning': 'project-planning',
  'agents/rai-planning': 'responsible-ai',
  'agents/security': 'security',
  'agents/sssc-planning': 'supply-chain',
  'getting-started/methods': 'install',
  'hve-guide/lifecycle': 'lifecycle',
  'hve-guide/roles': 'roles',
  'planning/adrs': 'adr',
  'planning/brds': 'brd',
  'planning/prds': 'prd',
  'planning/runbooks': 'accessibility',
  'reference/agents': 'agents',
  'reference/instructions': 'instructions',
  'reference/skills': 'skills',
};

const DOMAIN_VOCABULARY = [
  [/\brpi\b/i, 'rpi'],
  [/\baccessibility\b|\bwcag\b/i, 'accessibility'],
  [/\bcode[- ]review\b/i, 'code-review'],
  [/\bsecurity\b|\bthreat[- ]model/i, 'security'],
  [/\bsupply[- ]chain\b|\bsssc\b|\bsbom\b|\bvex\b/i, 'supply-chain'],
  [/\bresponsible[- ]ai\b|\brai\b/i, 'responsible-ai'],
  [/\bprivacy\b|\bdpia\b/i, 'privacy'],
  [/\bdesign[- ]thinking\b/i, 'design-thinking'],
  [/\bbacklog\b|\bsprint\b/i, 'backlog'],
  [/\bcanvas(?:es)?\b/i, 'canvases'],
  [/\bplugin(?:s)?\b/i, 'plugins'],
  [/\bskill(?:s)?\b/i, 'skills'],
  [/\binstruction(?:s)?\b/i, 'instructions'],
  [/\barchitecture\b|\badr\b/i, 'architecture'],
  [/\bgit[- ]workflow\b/i, 'git-workflow'],
  [/\bdocumentation\b/i, 'documentation'],
  [/\btesting\b|\beval/i, 'testing'],
  [/\bmcp\b/i, 'mcp'],
  [/\btelemetry\b|\botel\b/i, 'telemetry'],
  [/\binstall(?:ation|ing)?\b/i, 'install'],
];

function readSkillFrontMatterName(skillFilePath) {
  const content = fs.readFileSync(skillFilePath, 'utf8');
  const lines = content.split(/\r?\n/);
  if (lines[0] !== '---') {
    return null;
  }
  const endIndex = lines.indexOf('---', 1);
  if (endIndex === -1) {
    return null;
  }
  for (let index = 1; index < endIndex; index += 1) {
    const line = lines[index];
    if (!line.startsWith('name:')) {
      continue;
    }
    let value = line.slice('name:'.length).trim();
    if (
      (value.startsWith('"') && value.endsWith('"'))
      || (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1).trim();
    }
    return value || null;
  }
  return null;
}

function collectSkillNamesInDir(skillsDir, names) {
  if (!fs.existsSync(skillsDir)) {
    return;
  }
  for (const entry of fs.readdirSync(skillsDir, { withFileTypes: true })) {
    if (!entry.isDirectory()) {
      continue;
    }
    const skillFile = path.join(skillsDir, entry.name, 'SKILL.md');
    if (!fs.existsSync(skillFile)) {
      continue;
    }
    const skillName = readSkillFrontMatterName(skillFile) ?? entry.name;
    if (skillName) {
      names.add(`/${skillName}`);
    }
  }
}

export function discoverSlashCommands(repoRoot = REPO_ROOT) {
  const commands = new Set();
  const pluginsDir = path.join(repoRoot, 'plugins');

  if (fs.existsSync(pluginsDir)) {
    for (const pkgEntry of fs.readdirSync(pluginsDir, { withFileTypes: true })) {
      if (!pkgEntry.isDirectory()) {
        continue;
      }
      collectSkillNamesInDir(path.join(pluginsDir, pkgEntry.name, 'skills'), commands);
    }
  }

  collectSkillNamesInDir(path.join(repoRoot, '.github', 'skills'), commands);

  return [...commands].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

export const SLASH_COMMANDS = discoverSlashCommands();

const GENERIC_HEADINGS = new Set([
  'overview',
  'prerequisites',
  'before you start',
  'purpose',
  'when to use',
  'when to use it',
  'what it does',
  'next steps',
  'related guides',
  'related documentation',
  'see also',
  'summary',
  'troubleshooting',
  'outputs',
  'limits',
  'limitations',
  'references',
  'quick start',
  'getting started',
  'introduction',
  'background',
  'context',
  'examples',
  'example',
  'faq',
  'appendix',
  'notes',
  'additional resources',
]);

function removeDelimitedSpans(text, openToken, closeToken) {
  let result = '';
  let cursor = 0;

  while (cursor < text.length) {
    const start = text.indexOf(openToken, cursor);
    if (start === -1) {
      result += text.slice(cursor);
      break;
    }
    result += text.slice(cursor, start);
    const end = text.indexOf(closeToken, start + openToken.length);
    if (end === -1) {
      break;
    }
    cursor = end + closeToken.length;
  }

  return result;
}

function removeAngleTagText(text) {
  let result = '';
  let inTag = false;

  for (let index = 0; index < text.length; index += 1) {
    const ch = text[index];
    if (ch === '<') {
      inTag = true;
      continue;
    }
    if (ch === '>') {
      inTag = false;
      continue;
    }
    if (!inTag) {
      result += ch;
    }
  }

  return result;
}

function findFirstSentence(text, maxLength) {
  const limit = Math.min(text.length, maxLength);
  for (let index = 0; index < limit; index += 1) {
    const ch = text[index];
    if (ch === '.' || ch === '!' || ch === '?') {
      const next = text[index + 1];
      if (next === undefined || /\s/.test(next)) {
        return text.slice(0, index + 1).trim();
      }
    }
  }
  return null;
}

function isCommandTokenChar(ch) {
  if (!ch) {
    return false;
  }
  const code = ch.charCodeAt(0);
  const isDigit = code >= 48 && code <= 57;
  const isUpper = code >= 65 && code <= 90;
  const isLower = code >= 97 && code <= 122;
  return isDigit || isUpper || isLower || ch === '_' || ch === '-';
}

function findSlashCommandIndex(lowerText, lowerCommand) {
  let cursor = 0;
  while (cursor < lowerText.length) {
    const index = lowerText.indexOf(lowerCommand, cursor);
    if (index === -1) {
      return -1;
    }
    const before = index > 0 ? lowerText[index - 1] : '';
    const after = lowerText[index + lowerCommand.length] ?? '';
    if (!isCommandTokenChar(before) && !isCommandTokenChar(after)) {
      return index;
    }
    cursor = index + 1;
  }
  return -1;
}

function stripFrontMatter(content) {
  const lines = content.split(/\r?\n/);
  if (lines[0] !== '---') {
    return content;
  }
  const endIndex = lines.indexOf('---', 1);
  if (endIndex === -1) {
    return content;
  }
  return lines.slice(endIndex + 1).join('\n');
}

function isWordChar(ch) {
  if (!ch) {
    return false;
  }
  const code = ch.charCodeAt(0);
  return (
    (code >= 48 && code <= 57)
    || (code >= 65 && code <= 90)
    || (code >= 97 && code <= 122)
    || ch === '_'
  );
}

function stripUnderscoreEmphasis(text, marker) {
  let result = '';
  let cursor = 0;

  while (cursor < text.length) {
    const start = text.indexOf(marker, cursor);
    if (start === -1) {
      result += text.slice(cursor);
      break;
    }

    const beforeStart = start > 0 ? text[start - 1] : '';
    const innerStart = start + marker.length;
    const afterStart = text[innerStart] ?? '';
    if (isWordChar(beforeStart) || !afterStart || /\s/.test(afterStart) || afterStart === '_') {
      result += text.slice(cursor, innerStart);
      cursor = innerStart;
      continue;
    }

    let searchFrom = innerStart;
    let close = -1;
    while (searchFrom < text.length) {
      const candidate = text.indexOf(marker, searchFrom);
      if (candidate === -1) {
        break;
      }
      const beforeClose = text[candidate - 1] ?? '';
      const afterClose = text[candidate + marker.length] ?? '';
      if (!/\s/.test(beforeClose) && beforeClose !== '_' && !isWordChar(afterClose)) {
        close = candidate;
        break;
      }
      searchFrom = candidate + marker.length;
    }

    if (close === -1) {
      result += text.slice(cursor, innerStart);
      cursor = innerStart;
      continue;
    }

    result += text.slice(cursor, start) + text.slice(innerStart, close);
    cursor = close + marker.length;
  }

  return result;
}

function stripInlineMarkdown(text) {
  const withoutMarkdown = text
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/\*([^*]+)\*/g, '$1');

  const withoutEmphasis = stripUnderscoreEmphasis(
    stripUnderscoreEmphasis(withoutMarkdown, '__'),
    '_',
  );

  return removeAngleTagText(withoutEmphasis)
    .replace(/\s+/g, ' ')
    .trim();
}

function extractTitleAndHeadings(fileContent) {
  const body = stripFrontMatter(fileContent);
  const lines = body.split(/\r?\n/);
  const headings = [];
  let inFence = false;

  for (const line of lines) {
    if (/^\s*(?:```|~~~)/.test(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) {
      continue;
    }
    const match = line.match(/^#{1,2}\s+(.+)$/);
    if (match) {
      headings.push(stripInlineMarkdown(match[1]));
    }
  }
  return headings.join(' ');
}

export function normalizeDocTags(tags) {
  if (!Array.isArray(tags)) {
    return [];
  }
  const seen = new Set();
  const normalized = [];
  for (const rawTag of tags) {
    if (!rawTag) {
      continue;
    }
    const resolved = resolveTag(rawTag);
    if (!resolved?.permalink || seen.has(resolved.permalink)) {
      continue;
    }
    seen.add(resolved.permalink);
    normalized.push({
      label: resolved.label,
      permalink: resolved.permalink,
      slug: resolved.permalink.replace(/^\/docs\/tags\//, ''),
    });
  }
  return normalized;
}

export function deriveDocTags(docId, fileContent, existingTags) {
  if (Array.isArray(existingTags) && existingTags.length > 0) {
    return existingTags;
  }

  const tags = [];
  const seenPermalinks = new Set();
  const addTag = (tag) => {
    if (!tag || tags.length >= 3) {
      return;
    }
    const resolved = resolveTag(tag);
    if (!resolved?.permalink || seenPermalinks.has(resolved.permalink)) {
      return;
    }
    seenPermalinks.add(resolved.permalink);
    tags.push(tag);
  };

  const parts = docId.split('/');
  const topSection = parts[0];
  const subSection = parts.length >= 2 ? `${parts[0]}/${parts[1]}` : '';

  if (docId === 'README') {
    addTag('documentation');
  } else {
    for (const sectionTag of SECTION_TAGS[topSection] ?? ['documentation']) {
      addTag(sectionTag);
    }
    if (SUBSECTION_TAGS[subSection]) {
      addTag(SUBSECTION_TAGS[subSection]);
    }
  }

  const headingSurface = `${docId.replace(/[/._-]+/g, ' ')} ${extractTitleAndHeadings(fileContent)}`;
  for (const [pattern, tag] of DOMAIN_VOCABULARY) {
    if (tags.length >= 3) {
      break;
    }
    if (pattern.test(headingSurface)) {
      addTag(tag);
    }
  }

  return tags;
}

export function deriveDocDescription(fileContent) {
  const withoutJsxComments = removeDelimitedSpans(stripFrontMatter(fileContent), '{/*', '*/}');
  const withoutFrontMatter = removeDelimitedSpans(withoutJsxComments, '<!--', '-->');

  const lines = withoutFrontMatter.split(/\r?\n/);
  const paragraphLines = [];
  let inFence = false;
  let inBlockquoteAlert = false;
  let inDetails = false;

  for (const rawLine of lines) {
    const trimmed = rawLine.trim();

    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      if (paragraphLines.length > 0) {
        break;
      }
      inFence = !inFence;
      continue;
    }
    if (inFence) {
      continue;
    }

    const lowerTrimmed = trimmed.toLowerCase();
    if (lowerTrimmed.startsWith('<details')) {
      if (paragraphLines.length > 0) {
        break;
      }
      inDetails = true;
      continue;
    }
    if (inDetails) {
      if (lowerTrimmed.startsWith('</details>')) {
        inDetails = false;
      }
      continue;
    }

    if (!trimmed) {
      if (paragraphLines.length > 0) {
        break;
      }
      inBlockquoteAlert = false;
      continue;
    }

    if (/^>\s*\[!(?:NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]/i.test(trimmed)) {
      inBlockquoteAlert = true;
      continue;
    }
    if (inBlockquoteAlert && trimmed.startsWith('>')) {
      continue;
    }
    inBlockquoteAlert = false;

    if (
      /^#{1,6}\s+/.test(trimmed)
      || (trimmed.startsWith('|') && trimmed.endsWith('|'))
      || trimmed.startsWith(':::')
      || trimmed === '---'
      || trimmed === '***'
      || trimmed === '___'
      || trimmed.startsWith('<')
      || /^[*+-]\s+/.test(trimmed)
      || /^\d+\.\s+/.test(trimmed)
      || trimmed.startsWith('>')
      || trimmed.includes('Crafted with precision by')
    ) {
      if (paragraphLines.length > 0) {
        break;
      }
      continue;
    }

    paragraphLines.push(trimmed);
  }

  const clean = stripInlineMarkdown(paragraphLines.join(' '));
  if (!clean) {
    return undefined;
  }
  if (clean.length <= 165) {
    return clean;
  }

  const firstSentence = findFirstSentence(clean, 180);
  if (firstSentence) {
    return firstSentence;
  }

  const slice = clean.slice(0, 160);
  const lastSpace = slice.lastIndexOf(' ');
  const truncated = (lastSpace > 0 ? slice.slice(0, lastSpace) : slice).trim();
  return truncated ? `${truncated}...` : slice;
}

function normalizeKeywordKey(value) {
  let normalized = value.toLowerCase();
  while (normalized.startsWith('/')) {
    normalized = normalized.slice(1);
  }
  normalized = normalized.replace(/[^a-z0-9]+/g, '-');
  while (normalized.startsWith('-')) {
    normalized = normalized.slice(1);
  }
  while (normalized.endsWith('-')) {
    normalized = normalized.slice(0, -1);
  }
  return normalized;
}

function cleanHeadingKeyword(rawHeading) {
  let cleaned = removeDelimitedSpans(rawHeading, '(', ')')
    .replace(/^(?:part|step|stage|phase|method)\s+\d+\s*[:.-]\s*/i, '')
    .replace(/^\d+(?:\.\d+)*[.)]?\s+/, '')
    .replace(/\s+/g, ' ')
    .trim();

  while (cleaned.endsWith('?') || cleaned.endsWith('!') || cleaned.endsWith(':')) {
    cleaned = cleaned.slice(0, -1).trim();
  }

  if (!cleaned || cleaned.length < 3 || cleaned.length > 26) {
    return null;
  }
  if (GENERIC_HEADINGS.has(cleaned.toLowerCase())) {
    return null;
  }
  const wordCount = cleaned.split(/\s+/).length;
  if (wordCount > 3) {
    return null;
  }
  return cleaned;
}

export function deriveSearchKeywords(proseText, h2Headings, existingTagSlugs, maxKeywords) {
  if (maxKeywords <= 0) {
    return [];
  }

  const seen = new Set(existingTagSlugs);
  const keywords = [];
  const lowerProse = proseText.toLowerCase();

  // Prefer explicit HVE slash commands mentioned in the document prose, ordered
  // by first appearance so chip order is deterministic.
  const commandMatches = [];
  for (const command of SLASH_COMMANDS) {
    const index = findSlashCommandIndex(lowerProse, command.toLowerCase());
    if (index !== -1) {
      commandMatches.push({ index, command });
    }
  }
  commandMatches.sort((a, b) => a.index - b.index);

  for (const { command } of commandMatches) {
    if (keywords.length >= maxKeywords) {
      break;
    }
    const key = normalizeKeywordKey(command);
    if (!key || seen.has(key)) {
      continue;
    }
    seen.add(key);
    keywords.push({
      label: command,
      query: command.slice(1),
    });
  }

  // Fill remaining slots with concise, non-generic H2 terms not covered by tags.
  for (const heading of h2Headings) {
    if (keywords.length >= maxKeywords) {
      break;
    }
    const label = cleanHeadingKeyword(heading);
    if (!label) {
      continue;
    }
    const key = normalizeKeywordKey(label);
    if (!key || seen.has(key)) {
      continue;
    }
    seen.add(key);
    keywords.push({
      label,
      query: label,
    });
  }

  return keywords;
}
