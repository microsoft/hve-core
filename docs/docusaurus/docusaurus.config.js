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
import remarkReadingTime from './plugins/remark-reading-time.mjs';
import rehypeTableScope from './plugins/rehype-table-scope.mjs';
import rehypeReadingTime from './plugins/rehype-reading-time.mjs';
import { deriveDocDescription, deriveDocTags } from './plugins/doc-metadata.mjs';
import { loadSlideBundles } from './scripts/slide-bundles.cjs';

const DOCS_ROOT = path.resolve(__dirname, '..');

// Landing pages whose sidebar label is "Overview". Accessible names are derived
// as "Overview: <doc.title>" (WCAG 2.5.3), and top-level Overview pages derive
// their pagination_label from their H1 heading.
const OVERVIEW_DOC_IDS = new Set([
  'agents/README',
  'agents/code-review/README',
  'agents/rai-planning/README',
  'agents/security/README',
  'agents/sssc-planning/README',
  'architecture/README',
  'contributing/README',
  'customization/README',
  'demo-material/README',
  'design-thinking/README',
  'getting-started/README',
  'getting-started/methods/README',
  'hve-guide/README',
  'planning/README',
  'reference/README',
  'rpi/README',
  'security/README',
  'templates/README',
]);

// Non-default sidebar labels where the sidebar text intentionally differs from H1.
const SIDEBAR_LABEL_OVERRIDES = {
  'agents/accessibility/coverage-matrix': 'Coverage Matrix',
  'agents/code-review/canvas': 'Canvas',
  'demo-material/v2-migration': 'v2 Migration Runbook',
  'templates/skill-security-model-template': 'Skill Security Model Template',
};

// Explicit pagination labels where the page H1 is a template placeholder.
const DOC_PAGINATION_OVERRIDES = {
  'templates/skill-security-model-template': 'Skill Security Model Template',
};

// Curated document sequences where reading order differs from README-first path order.
// Positions are 0-indexed (README at 0) so nested _category_.json positions
// (such as Setup Methods at position 10) sort natively inside defaultSidebarItemsGenerator.
const CURATED_DOC_ORDER = {
  'getting-started': [
    'getting-started/README',
    'getting-started/install',
    'getting-started/packages',
    'getting-started/package-migration',
    'getting-started/first-workflow',
    'getting-started/first-research',
    'getting-started/mcp-configuration',
    'getting-started/troubleshooting',
    'getting-started/tts-voiceover',
    'getting-started/accessibility-planner',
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
    'templates/full-review-output-format',
  ],
  contributing: [
    'contributing/README',
    'contributing/accessibility-manual-validation',
    'contributing/ai-artifacts-common',
    'contributing/instructions',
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

const DOC_SIDEBAR_POSITIONS = new Map(
  Object.values(CURATED_DOC_ORDER).flatMap((docIds) =>
    docIds.map((docId, index) => [docId, index]),
  ),
);

// Preserve existing public tag routes without per-page publication frontmatter.
// Directories whose pages share one tag set are grouped here.
const DIRECTORY_TAG_OVERRIDES = {
  'agents/accessibility': ['agents', 'accessibility'],
  'agents/security': ['agents', 'security'],
  'agents/sssc-planning': ['agents', 'security'],
};

// Individual tag overrides for pages with distinct tag sets.
const DOC_TAG_OVERRIDES = {
  'agents/code-review/README': ['agents', 'code-review', 'coding-standards'],
  'agents/code-review/canvas': ['agents'],
  'agents/code-review/language-skills': ['agents', 'code-review', 'skills', 'coding-standards'],
  'agents/rai-planning/README': ['agents', 'rai-planning'],
  'agents/rai-planning/agent-overview': ['rai-planning', 'architecture', 'reference'],
  'agents/rai-planning/entry-modes': ['rai-planning', 'how-to'],
  'agents/rai-planning/handoff-pipeline': ['rai-planning', 'concepts', 'handoff'],
  'agents/rai-planning/phase-reference': ['rai-planning', 'reference', 'phases'],
  'agents/rai-planning/why-rai-planning': ['rai-planning', 'responsible-ai', 'concepts'],
  'planning/brds/sssc-planner-security-brd': ['security', 'supply-chain', 'planning'],
  'planning/prds/sssc-planner': ['security', 'supply-chain', 'planning'],
};

function enrichDocForSidebar(doc) {
  const curatedPosition = DOC_SIDEBAR_POSITIONS.get(doc.id);
  const sidebarPosition =
    doc.sidebarPosition !== undefined
      ? doc.sidebarPosition
      : curatedPosition !== undefined
        ? curatedPosition
        : doc.id === 'README' || doc.id.endsWith('/README')
          ? 0
          : undefined;

  const isOverview = OVERVIEW_DOC_IDS.has(doc.id);
  const labelOverride = isOverview ? 'Overview' : SIDEBAR_LABEL_OVERRIDES[doc.id];
  const needsCustomProps = isOverview && !doc.frontMatter?.sidebar_custom_props?.accessibleName;

  if (
    sidebarPosition === doc.sidebarPosition &&
    (!labelOverride || doc.frontMatter?.sidebar_label) &&
    !needsCustomProps
  ) {
    return doc;
  }

  return {
    ...doc,
    ...(sidebarPosition !== undefined ? { sidebarPosition } : {}),
    frontMatter: {
      ...doc.frontMatter,
      ...(labelOverride && !doc.frontMatter?.sidebar_label ? { sidebar_label: labelOverride } : {}),
      ...(needsCustomProps
        ? {
            sidebar_custom_props: {
              ...doc.frontMatter?.sidebar_custom_props,
              accessibleName: `Overview: ${doc.title}`,
            },
          }
        : {}),
    },
  };
}

const packageCards = loadPackageCards(
  path.resolve(__dirname, '../../.github/plugin/marketplace.json'),
);

// Light-theme token colors raised to at least 4.5:1 against the #f6f8fb code block background.
const accessibleTokenColors = [
  ['comment', '#505050'],
  ['url', '#00756f'],
  ['string', '#c9105f'],
];

const accessibleGithubPrismTheme = {
  ...prismThemes.github,
  plain: {
    ...prismThemes.github.plain,
    color: '#182331',
    backgroundColor: '#f6f8fb',
  },
  styles: prismThemes.github.styles.map((entry) => {
    const match = accessibleTokenColors.find(([type]) => entry.types.includes(type));
    return match ? { ...entry, style: { ...entry.style, color: match[1] } } : entry;
  }),
};

const accessibleDarkPrismTheme = {
  ...prismThemes.dracula,
  plain: {
    ...prismThemes.dracula.plain,
    color: '#e8eef5',
    backgroundColor: '#161e2a',
  },
};

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: labelRegistry.hveCore,
  tagline: "Plan a change in GitHub Copilot and review the result against your team's standards.",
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
      const overrideTags = DOC_TAG_OVERRIDES[docId] ?? DIRECTORY_TAG_OVERRIDES[path.posix.dirname(docId)];
      const existingTags = result.frontMatter.tags ?? overrideTags;
      const derivedTags = deriveDocTags(docId, params.fileContent, existingTags);
      const derivedDescription = !result.frontMatter.description
        ? deriveDocDescription(params.fileContent)
        : undefined;
      const explicitPaginationLabel = DOC_PAGINATION_OVERRIDES[docId];
      const isTopLevelOverview = OVERVIEW_DOC_IDS.has(docId) && docId.split('/').length === 2;
      const needsPaginationLabel =
        (Boolean(explicitPaginationLabel) || isTopLevelOverview) &&
        !result.frontMatter.pagination_label;
      if (!derivedTags?.length && !derivedDescription && !needsPaginationLabel) {
        return result;
      }
      const frontMatter = { ...result.frontMatter };
      if (derivedTags?.length && !frontMatter.tags) {
        frontMatter.tags = derivedTags;
      }
      if (derivedDescription && !frontMatter.description) {
        frontMatter.description = derivedDescription;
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
            return defaultSidebarItemsGenerator({
              ...args,
              docs: args.docs.map(enrichDocForSidebar),
            });
          },
          showLastUpdateTime: true,
          showLastUpdateAuthor: true,
          editUrl: ({ docPath }) =>
            `https://github.com/microsoft/hve-core/tree/main/docs/${docPath}`,
          remarkPlugins: [remarkGithubAlert, remarkDirective, remarkTableCaption, remarkReadingTime],
          rehypePlugins: [rehypeTableScope, rehypeReadingTime],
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
        ignoreCssSelectors: ['.hve-reading-time', '.hve-doc-meta'],
      }),
    ],
  ],

  themeConfig:
    /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      image: 'img/microsoft-logo.svg',
      announcementBar: {
        id: 'release-v4-0-0',
        isCloseable: true,
        content:
          'HVE Core v4.0.0 is available. Read the <a href="https://github.com/microsoft/hve-core/releases/tag/v4.0.0">v4.0.0 release notes</a> or check the <a href="/hve-core/docs/getting-started/package-migration">migration guide</a>.',
      },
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
            to: '/docs/getting-started/',
            label: labelRegistry.gettingStarted,
            position: 'left',
          },
          {
            to: '/docs/rpi/',
            label: labelRegistry.rpiWorkflow,
            position: 'left',
          },
          {
            type: 'dropdown',
            label: labelRegistry.topics,
            position: 'left',
            items: [
              { label: labelRegistry.domainWorkflows, to: '/docs/agents/' },
              { label: labelRegistry.teamAdoption, to: '/docs/customization/team-adoption' },
              { label: 'Skills', to: '/docs/reference/skills/' },
              { label: labelRegistry.plugins, to: '/docs/plugins/hve-core' },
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
              { label: labelRegistry.rpiWorkflow, to: '/docs/rpi/' },
              { label: labelRegistry.domainWorkflows, to: '/docs/agents/' },
              { label: labelRegistry.teamAdoption, to: '/docs/customization/team-adoption' },
              { label: labelRegistry.plugins, to: '/docs/plugins/hve-core' },
              { label: 'Skills', to: '/docs/reference/skills/' },
            ],
          },
          {
            title: labelRegistry.resources,
            items: [
              { label: labelRegistry.accessibility, to: '/accessibility/' },
              { label: 'Report an accessibility issue', href: 'https://github.com/microsoft/hve-core/issues/new?labels=accessibility' },
              { label: 'Contributing', to: '/docs/contributing/' },
              { label: labelRegistry.security, to: '/docs/security/' },
              { label: 'Governance', href: 'https://github.com/microsoft/hve-core/blob/main/GOVERNANCE.md' },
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
        copyright: `© Microsoft ${new Date().getFullYear()}. ${labelRegistry.hveCore}.`,
      },
      prism: {
        theme: accessibleGithubPrismTheme,
        darkTheme: accessibleDarkPrismTheme,
      },
    }),
};

export default config;
