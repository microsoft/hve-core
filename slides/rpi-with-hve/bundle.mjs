// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildDeck } from './build.mjs';
import {
  bundleDeck as bundleDirectory,
  checkBundle as checkDirectory,
  createStandaloneHtml,
  neutralizeRevealSinks,
  readRevealVersion
} from '../../.github/plugins/planning/skills/media/presentation-media-production/templates/deck/bundle.mjs';

export { createStandaloneHtml, neutralizeRevealSinks, readRevealVersion };

export function bundleDeck(options = {}) {
  return bundleDirectory({ build: buildDeck, ...options });
}

export function checkBundle(options = {}) {
  return checkDirectory({ build: buildDeck, ...options });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  console.log(`Created ${await bundleDeck()}\nShare this one file. Download it and open it in a browser; no sibling files or server are needed.`);
}
