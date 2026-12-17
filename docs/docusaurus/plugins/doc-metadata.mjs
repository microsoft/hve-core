// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// @ts-check
// Deterministic build-time documentation metadata helpers for Docusaurus.
// Derives canonical topic tags, clean opening summaries, and page-specific
// search keywords strictly from repository paths and parsed document structure
// with zero manual YAML upkeep.
import { normalizeTags } from '@docusaurus/utils';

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

const SLASH_COMMANDS = [
  '/rpi',
  '/code-review',
  '/hve-builder',
  '/hve-setup',
  '/backlog',
  '/documentation',
  '/git-workflow',
  '/investigation',
  '/requirements',
  '/architecture',
  '/design-thinking',
  '/ux-design',
  '/data-engineering',
  '/data-science',
  '/ai-evaluation',
  '/engagement-reporting',
  '/presentation-media-production',
  '/accessibility',
  '/privacy',
  '/responsible-ai',
  '/security',
  '/supply-chain',
  '/caveman',
  '/copilot-otel-metrics',
  '/demo-setup',
  '/mural',
  '/setup-local-dev',
];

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

function stripFrontMatter(content) {
  if (!content.startsWith('---\n') && !content.startsWith('---\r\n')) {
    return content;
  }
  const endMatch = content.match(/\r?\n---(?:\r?\n|$)/);
  if (!endMatch || typeof endMatch.index !== 'number') {
    return content;
  }
  return content.slice(endMatch.index + endMatch[0].length);
}

function stripInlineMarkdown(text) {
  return text
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/\*([^*]+)\*/g, '$1')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/_([^_]+)_/g, '$1')
    .replace(/<[^>]+>/g, '')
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
  const withoutFrontMatter = stripFrontMatter(fileContent)
    .replace(/\{\/\*[\s\S]*?\*\/\}/g, '')
    .replace(/<!--[\s\S]*?-->/g, '');

  const lines = withoutFrontMatter.split(/\r?\n/);
  const paragraphLines = [];
  let inFence = false;
  let inBlockquoteAlert = false;
  let inDetails = false;

  for (const rawLine of lines) {
    const trimmed = rawLine.trim();

    if (/^(?:```|~~~)/.test(trimmed)) {
      if (paragraphLines.length > 0) {
        break;
      }
      inFence = !inFence;
      continue;
    }
    if (inFence) {
      continue;
    }

    if (/^<details\b/i.test(trimmed)) {
      if (paragraphLines.length > 0) {
        break;
      }
      inDetails = true;
      continue;
    }
    if (inDetails) {
      if (/^<\/details>/i.test(trimmed)) {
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
      || /^\|.*\|$/.test(trimmed)
      || /^:::\S*/.test(trimmed)
      || /^(?:---|\*\*\*|___)$/.test(trimmed)
      || /^<(?:picture|source|img|div|table|DemoMaterialCatalog|summary)\b/i.test(trimmed)
      || /^<\/(?:picture|div|table|summary)>/i.test(trimmed)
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

  const firstSentence = clean.match(/^.*?[.!?](?=\s|$)/);
  if (firstSentence && firstSentence[0].length <= 180) {
    return firstSentence[0].trim();
  }

  const truncated = clean.slice(0, 160).replace(/\s+\S*$/, '').trim();
  return truncated ? `${truncated}...` : clean.slice(0, 160);
}

function normalizeKeywordKey(value) {
  return value.toLowerCase().replace(/^\/+/, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
}

function cleanHeadingKeyword(rawHeading) {
  const cleaned = rawHeading
    .replace(/^(?:part|step|stage|phase|method)\s+\d+\s*[:.-]\s*/i, '')
    .replace(/^\d+(?:\.\d+)*[.)]?\s+/, '')
    .replace(/\s*\([^)]*\)\s*/g, ' ')
    .replace(/[?!:]+$/g, '')
    .replace(/\s+/g, ' ')
    .trim();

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

  // Prefer explicit HVE slash commands mentioned in the document prose, ordered
  // by first appearance so chip order is deterministic.
  const commandMatches = [];
  for (const command of SLASH_COMMANDS) {
    const escaped = command.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const regex = new RegExp(`(?<![A-Za-z0-9_-])${escaped}(?![A-Za-z0-9_-])`, 'i');
    const match = regex.exec(proseText);
    if (match) {
      commandMatches.push({ index: match.index, command });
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
