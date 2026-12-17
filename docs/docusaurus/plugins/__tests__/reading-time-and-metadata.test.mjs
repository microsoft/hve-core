// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  SLASH_COMMANDS,
  deriveDocDescription,
  deriveDocTags,
  deriveSearchKeywords,
  discoverSlashCommands,
} from '../doc-metadata.mjs';
import remarkReadingTime from '../remark-reading-time.mjs';
import rehypeReadingTime from '../rehype-reading-time.mjs';

const CURRENT_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(CURRENT_DIR, '../../../..');

function collectElements(node, predicate, found = []) {
  if (!node || typeof node !== 'object') {
    return found;
  }
  if (predicate(node)) {
    found.push(node);
  }
  if (Array.isArray(node.children)) {
    for (const child of node.children) {
      collectElements(child, predicate, found);
    }
  }
  return found;
}

function getElementText(node) {
  if (!node) {
    return '';
  }
  if (node.type === 'text') {
    return node.value ?? '';
  }
  if (Array.isArray(node.children)) {
    return node.children.map(getElementText).join('');
  }
  return '';
}

describe('deriveDocTags', () => {
  it('maps section, subsection, and domain vocabulary with deduplication and a max-3 cap', () => {
    const markdown = [
      '# Accessibility Planner Quickstart',
      '',
      '## Run /accessibility with Security and Backlog Planning',
      '',
      '## Architecture and Telemetry Notes',
    ].join('\n');

    assert.deepEqual(
      deriveDocTags('getting-started/accessibility-planner', markdown, undefined),
      ['getting-started', 'accessibility', 'security'],
    );
    assert.deepEqual(
      deriveDocTags('reference/skills/rpi', '# rpi\n\n## Workflow', undefined),
      ['reference', 'skills', 'rpi'],
    );
  });

  it('preserves explicit frontmatter or override tags unchanged', () => {
    const explicit = ['agents', 'code-review', 'skills', 'coding-standards'];
    assert.deepEqual(
      deriveDocTags('agents/code-review/language-skills', '# Language Skills', explicit),
      explicit,
    );
  });
});

describe('deriveDocDescription', () => {
  it('skips frontmatter, comments, alerts, generated metadata tables, and angle tags', () => {
    const markdown = [
      '---',
      'title: rpi',
      '---',
      '',
      '# rpi',
      '',
      '<!-- BEGIN AUTO-GENERATED: metadata -->',
      '| Field | Value |',
      '| --- | --- |',
      '| Kind | skill |',
      '<!-- END AUTO-GENERATED: metadata -->',
      '',
      '{/* MDX comment to skip */}',
      '',
      '> [!NOTE]',
      '> Advisory banner line to skip.',
      '',
      'Run <code>/rpi</code> to plan a <strong>scoped</strong> change before editing files.',
      '',
      'Second paragraph should not appear.',
    ].join('\n');

    assert.equal(
      deriveDocDescription(markdown),
      'Run /rpi to plan a scoped change before editing files.',
    );
  });

  it('preserves snake_case and UPPER_SNAKE identifiers while stripping underscore emphasis', () => {
    const markdown = [
      '# data-engineering',
      '',
      'Validate DS_CATALOG_V1 with handoff_target using _emphasized_ and __strong__ markers.',
    ].join('\n');

    assert.equal(
      deriveDocDescription(markdown),
      'Validate DS_CATALOG_V1 with handoff_target using emphasized and strong markers.',
    );
  });
});

describe('discoverSlashCommands', () => {
  it('derives sorted slash commands directly from skill directories on disk', () => {
    const expected = new Set();
    for (const pkg of fs.readdirSync(path.join(REPO_ROOT, 'plugins'), { withFileTypes: true })) {
      if (!pkg.isDirectory()) {
        continue;
      }
      const skillsDir = path.join(REPO_ROOT, 'plugins', pkg.name, 'skills');
      if (!fs.existsSync(skillsDir)) {
        continue;
      }
      for (const skill of fs.readdirSync(skillsDir, { withFileTypes: true })) {
        if (skill.isDirectory() && fs.existsSync(path.join(skillsDir, skill.name, 'SKILL.md'))) {
          expected.add(`/${skill.name}`);
        }
      }
    }
    const repoSkillsDir = path.join(REPO_ROOT, '.github', 'skills');
    if (fs.existsSync(repoSkillsDir)) {
      for (const skill of fs.readdirSync(repoSkillsDir, { withFileTypes: true })) {
        if (skill.isDirectory() && fs.existsSync(path.join(repoSkillsDir, skill.name, 'SKILL.md'))) {
          expected.add(`/${skill.name}`);
        }
      }
    }
    const sortedExpected = [...expected].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));

    assert.deepEqual(SLASH_COMMANDS, sortedExpected);
    assert.deepEqual(discoverSlashCommands(REPO_ROOT), sortedExpected);
  });
});

describe('deriveSearchKeywords', () => {
  it('orders slash commands by first appearance, skips tag duplicates and generic headings', () => {
    const prose = 'Use /security before /backlog and /rpi for planning.';
    const headings = ['Prerequisites', 'Phase 1: Scope Check', 'Overview', 'Release Evidence'];

    assert.deepEqual(
      deriveSearchKeywords(prose, headings, ['rpi'], 3),
      [
        { label: '/security', query: 'security' },
        { label: '/backlog', query: 'backlog' },
        { label: 'Scope Check', query: 'Scope Check' },
      ],
    );
  });
});

describe('remarkReadingTime', () => {
  it('counts visible prose at 200 WPM and excludes code fences, YAML, metadata tables, and attribution footer', () => {
    const words = (count, prefix = 'word') =>
      Array.from({ length: count }, (_, idx) => `${prefix}${idx}`).join(' ');

    const tree = {
      type: 'root',
      children: [
        { type: 'yaml', value: words(500, 'yaml') },
        {
          type: 'mdxJsxFlowElement',
          name: 'header',
          attributes: [],
          children: [
            { type: 'heading', depth: 1, children: [{ type: 'text', value: 'Guide Title' }] },
          ],
        },
        {
          type: 'table',
          children: [
            {
              type: 'tableRow',
              children: [
                { type: 'tableCell', children: [{ type: 'text', value: 'Field' }] },
                { type: 'tableCell', children: [{ type: 'text', value: 'Value' }] },
              ],
            },
            {
              type: 'tableRow',
              children: [
                { type: 'tableCell', children: [{ type: 'text', value: 'Summary' }] },
                { type: 'tableCell', children: [{ type: 'text', value: words(500, 'meta') }] },
              ],
            },
          ],
        },
        { type: 'code', lang: 'ts', value: words(600, 'code') },
        { type: 'paragraph', children: [{ type: 'text', value: words(201, 'prose') }] },
        {
          type: 'paragraph',
          children: [
            {
              type: 'text',
              value: `Crafted with precision by ${words(400, 'footer')}`,
            },
          ],
        },
      ],
    };

    const file = {
      data: {
        contentTitle: 'Guide Title',
        frontMatter: { tags: ['getting-started'] },
      },
    };

    remarkReadingTime()(tree, file);
    // 2 words in H1 + 201 words in prose = 203 words -> ceil(203 / 200) = 2 minutes.
    assert.equal(file.data.hveReadingMinutes, 2);

    const shortTree = {
      type: 'root',
      children: [
        { type: 'paragraph', children: [{ type: 'text', value: 'Short note.' }] },
      ],
    };
    const shortFile = { data: { frontMatter: {} } };
    remarkReadingTime()(shortTree, shortFile);
    assert.equal(shortFile.data.hveReadingMinutes, 1);
  });
});

describe('rehypeReadingTime', () => {
  const sampleMeta = {
    tags: [{ label: 'rpi', permalink: '/docs/tags/rpi', slug: 'rpi' }],
    keywords: [{ label: '/security', query: 'security' }],
  };

  it('enhances a Docusaurus JSX header around an authored H1 without duplicating H1 or nesting header', () => {
    const tree = {
      type: 'root',
      children: [
        {
          type: 'mdxJsxFlowElement',
          name: 'header',
          attributes: [],
          children: [
            {
              type: 'element',
              tagName: 'h1',
              properties: { id: 'authored-heading' },
              children: [{ type: 'text', value: 'Authored Heading' }],
            },
          ],
        },
        {
          type: 'element',
          tagName: 'p',
          properties: {},
          children: [{ type: 'text', value: 'Body paragraph.' }],
        },
      ],
    };
    const file = {
      data: {
        frontMatter: {},
        hveReadingMinutes: 1,
        hveHeaderMeta: sampleMeta,
      },
    };

    rehypeReadingTime()(tree, file);

    const h1s = collectElements(tree, (n) => n.type === 'element' && n.tagName === 'h1');
    const headers = collectElements(
      tree,
      (n) => (n.type === 'element' && n.tagName === 'header')
        || (n.type === 'mdxJsxFlowElement' && n.name === 'header'),
    );
    const rtNodes = collectElements(
      tree,
      (n) => n.type === 'element' && n.properties?.className?.includes('hve-reading-time'),
    );
    const links = collectElements(tree, (n) => n.type === 'element' && n.tagName === 'a');

    assert.equal(h1s.length, 1);
    assert.equal(h1s[0].properties.id, 'authored-heading');
    assert.equal(headers.length, 1);
    assert.equal(rtNodes.length, 1);
    assert.equal(getElementText(rtNodes[0]), 'About 1 minute to read');
    assert.equal(collectElements(h1s[0], (n) => n === rtNodes[0]).length, 0);
    assert.deepEqual(
      links.map((a) => a.properties.href),
      ['/docs/tags/rpi', '/search/?q=security', '/docs/tags'],
    );
  });

  it('wraps a bare top-level H1 in a single header element', () => {
    const tree = {
      type: 'root',
      children: [
        {
          type: 'element',
          tagName: 'h1',
          properties: {},
          children: [{ type: 'text', value: 'Standalone Title' }],
        },
      ],
    };
    const file = {
      data: {
        frontMatter: {},
        hveReadingMinutes: 3,
        hveHeaderMeta: sampleMeta,
      },
    };

    rehypeReadingTime()(tree, file);

    const h1s = collectElements(tree, (n) => n.type === 'element' && n.tagName === 'h1');
    const rtNodes = collectElements(
      tree,
      (n) => n.type === 'element' && n.properties?.className?.includes('hve-reading-time'),
    );
    assert.equal(h1s.length, 1);
    assert.equal(tree.children[0].tagName, 'header');
    assert.deepEqual(tree.children[0].properties.className, ['hve-doc-header']);
    assert.equal(getElementText(rtNodes[0]), 'About 3 minutes to read');
  });

  it('emits one H1 header and sets file.data.contentTitle for frontmatter-only structured records', () => {
    const tree = {
      type: 'root',
      children: [
        { type: 'mdxjsEsm', value: 'import Foo from "./foo";' },
        {
          type: 'element',
          tagName: 'h2',
          properties: { id: 'context' },
          children: [{ type: 'text', value: 'Context' }],
        },
      ],
    };
    const file = {
      data: {
        frontMatter: { title: 'Adopt phase-gated ADR Creator' },
        hveReadingMinutes: 5,
        hveHeaderMeta: sampleMeta,
      },
    };

    rehypeReadingTime()(tree, file);

    const h1s = collectElements(tree, (n) => n.type === 'element' && n.tagName === 'h1');
    assert.equal(h1s.length, 1);
    assert.equal(getElementText(h1s[0]), 'Adopt phase-gated ADR Creator');
    assert.equal(file.data.contentTitle, 'Adopt phase-gated ADR Creator');
    assert.equal(tree.children[0].type, 'mdxjsEsm');
    assert.equal(tree.children[1].tagName, 'header');
  });

  it('skips header injection when hide_title is true', () => {
    const tree = {
      type: 'root',
      children: [
        {
          type: 'element',
          tagName: 'p',
          properties: {},
          children: [{ type: 'text', value: 'Hidden title doc.' }],
        },
      ],
    };
    const file = {
      data: {
        frontMatter: { title: 'Hidden', hide_title: true },
        hveReadingMinutes: 2,
        hveHeaderMeta: sampleMeta,
      },
    };

    rehypeReadingTime()(tree, file);

    assert.equal(collectElements(tree, (n) => n.tagName === 'h1').length, 0);
    assert.equal(file.data.contentTitle, undefined);
  });
});
