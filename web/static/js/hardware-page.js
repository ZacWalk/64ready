//
// @fileoverview 3D chip cards and pre-rendered chip art for /hardware
// @module hardware-page
//
// Mounts the interactive Three.js DIP chips on the hardware reference cards
// and pre-renders top-down chip sprites for the 2D bus diagram in hardware.js.
//

import { createSharedChipRenderer, initChip3DScene, renderChipToImage, C64_CHIPS } from './chip3d.js';

// Chip configuration for hardware page (matching C64C motherboard photo)
const chipConfigs = {
    'chip-cpu': C64_CHIPS.CPU_6510,
    'chip-vic': C64_CHIPS.VIC_6569,
    'chip-sid': C64_CHIPS.SID_6581,
    'chip-cia1': C64_CHIPS.CIA_6526,
    'chip-cia2': C64_CHIPS.CIA_6526,
    'chip-mmu': C64_CHIPS.MMU,
    'chip-rom': C64_CHIPS.ROM_COMBINED,
    'chip-ram1': C64_CHIPS.RAM_4464,
    'chip-ram2': C64_CHIPS.RAM_4464
};

// Share one offscreen WebGL context across all 9 chip cards and the 8
// pre-rendered bus-diagram sprites so the browser never hits its context limit.
const sharedRenderer = typeof createSharedChipRenderer === 'function' ? createSharedChipRenderer() : null;
const chipScenes = [];

// Initialize all 3D chips on the chip cards
Object.entries(chipConfigs).forEach(([containerId, config]) => {
    const container = document.getElementById(containerId);
    if (container) {
        const scene = initChip3DScene(container, {
            textureOptions: config.textureOptions,
            chipOptions: config.chipOptions,
            autoRotate: true,
            autoRotateSpeed: 0.5,
            cameraPosition: { x: 1.2, y: 1.0, z: 1.5 },
            sharedRenderer
        });
        chipScenes.push(scene);
    }
});

window.addEventListener('pagehide', event => {
    // A back/forward-cache visit must keep its scenes usable on return.
    if (!event.persisted) {
        chipScenes.forEach(scene => scene.dispose());
        if (sharedRenderer) {
            sharedRenderer.dispose();
            sharedRenderer.forceContextLoss();
        }
    }
});

// Pre-render chips for the 2D bus diagram (Short Board 250469 layout)
(async () => {
    const simulatorChips = {
        'CPU_6510': C64_CHIPS.CPU_6510,
        'VIC_6569': C64_CHIPS.VIC_6569,
        'SID_6581': C64_CHIPS.SID_6581,
        'CIA_6526': C64_CHIPS.CIA_6526,
        'MMU': C64_CHIPS.MMU,           // Replaces PLA on Short Board
        'RAM_4464': C64_CHIPS.RAM_4464, // 4464 chips at U9/U10
        'ROM_COMBINED': C64_CHIPS.ROM_COMBINED,  // BASIC + KERNAL 251913-01
        'CHAROM': C64_CHIPS.CHAROM      // Character ROM 901225-01
    };

    // Seen from above, like the board photo, so the part numbers read
    // and the chips fit the diagram's rows. Large renders stay sharp on
    // high-density screens; hardware.js trims the margin around each chip.
    const chipImagesForSimulator = {};
    for (const [key, config] of Object.entries(simulatorChips)) {
        try {
            chipImagesForSimulator[key] = await renderChipToImage({
                textureOptions: config.textureOptions,
                chipOptions: config.chipOptions,
                width: 512,
                height: 512,
                cameraAngle: { x: 0, y: 2.6, z: 0.9 },
                sharedRenderer
            });
        } catch (e) {
            console.warn(`Failed to render chip ${key}:`, e);
        }
    }

    // Pass rendered images to the hardware.js simulation
    if (window.setChipImages) {
        window.setChipImages(chipImagesForSimulator);
    }
})();
