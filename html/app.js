'use strict';

const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'lumo-postalmap';
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

const state = { saved: null, draft: null, defaults: null, packs: {}, info: {}, commands: {}, preview: '' };
let draftTimer = null;

function post(name, data = {}) {
    return fetch(`https://${RESOURCE}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).then(r => r.json()).catch(() => ({}));
}

const pad = n => String(n).padStart(2, '0');
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const isDirty = () => state.saved && !same(sortKeys(state.draft), sortKeys(state.saved));

function sortKeys(o) {
    return Object.keys(o || {}).sort().reduce((acc, k) => (acc[k] = o[k], acc), {});
}

// Hour pickers
$$('select[data-hours]').forEach(sel => {
    for (let h = 0; h < 24; h++) sel.add(new Option(`${pad(h)}:00`, h));
});

// Rendering ---------------------------------------------------------------------

function showWhen(rule) {
    const m = rule.match(/^(\w+)(=|>)(.+)$/);
    if (!m) return true;
    const v = state.draft[m[1]];
    if (m[2] === '>') return Number(v) > Number(m[3]);
    return String(v) === m[3];
}

function render() {
    const d = state.draft;
    if (!d) return;

    $$('.seg[data-key], .cards[data-key]').forEach(group => {
        $$('[data-value]', group).forEach(b => b.classList.toggle('on', b.dataset.value === String(d[group.dataset.key])));
    });
    $$('[data-preview] button').forEach(b => b.classList.toggle('on', b.dataset.value === state.preview));

    $$('input[type=checkbox][data-key]').forEach(i => { i.checked = !!d[i.dataset.key]; });
    $$('select[data-key]').forEach(s => { s.value = d[s.dataset.key]; });
    $$('input[type=range][data-key]').forEach(r => {
        r.value = d[r.dataset.key];
        const fill = (r.value - r.min) / (r.max - r.min) * 100;
        r.style.setProperty('--fill', `${fill}%`);
    });
    $$('[data-out]').forEach(o => { o.textContent = d[o.dataset.out]; });

    $$('[data-show-when]').forEach(el => { el.hidden = !showWhen(el.dataset.showWhen); });

    // Packs that are not installed cannot be picked.
    $$('.card[data-pack]').forEach(c => {
        const missing = !state.packs[c.dataset.pack];
        c.disabled = missing;
        const sub = $('[data-missing]', c);
        if (sub) {
            sub.dataset.text = sub.dataset.text || sub.textContent;
            sub.textContent = missing ? sub.dataset.missing : sub.dataset.text;
        }
    });
    $$('input[data-pack]').forEach(i => {
        const missing = !state.packs[i.dataset.pack];
        i.disabled = missing;
        i.closest('.toggle').classList.toggle('disabled', missing);
    });

    $('#dirty').hidden = !isDirty();
    $('[data-action="save"]').disabled = !isDirty();
    renderInfo();
}

function renderInfo() {
    const i = state.info || {};
    const night = i.phase === 'night';
    $('#phase-dot').classList.toggle('night', night);
    const names = { standard: 'standard', postals: 'postal', streets: 'street names', all: 'postal + street names' };
    const map = state.draft && state.draft.map;
    const mapName = map && map !== 'standard' && state.packs[map] ? names[map] : names.standard;
    $('#status-text').textContent = `Showing the ${night ? 'night' : 'day'} ${mapName} map`;

    const parts = [];
    if (i.hour !== undefined) parts.push(`In-game ${pad(i.hour)}:${pad(i.minute)}`);
    if (state.preview) parts.push(`previewing ${state.preview}`);
    if (i.loading) parts.push('<span class="warn">loading map tiles&hellip;</span>');
    // Map files for a newer build work on older ones; the extra blips just go unused.
    if (i.gameBuild) parts.push(`build ${i.gameBuild}`);
    $('#status-sub').innerHTML = parts.join(' &middot; ');
    $('#version').textContent = `Lumo Postal Map ${i.version || ''}`.trim();

}

function renderCommands() {
    const c = state.commands;
    const player = $('[data-cmd="player"]');
    if (player) player.textContent = `/${c.player} day | night | auto`;
}

// Editing -----------------------------------------------------------------------

function set(key, value) {
    state.draft[key] = value;
    render();
    clearTimeout(draftTimer);
    draftTimer = setTimeout(() => {
        post('draft', { settings: state.draft }).then(r => { if (r.info) { state.info = r.info; renderInfo(); } });
    }, 120);
}

document.addEventListener('click', e => {
    const opt = e.target.closest('.seg[data-key] [data-value], .cards[data-key] [data-value]');
    if (opt && !opt.disabled) {
        set(opt.closest('[data-key]').dataset.key, opt.dataset.value);
        return;
    }
    const prev = e.target.closest('[data-preview] [data-value]');
    if (prev) {
        state.preview = prev.dataset.value;
        render();
        post('preview', { phase: state.preview || null }).then(r => { if (r.info) { state.info = r.info; renderInfo(); } });
        return;
    }
    const action = e.target.closest('[data-action]');
    if (action && !action.disabled) actions[action.dataset.action]();
});

document.addEventListener('change', e => {
    const t = e.target;
    if (t.matches('input[type=checkbox][data-key]')) {
        set(t.dataset.key, t.checked);
    } else if (t.matches('select[data-key]')) {
        set(t.dataset.key, Number(t.value));
    }
});

document.addEventListener('input', e => {
    const t = e.target;
    if (t.matches('input[type=range][data-key]')) set(t.dataset.key, Number(t.value));
});

const actions = {
    close() { post('close'); },
    discard() {
        state.draft = { ...state.saved };
        render();
        post('draft', { settings: null });
    },
    save() { post('save', { settings: state.draft }); },
    reset() { post('reset'); },
};

document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && !$('#panel').hidden) post('close');
});

// Messages from the game --------------------------------------------------------

const handlers = {
    open(m) {
        state.saved = { ...m.settings };
        state.draft = { ...m.settings };
        state.defaults = m.defaults;
        state.packs = m.packs || {};
        state.info = m.info || {};
        state.commands = m.commands || {};
        state.preview = '';
        renderCommands();
        $('#panel').hidden = false;
        render();
    },
    close() { $('#panel').hidden = true; },
    info(m) { state.info = m.info; renderInfo(); },
    saved(m) {
        state.saved = { ...m.settings };
        state.draft = { ...m.settings };
        state.packs = m.packs || state.packs;
        render();
    },
};

window.addEventListener('message', e => {
    const m = e.data;
    if (m && handlers[m.action]) handlers[m.action](m);
});

// Design check from disk only: open index.html?demo in a browser to see sample data.
// In game the page stays empty until the server opens it for an admin.
if (location.protocol === 'file:' && location.search.includes('demo')) {
    const sample = {
        map: 'all', cycle: 'auto', dayStart: 6, nightStart: 20, playerToggle: true,
        cayo: true, cayoWorld: true, radarBacking: true, radarBackingSquare: true,
    };
    handlers.open({
        settings: sample, defaults: sample,
        packs: { night: true, streets: true, streetsNight: true, postals: true, postalsNight: true, all: true, allNight: true, cayo: true, cayoNight: true },
        commands: { settings: 'mapsettings', player: 'minimap' },
        info: { version: '1.0.1', gameBuild: 3889, mapBuild: 3889, hour: 21, minute: 34, phase: 'night', hud: 'lumo-ui' },
    });
}
