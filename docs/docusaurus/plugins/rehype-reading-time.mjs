// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// @ts-check
// Companion rehype transform for remark-reading-time.
// Renders the reading-time label beside the article H1 inside
// <header class="hve-doc-header"> without putting the estimate inside <h1>.
// For structured records whose title comes only from frontmatter, emits the
// single header and sets file.data.contentTitle so Docusaurus does not render
// a second <h1>.

function isElementTag(node, tagName) {
  return Boolean(node && node.type === 'element' && node.tagName === tagName);
}

function isJsxTag(node, name) {
  return Boolean(node && node.type === 'mdxJsxFlowElement' && node.name === name);
}

function containsH1(node) {
  return Array.isArray(node?.children)
    && node.children.some((child) => isElementTag(child, 'h1') || isJsxTag(child, 'h1'));
}

function addElementClass(node, className) {
  node.properties ??= {};
  const existing = node.properties.className;
  if (Array.isArray(existing)) {
    if (!existing.includes(className)) {
      existing.push(className);
    }
  } else if (typeof existing === 'string' && existing.trim()) {
    const classes = existing.trim().split(/\s+/);
    if (!classes.includes(className)) {
      classes.push(className);
    }
    node.properties.className = classes;
  } else {
    node.properties.className = [className];
  }
}

function addJsxClass(node, className) {
  node.attributes ??= [];
  const existing = node.attributes.find(
    (attr) => attr && attr.type === 'mdxJsxAttribute' && attr.name === 'className',
  );
  if (existing && typeof existing.value === 'string') {
    const classes = existing.value.trim().split(/\s+/).filter(Boolean);
    if (!classes.includes(className)) {
      classes.push(className);
      existing.value = classes.join(' ');
    }
  } else if (!existing) {
    node.attributes.push({
      type: 'mdxJsxAttribute',
      name: 'className',
      value: className,
    });
  }
}

function createReadingTimeNode(minutes) {
  const label = minutes === 1
    ? 'About 1 minute to read'
    : `About ${minutes} minutes to read`;

  return {
    type: 'element',
    tagName: 'p',
    properties: { className: ['hve-reading-time'] },
    children: [{ type: 'text', value: label }],
  };
}

function createMetaBandNode(headerMeta) {
  const tags = Array.isArray(headerMeta?.tags) ? headerMeta.tags : [];
  const keywords = Array.isArray(headerMeta?.keywords) ? headerMeta.keywords : [];
  if (tags.length === 0 && keywords.length === 0) {
    return null;
  }

  const items = [];

  for (const tag of tags) {
    items.push({
      type: 'element',
      tagName: 'li',
      properties: {},
      children: [
        {
          type: 'element',
          tagName: 'a',
          properties: {
            className: ['hve-meta-chip', 'hve-meta-chip--tag'],
            href: tag.permalink,
          },
          children: [{ type: 'text', value: tag.label }],
        },
      ],
    });
  }

  for (const keyword of keywords) {
    items.push({
      type: 'element',
      tagName: 'li',
      properties: {},
      children: [
        {
          type: 'element',
          tagName: 'a',
          properties: {
            className: ['hve-meta-chip', 'hve-meta-chip--keyword'],
            href: `/search/?q=${encodeURIComponent(keyword.query)}`,
          },
          children: [{ type: 'text', value: keyword.label }],
        },
      ],
    });
  }

  items.push({
    type: 'element',
    tagName: 'li',
    properties: {},
    children: [
      {
        type: 'element',
        tagName: 'a',
        properties: {
          className: ['hve-meta-chip', 'hve-meta-chip--all-tags'],
          href: '/docs/tags',
        },
        children: [{ type: 'text', value: 'All tags' }],
      },
    ],
  });

  return {
    type: 'element',
    tagName: 'div',
    properties: {
      className: ['hve-doc-meta'],
      role: 'group',
      'aria-label': 'Page topics and keywords',
    },
    children: [
      {
        type: 'element',
        tagName: 'ul',
        properties: { className: ['hve-doc-meta-list'] },
        children: items,
      },
    ],
  };
}

function buildHeaderChildren(h1Node, readingTimeNode, metaBandNode, extraChildren = []) {
  const topRow = {
    type: 'element',
    tagName: 'div',
    properties: { className: ['hve-doc-header-top'] },
    children: [h1Node, readingTimeNode],
  };
  return [
    topRow,
    ...extraChildren,
    ...(metaBandNode ? [metaBandNode] : []),
  ];
}

export default function rehypeReadingTime() {
  return (tree, file) => {
    const minutes = file?.data?.hveReadingMinutes;
    const frontMatter = file?.data?.frontMatter ?? {};
    if (
      typeof minutes !== 'number'
      || !Number.isFinite(minutes)
      || minutes < 1
      || frontMatter.hide_title === true
    ) {
      return;
    }

    const children = tree.children ?? [];
    const readingTimeNode = createReadingTimeNode(minutes);
    const metaBandNode = createMetaBandNode(file?.data?.hveHeaderMeta);

    // Docusaurus contentTitle wraps an authored top-level # H1 inside an
    // mdxJsxFlowElement <header>. Enhance that header in place so we never
    // nest <header> inside <header>.
    for (let index = 0; index < children.length; index += 1) {
      const node = children[index];
      if ((isJsxTag(node, 'header') || isElementTag(node, 'header')) && containsH1(node)) {
        const h1Index = node.children.findIndex(
          (child) => isElementTag(child, 'h1') || isJsxTag(child, 'h1'),
        );
        const h1Node = node.children[h1Index];
        const remaining = node.children.filter((_, idx) => idx !== h1Index);
        if (isJsxTag(node, 'header')) {
          addJsxClass(node, 'hve-doc-header');
        } else {
          addElementClass(node, 'hve-doc-header');
        }
        node.children = buildHeaderChildren(h1Node, readingTimeNode, metaBandNode, remaining);
        return;
      }
      if (isElementTag(node, 'h1')) {
        children[index] = {
          type: 'element',
          tagName: 'header',
          properties: { className: ['hve-doc-header'] },
          children: buildHeaderChildren(node, readingTimeNode, metaBandNode),
        };
        return;
      }
    }

    // Structured records without an authored H1 rely on frontMatter.title.
    // Emit the header and set file.data.contentTitle so DocItem/Content skips
    // rendering a duplicate synthetic H1.
    const frontMatterTitle = typeof frontMatter.title === 'string'
      ? frontMatter.title.trim()
      : '';
    if (!frontMatterTitle) {
      return;
    }

    const h1Node = {
      type: 'element',
      tagName: 'h1',
      properties: {},
      children: [{ type: 'text', value: frontMatterTitle }],
    };

    const headerNode = {
      type: 'element',
      tagName: 'header',
      properties: { className: ['hve-doc-header'] },
      children: buildHeaderChildren(h1Node, readingTimeNode, metaBandNode),
    };

    let insertIndex = 0;
    while (insertIndex < children.length && children[insertIndex]?.type === 'mdxjsEsm') {
      insertIndex += 1;
    }
    children.splice(insertIndex, 0, headerNode);
    file.data.contentTitle = frontMatterTitle;
  };
}
