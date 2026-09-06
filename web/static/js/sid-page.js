//
// @fileoverview SID player page controller (/sid)
// @module sid-page
//
// Drives the song picker, local .sid loader, track selector, voice mute/solo
// mixer, oscilloscope, filter meters and live SID register monitor.
//

import { SIDPlayer } from './emulator/sid-player.js';

let player = null;
let animationId = null;
let isPlaying = false;
let isLoading = false;
let isStarting = false;
let hasTune = false;
let playRequest = 0;
const playerStatus = document.getElementById('player-status');

const PLAY_LABEL = '\u25b6 Play';
const STOP_LABEL = '\u25a0 Stop';

const NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

//
// The musical note nearest a frequency register value. The oscillator
// adds the register to a 24-bit accumulator every cycle, so it completes
// reg * clock / 2^24 cycles per second.
//
function noteFor(freqRegister, clock) {
    if (!freqRegister) return null;
    const hertz = freqRegister * clock / 16777216;
    const midi = Math.round(12 * Math.log2(hertz / 440) + 69);
    if (midi < 0) return null;
    return { name: NOTE_NAMES[midi % 12] + (Math.floor(midi / 12) - 1), hertz };
}

function canvasContext(id) {
    const canvas = document.getElementById(id);
    return canvas && canvas.getContext ? canvas.getContext('2d') : null;
}

// Cached DOM references populated in initRegisterGrid() / cacheDom() so the
// 60 Hz visualization loop avoids ~80 document.getElementById/querySelector calls per frame.
let dom = null;
let regCells = [];
let lastMetaKey = '';
const lastShapeKeys = ['', '', ''];

function cacheDom() {
    const byId = id => document.getElementById(id);
    const voices = [0, 1, 2].map(v => ({
        panel: byId(`voice-${v}`),
        wave: byId(`wave-${v}`),
        freq: byId(`freq-${v}`),
        freqVal: byId(`freq-val-${v}`),
        note: byId(`note-${v}`),
        env: byId(`env-${v}`),
        envVal: byId(`env-val-${v}`),
        attack: byId(`attack-${v}`),
        decay: byId(`decay-${v}`),
        sustain: byId(`sustain-${v}`),
        release: byId(`release-${v}`),
        gate: byId(`gate-${v}`),
        shapeCtx: canvasContext(`shape-${v}`)
    }));
    const volBars = [];
    for (let i = 0; i < 15; i++) volBars.push(byId(`vol-${i}`));
    dom = {
        songTitle: byId('song-title'),
        songAuthor: byId('song-author'),
        songReleased: byId('song-released'),
        trackInfo: byId('track-info'),
        frameCounter: byId('frame-counter'),
        scopeCtx: canvasContext('sid-scope'),
        voices,
        cutoffMeter: byId('cutoff-meter'),
        cutoffVal: byId('cutoff-val'),
        resMeter: byId('res-meter'),
        resVal: byId('res-val'),
        filterLp: byId('filter-lp'),
        filterBp: byId('filter-bp'),
        filterHp: byId('filter-hp'),
        fltV1: byId('flt-v1'),
        fltV2: byId('flt-v2'),
        fltV3: byId('flt-v3'),
        volBars
    };
}

//
// Sketch two cycles of a voice's waveform, as tall as its envelope, so
// pulse width and the ADSR are visible as shapes rather than numbers.
//
function drawVoiceShape(index, voice) {
    const context = dom?.voices[index]?.shapeCtx ?? canvasContext(`shape-${index}`);
    if (!context) return;
    const key = `${voice.waveform}|${voice.gate}|${voice.envelope}|${voice.pulseWidth}`;
    if (key === lastShapeKeys[index]) return;
    lastShapeKeys[index] = key;

    const { width, height } = context.canvas;
    context.clearRect(0, 0, width, height);
    context.strokeStyle = voice.gate ? '#9ad284' : '#6c6c6c';
    context.lineWidth = 2;
    context.beginPath();
    const amplitude = (voice.envelope / 255) * (height / 2 - 3);
    const mid = height / 2;
    const duty = voice.pulseWidth / 4096;
    for (let x = 0; x <= width; x++) {
        const phase = (x / width * 2) % 1;
        let level = 0;
        if (voice.waveform.includes('NOI')) {
            level = Math.sin(x * 12.9898) * 43758.5453 % 1;
        } else if (voice.waveform.includes('PUL')) {
            level = phase < duty ? 1 : -1;
        } else if (voice.waveform.includes('SAW')) {
            level = phase * 2 - 1;
        } else if (voice.waveform.includes('TRI')) {
            level = phase < 0.5 ? phase * 4 - 1 : 3 - phase * 4;
        }
        const y = mid - level * amplitude;
        if (x === 0) context.moveTo(x, y);
        else context.lineTo(x, y);
    }
    context.stroke();
}

const scopeSamples = new Float32Array(2048);

//
// Draw the SID's output, triggered on a rising zero crossing so that
// a steady note stands still on the screen.
//
function drawScope() {
    const context = dom?.scopeCtx ?? canvasContext('sid-scope');
    if (!context) return;
    const { width, height } = context.canvas;
    context.clearRect(0, 0, width, height);
    context.strokeStyle = '#444444';
    context.beginPath();
    context.moveTo(0, height / 2);
    context.lineTo(width, height / 2);
    context.stroke();

    const analyser = player && player.getAnalyser ? player.getAnalyser() : null;
    if (!analyser || !isPlaying) return;
    analyser.getFloatTimeDomainData(scopeSamples);
    let start = 0;
    for (let i = 1; i < scopeSamples.length / 2; i++) {
        if (scopeSamples[i - 1] < 0 && scopeSamples[i] >= 0) {
            start = i;
            break;
        }
    }
    const visible = Math.min(1024, scopeSamples.length - start);
    context.strokeStyle = '#70a4b2';
    context.lineWidth = 2;
    context.beginPath();
    for (let x = 0; x < width; x++) {
        const sample = scopeSamples[start + Math.floor(x / width * visible)];
        const y = height / 2 - sample * (height / 2 - 4) * 2.5;
        if (x === 0) context.moveTo(x, y);
        else context.lineTo(x, y);
    }
    context.stroke();
}

// Mute and solo are listening aids: the voices keep running in the SID.
const mix = { muted: [false, false, false], solo: null };

function applyMix() {
    for (let v = 0; v < 3; v++) {
        const silent = mix.solo !== null ? v !== mix.solo : mix.muted[v];
        if (player && player.setVoiceMuted) player.setVoiceMuted(v, silent);
        const panel = document.getElementById(`voice-${v}`);
        if (panel) panel.classList.toggle('silenced', silent);
    }
    const visualizer = document.getElementById('voice-visualizer');
    if (!visualizer || !visualizer.querySelectorAll) return;
    visualizer.querySelectorAll('.voice-mute').forEach(button => {
        button.setAttribute('aria-pressed', String(mix.muted[Number(button.dataset.voice)]));
    });
    visualizer.querySelectorAll('.voice-solo').forEach(button => {
        button.setAttribute('aria-pressed', String(mix.solo === Number(button.dataset.voice)));
    });
}

function onMixClick(event) {
    const button = event.target.closest && event.target.closest('.voice-mute, .voice-solo');
    if (!button) return;
    const voice = Number(button.dataset.voice);
    if (button.classList.contains('voice-solo')) {
        mix.solo = mix.solo === voice ? null : voice;
    } else {
        mix.muted[voice] = !mix.muted[voice];
    }
    applyMix();
}

// Reflect playback state on the single play/stop button.
function setPlayButton(playing) {
    const btn = document.getElementById('btn-play');
    btn.textContent = playing ? STOP_LABEL : PLAY_LABEL;
    btn.classList.toggle('playing', playing);
    btn.setAttribute('aria-pressed', String(playing));
}

// Mark the chosen song, or none while a visitor's own file plays.
function markSongButton(chosen) {
    document.querySelectorAll('.sid-btn').forEach(button => {
        button.classList.toggle('active', button === chosen);
        button.setAttribute('aria-pressed', String(button === chosen));
    });
}

function updateControls() {
    const busy = isLoading || isStarting;
    document.getElementById('btn-play').disabled = isLoading || !hasTune;
    document.getElementById('btn-restart').disabled = busy || !hasTune;
    document.querySelectorAll('.sid-btn, .track-btn').forEach(button => {
        button.disabled = busy;
    });
}

function stopPlayback() {
    playRequest++;
    player.stop();
    isPlaying = false;
    isStarting = false;
    setPlayButton(false);
    if (animationId !== null) {
        cancelAnimationFrame(animationId);
        animationId = null;
    }
    updateControls();
}

// Register names for display (all 29 SID registers: $D400-$D41C)
const registerNames = [
    'FQ1L', 'FQ1H', 'PW1L', 'PW1H', 'CTL1', 'AD1', 'SR1',  // Voice 1: $D400-$D406
    'FQ2L', 'FQ2H', 'PW2L', 'PW2H', 'CTL2', 'AD2', 'SR2',  // Voice 2: $D407-$D40D
    'FQ3L', 'FQ3H', 'PW3L', 'PW3H', 'CTL3', 'AD3', 'SR3',  // Voice 3: $D40E-$D414
    'FCLO', 'FCHI', 'RESF', 'MVOL',                        // Filter: $D415-$D418
    'POTX', 'POTY', 'OSC3', 'ENV3'                         // Read-only: $D419-$D41C
];

// Create register grid
function initRegisterGrid() {
    const grid = document.getElementById('register-grid');
    if (!grid) return;

    grid.innerHTML = '';
    regCells = [];
    for (let i = 0; i < registerNames.length; i++) {
        const cell = document.createElement('div');
        cell.className = 'register-cell';
        // Mark read-only registers (last 4)
        if (i >= 25) cell.classList.add('read-only');
        cell.id = `reg-${i}`;
        const nameSpan = document.createElement('span');
        nameSpan.className = 'reg-name';
        nameSpan.textContent = registerNames[i];
        const valSpan = document.createElement('span');
        valSpan.className = 'reg-value';
        valSpan.textContent = '00';
        cell.appendChild(nameSpan);
        cell.appendChild(valSpan);
        grid.appendChild(cell);
        regCells.push({ cell, valEl: valSpan, lastVal: '00', timer: null });
    }
}

// Update visualization
function updateVisualization() {
    if (!player) return;
    if (!dom) cacheDom();

    const state = player.getState();
    if (!state) return;

    // Update song info only when metadata changes
    if (state.name) {
        const metaKey = `${state.name}\0${state.author}\0${state.released}\0${state.currentSong}\0${state.totalSongs}`;
        if (metaKey !== lastMetaKey) {
            lastMetaKey = metaKey;
            if (dom.songTitle) dom.songTitle.textContent = state.name;
            if (dom.songAuthor) dom.songAuthor.textContent = state.author;
            if (dom.songReleased) dom.songReleased.textContent = state.released;
            if (dom.trackInfo) dom.trackInfo.textContent = `Track ${state.currentSong}/${state.totalSongs}`;
        }
    }

    // Update frame counter
    const minutes = Math.floor(state.elapsedTime / 60);
    const seconds = Math.floor(state.elapsedTime % 60);
    const timeStr = `${minutes}:${seconds.toString().padStart(2, '0')}`;
    if (dom.frameCounter) {
        let status = '';
        if (player.audioContext) {
            status = player.audioContext.state === 'running' ? ' [Audio]' : ' [Visual Only]';
        }
        const counterText = `Frame: ${state.frameCount} | ${timeStr}${status}`;
        if (dom.frameCounter.textContent !== counterText) {
            dom.frameCounter.textContent = counterText;
        }
    }

    // Update voices
    if (state.voices) {
        for (let v = 0; v < 3; v++) {
            const voice = state.voices[v];
            if (!voice) continue;
            const els = dom.voices[v];

            if (els.wave && els.wave.textContent !== voice.waveform) els.wave.textContent = voice.waveform;

            const freqPct = (voice.freq / 65535) * 100;
            if (els.freq) els.freq.style.width = `${freqPct}%`;
            if (els.freqVal) els.freqVal.textContent = voice.freq;

            if (els.note) {
                const note = noteFor(voice.freq, state.clockFrequency || 985248);
                const noteText = note ? note.name : '\u2014';
                if (els.note.textContent !== noteText) els.note.textContent = noteText;
                els.note.title = note ? `${note.hertz.toFixed(1)} Hz` : 'Silent: frequency 0';
            }

            const envPct = (voice.envelope / 255) * 100;
            if (els.env) els.env.style.width = `${envPct}%`;
            if (els.envVal) els.envVal.textContent = voice.envelope;

            if (els.attack) els.attack.textContent = voice.attack;
            if (els.decay) els.decay.textContent = voice.decay;
            if (els.sustain) els.sustain.textContent = voice.sustain;
            if (els.release) els.release.textContent = voice.release;

            if (els.gate) els.gate.classList.toggle('active', !!voice.gate);
            drawVoiceShape(v, voice);
        }
    }
    drawScope();

    // Update filter
    const filter = state.filter;
    if (filter) {
        if (dom.cutoffMeter) dom.cutoffMeter.style.width = `${(filter.cutoff / 2047) * 100}%`;
        if (dom.cutoffVal) dom.cutoffVal.textContent = filter.cutoff;

        if (dom.resMeter) dom.resMeter.style.width = `${(filter.resonance / 15) * 100}%`;
        if (dom.resVal) dom.resVal.textContent = filter.resonance;

        if (dom.filterLp) dom.filterLp.classList.toggle('active', filter.lowPass);
        if (dom.filterBp) dom.filterBp.classList.toggle('active', filter.bandPass);
        if (dom.filterHp) dom.filterHp.classList.toggle('active', filter.highPass);

        if (dom.fltV1 && filter.voices) dom.fltV1.classList.toggle('active', filter.voices[0]);
        if (dom.fltV2 && filter.voices) dom.fltV2.classList.toggle('active', filter.voices[1]);
        if (dom.fltV3 && filter.voices) dom.fltV3.classList.toggle('active', filter.voices[2]);

        for (let i = 0; i < 15; i++) {
            const bar = dom.volBars[i];
            if (bar) bar.classList.toggle('active', i < filter.volume);
        }
    }

    // Update registers (show all 29 SID registers)
    const regs = state.registers;
    if (regs) {
        const numRegs = Math.min(regs.length, regCells.length);
        for (let i = 0; i < numRegs; i++) {
            const entry = regCells[i];
            if (entry && regs[i] !== undefined) {
                const newVal = regs[i].toString(16).padStart(2, '0').toUpperCase();
                if (entry.lastVal !== newVal) {
                    entry.lastVal = newVal;
                    entry.valEl.textContent = newVal;
                    entry.cell.classList.add('updated');
                    if (entry.timer !== null && typeof clearTimeout === 'function') {
                        clearTimeout(entry.timer);
                    }
                    entry.timer = setTimeout(() => {
                        entry.timer = null;
                        entry.cell.classList.remove('updated');
                    }, 100);
                }
            }
        }
    }

    if (isPlaying) {
        // If audio is not generating frames (suspended AudioContext), run visualization frames
        // This ensures registers update even when browser blocks audio autoplay
        if (player.audioContext && player.audioContext.state === 'suspended' && player.runVisualizationFrame) {
            player.runVisualizationFrame();
        }
        animationId = requestAnimationFrame(updateVisualization);
    }
}

// Update track selector buttons
function updateTrackSelector() {
    const container = document.getElementById('track-selector');
    if (!container || !player) return;

    const state = player.getState();
    container.innerHTML = '';

    for (let i = 1; i <= state.totalSongs; i++) {
        const btn = document.createElement('button');
        btn.className = 'track-btn' + (i === state.currentSong ? ' active' : '');
        btn.textContent = i;
        btn.title = `Track ${i}`;
        btn.setAttribute('aria-pressed', String(i === state.currentSong));
        btn.addEventListener('click', () => selectTrack(i));
        container.appendChild(btn);
    }
}

// Select a specific track
async function selectTrack(trackNum, playAfterChange = isPlaying) {
    if (!player || !hasTune || isLoading || isStarting) return;
    try {
        player.changeTrack(trackNum - 1);  // 0-based; successful changes leave playback stopped.
        stopPlayback();
        updateTrackSelector();
        playerStatus.textContent = '';
        updateVisualization();
        if (playAfterChange) await togglePlay();
    } catch (error) {
        console.error('Track change failed:', error);
        playerStatus.textContent = 'The track could not be changed. Try another track.';
    }
}

// Load a SID file by URL, or from the bytes of a file the visitor chose
async function loadSong(url, buffer = null) {
    if (isLoading || isStarting) return false;
    isLoading = true;
    hasTune = false;
    playerStatus.textContent = 'Loading SID file...';
    updateControls();
    // Stop current playback and clean up audio state
    if (isPlaying) {
        stopPlayback();
    }

    try {
        if (buffer) {
            player.loadData(buffer);
        } else {
            await player.load(url);
        }
        hasTune = true;

        // Reset frame counter display
        const frameCounterEl = document.getElementById('frame-counter');
        if (frameCounterEl) frameCounterEl.textContent = 'Frame: 0 | 0:00';

        // Update display
        const state = player.getState();
        document.getElementById('song-title').textContent = state.name || 'Unknown';
        document.getElementById('song-author').textContent = state.author || 'Unknown';
        document.getElementById('song-released').textContent = state.released || '';

        // Update track selector
        updateTrackSelector();
        playerStatus.textContent = '';
        updateVisualization();
        return true;
    } catch (e) {
        console.error('Failed to load SID file:', e);
        document.getElementById('song-title').textContent = 'Load Error';
        document.getElementById('song-author').textContent = '';
        document.getElementById('song-released').textContent = '';
        document.getElementById('track-selector').replaceChildren();
        playerStatus.textContent = 'The SID file could not be loaded. Select a song to try again.';
        return false;
    } finally {
        isLoading = false;
        updateControls();
    }
}

// Handle SID button click
async function onSidButtonClick(event) {
    const btn = event.target;
    if (!btn.classList.contains('sid-btn')) return;
    if (isLoading || isStarting) return;

    markSongButton(btn);

    // Load the SID and auto-play
    const loaded = await loadSong(btn.dataset.url);

    // Auto-play after loading
    if (loaded && !isPlaying) {
        await togglePlay();
    }
}

// Initialize player
async function initPlayer() {
    if (typeof SIDPlayer === 'undefined') {
        console.error('SIDPlayer not available; check that sid-player.js loaded.');
        playerStatus.textContent = 'The SID player could not load. Reload the page to try again.';
        return;
    }

    try {
        player = new SIDPlayer();

        // Load the first (active) SID button
        const activeBtn = document.querySelector('.sid-btn.active');
        if (activeBtn) {
            await loadSong(activeBtn.dataset.url);
        }
    } catch (e) {
        console.error('Failed to initialize SIDPlayer:', e);
        playerStatus.textContent = 'The SID player could not start. Reload the page to try again.';
    }
}

// Play button handler
async function togglePlay() {
    if (!player || !hasTune || isLoading) return;

    if (isPlaying || isStarting) {
        stopPlayback();
        playerStatus.textContent = '';
    } else {
        const request = ++playRequest;
        isStarting = true;
        setPlayButton(true);
        updateControls();
        playerStatus.textContent = 'Starting audio...';

        try {
            await player.play();
            if (request !== playRequest) return;
            isPlaying = true;
            playerStatus.textContent = '';
            updateVisualization();
        } catch (e) {
            if (request !== playRequest) return;
            stopPlayback();
            if (e.name === 'AbortError') {
                playerStatus.textContent = '';
                return;
            }
            console.error('Playback failed:', e);
            playerStatus.textContent = 'Playback could not start. Check your audio device and try again.';
        } finally {
            if (request === playRequest) {
                isStarting = false;
                updateControls();
            }
        }
    }
}

// Restart current track from the beginning, playing it if it was stopped
async function restartTrack() {
    if (!player || !hasTune || isLoading || isStarting) return;
    const state = player.getState();
    await selectTrack(state.currentSong, true);
}

// Play a .sid the visitor chose or dropped. It is read here in the
// browser; nothing is uploaded.
async function playFile(file) {
    if (!file || !player || isLoading || isStarting) return;
    if (!file.name.toLowerCase().endsWith('.sid')) {
        playerStatus.textContent = `${file.name} is not a .sid file.`;
        return;
    }
    markSongButton(null);
    const loaded = await loadSong(null, await file.arrayBuffer());
    if (loaded && !isPlaying) await togglePlay();
}

// Initialize when DOM is ready
function onPlayerReady() {
    initRegisterGrid();
    cacheDom();
    initPlayer();

    document.getElementById('btn-play').addEventListener('click', togglePlay);
    document.getElementById('btn-restart').addEventListener('click', restartTrack);

    // Set up SID button clicks
    document.querySelector('.sid-selector-horizontal').addEventListener('click', onSidButtonClick);

    document.getElementById('voice-visualizer').addEventListener('click', onMixClick);

    const fileInput = document.getElementById('sid-file');
    // A hidden input cannot take focus, so a real button opens it.
    document.getElementById('sid-file-btn').addEventListener('click', () => fileInput.click());
    fileInput.addEventListener('change', () => {
        const file = fileInput.files && fileInput.files[0];
        fileInput.value = '';
        playFile(file);
    });
    const dropZone = document.getElementById('sid-upload');
    dropZone.addEventListener('dragover', event => {
        event.preventDefault();
        dropZone.classList.add('drag-over');
    });
    dropZone.addEventListener('dragleave', () => dropZone.classList.remove('drag-over'));
    dropZone.addEventListener('drop', event => {
        event.preventDefault();
        dropZone.classList.remove('drag-over');
        playFile(event.dataTransfer.files[0]);
    });
}

if (document.readyState === 'interactive' || document.readyState === 'complete') {
    onPlayerReady();
} else {
    document.addEventListener('DOMContentLoaded', onPlayerReady);
}
