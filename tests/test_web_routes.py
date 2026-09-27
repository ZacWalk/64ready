"""Smoke tests for the public site and its shared navigation/SEO contract."""

import json
from html import unescape
from html.parser import HTMLParser
import re
from pathlib import Path
from xml.etree import ElementTree

import pytest
from flask import url_for

from tests.test_utils import (
    JS_STATIC_DIR,
    create_mini_racer_context,
    load_js_file,
    strip_es6_imports_exports,
)
from web import main


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(main.app.config, "TESTING", True)
    monkeypatch.setitem(main.app.config, "SECRET_KEY", "test-only-session-key")
    return main.app.test_client()


@pytest.mark.parametrize("path", ["/", "/hardware", "/memmap", "/sid", "/about"])
def test_public_pages_render_with_shared_navigation(client, path):
    response = client.get(path)
    assert response.status_code == 200
    assert response.mimetype == "text/html"
    text = response.get_data(as_text=True)
    assert '<nav class="main-nav" aria-label="Main">' in text
    assert 'aria-current="page"' in text
    assert f'<link rel="canonical" href="{main.CANONICAL_ORIGIN}{path}">' in text
    assert response.headers["X-Content-Type-Options"] == "nosniff"


def test_64ready_pages_have_descriptive_titles_and_consistent_metadata(client):
    titles = {
        "/": "Commodore 64 Emulator Online: BASIC, 6502, Games & Disks | 64Ready",
        "/asm": "6502 Assembler & Debugger · Commodore 64 Emulator Online | 64Ready",
        "/games": "C64 Games with Source · Commodore 64 Emulator Online | 64Ready",
        "/hardware": "Commodore 64 Hardware & Bus Simulator | 64Ready",
        "/memmap": "Commodore 64 Memory Map & Banking Explorer | 64Ready",
        "/sid": "Online SID Player & C64 Sound Chip Explorer | 64Ready",
        "/about": "About the C64 Emulator & Programming Lab | 64Ready",
    }
    expected_types = {
        "/": {"WebSite", "WebApplication"},
        "/asm": {"WebApplication"},
        "/games": {"ItemList"},
        "/hardware": {"WebApplication"},
        "/memmap": {"WebApplication"},
        "/sid": {"WebApplication"},
        "/about": {"AboutPage"},
    }
    for path, title in titles.items():
        response = client.get(path, base_url="https://64ready.com")
        assert response.status_code == 200, path
        html = response.get_data(as_text=True)
        found = re.findall(r"<title>(.*?)</title>", html, re.S)
        assert [unescape(value) for value in found] == [title], path
        assert f'rel="canonical" href="https://64ready.com{path}"' in html
        assert f'property="og:url" content="https://64ready.com{path}"' in html
        assert 'property="og:site_name" content="64Ready"' in html
        assert 'property="og:locale" content="en_GB"' in html
        assert 'property="og:image:width" content="1200"' in html
        assert 'property="og:image:height" content="630"' in html
        assert 'property="og:image:type" content="image/png"' in html
        assert 'property="og:image:alt"' in html
        assert 'name="keywords"' not in html
        assert "Turbo8bit" not in html
        structured = re.search(
            r'<script type="application/ld\+json">\s*(.*?)\s*</script>', html, re.S
        )
        assert structured is not None, path
        data = json.loads(structured.group(1))
        nodes = data["@graph"] if "@graph" in data else [data]
        assert {node["@type"] for node in nodes} == expected_types[path], path
        if path == "/":
            website = next(node for node in nodes if node["@type"] == "WebSite")
            assert website["@id"] == "https://64ready.com/#website"
            assert website["name"] == "64Ready"
            assert website["url"] == "https://64ready.com/"
            assert website["author"]["@id"] == "https://zacwalk.com/#zac"
        elif path == "/games":
            assert data["isPartOf"]["@id"] == "https://64ready.com/#website"
            items = data["itemListElement"]
            assert len(items) == len(library("games"))
            assert all(item["item"]["@type"] == "VideoGame" for item in items)
            assert all(
                item["item"]["author"]["@id"] == "https://zacwalk.com/#zac"
                for item in items
            )
        else:
            assert data["isPartOf"]["@id"] == "https://64ready.com/#website"
            assert data["author"]["@id"] == "https://zacwalk.com/#zac"


@pytest.mark.parametrize(
    "host", ["turbo8bit.com", "www.turbo8bit.com", "www.64ready.com"]
)
def test_legacy_and_www_hosts_redirect_to_64ready(client, host):
    response = client.get("/asm?example=hello%20world", base_url=f"https://{host}")
    assert response.status_code == 301
    assert (
        response.headers["Location"] == "https://64ready.com/asm?example=hello%20world"
    )


def test_old_sign_in_callback_preserves_post_when_redirecting(client, monkeypatch):
    def unexpected_verification(*args, **kwargs):
        raise AssertionError("A legacy-host redirect must not verify credentials.")

    monkeypatch.setattr(main.id_token, "verify_oauth2_token", unexpected_verification)
    response = client.post(
        "/auth/google?source=old",
        base_url="https://turbo8bit.com",
        data={"credential": "test-not-a-real-token"},
    )
    assert response.status_code == 308
    assert response.headers["Location"] == "https://64ready.com/auth/google?source=old"


def test_sitemap_matches_all_public_pages(client):
    response = client.get("/sitemap.xml")
    assert response.status_code == 200
    assert response.mimetype == "application/xml"
    root = ElementTree.fromstring(response.data)
    urls = root.findall("{http://www.sitemaps.org/schemas/sitemap/0.9}url")
    all_pages = (*main.SITE_PAGES, *main.SITEMAP_EXTRA_PAGES)
    assert len(urls) == len(all_pages)
    locations = {
        url.findtext("{http://www.sitemaps.org/schemas/sitemap/0.9}loc") for url in urls
    }
    with main.app.test_request_context():
        expected = {main.canonical_url_for(page.endpoint) for page in all_pages}
    assert locations == expected


def test_static_page_sitemap_does_not_invent_last_modified_dates(client):
    root = ElementTree.fromstring(client.get("/sitemap.xml").data)
    assert root.findall(".//{http://www.sitemaps.org/schemas/sitemap/0.9}lastmod") == []


def test_asset_cache_keys_match_deployed_version(client, monkeypatch):
    monkeypatch.setenv("GAE_VERSION", "indexing-test")
    text = client.get("/").get_data(as_text=True)
    assert 'href="/static/css/style.css?v=indexing-test"' in text
    assert 'src="/static/js/lab/emulator-page.js?v=indexing-test"' in text
    assert (
        'data-address-help="/static/js/lab/address-help.json?v=indexing-test"' in text
    )


def test_robots_exposes_canonical_sitemap(client):
    response = client.get("/robots.txt")
    assert response.status_code == 200
    assert response.mimetype == "text/plain"
    body = response.get_data(as_text=True)
    assert f"Sitemap: {main.CANONICAL_ORIGIN}/sitemap.xml" in body
    assert "Disallow: /auth/\n" in body
    assert "Disallow: /health\n" in body


@pytest.mark.parametrize(
    "base_url",
    [
        "http://localhost",
        "https://64ready.com",
        "https://turbo8bit.com",
        "https://c64ready.appspot.com",
    ],
)
def test_health_returns_ok_without_canonical_redirect(client, base_url):
    response = client.get("/health", base_url=base_url)
    assert response.status_code == 200
    assert response.mimetype == "text/plain"
    assert response.get_data(as_text=True) == "ok"


def test_health_is_excluded_from_sitemap(client):
    root = ElementTree.fromstring(client.get("/sitemap.xml").data)
    locations = [
        url.findtext("{http://www.sitemaps.org/schemas/sitemap/0.9}loc")
        for url in root.findall("{http://www.sitemaps.org/schemas/sitemap/0.9}url")
    ]
    assert not any(loc and loc.endswith("/health") for loc in locations)


def test_every_public_page_has_its_own_h1(client):
    # Pages open straight into their tool, so base.html renders each h1 visually hidden.
    with main.app.test_request_context():
        paths = [url_for(page.endpoint) for page in main.SITE_PAGES]
    headings = {}
    for path in paths:
        text = client.get(path).get_data(as_text=True)
        found = re.findall(r'<h1 class="visually-hidden">(.*?)</h1>', text, re.S)
        assert len(found) == 1 and text.count("<h1") == 1, path
        headings[path] = found[0].strip()
    assert all(headings.values()), headings
    assert len(set(headings.values())) == len(headings), headings


def test_canonical_redirect_preserves_path_and_query(client):
    response = client.get("/asm?example=hello", base_url="https://alternate.example")
    assert response.status_code == 301
    assert response.headers["Location"] == f"{main.CANONICAL_ORIGIN}/asm?example=hello"


def test_a_missing_page_is_a_404_in_the_site_layout(client):
    response = client.get("/a-very-long-page-name")
    assert response.status_code == 404
    text = unescape(response.get_data(as_text=True))
    assert '<nav class="main-nav" aria-label="Main">' in text
    assert "<title>Page not found | 64Ready</title>" in text
    # Kept out of search results, and no claim to be the canonical page.
    assert '<meta name="robots" content="noindex">' in text
    assert 'rel="canonical"' not in text
    assert 'property="og:url"' not in text
    assert "application/ld+json" not in text
    # The C64's own words, the name cut to a C64 file name's 16 characters.
    assert 'LOAD"A-VERY-LONG-PAGE",8' in text
    assert "?FILE NOT FOUND  ERROR" in text


def test_an_error_page_keeps_the_errors_own_headers(client):
    response = client.get("/auth/google")
    assert response.status_code == 405
    assert "POST" in response.headers["Allow"]
    assert "?METHOD NOT ALLOWED  ERROR" in response.get_data(as_text=True)


def test_sign_in_without_credential_is_rejected(client):
    client.set_cookie("g_csrf_token", "gis-token")
    response = client.post("/auth/google", data={"g_csrf_token": "gis-token"})
    assert response.status_code == 400


@pytest.mark.parametrize(
    ("cookie_token", "form_token"),
    [
        (None, None),
        ("gis-token", None),
        (None, "gis-token"),
        ("gis-token", "different-token"),
        ("gis-token", "gis-tokén"),
    ],
)
def test_sign_in_rejects_missing_or_mismatched_gis_csrf_token(
    client, monkeypatch, cookie_token, form_token
):
    def unexpected_verification(*args, **kwargs):
        raise AssertionError("CSRF failure must reject before verifying the ID token.")

    monkeypatch.setattr(main.id_token, "verify_oauth2_token", unexpected_verification)
    if cookie_token is not None:
        client.set_cookie("g_csrf_token", cookie_token)
    data = {"credential": "fake-jwt"}
    if form_token is not None:
        data["g_csrf_token"] = form_token
    response = client.post("/auth/google", data=data)
    assert response.status_code == 400


def test_sign_in_succeeds_with_matching_gis_csrf_and_rotates_session(
    client, monkeypatch
):
    monkeypatch.setattr(main, "GOOGLE_CLIENT_ID", "test-client-id")
    monkeypatch.setattr(
        main.id_token,
        "verify_oauth2_token",
        lambda token, req, aud: {
            "email": "coder@example.test",
            "name": "C64 Coder",
            "picture": "https://example.test/avatar.png",
        },
    )
    with client.session_transaction() as session:
        session["stale_key"] = "should-be-cleared"
    client.set_cookie("g_csrf_token", "valid-gis-csrf")
    response = client.post(
        "/auth/google",
        data={
            "g_csrf_token": "valid-gis-csrf",
            "credential": "fake-jwt",
            "next": "/hardware",
        },
    )
    assert response.status_code == 302
    assert response.headers["Location"] == "/hardware"
    with client.session_transaction() as session:
        assert "stale_key" not in session
        assert session["user_email"] == "coder@example.test"
        assert session["user_name"] == "C64 Coder"
        assert session["user_picture"] == "https://example.test/avatar.png"
        assert session.get("csrf_token")


def test_navigation_offers_only_the_current_auth_action(client, monkeypatch):
    monkeypatch.setattr(main, "GOOGLE_CLIENT_ID", "navigation-test")

    def menu_html():
        page = client.get("/about").get_data(as_text=True)
        return page.split('<nav class="main-nav"', 1)[1].split("</nav>", 1)[0]

    anon_response = client.get("/about")
    assert "Set-Cookie" not in anon_response.headers
    assert 'class="g_id_signin"' in menu_html()
    with client.session_transaction() as session:
        session["user_email"] = "reader@example.test"
    signed_in = menu_html()
    assert 'method="post"' in signed_in
    assert 'action="/auth/logout"' in signed_in
    assert 'name="csrf_token"' in signed_in
    assert 'class="g_id_signin"' not in signed_in


def test_logout_rejects_get_and_preserves_session(client):
    with client.session_transaction() as session:
        session["user_email"] = "test@example.com"
    response = client.get("/auth/logout")
    assert response.status_code == 405
    assert "POST" in response.headers["Allow"]
    with client.session_transaction() as session:
        assert session["user_email"] == "test@example.com"


@pytest.mark.parametrize(
    "form_data", [{}, {"csrf_token": "wrong-token"}, {"csrf_token": "tokén"}]
)
def test_logout_rejects_missing_or_invalid_csrf_token(client, form_data):
    with client.session_transaction() as session:
        session["user_email"] = "test@example.com"
        session["csrf_token"] = "expected-token"
    response = client.post("/auth/logout", data=form_data)
    assert response.status_code == 400
    with client.session_transaction() as session:
        assert session["user_email"] == "test@example.com"


def test_logout_clears_session_with_valid_csrf_token(client):
    with client.session_transaction() as session:
        session["user_email"] = "test@example.com"
    page = client.get("/about").get_data(as_text=True)
    match = re.search(
        r'name="csrf_token"\s+value="([^"]+)"',
        page,
    )
    assert match is not None
    response = client.post("/auth/logout", data={"csrf_token": match.group(1)})
    assert response.status_code == 302
    assert response.headers["Location"] == "/"
    with client.session_transaction() as session:
        assert "user_email" not in session
        assert "csrf_token" not in session


def _parse_csp(header_value):
    directives = {}
    for part in header_value.split(";"):
        tokens = part.strip().split()
        if tokens:
            directives[tokens[0]] = tokens[1:]
    return directives


class _ScriptAuditParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.scripts = []
        self.inline_handlers = []

    def handle_starttag(self, tag, attrs):
        attr_map = dict(attrs)
        for name in attr_map:
            if name.lower().startswith("on"):
                self.inline_handlers.append((tag, name))
        if tag == "script":
            self.scripts.append(attr_map)


@pytest.mark.parametrize(
    "path",
    ["/", "/asm", "/games", "/hardware", "/memmap", "/sid", "/about", "/missing"],
)
def test_csp_header_and_no_executable_inline_scripts(client, monkeypatch, path):
    monkeypatch.setattr(main, "GOOGLE_CLIENT_ID", "")
    response = client.get(path)
    csp_header = response.headers.get("Content-Security-Policy")
    assert csp_header is not None, path
    csp = _parse_csp(csp_header)

    assert "'self'" in csp["script-src"]
    assert "'unsafe-inline'" not in csp["script-src"]
    assert "'unsafe-eval'" not in csp["script-src"]
    assert "https://accounts.google.com/gsi/client" not in csp["script-src"]
    assert csp["object-src"] == ["'none'"]
    assert csp["base-uri"] == ["'none'"]
    assert csp["frame-ancestors"] == ["'self'"]
    assert csp["frame-src"] == ["'none'"]
    assert csp["worker-src"] == ["'self'", "blob:"]
    assert "'self'" in csp["img-src"] and "data:" in csp["img-src"]
    assert "https://fonts.gstatic.com" in csp["font-src"]
    assert "https://fonts.googleapis.com" in csp["style-src"]

    parser = _ScriptAuditParser()
    parser.feed(response.get_data(as_text=True))
    assert parser.inline_handlers == [], path
    for script in parser.scripts:
        if "src" in script:
            continue
        script_type = script.get("type", "")
        if script_type in {"application/ld+json", "application/json"}:
            continue
        nonce = script.get("nonce")
        assert nonce and f"'nonce-{nonce}'" in csp["script-src"], (path, script)
        if script_type == "importmap":
            assert "https://unpkg.com" in csp["script-src"], path
        else:
            # Only the nonced emulator first-paint bootstrap is an inline script.
            assert script_type == "" and path in {"/", "/asm", "/games"}, (
                path,
                script,
            )

    if path in {"/hardware", "/sid"}:
        assert "https://unpkg.com" in csp["script-src"], path
    else:
        assert "https://unpkg.com" not in csp["script-src"], path

    if path == "/sid":
        assert "blob:" in csp["script-src"]
    elif path == "/":
        assert "blob:" not in csp["script-src"]


@pytest.mark.parametrize("path", ["/hardware", "/sid"])
def test_import_map_comes_before_any_module_load(client, path):
    """Browsers without multiple import map support ignore a late one."""
    html = client.get(path).get_data(as_text=True)
    first_module = min(
        html.index('rel="modulepreload"'), html.index('<script type="module"')
    )
    assert html.index('type="importmap"') < first_module


def test_csp_includes_google_sign_in_origins_only_when_configured(client, monkeypatch):
    monkeypatch.setattr(main, "GOOGLE_CLIENT_ID", "test-gis-client")
    csp = _parse_csp(client.get("/").headers["Content-Security-Policy"])
    assert "https://accounts.google.com/gsi/client" in csp["script-src"]
    assert "https://accounts.google.com/gsi/style" in csp["style-src"]
    assert "https://accounts.google.com" in csp["connect-src"]
    assert "https://accounts.google.com" in csp["frame-src"]


def test_extracted_page_scripts_and_webp_motherboard_asset(client):
    hw_html = client.get("/hardware").get_data(as_text=True)
    assert "/static/js/hardware-page.js" in hw_html
    assert "C64Cmotherboard.annotated.webp" in hw_html
    assert "C64Cmotherboard.annotated.png" not in hw_html
    assert not (STATIC / "C64Cmotherboard.annotated.png").exists()
    assert (STATIC / "C64Cmotherboard.annotated.webp").exists()

    sid_html = client.get("/sid").get_data(as_text=True)
    assert "/static/js/sid-page.js" in sid_html
    assert "/static/js/sid-chip3d.js" in sid_html

    emu_html = client.get("/").get_data(as_text=True)
    assert "/static/js/lab/emulator-boot.js" not in emu_html
    assert re.search(r'<script nonce="[^"]+">.*?emulator\.dataset\.mode', emu_html, re.S)


@pytest.mark.parametrize(
    ("hash_value", "narrow", "expected_mode", "expected_monitor"),
    [
        ("", False, "basic", "basic"),
        ("#asm", False, "asm", "cpu"),
        ("#games=rat72", False, "games", "off"),
        ("#asm", True, "asm", "off"),
    ],
)
def test_emulator_boot_script_sets_initial_mode_and_monitor(
    hash_value, narrow, expected_mode, expected_monitor
):
    ctx = create_mini_racer_context()
    ctx.eval(
        f"""
        var emulator = {{ dataset: {{ mode: 'basic' }} }};
        var frame = {{ dataset: {{ monitor: 'basic' }} }};
        var location = {{ hash: {json.dumps(hash_value)} }};
        var window = {{ matchMedia: () => ({{ matches: {'true' if narrow else 'false'} }}) }};
        var document = {{
            getElementById(id) {{
                if (id === 'emulator') return emulator;
                if (id === 'screenFrame') return frame;
                return null;
            }}
        }};
        """
    )
    ctx.eval(load_js_file(JS_STATIC_DIR / "lab" / "emulator-boot.js"))
    assert ctx.eval("emulator.dataset.mode") == expected_mode
    assert ctx.eval("frame.dataset.monitor") == expected_monitor


@pytest.mark.parametrize("filename", ["hardware-page.js", "sid-chip3d.js"])
def test_extracted_3d_page_modules_compile(filename):
    ctx = create_mini_racer_context()
    ctx.eval(
        """
        var C64_CHIPS = new Proxy({}, { get: () => ({ textureOptions: {}, chipOptions: {} }) });
        var initChip3DScene = () => ({ dispose() {} });
        var renderChipToImage = () => Promise.resolve({});
        var document = { getElementById: () => null };
        var window = { addEventListener() {}, setChipImages() {} };
        """
    )
    source = strip_es6_imports_exports(load_js_file(JS_STATIC_DIR / filename))
    ctx.eval(source)


STATIC = Path(main.app.static_folder)


def library(folder):
    return json.loads((STATIC / folder / "index.json").read_text(encoding="utf-8"))[
        "examples"
    ]


def test_the_menu_has_one_emulator_page():
    assert [page.label for page in main.SITE_PAGES] == [
        "Emulator",
        "Hardware",
        "Memory",
        "SID",
        "About",
    ]


@pytest.mark.parametrize("mode", ["asm", "games"])
def test_mode_entry_pages_render_directly_with_self_canonical(client, mode):
    response = client.get(f"/{mode}", base_url="https://64ready.com")
    assert response.status_code == 200
    html = response.get_data(as_text=True)
    assert f'<div class="emulator" id="emulator" data-mode="{mode}"' in html
    assert f'<link rel="canonical" href="https://64ready.com/{mode}">' in html
    found = re.search(r"<title>(.*?)</title>", html, re.S)
    assert found is not None
    assert unescape(found.group(1)) == main.EMULATOR_PAGE_META[mode]["title"]
    assert 'aria-current="location"' in html


@pytest.mark.parametrize(
    ("query", "mode"),
    [
        ("", "basic"),
        ("?mode=games", "games"),
        ("?mode=load", "load"),
        ("?mode=x", "basic"),
    ],
)
def test_the_emulator_opens_in_the_mode_asked_for(client, query, mode):
    text = client.get(f"/{query}").get_data(as_text=True)
    assert f'<div class="emulator" id="emulator" data-mode="{mode}"' in text


def test_the_emulator_has_a_tab_for_each_mode(client):
    text = client.get("/").get_data(as_text=True)
    tabs = re.findall(r'<a role="tab" href="#(\w+)"[^>]*data-mode-tab="(\w+)"', text)
    assert tabs == [(mode, mode) for mode in main.EMULATOR_MODES]
    for mode in main.EMULATOR_MODES:
        assert text.count(f'id="mode-{mode}"') == 1


def test_the_emulator_lists_every_program_without_fetching_an_index(client):
    text = client.get("/").get_data(as_text=True)
    for example in library("basic") + library("assembly"):
        assert f'<option value="{example["id"]}">' in text
    for game in library("games"):
        assert f'data-game="{game["id"]}"' in text
    assert "Rat72" in text
    embedded = re.search(
        r'<script type="application/json" id="emulatorLibraries">(.*?)</script>',
        text,
        re.S,
    )
    assert json.loads(embedded.group(1)) == {
        "basic": library("basic"),
        "asm": library("assembly"),
        "games": library("games"),
    }


def test_games_mode_offers_downloadable_d64_disk(client):
    for path in ("/", "/games"):
        html = client.get(path).get_data(as_text=True)
        match = re.search(
            r'<a[^>]*class="games-disk-link"[^>]*href="([^"]*disks/64ready\.d64[^"]*)"[^>]*download="64ready\.d64"',
            html,
        )
        assert match is not None, path
    disk_url = match.group(1).split("?", 1)[0]
    response = client.get(disk_url)
    assert response.status_code == 200
    assert len(response.data) == 174848


def test_cache_control_and_etag_headers(client):
    for path in ("/robots.txt", "/sitemap.xml"):
        res = client.get(path)
        assert res.status_code == 200
        assert res.headers["Cache-Control"] == "public, max-age=3600"
        etag = res.headers.get("ETag")
        assert etag, path
        not_modified = client.get(path, headers={"If-None-Match": etag})
        assert not_modified.status_code == 304

    assert client.get("/health").headers["Cache-Control"] == "no-store"
    assert client.get("/auth/google").headers["Cache-Control"] == "no-store"

    anon = client.get("/")
    assert (
        anon.headers["Cache-Control"]
        == "public, max-age=300, stale-while-revalidate=3600"
    )
    with client.session_transaction() as session:
        session["user_email"] = "coder@example.test"
    signed_in = client.get("/")
    assert signed_in.headers["Cache-Control"] == "private, no-store"


def test_emulator_entry_pages_have_distinct_guides_cross_links_and_headings(client):
    about_html = client.get("/about").get_data(as_text=True)
    assert 'href="/asm"' in about_html
    assert 'href="/games"' in about_html
    assert 'href="/#asm"' not in about_html
    assert 'href="/#games"' not in about_html

    home_html = client.get("/").get_data(as_text=True)
    assert 'class="info-section-below emulator-info"' in home_html
    assert 'href="/asm"' in home_html
    assert 'href="/games"' in home_html
    # No heading level skip from <h1> to <h3> on emulator.html.
    headings = re.findall(r"<h([1-6])\b", home_html)
    assert headings[0] == "1"
    for prev, curr in zip(headings, headings[1:]):
        assert int(curr) <= int(prev) + 1, headings

    asm_html = client.get("/asm").get_data(as_text=True)
    assert "6502 assembler &amp; debugger for the Commodore 64" in asm_html
    assert 'href="/games"' in asm_html

    games_html = client.get("/games").get_data(as_text=True)
    assert "Commodore 64 games with 6502 assembly source" in games_html
    assert 'href="/asm"' in games_html
    for game in library("games"):
        assert game["title"] in games_html
        assert game["controls"] in games_html


def test_memmap_preloads_versioned_json_and_defers_script(client, monkeypatch):
    monkeypatch.setenv("GAE_VERSION", "cwv-test")
    html = client.get("/memmap").get_data(as_text=True)
    assert (
        '<link rel="preload" as="fetch" href="/static/js/memmap-data.json?v=cwv-test" crossorigin>'
        in html
    )
    assert 'data-memmap-data="/static/js/memmap-data.json?v=cwv-test"' in html
    assert '<script defer src="/static/js/memmap.js?v=cwv-test"></script>' in html
