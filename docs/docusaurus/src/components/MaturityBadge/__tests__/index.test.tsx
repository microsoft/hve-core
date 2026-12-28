// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { describe, it, expect, jest } from '@jest/globals';
import React from 'react';
import { act, fireEvent, render, screen } from '@testing-library/react';
import '@testing-library/jest-dom/jest-globals';
import { axe, toHaveNoViolations } from 'jest-axe';
import MaturityBadge, { normalizeMaturity } from '../index';

expect.extend(toHaveNoViolations);

describe('normalizeMaturity', () => {
  it('converts lowercase YAML string to Title-case', () => {
    expect(normalizeMaturity('preview')).toBe('Preview');
    expect(normalizeMaturity('experimental')).toBe('Experimental');
  });

  it('returns Unknown for invalid, empty, or missing values (Fallback Pattern)', () => {
    expect(normalizeMaturity('unknown')).toBe('Unknown');
    expect(normalizeMaturity('typo')).toBe('Unknown');
    expect(normalizeMaturity('')).toBe('Unknown');
  });

  it('logs a warning in dev environment for unknown values (Guardrail Pattern)', () => {
    const originalEnv = process.env.NODE_ENV;
    process.env.NODE_ENV = 'development';
    const consoleSpy = jest.spyOn(console, 'warn').mockImplementation(() => {});

    normalizeMaturity('invalid-yaml-value');

    expect(consoleSpy).toHaveBeenCalledWith(
      expect.stringContaining('Unrecognized maturity value')
    );

    consoleSpy.mockRestore();
    process.env.NODE_ENV = originalEnv;
  });
});

describe('MaturityBadge', () => {
  it.each([
    ['preview', 'Preview', 'maturityPreview'],
    ['experimental', 'Opt-in experimental', 'maturityExperimental'],
  ] as const)(
    'renders the %s maturity badge with correct class and tooltip',
    (input, expectedText, expectedClass) => {
      render(<MaturityBadge maturity={input} href="/docs/maturity" />);

      const badgeLink = screen.getByText(expectedText);
      expect(badgeLink).toBeInTheDocument();

      const wrapper = badgeLink.parentElement;
      expect(wrapper).toHaveClass('badgeWrapper', expectedClass);

      const tooltip = screen.getByRole('tooltip');
      expect(tooltip).toBeInTheDocument();
    },
  );

  it('renders the Unknown fallback UI for unrecognized values', () => {
    const consoleSpy = jest.spyOn(console, 'warn').mockImplementation(() => {});

    render(
      <MaturityBadge
        maturity="completely-invalid"
        href="/docs/maturity"
      />,
    );

    const badgeLink = screen.getByText('Unknown');
    expect(badgeLink).toBeInTheDocument();

    const wrapper = badgeLink.parentElement;
    expect(wrapper).toHaveClass('badgeWrapper', 'maturityUnknown');

    expect(screen.getByRole('tooltip')).toHaveTextContent('This maturity level is not recognized');

    consoleSpy.mockRestore();
  });

  it('renders as an anchor tag when href is provided', () => {
    render(<MaturityBadge maturity="preview" href="/docs/maturity" />);
    const link = screen.getByRole('link');
    expect(link.tagName.toLowerCase()).toBe('a');
    expect(link).toHaveAttribute('href', '/docs/maturity');
  });

  it('exposes the glossary as the trigger description', () => {
    render(<MaturityBadge maturity="preview" href="/docs/maturity" />);
    const trigger = screen.getByRole('link');
    const tooltip = screen.getByRole('tooltip');

    expect(trigger).toHaveAttribute('aria-describedby', tooltip.id);
  });

  it('dismisses the tooltip with Escape and resets after focus leaves', () => {
    render(<MaturityBadge maturity="preview" href="/docs/maturity" />);
    const trigger = screen.getByRole('link');
    const tooltip = screen.getByRole('tooltip');

    act(() => trigger.focus());
    fireEvent.keyDown(trigger, { key: 'Escape' });

    expect(trigger).toHaveFocus();
    expect(tooltip).toHaveClass('tooltipDismissed');

    act(() => trigger.blur());
    act(() => trigger.focus());
    expect(tooltip).not.toHaveClass('tooltipDismissed');
  });

  it('has no accessibility violations', async () => {
    const { container } = render(
      <MaturityBadge maturity="preview" href="/docs/maturity" />,
    );
    const results = await axe(container, {
      rules: { region: { enabled: false } },
    });
    expect(results).toHaveNoViolations();
  });
});
