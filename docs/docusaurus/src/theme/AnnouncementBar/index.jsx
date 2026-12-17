// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import React from 'react';
import clsx from 'clsx';
import {ThemeClassNames, useThemeConfig} from '@docusaurus/theme-common';
import {useAnnouncementBar} from '@docusaurus/theme-common/internal';
import AnnouncementBarCloseButton from '@theme/AnnouncementBar/CloseButton';
import AnnouncementBarContent from '@theme/AnnouncementBar/Content';

// Derived from @docusaurus/theme-classic AnnouncementBar, using a named region
// landmark instead of a second role="banner" (WCAG 1.3.1 / landmark-no-duplicate-banner)
// and deferring surface and text colors to CSS light/dark theme tokens.
export default function AnnouncementBar() {
  const {announcementBar} = useThemeConfig();
  const {isActive, close} = useAnnouncementBar();
  if (!isActive || !announcementBar) {
    return null;
  }
  const {isCloseable} = announcementBar;
  return (
    <div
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
