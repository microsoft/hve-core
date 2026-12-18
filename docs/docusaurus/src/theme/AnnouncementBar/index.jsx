// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React, {useEffect, useRef} from 'react';
import clsx from 'clsx';
import {ThemeClassNames, useThemeConfig} from '@docusaurus/theme-common';
// useAnnouncementBar is imported from @docusaurus/theme-common/internal because
// it connects to AnnouncementBarProvider dismissal state and localStorage
// persistence, which public useThemeConfig does not expose. Re-verify this
// import when upgrading Docusaurus past pinned 3.10.2.
import {useAnnouncementBar} from '@docusaurus/theme-common/internal';
import AnnouncementBarCloseButton from '@theme/AnnouncementBar/CloseButton';
import AnnouncementBarContent from '@theme/AnnouncementBar/Content';

// Derived from @docusaurus/theme-classic AnnouncementBar, using a named region
// landmark instead of a second role="banner" (WCAG 1.3.1 / landmark-no-duplicate-banner)
// and deferring surface and text colors to CSS light/dark theme tokens.
export default function AnnouncementBar() {
  const {announcementBar} = useThemeConfig();
  const {isActive, close} = useAnnouncementBar();
  const barRef = useRef(null);

  useEffect(() => {
    const root = document.documentElement;
    if (!isActive || !announcementBar) {
      root.style.setProperty('--docusaurus-announcement-bar-height', '0px');
      return undefined;
    }

    const syncHeight = () => {
      const node = barRef.current;
      if (!node) {
        return;
      }
      const height = Math.ceil(node.getBoundingClientRect().height);
      if (height > 0) {
        root.style.setProperty('--docusaurus-announcement-bar-height', `${height}px`);
      }
    };

    syncHeight();

    if (typeof ResizeObserver === 'function' && barRef.current) {
      const observer = new ResizeObserver(syncHeight);
      observer.observe(barRef.current);
      return () => {
        observer.disconnect();
      };
    }

    window.addEventListener('resize', syncHeight);
    return () => {
      window.removeEventListener('resize', syncHeight);
    };
  }, [isActive, announcementBar]);

  if (!isActive || !announcementBar) {
    return null;
  }
  const {isCloseable} = announcementBar;
  return (
    <div
      ref={barRef}
      className={clsx(ThemeClassNames.announcementBar.container, 'hve-announcement-bar')}
      role="region"
      aria-label="Release announcement">
      {isCloseable && <div className="hve-announcement-bar__spacer" aria-hidden="true" />}
      <AnnouncementBarContent className="hve-announcement-bar__content" />
      {isCloseable && (
        <AnnouncementBarCloseButton
          onClick={close}
          className="hve-announcement-bar__close"
        />
      )}
    </div>
  );
}
