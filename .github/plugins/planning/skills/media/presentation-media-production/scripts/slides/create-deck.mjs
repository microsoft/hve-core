// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
import { constants } from 'node:fs';
import { lstat, mkdir, open, realpath, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const scriptDirectory = path.dirname(fileURLToPath(import.meta.url));
const templateDirectory = path.resolve(scriptDirectory, '../../templates/deck');
export const templateFiles = Object.freeze([
  '.gitignore', '.npmrc', 'LICENSE', 'README.md', 'package.json', 'package-lock.json',
  'deck.json', 'index.html', 'theme.css', 'components.css', 'content.js',
  'components.js', 'deck.js', 'build.mjs', 'bundle.mjs', 'deck.test.cjs'
]);

async function inspect(file) {
  try {
    return await lstat(file);
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}

export async function readTemplateFile(source) {
  const handle = await open(source, constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK);
  try {
    const opened = await handle.stat({ bigint: true });
    const entry = await lstat(source, { bigint: true });
    // Bind validation and reading to one handle, including where O_NOFOLLOW is unavailable.
    if (!opened.isFile() || !entry.isFile() || opened.dev !== entry.dev || opened.ino !== entry.ino) {
      throw new Error(`Template source must be a stable regular file: ${source}`);
    }
    return await handle.readFile('utf8');
  } finally {
    await handle.close();
  }
}

export function parseArguments(args) {
  if (args.length === 1 && args[0] === '--help') return { help: true };
  const values = {};
  for (let index = 0; index < args.length; index += 2) {
    const option = args[index];
    if (!['--slug', '--title', '--repo-root'].includes(option)) throw new Error(`Unknown option: ${option}`);
    const key = option === '--repo-root' ? 'repoRoot' : option.slice(2);
    if (Object.hasOwn(values, key)) throw new Error(`Repeated option: ${option}`);
    if (!args[index + 1] || args[index + 1].startsWith('--')) throw new Error(`Missing value for ${option}`);
    values[key] = args[index + 1];
  }
  if (!values.slug || !values.title) throw new Error('Both --slug and --title are required.');
  return values;
}

export async function createDeck({ slug, title, repoRoot = process.cwd() }) {
  if (typeof slug !== 'string' || !/^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/.test(slug)
    || /^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])$/.test(slug)) {
    throw new Error('Use a portable lower-kebab-case slug, without paths or reserved device names.');
  }
  if (typeof title !== 'string' || !title.trim() || /[\u0000-\u001f\u007f]/.test(title)) {
    throw new Error('Use a nonempty single-line title.');
  }
  const root = await realpath(repoRoot);
  const installation = await realpath(path.resolve(scriptDirectory, '../..'));
  const relative = path.relative(installation, root);
  if (relative === '' || (!path.isAbsolute(relative) && relative !== '..' && !relative.startsWith(`..${path.sep}`))) {
    throw new Error('The workspace root must be outside the skill installation. Use --repo-root with a caller-owned workspace.');
  }
  const slides = path.join(root, 'slides');
  const destination = path.join(slides, slug);
  const parent = await inspect(slides);
  if (parent && (!parent.isDirectory() || parent.isSymbolicLink())) throw new Error('slides must be a real directory, not a file or symbolic link.');
  if (await inspect(destination)) throw new Error(`Refusing to overwrite existing destination: ${destination}`);

  const files = new Map();
  for (const file of templateFiles) {
    const source = path.join(templateDirectory, file);
    files.set(file, await readTemplateFile(source));
  }
  const manifest = JSON.parse(files.get('package.json'));
  const lock = JSON.parse(files.get('package-lock.json'));
  const config = JSON.parse(files.get('deck.json'));
  manifest.name = slug;
  lock.name = slug;
  lock.packages[''].name = slug;
  config.title = title.trim();
  files.set('package.json', `${JSON.stringify(manifest, null, 2)}\n`);
  files.set('package-lock.json', `${JSON.stringify(lock, null, 2)}\n`);
  files.set('deck.json', `${JSON.stringify(config, null, 2)}\n`);

  if (!parent) await mkdir(slides);
  if (await realpath(slides) !== slides) throw new Error('The slides directory resolves outside its expected location.');
  // Exclusive creation claims a new directory; individual files are also never overwritten.
  await mkdir(destination);
  try {
    for (const [file, content] of files) await writeFile(path.join(destination, file), content, { encoding: 'utf8', flag: 'wx' });
  } catch (error) {
    throw new Error(`Could not finish ${destination}. The partial directory was left for inspection: ${error.message}`, { cause: error });
  }
  return destination;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const args = parseArguments(process.argv.slice(2));
    if (args.help) {
      console.log('Usage: node <loaded-skill-root>/scripts/slides/create-deck.mjs [--repo-root <workspace>] --slug contributor-tour --title "Contributor tour"\nCreates slides/<slug> under the explicit workspace or current working directory. Does not install, serve or publish.');
    } else {
      const destination = await createDeck(args);
      console.log(`Created ${destination}\nFrom ${path.dirname(path.dirname(destination))}:\nNext: npm ci --prefix slides/${args.slug}\nThen: npm run bundle --prefix slides/${args.slug}\nOpen docs/slides/${args.slug}.html after building. Replace the starter content before presenting.`);
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
