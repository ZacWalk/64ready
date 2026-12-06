//
// @fileoverview The unified, mode-responsive monitor dock under the C64 screen
// @module lab/monitor-dock
//
// One compact dock holds the live instruments:
//   off    - hidden, so games and loaded disks stay uncluttered
//   basic  - Inside the program (running line, profiler, variables, memory)
//   cpu    - 6510 registers, flags, next instruction, cycles and memory dump
//   screen - Hover screen inspector (character codes, POKEs, sprite X/Y)
//
// Each mode starts with the monitor that fits its task (BASIC -> basic,
// ASSEMBLY -> cpu, GAMES and LOAD -> off), and remembers any change the
// visitor makes for that mode during the visit. On narrow screens where the
// modes stack below the C64, every mode starts with the monitor off so the
// editor stays near the screen.
//

export const MONITORS = ['off', 'basic', 'cpu', 'screen'];
export const DEFAULT_MONITORS = { basic: 'basic', asm: 'cpu', games: 'off', load: 'off' };

//
// @param {Object} options
// @param {HTMLElement} options.frame - Gets data-monitor (e.g. #screenFrame)
// @param {HTMLElement} options.dock - Holds [data-monitor-tab] buttons
// @param {boolean} [options.compact] - True on narrow viewports: start off
// @param {Function} [options.onChange] - (monitor, { mode }) => void
//
export function attachMonitorDock({ frame, dock, compact = false, onChange = () => {} }) {
    const tabs = [...dock.querySelectorAll('[data-monitor-tab]')];
    const choices = compact
        ? { basic: 'off', asm: 'off', games: 'off', load: 'off' }
        : { ...DEFAULT_MONITORS };
    let mode = 'basic';
    let current = choices[mode];

    function apply(monitor, { remember = false } = {}) {
        if (!MONITORS.includes(monitor)) return;
        current = monitor;
        if (remember) choices[mode] = monitor;
        frame.dataset.monitor = monitor;
        for (const tab of tabs) {
            const selected = tab.dataset.monitorTab === monitor;
            tab.setAttribute('aria-selected', String(selected));
            tab.tabIndex = selected ? 0 : -1;
        }
        onChange(monitor, { mode });
    }

    for (const [index, tab] of tabs.entries()) {
        // Keep keyboard focus where the visitor had it (often the C64 screen)
        // when switching monitor views with the pointer.
        tab.addEventListener('pointerdown', event => event.preventDefault());
        tab.addEventListener('click', () => apply(tab.dataset.monitorTab, { remember: true }));
        tab.addEventListener('keydown', event => {
            const last = tabs.length - 1;
            const target = {
                ArrowRight: index === last ? 0 : index + 1,
                ArrowLeft: index === 0 ? last : index - 1,
                Home: 0,
                End: last
            }[event.key];
            if (target !== undefined) {
                event.preventDefault();
                tabs[target].focus();
            } else if (event.key === ' ' || event.key === 'Enter') {
                event.preventDefault();
                apply(tab.dataset.monitorTab, { remember: true });
            }
        });
    }

    apply(current);

    return {
        get current() { return current; },
        monitorFor: name => choices[name] ?? 'off',
        setMode(next) {
            mode = next;
            apply(choices[mode] ?? 'off');
        },
        select(monitor, options = { remember: true }) {
            apply(monitor, options);
        },
        open(monitor) {
            apply(monitor, { remember: true });
        }
    };
}
