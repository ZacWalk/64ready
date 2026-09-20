"""The emulator page keeps its mode in the address, without reloading."""

import json

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)

# py_mini_racer is bare V8: the page's URLSearchParams comes from the browser.
URL_SEARCH_PARAMS = r"""
var URLSearchParams = class {
    constructor(text = '') {
        this.pairs = String(text).replace(/^\?/, '').split('&').filter(Boolean).map(part => {
            const equals = part.indexOf('=');
            return equals < 0 ? [decodeURIComponent(part), '']
                : [decodeURIComponent(part.slice(0, equals)), decodeURIComponent(part.slice(equals + 1))];
        });
    }
    [Symbol.iterator]() { return this.pairs[Symbol.iterator](); }
    get(key) { return this.pairs.find(([k]) => k === key)?.[1] ?? null; }
    has(key) { return this.pairs.some(([k]) => k === key); }
};
"""


@pytest.fixture
def router_context():
    ctx = create_mini_racer_context()
    ctx.eval(URL_SEARCH_PARAMS)
    load_js_modules(ctx, ["lab/mode-router.js"], JS_STATIC_DIR)
    ctx.eval(
        r"""
        function openAt(pathname, search, hash, initialTitle = '') {
            const listeners = {};
            const changes = [];
            const tabs = ['basic', 'asm', 'games', 'load'].map(mode => ({
                dataset: { modeTab: mode }, attributes: {}, tabIndex: 0,
                setAttribute(name, value) { this.attributes[name] = value; },
                addEventListener() {}
            }));
            const win = {
                document: { title: initialTitle },
                location: { pathname, search, hash },
                history: {
                    replaced: [],
                    replaceState(state, title, url) {
                        this.replaced.push(url);
                        const [path, fragment = ''] = url.split('#');
                        const [newPath, query = ''] = path.split('?');
                        win.location.pathname = newPath;
                        win.location.search = query ? `?${query}` : '';
                        win.location.hash = fragment ? `#${fragment}` : '';
                    }
                },
                addEventListener(name, listener) { listeners[name] = listener; }
            };
            const root = { dataset: {}, querySelectorAll: () => tabs };
            const router = new ModeRouter({
                root, win, titles: { basic: 'BASIC', asm: 'ASSEMBLY' },
                onChange: change => changes.push(change)
            });
            router.start();
            return {
                router, root, win, changes, tabs,
                // The visitor follows a tab link, or edits the address.
                visit(hash) { win.location.hash = hash; listeners.hashchange(); }
            };
        }
        """
    )
    return ctx


@pytest.mark.parametrize(
    ("hash", "search", "mode", "sample"),
    [
        ("", "", "basic", None),
        ("#asm", "", "asm", None),
        ("#games=rat72", "", "games", "rat72"),
        ("#asm&z=abc", "", "asm", None),
        ("#z=abc", "", "basic", None),
        ("", "?mode=games", "games", None),
        ("#load", "?mode=games", "load", None),
        ("#nonsense", "", "basic", None),
    ],
)
def test_the_address_names_the_mode_and_program(
    router_context, hash, search, mode, sample
):
    found = eval_json(
        router_context,
        f"parseLocation({{ hash: {json.dumps(hash)}, search: {json.dumps(search)} }})",
    )
    assert (found["mode"], found["sample"]) == (mode, sample)


def test_a_fragment_keeps_its_shared_program_when_the_mode_changes(router_context):
    assert router_context.eval("fragmentFor('asm', '#basic&z=a-b_c')") == "#asm&z=a-b_c"
    assert router_context.eval("fragmentFor('load', '')") == "#load"


def test_the_old_pages_query_moves_into_the_fragment_with_its_shared_program(
    router_context,
):
    page = eval_json(
        router_context,
        """(() => {
            const page = openAt('/', '?mode=asm', '#z=shared');
            return {
                url: page.win.history.replaced[0], mode: page.root.dataset.mode,
                change: page.changes[0], title: page.win.document.title,
                selected: page.tabs.map(tab => tab.attributes['aria-selected'])
            };
        })()""",
    )
    assert page["url"] == "/#asm&z=shared"
    assert page["mode"] == "asm"
    assert page["change"] == {
        "mode": "asm",
        "sample": None,
        "changed": True,
        "initial": True,
    }
    assert page["title"] == "ASSEMBLY"
    assert page["selected"] == ["false", "true", "false", "false"]


def test_path_entry_pages_select_their_mode_without_a_fragment(router_context):
    for pathname, expected in (("/asm", "asm"), ("/games", "games")):
        page = eval_json(
            router_context,
            f"""(() => {{
                const page = openAt({json.dumps(pathname)}, '', '');
                return {{ mode: page.root.dataset.mode, replaced: page.win.history.replaced }};
            }})()""",
        )
        assert page == {"mode": expected, "replaced": []}


def test_a_plain_address_is_left_alone(router_context):
    replaced = eval_json(router_context, "openAt('/', '', '').win.history.replaced")
    assert replaced == []


def test_a_program_named_in_the_address_is_taken_once_then_dropped(router_context):
    page = eval_json(
        router_context,
        """(() => {
            const page = openAt('/', '', '');
            page.visit('#games=rockfall');
            page.visit('#games');
            return { changes: page.changes, hash: page.win.location.hash };
        })()""",
    )
    games = page["changes"][1]
    assert (games["mode"], games["sample"], games["changed"]) == (
        "games",
        "rockfall",
        True,
    )
    # Reloading after editing the game must not bring the original back.
    assert page["hash"] == "#games"
    assert page["changes"][2]["changed"] is False


def test_going_to_a_mode_follows_it_like_a_tab_link(router_context):
    hash = router_context.eval(
        """(() => {
            const page = openAt('/', '', '');
            page.router.go('load');
            return page.win.location.hash;
        })()"""
    )
    assert hash == "load"


def test_initial_load_without_mode_fragment_preserves_ssr_title(router_context):
    result = eval_json(
        router_context,
        """(() => {
            const home = openAt('/', '', '', 'SSR Homepage Title');
            const initial = home.win.document.title;
            home.visit('#asm');
            const afterSwitch = home.win.document.title;
            const explicit = openAt('/', '', '#basic', 'SSR Homepage Title');
            return { initial, afterSwitch, explicit: explicit.win.document.title };
        })()""",
    )
    assert result == {
        "initial": "SSR Homepage Title",
        "afterSwitch": "ASSEMBLY",
        "explicit": "BASIC",
    }
