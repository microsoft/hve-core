// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// @ts-check
// Deterministic build-time reading time and header metadata extractor for
// Docusaurus doc pages. Walks parsed Markdown/MDX prose, counts word-like
// segments with Intl.Segmenter at a fixed 200 WPM pace, and collects canonical
// topic tags and page-specific search keywords on file.data for
// rehype-reading-time.
import { deriveSearchKeywords, normalizeDocTags } from './doc-metadata.mjs';

const WORDS_PER_MINUTE = 200;
const MAX_TAG_CHIPS = 3;
const MAX_TOTAL_CHIPS = 5;
const ATTRIBUTION_MARKER = 'Crafted with precision by';
const wordSegmenter = new Intl.Segmenter('en', { granularity: 'word' });

const SKIPPED_NODE_TYPES = new Set([
  'yaml',
  'toml',
  'mdxjsEsm',
  'mdxFlowExpression',
  'mdxTextExpression',
  'code',
  'html',
  'image',
  'imageReference',
  'definition',
  'thematicBreak',
  'break',
]);

function extractInlineText(node) {
  if (!node || SKIPPED_NODE_TYPES.has(node.type)) {
    return '';
  }
  if (node.type === 'text' || node.type === 'inlineCode') {
    return typeof node.value === 'string' ? node.value : '';
  }
  if (Array.isArray(node.children)) {
    return node.children.map(extractInlineText).join(' ');
  }
  return '';
}

function isGeneratedMetadataTable(node) {
  if (node.type !== 'table' || !Array.isArray(node.children) || node.children.length === 0) {
    return false;
  }
  const headerRow = node.children[0];
  if (!headerRow || headerRow.type !== 'tableRow' || !Array.isArray(headerRow.children)) {
    return false;
  }
  const headers = headerRow.children.map((cell) => extractInlineText(cell).trim().toLowerCase());
  return headers.length === 2 && headers[0] === 'field' && headers[1] === 'value';
}

function collectProseSegments(node, segments, h2Headings) {
  if (!node || SKIPPED_NODE_TYPES.has(node.type)) {
    return;
  }

  if (node.type === 'paragraph') {
    const text = extractInlineText(node).trim();
    if (text && !text.includes(ATTRIBUTION_MARKER)) {
      segments.push(text);
    }
    return;
  }

  if (node.type === 'heading') {
    const text = extractInlineText(node).trim();
    if (text) {
      segments.push(text);
      if (node.depth === 2) {
        h2Headings.push(text);
      }
    }
    return;
  }

  if (node.type === 'table') {
    if (isGeneratedMetadataTable(node)) {
      return;
    }
    for (const row of node.children ?? []) {
      if (!row || row.type !== 'tableRow') {
        continue;
      }
      for (const cell of row.children ?? []) {
        const text = extractInlineText(cell).trim();
        if (text) {
          segments.push(text);
        }
      }
    }
    return;
  }

  if (node.type === 'text' || node.type === 'inlineCode') {
    const text = typeof node.value === 'string' ? node.value.trim() : '';
    if (text && !text.includes(ATTRIBUTION_MARKER)) {
      segments.push(text);
    }
    return;
  }

  if (Array.isArray(node.children)) {
    for (const child of node.children) {
      collectProseSegments(child, segments, h2Headings);
    }
  }
}

function countWords(text) {
  let words = 0;
  for (const part of wordSegmenter.segment(text)) {
    if (part.isWordLike) {
      words += 1;
    }
  }
  return words;
}

export default function remarkReadingTime() {
  return (tree, file) => {
    const segments = [];
    const h2Headings = [];
    const frontMatter = file?.data?.frontMatter ?? {};
    const hasContentTitle = typeof file?.data?.contentTitle === 'string'
      && file.data.contentTitle.trim().length > 0;

    if (!hasContentTitle && frontMatter.hide_title !== true && typeof frontMatter.title === 'string') {
      const fmTitle = frontMatter.title.trim();
      if (fmTitle) {
        segments.push(fmTitle);
      }
    }

    collectProseSegments(tree, segments, h2Headings);

    const proseText = segments.join(' ');
    const wordCount = countWords(proseText);
    file.data ??= {};
    if (wordCount > 0) {
      file.data.hveReadingMinutes = Math.max(1, Math.ceil(wordCount / WORDS_PER_MINUTE));
    } else {
      delete file.data.hveReadingMinutes;
    }

    const normalizedTags = normalizeDocTags(frontMatter.tags).slice(0, MAX_TAG_CHIPS);
    const existingSlugs = normalizedTags.flatMap((tag) => [
      tag.slug,
      tag.label.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, ''),
    ]);
    const keywordBudget = Math.min(2, Math.max(0, MAX_TOTAL_CHIPS - normalizedTags.length));
    const searchKeywords = deriveSearchKeywords(proseText, h2Headings, existingSlugs, keywordBudget);

    file.data.hveHeaderMeta = {
      tags: normalizedTags,
      keywords: searchKeywords,
    };
  };
}
