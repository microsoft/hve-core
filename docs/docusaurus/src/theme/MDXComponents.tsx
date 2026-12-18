// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import MDXComponents from '@theme-original/MDXComponents';
import { useColorMode } from '@docusaurus/theme-common';
import useBaseUrl from '@docusaurus/useBaseUrl';
import DemoMaterialCatalog from '../components/DemoMaterialCatalog';

interface ThemedCanvasAsset {
  match: RegExp;
  lightPath: string;
  darkPath: string;
  width: number;
  height: number;
  caption: string;
  fullViewLightPath?: string;
  fullViewDarkPath?: string;
}

const THEMED_CANVAS_ASSETS: readonly ThemedCanvasAsset[] = [
  {
    match: /^\/hve-core\/(?:assets\/images|img\/rpi-workflow-canvas)\/plan-full-light(?:-[a-f0-9]+)?\.webp$/i,
    lightPath: '/img/rpi-workflow-canvas/plan-full-light.webp',
    darkPath: '/img/rpi-workflow-canvas/plan-full-dark.webp',
    width: 2880,
    height: 2360,
    caption: 'A full RPI session waiting for a policy choice.',
  },
  {
    match: /^\/hve-core\/(?:assets\/images|img\/rpi-workflow-canvas)\/readme-decision-light(?:-[a-f0-9]+)?\.webp$/i,
    lightPath: '/img/rpi-workflow-canvas/readme-decision-light.webp',
    darkPath: '/img/rpi-workflow-canvas/readme-decision-dark.webp',
    width: 2144,
    height: 1770,
    caption: 'Choose how to handle existing gaps before approving the plan.',
    fullViewLightPath: '/img/rpi-workflow-canvas/plan-full-light.webp',
    fullViewDarkPath: '/img/rpi-workflow-canvas/plan-full-dark.webp',
  },
];

const REDUNDANT_DARK_ASSET =
  /^\/hve-core\/(?:assets\/images|img\/rpi-workflow-canvas)\/(?:plan-full|readme-decision)-dark(?:-[a-f0-9]+)?\.webp$/i;

const DefaultImg = MDXComponents.img;
const DefaultDetails = MDXComponents.details;

function matchCanvasAsset(src: unknown): ThemedCanvasAsset | undefined {
  if (typeof src !== 'string') {
    return undefined;
  }
  return THEMED_CANVAS_ASSETS.find((candidate) => candidate.match.test(src));
}

function extractText(node: React.ReactNode): string {
  if (typeof node === 'string' || typeof node === 'number') {
    return String(node);
  }
  if (Array.isArray(node)) {
    return node.map(extractText).join('');
  }
  if (React.isValidElement<{ children?: React.ReactNode }>(node)) {
    return extractText(node.props.children);
  }
  return '';
}

function containsRedundantDarkImage(node: React.ReactNode): boolean {
  if (Array.isArray(node)) {
    return node.some(containsRedundantDarkImage);
  }
  if (!React.isValidElement<{ src?: unknown; children?: React.ReactNode }>(node)) {
    return false;
  }
  if (typeof node.props.src === 'string' && REDUNDANT_DARK_ASSET.test(node.props.src)) {
    return true;
  }
  return containsRedundantDarkImage(node.props.children);
}

// Render paired light/dark RPI Workflow canvas screenshots using the active
// Docusaurus theme after hydration, with a prefers-color-scheme <picture>
// fallback before hydration. Unrelated images delegate to the default theme
// renderer.
function ThemedCanvasMedia({
  asset,
  imgProps,
}: {
  asset: ThemedCanvasAsset;
  imgProps: React.ComponentProps<'img'>;
}): React.ReactElement {
  const { src: _src, width, height, alt, ...rest } = imgProps;
  const lightUrl = useBaseUrl(asset.lightPath);
  const darkUrl = useBaseUrl(asset.darkPath);
  const { colorMode } = useColorMode();
  const [isMounted, setIsMounted] = React.useState(false);

  React.useEffect(() => {
    setIsMounted(true);
  }, []);

  const resolvedWidth = width ?? asset.width;
  const resolvedHeight = height ?? asset.height;

  if (!isMounted) {
    return (
      <picture>
        <source media="(prefers-color-scheme: dark)" srcSet={darkUrl} />
        <img
          src={lightUrl}
          alt={alt}
          width={resolvedWidth}
          height={resolvedHeight}
          {...rest}
        />
      </picture>
    );
  }

  return (
    <img
      src={colorMode === 'dark' ? darkUrl : lightUrl}
      alt={alt}
      width={resolvedWidth}
      height={resolvedHeight}
      {...rest}
    />
  );
}

function CanvasImageFigure({
  asset,
  imgProps,
}: {
  asset: ThemedCanvasAsset;
  imgProps: React.ComponentProps<'img'>;
}): React.ReactElement {
  const fullLightUrl = useBaseUrl(asset.fullViewLightPath ?? '');
  const fullDarkUrl = useBaseUrl(asset.fullViewDarkPath ?? '');
  const { colorMode } = useColorMode();
  const [isMounted, setIsMounted] = React.useState(false);

  React.useEffect(() => {
    setIsMounted(true);
  }, []);

  const fullViewUrl = asset.fullViewLightPath
    ? (isMounted && colorMode === 'dark' ? fullDarkUrl : fullLightUrl)
    : undefined;

  return (
    <figure>
      <ThemedCanvasMedia asset={asset} imgProps={imgProps} />
      <figcaption>
        {asset.caption}
        {fullViewUrl && (
          <>
            {' '}
            <a href={fullViewUrl}>Open full Plan view</a>
          </>
        )}
      </figcaption>
    </figure>
  );
}

function ThemedImage(props: React.ComponentProps<'img'>): React.ReactElement {
  const asset = matchCanvasAsset(props.src);
  if (!asset) {
    const { alt = '', ...rest } = props;
    return DefaultImg ? <DefaultImg {...props} /> : <img alt={alt} {...rest} />;
  }
  return <ThemedCanvasMedia asset={asset} imgProps={props} />;
}

// Upgrade a standalone paragraph holding one paired canvas screenshot into a
// semantic <figure> so <figure> is never nested inside <p>.
function CanvasParagraph(props: React.ComponentProps<'p'>): React.ReactElement {
  const children = React.Children.toArray(props.children).filter(
    (child) => !(typeof child === 'string' && child.trim() === ''),
  );
  if (children.length === 1) {
    const onlyChild = children[0];
    if (React.isValidElement<React.ComponentProps<'img'>>(onlyChild)) {
      const asset = matchCanvasAsset(onlyChild.props.src);
      if (asset) {
        return <CanvasImageFigure asset={asset} imgProps={onlyChild.props} />;
      }
    }
  }
  return <p {...props} />;
}

// Suppress the GitHub-only "Dark view" disclosure on the site for paired canvas
// screenshots that already follow Docusaurus color mode automatically.
function CanvasDetails(props: React.ComponentProps<'details'>): React.ReactElement | null {
  const items = React.Children.toArray(props.children);
  const summary = items.find(
    (child) => React.isValidElement(child) && child.type === 'summary',
  );
  const isDarkViewDisclosure =
    summary !== undefined
    && extractText(summary).trim() === 'Dark view'
    && containsRedundantDarkImage(props.children);

  if (isDarkViewDisclosure) {
    return null;
  }
  return DefaultDetails ? <DefaultDetails {...props} /> : <details {...props} />;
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
  details: CanvasDetails,
  Details: CanvasDetails,
  img: ThemedImage,
  p: CanvasParagraph,
  table: Table,
};
