//
// @fileoverview C64 Memory Map Explorer - Interactive banking visualization
// @module memmap
//
// Interactive visualization of the C64's memory banking system.
// Simulates the PLA (Programmable Logic Array) that controls memory mapping
// based on CPU port ($0001) and cartridge signals (/GAME, /EXROM).
//
// Features:
// - Interactive control of LORAM, HIRAM, CHAREN signals
// - Cartridge signal simulation (/GAME, /EXROM)
// - VIC-II bank selection visualization
// - Real-time memory map updates showing visible regions
// - Address search and annotation display
//
// Memory regions visualized:
// - Zero Page ($0000-$00FF), Stack ($0100-$01FF)
// - BASIC ROM ($A000-$BFFF), KERNAL ROM ($E000-$FFFF)
// - I/O area vs Character ROM ($D000-$DFFF)
// - Cartridge ROM mapping
//
// Used on the /memmap page of Turbo8bit.
//
// @see https://www.turbo8bit.com/
//

// Memory entries data loaded from JSON (kept pre-sorted by address)
let memoryEntries = [];

// Load memory map data
async function loadMemoryData() {
    try {
        const url = document.querySelector('.memmap-workspace')?.dataset?.memmapData
            || '/static/js/memmap-data.json';
        const response = await fetch(url);
        if (!response.ok) {
            throw new Error(`HTTP ${response.status} ${response.statusText}`);
        }
        const data = await response.json();
        memoryEntries = (data.entries || []).slice().sort((a, b) => a.address - b.address);
    } catch (error) {
        console.warn('Could not load memory map data:', error);
    }
}

document.addEventListener('DOMContentLoaded', () => {
    // Banking state
    const state = {
        loram: true,   // Bit 0 - BASIC ROM visible
        hiram: true,   // Bit 1 - KERNAL ROM visible
        charen: true,  // Bit 2 - I/O visible (vs Char ROM)
        game: false,   // /GAME signal (active LOW, false = inactive/high)
        exrom: false,  // /EXROM signal (active LOW, false = inactive/high)
        vicBank: 0,    // VIC-II bank (0-3), controlled by CIA2 $DD00
        // VIC-II $D018 register settings (default values)
        screenOffset: 0x0400,  // Screen memory offset within bank (bits 4-7, *1024)
        charOffset: 0x1000,    // Character set offset within bank (bits 1-3, *2048)
        bitmapMode: false      // Bitmap mode enabled
    };

    // Memory region definitions
    const regions = {
        zeropage: { start: 0x0000, end: 0x00FF, name: 'ZERO PAGE', size: '256 bytes' },
        stack: { start: 0x0100, end: 0x01FF, name: 'STACK', size: '256 bytes' },
        lowram: { start: 0x0200, end: 0x7FFF, name: 'RAM', size: '31.5 KB' },
        cartlo: { start: 0x8000, end: 0x9FFF, name: 'CARTRIDGE ROM LO', size: '8 KB' },
        basic: { start: 0xA000, end: 0xBFFF, name: 'BASIC ROM', size: '8 KB' },
        highram: { start: 0xC000, end: 0xCFFF, name: 'RAM', size: '4 KB' },
        io: { start: 0xD000, end: 0xDFFF, name: 'I/O', size: '4 KB' },
        charrom: { start: 0xD000, end: 0xDFFF, name: 'CHARACTER ROM', size: '4 KB' },
        kernal: { start: 0xE000, end: 0xFFFF, name: 'KERNAL ROM', size: '8 KB' },
        ram8000: { start: 0x8000, end: 0x9FFF, name: 'RAM', size: '8 KB' },
        ramA000: { start: 0xA000, end: 0xBFFF, name: 'RAM', size: '8 KB' },
        ramD000: { start: 0xD000, end: 0xDFFF, name: 'RAM', size: '4 KB' },
        ramE000: { start: 0xE000, end: 0xFFFF, name: 'RAM', size: '8 KB' },
        carthi: { start: 0xA000, end: 0xBFFF, name: 'CARTRIDGE ROM HI', size: '8 KB' },
        carhiE: { start: 0xE000, end: 0xFFFF, name: 'CARTRIDGE ROM HI', size: '8 KB' }
    };

    const regionDescriptions = {
        zeropage: 'Zero page allows shorter, faster CPU instructions. BASIC and the KERNAL keep working variables here. $0000 and $0001 are the 6510 data-direction register and CPU port, not ordinary RAM.',
        stack: 'The hardware stack occupies $0100-$01FF. The CPU pushes return addresses and saved registers here; its 8-bit stack pointer moves downward on a push and upward on a pull.',
        lowram: 'RAM used by system workspaces, the default screen at $0400, and BASIC programs beginning at $0801. In Ultimax mode, only $0000-$0FFF remains connected to onboard RAM.',
        ram: 'Onboard RAM selected for CPU reads and writes. Banking ROM out exposes the RAM underneath; it does not erase it.',
        highram: 'This 4 KB RAM area is normally available alongside BASIC and the KERNAL, making it useful for machine-code programs. It is unmapped in Ultimax mode.',
        basic: 'The 8 KB BASIC V2 interpreter. Without a 16 KB or Ultimax cartridge, both LORAM and HIRAM must be high to select BASIC ROM. Writes go to the underlying RAM, not the ROM.',
        kernal: 'The 8 KB KERNAL operating system provides I/O routines, keyboard scanning and interrupt handling. HIRAM selects it except in Ultimax mode. Writes go to underlying RAM.',
        io: 'Memory-mapped VIC-II, SID, colour RAM and CIA registers, plus the cartridge I/O windows. Reads and writes access the devices rather than the RAM underneath. Some reads have side effects.',
        charrom: 'The CPU can read the built-in character shapes here when the PLA selects character ROM. Writes still go to RAM underneath. The VIC-II has a separate view of character ROM in banks 0 and 2.',
        'cart-lo': 'The cartridge ROML window. In 8 KB and 16 KB modes it is selected when both LORAM and HIRAM are high; in Ultimax mode it is always selected. Cartridge hardware determines write behaviour.',
        'cart-hi': 'The cartridge ROMH window: $A000-$BFFF in 16 KB mode when HIRAM is high, or $E000-$FFFF in Ultimax mode regardless of the CPU port. Cartridge hardware determines write behaviour.',
        unmapped: 'No onboard RAM or ROM is selected here in Ultimax mode. Reads are open bus, not ordinary RAM; the observed value depends on bus activity and cartridge hardware.'
    };

    // Get DOM elements
    const bitButtons = document.querySelectorAll('.bit-btn');
    const signalButtons = document.querySelectorAll('.signal-btn');
    const presetButtons = document.querySelectorAll('.preset-btn');
    const vicBankButtons = document.querySelectorAll('.vic-bank-btn');
    const memoryTableBody = document.getElementById('memory-table-body');
    const portValueDisplay = document.getElementById('port-value');
    const vicRangeDisplay = document.getElementById('vic-range');
    const vicBitsDisplay = document.getElementById('vic-bits');
    const configSummary = document.getElementById('config-summary');
    const findForm = document.getElementById('memory-find');
    const findInput = document.getElementById('memory-find-input');
    // Narrow layouts keep the details in view once something is chosen.
    const workspace = document.querySelector('.memmap-workspace');
    const detailElements = {
        name: document.getElementById('entry-name'),
        address: document.getElementById('entry-address'),
        title: document.getElementById('entry-title'),
        description: document.getElementById('entry-description'),
        bitsContainer: document.getElementById('entry-bits-container'),
        bits: document.getElementById('entry-bits')
    };
    // The page's own introduction, shown again when Escape clears a selection
    const introduction = {
        name: detailElements.name.textContent,
        address: detailElements.address.textContent,
        description: detailElements.description.textContent
    };
    // The focus key of the cell the details panel describes
    let shownKey = null;
    let labelNames = new Set();
    // Shared handler registry: focusKey -> { inspect, group, index } so ~430
    // cells reuse four shared listener functions instead of allocating ~2,000 closures.
    const cellActions = new Map();
    let sortedEntriesSource = null;
    let sortedEntriesCache = [];

    function getSortedEntries() {
        if (sortedEntriesSource !== memoryEntries) {
            sortedEntriesSource = memoryEntries;
            sortedEntriesCache = [...memoryEntries].sort((a, b) => a.address - b.address);
        }
        return sortedEntriesCache;
    }

    function onCellActivate(event) {
        const button = event.currentTarget || event.target;
        const key = button?.dataset?.focusKey;
        const action = key ? cellActions.get(key) : null;
        if (!action) return;
        action.inspect();
        markShown(key);
    }

    function onCellFocus(event) {
        const button = event.currentTarget || event.target;
        const key = button?.dataset?.focusKey;
        const action = key ? cellActions.get(key) : null;
        if (!action) return;
        if (action.group) {
            for (const other of action.group) other.tabIndex = other === button ? 0 : -1;
        }
        action.inspect();
        markShown(key);
    }

    function onDetailKeyDown(event) {
        const button = event.currentTarget || event.target;
        const key = button?.dataset?.focusKey;
        const action = key ? cellActions.get(key) : null;
        if (!action?.group) return;
        const { group, index } = action;
        const target = {
            ArrowRight: index + 1, ArrowDown: index + 1,
            ArrowLeft: index - 1, ArrowUp: index - 1,
            Home: 0, End: group.length - 1
        }[event.key];
        if (target === undefined) return;
        event.preventDefault();
        group[Math.max(0, Math.min(group.length - 1, target))].focus();
    }

    // Initialize immediately so the 4 KB rows render before JSON finishes loading.
    updateMemoryMap();
    setupEventListeners();
    setupFind();
    if (typeof loadMemoryData === 'function') {
        loadMemoryData().then(() => {
            if (!memoryEntries.length) return;
            populateFindSuggestions();
            updateMemoryMap();
        });
    }

    function setupEventListeners() {
        // Bit button toggles
        bitButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                const bit = btn.dataset.bit;
                state[bit] = !state[bit];
                updateBitButtons();
                clearActivePreset();
                updateMemoryMap();
            });
        });

        // VIC bank button toggles
        vicBankButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                const bank = parseInt(btn.dataset.bank);
                state.vicBank = bank;
                updateMemoryMap();
            });
        });

        // Signal button toggles
        signalButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                const signal = btn.dataset.signal;
                state[signal] = !state[signal];
                updateSignalButtons();
                clearActivePreset();
                updateMemoryMap();
            });
        });

        // Preset buttons
        presetButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                const preset = btn.dataset.preset;
                applyPreset(preset);
                presetButtons.forEach(p => setActive(p, p === btn));
            });
        });

        document.getElementById('details-close')?.addEventListener('click', resetEntryDetails);
    }

    function clearActivePreset() {
        presetButtons.forEach(p => setActive(p, false));
    }

    function setActive(button, active) {
        button.classList.toggle('active', active);
        button.setAttribute('aria-pressed', String(active));
    }

    function applyPreset(preset) {
        switch (preset) {
            case 'default':
                state.loram = true;
                state.hiram = true;
                state.charen = true;
                state.game = false;
                state.exrom = false;
                break;
            case 'allram':
                state.loram = false;
                state.hiram = false;
                state.charen = false;
                state.game = false;
                state.exrom = false;
                break;
            case 'nobasic':
                state.loram = false;
                state.hiram = true;
                state.charen = true;
                state.game = false;
                state.exrom = false;
                break;
            case 'nokernal':
                state.loram = true;
                state.hiram = false;
                state.charen = true;
                state.game = false;
                state.exrom = false;
                break;
            case 'charrom':
                state.loram = true;
                state.hiram = true;
                state.charen = false;
                state.game = false;
                state.exrom = false;
                break;
            case 'ultimax':
                state.loram = false;
                state.hiram = false;
                state.charen = false;
                state.game = true;
                state.exrom = false;
                break;
        }

        updateBitButtons();
        updateSignalButtons();
        updateMemoryMap();
    }

    function updateBitButtons() {
        bitButtons.forEach(btn => {
            const bit = btn.dataset.bit;
            setActive(btn, state[bit]);
            const valueSpan = btn.querySelector('.bit-value');
            if (valueSpan) {
                valueSpan.textContent = state[bit] ? '1' : '0';
            }
        });
        ['loram', 'hiram', 'charen'].forEach((bit, index) => {
            const digit = document.getElementById(`port-bit-${index}`);
            if (digit) digit.textContent = state[bit] ? '1' : '0';
        });
    }

    // The lines are active low: pressed pulls the line LOW.
    function updateSignalButtons() {
        signalButtons.forEach(btn => {
            const signal = btn.dataset.signal;
            setActive(btn, state[signal]);
            const level = btn.querySelector('.signal-level');
            if (level) level.textContent = state[signal] ? 'LOW' : 'HIGH';
        });
    }

    function calculatePortValue() {
        let value = 0x30; // Bits 4,5 always set (datasette motor off, etc.)
        if (state.loram) value |= 0x01;
        if (state.hiram) value |= 0x02;
        if (state.charen) value |= 0x04;
        return value;
    }

    function getMemoryLayout() {
        // Cartridge booleans mean asserted LOW; CPU-port booleans mean HIGH.
        // These are CPU read selections. ROM writes and the VIC use other paths.
        const ultimax = state.game && !state.exrom;
        const cart16k = state.game && state.exrom;
        const roml = ultimax || (state.exrom && state.loram && state.hiram);
        const romh = cart16k && state.hiram;
        const basic = !state.game && state.loram && state.hiram;
        const characterRom = !state.charen && (state.hiram || (!state.game && state.loram));
        const layout = [];
        const unmapped = (start, end, size) => ({
            start, end, size, name: 'UNMAPPED', type: 'unmapped', infoId: 'unmapped'
        });

        // $0000-$00FF: Zero Page
        layout.push({ ...regions.zeropage, type: 'ram', infoId: 'zeropage' });

        // $0100-$01FF: Stack (grows downward)
        layout.push({ ...regions.stack, type: 'ram', infoId: 'stack' });

        if (ultimax) {
            layout.push({
                start: 0x0200, end: 0x0FFF, name: 'RAM', size: '3.5 KB',
                type: 'ram', infoId: 'lowram'
            });
            layout.push(unmapped(0x1000, 0x7FFF, '28 KB'));
        } else {
            layout.push({ ...regions.lowram, type: 'ram', infoId: 'lowram' });
        }

        // $8000-$9FFF: RAM, or Cart ROML
        if (roml) {
            layout.push({ ...regions.cartlo, type: 'cart-lo', infoId: 'cart-lo' });
        } else {
            layout.push({ ...regions.ram8000, type: 'ram', infoId: 'ram' });
        }

        // $A000-$BFFF: RAM, BASIC, or Cart ROMH
        if (ultimax) {
            layout.push(unmapped(0xA000, 0xBFFF, '8 KB'));
        } else if (romh) {
            layout.push({ ...regions.carthi, type: 'cart-hi', infoId: 'cart-hi' });
        } else if (basic) {
            layout.push({ ...regions.basic, type: 'basic', infoId: 'basic' });
        } else {
            // RAM visible when LORAM=0 OR HIRAM=0
            layout.push({ ...regions.ramA000, type: 'ram', infoId: 'ram' });
        }

        layout.push(ultimax
            ? unmapped(0xC000, 0xCFFF, '4 KB')
            : { ...regions.highram, type: 'ram', infoId: 'highram' });

        // $D000-$DFFF: I/O, Char ROM, or RAM
        // In 16KB mode, LORAM alone cannot select character ROM.
        if (ultimax || (state.charen && (state.loram || state.hiram))) {
            layout.push({ ...regions.io, type: 'io', infoId: 'io' });
        } else if (characterRom) {
            layout.push({ ...regions.charrom, type: 'charrom', infoId: 'charrom' });
        } else {
            layout.push({ ...regions.ramD000, type: 'ram', infoId: 'ram' });
        }

        // $E000-$FFFF: KERNAL, RAM, or Cart ROMH (Ultimax)
        if (ultimax) {
            layout.push({ ...regions.carhiE, type: 'cart-hi', infoId: 'cart-hi' });
        } else if (state.hiram) {
            layout.push({ ...regions.kernal, type: 'kernal', infoId: 'kernal' });
        } else {
            layout.push({ ...regions.ramE000, type: 'ram', infoId: 'ram' });
        }

        return layout;
    }

    function formatAddress(address) {
        return '$' + address.toString(16).toUpperCase().padStart(4, '0');
    }

    function formatRange(start, end) {
        return `${formatAddress(start)}-${formatAddress(end)}`;
    }

    function createMemoryButton(className, label, key, address, inspect) {
        const button = document.createElement('button');
        button.type = 'button';
        button.className = className;
        button.setAttribute('aria-label', label);
        button.dataset.focusKey = key;
        button.dataset.address = address;
        cellActions.set(key, { inspect, group: null, index: -1 });
        button.addEventListener('click', onCellActivate);
        button.addEventListener('focus', onCellFocus);
        button.addEventListener('mouseenter', onCellActivate);
        return button;
    }

    //
    // Outline the cell the details panel describes. The table is rebuilt on
    // every banking change, so updateMemoryMap() applies this again.
    //
    function markShown(key) {
        shownKey = key;
        memoryTableBody.querySelectorAll('[data-focus-key]').forEach(cell => {
            cell.classList.toggle('shown', cell.dataset.focusKey === key);
        });
    }

    //
    // Define the fixed 4KB grid rows for the memory map
    // Each row represents a 4KB block, except zero page and stack which are special
    //
    function getGridRows() {
        return [
            { start: 0xF000, end: 0xFFFF, label: '$F000' },
            { start: 0xE000, end: 0xEFFF, label: '$E000' },
            { start: 0xD000, end: 0xDFFF, label: '$D000' },
            { start: 0xC000, end: 0xCFFF, label: '$C000' },
            { start: 0xB000, end: 0xBFFF, label: '$B000' },
            { start: 0xA000, end: 0xAFFF, label: '$A000' },
            { start: 0x9000, end: 0x9FFF, label: '$9000' },
            { start: 0x8000, end: 0x8FFF, label: '$8000' },
            { start: 0x7000, end: 0x7FFF, label: '$7000' },
            { start: 0x6000, end: 0x6FFF, label: '$6000' },
            { start: 0x5000, end: 0x5FFF, label: '$5000' },
            { start: 0x4000, end: 0x4FFF, label: '$4000' },
            { start: 0x3000, end: 0x3FFF, label: '$3000' },
            { start: 0x2000, end: 0x2FFF, label: '$2000' },
            { start: 0x1000, end: 0x1FFF, label: '$1000' },
            { start: 0x0200, end: 0x0FFF, label: '$0200', special: 'lowram' },
            { start: 0x0100, end: 0x01FF, label: '$0100', special: 'stack' },
            { start: 0x0000, end: 0x00FF, label: '$0000', special: 'zeropage' }
        ];
    }

    //
    // Find which region from layout covers a given address range
    //
    function findRegionForRange(layout, start, end) {
        return layout.find(r => r.start <= start && r.end >= end);
    }

    //
    // Determine what VIC-II uses this memory region for
    // VIC-II layout within a 16KB bank:
    // - Screen memory: 1KB at configurable offset (bits 4-7 of $D018 * 1024)
    // - Character set: 2KB at configurable offset (bits 1-3 of $D018 * 2048)
    // - Bitmap data: 8KB when bitmap mode enabled
    // - Sprite data: 64 bytes per sprite, anywhere in bank
    // In banks 0 and 2, the VIC sees Character ROM at $1000-$1FFF instead of RAM
    //
    function getVicRegionInfo(gridStart, gridEnd, vicBankStart) {
        const offsetInBank = gridStart - vicBankStart;
        const blockSize = gridEnd - gridStart + 1;

        // Default screen at $0400, character set at $1000 (pointing to char ROM)
        const screenStart = state.screenOffset;
        const screenEnd = screenStart + 0x03FF; // 1KB screen memory
        const charStart = state.charOffset;
        const charEnd = charStart + 0x07FF; // 2KB character set

        // Check for character ROM in banks 0 and 2 ($1000-$1FFF)
        const hasCharRom = (state.vicBank === 0 || state.vicBank === 2);
        const charRomStart = 0x1000;
        const charRomEnd = 0x1FFF;

        // Collect all uses for this 4KB block
        const uses = [];

        // Check if screen memory overlaps this block
        if (screenStart < (offsetInBank + blockSize) && screenEnd >= offsetInBank) {
            uses.push({ type: 'vic-screen', label: 'SCREEN', detail: '1KB', priority: 1 });
        }

        // Check if character ROM is in this block (banks 0 and 2 only)
        if (hasCharRom && offsetInBank >= charRomStart && offsetInBank <= charRomEnd) {
            uses.push({ type: 'charrom', label: 'CHAR ROM', detail: '4KB', priority: 3 });
        }
        // Check if character set pointer is in this block (when not using char ROM)
        else if (charStart < (offsetInBank + blockSize) && charEnd >= offsetInBank) {
            uses.push({ type: 'vic-chars', label: 'CHARSET', detail: '2KB', priority: 2 });
        }

        // If bitmap mode, check for bitmap memory (8KB aligned)
        if (state.bitmapMode) {
            const bitmapStart = (state.charOffset & 0x2000); // Bit 3 of $D018 selects 8KB half
            const bitmapEnd = bitmapStart + 0x1FFF;
            if (offsetInBank >= bitmapStart && offsetInBank <= bitmapEnd) {
                uses.push({ type: 'vic-bitmap', label: 'BITMAP', detail: '8KB', priority: 0 });
            }
        }

        // Return the highest priority use, or RAM if none
        if (uses.length === 0) {
            return { type: 'ram', label: 'RAM', detail: '' };
        }

        // Sort by priority and return highest
        uses.sort((a, b) => a.priority - b.priority);

        // If multiple uses, show combined label
        if (uses.length > 1) {
            const labels = uses.map(u => u.label);
            return {
                type: uses[0].type,
                label: uses[0].label,
                detail: labels.slice(1).join(' + ')
            };
        }

        return uses[0];
    }

    function updateMemoryMap() {
        const focused = document.activeElement;
        const focusKey = memoryTableBody.contains(focused) ? focused.dataset.focusKey : null;
        const focusAddress = focusKey ? Number(focused.dataset.address) : null;
        const layout = getMemoryLayout();
        const portValue = calculatePortValue();
        const gridRows = getGridRows();

        // Update port value display
        portValueDisplay.textContent = '$' + portValue.toString(16).toUpperCase().padStart(2, '0');
        updateBitButtons();
        updateSignalButtons();
        vicBankButtons.forEach(button => setActive(button, Number(button.dataset.bank) === state.vicBank));
        presetButtons.forEach(button => setActive(button, button.classList.contains('active')));

        // Clear table body and delegated cell registry
        memoryTableBody.innerHTML = '';
        cellActions.clear();

        // VIC bank boundaries
        const vicBankStart = state.vicBank * 0x4000;
        const vicBankEnd = vicBankStart + 0x3FFF;

        // Track which regions we've started (for rowspan)
        const regionSpans = new Map(); // region -> { startRowIdx, rowspan }

        // Track VIC cell rowspans for combining identical adjacent cells
        const vicSpans = new Map(); // vicLabel -> { startRowIdx, rowspan, vicResult }

        // First pass: calculate rowspans for each region
        gridRows.forEach((gridRow, idx) => {
            const region = findRegionForRange(layout, gridRow.start, gridRow.end);
            if (region) {
                const key = `${region.start}-${region.end}`;
                if (!regionSpans.has(key)) {
                    regionSpans.set(key, { startRowIdx: idx, rowspan: 1, region });
                } else {
                    regionSpans.get(key).rowspan++;
                }
            }
        });

        // First pass for VIC cells: calculate rowspans for identical adjacent cells
        let lastVicLabel = null;
        let lastVicKey = null;
        gridRows.forEach((gridRow, idx) => {
            const isInVicBank = gridRow.end >= vicBankStart && gridRow.start <= vicBankEnd;
            if (isInVicBank) {
                const vicResult = getVicRegionInfo(gridRow.start, gridRow.end, vicBankStart);
                const vicLabel = vicResult.label;
                // Check if same as previous VIC cell
                if (vicLabel === lastVicLabel && lastVicKey !== null) {
                    // Extend the rowspan of the previous key
                    vicSpans.get(lastVicKey).rowspan++;
                } else {
                    // New VIC cell group
                    const key = `vic-${idx}`;
                    vicSpans.set(key, { startRowIdx: idx, rowspan: 1, vicResult, gridRow });
                    lastVicKey = key;
                    lastVicLabel = vicLabel;
                }
            } else {
                // Not in VIC bank - reset tracking
                lastVicLabel = null;
                lastVicKey = null;
            }
        });

        // Second pass: create table rows
        const renderedRegions = new Set();

        gridRows.forEach((gridRow, idx) => {
            const row = document.createElement('tr');

            // Find the region that covers this grid row
            const region = findRegionForRange(layout, gridRow.start, gridRow.end);
            const regionKey = region ? `${region.start}-${region.end}` : null;
            const spanInfo = regionKey ? regionSpans.get(regionKey) : null;

            // === Address Cell ===
            const addrCell = document.createElement('td');
            addrCell.className = 'addr-cell';
            addrCell.innerHTML = `<span class="addr-start">${gridRow.label}</span>`;
            row.appendChild(addrCell);

            // === CPU Cell ===
            if (region && !renderedRegions.has(regionKey)) {
                // First row for this region - create cell with rowspan
                const cpuCell = document.createElement('td');
                cpuCell.className = `cpu-cell region-${region.type}`;
                if (spanInfo.rowspan > 1) {
                    cpuCell.rowSpan = spanInfo.rowspan;
                }

                const cpuDiv = createMemoryButton(
                    `memory-cell region-${region.type}`,
                    `${region.name}, ${formatRange(region.start, region.end)}`,
                    `cpu-${region.start}`, region.start, () => showRegionInfo(region)
                );
                cpuDiv.dataset.info = region.infoId;
                cpuDiv.dataset.cpuStart = region.start;
                cpuDiv.dataset.cpuEnd = region.end;

                if (region.infoId === 'stack') {
                    // Special layout for stack with arrow on right
                    cpuDiv.innerHTML = `
                            <span>
                            <span class="region-name">${region.name}</span>
                            <span class="region-size">${region.size}</span>
                            <span class="stack-arrow">grows down</span>
                            </span>
                            `;
                } else {
                    cpuDiv.innerHTML = `
                            <span>
                            <span class="region-name">${region.name}</span>
                            <span class="region-size">${region.size}</span>
                            </span>
                            `;
                }

                cpuCell.appendChild(cpuDiv);
                row.appendChild(cpuCell);

                renderedRegions.add(regionKey);
            } else if (!region) {
                // No region - empty cell
                const cpuCell = document.createElement('td');
                cpuCell.className = 'cpu-cell';
                cpuCell.innerHTML = '<div class="memory-cell region-ram"><div class="region-name">RAM</div></div>';
                row.appendChild(cpuCell);
            }
            // If region already rendered with rowspan, skip creating cell

            // === Details Cell ===
            const detailsCell = document.createElement('td');
            detailsCell.className = 'details-cell';
            const detailsDiv = document.createElement('div');
            detailsDiv.className = 'details-cells';
            detailsDiv.dataset.start = gridRow.start;
            detailsDiv.dataset.end = gridRow.end;
            // Store the region type for styling
            if (region) {
                detailsDiv.dataset.regionType = region.type;
                detailsCell.classList.add(`region-${region.type}`);
            }
            detailsCell.appendChild(detailsDiv);
            row.appendChild(detailsCell);

            // === VIC Cell ===
            const isInVicBank = gridRow.end >= vicBankStart && gridRow.start <= vicBankEnd;

            // Find if this row starts a VIC span
            const vicKey = `vic-${idx}`;
            const vicSpanInfo = vicSpans.get(vicKey);

            // Only render if this is the first row of a VIC span, or not in VIC bank
            const shouldRenderVicCell = vicSpanInfo || !isInVicBank;

            if (shouldRenderVicCell) {
                const vicCell = document.createElement('td');
                vicCell.className = 'vic-cell';

                let vicDiv;

                if (isInVicBank && vicSpanInfo) {
                    // Apply rowspan if greater than 1
                    if (vicSpanInfo.rowspan > 1) {
                        vicCell.rowSpan = vicSpanInfo.rowspan;
                    }

                    const vicResult = vicSpanInfo.vicResult;
                    // Calculate the full range for this merged cell
                    const spanEndRow = gridRows[idx + vicSpanInfo.rowspan - 1];
                    const spanStart = spanEndRow ? spanEndRow.start : gridRow.start;
                    const spanEnd = gridRow.end;

                    const vicRegionInfo = {
                        name: vicResult.label,
                        start: spanStart,
                        end: spanEnd,
                        type: vicResult.type
                    };
                    vicDiv = createMemoryButton(
                        `memory-cell region-${vicResult.type} vic-visible`,
                        `VIC-II ${vicResult.label}, ${formatRange(spanStart, spanEnd)}`,
                        `vic-${spanStart}`, spanStart, () => showVicRegionInfo(vicRegionInfo)
                    );
                    vicDiv.innerHTML = `
                            <span>
                            <span class="region-name">${vicResult.label}</span>
                            ${vicResult.detail ? `<span class="region-size">${vicResult.detail}</span>` : ''}
                            </span>
                            `;
                } else if (!isInVicBank) {
                    vicDiv = document.createElement('div');
                    vicDiv.className = 'memory-cell region-vic-empty';
                    vicDiv.innerHTML = '<span class="vic-inactive">—</span>';
                }

                vicCell.appendChild(vicDiv);
                row.appendChild(vicCell);
            }

            memoryTableBody.appendChild(row);
        });

        // Populate detail cells with current layout for visibility filtering
        populateDetailsCells(layout);

        // Update config summary
        updateConfigSummary(layout);

        // Update VIC range display
        if (vicRangeDisplay) {
            vicRangeDisplay.textContent = `$${vicBankStart.toString(16).toUpperCase().padStart(4, '0')}-$${vicBankEnd.toString(16).toUpperCase().padStart(4, '0')}`;
        }
        // CIA 2 selects the bank with inverted bits: %11 is bank 0.
        if (vicBitsDisplay) {
            vicBitsDisplay.textContent = '%' + (3 - state.vicBank).toString(2).padStart(2, '0');
        }

        markShown(shownKey);

        if (focusKey) {
            const buttons = [...memoryTableBody.querySelectorAll('[data-focus-key]')];
            const replacement = buttons.find(button => button.dataset.focusKey === focusKey)
                || buttons.find(button => button.dataset.cpuStart !== undefined
                    && Number(button.dataset.cpuStart) <= focusAddress
                    && Number(button.dataset.cpuEnd) >= focusAddress);
            replacement?.focus({ preventScroll: true });
        }
    }

    //
    // Populate the details cells with memory entry indicators
    // @param {Array} layout - Current memory layout for visibility filtering
    //
    function populateDetailsCells(layout) {
        const detailContainers = memoryTableBody.querySelectorAll('.details-cells');

        // Determine which ROM regions are currently visible
        const hasBasic = layout.some(r => r.type === 'basic');
        const hasKernal = layout.some(r => r.type === 'kernal');
        const hasIO = layout.some(r => r.type === 'io');
        const unmapped = layout.filter(r => r.type === 'unmapped');

        detailContainers.forEach(container => {
            const start = parseInt(container.dataset.start);
            const end = parseInt(container.dataset.end);

            // Find entries in this range
            const entriesInRange = memoryEntries.filter(entry => {
                const addr = entry.address;
                if (addr < start || addr > end) return false;
                if (unmapped.some(r => r.start <= addr && r.end >= addr)) return false;

                // Filter based on banking - hide entries for banked-out ROMs
                const region = entry.region;
                if (region === 'basic' && !hasBasic) return false;
                if (region === 'kernal' && !hasKernal) return false;
                // VIC, SID, CIA entries only visible when I/O is visible
                if (['vic', 'sid', 'colorram', 'cia1', 'cia2', 'io'].includes(region) && !hasIO) return false;

                return true;
            });

            // Create cells for each entry. Each row's squares are one stop in
            // the tab order; shared handlers avoid per-cell closure allocations.
            const target = typeof document.createDocumentFragment === 'function'
                ? document.createDocumentFragment()
                : container;
            const cells = entriesInRange.map(entry => {
                const label = `${entry.hex_addr} - ${entry.name}`;
                const key = `entry-${entry.address}-${entry.name}`;
                const cell = createMemoryButton(
                    'mem-cell', label, key,
                    entry.address, () => showEntryDetails(entry)
                );
                cell.title = label;
                cell.tabIndex = -1;
                cell.addEventListener('keydown', onDetailKeyDown);
                target.appendChild(cell);
                return cell;
            });
            cells.forEach((cell, index) => {
                const action = cellActions.get(cell.dataset.focusKey);
                if (action) {
                    action.group = cells;
                    action.index = index;
                }
            });
            if (target !== container) container.appendChild(target);
            if (cells.length) {
                cells[0].tabIndex = 0;
                container.setAttribute('role', 'group');
                container.setAttribute('aria-label', `Documented locations, ${formatRange(start, end)}`);
            }
        });
    }

    function showVicRegionInfo(region) {
        let desc;
        if (region.type === 'vic-screen') {
            desc = 'This area typically contains video screen memory (40×25 characters = 1000 bytes) and sprite pointers (8 bytes at the end of screen memory). The VIC-II reads character codes from here.';
        } else if (region.type === 'charrom') {
            desc = 'In banks 0 and 2, the VIC-II sees the built-in character ROM here instead of RAM, independently of CPU banking. This provides the default character set.';
        } else if (region.type === 'vic-chars') {
            desc = 'The character-set pointer selects 2 KB of RAM in this block. Banks 1 and 3 have no built-in character ROM, so character shapes must be supplied in RAM.';
        } else if (region.type === 'vic-bitmap') {
            desc = 'This 8 KB area is commonly used for high-resolution bitmap graphics (8000 bytes) or sprite shape data (64 bytes per sprite × 256 possible sprites). Can also hold custom character sets.';
        } else if (region.type === 'ram') {
            desc = 'RAM visible to the VIC-II chip. The VIC always sees RAM here, regardless of CPU banking configuration (BASIC/KERNAL/I/O).';
        } else {
            desc = 'RAM visible to the VIC-II chip for video data.';
        }
        showDetails({
            name: region.name,
            address: formatRange(region.start, region.end),
            title: 'VIC-II memory bank ' + state.vicBank,
            description: desc
        });
    }

    function updateConfigSummary(layout) {
        const parts = [];

        const hasBasic = layout.some(r => r.type === 'basic');
        const hasKernal = layout.some(r => r.type === 'kernal');
        const hasIO = layout.some(r => r.type === 'io');
        const hasCharRom = layout.some(r => r.type === 'charrom');
        const hasCartLo = layout.some(r => r.type === 'cart-lo');
        const hasCartHi = layout.some(r => r.type === 'cart-hi');

        if (hasBasic) parts.push('BASIC');
        if (hasKernal) parts.push('KERNAL');
        if (hasIO) parts.push('I/O');
        if (hasCharRom) parts.push('CHAR ROM');
        if (hasCartLo) parts.push('CART ROML');
        if (hasCartHi) parts.push('CART ROMH');

        if (parts.length === 0) {
            configSummary.textContent = 'All 64 KB of RAM visible';
        } else {
            configSummary.textContent = parts.join(' + ') + ' visible';
        }

        // Add special mode indicators
        if (state.game && !state.exrom) {
            configSummary.textContent = 'Ultimax mode: ' + configSummary.textContent;
        }
    }

    function showRegionInfo(region) {
        showDetails({
            name: region.name,
            address: formatRange(region.start, region.end),
            description: regionDescriptions[region.infoId]
        });
    }

    // Keyboard shortcuts
    document.addEventListener('keydown', (e) => {
        if (e.repeat || e.ctrlKey || e.altKey || e.metaKey
            || e.target?.closest?.('input, textarea, select, [contenteditable="true"]')) return;
        if (e.key === '1') {
            const btn = document.querySelector('[data-bit="loram"]');
            if (btn) btn.click();
        } else if (e.key === '2') {
            const btn = document.querySelector('[data-bit="hiram"]');
            if (btn) btn.click();
        } else if (e.key === '3') {
            const btn = document.querySelector('[data-bit="charen"]');
            if (btn) btn.click();
        } else if (e.key === 'Escape') {
            resetEntryDetails();
        }
    });

    //
    // Show details for a specific memory entry in the info panel
    //
    function showEntryDetails(entry) {
        let address = formatAddress(entry.address);
        if (entry.address_end) address += `-${formatAddress(entry.address_end)}`;
        showDetails({
            name: entry.name,
            address: `${address} (${entry.address})`,
            title: entry.title,
            description: readableDescription(entry.description),
            bits: entry.bits
        });
    }

    //
    // The descriptions are OCR text from the book. Rejoin words hyphenated
    // across its line breaks, and stop at a sentence end: a long description
    // can run on into the next entry.
    //
    function readableDescription(text) {
        const limit = 400;
        const description = (text || 'No description available.')
            .replace(/(\w)-\n(?=[a-z])/g, '$1')
            .replace(/\s+/g, ' ')
            .trim();
        if (description.length <= limit) return description;
        const sentenceEnd = description.lastIndexOf('. ', limit);
        if (sentenceEnd > limit / 3) return description.slice(0, sentenceEnd + 1);
        return description.slice(0, description.lastIndexOf(' ', limit)) + ' …';
    }

    //
    // Fill the details panel; parts left out are hidden. The introduction
    // is the panel's resting state.
    //
    function showDetails({ name, address, title = '', description, bits = [] }, isIntroduction = false) {
        detailElements.name.textContent = name;
        detailElements.address.textContent = address;
        detailElements.title.textContent = title;
        detailElements.title.style.display = title ? 'block' : 'none';
        detailElements.description.textContent = description;
        detailElements.bits.innerHTML = '';
        detailElements.bitsContainer.style.display = bits.length ? 'block' : 'none';
        workspace?.classList.toggle('has-details', !isIntroduction);
        bits.forEach(bit => {
            const li = document.createElement('li');
            const bitLabel = bit.bit_end !== null && bit.bit_end !== undefined
                ? `Bits ${bit.bit}-${bit.bit_end}`
                : `Bit ${bit.bit}`;
            // Use textContent to avoid HTML injection from JSON data.
            const labelSpan = document.createElement('span');
            labelSpan.className = 'label';
            labelSpan.textContent = `${bitLabel}:`;
            li.appendChild(labelSpan);
            li.appendChild(document.createTextNode(' ' + (bit.description || '')));
            detailElements.bits.appendChild(li);
        });
    }

    //
    // Reset entry details to default state
    //
    function resetEntryDetails() {
        showDetails(introduction, true);
        markShown(null);
    }

    //
    // Find a location by label (EXTCOL), hex address ($D020 or D020) or
    // decimal address (53280), as "Mapping the Commodore 64" gives both.
    //
    function populateFindSuggestions() {
        const labels = document.getElementById('memory-labels');
        labelNames = new Set(memoryEntries.map(entry => entry.name));
        if (!labels) return;
        labels.innerHTML = '';
        [...labelNames].sort().forEach(name => {
            const option = document.createElement('option');
            option.value = name;
            labels.appendChild(option);
        });
    }

    function setupFind() {
        if (!findForm || !findInput) return;
        populateFindSuggestions();
        findForm.addEventListener('submit', event => {
            event.preventDefault();
            findLocation(findInput.value);
        });
        // Choosing a suggestion finds it at once.
        findInput.addEventListener('input', () => {
            if (labelNames.has(findInput.value)) findLocation(findInput.value);
        });
    }

    //
    // An address written unambiguously: $D020, 0xD020, 53280, or 0400 (the
    // book writes decimal without leading zeros, so that is hex).
    //
    function explicitAddress(text) {
        const hex = text.match(/^(?:\$|0x)([0-9a-f]{1,4})$/i) || text.match(/^(0[0-9a-f]{0,3})$/i);
        if (hex) return parseInt(hex[1], 16);
        return /^[1-9]\d{0,4}$/.test(text) && Number(text) <= 0xFFFF ? Number(text) : null;
    }

    // Plain hex such as D020, tried after labels, since FAC could be either.
    function bareHexAddress(text) {
        return /^[0-9a-f]{1,4}$/i.test(text) ? parseInt(text, 16) : null;
    }

    function findLocation(query) {
        const text = query.trim();
        if (!text) return;
        const upper = text.toUpperCase();
        const sorted = getSortedEntries();
        const atAddress = address => sorted.find(candidate => candidate.address === address)
            ?? sorted.find(candidate => candidate.address <= address
                && (candidate.address_end ?? candidate.address) >= address);

        let address = null;
        let entry = sorted.find(candidate => candidate.name.toUpperCase() === upper);
        if (!entry) {
            address = explicitAddress(text);
            if (address === null) {
                entry = sorted.find(candidate => candidate.name.toUpperCase().startsWith(upper));
                if (!entry) address = bareHexAddress(text);
            }
            if (address !== null) entry = atAddress(address);
        }
        if (!entry && address !== null) {
            const region = findRegionForRange(getMemoryLayout(), address, address);
            showRegionInfo(region);
            markShown(`cpu-${region.start}`);
            revealShown();
            return;
        }
        entry ??= sorted.find(candidate => candidate.title?.toUpperCase().includes(upper));
        if (!entry) {
            showDetails({
                name: 'Not found',
                address: text,
                description: 'No documented location matches. Try an address such as $D020 or 53280, or a label such as CHROUT.'
            });
            markShown(null);
            return;
        }
        showEntryDetails(entry);
        markShown(`entry-${entry.address}-${entry.name}`);
        revealShown();
    }

    // Scroll the marked cell into view, if the current banking shows it.
    function revealShown() {
        [...memoryTableBody.querySelectorAll('[data-focus-key]')]
            .find(cell => cell.dataset.focusKey === shownKey)
            ?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' });
    }
});
