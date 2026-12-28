// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT
// cspell:words titlebar noopener noreferrer contenteditable arrowright arrowleft slidechanged
(function () {
  'use strict';
  const startup = document.querySelector('#startup');
  if (!globalThis.Reveal || !globalThis.HVEContent || !globalThis.HVEComponents) {
    startup.setAttribute('role', 'alert');
    return;
  }
  const { sources, demos, rpiAgentSelection, participationQuestion, moveStep } = globalThis.HVEContent;
  const { element, icon, renderExample, renderAgentCue } = globalThis.HVEComponents;
  const states = new Map();
  const sections = [...document.querySelectorAll('.slides > section')];
  const dialog = document.querySelector('#detail-dialog');
  const dialogContent = document.querySelector('#dialog-content');
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const motionButton = document.querySelector('#motion-button');
  const previous = document.querySelector('#previous-slide');
  const next = document.querySelector('#next-slide');
  const readingButton = document.createElement('button');
  readingButton.type = 'button';
  readingButton.id = 'reading-button';
  readingButton.textContent = 'Reading view';
  motionButton.before(readingButton);
  const compactView = matchMedia('(max-width: 1100px), (max-height: 700px)');
  let readingView = compactView.matches;
  let returnFocus = null;
  let ready = false;
  let motionEnabled = false;

  document.querySelector('main.slides').setAttribute('aria-roledescription', 'presentation');
  sections.forEach((section, index) => {
    section.setAttribute('role', 'group');
    section.setAttribute('aria-roledescription', 'slide');
    section.setAttribute('aria-label', `${section.dataset.title}, ${index + 1} of ${sections.length}`);
  });

  document.querySelector('#participation-example').append(renderExample(participationQuestion, { headingLevel: 3 }));
  document.querySelector('#agent-selection-example').append(renderExample(rpiAgentSelection));
  // RPI slides carry the agent reminder in the top-right meta band, after any fidelity tag.
  document.querySelectorAll('section[data-rpi-agent]').forEach(section => {
    let meta = section.querySelector(':scope > .slide-meta');
    if (!meta) {
      meta = element('div', 'slide-meta');
      section.prepend(meta);
    }
    meta.append(renderAgentCue(opener => showDialog('agent', opener)));
  });

  function announce(text) {
    document.querySelector('#announcement').textContent = text;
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
      announce(text);
    }, ANNOUNCE_SETTLE_MS);
  }

  function renderDemo(host, speak = false) {
    const name = host.dataset.demo;
    const demo = demos[name];
    const index = states.get(name);
    const step = demo.steps[index];
    host.querySelectorAll('.demo-phases li').forEach(item => {
      if (item.textContent === step.phase) item.setAttribute('aria-current', 'step');
      else item.removeAttribute('aria-current');
    });
    host.querySelector('.demo-state strong').textContent = step.state;
    host.querySelector('.demo-state p').textContent = name === 'install' ? 'Installation example' : 'Illustrative workflow';
    const titlebar = host.querySelector('.demo-main .editor-bar');
    titlebar.replaceChildren(icon(step.kind === 'graph' ? 'branch' : 'sparkle'), element('span', '', step.context), element('span', 'surface-tag', 'Reconstructed'));
    host.querySelector('.demo-heading h3').textContent = step.title;
    host.querySelector('.demo-heading p').textContent = `Step ${index + 1} of ${demo.steps.length} / ${step.phase}`;
    const body = host.querySelector('.demo-body');
    const hadComponentFocus = body.contains(document.activeElement);
    body.dataset.component = step.kind;
    body.replaceChildren(renderExample(step, {
      advance: () => performStep(host, 'next'),
      back: () => performStep(host, 'back')
    }));
    host.querySelector('.demo-insight').textContent = step.insight;
    host.querySelector('.demo-count').textContent = `${index + 1} / ${demo.steps.length}`;
    const back = host.querySelector('[data-action="back"]');
    const forward = host.querySelector('[data-action="next"]');
    const focused = document.activeElement;
    back.disabled = index === 0;
    forward.disabled = index === demo.steps.length - 1;
    if (focused === back && back.disabled) forward.focus();
    if (focused === forward && forward.disabled) back.focus();
    if (hadComponentFocus) {
      const target = body.querySelector('[data-install-focus], [data-install-action]');
      if (target) target.focus();
      else (forward.disabled ? back : forward).focus();
    }
    if (speak) announceStepAfterFocusSettles(name, index, `${demo.label}, step ${index + 1} of ${demo.steps.length}. ${step.phase}: ${step.title}. ${step.state}.`);
  }

  function performStep(host, action) {
    const name = host.dataset.demo;
    states.set(name, moveStep(states.get(name), action, demos[name].steps.length));
    renderDemo(host, true);
  }

  document.querySelectorAll('[data-demo]').forEach(host => {
    const demo = demos[host.dataset.demo];
    if (!demo) throw new Error(`Missing demo content: ${host.dataset.demo}`);
    states.set(host.dataset.demo, 0);
    const sidebar = element('div', 'demo-sidebar');
    sidebar.append(element('span', 'label', demo.label));
    const phases = element('ol', 'demo-phases');
    phases.setAttribute('aria-label', demo.label);
    demo.phases.forEach(phase => phases.append(element('li', '', phase)));
    const state = element('div', 'demo-state');
    state.append(element('strong'), element('p'));
    sidebar.append(phases, state, element('div', 'demo-insight'));
    const main = element('div', 'demo-main');
    const heading = element('div', 'demo-heading');
    heading.append(element('h3'), element('p'));
    const controls = element('div', 'demo-controls');
    controls.setAttribute('role', 'group');
    controls.setAttribute('aria-label', `${demo.label} step controls`);
    for (const [action, label] of [['back', 'Back'], ['next', 'Next step'], ['reset', 'Reset']]) {
      const button = element('button', action === 'reset' ? 'demo-reset' : '', label);
      button.type = 'button';
      button.dataset.action = action;
      button.addEventListener('click', () => performStep(host, action));
      controls.append(button);
    }
    controls.append(element('output', 'demo-count'));
    main.append(element('div', 'editor-bar'), heading, element('div', 'demo-body'), controls);
    host.append(sidebar, main);
    renderDemo(host);
  });

  const deck = new Reveal({
    width: 1600, height: 900, margin: 0.015, center: false,
    controls: false, progress: false, hash: true, history: true,
    keyboard: false, overview: false, transition: 'none',
    transitionSpeed: 'fast', backgroundTransition: 'none',
    touch: true, loop: false, autoSlide: 0, help: false, scrollActivationWidth: null,
    postMessage: false, postMessageEvents: false,
    disableLayout: false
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
    if (focused instanceof Element && focused.closest('section[inert]')) document.querySelector('main.slides').focus();
    document.querySelector('#slide-count').textContent = `${index + 1} / ${sections.length}`;
    document.querySelector('#chapter-label').textContent = current.dataset.chapter;
    document.title = `${current.dataset.title} | HVE Core`;
    previous.disabled = index === 0;
    next.disabled = index === sections.length - 1;
    if (document.activeElement === previous && previous.disabled) next.focus();
    if (document.activeElement === next && next.disabled) previous.focus();
    announce(`Slide ${index + 1} of ${sections.length}. ${current.dataset.title}`);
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
  }).observe(document.querySelector('#presenter-controls'));

  function sourceList(ids) {
    const list = element('ol', 'source-list');
    ids.forEach(id => {
      const source = sources[id];
      if (!source) throw new Error(`Missing source: ${id}`);
      const item = document.createElement('li');
      const link = element('a', '', source.title);
      link.href = source.url;
      link.target = '_blank';
      link.rel = 'noopener noreferrer';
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
    const title = document.querySelector('#dialog-title');
    dialog.dataset.view = kind;
    if (kind === 'agent') {
      title.textContent = 'Select RPI Agent in VS Code Chat';
      dialogContent.append(renderExample(rpiAgentSelection));
      dialogContent.append(element('p', 'source-note', 'RPI Agent coordinates the phases. The skills can also run on their own. This example does not change your Chat agent or permissions.'));
    } else if (kind === 'sources') {
      title.textContent = `Sources / ${current.dataset.title}`;
      dialogContent.append(element('p', '', 'HVE references checked October 21, 2026, against commit 301cad63 unless a historical version is named. VS Code and Copilot CLI references were checked September 10, 2026. Example transcripts and results are scripted.'));
      dialogContent.append(sourceList(current.dataset.sources.split(',')));
      if (current.dataset.chapter === 'Plugins') {
        dialogContent.append(element('p', 'source-note', 'VS Code can read plugins installed by CLI in the same user home. VS Code-managed installations use a separate path by default. Manual sharing, remote environments, profiles and policy can affect discovery. This walkthrough does not install plugins.'));
      }
      const all = document.createElement('details');
      all.append(element('summary', '', 'All references and visual provenance'), sourceList(Object.keys(sources)));
      dialogContent.append(all);
    } else if (kind === 'notes') {
      title.textContent = `Presenter notes / ${current.dataset.title}`;
      dialogContent.append(element('p', '', current.querySelector('.notes').textContent));
      dialogContent.append(element('p', 'source-note', 'Anyone who receives the deck can read these notes. The examples are scripted; no live agent or installer runs here.'));
    } else if (kind === 'overview') {
      title.textContent = 'Slide index';
      const index = element('div', 'slide-index');
      sections.forEach((section, i) => {
        const button = element('button');
        button.type = 'button';
        button.append(element('small', '', `${String(i + 1).padStart(2, '0')} / ${section.dataset.chapter}`), element('span', '', section.dataset.title));
        if (section === current) button.setAttribute('aria-current', 'page');
        button.addEventListener('click', () => { dialog.close(); deck.slide(i); });
        index.append(button);
      });
      dialogContent.append(index);
    } else {
      title.textContent = 'Presentation keys';
      const grid = element('div', 'key-grid');
      [
        ['Left / Right', 'Previous / next slide, including from a focused button or link. Page Up / Page Down and Space also navigate.'],
        ['Home / End', 'First / last slide.'],
        ['[ / ]', 'Previous / next demonstration step on a demo slide.'],
        ['R', 'Reset only the current demonstration.'],
        ['O', 'Open the slide index.'],
        ['S / N / ?', 'Sources / presenter notes / this help.'],
        ['F', 'Toggle full screen when the browser supports it.'],
        ['Motion button', 'Optional short slide fades. Off by default; reduced-motion preference takes priority.'],
        ['Escape', 'Close a dialog and return focus; exits browser full screen.'],
        ['Tab / Enter', 'Reach and activate visible controls. Space and letter shortcuts do not take keys from focused controls.']
      ].forEach(([key, description]) => grid.append(element('kbd', '', key), element('span', '', description)));
      dialogContent.append(grid, element('p', 'source-note', 'Slides and demo steps are separate. Steps are preserved when revisiting a slide. Reload restores the slide URL but resets all demonstrations. Reduced-motion preference disables transitions. Character shortcuts work only when the presentation surface has focus. Reading view provides unscaled, scrollable content and starts automatically on compact screens.'));
    }
    if (!dialog.open) dialog.showModal();
    dialog.scrollTop = 0;
    dialogContent.scrollTop = 0;
    document.querySelector('#close-dialog').focus();
  }

  dialog.addEventListener('close', () => {
    const active = document.activeElement;
    // Native restoration or a new user focus choice can precede the queued close event.
    if (active instanceof HTMLElement && active !== document.body && active !== document.documentElement
      && !dialog.contains(active) && !active.closest('[inert]')) return;
    if (returnFocus?.isConnected && !returnFocus.closest('[inert]') && !returnFocus.disabled) returnFocus.focus();
    else document.querySelector('#overview-button').focus();
  });
  dialog.addEventListener('keydown', event => {
    if (event.key !== 'Tab') return;
    const focusable = [...dialog.querySelectorAll('button, a[href], summary, input, select, textarea, [tabindex]:not([tabindex="-1"])')]
      .filter(node => {
        const closedDetails = node.closest('details:not([open])');
        return !node.disabled && (!closedDetails || node === closedDetails.querySelector(':scope > summary'))
          && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== 'hidden';
      });
    const first = focusable[0];
    const last = focusable.at(-1);
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault();
      last.focus();
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault();
      first.focus();
    }
  });
  document.querySelector('#close-dialog').addEventListener('click', () => dialog.close());
  document.querySelectorAll('[data-dialog]').forEach(button => button.addEventListener('click', () => showDialog(button.dataset.dialog, button)));
  document.querySelector('#overview-button').addEventListener('click', event => showDialog('overview', event.currentTarget));
  previous.addEventListener('click', () => { if (ready) deck.prev(); });
  next.addEventListener('click', () => { if (ready) deck.next(); });

  async function fullscreen() {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else if (document.documentElement.requestFullscreen) await document.documentElement.requestFullscreen();
      else throw new Error('Full screen is unavailable in this browser. Use the browser full-screen command.');
    } catch (error) {
      showDialog('help');
      dialogContent.prepend(element('p', 'source-note', `Full screen could not start: ${error.message}`));
    }
  }
  const fullscreenButton = document.querySelector('#fullscreen-button');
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
    if (target?.closest('input, textarea, select, [contenteditable="true"]')) return;
    if (Object.hasOwn(pagingKeys, key)) {
      event.preventDefault();
      if (pagingKeys[key] > 0) deck.next();
      else deck.prev();
      return;
    }
    if (target?.closest('button, a, summary')) return;
    if (key.length === 1 && target !== document.querySelector('main.slides')) return;
    const activeDemo = deck.getCurrentSlide().querySelector('[data-demo]');
    const handled = [' ', 'home', 'end', 'o', 's', 'n', '?', 'f'].includes(key)
      || (activeDemo && ['[', ']', 'r'].includes(key));
    if (!handled) return;
    event.preventDefault();
    if (key === ' ') event.shiftKey ? deck.prev() : deck.next();
    else if (key === 'home') deck.slide(0);
    else if (key === 'end') deck.slide(sections.length - 1);
    else if (key === 'f') {
      fullscreenInitiator = document.querySelector('main.slides');
      void fullscreen();
    }
    else if (['o', 's', 'n', '?'].includes(key)) showDialog({ o: 'overview', s: 'sources', n: 'notes', '?': 'help' }[key]);
    else performStep(activeDemo, { '[': 'back', ']': 'next', r: 'reset' }[key]);
  });
  function updateMotion() {
    const effective = motionEnabled && !reducedMotion.matches;
    deck.configure({ transition: effective ? 'fade' : 'none' });
    motionButton.setAttribute('aria-pressed', String(effective));
    motionButton.textContent = effective ? 'Motion on' : 'Motion off';
    motionButton.disabled = reducedMotion.matches;
    motionButton.title = reducedMotion.matches ? 'Reduced-motion preference is active' : 'Toggle optional slide fades';
  }
  motionButton.addEventListener('click', () => { motionEnabled = !motionEnabled; updateMotion(); });
  reducedMotion.addEventListener('change', updateMotion);
  deck.on('slidechanged', updateSlide);
  deck.initialize().then(() => {
    ready = true;
    document.querySelector('.reveal').removeAttribute('role');
    document.querySelector('.reveal .aria-status')?.remove();
    document.querySelectorAll('output').forEach(output => output.setAttribute('aria-live', 'off'));
    updateReadingView();
    updateMotion();
    startup.hidden = true;
    document.documentElement.dataset.deckReady = 'true';
    updateSlide();
  }).catch(error => {
    startup.textContent = `The presentation could not initialize: ${error.message}`;
    startup.setAttribute('role', 'alert');
  });
}());
