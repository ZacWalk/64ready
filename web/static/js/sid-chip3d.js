//
// @fileoverview Decorative 3D SID chip scene for /sid
// @module sid-chip3d
//
// Loaded separately from sid-page.js so the SID music player still works if
// Three.js cannot load from the network. Deferred until the container scrolls
// near the viewport so Three.js and WebGL stay off the initial page load.
//

const container = document.getElementById('sid-3d-container-mini');
if (container) {
    let mounted = false;
    let scene = null;

    const mount = () => {
        if (mounted) return;
        mounted = true;
        import('./chip3d.js')
            .then(({ initChip3DScene, C64_CHIPS }) => {
                scene = initChip3DScene(container, {
                    textureOptions: C64_CHIPS.SID_6581.textureOptions,
                    chipOptions: C64_CHIPS.SID_6581.chipOptions,
                    autoRotate: true,
                    autoRotateSpeed: 1.0
                });
            })
            .catch(error => {
                console.warn('Could not load 3D SID chip:', error);
            });
    };

    if (typeof IntersectionObserver !== 'undefined') {
        const observer = new IntersectionObserver(entries => {
            if (entries.some(entry => entry.isIntersecting)) {
                observer.disconnect();
                mount();
            }
        }, { rootMargin: '200px' });
        observer.observe(container);
    } else {
        mount();
    }

    window.addEventListener('pagehide', event => {
        if (!event.persisted) scene?.dispose();
    });
}
