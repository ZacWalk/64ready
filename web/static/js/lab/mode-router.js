//
// @fileoverview Which mode the emulator page shows, kept in its address
// @module lab/mode-router
//
// The emulator is one page with the mode in the address's fragment, so
// moving between modes never reloads the page or the C64, while Back,
// bookmarks and shared links still land in the right mode:
//   (none), #basic, #asm, #games, #load   a mode; no fragment is BASIC
//   #games=rat72                          a mode with one of its programs
//   #asm&z=...                            a mode with a shared program (files.js)
// The mode tabs are plain links to those fragments, so a click, Back and
// Forward, and an edited address all arrive as one hashchange.
// A program named in the address is taken once and then dropped from it, so
// reloading a page whose code has been edited never brings back the original.
// /asm and /games serve this page opened in that mode. start() moves the
// ?mode= of an older link into the fragment, keeping what else it carried.
//

export const MODES = ['basic', 'asm', 'games', 'load'];
export const DEFAULT_MODE = 'basic';
const PATH_MODES = { '/asm': 'asm', '/games': 'games' };

//
// The mode and program named by an address.
// @param {{hash: string, search: string, pathname?: string}} location
// @returns {{mode: string, sample: string|null, named: boolean}} named is
//   false when the fragment does not name a mode
//
export function parseLocation({ hash = '', search = '', pathname = '' } = {}) {
    const params = new URLSearchParams(hash.replace(/^#/, ''));
    for (const [key, value] of params) {
        if (MODES.includes(key)) return { mode: key, sample: value || null, named: true };
    }
    const asked = new URLSearchParams(search).get('mode');
    if (MODES.includes(asked)) return { mode: asked, sample: null, named: false };
    const fromPath = PATH_MODES[pathname];
    return { mode: fromPath || DEFAULT_MODE, sample: null, named: false };
}

//
// A fragment naming `mode`, keeping the other parameters of `hash` (a shared
// program) exactly as they were written.
// @returns {string} Starting with '#'
//
export function fragmentFor(mode, hash = '') {
    const others = hash.replace(/^#/, '').split('&')
        .filter(part => part && !MODES.includes(part.split('=')[0]));
    return '#' + [mode, ...others].join('&');
}

export class ModeRouter {
    //
    // @param {Object} options
    // @param {HTMLElement} options.root - Gets data-mode; holds the [data-mode-tab] links
    // @param {Function} options.onChange - ({mode, sample, changed, initial}) => void
    // @param {Object} [options.titles] - Document title for each mode
    // @param {Window} [options.win]
    //
    constructor({ root, onChange, titles = {}, win = window }) {
        this.root = root;
        this.onChange = onChange;
        this.titles = titles;
        this.win = win;
        this.tabs = [...root.querySelectorAll('[data-mode-tab]')];
        this.mode = null;
    }

    start() {
        const { location, history } = this.win;
        const { mode, sample, named } = parseLocation(location);
        const hasQueryMode = new URLSearchParams(location.search).has('mode');
        if (hasQueryMode) {
            history.replaceState(null, '', location.pathname + fragmentFor(mode, location.hash));
        }
        this.win.addEventListener('hashchange', () => this.sync());
        this.bindTabKeys();
        this.apply(mode, sample, true, named || hasQueryMode);
    }

    sync() {
        const { mode, sample } = parseLocation(this.win.location);
        this.apply(mode, sample, false, true);
    }

    apply(mode, sample, initial, updateTitle = true) {
        const changed = mode !== this.mode;
        this.mode = mode;
        this.root.dataset.mode = mode;
        for (const tab of this.tabs) {
            const selected = tab.dataset.modeTab === mode;
            tab.setAttribute('aria-selected', String(selected));
            tab.tabIndex = selected ? 0 : -1;
        }
        if (updateTitle && this.titles[mode]) this.win.document.title = this.titles[mode];
        this.onChange({ mode, sample, changed, initial });
        // The program named in the address has been taken: drop it.
        if (sample !== null) this.forgetSample();
    }

    //
    // Show a mode, as clicking its tab does (Back returns from it).
    //
    go(mode) {
        if (mode !== this.mode) this.win.location.hash = mode;
    }

    forgetSample() {
        const { location, history } = this.win;
        history.replaceState(null, '', location.pathname + location.search + fragmentFor(this.mode, location.hash));
    }

    // The tabs are one stop for Tab; the arrow keys move between them and
    // Enter or Space shows one.
    bindTabKeys() {
        for (const [index, tab] of this.tabs.entries()) {
            tab.addEventListener('keydown', event => {
                const last = this.tabs.length - 1;
                const target = {
                    ArrowRight: index === last ? 0 : index + 1,
                    ArrowLeft: index === 0 ? last : index - 1,
                    Home: 0,
                    End: last
                }[event.key];
                if (target !== undefined) {
                    event.preventDefault();
                    this.tabs[target].focus();
                } else if (event.key === ' ') {
                    event.preventDefault();
                    tab.click();
                }
            });
        }
    }
}
