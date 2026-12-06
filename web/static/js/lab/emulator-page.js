//
// @fileoverview The emulator page: one C64, four modes
// @module lab/emulator-page
//
// The composition root of templates/emulator.html. It makes the one
// C64Emulator, its disk drive and the controls around the screen, and builds
// each mode's controller the first time that mode is shown. Changing mode
// only changes what the page shows (mode-router.js); the C64 runs on.
//
// Who may reset the machine: a mode's own Run decides (BASIC listings and
// games start on a fresh C64), and so does the Reset button. Moving between
// modes never does.
//

import { C64Emulator } from '../emulator/emulator.js';
import { VirtualDrive } from '../emulator/virtual-drive.js';
import { ExampleLibrary } from '../examples.js';
import { attachScreenTools } from './screen-tools.js';
import { attachInputControls } from './input-controls.js';
import { attachMonitorDock } from './monitor-dock.js';
import { attachProgramView } from './program-view.js';
import { MemoryViewer } from './memory-viewer.js';
import { ModeRouter, parseLocation } from './mode-router.js';
import { MediaShelf } from './media-shelf.js';
import { createExplainer } from './code-explain.js';
import { createBasicMode } from './basic-mode.js';
import { createAsmMode, createCpuDisplay } from './asm-mode.js';
import { createLoadMode } from './load-mode.js';

const $ = id => document.getElementById(id);
const root = $('emulator');
const status = $('emulator-status');
const libraries = JSON.parse($('emulatorLibraries').textContent);
const reducedMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
const narrowViewport = window.matchMedia?.('(max-width: 1024px)').matches ?? false;

const emulator = new C64Emulator('screen', { audioEnabled: false });
emulator.start();
emulator.enableKeyboard();
window.emulator = emulator;

// Drive 8 is always connected, as it would be on a desk: BASIC can
// LOAD"$",8 whatever the mode. LOAD mode puts disks in it.
const drive = new VirtualDrive();
drive.attach(emulator.machine);

const muteButton = $('muteBtn');
emulator.bindMuteButton(muteButton, status);
// Games turn the sound on as they start, unless the visitor has chosen.
const sound = {
    chosen: false,
    turnOnForRun() {
        if (!this.chosen && !emulator.audioEnabled) muteButton.click();
    }
};
muteButton.addEventListener('click', () => { sound.chosen = true; });

let monitorDock = null;
const screenTools = attachScreenTools(emulator, {
    frame: $('screenFrame'),
    toolbar: $('screenToolbar'),
    inspector: $('screenInspector'),
    status,
    theatre: root,
    isInspectorActive: () => monitorDock?.current === 'screen',
    onShowFullscreenMonitor: () => {
        const fallback = current?.name === 'asm' || current?.name === 'games' ? 'cpu' : 'basic';
        monitorDock?.open(fallback);
    }
});

const controllers = {};
const opened = {};
let current = null;

const input = attachInputControls(emulator,
    { deck: $('screenDeck'), hint: $('inputHint'), screenHint: $('screenHint') },
    () => current?.editor ?? null);
const focusScreen = input.focusScreen;
const showScreen = () => $('screenFrame').scrollIntoView({
    behavior: reducedMotion() ? 'auto' : 'smooth',
    block: 'nearest'
});

const memoryViewer = new MemoryViewer($('memoryViewer'), emulator.machine, {
    resolve: name => current?.symbol?.(name),
    programStart: () => current?.programStart ?? 0xC000
});

// The BASIC monitor lives in the shared dock, so it can inspect a BASIC
// program loaded from a disk even before BASIC mode has been opened.
const programView = attachProgramView(emulator, null, $('programView'));
programView.setActive(false);

// When 6510 & Memory is chosen outside ASSEMBLY/GAMES (e.g. from BASIC or
// LOAD), this lightweight loop keeps the registers and memory live.
const renderIdleCpu = createCpuDisplay(emulator.machine, $('monitor'));
let idleCpuLoopId = null;
let idleCpuFrames = 0;
function idleCpuTick() {
    idleCpuLoopId = null;
    if (monitorDock?.current !== 'cpu' || current?.name === 'asm' || current?.name === 'games') return;
    renderIdleCpu();
    if (!emulator.paused && ++idleCpuFrames >= 6) {
        idleCpuFrames = 0;
        memoryViewer.refresh();
    }
    idleCpuLoopId = requestAnimationFrame(idleCpuTick);
}
function syncMonitorActivity() {
    const chosen = monitorDock?.current ?? 'off';
    const cpuOwnedByMode = current?.name === 'asm' || current?.name === 'games';
    programView.setActive(chosen === 'basic');
    controllers.asm?.setMonitorVisible(chosen === 'cpu');
    controllers.games?.setMonitorVisible(chosen === 'cpu');
    screenTools.syncInspector();
    if (chosen === 'cpu' && !cpuOwnedByMode) {
        if (idleCpuLoopId === null) {
            memoryViewer.refresh();
            idleCpuLoopId = requestAnimationFrame(idleCpuTick);
        }
    } else if (idleCpuLoopId !== null) {
        cancelAnimationFrame(idleCpuLoopId);
        idleCpuLoopId = null;
    }
}

monitorDock = attachMonitorDock({
    frame: $('screenFrame'),
    dock: $('monitorDock'),
    compact: narrowViewport,
    onChange: () => syncMonitorActivity()
});

// A share link names its mode, so a program shared from GAMES opens there.
const filesFor = mode => ({
    shareUrl: fragment => `${location.origin}${location.pathname}#${mode}&${fragment}`,
    ownsShare: hash => parseLocation({ hash, pathname: location.pathname }).mode === mode,
    clearShare: () => history.replaceState(null, '', `${location.pathname}#${mode}`)
});

const library = (name, base) => new ExampleLibrary(null, root.dataset[base]).load(libraries[name]);

// The editors' explain line. Addresses come from the memory map, fetched the
// first time one is pointed at.
const explainer = createExplainer({
    addressHelpUrl: root.dataset.addressHelp,
    onReady: () => {
        for (const controller of Object.values(controllers)) controller.editor?.refreshExplain?.();
    }
});

// GAMES chooses with tiles rather than a <select>.
const gameTiles = [...document.querySelectorAll('[data-game]')];
let chosenGame = '';
const gamePicker = {
    get value() { return chosenGame; },
    set value(id) {
        chosenGame = id;
        for (const tile of gameTiles) {
            const chosen = tile.dataset.game === id;
            tile.classList.toggle('current', chosen);
            tile.setAttribute('aria-pressed', String(chosen));
        }
    }
};

const shared = { emulator, status, showScreen, focusScreen, explain: explainer.explain };
const factories = {
    basic: () => createBasicMode({
        ...shared,
        examples: library('basic', 'basicBase'),
        select: $('basicSample'),
        caption: $('basicCaption'),
        editorHost: $('basic-editor'),
        programViewRoot: $('programView'),
        programView,
        files: filesFor('basic')
    }),
    asm: () => {
        const controller = createAsmMode({
            ...shared,
            name: 'asm',
            examples: library('asm', 'asmBase'),
            picker: $('asmSample'),
            caption: $('asmCaption'),
            editorHost: $('asm-editor'),
            monitorRoot: $('monitor'),
            memoryViewer,
            onOpenMonitor: () => monitorDock.open('cpu'),
            files: filesFor('asm')
        });
        controller.setMonitorVisible(monitorDock.current === 'cpu');
        return controller;
    },
    games: () => {
        const controller = createAsmMode({
            ...shared,
            name: 'games',
            examples: library('games', 'gamesBase'),
            picker: gamePicker,
            caption: $('gamesCaption'),
            editorHost: $('games-editor'),
            monitorRoot: $('monitor'),
            memoryViewer,
            defaultSample: libraries.games[0]?.id,
            draftKey: 'turbo8bit.games.draft',
            resetOnRun: true,
            focusScreenOnRun: true,
            sound,
            onOpenMonitor: () => monitorDock.open('cpu'),
            describe: game => game ? `${game.summary} Controls: ${game.controls}` : '',
            files: filesFor('games')
        });
        controller.setMonitorVisible(monitorDock.current === 'cpu');
        return controller;
    },
    load: () => createLoadMode({
        ...shared,
        drive,
        shelf: new MediaShelf(),
        root,
        $,
        demoDiskUrl: root.dataset.demoDisk
    })
};

//
// A mode's controller, built and opened the first time it is needed. A
// program named in the address goes into the editor as it opens.
//
function controllerFor(mode, sample = null) {
    if (!controllers[mode]) {
        controllers[mode] = factories[mode]();
        opened[mode] = Promise.resolve(controllers[mode].init?.(sample)).catch(error => {
            console.error(`Could not open ${mode}:`, error);
        });
    }
    return controllers[mode];
}

async function show({ mode, sample, changed, initial }) {
    const fresh = !controllers[mode];
    const controller = controllerFor(mode, sample);
    if (changed) {
        current?.deactivate?.();
        if (!initial) status.textContent = '';
        current = controller;
        controller.activate?.();
        input.setMode(mode);
        monitorDock.setMode(mode);
    }
    await opened[mode];
    if (!sample) return;
    if (mode === 'games') {
        // A link to a game plays it; the sound waits for a click.
        controller.runSample(sample, { withSound: !initial });
        if (initial) status.textContent = 'Press 🔇 MUTED under the screen to hear it.';
    } else if (!fresh) {
        controller.open?.(sample);
    }
}

const router = new ModeRouter({
    root,
    onChange: show,
    titles: {
        basic: 'C64 BASIC · Commodore 64 Emulator Online | 64Ready',
        asm: '6502 Assembler & Debugger · Commodore 64 Emulator Online | 64Ready',
        games: 'C64 Games with Source · Commodore 64 Emulator Online | 64Ready',
        load: 'Load C64 Disks & Cartridges · Commodore 64 Emulator Online | 64Ready'
    }
});

// LOAD is there from the start: the disk left in the drive goes back in,
// and files dropped on the screen go through it.
controllerFor('load');
router.start();

for (const tile of gameTiles) {
    tile.addEventListener('click', () => controllerFor('games').runSample(tile.dataset.game));
}

for (const button of document.querySelectorAll('[data-basic-command]')) {
    button.addEventListener('click', () => {
        const basic = controllerFor('basic');
        const command = button.dataset.basicCommand;
        if (command === 'STOP') basic.stopProgram();
        else basic.typeCommand(`${command}\n`);
        focusScreen();
    });
}

// A cartridge stays in through a reset, as through switching off and on.
$('resetBtn').addEventListener('click', () => {
    for (const controller of Object.values(controllers)) controller.cancel?.();
    emulator.reset({ keepCartridge: !!emulator.machine.cartridge });
    if (emulator.machine.cartridge) emulator.takenOver = true;
    status.textContent = '';
    focusScreen();
});

// ---- Dropping files ----
// On the screen: insert and run, and show it in LOAD. Anywhere else the
// browser would leave the page to show the file, so that is stopped.
const frame = $('screenFrame');
const carriesFiles = event => [...(event.dataTransfer?.types ?? [])].includes('Files');
frame.addEventListener('dragover', event => {
    if (!carriesFiles(event)) return;
    event.preventDefault();
    frame.classList.add('drag-over');
});
frame.addEventListener('dragleave', event => {
    if (!frame.contains(event.relatedTarget)) frame.classList.remove('drag-over');
});
frame.addEventListener('drop', event => {
    if (!carriesFiles(event)) return;
    event.preventDefault();
    frame.classList.remove('drag-over');
    const files = [...event.dataTransfer.files];
    if (!files.length) return;
    router.go('load');
    controllerFor('load').insertFiles(files, { autostart: true });
});
window.addEventListener('dragover', event => {
    if (carriesFiles(event)) event.preventDefault();
});
window.addEventListener('drop', event => {
    if (!carriesFiles(event) || event.defaultPrevented) return;
    event.preventDefault();
    status.textContent = 'Drop it on the screen to run it, or on the box in LOAD to look inside.';
});

window.addEventListener('load', () => focusScreen());
