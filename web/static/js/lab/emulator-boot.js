//
// @fileoverview First-paint bootstrap for the emulator page
// @module lab/emulator-boot
//
// Runs synchronously before the monitor dock and mode views paint so that
// opening a fragment URL (#asm, #games, #load) or a narrow viewport never
// flashes the wrong mode or monitor pane.
//

(function () {
    var emulator = document.getElementById('emulator');
    if (emulator) {
        var modes = ['basic', 'asm', 'games', 'load'];
        var parts = location.hash.slice(1).split('&');
        for (var i = 0; i < parts.length; i++) {
            var key = parts[i].split('=')[0];
            if (modes.indexOf(key) >= 0) {
                emulator.dataset.mode = key;
                break;
            }
        }
    }
    var frame = document.getElementById('screenFrame');
    if (frame && emulator) {
        var narrow = window.matchMedia && window.matchMedia('(max-width: 1024px)').matches;
        var mode = emulator.dataset.mode;
        var defaults = { basic: 'basic', asm: 'cpu', games: 'off', load: 'off' };
        frame.dataset.monitor = narrow ? 'off' : (defaults[mode] || 'off');
    }
})();
