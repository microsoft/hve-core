// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import MDXComponents from '@theme-original/MDXComponents';
import { useColorMode } from '@docusaurus/theme-common';
import useBaseUrl from '@docusaurus/useBaseUrl';
import DemoMaterialCatalog from '../components/DemoMaterialCatalog';

interface ThemedImagePair {
  match: RegExp;
  lightPath: string;
  darkPath: string;
}

const THEMED_CANVAS_IMAGES: readonly ThemedImagePair[] = [
  {
    match: /(?:^|\/)plan-full-light(?:-[a-f0-9]+)?\.webp$/i,
    lightPath: '/img/rpi-workflow-canvas/plan-full-light.webp',
    darkPath: '/img/rpi-workflow-canvas/plan-full-dark.webp',
  },
  {
    match: /(?:^|\/)readme-decision-light(?:-[a-f0-9]+)?\.webp$/i,
    lightPath: '/img/rpi-workflow-canvas/readme-decision-light.webp',
    darkPath: '/img/rpi-workflow-canvas/readme-decision-dark.webp',
  },
];

// Render light/dark RPI Workflow canvas screenshots using the active Docusaurus
// color mode after hydration, with a prefers-color-scheme <picture> fallback
// before hydration. Ordinary Markdown files keep plain relative paths for GitHub.
function ThemedImage(props: React.ComponentProps<'img'>): React.ReactElement {
  const { src, alt, ...rest } = props;
  const pair = typeof src === 'string'
    ? THEMED_CANVAS_IMAGES.find((candidate) => candidate.match.test(src))
    : undefined;
  const lightUrl = useBaseUrl(pair?.lightPath ?? '');
  const darkUrl = useBaseUrl(pair?.darkPath ?? '');
  const { colorMode } = useColorMode();
  const [isMounted, setIsMounted] = React.useState(false);

  React.useEffect(() => {
    setIsMounted(true);
  }, []);

  if (!pair) {
    return <img src={src} alt={alt} {...rest} />;
  }

  if (!isMounted) {
    return (
      <picture>
        <source media="(prefers-color-scheme: dark)" srcSet={darkUrl} />
        <img src={lightUrl} alt={alt} {...rest} />
      </picture>
    );
  }

  return (
    <img
      src={colorMode === 'dark' ? darkUrl : lightUrl}
      alt={alt}
      {...rest}
    />
  );
}

// Docusaurus renders wide markdown tables as horizontally scrollable. A
// scrollable region must be operable by keyboard so it can be scrolled without
// a pointer (WCAG 2.1.1 / axe scrollable-region-focusable). The focusable
// scroll container is the wrapping <div>, NOT the <table>: putting tabindex on
// the <table> itself makes screen readers treat it as a focusable object and
// breaks native table navigation (Ctrl+Alt+Arrow cell movement). Rendering the
// wrapper and its tabindex at build time keeps the focusable region present in
// the pre-rendered HTML, before hydration, so an on-load accessibility scan
// always sees it.
//
// A focusable element also needs an accessible name, otherwise it is announced
// only as a group with no indication of what it contains. The wrapper is named
// at build time so the pre-rendered markup is complete, then refined on the
// client to include the table's caption when one exists.
//
// The wrapper is a group rather than a region: role="region" is a landmark, and
// landmarks must be uniquely named, so a page with several tables would emit
// duplicate landmarks (axe landmark-unique) and clutter the landmark list a
// screen reader user navigates by. A group carries the accessible name without
// entering the landmark structure.
function Table(props: React.ComponentProps<'table'>): React.ReactElement {
  const wrapperRef = React.useRef<HTMLDivElement>(null);

  React.useEffect(() => {
    const wrapper = wrapperRef.current;
    const caption = wrapper?.querySelector('caption')?.textContent?.trim();
    if (wrapper && caption) {
      wrapper.setAttribute('aria-label', `${caption}, scrollable table`);
    }
  }, []);

  return (
    // The scroll container is non-interactive but must be keyboard focusable
    // (WCAG 2.1.1). jsx-a11y-x/no-noninteractive-tabindex does not model the
    // scrollable-region case, so it is disabled here with intent.
    <div
      className="tableWrapper"
      ref={wrapperRef}
      role="group"
      aria-label="Scrollable table"
      // eslint-disable-next-line jsx-a11y-x/no-noninteractive-tabindex
      tabIndex={0}
    >
      <table {...props} />
    </div>
  );
}

export default {
  ...MDXComponents,
  DemoMaterialCatalog,
  img: ThemedImage,
  table: Table,
};
