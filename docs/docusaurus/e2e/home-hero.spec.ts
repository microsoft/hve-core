// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { test, expect } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import { waitForHydration } from './_helpers/a11yInvariants';

const WCAG_TAGS = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'];

// Homepage hero and navbar search contrast: both regions must stay >= AA in
// light and dark themes.
test.describe('Homepage hero accessibility', () => {
  test('hero and search contrast pass an axe scan', async ({ page }) => {
    await page.goto('/hve-core/', { waitUntil: 'commit' });
    await page.waitForLoadState('networkidle', { timeout: 60000 });
    await waitForHydration(page);

    await expect(page.getByRole('heading', { level: 1, name: 'HVE Core' })).toBeVisible();

    const results = await new AxeBuilder({ page })
      .withTags(WCAG_TAGS)
      .include('.navbar')
      .include('[aria-labelledby="hero-title"]')
      .analyze();
    expect(results.violations).toEqual([]);
  });

  test('hero contrast passes in dark theme', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'dark' });
    await page.goto('/hve-core/', { waitUntil: 'commit' });
    await page.waitForLoadState('networkidle', { timeout: 60000 });
    await waitForHydration(page);
    await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');

    await expect(page.getByRole('heading', { level: 1, name: 'HVE Core' })).toBeVisible();

    const results = await new AxeBuilder({ page })
      .withTags(WCAG_TAGS)
      .include('.navbar')
      .include('[aria-labelledby="hero-title"]')
      .analyze();
    expect(results.violations).toEqual([]);
  });
});
