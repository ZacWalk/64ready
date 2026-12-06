//
// @fileoverview AudioWorklet processor for C64Emulator real-time SID output
// @module emulator/audio-worklet
//
// Runs on the browser's dedicated audio rendering thread so Web Audio output
// is decoupled from main-thread emulation and DOM updates. The main thread
// transfers one frame of Float32 samples at a time; a power-of-two ring buffer
// absorbs frame-rate jitter and bounds latency to AUDIO_MAX_LEAD samples.
//

const AUDIO_RING_SIZE = 8192;
const AUDIO_RING_MASK = AUDIO_RING_SIZE - 1;
const AUDIO_MAX_LEAD = 4096;

class C64AudioWorkletProcessor extends AudioWorkletProcessor {
    constructor() {
        super();
        this.ring = new Float32Array(AUDIO_RING_SIZE);
        this.ringWrite = 0;
        this.ringRead = 0;
        this.lastSample = 0;

        this.port.onmessage = (event) => {
            const data = event.data;
            if (!data) return;
            if (data.type === 'clear') {
                this.ringWrite = 0;
                this.ringRead = 0;
                this.lastSample = 0;
                return;
            }
            if (data.type === 'samples' && data.buffer) {
                const samples = new Float32Array(data.buffer);
                const free = AUDIO_RING_SIZE - (this.ringWrite - this.ringRead);
                const toCopy = Math.min(samples.length, free);
                for (let i = 0; i < toCopy; i++) {
                    this.ring[(this.ringWrite + i) & AUDIO_RING_MASK] = samples[i];
                }
                this.ringWrite += toCopy;
                const lead = this.ringWrite - this.ringRead;
                if (lead > AUDIO_MAX_LEAD) {
                    this.ringRead = this.ringWrite - AUDIO_MAX_LEAD;
                }
            }
        };
    }

    process(inputs, outputs) {
        const output = outputs[0]?.[0];
        if (!output) return true;

        const available = this.ringWrite - this.ringRead;
        const toCopy = Math.min(output.length, available);

        for (let i = 0; i < toCopy; i++) {
            output[i] = this.ring[(this.ringRead + i) & AUDIO_RING_MASK];
        }
        this.ringRead += toCopy;

        if (toCopy > 0) {
            this.lastSample = output[toCopy - 1];
        }
        for (let i = toCopy; i < output.length; i++) {
            this.lastSample *= 0.995;
            output[i] = this.lastSample;
        }
        return true;
    }
}

registerProcessor('c64-audio-worklet', C64AudioWorkletProcessor);
