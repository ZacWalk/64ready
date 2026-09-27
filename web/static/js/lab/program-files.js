//
// @fileoverview File menu, drafts and share links for a lab editor
// @module lab/program-files
//
// Gives a CodeEditor a small File menu - open a file, save the source, save a
// runnable .prg, copy a share link - keeps a draft of the editor in
// localStorage, and restores a shared program (from the URL) or the draft
// when the page opens. The page decides what a .prg means for its language
// through the buildPrg/openPrg callbacks.
//
// @see https://www.turbo8bit.com/
//

import { downloadBlob, storage, encodeShareFragment, decodeShareFragment } from './files.js';

const DRAFT_SAVE_DELAY_MS = 400;

//
// @param {CodeEditor} editor
// @param {Object} options
// @param {string} options.draftKey - localStorage key for the draft
// @param {string} options.extension - Source file extension, e.g. 'bas'
// @param {Function} options.fileName - () => base name for downloads
// @param {Function} options.buildPrg - () => Uint8Array|null (reports its own errors)
// @param {Function} [options.openPrg] - (bytes) => source text, throws if unreadable
// @param {Function} options.say - (message) => void, for status messages
// @param {Function} [options.isPristine] - (text) => true if the text is an
//   unedited sample, which is not worth keeping as a draft
// @param {Function} [options.shareUrl] - (fragment) => the link to copy; by
//   default this page's address with the fragment
// @param {Function} [options.ownsShare] - (hash) => true if a shared program
//   in this fragment is for this editor (the page has several)
// @param {Function} [options.clearShare] - Take a restored program out of the
//   address, so reloading brings back the visitor's own draft
// @param {Function} [options.mayReplace] - () => true if the code in the editor
//   may go, asking the visitor if need be
// @param {Function} [options.onOpen] - Called when a file or a share link has
//   replaced the code, which is then no longer the page's sample
// @returns {{restore: Function, openShared: Function, keepDraft: Function}}
//
export function attachProgramFiles(editor, {
    draftKey, extension, fileName, buildPrg, openPrg, say, isPristine = () => false,
    shareUrl = fragment => `${location.origin}${location.pathname}#${fragment}`,
    ownsShare = () => true,
    clearShare = () => history.replaceState(null, '', location.pathname + location.search),
    mayReplace = () => true, onOpen = () => {}
}) {
    let saveTimer = null;
    // After a share link the visitor's own draft is out of sight. Until they
    // write code of their own, nothing may replace or remove it: not the
    // shared program, an unedited sample, or an empty editor.
    let sharedText = null;
    editor.onValueChange(value => {
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            // Checked when saving: the page marks a sample as pristine only
            // after putting it in the editor.
            const worthKeeping = value.trim() !== '' && !isPristine(value);
            if (sharedText !== null) {
                if (!worthKeeping || value === sharedText) return;
                sharedText = null;
            }
            if (worthKeeping) storage.set(draftKey, value);
            else storage.remove(draftKey);
        }, DRAFT_SAVE_DELAY_MS);
    });

    const menu = document.createElement('details');
    menu.className = 'editor-menu';
    menu.innerHTML = `
        <summary title="Open, save and share your program">File</summary>
        <div class="editor-menu-items">
            <button type="button" data-file-action="open">📂 Open file…</button>
            <button type="button" data-file-action="source">📄 Save source (.${extension})</button>
            <button type="button" data-file-action="prg">💾 Save program (.prg)</button>
            <button type="button" data-file-action="share">🔗 Copy share link</button>
        </div>
    `;
    const picker = document.createElement('input');
    picker.type = 'file';
    picker.accept = openPrg ? `.${extension},.txt,.prg` : `.${extension},.txt`;
    picker.hidden = true;
    editor.addToolbarItem(menu);
    // Outside the <details>, which stops rendering its content when closed.
    editor.addToolbarItem(picker);

    const close = () => {
        menu.open = false;
    };
    document.addEventListener('click', event => {
        if (menu.open && !menu.contains(event.target)) close();
    });
    menu.addEventListener('keydown', event => {
        if (event.key === 'Escape' && menu.open) {
            close();
            menu.querySelector('summary').focus();
        }
    });

    const actions = {
        open: () => picker.click(),

        source: () => {
            downloadBlob(new Blob([editor.getValue()], { type: 'text/plain' }),
                `${fileName()}.${extension}`);
            say(`Saved ${fileName()}.${extension}.`);
        },

        prg: () => {
            const bytes = buildPrg();
            if (!bytes) return;
            downloadBlob(new Blob([bytes], { type: 'application/octet-stream' }), `${fileName()}.prg`);
            say(`Saved ${fileName()}.prg - it also runs in other C64 emulators.`);
        },

        share: async () => {
            const url = shareUrl(await encodeShareFragment(editor.getValue()));
            try {
                await navigator.clipboard.writeText(url);
                say('Share link copied. Anyone who opens it gets this program.');
            } catch {
                history.replaceState(null, '', url);
                say('Copy the share link from the address bar.');
            }
        }
    };

    menu.addEventListener('click', event => {
        const action = event.target.closest('[data-file-action]')?.dataset.fileAction;
        if (!action) return;
        close();
        Promise.resolve(actions[action]()).catch(error => {
            console.error(`File action ${action} failed:`, error);
            say('That did not work. Please try again.');
        });
    });

    picker.addEventListener('change', async () => {
        const file = picker.files[0];
        picker.value = '';
        if (!file) return;
        try {
            const bytes = new Uint8Array(await file.arrayBuffer());
            const isPrg = file.name.toLowerCase().endsWith('.prg');
            if (isPrg && typeof openPrg !== 'function') {
                throw new Error('PRG files can only be opened in BASIC mode. Use LOAD mode to run binary PRG files.');
            }
            const text = isPrg ? openPrg(bytes) : new TextDecoder().decode(bytes);
            if (!mayReplace()) return;
            editor.setValue(text.replace(/\r\n?/g, '\n'));
            onOpen();
            say(`Opened ${file.name}.`);
        } catch (error) {
            say(`Could not open ${file.name}: ${error.message}`);
        }
    });

    // The program in the address, if it is one for this editor and readable.
    async function readShare() {
        try {
            if (ownsShare(location.hash)) return await decodeShareFragment(location.hash);
        } catch (error) {
            console.warn('Ignoring an unreadable share link:', error);
        }
        return null;
    }

    //
    // Put a shared program (from the URL fragment) or the saved draft into an
    // empty editor. The fragment is removed afterwards, so reloading brings
    // back the visitor's own draft, or their edits to the shared program.
    // @returns {Promise<string|null>} A message describing what was restored
    //
    async function restore() {
        const shared = await readShare();
        if (shared !== null) {
            clearShare();
            if (!editor.getValue()) {
                sharedText = shared.replace(/\r\n?/g, '\n');
                editor.setValue(shared);
                return 'Loaded a shared program. Press Run to try it.';
            }
        }
        const draft = storage.get(draftKey);
        if (draft && !editor.getValue()) {
            editor.setValue(draft);
            return 'Welcome back! Your last program has been restored.';
        }
        return null;
    }

    //
    // A share link followed once the editor is in use: ask before it replaces
    // the visitor's code. Does nothing if the address holds no program.
    //
    async function openShared() {
        const shared = await readShare();
        if (shared === null) return;
        clearShare();
        const text = shared.replace(/\r\n?/g, '\n');
        if (text === editor.getValue() || !mayReplace()) return;
        sharedText = text;
        editor.setValue(text);
        onOpen();
        say('Loaded a shared program. Press Run to try it.');
    }

    //
    // A link to a sample (#basic=balloon) puts that sample in the editor
    // instead of the visitor's draft. As after a share link, keep the draft
    // until they write code of their own.
    //
    function keepDraft() {
        if (storage.get(draftKey)) sharedText = '';
    }

    return { restore, openShared, keepDraft };
}
