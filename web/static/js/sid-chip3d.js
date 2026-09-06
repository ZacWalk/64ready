//
// @fileoverview Decorative 3D SID chip scene for /sid
// @module sid-chip3d
//
// Loaded separately from sid-page.js so the SID music player still works if
// Three.js cannot load from the network.
//

import { initChip3DScene, C64_CHIPS } from './chip3d.js';

const container = document.getElementById('sid-3d-container-mini');
if (container) {
    const scene = initChip3DScene(container, {
        textureOptions: C64_CHIPS.SID_6581.textureOptions,
        chipOptions: C64_CHIPS.SID_6581.chipOptions,
        autoRotate: true,
        autoRotateSpeed: 1.0
    });
    window.addEventListener('pagehide', event => {
        if (!event.persisted) scene.dispose();
    });
}
