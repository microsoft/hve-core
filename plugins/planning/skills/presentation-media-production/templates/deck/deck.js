// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// cspell:words noopener noreferrer contenteditable arrowright arrowleft slidechanged
(async function () {
  'use strict';
  function showError(error) {
    console.error(error);
    let notice = document.querySelector('#startup');
    if (!notice) {
      notice = document.createElement('div');
      notice.id = 'startup';
      document.body.prepend(notice);
    }
    notice.hidden = false;
    notice.setAttribute('role', 'alert');
    notice.textContent = `The presentation could not start: ${error.message}`;
  }
  try {
    if (!globalThis.Reveal || !globalThis.DeckConfig || !globalThis.DeckContent || !globalThis.DeckComponents) {
      throw new Error('Required local assets are missing. Build the deck and open dist/index.html.');
    }
    const required = selector => {
      const node = document.querySelector(selector);
      if (!node) throw new Error(`Missing presentation element: ${selector}`);
      return node;
    };
    const { sources, examples, demos, moveStep } = globalThis.DeckContent;
    const { element, renderExample } = globalThis.DeckComponents;
    const config = globalThis.DeckConfig;
    const startup = required('#startup');
    const sections = [...document.querySelectorAll('.slides > section')];
    if (!sections.length || new Set(sections.map(section => section.id)).size !== sections.length) {
      throw new Error('The deck requires slides with unique IDs.');
    }
    const sourceIds = section => (section.dataset.sources || '').split(',').map(id => id.trim()).filter(Boolean);
    required('main.slides').setAttribute('aria-roledescription', 'presentation');
    sections.forEach((section, index) => {
      if (!section.id || !section.dataset.title || !section.dataset.chapter) throw new Error('Each slide needs an ID, title and chapter.');
      section.setAttribute('role', 'group');
      section.setAttribute('aria-roledescription', 'slide');
      section.setAttribute('aria-label', `${section.dataset.title}, ${index + 1} of ${sections.length}`);
      for (const id of sourceIds(section)) {
        if (!sources[id]) throw new Error(`Missing citation: ${id}`);
        if (!['https:', 'http:'].includes(new URL(sources[id].url).protocol)) throw new Error(`Unsupported citation URL: ${id}`);
      }
    });
    document.querySelectorAll('[data-deck-title]').forEach(node => { node.textContent = config.title; });
    document.querySelectorAll('[data-deck-description]').forEach(node => { node.textContent = config.description; });
    document.querySelectorAll('[data-example]').forEach(node => {
      if (!examples[node.dataset.example]) throw new Error(`Missing example: ${node.dataset.example}`);
      node.replaceChildren(renderExample(examples[node.dataset.example]));
    });
    const previous = required('#previous-slide');
    const next = required('#next-slide');
    const overview = required('#overview-button');
    const motionButton = required('#motion-button');
    const readingButton = element('button', '', 'Reading view');
    readingButton.type = 'button';
    readingButton.id = 'reading-button';
    motionButton.before(readingButton);
    const compactView = matchMedia('(max-width: 1100px), (max-height: 700px)');
    let readingView = compactView.matches;
    const dialog = required('#detail-dialog');
    const dialogContent = required('#dialog-content');
    const closeDialog = required('#close-dialog');
    const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
    const states = new Map();
    let returnFocus = null;
    let motionEnabled = false;
    let ready = false;
    const announce = text => { required('#announcement').textContent = text; };
    // Authored text keeps its slide's language inside fixed-language controls.
    const slideLanguage = section => section.closest('[lang]')?.getAttribute('lang') || '';
    function authored(text, section) {
      const span = element('span', '', text);
      const lang = slideLanguage(section);
      if (lang) span.lang = lang;
      return span;
    }

    // Replacing the demo body moves focus, and a screen reader speaks that focus
    // change immediately. A polite region updated in the same task is superseded
    // before it is spoken, so the step announcement waits for focus to settle.
    const ANNOUNCE_SETTLE_MS = 150;
    let pendingAnnouncement = null;

    function announceStepAfterFocusSettles(name, index, text) {
      if (pendingAnnouncement) clearTimeout(pendingAnnouncement);
      pendingAnnouncement = setTimeout(() => {
        pendingAnnouncement = null;
        // A faster action may have moved the walkthrough on before this fires.
        if (states.get(name) !== index) return;
        if (deck.getCurrentSlide().querySelector('[data-demo]')?.dataset.demo !== name) return;
        announce(text);
      }, ANNOUNCE_SETTLE_MS);
    }

    function renderDemo(host, speak = false) {
      const demo = demos[host.dataset.demo];
      const index = states.get(host.dataset.demo);
      const step = demo.steps[index];
      host.querySelectorAll('.demo-phases li').forEach(item => {
        if (item.textContent === step.phase) item.setAttribute('aria-current', 'step');
        else item.removeAttribute('aria-current');
      });
      host.querySelector('.demo-state strong').textContent = step.state;
      host.querySelector('.demo-insight').textContent = step.insight;
      host.querySelector('.demo-header h3').textContent = step.title;
      host.querySelector('.demo-count').textContent = `${index + 1} / ${demo.steps.length}`;
      host.querySelector('.demo-body').replaceChildren(renderExample(step));
      const back = host.querySelector('[data-action="back"]');
      const forward = host.querySelector('[data-action="next"]');
      const focused = document.activeElement;
      back.disabled = index === 0;
      forward.disabled = index === demo.steps.length - 1;
      if ((focused === back && back.disabled) || (focused === forward && forward.disabled)) {
        (back.disabled ? forward.disabled ? host.querySelector('[data-action="reset"]') : forward : back).focus();
      }
      if (speak) {
        announceStepAfterFocusSettles(
          host.dataset.demo,
          index,
          `${demo.label}. Step ${index + 1} of ${demo.steps.length}. ${step.phase}. ${step.state}.`,
        );
      }
    }
    function performStep(host, action) {
      const name = host.dataset.demo;
      states.set(name, moveStep(states.get(name), action, demos[name].steps.length));
      renderDemo(host, true);
    }
    document.querySelectorAll('[data-demo]').forEach(host => {
      const name = host.dataset.demo;
      const demo = demos[name];
      if (!demo?.steps?.length || demo.steps.some(step => !demo.phases.includes(step.phase))) throw new Error(`Invalid walkthrough: ${name}`);
      if (states.has(name)) throw new Error(`Duplicate walkthrough host: ${name}`);
      states.set(name, 0);
      const sidebar = element('aside', 'demo-sidebar');
      const phases = element('ol', 'demo-phases');
      phases.setAttribute('aria-label', `${demo.label} phases`);
      demo.phases.forEach(phase => phases.append(element('li', '', phase)));
      const state = element('div', 'demo-state');
      state.append(element('strong'));
      sidebar.append(element('div', 'demo-label', demo.label), phases, state, element('p', 'demo-insight'));
      const main = element('div', 'demo-main');
      const header = element('div', 'demo-header');
      header.append(element('h3'), element('output', 'demo-count'));
      const controls = element('div', 'demo-controls');
      controls.setAttribute('role', 'group');
      controls.setAttribute('aria-label', `${demo.label} controls`);
      for (const [action, label] of [['back', 'Back'], ['next', 'Next step'], ['reset', 'Reset']]) {
        const button = element('button', '', label);
        button.type = 'button';
        button.dataset.action = action;
        button.addEventListener('click', () => performStep(host, action));
        controls.append(button);
      }
      main.append(header, element('div', 'demo-body'), controls);
      host.replaceChildren(sidebar, main);
      renderDemo(host);
    });

    const deck = new Reveal({
      postMessage: false, postMessageEvents: false,
      width: 1600, height: 900, margin: .015, center: false, controls: false,
      progress: false, hash: true, history: true, keyboard: false, overview: false,
      transition: 'none', backgroundTransition: 'none', autoSlide: 0, loop: false, help: false,
      scrollActivationWidth: null
    });
    function updateSlide() {
      const current = deck.getCurrentSlide();
      const index = sections.indexOf(current);
      const focused = document.activeElement;
      sections.forEach(section => {
        section.inert = section !== current;
        section.setAttribute('aria-hidden', String(section !== current));
        if (section === current) section.setAttribute('aria-current', 'page');
        else section.removeAttribute('aria-current');
      });
      document.title = `${current.dataset.title} | ${config.title}`;
      required('#slide-count').textContent = `${index + 1} / ${sections.length}`;
      const chapterLabel = required('#chapter-label');
      chapterLabel.textContent = current.dataset.chapter;
      chapterLabel.lang = slideLanguage(current);
      previous.disabled = index === 0;
      next.disabled = index === sections.length - 1;
      if ((focused === previous && previous.disabled) || (focused === next && next.disabled)) {
        (previous.disabled ? next.disabled ? overview : next : previous).focus();
      } else if (focused instanceof Element && focused.closest('section[inert]')) overview.focus();
      required('#announcement').replaceChildren(`Slide ${index + 1} of ${sections.length}. `, authored(current.dataset.title, current));
      if (readingView) window.scrollTo(0, 0);
    }
    function updateReadingView() {
      document.documentElement.dataset.readingView = String(readingView);
      readingButton.setAttribute('aria-pressed', String(readingView));
      deck.configure({ disableLayout: readingView, touch: !readingView });
    }
    readingButton.addEventListener('click', () => { readingView = !readingView; updateReadingView(); });
    compactView.addEventListener('change', () => { readingView = compactView.matches; updateReadingView(); });
    new ResizeObserver(([entry]) => {
      document.documentElement.style.setProperty('--controls-height', `${entry.target.getBoundingClientRect().height}px`);
    }).observe(required('#presenter-controls'));
    function sourceList(ids) {
      const list = element('ol', 'source-list');
      ids.forEach(id => {
        const source = sources[id];
        const link = element('a', '', source.title);
        link.href = source.url;
        link.target = '_blank';
        link.rel = 'noopener noreferrer';
        const item = element('li');
        item.append(link, element('small', '', source.note));
        list.append(item);
      });
      return list;
    }
    function showDialog(kind, opener = document.activeElement) {
      if (!ready) return;
      returnFocus = opener instanceof HTMLElement ? opener : null;
      dialogContent.replaceChildren();
      const current = deck.getCurrentSlide();
      const title = required('#dialog-title');
      if (kind === 'sources') {
        title.replaceChildren('Sources / ', authored(current.dataset.title, current));
        const ids = sourceIds(current);
        dialogContent.append(element('p', '', config.sourceNote));
        dialogContent.append(ids.length ? sourceList(ids) : element('p', '', 'No sources assigned to this slide.'));
      } else if (kind === 'notes') {
        title.replaceChildren('Notes / ', authored(current.dataset.title, current));
        const notes = current.querySelector('.notes')?.textContent;
        const paragraph = element('p');
        paragraph.append(notes ? authored(notes, current) : 'No presenter notes for this slide.');
        dialogContent.append(paragraph);
        dialogContent.append(element('p', 'source-note', 'Recipients can read all bundled notes.'));
      } else if (kind === 'overview') {
        title.textContent = 'Slide index';
        const list = element('div', 'slide-index');
        sections.forEach((section, index) => {
          const button = element('button', '', `${index + 1}. `);
          button.append(authored(section.dataset.title, section));
          button.type = 'button';
          if (section === current) button.setAttribute('aria-current', 'page');
          button.addEventListener('click', () => { dialog.close(); deck.slide(index); });
          list.append(button);
        });
        dialogContent.append(list);
      } else if (kind === 'help') {
        title.textContent = 'Presentation keys';
        const grid = element('div', 'key-grid');
        for (const [key, description] of [
          ['Left / Right', 'Previous / next slide, including from a focused button or link. Page Up / Page Down also work.'],
          ['Space', 'Next slide; Shift+Space goes back.'],
          ['Home / End', 'First / last slide.'],
          ['[ / ] / R', 'Back / next / reset the current walkthrough.'],
          ['O / S / N', 'Slide index / sources / notes.'],
          ['? / F', 'This help / full screen.'],
          ['Escape', 'Close an overlay and return focus.'],
          ['Tab / Enter', 'Reach and activate controls; focused controls keep their other keys.']
        ]) grid.append(element('kbd', '', key), element('span', '', description));
        dialogContent.append(grid, element('p', 'source-note', 'Walkthroughs keep their step on slide revisits. Reload preserves the slide hash but resets walkthroughs. Motion is optional and respects reduced motion. Character shortcuts work only when the presentation surface has focus. Reading view provides unscaled, scrollable content and starts automatically on compact screens.'));
      } else throw new Error(`Unknown dialog: ${kind}`);
      if (!dialog.open) dialog.showModal();
      dialogContent.scrollTop = 0;
      closeDialog.focus();
    }
    dialog.addEventListener('close', () => {
      const active = document.activeElement;
      // Native focus restoration can precede the queued close event.
      if (active instanceof HTMLElement && active !== document.body && active !== document.documentElement
        && !dialog.contains(active) && !active.closest('[inert]')) return;
      if (returnFocus?.isConnected && !returnFocus.disabled && !returnFocus.closest('[inert]')) returnFocus.focus();
      else overview.focus();
    });
    dialog.addEventListener('keydown', event => {
      if (event.key === 'Escape') {
        // Some embedded browsers do not map Escape to the native dialog close request.
        event.preventDefault();
        dialog.close();
        return;
      }
      if (event.key !== 'Tab') return;
      const nodes = [...dialog.querySelectorAll('button, a[href], summary, input, select, textarea, [tabindex]:not([tabindex="-1"])')]
        .filter(node => {
          const closedDetails = node.closest('details:not([open])');
          return !node.disabled && (!closedDetails || node === closedDetails.querySelector(':scope > summary'))
            && node.getClientRects().length && getComputedStyle(node).visibility !== 'hidden';
        });
      const first = nodes[0];
      const last = nodes.at(-1);
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    });
    closeDialog.addEventListener('click', () => dialog.close());
    document.querySelectorAll('[data-dialog]').forEach(button => button.addEventListener('click', () => showDialog(button.dataset.dialog, button)));
    overview.addEventListener('click', () => showDialog('overview', overview));
    previous.addEventListener('click', () => { if (ready) deck.prev(); });
    next.addEventListener('click', () => { if (ready) deck.next(); });
    async function fullscreen() {
      try {
        if (document.fullscreenElement) await document.exitFullscreen();
        else if (document.documentElement.requestFullscreen) await document.documentElement.requestFullscreen();
        else throw new Error('Use the browser full-screen command.');
      } catch (error) {
        showDialog('help');
        dialogContent.prepend(element('p', 'source-note', `Full screen is unavailable: ${error.message}`));
      }
    }
    const fullscreenButton = required('#fullscreen-button');
    let fullscreenInitiator = null;
    fullscreenButton.addEventListener('click', () => {
      fullscreenInitiator = fullscreenButton;
      void fullscreen();
    });
    document.addEventListener('fullscreenchange', () => {
      const active = Boolean(document.fullscreenElement);
      fullscreenButton.setAttribute('aria-pressed', String(active));
      fullscreenButton.textContent = active ? 'Exit full screen' : 'Full screen';
      if (active) return;
      // Returning focus to the toolbar would strand a user who entered full screen
      // from the presentation surface and relies on its scoped shortcuts.
      const restoreTarget = fullscreenInitiator || fullscreenButton;
      fullscreenInitiator = null;
      if (document.activeElement === document.body || document.activeElement === null) restoreTarget.focus();
    });
    // Buttons and links do not use these keys, so paging keeps working after a control is clicked.
    // Components that need them call preventDefault or stopPropagation on their own element.
    const pagingKeys = { arrowright: 1, pagedown: 1, arrowleft: -1, pageup: -1 };
    document.addEventListener('keydown', event => {
      if (!ready || dialog.open || event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return;
      const key = event.key.toLowerCase();
      const target = event.target instanceof Element ? event.target : null;
      const onButtonOrLink = Boolean(target?.closest('button, a'));
      // Selected text keeps its keys unless a button or link has focus.
      if (globalThis.getSelection()?.toString() && !onButtonOrLink) return;
      if (target?.closest('input, textarea, select, [contenteditable]')) return;
      if (Object.hasOwn(pagingKeys, key)) {
        event.preventDefault();
        if (pagingKeys[key] > 0) deck.next();
        else deck.prev();
        return;
      }
      if (target?.closest('button, a, summary')) return;
      if (key.length === 1 && target !== required('main.slides')) return;
      const demo = deck.getCurrentSlide().querySelector('[data-demo]');
      if (![' ', 'home', 'end', 'o', 's', 'n', '?', 'f'].includes(key) && !(demo && ['[', ']', 'r'].includes(key))) return;
      event.preventDefault();
      if (key === ' ') event.shiftKey ? deck.prev() : deck.next();
      else if (key === 'home') deck.slide(0);
      else if (key === 'end') deck.slide(sections.length - 1);
      else if (key === 'f') {
        fullscreenInitiator = required('main.slides');
        void fullscreen();
      }
      else if (['o', 's', 'n', '?'].includes(key)) showDialog({ o: 'overview', s: 'sources', n: 'notes', '?': 'help' }[key]);
      else performStep(demo, { '[': 'back', ']': 'next', r: 'reset' }[key]);
    });
    function updateMotion() {
      const enabled = motionEnabled && !reducedMotion.matches;
      deck.configure({ transition: enabled ? 'fade' : 'none' });
      motionButton.disabled = reducedMotion.matches;
      motionButton.setAttribute('aria-pressed', String(enabled));
      motionButton.textContent = enabled ? 'Motion on' : 'Motion off';
      motionButton.title = reducedMotion.matches ? 'Reduced-motion preference is active.' : 'Toggle optional slide fades.';
    }
    motionButton.addEventListener('click', () => { motionEnabled = !motionEnabled; updateMotion(); });
    reducedMotion.addEventListener('change', updateMotion);
    deck.on('slidechanged', updateSlide);
    await deck.initialize();
    ready = true;
    required('.reveal').removeAttribute('role');
    document.querySelector('.reveal .aria-status')?.remove();
    document.querySelectorAll('output').forEach(output => output.setAttribute('aria-live', 'off'));
    updateReadingView();
    updateMotion();
    updateSlide();
    startup.hidden = true;
    document.documentElement.dataset.deckReady = 'true';
  } catch (error) {
    showError(error);
  }
}());
