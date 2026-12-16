// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// @ts-check
import { themes as prismThemes } from 'prism-react-renderer';
import remarkGithubAlert from 'remark-github-blockquote-alert';
import remarkDirective from 'remark-directive';
import * as path from 'path';
import { labelRegistry } from './src/data/labelRegistry';
import { loadPackageCards } from './src/data/pluginManifestCards';
import remarkTableCaption from './plugins/remark-table-caption.mjs';
import rehypeTableScope from './plugins/rehype-table-scope.mjs';
import { loadSlideBundles } from './scripts/slide-bundles.cjs';

const DOCS_ROOT = path.resolve(__dirname, '..');

// Non-default sidebar labels and Overview accessible names (WCAG 2.5.3).
const SIDEBAR_DOC_OVERRIDES = {
  'agents/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Agent Systems Catalog' } },
  'agents/accessibility/coverage-matrix': { label: 'Coverage Matrix' },
  'agents/code-review/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Code Review' } },
  'agents/code-review/canvas': { label: 'Canvas' },
  'agents/rai-planning/README': { label: 'Overview', customProps: { accessibleName: 'Overview: RAI Planning' } },
  'agents/security/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Security Planning' } },
  'agents/sssc-planning/README': { label: 'Overview', customProps: { accessibleName: 'Overview: SSSC Planning' } },
  'architecture/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Architecture Overview' } },
  'contributing/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Contributing AI Artifacts' } },
  'customization/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Customizing HVE Core' } },
  'demo-material/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Demo Material' } },
  'demo-material/v2-migration': { label: 'v2 Migration Runbook' },
  'design-thinking/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Design Thinking Guide' } },
  'getting-started/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Getting Started with HVE Core' } },
  'getting-started/methods/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Setup Methods' } },
  'hve-guide/README': { label: 'Overview', customProps: { accessibleName: 'Overview: HVE Guide' } },
  'reference/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Reference' } },
  'rpi/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Understanding the RPI Workflow' } },
  'security/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Security Documentation' } },
  'templates/README': { label: 'Overview', customProps: { accessibleName: 'Overview: Templates' } },
  'templates/skill-security-model-template': { label: 'Skill Security Model Template' },
};

// Curated sibling order where navigation order differs from README-first path order.
const SIDEBAR_SIBLING_ORDER = {
  'getting-started': [
    'getting-started/README',
    'getting-started/install',
    'getting-started/packages',
    'getting-started/first-interaction',
    'getting-started/package-migration',
    'getting-started/first-research',
    'getting-started/first-workflow',
    'getting-started/mcp-configuration',
    'getting-started/troubleshooting',
    'getting-started/tts-voiceover',
    'getting-started/accessibility-planner',
    'category:Setup Methods',
    'getting-started/cross-planner-integration',
  ],
  'getting-started/methods': [
    'getting-started/methods/README',
    'getting-started/methods/cli-plugins',
    'getting-started/methods/extension',
    'getting-started/methods/git-ignored',
    'getting-started/methods/peer-clone',
    'getting-started/methods/mounted',
    'getting-started/methods/multi-root',
    'getting-started/methods/submodule',
    'getting-started/methods/codespaces',
    'getting-started/methods/comparison',
  ],
  rpi: [
    'rpi/README',
    'rpi/why-rpi',
    'rpi/context-engineering',
    'rpi/using-together',
    'rpi/rpi-walkthrough',
    'rpi/rpi-workflow-canvas',
  ],
  'hve-guide/lifecycle': [
    'hve-guide/lifecycle/README',
    'hve-guide/lifecycle/setup',
    'hve-guide/lifecycle/discovery',
    'hve-guide/lifecycle/product-definition',
    'hve-guide/lifecycle/decomposition',
    'hve-guide/lifecycle/sprint-planning',
    'hve-guide/lifecycle/implementation',
    'hve-guide/lifecycle/review',
    'hve-guide/lifecycle/delivery',
    'hve-guide/lifecycle/operations',
  ],
  'hve-guide/roles': [
    'hve-guide/roles/README',
    'hve-guide/roles/new-contributor',
    'hve-guide/roles/engineer',
    'hve-guide/roles/tech-lead',
    'hve-guide/roles/tpm',
    'hve-guide/roles/business-program-manager',
    'hve-guide/roles/security-architect',
    'hve-guide/roles/sre-operations',
    'hve-guide/roles/data-scientist',
    'hve-guide/roles/utility',
    'hve-guide/roles/ux-designer',
  ],
  'design-thinking': [
    'design-thinking/README',
    'design-thinking/why-design-thinking',
    'design-thinking/dt-coach',
    'design-thinking/dt-learning-tutor',
    'design-thinking/method-01-scope-conversations',
    'design-thinking/method-02-design-research',
    'design-thinking/method-03-input-synthesis',
    'design-thinking/figma-export',
    'design-thinking/method-04-brainstorming',
    'design-thinking/method-05-user-concepts',
    'design-thinking/method-06-lofi-prototypes',
    'design-thinking/method-07-hifi-prototypes',
    'design-thinking/method-08-test-validate',
    'design-thinking/method-09-iteration-at-scale',
    'design-thinking/dt-rpi-integration',
    'design-thinking/tutorial-handoff-to-rpi',
    'design-thinking/using-together',
  ],
  customization: [
    'customization/README',
    'customization/copilot-otel-metrics',
  ],
  templates: [
    'templates/README',
    'templates/skill-security-model-template',
    'templates/user-journey-template',
    'templates/engineering-fundamentals',
    'templates/standards-review-output-format',
    'templates/full-review-output-format',
  ],
  contributing: [
    'contributing/README',
    'contributing/accessibility-manual-validation',
    'contributing/ai-artifacts-common',
    'contributing/instructions',
    'contributing/prompts',
    'contributing/custom-agents',
    'contributing/skills',
    'contributing/copyright-headers',
    'contributing/hooks',
    'contributing/branch-protection',
    'contributing/release-process',
    'contributing/ROADMAP',
    'contributing/evals-ci',
    'contributing/asset-docs',
    'contributing/validation',
  ],
  architecture: [
    'architecture/README',
    'architecture/ai-artifacts',
    'architecture/workflows',
    'architecture/agentic-workflows',
    'architecture/testing',
  ],
  security: [
    'security/README',
    'security/branch-protection',
    'security/security-model',
    'security/dependency-pinning',
    'security/sbom-verification',
    'security/vex-verification',
    'security/fuzzing',
    'security/dangerous-workflow-detection',
    'security/code-scanning-alert-lifecycle',
  ],
  agents: [
    'agents/README',
    'category:Backlog Management',
    'category:Code Review',
    'category:Project Planning',
    'category:Security',
    'category:SSSC Planning',
    'category:RAI Planning',
    'category:Accessibility',
    'category:Mural',
    'category:Azure DevOps Delivery Workflows',
  ],
  'agents/backlog': [
    'agents/backlog/README',
    'agents/backlog/discovery',
    'agents/backlog/triage',
    'agents/backlog/sprint-planning',
    'agents/backlog/task-planning',
    'agents/backlog/execution',
    'agents/backlog/why-backlog-management',
    'agents/backlog/using-together',
  ],
  'agents/code-review': [
    'agents/code-review/README',
    'agents/code-review/language-skills',
    'agents/code-review/canvas',
  ],
  'agents/project-planning': [
    'agents/project-planning/README',
    'agents/project-planning/brd-prd-builders',
    'agents/project-planning/adr-creation',
    'agents/project-planning/arch-diagram-builder',
    'agents/project-planning/security-plan-creator',
  ],
  'agents/security': [
    'agents/security/README',
    'agents/security/why-security-planning',
    'agents/security/agent-overview',
    'agents/security/entry-modes',
    'agents/security/phase-reference',
    'agents/security/handoff-pipeline',
    'agents/security/sssc-reviewer',
    'agents/security/vex-capability',
  ],
  'agents/sssc-planning': [
    'agents/sssc-planning/README',
    'agents/sssc-planning/why-sssc-planning',
    'agents/sssc-planning/agent-overview',
    'agents/sssc-planning/entry-modes',
    'agents/sssc-planning/phase-reference',
    'agents/sssc-planning/handoff-pipeline',
  ],
  'agents/rai-planning': [
    'agents/rai-planning/README',
    'agents/rai-planning/why-rai-planning',
    'agents/rai-planning/agent-overview',
    'agents/rai-planning/entry-modes',
    'agents/rai-planning/phase-reference',
    'agents/rai-planning/handoff-pipeline',
  ],
};

// Preserve descriptive pagination labels derived from H1 for Overview landing pages.
const OVERVIEW_PAGINATION_DOC_IDS = new Set([
  'agents/README',
  'architecture/README',
  'contributing/README',
  'customization/README',
  'demo-material/README',
  'design-thinking/README',
  'getting-started/README',
  'hve-guide/README',
  'planning/README',
  'reference/README',
  'rpi/README',
  'security/README',
  'templates/README',
]);

const DOC_PAGINATION_OVERRIDES = {
  'templates/skill-security-model-template': 'Skill Security Model Template',
};

// Preserve existing public tag routes without per-page publication frontmatter.
const DOC_TAG_OVERRIDES = {
  'agents/accessibility/accessibility-planner': ['agents', 'accessibility'],
  'agents/accessibility/accessibility-reviewer': ['agents', 'accessibility'],
  'agents/accessibility/coverage-matrix': ['agents', 'accessibility'],
  'agents/code-review/README': ['agents', 'code-review', 'coding-standards'],
  'agents/code-review/canvas': ['agents'],
  'agents/code-review/language-skills': ['agents', 'code-review', 'skills', 'coding-standards'],
  'agents/rai-planning/README': ['agents', 'rai-planning'],
  'agents/rai-planning/agent-overview': ['rai-planning', 'architecture', 'reference'],
  'agents/rai-planning/entry-modes': ['rai-planning', 'how-to'],
  'agents/rai-planning/handoff-pipeline': ['rai-planning', 'concepts', 'handoff'],
  'agents/rai-planning/phase-reference': ['rai-planning', 'reference', 'phases'],
  'agents/rai-planning/why-rai-planning': ['rai-planning', 'responsible-ai', 'concepts'],
  'agents/security/README': ['agents', 'security'],
  'agents/security/agent-overview': ['agents', 'security'],
  'agents/security/entry-modes': ['agents', 'security'],
  'agents/security/handoff-pipeline': ['agents', 'security'],
  'agents/security/phase-reference': ['agents', 'security'],
  'agents/security/sssc-reviewer': ['agents', 'security'],
  'agents/security/vex-capability': ['agents', 'security'],
  'agents/security/why-security-planning': ['agents', 'security'],
  'agents/sssc-planning/README': ['agents', 'security'],
  'agents/sssc-planning/agent-overview': ['agents', 'security'],
  'agents/sssc-planning/entry-modes': ['agents', 'security'],
  'agents/sssc-planning/handoff-pipeline': ['agents', 'security'],
  'agents/sssc-planning/phase-reference': ['agents', 'security'],
  'agents/sssc-planning/why-sssc-planning': ['agents', 'security'],
  'planning/brds/sssc-planner-security-brd': ['security', 'supply-chain', 'planning'],
  'planning/prds/sssc-planner': ['security', 'supply-chain', 'planning'],
};

function sidebarItemKey(item) {
  if (item.type === 'doc') {
    return item.id;
  }
  if (item.type === 'category') {
    return `category:${item.label}`;
  }
  return '';
}

function defaultSidebarSortKey(item) {
  if (item.type === 'doc') {
    const base = item.id.split('/').pop();
    return `${base === 'README' ? '0:' : '1:'}${item.id}.md`;
  }
  if (item.type === 'category') {
    return `1:${item.label.toLowerCase()}`;
  }
  return '2:';
}

function compareStringsOrdinal(left, right) {
  if (left < right) {
    return -1;
  }
  if (left > right) {
    return 1;
  }
  return 0;
}

function inferCategoryGroupKey(category, parentGroupKey) {
  if (category.link?.type === 'doc' && typeof category.link.id === 'string') {
    return path.posix.dirname(category.link.id);
  }
  const firstDoc = (category.items ?? []).find((child) => child.type === 'doc');
  if (firstDoc) {
    return path.posix.dirname(firstDoc.id);
  }
  return `${parentGroupKey}/${category.label}`;
}

function transformSidebarItems(items, groupKey) {
  const mapped = items.map((item) => {
    if (item.type === 'doc') {
      const override = SIDEBAR_DOC_OVERRIDES[item.id];
      if (!override) {
        return item;
      }
      return {
        ...item,
        ...(override.label ? { label: override.label } : {}),
        ...(override.customProps
          ? { customProps: { ...item.customProps, ...override.customProps } }
          : {}),
      };
    }
    if (item.type === 'category') {
      const childGroupKey = inferCategoryGroupKey(item, groupKey);
      return {
        ...item,
        items: transformSidebarItems(item.items ?? [], childGroupKey),
      };
    }
    return item;
  });

  const explicitOrder = SIDEBAR_SIBLING_ORDER[groupKey];
  const orderIndex = explicitOrder
    ? new Map(explicitOrder.map((key, index) => [key, index]))
    : null;

  return [...mapped].sort((left, right) => {
    if (orderIndex) {
      const leftIdx = orderIndex.get(sidebarItemKey(left));
      const rightIdx = orderIndex.get(sidebarItemKey(right));
      if (leftIdx !== undefined && rightIdx !== undefined) {
        return leftIdx - rightIdx;
      }
      if (leftIdx !== undefined) {
        return -1;
      }
      if (rightIdx !== undefined) {
        return 1;
      }
    }
    return compareStringsOrdinal(defaultSidebarSortKey(left), defaultSidebarSortKey(right));
  });
}

const packageCards = loadPackageCards(
  path.resolve(__dirname, '../../.github/plugin/marketplace.json'),
);

// Light-theme token colors raised to at least 4.5:1 against the #f6f8fa code block background.
const accessibleTokenColors = [
  ['comment', '#505050'],
  ['url', '#00756f'],
  ['string', '#c9105f'],
];

const accessibleGithubPrismTheme = {
  ...prismThemes.github,
  styles: prismThemes.github.styles.map((entry) => {
    const match = accessibleTokenColors.find(([type]) => entry.types.includes(type));
    return match ? { ...entry, style: { ...entry.style, color: match[1] } } : entry;
  }),
};

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: labelRegistry.hveCore,
  tagline: 'AI-Driven Software Development Across the Full Lifecycle',
  favicon: 'img/microsoft-logo.svg',

  future: {
    v4: true,
  },

  url: 'https://microsoft.github.io',
  baseUrl: '/hve-core/',

  organizationName: 'microsoft',
  projectName: 'hve-core',

  onBrokenLinks: 'throw',
  // Defaults to 'warn', which let a broken in-page anchor reach a passing build.
  onBrokenAnchors: 'throw',

  customFields: {
    packageCards,
    slideDecks: loadSlideBundles(),
  },

  markdown: {
    format: 'detect',
    mermaid: true,
    async parseFrontMatter(params) {
      const result = await params.defaultParseFrontMatter(params);
      const relPath = path.relative(DOCS_ROOT, params.filePath).replace(/\\/g, '/');
      if (relPath.startsWith('..') || path.isAbsolute(relPath)) {
        return result;
      }
      const docId = relPath.replace(/\.(mdx?)$/i, '');
      const tags = DOC_TAG_OVERRIDES[docId];
      const explicitPaginationLabel = DOC_PAGINATION_OVERRIDES[docId];
      const needsPaginationLabel =
        (Boolean(explicitPaginationLabel) || OVERVIEW_PAGINATION_DOC_IDS.has(docId)) &&
        !result.frontMatter.pagination_label;
      if (!tags && !needsPaginationLabel) {
        return result;
      }
      const frontMatter = { ...result.frontMatter };
      if (tags && !frontMatter.tags) {
        frontMatter.tags = tags;
      }
      if (needsPaginationLabel) {
        if (explicitPaginationLabel) {
          frontMatter.pagination_label = explicitPaginationLabel;
        } else {
          const h1Match = params.fileContent.match(/^#\s+(.+)$/m);
          if (h1Match) {
            frontMatter.pagination_label = h1Match[1].trim();
          }
        }
      }
      return { ...result, frontMatter };
    },
    hooks: {
      onBrokenMarkdownLinks: 'throw',
    },
  },

  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  presets: [
    [
      'classic',
      /** @type {import('@docusaurus/preset-classic').Options} */
      ({
        docs: {
          path: '../',
          exclude: [
            'docusaurus/**',
            'announcements/**',
            '**/_*.{js,jsx,ts,tsx,md,mdx}',
            '**/_*/**',
            '**/*.test.{js,jsx,ts,tsx}',
            '**/__tests__/**',
          ],
          sidebarPath: './sidebars.js',
          async sidebarItemsGenerator({ defaultSidebarItemsGenerator, ...args }) {
            const items = await defaultSidebarItemsGenerator(args);
            return transformSidebarItems(items, args.item.dirName);
          },
          showLastUpdateTime: true,
          showLastUpdateAuthor: true,
          editUrl: ({ docPath }) =>
            `https://github.com/microsoft/hve-core/tree/main/docs/${docPath}`,
          remarkPlugins: [remarkGithubAlert, remarkDirective, remarkTableCaption],
          rehypePlugins: [rehypeTableScope],
        },
        blog: false,
        theme: {
          customCss: './src/css/custom.css',
        },
      }),
    ],
  ],

  themes: [
    '@docusaurus/theme-mermaid',
    [
      '@easyops-cn/docusaurus-search-local',
      /** @type {import("@easyops-cn/docusaurus-search-local").PluginOptions} */
      ({
        hashed: true,
        docsDir: '../',
        indexBlog: false,
        language: ['en'],
        // Disabled: highlighting search terms on the target page injects <mark>
        // elements and auto-scrolls to them, which disrupts screen readers
        // (spurious "highlight" announcements + focus/scroll jumps) with no
        // keyboard affordance to dismiss it.
        highlightSearchTermsOnTargetPage: false,
        explicitSearchResultPath: true,
      }),
    ],
  ],

  themeConfig:
    /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      image: 'img/microsoft-logo.svg',
      colorMode: {
        respectPrefersColorScheme: true,
      },
      mermaid: {
        theme: { light: 'neutral', dark: 'dark' },
      },
      docs: {
        sidebar: {
          hideable: true,
          autoCollapseCategories: true,
        },
      },
      navbar: {
        title: labelRegistry.hveCore,
        logo: {
          alt: 'Microsoft',
          src: 'img/microsoft-logo.svg',
          width: 26,
          height: 26,
        },
        items: [
          {
            type: 'docSidebar',
            sidebarId: 'docsSidebar',
            position: 'left',
            label: labelRegistry.documentation,
          },
          {
            type: 'dropdown',
            label: labelRegistry.topics,
            position: 'left',
            items: [
              { label: labelRegistry.gettingStarted, to: '/docs/getting-started/' },
              { label: labelRegistry.rpiWorkflow, to: '/docs/rpi/' },
              { label: labelRegistry.customizeAndExtend, to: '/docs/customization/' },
              { label: labelRegistry.architecture, to: '/docs/architecture/' },
              { label: labelRegistry.slides, to: '/slides/' },
            ],
          },
          {
            href: 'https://github.com/microsoft/hve-core',
            label: 'GitHub',
            position: 'right',
          },
        ],
      },
      footer: {
        style: 'dark',
        links: [
          {
            title: labelRegistry.documentation,
            items: [
              { label: labelRegistry.gettingStarted, to: '/docs/getting-started/' },
              { label: labelRegistry.hveGuide, to: '/docs/hve-guide/' },
              { label: labelRegistry.rpiWorkflow, to: '/docs/rpi/' },
              { label: labelRegistry.agents, to: '/docs/agents/' },
              { label: labelRegistry.architecture, to: '/docs/architecture/' },
            ],
          },
          {
            title: labelRegistry.resources,
            items: [
              { label: labelRegistry.accessibility, to: '/accessibility/' },
              { label: 'Report an accessibility issue', href: 'https://github.com/microsoft/hve-core/issues/new?labels=accessibility' },
              { label: 'Contributing', to: '/docs/contributing/' },
              { label: labelRegistry.security, to: '/docs/security/' },
              { label: labelRegistry.templates, to: '/docs/templates/' },
              { label: 'Third-party notices', href: 'https://github.com/microsoft/hve-core/blob/main/THIRD-PARTY-NOTICES' },
            ],
          },
          {
            title: labelRegistry.community,
            items: [
              {
                label: 'GitHub',
                href: 'https://github.com/microsoft/hve-core',
              },
            ],
          },
        ],
        copyright: `© Microsoft ${new Date().getFullYear()}. Built with ${labelRegistry.hveCoreExpanded}. Need help? Start with the documentation and the accessibility resources when available.`,
      },
      prism: {
        theme: accessibleGithubPrismTheme,
        darkTheme: prismThemes.dracula,
      },
    }),
};

export default config;
