// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import Layout from '@theme/Layout';
import Link from '@docusaurus/Link';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import HeroSection from '../components/HeroSection';
import { CardGrid } from '../components/Cards';
import PackageCard from '../components/PackageCards';
import { taskEntries, secondaryLinks } from '../data/hubCards';
import type { PackageCardData } from '../data/packageCards';
import { labelRegistry } from '../data/labelRegistry';
import styles from './styles.module.css';

export default function Home(): React.ReactElement {
  const { siteConfig } = useDocusaurusContext();
  const packageCards = (siteConfig.customFields?.packageCards
    ?? []) as PackageCardData[];

  return (
    <Layout
      title={labelRegistry.hveCore}
      description="Plan a change in GitHub Copilot and review the result against your team's standards."
    >
      <main className={styles.homeMain}>
        <HeroSection
          eyebrow="Hypervelocity Engineering"
          title={labelRegistry.hveCore}
          subtitle="Plan a change in GitHub Copilot and review the result against your team's standards."
          cta={[
            {
              label: 'Install HVE Core',
              href: '/docs/getting-started/install',
              primary: true,
            },
            {
              label: 'See the workflow',
              href: '/docs/rpi/rpi-workflow-canvas#answer-a-decision',
            },
          ]}
          note={(
            <>
              HVE Core changes quickly. The default plugin follows <code>main</code> without a release gate.
            </>
          )}
          showExample
        />

        <section
          className={styles.taskSection}
          aria-labelledby="tasks-title"
        >
          <h2 id="tasks-title" className={styles.sectionTitle}>
            {labelRegistry.whatDoYouWantToDo}
          </h2>
          <ul className={styles.taskGrid}>
            {taskEntries.map((entry) => (
              <li key={entry.href} className={styles.taskItem}>
                <span className={styles.taskEyebrow}>{entry.supertitle}</span>
                <h3 className={styles.taskHeading}>
                  <Link to={entry.href} className={styles.taskLink}>
                    {entry.title}
                  </Link>
                </h3>
                <p className={styles.taskDescription}>{entry.description}</p>
              </li>
            ))}
          </ul>
          <nav
            className={styles.secondaryNav}
            aria-label="Additional documentation links"
          >
            <ul className={styles.secondaryLinks}>
              {secondaryLinks.map((item) => (
                <li key={item.href}>
                  <Link to={item.href} className={styles.secondaryLink}>
                    {item.label}
                  </Link>
                </li>
              ))}
            </ul>
          </nav>
        </section>

        <section
          className={styles.packagesSection}
          aria-labelledby="packages-title"
        >
          <h2 id="packages-title" className={styles.sectionTitle}>
            {labelRegistry.packages}
          </h2>
          <p className={styles.sectionDescription}>
            Install All for the core catalog, or combine focused packages for
            your team. Opt-in experimental skills live in their own package.
          </p>
          <CardGrid>
            {packageCards.map((card) => (
              <PackageCard key={card.name} {...card} />
            ))}
          </CardGrid>
        </section>
      </main>
    </Layout>
  );
}
