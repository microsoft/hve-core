// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import { badge, confidenceMeta, EXECUTION_SUBAGENT_META, EXECUTION_TARGET_META, h, icon, ISOLATION_META, PHASE_STATUS, PRIORITY, riskTypeMeta, sr } from './dom.mjs';
import { progressMark } from './diagram.mjs';
import { ID_KINDS, LEGEND_GROUPS, LINK_ICONS } from './ids.mjs';

const section = (id, title, ...content) => h('section', { class: 'legend-section', 'aria-labelledby': id }, h('h3', { id, text: title }), ...content);

/**
 * The legend dialog's content: every ID family by phase from the ID table, in its color, what
 * each link icon and badge means, and how previews, comments, following, and history work.
 */
export function legendContent() {
    const groups = LEGEND_GROUPS.map((group) => {
        const kinds = ID_KINDS.filter((entry) => entry.phase === group.phase);
        return kinds.length ? h('div', { class: 'legend-group' },
            h('h4', { text: group.label }),
            h('dl', { class: 'legend-list' }, kinds.flatMap((entry) => [
                h('dt', null, h('span', { class: 'id-chip', text: entry.example })),
                h('dd', null, h('strong', { text: entry.kind }), ` ${entry.description}`),
            ]))) : null;
    }).filter(Boolean);
    return [
        h('div', { class: 'dialog-head' },
            h('h2', { id: 'legendTitle' }, icon('legend'), 'What the IDs and icons mean'),
            h('button', { type: 'button', class: 'icon-btn', 'data-close': '' }, icon('x'), sr('Close'))),
        section('legend-ids', 'IDs', h('p', { class: 'meta', text: 'RPI files number what they record. The canvas links these IDs wherever they appear, and each kind has its own color; the letters always say which kind it is.' }), ...groups),
        section('legend-icons', 'What a click does',
            h('dl', { class: 'legend-list legend-icons' }, LINK_ICONS.flatMap((entry) => [
                h('dt', null, h('span', { class: 'legend-icon' }, icon(entry.icon))),
                h('dd', null, h('strong', { text: entry.label }), ` ${entry.description}`),
            ]))),
        section('legend-badges', 'Levels and kinds',
            h('dl', { class: 'legend-list' },
                h('dt', null, h('span', { class: 'legend-badges' }, ['high', 'medium', 'low'].map((word) => badge(confidenceMeta(word), { strong: true })))),
                h('dd', null, h('strong', { text: 'Confidence' }), ' Three bars for high, two for medium, one for low.'),
                h('dt', null, h('span', { class: 'legend-badges' }, ['H', 'M', 'L'].map((key) => badge(PRIORITY[key], { strong: true })))),
                h('dd', null, h('strong', { text: 'Priority' }), ' Of a risk or open question.'),
                h('dt', null, h('span', { class: 'legend-badges' }, ['risk', 'open question', 'further research'].map((word) => badge(riskTypeMeta(word), { strong: true })))),
                h('dd', null, h('strong', { text: 'Type' }), ' Of a row in Risks and open questions.'),
                h('dt', null, h('span', { class: 'legend-badges' }, ['fresh-subagent', 'fresh-session', 'inline'].map((key) => badge(ISOLATION_META[key])))),
                h('dd', null, h('strong', { text: 'Isolation' }), ' How Critique, Review, or Refine ran: isolated fresh context or inline.'),
                h('dt', null, h('span', { class: 'legend-badges' }, [EXECUTION_TARGET_META['new-session'], EXECUTION_TARGET_META.coordinator, EXECUTION_SUBAGENT_META.use, EXECUTION_SUBAGENT_META.none].map((meta) => badge(meta)))),
                h('dd', null, h('strong', { text: 'Execution' }), ' Where a phase runs (new session or coordinator) and whether subagents are used.'))),
        section('legend-phase', 'Phase status circles',
            h('dl', { class: 'legend-list' },
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'dash-circle', label: 'Optional', tone: 'muted' }))),
                h('dd', null, 'Optional phase not selected to run yet (Challenge, Research, Critique, or Refine).'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'circle', label: 'Scheduled', tone: 'accent' }))),
                h('dd', null, 'Upcoming core phase or an optional phase scheduled/requested to run.'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'active', label: 'Running', tone: 'accent' }))),
                h('dd', null, 'Phase currently in progress.'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'check-circle', label: 'Completed', tone: 'success' }))),
                h('dd', null, 'Phase completed.'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'check-slash', label: 'Updating', tone: 'success' }))),
                h('dd', null, 'Refresh arc with checkmark: completed earlier and scheduled to update or partially repeat with new information (for example after requesting Research).'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge({ icon: 'slash-circle', label: 'Disabled', tone: 'muted' }))),
                h('dd', null, 'Optional phase explicitly disabled.'),
                h('dt', null, h('span', { class: 'legend-badges' }, badge(PHASE_STATUS.provided))),
                h('dd', null, `${PHASE_STATUS.provided.tip}. A provided phase's Source section says where its work came from. While the agent works in the phase, it shows In progress; once the session stops there, it shows Provided.`))),
        section('legend-comments', 'Comments and the canvas menu',
            h('ul', { class: 'legend-steps' },
                h('li', { text: 'Hover a paragraph, list item, table row, or heading, and choose the speech bubble beside it to comment on exactly that part.' }),
                h('li', { text: 'Right-click for the canvas menu: comment, suggest an edit, copy, go back or forward. Hold Shift as you right-click for the host\'s own menu, such as VS Code\'s.' }),
                h('li', { text: 'From the keyboard, Shift+F10 opens the canvas menu for the focused item.' }))),
        section('legend-follow', 'Following the agent',
            h('p', { text: 'While the top of the canvas shows Live, the canvas moves to the loop and phase the agent works in. Choosing a phase, loop, or session yourself stops following, and the control shows Follow agent; press it, or f, to catch up.' })),
        section('legend-previews', 'Previews',
            h('ul', { class: 'legend-steps' },
                h('li', { text: 'Hover over an ID, or move focus to it, to see the whole item.' }),
                h('li', { text: 'To pin the preview, keep the pointer on the ID until the ring around the pin fills, press the pin, or middle-click the ID. From the keyboard, press Down Arrow. Press the pin again to unpin it.' }),
                h('li', { text: 'In a pinned preview, hover or focus an ID to preview it too.' }),
                h('li', { text: 'Escape closes the newest preview. Clicking an ID goes to it.' }))),
        section('legend-map', 'Change map',
            h('ul', { class: 'legend-steps' },
                h('li', { text: 'A plan\'s change map draws the result of its phases, and a Before when the plan changes how parts connect. Each box is a folder, module, file, or document where changes land, with the parts that change beside the parts they touch. Arrows point from a part to what it uses.' }),
                h('li', null, h('span', { class: 'legend-swatch is-new' }), ' A dashed border marks a new part or box, ', h('span', { class: 'legend-swatch is-changed' }), ' a thick border a changed part, and ', h('span', { class: 'legend-swatch is-removed' }), ' a dotted border a part the plan removes, which only Before shows.'),
                h('li', { text: 'A marked part\'s last line, such as "changed · P24", names the phases that make the change. In Plan, Highlight fills one phase\'s parts.' }),
                h('li', null, 'In Implement, ', h('span', { class: 'legend-swatch is-done has-mark' }, progressMark('done')), ' a check marks a part whose change is done, ', h('span', { class: 'legend-swatch is-active has-mark' }, progressMark('active')), ' a dot one in progress, and ', h('span', { class: 'legend-swatch is-needed has-mark' }, progressMark('needed')), ' a hollow circle one still needed. In a contrast theme, done parts are also hatched.'),
                h('li', { text: 'Hover or focus a changed part to see its change, its phases, and the tasks that change it; it goes away when you move off. Click the part, press Enter on it, or press the pin to pin it, then go to a task.' }))),
        section('legend-history', 'Back and forward',
            h('p', { text: 'The arrows beside the phase title, or Alt with the left or right arrow key, retrace the places you moved to, across phases and tasks.' })),
    ];
}
