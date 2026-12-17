// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React, { useEffect, useId, useState } from 'react';
import Link from '@docusaurus/Link';
import styles from './styles.module.css';

export interface CtaLink {
  label: string;
  href: string;
  primary?: boolean;
}

interface HeroSectionProps {
  eyebrow?: string;
  title: string;
  subtitle: string;
  cta?: CtaLink[];
  note?: React.ReactNode;
  showExample?: boolean;
}

type PolicyChoice = 'new' | 'all';

const POLICY_OUTCOMES: Record<PolicyChoice, string> = {
  new: 'Record the existing exceptions, fail only new gaps, and remove each exception when its folder gets a README.',
  all: 'Fill the existing gaps before turning on the check.',
};

function ReadmePolicyPanel(): React.ReactElement {
  const [isHydrated, setIsHydrated] = useState(false);
  const [policy, setPolicy] = useState<PolicyChoice>('new');
  const radioGroupName = useId();

  useEffect(() => {
    setIsHydrated(true);
  }, []);

  return (
    <div className={styles.case}>
      <div className={styles.caseBar}>
        <span className={styles.caseTitle}>README policy</span>
        <span className={styles.caseTag}>Example</span>
      </div>
      <div className={styles.caseBody}>
        <p className={styles.caseEyebrow}>Plan · Decision</p>
        <h2 className={styles.caseHeading}>Some docs folders lack a README.</h2>
        <p className={styles.caseCopy}>
          A new check would fail on existing top-level documentation folders. Choose how to handle them before approving the plan.
        </p>
        {isHydrated ? (
          <div className={styles.interactivePolicy}>
            <fieldset className={styles.fieldset}>
              <legend className={styles.legend}>Which gaps should fail the build?</legend>
              <label className={styles.radioOption}>
                <input
                  type="radio"
                  name={radioGroupName}
                  value="new"
                  checked={policy === 'new'}
                  onChange={() => setPolicy('new')}
                  className={styles.radioInput}
                />
                <span>Only new gaps</span>
              </label>
              <label className={styles.radioOption}>
                <input
                  type="radio"
                  name={radioGroupName}
                  value="all"
                  checked={policy === 'all'}
                  onChange={() => setPolicy('all')}
                  className={styles.radioInput}
                />
                <span>Any missing README</span>
              </label>
            </fieldset>
            <div className={styles.result} aria-live="polite" aria-atomic="true">
              <p className={styles.resultText}>
                <strong>Proposed plan:</strong> {POLICY_OUTCOMES[policy]}
              </p>
            </div>
          </div>
        ) : null}
        <div
          className={isHydrated ? styles.printOnlyOutcomes : styles.staticOutcomes}
        >
          <p className={styles.outcomesHeading}>Which gaps should fail the build?</p>
          <p className={styles.resultText}>
            <strong>Only new gaps:</strong> {POLICY_OUTCOMES.new}
          </p>
          <p className={styles.resultText}>
            <strong>Any missing README:</strong> {POLICY_OUTCOMES.all}
          </p>
        </div>
        <Link
          to="/docs/rpi/rpi-workflow-canvas#answer-a-decision"
          className={styles.caseLink}
        >
          See this decision in the canvas
        </Link>
      </div>
    </div>
  );
}

export default function HeroSection({
  eyebrow,
  title,
  subtitle,
  cta,
  note,
  showExample = false,
}: HeroSectionProps): React.ReactElement {
  return (
    <section
      className={`${styles.hero} ${showExample ? styles.heroSplit : ''}`}
      aria-labelledby="hero-title"
    >
      <div className={styles.heroContent} data-hero-copy="">
        {eyebrow && <p className={styles.eyebrow}>{eyebrow}</p>}
        <h1 id="hero-title" className={styles.heroTitle}>{title}</h1>
        <p className={styles.heroSubtitle}>{subtitle}</p>
        {cta && cta.length > 0 && (
          <div className={styles.heroCta}>
            {cta.map((link) => (
              <Link
                key={link.href}
                to={link.href}
                className={link.primary ? styles.heroCtaPrimary : styles.heroCtaSecondary}
              >
                {link.label}
              </Link>
            ))}
          </div>
        )}
        {note && <p className={styles.heroNote}>{note}</p>}
      </div>
      {showExample && <ReadmePolicyPanel />}
    </section>
  );
}
