//
// @fileoverview 3D chip cards and pre-rendered chip art for /hardware
// @module hardware-page
//
// Defers loading Three.js and mounting the interactive DIP chips until the
// below-the-fold chip cards scroll near the viewport, keeping WebGL off the
// initial page load while hardware.js renders flat chips right away.
//

const CHIP_CONFIG_KEYS = {
    'chip-cpu': 'CPU_6510',
    'chip-vic': 'VIC_6569',
    'chip-sid': 'SID_6581',
    'chip-cia1': 'CIA_6526',
    'chip-cia2': 'CIA_6526',
    'chip-mmu': 'MMU',
    'chip-rom': 'ROM_COMBINED',
    'chip-ram1': 'RAM_4464',
    'chip-ram2': 'RAM_4464'
};

const SIMULATOR_CHIP_KEYS = [
    'CPU_6510',
    'VIC_6569',
    'SID_6581',
    'CIA_6526',
    'MMU',          // Replaces PLA on Short Board
    'RAM_4464',     // 4464 chips at U9/U10
    'ROM_COMBINED', // BASIC + KERNAL 251913-01
    'CHAROM'        // Character ROM 901225-01
];

let chip3dPromise = null;
let sharedRenderer = null;
let simulatorArtStarted = false;
const chipScenes = [];
const mountedIds = new Set();

function loadChip3D() {
    if (!chip3dPromise) {
        chip3dPromise = import('./chip3d.js').then(mod => {
            if (!sharedRenderer && typeof mod.createSharedChipRenderer === 'function') {
                sharedRenderer = mod.createSharedChipRenderer();
            }
            if (!simulatorArtStarted && typeof window.setChipImages === 'function') {
                simulatorArtStarted = true;
                renderSimulatorChips(mod);
            }
            return mod;
        });
    }
    return chip3dPromise;
}

// Pre-render chips for the 2D bus diagram (Short Board 250469 layout).
// Seen from above, like the board photo, so the part numbers read and the
// chips fit the diagram's rows; hardware.js trims the margin around each chip.
async function renderSimulatorChips({ renderChipToImage, C64_CHIPS }) {
    const chipImagesForSimulator = {};
    for (const key of SIMULATOR_CHIP_KEYS) {
        const config = C64_CHIPS[key];
        if (!config) continue;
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

    if (window.setChipImages) {
        window.setChipImages(chipImagesForSimulator);
    }
}

function mountChipCard(containerId, container) {
    if (mountedIds.has(containerId)) return;
    mountedIds.add(containerId);
    const chipKey = CHIP_CONFIG_KEYS[containerId];
    loadChip3D()
        .then(({ initChip3DScene, C64_CHIPS }) => {
            const config = C64_CHIPS[chipKey];
            if (!config) return;
            const scene = initChip3DScene(container, {
                textureOptions: config.textureOptions,
                chipOptions: config.chipOptions,
                autoRotate: true,
                autoRotateSpeed: 0.5,
                cameraPosition: { x: 1.2, y: 1.0, z: 1.5 },
                sharedRenderer
            });
            chipScenes.push(scene);
        })
        .catch(error => {
            mountedIds.delete(containerId);
            console.warn(`Could not load 3D chip ${containerId}:`, error);
        });
}

const containers = Object.keys(CHIP_CONFIG_KEYS)
    .map(id => [id, document.getElementById(id)])
    .filter(([, el]) => el);

if (containers.length) {
    if (typeof IntersectionObserver !== 'undefined') {
        const idByElement = new Map(containers.map(([id, el]) => [el, id]));
        const observer = new IntersectionObserver(entries => {
            for (const entry of entries) {
                if (!entry.isIntersecting) continue;
                observer.unobserve(entry.target);
                const id = idByElement.get(entry.target);
                if (id) mountChipCard(id, entry.target);
            }
        }, { rootMargin: '200px' });
        for (const [, el] of containers) observer.observe(el);
    } else {
        for (const [id, el] of containers) mountChipCard(id, el);
    }
}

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
