//
// @fileoverview 3D DIP Chip Renderer - Realistic chip visualization
// @module chip3d
//
// Reusable Three.js module for rendering realistic 3D DIP (Dual In-line Package)
// chips like those found in the Commodore 64.
//
// Features:
// - Procedural chip textures with MOS/CSG logo and part numbers
// - Realistic black epoxy body with silver legs
// - Configurable pin count and chip dimensions
// - Pre-defined configurations for common C64 chips
//
// Pre-defined chip types (C64_CHIPS):
// - CPU_6510: MOS 6510 processor (40-pin)
// - VIC_6569: VIC-II video chip (40-pin)
// - SID_6581: SID sound chip (28-pin)
// - CIA_6526: CIA I/O chip (40-pin)
// - RAM_4464: 64Kx4 DRAM (18-pin)
// - ROM_COMBINED: Combined ROM chip
// - MMU: Memory management unit
//
// Used on the SID and Hardware pages of Turbo8bit.
//
// @see https://www.turbo8bit.com/
//

import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

// The only brand mark we ship artwork for; other brands render as text.
const LOGO_IMAGE = (typeof document !== 'undefined' && document.querySelector?.('[data-mos-logo]')?.dataset?.mosLogo)
    || '/static/mos.png';

// Create a single offscreen WebGLRenderer that multiple chip scenes and
// renderChipToImage() calls can share, keeping a page with 9+ chips down to
// one WebGL context instead of hitting browser context limits (8-16).
export function createSharedChipRenderer() {
    const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
    renderer.setClearColor(0x000000, 0);
    return renderer;
}

// Shared immutable pin part geometries built once across all chips (7 draw
// calls via InstancedMesh per chip instead of 6 geometries * 40+ pins).
let sharedPinGeometries = null;

function getSharedPinGeometries() {
    if (sharedPinGeometries) return sharedPinGeometries;

    const pinWidthWide = 0.05;
    const pinWidthNarrow = 0.02;
    const pinThickness = 0.015;
    const horizLength = 0.05;
    const bendRadius = 0.025;
    const vertWideHeight = 0.03;
    const taperHeight = 0.05;
    const lowerHeight = 0.14;
    const tipHeight = 0.03;

    const horizGeo = new THREE.BoxGeometry(pinWidthWide, pinThickness, horizLength);

    const arcShape = new THREE.Shape();
    const innerRadius = bendRadius - pinThickness / 2;
    const outerRadius = bendRadius + pinThickness / 2;
    arcShape.moveTo(0, innerRadius);
    arcShape.absarc(0, 0, innerRadius, Math.PI / 2, 0, true);
    arcShape.lineTo(outerRadius, 0);
    arcShape.absarc(0, 0, outerRadius, 0, Math.PI / 2, false);
    arcShape.closePath();

    // Match Three.js default 'XYZ' Euler order (Ry * Rz): apply Z rotation before Y.
    const arcPosGeo = new THREE.ExtrudeGeometry(arcShape, { depth: pinWidthWide, bevelEnabled: false });
    arcPosGeo.translate(0, 0, -pinWidthWide / 2);
    arcPosGeo.rotateZ(Math.PI / 2);
    arcPosGeo.rotateY(Math.PI / 2);

    const arcNegGeo = new THREE.ExtrudeGeometry(arcShape, { depth: pinWidthWide, bevelEnabled: false });
    arcNegGeo.translate(0, 0, -pinWidthWide / 2);
    arcNegGeo.rotateY(Math.PI / 2);

    const vertWideGeo = new THREE.BoxGeometry(pinWidthWide, vertWideHeight, pinThickness);

    const taperShape = new THREE.Shape();
    taperShape.moveTo(-pinWidthWide / 2, 0);
    taperShape.lineTo(pinWidthWide / 2, 0);
    taperShape.lineTo(pinWidthNarrow / 2, -taperHeight);
    taperShape.lineTo(-pinWidthNarrow / 2, -taperHeight);
    taperShape.closePath();
    const taperGeo = new THREE.ExtrudeGeometry(taperShape, { depth: pinThickness, bevelEnabled: false });
    taperGeo.translate(0, 0, -pinThickness / 2);

    const lowerGeo = new THREE.BoxGeometry(pinWidthNarrow, lowerHeight, pinThickness);

    const tipShape = new THREE.Shape();
    tipShape.moveTo(-pinWidthNarrow / 2, 0);
    tipShape.lineTo(pinWidthNarrow / 2, 0);
    tipShape.lineTo(0, -tipHeight);
    tipShape.closePath();
    const tipGeo = new THREE.ExtrudeGeometry(tipShape, { depth: pinThickness, bevelEnabled: false });
    tipGeo.translate(0, 0, -pinThickness / 2);

    sharedPinGeometries = { horizGeo, arcPosGeo, arcNegGeo, vertWideGeo, taperGeo, lowerGeo, tipGeo };
    for (const geo of Object.values(sharedPinGeometries)) {
        geo.userData.shared = true;
    }
    return sharedPinGeometries;
}

//
// Create a chip label texture with MOS/CSG logo and text
// @param {Object} options - Texture options
// @param {string} options.logo - Logo type: 'MOS' or 'CSG' (default: 'MOS')
// @param {string} options.partNumber - Main part number (e.g., '6581', '6510')
// @param {string} options.dateCode - Date code (e.g., '2483' for week 24, 1983)
// @param {string} options.secondary - Optional secondary text line
// @param {Function} onChange - Request a redraw when the logo finishes loading
// @returns {THREE.CanvasTexture} The chip label texture
//
export function createChipTexture(options = {}, onChange = null) {
    const {
        logo = 'MOS',
        partNumber = '6581',
        dateCode = '2483',
        secondary = null
    } = options;

    const canvas = document.createElement('canvas');
    canvas.width = 512;
    canvas.height = 256;
    const ctx = canvas.getContext('2d');

    // Black background
    ctx.fillStyle = '#1a1a1a';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    const texture = new THREE.CanvasTexture(canvas);
    let resolveReady;
    texture.userData.ready = new Promise(resolve => { resolveReady = resolve; });

    // Try to load logo image, fall back to text if not available
    const img = new Image();

    // Function to draw chip text (called after logo or on error)
    const drawChipText = () => {
        // White text for chip numbers
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 52px monospace';
        ctx.textAlign = 'center';

        // Part number
        ctx.fillText(partNumber, canvas.width / 2, 150);

        // Date code or secondary text
        if (secondary) {
            ctx.fillText(secondary, canvas.width / 2, 210);
        } else if (dateCode) {
            ctx.fillText(dateCode, canvas.width / 2, 210);
        }

        texture.needsUpdate = true;
        onChange?.();
    };

    // Function to draw text-based logo (fallback)
    const drawTextLogo = () => {
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 36px monospace';
        ctx.textAlign = 'center';
        ctx.fillText(logo, canvas.width / 2, 60);
        drawChipText();
    };

    img.onload = () => {
        // Draw logo centered, scaled to fit
        const logoHeight = 60;
        const logoWidth = (img.width / img.height) * logoHeight;
        ctx.drawImage(img, (canvas.width - logoWidth) / 2, 30, logoWidth, logoHeight);
        drawChipText();
        resolveReady();
    };

    img.onerror = () => {
        // Logo image not found, use text fallback
        drawTextLogo();
        resolveReady();
    };

    drawChipText();

    // Only MOS ships as artwork; every other brand falls back to a text logo.
    if (logo === 'MOS') {
        img.src = LOGO_IMAGE;
    } else {
        drawTextLogo();
        resolveReady();
    }

    return texture;
}

//
// Create a 3D DIP chip mesh using instanced pin geometries
// @param {Object} options - Chip options
// @param {number} options.pinCount - Number of pins per side (default: 14 for 28-pin DIP)
// @param {number} options.length - Chip body length (default: 1.4)
// @param {number} options.width - Chip body width (default: 0.6)
// @param {THREE.Texture} options.texture - Label texture for chip top
// @returns {THREE.Group} The chip mesh group
//
export function createDIPChip(options = {}) {
    const {
        pinCount = 14,
        length = 1.4,
        width = 0.6,
        texture = null
    } = options;

    const height = 0.2;
    const pinPitch = length / (pinCount + 1);

    const chipGroup = new THREE.Group();

    // Materials
    const chipMaterial = new THREE.MeshStandardMaterial({ color: 0x1a1a1a, roughness: 0.7 });
    const topMaterial = texture
        ? new THREE.MeshStandardMaterial({ map: texture, roughness: 0.6 })
        : chipMaterial;

    const pinMaterial = new THREE.MeshStandardMaterial({
        color: 0xeeeeee,  // Silver color
        metalness: 0.9,
        roughness: 0.3
    });

    // Create chip body with textured top
    const bodyGeo = new THREE.BoxGeometry(length, height, width);
    // Materials: right, left, top, bottom, front, back
    const materials = [
        chipMaterial, chipMaterial,
        topMaterial, chipMaterial,
        chipMaterial, chipMaterial
    ];
    const chipBody = new THREE.Mesh(bodyGeo, materials);
    chipGroup.add(chipBody);

    // Add the "dimple" (Pin 1 marker)
    const dimpleGeo = new THREE.SphereGeometry(0.04, 16, 16);
    const dimple = new THREE.Mesh(dimpleGeo, chipMaterial);
    dimple.position.set(-length / 2 + 0.1, 0.08, -width / 2 + 0.1);
    chipBody.add(dimple);

    // Instance all pins across 7 draw calls instead of 6*2*pinCount individual meshes.
    const geos = getSharedPinGeometries();
    const totalPins = pinCount * 2;
    const horizMesh = new THREE.InstancedMesh(geos.horizGeo, pinMaterial, totalPins);
    const arcPosMesh = new THREE.InstancedMesh(geos.arcPosGeo, pinMaterial, pinCount);
    const arcNegMesh = new THREE.InstancedMesh(geos.arcNegGeo, pinMaterial, pinCount);
    const vertWideMesh = new THREE.InstancedMesh(geos.vertWideGeo, pinMaterial, totalPins);
    const taperMesh = new THREE.InstancedMesh(geos.taperGeo, pinMaterial, totalPins);
    const lowerMesh = new THREE.InstancedMesh(geos.lowerGeo, pinMaterial, totalPins);
    const tipMesh = new THREE.InstancedMesh(geos.tipGeo, pinMaterial, totalPins);

    const horizLength = 0.05;
    const bendRadius = 0.025;
    const vertWideHeight = 0.03;
    const taperHeight = 0.05;
    const lowerHeight = 0.14;
    const m = new THREE.Matrix4();

    let allIdx = 0;
    for (const sideZ of [width / 2, -width / 2]) {
        const zDir = sideZ > 0 ? 1 : -1;
        const outerZ = sideZ + zDir * (horizLength + bendRadius);
        const arcMesh = zDir > 0 ? arcPosMesh : arcNegMesh;
        for (let i = 0; i < pinCount; i++) {
            const xPos = -length / 2 + pinPitch + (i * pinPitch);

            m.makeTranslation(xPos, 0, sideZ + zDir * horizLength / 2);
            horizMesh.setMatrixAt(allIdx, m);

            m.makeTranslation(xPos, -horizLength / 2, sideZ + zDir * horizLength);
            arcMesh.setMatrixAt(i, m);

            m.makeTranslation(xPos, -bendRadius - vertWideHeight / 2, outerZ);
            vertWideMesh.setMatrixAt(allIdx, m);

            m.makeTranslation(xPos, -bendRadius - vertWideHeight, outerZ);
            taperMesh.setMatrixAt(allIdx, m);

            m.makeTranslation(xPos, -bendRadius - vertWideHeight - taperHeight - lowerHeight / 2, outerZ);
            lowerMesh.setMatrixAt(allIdx, m);

            m.makeTranslation(xPos, -bendRadius - vertWideHeight - taperHeight - lowerHeight, outerZ);
            tipMesh.setMatrixAt(allIdx, m);

            allIdx++;
        }
    }

    for (const mesh of [horizMesh, arcPosMesh, arcNegMesh, vertWideMesh, taperMesh, lowerMesh, tipMesh]) {
        mesh.instanceMatrix.needsUpdate = true;
        chipBody.add(mesh);
    }

    return chipGroup;
}

function disposeChipResources(chip) {
    const geometries = new Set();
    const materials = new Set();
    const textures = new Set();
    chip.traverse(node => {
        if (node.geometry && !node.geometry.userData?.shared) geometries.add(node.geometry);
        const nodeMaterials = Array.isArray(node.material) ? node.material : [node.material];
        nodeMaterials.filter(Boolean).forEach(material => {
            materials.add(material);
            if (material.map) textures.add(material.map);
        });
    });
    textures.forEach(texture => texture.dispose());
    materials.forEach(material => material.dispose());
    geometries.forEach(geometry => geometry.dispose());
}

//
// Initialize a 3D chip scene in a container, sharing one offscreen WebGL context
// across all scenes on the page and blitting each visible card to its own 2D canvas.
// @param {HTMLElement} container - DOM element to render into
// @param {Object} options - Scene options
// @param {Object} options.chipOptions - Options for createDIPChip
// @param {Object} options.textureOptions - Options for createChipTexture
// @param {boolean} options.autoRotate - Enable auto-rotation (default: true)
// @param {number} options.autoRotateSpeed - Rotation speed (default: 1.0)
// @param {Object} options.cameraPosition - Camera position {x, y, z}
// @returns {Object} Scene controller with update/dispose methods
//
export function initChip3DScene(container, options = {}) {
    const {
        chipOptions = {},
        textureOptions = {},
        autoRotate = true,
        autoRotateSpeed = 1.0,
        cameraPosition = { x: 1.5, y: 1.2, z: 1.8 },
        sharedRenderer = null
    } = options;

    let cssWidth = container.clientWidth || 300;
    let cssHeight = container.clientHeight || 300;

    // Scene setup
    const scene = new THREE.Scene();
    scene.background = null; // Transparent background

    const camera = new THREE.PerspectiveCamera(45, cssWidth / cssHeight, 0.1, 1000);
    camera.position.set(cameraPosition.x, cameraPosition.y, cameraPosition.z);

    // When a shared offscreen WebGLRenderer is supplied (e.g. /hardware's 9
    // chip cards), render into it and blit to a lightweight 2D canvas per card
    // so the page uses 1 WebGL context total. Single-chip pages own theirs.
    const ownsRenderer = !sharedRenderer;
    const renderer = sharedRenderer || new THREE.WebGLRenderer({ antialias: true, alpha: true });
    let mountCanvas;
    let displayCtx = null;

    if (ownsRenderer) {
        renderer.setSize(cssWidth, cssHeight);
        renderer.setPixelRatio(window.devicePixelRatio);
        renderer.setClearColor(0x000000, 0); // Transparent
        // Decorative: the chip's part number and role are already in the card text.
        renderer.domElement.setAttribute('aria-hidden', 'true');
        mountCanvas = renderer.domElement;
    } else {
        mountCanvas = document.createElement('canvas');
        mountCanvas.setAttribute('aria-hidden', 'true');
        mountCanvas.style.width = `${cssWidth}px`;
        mountCanvas.style.height = `${cssHeight}px`;
        mountCanvas.style.display = 'block';
        const dpr = window.devicePixelRatio || 1;
        mountCanvas.width = Math.max(1, Math.round(cssWidth * dpr));
        mountCanvas.height = Math.max(1, Math.round(cssHeight * dpr));
        displayCtx = mountCanvas.getContext('2d');
    }
    container.appendChild(mountCanvas);

    // Controls
    const controls = new OrbitControls(camera, mountCanvas);
    const motionPreference = window.matchMedia('(prefers-reduced-motion: reduce)');
    controls.enableDamping = !motionPreference.matches;
    controls.autoRotate = autoRotate && !motionPreference.matches;
    controls.autoRotateSpeed = autoRotateSpeed;

    // Lights
    const ambientLight = new THREE.AmbientLight(0xffffff, 0.6);
    scene.add(ambientLight);

    const dirLight = new THREE.DirectionalLight(0xffffff, 1.2);
    dirLight.position.set(5, 5, 5);
    scene.add(dirLight);

    // Keep one pending frame at most. Static scenes wake for input or texture
    // changes; decorative animation sleeps outside the viewport or hidden tab.
    let animationId = null;
    let disposed = false;
    let visible = typeof IntersectionObserver === 'undefined';
    let updatingControls = false;

    function requestRender() {
        if (disposed || !visible || document.hidden || animationId !== null) return;
        animationId = requestAnimationFrame(renderFrame);
    }

    function cancelRender() {
        if (animationId !== null) cancelAnimationFrame(animationId);
        animationId = null;
    }

    function renderFrame() {
        animationId = null;
        if (disposed || !visible || document.hidden) return;
        updatingControls = true;
        const changed = controls.update();
        updatingControls = false;

        if (ownsRenderer) {
            renderer.render(scene, camera);
        } else {
            const ratio = window.devicePixelRatio || 1;
            const pixelW = Math.max(1, Math.round(cssWidth * ratio));
            const pixelH = Math.max(1, Math.round(cssHeight * ratio));
            if (mountCanvas.width !== pixelW || mountCanvas.height !== pixelH) {
                mountCanvas.width = pixelW;
                mountCanvas.height = pixelH;
            }
            renderer.setPixelRatio(ratio);
            renderer.setSize(cssWidth, cssHeight, false);
            renderer.render(scene, camera);
            displayCtx.clearRect(0, 0, pixelW, pixelH);
            displayCtx.drawImage(renderer.domElement, 0, 0, pixelW, pixelH);
        }
        if (controls.autoRotate || (controls.enableDamping && changed)) requestRender();
    }

    function onControlsChange() {
        // update() emits its own change event; this frame already draws it.
        if (!updatingControls) requestRender();
    }

    function onVisibilityChange() {
        if (!visible || document.hidden) cancelRender();
        else requestRender();
    }

    function onMotionChange() {
        controls.autoRotate = autoRotate && !motionPreference.matches;
        controls.enableDamping = !motionPreference.matches;
        cancelRender();
        requestRender();
    }

    const texture = createChipTexture(textureOptions, requestRender);
    const chip = createDIPChip({ ...chipOptions, texture });
    scene.add(chip);

    // Handle resize
    function onResize() {
        if (disposed) return;
        cssWidth = container.clientWidth || 300;
        cssHeight = container.clientHeight || 300;
        camera.aspect = cssWidth / cssHeight;
        camera.updateProjectionMatrix();
        if (ownsRenderer) {
            renderer.setSize(cssWidth, cssHeight);
        } else {
            mountCanvas.style.width = `${cssWidth}px`;
            mountCanvas.style.height = `${cssHeight}px`;
        }
        requestRender();
    }

    const observer = typeof IntersectionObserver === 'undefined' ? null
        : new IntersectionObserver(([entry]) => {
            visible = entry.isIntersecting;
            onVisibilityChange();
        });
    observer?.observe(container);
    controls.addEventListener('change', onControlsChange);
    document.addEventListener('visibilitychange', onVisibilityChange);
    motionPreference.addEventListener('change', onMotionChange);
    window.addEventListener('resize', onResize);

    requestRender();

    // Return controller
    return {
        scene,
        camera,
        renderer,
        controls,
        chip,

        // Stop animation and clean up
        dispose() {
            if (disposed) return;
            disposed = true;
            cancelRender();
            observer?.disconnect();
            controls.removeEventListener('change', onControlsChange);
            controls.dispose();
            document.removeEventListener('visibilitychange', onVisibilityChange);
            motionPreference.removeEventListener('change', onMotionChange);
            window.removeEventListener('resize', onResize);
            disposeChipResources(chip);
            if (ownsRenderer) {
                renderer.dispose();
                renderer.forceContextLoss();
            }
            if (mountCanvas.parentNode === container) {
                container.removeChild(mountCanvas);
            }
        },

        // Update chip texture
        updateTexture(newTextureOptions) {
            if (disposed) return;
            const material = chip.children[0]?.material?.[2];
            if (!material) return;
            const previousTexture = material.map;
            material.map = createChipTexture(newTextureOptions, requestRender);
            material.needsUpdate = true;
            previousTexture?.dispose();
            requestRender();
        }
    };
}

//
// Render a 3D chip to a 2D image (for use in 2D canvas), optionally reusing a
// caller-supplied shared WebGLRenderer so pre-rendering multiple chips creates
// no extra WebGL contexts.
// @param {Object} options - Render options
// @returns {Promise<HTMLImageElement>} Promise resolving to rendered image
//
export async function renderChipToImage(options = {}) {
    const {
        chipOptions = {},
        textureOptions = {},
        width = 150,
        height = 120,
        cameraAngle = { x: 1.5, y: 1.2, z: 1.5 },
        rotationY = 0,
        sharedRenderer = null
    } = options;

    const ownsRenderer = !sharedRenderer;
    const renderer = sharedRenderer || createSharedChipRenderer();

    // Scene
    const scene = new THREE.Scene();

    // Camera
    const camera = new THREE.PerspectiveCamera(45, width / height, 0.1, 100);
    camera.position.set(cameraAngle.x, cameraAngle.y, cameraAngle.z);
    camera.lookAt(0, 0, 0);

    // Lights
    const ambientLight = new THREE.AmbientLight(0xffffff, 0.6);
    scene.add(ambientLight);

    const dirLight = new THREE.DirectionalLight(0xffffff, 1.2);
    dirLight.position.set(5, 5, 5);
    scene.add(dirLight);

    // Create chip
    const texture = createChipTexture(textureOptions);
    const chip = createDIPChip({ ...chipOptions, texture });
    chip.rotation.y = rotationY;
    scene.add(chip);

    let dataURL;
    try {
        await texture.userData.ready;
        renderer.setPixelRatio(1);
        renderer.setSize(width, height, false);
        renderer.render(scene, camera);
        // Copy synchronously from the WebGL buffer to a 2D canvas so we never
        // need preserveDrawingBuffer: true on the shared WebGL context.
        const snapshot = document.createElement('canvas');
        snapshot.width = width;
        snapshot.height = height;
        snapshot.getContext('2d').drawImage(renderer.domElement, 0, 0, width, height);
        dataURL = snapshot.toDataURL('image/png');
    } finally {
        disposeChipResources(chip);
        if (ownsRenderer) {
            renderer.dispose();
            renderer.forceContextLoss();
        }
    }

    // Return as Image element
    return new Promise((resolve, reject) => {
        const img = new Image();
        img.onload = () => resolve(img);
        img.onerror = reject;
        img.src = dataURL;
    });
}

//
// Pre-render all C64 chips to images for use in 2D canvas, sharing one renderer
// @param {number} width - Image width
// @param {number} height - Image height
// @returns {Promise<Object>} Object mapping chip names to Image elements
//
export async function preRenderAllChips(width = 120, height = 100) {
    const chipImages = {};
    const renderer = createSharedChipRenderer();

    try {
        for (const [name, config] of Object.entries(C64_CHIPS)) {
            try {
                chipImages[name] = await renderChipToImage({
                    chipOptions: config.chipOptions,
                    textureOptions: config.textureOptions,
                    width,
                    height,
                    rotationY: Math.PI / 6, // Slight angle for nice 3D look
                    sharedRenderer: renderer
                });
            } catch (e) {
                console.warn(`Failed to render chip ${name}:`, e);
            }
        }
    } finally {
        renderer.dispose();
        renderer.forceContextLoss();
    }

    return chipImages;
}

//
// Chip configurations for common C64 chips
//
export const C64_CHIPS = {
    // The "Big Three" Custom Chips
    SID_6581: {
        textureOptions: { logo: 'MOS', partNumber: '6581', dateCode: '2483' },
        chipOptions: { pinCount: 14, length: 1.4 }
    },
    SID_8580: {
        textureOptions: { logo: 'CSG', partNumber: '8580', dateCode: '4087' },
        chipOptions: { pinCount: 14, length: 1.4 }
    },
    CPU_6510: {
        textureOptions: { logo: 'MOS', partNumber: '6510', dateCode: '2583' },
        chipOptions: { pinCount: 20, length: 1.6 }
    },
    CPU_8500: {
        textureOptions: { logo: 'CSG', partNumber: '8500', dateCode: '0188' },
        chipOptions: { pinCount: 20, length: 1.6 }
    },
    VIC_6569: {
        textureOptions: { logo: 'MOS', partNumber: '6569', dateCode: '1084' },
        chipOptions: { pinCount: 20, length: 1.8 }
    },
    VIC_6567: {
        textureOptions: { logo: 'MOS', partNumber: '6567', dateCode: '2383' },
        chipOptions: { pinCount: 20, length: 1.8 }
    },
    VIC_8565: {
        textureOptions: { logo: 'CSG', partNumber: '8565', dateCode: '2288' },
        chipOptions: { pinCount: 20, length: 1.8 }
    },
    VIC_8562: {
        textureOptions: { logo: 'CSG', partNumber: '8562', dateCode: '1588' },
        chipOptions: { pinCount: 20, length: 1.8 }
    },

    // Support Chips
    CIA_6526: {
        textureOptions: { logo: 'MOS', partNumber: '6526', dateCode: '2684' },
        chipOptions: { pinCount: 20, length: 1.6 }
    },
    CIA_8521: {
        textureOptions: { logo: 'CSG', partNumber: '8521', dateCode: '4587' },
        chipOptions: { pinCount: 20, length: 1.6 }
    },
    PLA_906114: {
        textureOptions: { logo: 'MOS', partNumber: '906114', secondary: '-01' },
        chipOptions: { pinCount: 14, length: 1.4 }
    },
    PLA_251715: {
        textureOptions: { logo: 'CSG', partNumber: '251715', secondary: '-01' },
        chipOptions: { pinCount: 14, length: 1.4 }
    },

    // ROM Chips
    KERNAL: {
        textureOptions: { logo: 'MOS', partNumber: '901227', secondary: '-03' },
        chipOptions: { pinCount: 12, length: 1.2 }
    },
    BASIC: {
        textureOptions: { logo: 'MOS', partNumber: '901226', secondary: '-01' },
        chipOptions: { pinCount: 12, length: 1.2 }
    },
    CHAROM: {
        textureOptions: { logo: 'MOS', partNumber: '901225', secondary: '-01' },
        chipOptions: { pinCount: 12, length: 1.2 }
    },
    // The BASIC + KERNAL ROM of the C64C short board. Character ROM stays
    // a separate chip (CHAROM, 901225-01).
    ROM_COMBINED: {
        textureOptions: { logo: 'CSG', partNumber: '251913', secondary: '-01' },
        chipOptions: { pinCount: 14, length: 1.4 }
    },

    // The C64C's "SuperPLA": the PLA and glue logic in one chip
    MMU: {
        textureOptions: { logo: 'CSG', partNumber: '252535', secondary: '-01' },
        chipOptions: { pinCount: 24, length: 1.8 }
    },

    // RAM (generic - typically not MOS branded)
    RAM_4164: {
        textureOptions: { logo: 'MOS', partNumber: '4164', dateCode: '' },
        chipOptions: { pinCount: 8, length: 0.9, width: 0.4 }
    },
    // RAM for C64C (2 chips of 4464)
    RAM_4464: {
        textureOptions: { logo: 'NEC', partNumber: '4464', dateCode: '' },
        chipOptions: { pinCount: 9, length: 1.0, width: 0.4 }
    }
};

export default {
    createChipTexture,
    createDIPChip,
    initChip3DScene,
    renderChipToImage,
    preRenderAllChips,
    C64_CHIPS
};
