// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { fireEvent, render, screen } from '@testing-library/react';
import '@testing-library/jest-dom';
import { axe, toHaveNoViolations } from 'jest-axe';
import HeroSection from '..';

expect.extend(toHaveNoViolations);

describe('HeroSection', () => {
  it('renders title and subtitle', () => {
    render(<HeroSection title="Hello World" subtitle="A subtitle" />);
    expect(screen.getByText('Hello World')).toBeInTheDocument();
    expect(screen.getByText('A subtitle')).toBeInTheDocument();
  });

  it('renders title in an h1 element', () => {
    render(<HeroSection title="Heading" subtitle="Sub" />);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Heading');
  });

  it('updates the polite status region when switching README policy radios while keeping focus on the radio', () => {
    const { container } = render(
      <HeroSection title="HVE Core" subtitle="Plan a change" showExample />,
    );

    const newGapsRadio = screen.getByRole('radio', { name: 'Only new gaps' });
    const anyMissingRadio = screen.getByRole('radio', { name: 'Any missing README' });
    const liveRegion = container.querySelector('[aria-live="polite"]');

    expect(newGapsRadio).toBeChecked();
    expect(anyMissingRadio).not.toBeChecked();
    expect(liveRegion).toHaveTextContent(
      'Record the existing exceptions, fail only new gaps, and remove each exception when its folder gets a README.',
    );

    anyMissingRadio.focus();
    fireEvent.click(anyMissingRadio);

    expect(anyMissingRadio).toBeChecked();
    expect(newGapsRadio).not.toBeChecked();
    expect(anyMissingRadio).toHaveFocus();
    expect(liveRegion).toHaveTextContent(
      'Fill the existing gaps before turning on the check.',
    );
  });

  it('renders both static policy outcomes without interactive radios during SSR', () => {
    const html = renderToStaticMarkup(
      <HeroSection title="HVE Core" subtitle="Plan a change" showExample />,
    );

    expect(html).not.toContain('type="radio"');
    expect(html).toContain('Only new gaps:');
    expect(html).toContain('Any missing README:');
    expect(html).toContain('Fill the existing gaps before turning on the check.');
  });

  it('has no accessibility violations', async () => {
    const { container } = render(<HeroSection title="Hello World" subtitle="A subtitle" />);
    const results = await axe(container, {
      rules: { region: { enabled: false } },
    });
    expect(results).toHaveNoViolations();
  });
});
