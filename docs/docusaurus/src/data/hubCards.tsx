// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import {
  GettingStartedIcon,
  AgentsPromptsIcon,
  InstructionsSkillsIcon,
  WorkflowsIcon,
  DesignThinkingIcon,
  TemplatesExamplesIcon,
  VsCodeExtensionIcon,
  SlidesIcon,
} from '../components/Icons/index.tsx';
import { labelRegistry } from '../data/labelRegistry.ts';

export interface TaskEntryData {
  supertitle: string;
  title: string;
  href: string;
  description: string;
}

export interface SecondaryLinkData {
  label: string;
  href: string;
}

export interface IconCardData {
  icon: React.ReactNode;
  supertitle: string;
  title: string;
  href: string;
  description: string;
}

export interface BoxCardData {
  title: string;
  description: string;
  links: { label: string; href: string }[];
  icon?: string;
}

export const taskEntries: TaskEntryData[] = [
  {
    supertitle: labelRegistry.plan,
    title: labelRegistry.planAChange,
    href: '/docs/getting-started/first-workflow',
    description:
      'Inspect your project layout, settle open questions, and save a reviewable plan before editing files.',
  },
  {
    supertitle: labelRegistry.review,
    title: labelRegistry.takeChangeThroughReview,
    href: '/docs/rpi/',
    description:
      'Carry an approved plan through implementation, fresh-context review, and follow-up.',
  },
  {
    supertitle: labelRegistry.teamAdoption,
    title: labelRegistry.shareTeamStandards,
    href: '/docs/customization/team-adoption',
    description:
      'Set shared repository plugin defaults, decide which rules to own, and onboard your team.',
  },
];

export const secondaryLinks: SecondaryLinkData[] = [
  {
    label: 'Compare install routes',
    href: '/docs/getting-started/install#choose-an-install-route',
  },
  {
    label: 'Research a repository',
    href: '/docs/getting-started/first-research',
  },
  {
    label: 'Workflows',
    href: '/docs/agents/',
  },
  {
    label: 'Instructions',
    href: '/docs/reference/instructions/',
  },
  {
    label: 'Skills',
    href: '/docs/reference/skills/',
  },
  {
    label: 'Contribute',
    href: '/docs/contributing/',
  },
];

export const iconCards: IconCardData[] = [
  {
    icon: <GettingStartedIcon />,
    supertitle: labelRegistry.gettingStarted,
    title: labelRegistry.setUpHveCore,
    href: '/docs/getting-started/',
    description: 'Install HVE Core and run your first workflow.',
  },
  {
    icon: <VsCodeExtensionIcon />,
    supertitle: labelRegistry.install,
    title: labelRegistry.vsCodeExtension,
    href: 'https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core',
    description: 'Install the published VS Code extension with release attestations.',
  },
  {
    icon: <DesignThinkingIcon />,
    supertitle: labelRegistry.hveGuide,
    title: labelRegistry.projectLifecycle,
    href: '/docs/hve-guide/',
    description: 'Project lifecycle stages and role guides.',
  },
  {
    icon: <WorkflowsIcon />,
    supertitle: labelRegistry.rpiWorkflow,
    title: labelRegistry.researchPlanImplement,
    href: '/docs/rpi/',
    description: 'Plan, implement, and review changes with durable tracking artifacts.',
  },
  {
    icon: <AgentsPromptsIcon />,
    supertitle: labelRegistry.workflows,
    title: labelRegistry.chooseAWorkflow,
    href: '/docs/agents/',
    description: 'Pick domain workflows for delivery, planning, and trust and safety.',
  },
  {
    icon: <InstructionsSkillsIcon />,
    supertitle: labelRegistry.architecture,
    title: labelRegistry.systemDesign,
    href: '/docs/architecture/',
    description: 'Plugin sources, artifact contracts, and repository validation.',
  },
  {
    icon: <TemplatesExamplesIcon />,
    supertitle: labelRegistry.templates,
    title: labelRegistry.reusablePatterns,
    href: '/docs/templates/',
    description: 'Starting templates for ADRs, code reviews, and security models.',
  },
  {
    icon: <SlidesIcon />,
    supertitle: labelRegistry.slides,
    title: labelRegistry.presentationDecks,
    href: '/slides/',
    description: 'Browse and download standalone HVE Core presentations.',
  },
];

export const boxCards: BoxCardData[] = [
  {
    icon: '/img/icons/i_quickstart.svg',
    title: labelRegistry.quickStart,
    description: 'Install and run a first plan',
    links: [
      { label: 'Installation guide', href: '/docs/getting-started/' },
      { label: 'Your first workflow', href: '/docs/getting-started/first-workflow' },
      { label: 'Browse templates', href: '/docs/templates/' },
    ],
  },
  {
    icon: '/img/icons/i_build-ai.svg',
    title: labelRegistry.buildWithAi,
    description: 'Apply team standards in Copilot',
    links: [
      { label: 'Choose a workflow', href: '/docs/agents/' },
      { label: 'Write instructions', href: '/docs/customization/' },
      { label: 'Architecture', href: '/docs/architecture/' },
    ],
  },
  {
    icon: '/img/icons/i_plan-architect.svg',
    title: labelRegistry.planAndArchitect,
    description: 'Structure work before coding',
    links: [
      { label: 'Explore and specify', href: '/docs/hve-guide/' },
      { label: 'RPI workflow', href: '/docs/rpi/' },
      { label: 'Architecture patterns', href: '/docs/architecture/' },
    ],
  },
  {
    icon: '/img/icons/i_customize.svg',
    title: labelRegistry.customizeAndExtend,
    description: 'Tailor HVE Core to your team',
    links: [
      { label: 'Choose a workflow', href: '/docs/agents/' },
      { label: 'Skill packages', href: '/docs/customization/' },
      { label: 'Template library', href: '/docs/templates/' },
    ],
  },
];
