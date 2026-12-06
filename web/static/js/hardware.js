//
// @fileoverview C64 Architecture Simulator - 2D hardware visualization
// @module hardware
//
// Interactive 2D visualization of Commodore 64 hardware communication.
// Shows the C64C's chips either side of the system bus: the CPU, VIC-II,
// SID and CIAs on the left, the PLA, ROMs and RAMs on the right. The
// traffic is real: each scenario is a trace of a running C64Machine (see
// bus-trace.js), played back one bus access at a time with the KERNAL
// instruction that made it.
//
// Features:
// - A canvas diagram laid out to the size it is shown at and drawn at the
//   screen's pixel density, so it is never stretched and stays readable on
//   a phone
// - Animated bus signals: the address goes out, and on a read the data
//   comes back
// - The chips selected for each access light up, with the PLA that chose them
// - A caption for the current access, a log of every access and what it was
//   for; play, pause, step and speed controls
// - 3D chip images via chip3d.js, with flat chips until they arrive
//
// Used on the /hardware page of Turbo8bit.
//
// @see https://www.turbo8bit.com/
//

import { SCENARIO_TRACES, DIAGRAM_PARTS } from './bus-trace.js';

const canvas = document.getElementById('simCanvas');
const ctx = canvas.getContext('2d');
// CSS sizes this box and the canvas fills it, so drawing never feeds back
// into the page layout.
const stage = canvas.parentElement;
const logPanel = document.getElementById('logPanel');
const instructionCaption = document.getElementById('busInstruction');
const accessCaption = document.getElementById('busAccess');
const progressLabel = document.getElementById('traceProgress');
const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;

// --- Colours: the page's tokens, so the canvas and its legend agree ---
const tokens = getComputedStyle(stage);
const token = (name, fallback) => tokens.getPropertyValue(name).trim() || fallback;
const COLORS = {
    board: token('--c64-blue', '#352879'),
    name: token('--ui-text', '#eeede8'),
    detail: token('--ui-text-dim', '#adb3b0'),
    lit: token('--c64-light-green', '#9AD284'),
    address: token('--bus-address', '#ff5555'),
    data: token('--bus-data', '#ffff55'),
    addressLabel: token('--tint-red', '#E7917A'),
    dataLabel: token('--tint-yellow', '#CBDB82'),
    busBackground: 'rgba(0, 0, 0, 0.22)',
    chipBody: '#1a1a1a',
    chipNotch: '#3a3a3a',
    chipPin: '#a8a8a8'
};

const FONT = "Consolas, Monaco, 'Courier New', monospace";

// --- The board: Short Board 250469, as in the C64C motherboard photo ---
// Its SuperPLA (252535-01) combines the PLA with glue logic, and one ROM
// (251913-01) holds BASIC and the KERNAL; the character ROM is still a
// separate chip (901225-01). `size` is each chip's width and height
// relative to the largest, as chip3d.js draws them from above, so the
// diagram keeps the board's proportions.
const PARTS = {
    CPU: { name: 'CPU', detail: 'MOS 6510', image: 'CPU_6510', size: [0.89, 1] },
    VIC: { name: 'VIC-II', detail: 'MOS 6569', image: 'VIC_6569', size: [1, 1] },
    SID: { name: 'SID', detail: 'MOS 6581', image: 'SID_6581', size: [0.78, 1] },
    CIA: { name: 'CIA 1 + 2', detail: 'MOS 6526 × 2', image: 'CIA_6526', size: [0.89, 1] },
    MMU: { name: 'PLA', detail: '252535-01', image: 'MMU', size: [1, 1] },
    ROM: { name: 'BASIC + KERNAL', detail: '251913-01', image: 'ROM_COMBINED', size: [0.78, 1] },
    CHAR: { name: 'CHARACTER ROM', detail: '901225-01', image: 'CHAROM', size: [0.67, 1] },
    // Each 4464 stores four of the eight bits of every byte, so both answer every RAM access.
    RAM1: { name: 'DRAM U9', detail: '4464, 4 bits', image: 'RAM_4464', size: [0.55, 0.77] },
    RAM2: { name: 'DRAM U10', detail: '4464, 4 bits', image: 'RAM_4464', size: [0.55, 0.77] },
    CRAM: { name: 'COLOUR RAM', detail: '1K × 4 bits', image: 'RAM_4464', size: [0.55, 0.77] }
};

// The bus masters and I/O chips to the left of the bus, memory to the right.
const COLUMNS = [
    { side: 'left', parts: ['CPU', 'VIC', 'SID', 'CIA'] },
    { side: 'right', parts: ['MMU', 'ROM', 'CHAR', 'RAM1', 'RAM2', 'CRAM'] }
];

// Sizes in CSS pixels, so labels read the same on a phone as on a desktop.
const NAME_SIZE = 12;
const DETAIL_SIZE = 10.5;
const LABEL_GAP = 9;       // between a chip and its name, room for the highlight
const LABEL_HEIGHT = 36;   // the gap, name and detail lines under each chip
const CHIP_ASPECT = 2.5;   // width / height of the largest chips seen from above
const SIGNAL_SHARE = 0.42; // of a playback step, for one signal to arrive

// --- State ---
let packets = []; // Flying dots
let active = new Set(); // Components lit by the current access
let layout = null;
let pixelRatio = 1;

// --- Pre-rendered 3D chip images (set by the page's module script) ---
// Image key -> { image, trim, opacity }; each fades in over its flat chip.
const chipArt = {};

window.setChipImages = function (images) {
    for (const [key, image] of Object.entries(images)) {
        chipArt[key] = {
            image,
            trim: trimTransparent(image),
            opacity: chipArt[key]?.opacity ?? (reducedMotion ? 1 : 0)
        };
    }
    requestDraw();
};

//
// The 3D renders leave a wide transparent margin around each chip. Find the
// chip itself, so it can be fitted to its place without being stretched.
//
function trimTransparent(image) {
    const width = image.naturalWidth || image.width;
    const height = image.naturalHeight || image.height;
    const whole = { x: 0, y: 0, w: width, h: height };
    try {
        const scratch = document.createElement('canvas');
        scratch.width = width;
        scratch.height = height;
        const scratchContext = scratch.getContext('2d', { willReadFrequently: true });
        scratchContext.drawImage(image, 0, 0);
        const { data } = scratchContext.getImageData(0, 0, width, height);
        const pixels = new Uint32Array(data.buffer);
        let left = width, top = height, right = -1, bottom = -1;
        for (let y = 0; y < height; y++) {
            const row = y * width;
            for (let x = 0; x < width; x++) {
                if ((pixels[row + x] >>> 24) > 8) {
                    if (x < left) left = x;
                    if (x > right) right = x;
                    if (y < top) top = y;
                    bottom = y;
                }
            }
        }
        return right < 0 ? whole : { x: left, y: top, w: right - left + 1, h: bottom - top + 1 };
    } catch {
        return whole;
    }
}

// --- Helper Functions ---
function logLine(text, className = '') {
    const div = document.createElement('div');
    div.className = 'log-entry' + (className ? ' ' + className : '');
    div.textContent = text;
    logPanel.appendChild(div);
    // Keep the log readable on long traces.
    while (logPanel.childElementCount > 300) logPanel.firstElementChild.remove();
    logPanel.scrollTop = logPanel.scrollHeight;
}

function clearLog() {
    logPanel.replaceChildren();
}

// --- Layout ---

const clamp = (value, low, high) => Math.min(high, Math.max(low, value));

//
// Place every chip, wire and spine for a canvas of this CSS size. Each
// column shares the height between its chips; one scale per column keeps
// its chips in proportion, and each rests on its labels.
//
function computeLayout(width, height) {
    const pad = clamp(Math.min(width, height) * 0.035, 8, 18);
    const columnWidth = Math.min(210, width * 0.3);
    const gap = clamp(width * 0.05, 10, 48);
    const wire = clamp(Math.min(width, height) / 130, 2.5, 6);
    const busLeft = pad + columnWidth + gap;
    const busRight = width - pad - columnWidth - gap;
    const parts = {};
    for (const column of COLUMNS) {
        const slot = (height - pad * 2) / column.parts.length;
        const boxHeight = Math.max(12, slot - LABEL_HEIGHT - 6);
        const widest = Math.max(...column.parts.map(key => PARTS[key].size[0]));
        // The height of a full-size chip: as tall as fits, or as wide.
        const unit = Math.min(boxHeight, columnWidth / (CHIP_ASPECT * widest));
        const cx = column.side === 'left' ? pad + columnWidth / 2 : width - pad - columnWidth / 2;
        column.parts.forEach((key, index) => {
            const [relativeWidth, relativeHeight] = PARTS[key].size;
            const w = unit * CHIP_ASPECT * relativeWidth;
            const h = unit * relativeHeight;
            const boxBottom = pad + slot * index + 6 + boxHeight;
            parts[key] = {
                x: cx - w / 2, y: boxBottom - h, w, h, cx, cy: boxBottom - h / 2,
                labelY: boxBottom + LABEL_GAP,
                labelWidth: columnWidth,
                // Where this chip's wires meet it
                edge: column.side === 'left' ? cx + w / 2 : cx - w / 2
            };
        });
    }
    // Each chip has an address wire above its middle and a data wire below.
    const separation = wire * 1.1;
    const wireYs = Object.values(parts).map(part => part.cy);
    return {
        width, height, wire, separation, parts,
        bus: {
            addr: busLeft + (busRight - busLeft) / 3,
            data: busLeft + (busRight - busLeft) * 2 / 3,
            top: Math.min(...wireYs) - separation - wire,
            bottom: Math.max(...wireYs) + separation + wire
        }
    };
}

function resize() {
    const width = canvas.clientWidth;
    const height = canvas.clientHeight;
    if (!width || !height) return;
    pixelRatio = window.devicePixelRatio || 1;
    canvas.width = Math.round(width * pixelRatio);
    canvas.height = Math.round(height * pixelRatio);
    layout = computeLayout(width, height);
    // Signals in flight were placed for the old layout.
    packets = [];
    requestDraw();
}

// --- Drawing ---

function fittedFont(text, maxWidth, size, weight = '') {
    const font = px => `${weight ? weight + ' ' : ''}${px}px ${FONT}`;
    ctx.font = font(size);
    const width = ctx.measureText(text).width;
    return width <= maxWidth ? ctx.font : font(Math.max(8, size * maxWidth / width).toFixed(1));
}

function drawBus() {
    const { bus, wire, separation, parts } = layout;
    const spacing = bus.data - bus.addr;

    ctx.fillStyle = COLORS.busBackground;
    ctx.fillRect(bus.addr - spacing * 0.8, bus.top - wire * 2,
        spacing * 2.6, bus.bottom - bus.top + wire * 4 + DETAIL_SIZE + 10);

    // Wires and spines are the signal colours, dimmed; the dots are bright.
    ctx.save();
    ctx.globalAlpha = 0.4;
    ctx.lineCap = 'round';
    for (const [type, x, offset] of [['addr', bus.addr, -separation], ['data', bus.data, separation]]) {
        ctx.strokeStyle = type === 'addr' ? COLORS.address : COLORS.data;
        ctx.lineWidth = wire;
        ctx.beginPath();
        // Wires start under each chip, so they meet its body.
        for (const part of Object.values(parts)) {
            ctx.moveTo(part.cx, part.cy + offset);
            ctx.lineTo(x, part.cy + offset);
        }
        ctx.stroke();
        ctx.lineWidth = wire * 2;
        ctx.beginPath();
        ctx.moveTo(x, bus.top);
        ctx.lineTo(x, bus.bottom);
        ctx.stroke();
    }
    ctx.restore();

    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    // Each label fits between the spines, with a gap, however close they are.
    ctx.font = fittedFont('ADDR', spacing - 5, DETAIL_SIZE, 'bold');
    ctx.fillStyle = COLORS.addressLabel;
    ctx.fillText('ADDR', bus.addr, bus.bottom + wire + 6);
    ctx.fillStyle = COLORS.dataLabel;
    ctx.fillText('DATA', bus.data, bus.bottom + wire + 6);
}

// A flat DIP package: shown until the 3D image arrives, or without WebGL.
function drawFlatChip(part, alpha) {
    const bodyHeight = part.h * 0.56;
    const bodyY = part.y + (part.h - bodyHeight) / 2;
    const pinLength = (part.h - bodyHeight) * 0.32;
    const pins = Math.max(4, Math.round(part.w / 9));
    const pitch = part.w / (pins + 1);
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.fillStyle = COLORS.chipPin;
    for (let i = 1; i <= pins; i++) {
        const x = part.x + i * pitch - pitch * 0.2;
        ctx.fillRect(x, bodyY - pinLength, pitch * 0.4, pinLength);
        ctx.fillRect(x, bodyY + bodyHeight, pitch * 0.4, pinLength);
    }
    ctx.fillStyle = COLORS.chipBody;
    ctx.fillRect(part.x, bodyY, part.w, bodyHeight);
    ctx.fillStyle = COLORS.chipNotch;
    ctx.beginPath();
    ctx.arc(part.x, bodyY + bodyHeight / 2, bodyHeight * 0.16, -Math.PI / 2, Math.PI / 2);
    ctx.fill();
    ctx.restore();
}

function drawChip(key) {
    const part = layout.parts[key];
    const info = PARTS[key];
    const lit = active.has(key);
    const art = chipArt[info.image];

    // Fit the trimmed image to the chip's place, resting on its labels.
    let shape = part;
    if (art) {
        const scale = Math.min(part.w / art.trim.w, part.h / art.trim.h);
        const w = art.trim.w * scale;
        const h = art.trim.h * scale;
        shape = { x: part.cx - w / 2, y: part.y + part.h - h, w, h };
    }

    if (lit) {
        ctx.save();
        ctx.shadowColor = COLORS.lit;
        ctx.shadowBlur = 14 * pixelRatio;
        ctx.strokeStyle = COLORS.lit;
        ctx.lineWidth = 2.5;
        ctx.beginPath();
        if (ctx.roundRect) ctx.roundRect(shape.x - 5, shape.y - 5, shape.w + 10, shape.h + 10, 4);
        else ctx.rect(shape.x - 5, shape.y - 5, shape.w + 10, shape.h + 10);
        ctx.stroke();
        ctx.restore();
    }

    if (!art || art.opacity < 1) drawFlatChip(part, art ? 1 - art.opacity : 1);
    if (art) {
        const { trim } = art;
        ctx.save();
        ctx.globalAlpha = art.opacity;
        ctx.drawImage(art.image, trim.x, trim.y, trim.w, trim.h, shape.x, shape.y, shape.w, shape.h);
        ctx.restore();
    }

    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    ctx.fillStyle = lit ? COLORS.lit : COLORS.name;
    ctx.font = fittedFont(info.name, part.labelWidth, NAME_SIZE, 'bold');
    ctx.fillText(info.name, part.cx, part.labelY);
    ctx.fillStyle = COLORS.detail;
    ctx.font = fittedFont(info.detail, part.labelWidth, DETAIL_SIZE);
    ctx.fillText(info.detail, part.cx, part.labelY + NAME_SIZE + 4);
}

function drawPackets() {
    const radius = clamp(layout.wire * 1.3, 3.5, 7);
    for (const packet of packets) {
        const color = packet.type === 'addr' ? COLORS.address : COLORS.data;
        ctx.save();
        ctx.shadowColor = color;
        ctx.shadowBlur = 10 * pixelRatio;
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.arc(packet.x, packet.y, radius, 0, Math.PI * 2);
        ctx.fill();
        ctx.restore();
    }
}

function draw() {
    ctx.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0);
    ctx.fillStyle = COLORS.board;
    ctx.fillRect(0, 0, layout.width, layout.height);
    drawBus();
    for (const key of Object.keys(PARTS)) drawChip(key);
    drawPackets();
}

// --- Animation: frames are drawn only while something moves ---

let frameRequested = false;
let visible = true;
let lastFrameTime = 0;

function requestDraw() {
    if (frameRequested || !visible || !layout) return;
    frameRequested = true;
    requestAnimationFrame(frame);
}

function advance(dt) {
    for (const packet of packets) {
        const dx = packet.tx - packet.x;
        const dy = packet.ty - packet.y;
        const distance = Math.hypot(dx, dy);
        const travel = packet.speed * dt;
        if (distance <= travel) {
            packet.finished = true;
        } else {
            packet.x += (dx / distance) * travel;
            packet.y += (dy / distance) * travel;
        }
    }
    // Remove finished packets, then start the next leg of each signal. A
    // signal cleared from `packets` is simply never continued.
    const finished = packets.filter(packet => packet.finished);
    packets = packets.filter(packet => !packet.finished);
    for (const packet of finished) packet.next?.();

    for (const art of Object.values(chipArt)) {
        if (art.opacity < 1) art.opacity = Math.min(1, art.opacity + dt / 600);
    }
}

function frame(now) {
    frameRequested = false;
    if ((window.devicePixelRatio || 1) !== pixelRatio) resize();
    const dt = lastFrameTime ? Math.min(now - lastFrameTime, 50) : 16;
    advance(dt);
    draw();
    const moving = packets.length > 0 || Object.values(chipArt).some(art => art.opacity < 1);
    lastFrameTime = moving ? now : 0;
    if (moving) requestDraw();
}

new ResizeObserver(resize).observe(stage);
new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    if (visible) requestDraw();
    else lastFrameTime = 0;
}).observe(stage);

// --- Playback ---

const SPEEDS = { slow: 1400, normal: 700, fast: 250 };
let stepMs = SPEEDS.normal;
let trace = [];
let position = 0;
let playing = false;
let timer = null;

//
// A signal travels along one chip's wire to its spine, along the spine and
// out along the other chip's wire, taking the same share of a step however
// far apart the chips are. `then` runs when it arrives.
//
function sendSignal(from, to, type, then) {
    if (reducedMotion || !layout) return;
    const start = layout.parts[from];
    const end = layout.parts[to];
    const offset = type === 'addr' ? -layout.separation : layout.separation;
    const x = type === 'addr' ? layout.bus.addr : layout.bus.data;
    const startY = start.cy + offset;
    const endY = end.cy + offset;
    const legs = [
        [start.edge, startY, x, startY],
        [x, startY, x, endY],
        [x, endY, end.edge, endY]
    ];
    const length = legs.reduce((sum, [sx, sy, tx, ty]) => sum + Math.hypot(tx - sx, ty - sy), 0);
    const speed = Math.max(length, 1) / (stepMs * SIGNAL_SHARE);
    // Three legs, chained so they read as one signal.
    const launch = i => {
        if (i >= legs.length) {
            then?.();
            return;
        }
        const [sx, sy, tx, ty] = legs[i];
        packets.push({ x: sx, y: sy, tx, ty, type, speed, finished: false, next: () => launch(i + 1) });
    };
    launch(0);
    requestDraw();
}

function showStep(step) {
    const parts = DIAGRAM_PARTS[step.chip] ?? [];
    const master = step.who === 'VIC' ? 'VIC' : 'CPU';
    active = new Set([master, 'MMU', ...parts]);
    packets = [];
    for (const part of parts) {
        if (step.op === 'read') {
            // The address goes out first; the chip answers on the data bus.
            sendSignal(master, part, 'addr', () => sendSignal(part, master, 'data'));
        } else {
            sendSignal(master, part, 'addr');
            sendSignal(master, part, 'data');
        }
    }
    if (step.instruction) {
        logLine(step.instruction, 'log-instruction');
        instructionCaption.textContent = step.instruction;
    }
    logLine(step.text, step.op === 'write' ? 'log-write' : 'log-read');
    accessCaption.textContent = step.text;
    if (step.note) logLine(step.note, 'log-note');
    requestDraw();
}

function scheduleNext() {
    clearTimeout(timer);
    timer = null;
    if (!playing) return;
    if (position >= trace.length) {
        finish();
        return;
    }
    showStep(trace[position++]);
    updateControls();
    timer = setTimeout(scheduleNext, trace[position - 1]?.note ? stepMs * 2.2 : stepMs);
}

//
// The trace has run out. Played through, the diagram goes quiet; stepped
// through, the last access stays lit until the next scenario starts.
//
function finish(stepped = false) {
    playing = false;
    if (!stepped) {
        active = new Set();
        packets = [];
        instructionCaption.textContent = '';
        accessCaption.textContent = 'End of trace. Every access was made by the emulated C64.';
        requestDraw();
    }
    logLine('--- End of trace. Every access above was made by the emulated C64. ---', 'log-end');
    updateControls();
}

const scenarioButtons = document.querySelectorAll('[data-scenario]');
const pauseButton = document.getElementById('tracePause');
const stepButton = document.getElementById('traceStep');
const speedSelect = document.getElementById('traceSpeed');

function setButtonLabel(button, icon, text) {
    const glyph = document.createElement('span');
    glyph.className = 'btn-icon';
    glyph.setAttribute('aria-hidden', 'true');
    glyph.textContent = icon;
    button.replaceChildren(glyph, ` ${text}`);
}

function updateControls() {
    const loaded = trace.length > 0 && position < trace.length;
    pauseButton.disabled = !loaded;
    pauseButton.classList.toggle('playing', playing);
    setButtonLabel(pauseButton, playing ? '⏸' : '▶', playing ? 'Pause' : 'Play');
    stepButton.disabled = playing || !loaded;
    progressLabel.textContent = trace.length ? `${position} of ${trace.length}` : '';
}

let scenarioRequest = 0;

function runScenario(button) {
    const record = SCENARIO_TRACES[button.dataset.scenario];
    if (!record) return;
    const request = ++scenarioRequest;
    clearTimeout(timer);
    playing = false;
    trace = [];
    position = 0;
    packets = [];
    active = new Set();
    clearLog();
    scenarioButtons.forEach(other => {
        if (other === button) other.setAttribute('aria-current', 'true');
        else other.removeAttribute('aria-current');
    });
    const title = button.querySelector('.scenario-name')?.textContent.trim() ?? button.dataset.scenario;
    logLine(`--- ${title.toUpperCase()} ---`, 'log-title');
    instructionCaption.textContent = '';
    accessCaption.textContent = 'Recording the emulated C64…';
    updateControls();
    requestDraw();
    // Recording runs the emulator for up to a fifth of a second, so show
    // the new scenario first. A later choice supersedes this one.
    requestAnimationFrame(() => setTimeout(() => {
        if (request !== scenarioRequest) return;
        try {
            trace = record();
        } catch (error) {
            console.error('Bus trace failed:', error);
            logLine('The emulator could not record this scenario.', 'log-note');
            accessCaption.textContent = 'The emulator could not record this scenario.';
            trace = [];
        }
        position = 0;
        playing = trace.length > 0;
        if (playing) scheduleNext();
        else updateControls();
    }, 0));
}

scenarioButtons.forEach(button => {
    button.addEventListener('click', () => runScenario(button));
});

pauseButton.addEventListener('click', () => {
    playing = !playing;
    if (playing) scheduleNext();
    else clearTimeout(timer);
    updateControls();
});

stepButton.addEventListener('click', () => {
    if (position < trace.length) {
        showStep(trace[position++]);
        if (position >= trace.length) finish(true);
        updateControls();
    }
});

speedSelect.addEventListener('change', () => {
    stepMs = SPEEDS[speedSelect.value] ?? SPEEDS.normal;
});

updateControls();
