// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React, { useId, useState } from 'react';
import Link from '@docusaurus/Link';
import styles from './styles.module.css';

export type KnownMaturity = 'Preview' | 'Experimental';
export type MaturityLevel = KnownMaturity | 'Unknown';

export interface MaturityDefinition {
  label: string;
  glossary: string;
  className: string;
}

export const MATURITY_DEFINITIONS: Record<KnownMaturity, MaturityDefinition> = {
  Preview: {
    label: 'Preview',
    glossary: 'Available for early adoption and testing, and subject to change.',
    className: styles.maturityPreview,
  },
  Experimental: {
    label: 'Opt-in experimental',
    glossary: 'Opt-in experimental skills excluded from the default bundle. Review before use.',
    className: styles.maturityExperimental,
  },
};

export const UNKNOWN_MATURITY_DEFINITION: MaturityDefinition = {
  label: 'Unknown',
  glossary: 'This maturity level is not recognized. Check the package manifest.',
  className: styles.maturityUnknown,
};

/**
 * Normalize external maturity strings. Includes a dev-only guardrail.
 */
export function normalizeMaturity(rawMaturity: string): MaturityLevel {
  if (!rawMaturity || typeof rawMaturity !== 'string') return 'Unknown';

  const normalized = rawMaturity.toLowerCase().trim();
  if (normalized === 'preview') return 'Preview';
  if (normalized === 'experimental') return 'Experimental';

  if (process.env.NODE_ENV === 'development') {
    console.warn(
      `[MaturityBadge] Unrecognized maturity value: "${rawMaturity}". Falling back to Unknown.`
    );
  }
  return 'Unknown';
}

interface MaturityBadgeProps {
  maturity: string;
  size?: 'sm' | 'md';
  href: string;
}

export default function MaturityBadge({
  maturity,
  size = 'sm',
  href,
}: MaturityBadgeProps): React.ReactElement {
  const normalized = normalizeMaturity(maturity);
  const config = normalized === 'Unknown'
    ? UNKNOWN_MATURITY_DEFINITION
    : MATURITY_DEFINITIONS[normalized];
  const tooltipId = useId();
  const [isTooltipDismissed, setIsTooltipDismissed] = useState(false);

  return (
    <span
      className={`${styles.badgeWrapper} ${config.className} ${size === 'md' ? styles.maturityBadgeMd : ''}`}
    >
      <Link
        to={href}
        className={styles.badgeLink}
        aria-describedby={tooltipId}
        onBlur={() => setIsTooltipDismissed(false)}
        onFocus={() => setIsTooltipDismissed(false)}
        onKeyDown={(event) => {
          if (event.key === 'Escape') {
            setIsTooltipDismissed(true);
          }
        }}
        onMouseEnter={() => setIsTooltipDismissed(false)}
        onMouseLeave={() => setIsTooltipDismissed(false)}
      >
        {config.label}
      </Link>
      <span
        id={tooltipId}
        role="tooltip"
        className={`${styles.tooltip} ${isTooltipDismissed ? styles.tooltipDismissed : ''}`}
      >
        {config.glossary}
      </span>
    </span>
  );
}
