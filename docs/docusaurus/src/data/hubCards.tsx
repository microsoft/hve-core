// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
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
      'Implement the approved plan, then review the changes in a fresh session.',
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
    label: labelRegistry.domainWorkflows,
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
