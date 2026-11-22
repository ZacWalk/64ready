"""Smoke tests for the public site and its shared navigation/SEO contract."""

import json
from html import unescape
import re
from pathlib import Path
from xml.etree import ElementTree

import pytest
from flask import url_for

from web import main


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(main.app.config, "TESTING", True)
    monkeypatch.setitem(main.app.config, "SECRET_KEY", "test-only-session-key")
    return main.app.test_client()


@pytest.mark.parametrize(
    "path", ["/", "/asm", "/games", "/hardware", "/memmap", "/sid", "/about"]
)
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
        "/": "Online Commodore 64 Emulator & BASIC Lab | 64Ready",
        "/asm": "Online 6502 Assembler & C64 Debugger | 64Ready",
        "/games": "C64 Browser Games & 6502 Source Code | 64Ready",
        "/hardware": "Commodore 64 Hardware & Bus Simulator | 64Ready",
        "/memmap": "Commodore 64 Memory Map & Banking Explorer | 64Ready",
        "/sid": "Online SID Player & C64 Sound Chip Explorer | 64Ready",
        "/about": "About the C64 Emulator & Programming Lab | 64Ready",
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
        assert "Turbo8bit" not in html
        structured = re.search(
            r'<script type="application/ld\+json">\s*(.*?)\s*</script>', html, re.S
        )
        assert structured is not None
        website = json.loads(structured.group(1))
        assert website["name"] == "64Ready"
        assert website["url"] == "https://64ready.com/"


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
    assert len(urls) == len(main.SITE_PAGES)
    locations = {
        url.findtext("{http://www.sitemaps.org/schemas/sitemap/0.9}loc") for url in urls
    }
    with main.app.test_request_context():
        expected = {main.canonical_url_for(page.endpoint) for page in main.SITE_PAGES}
    assert locations == expected


def test_static_page_sitemap_does_not_invent_last_modified_dates(client):
    root = ElementTree.fromstring(client.get("/sitemap.xml").data)
    assert root.findall(".//{http://www.sitemaps.org/schemas/sitemap/0.9}lastmod") == []


def test_home_gallery_links_to_playable_games(client):
    text = client.get("/").get_data(as_text=True)
    gallery = text[
        text.index('<section class="sample-gallery"') : text.index("</section>")
    ]
    assert 'href="/games"' in gallery
    assert "C64 games in 6502 assembly" in gallery


@pytest.mark.parametrize("path", ["/", "/asm", "/games"])
def test_in_lab_navigation_stays_on_the_current_workspace(client, path):
    text = client.get(path).get_data(as_text=True)
    nav = re.search(r'<nav aria-label="In this lab">(.*?)</nav>', text, re.S)
    assert nav is not None
    targets = re.findall(r'href="#([^"]+)"', nav.group(1))
    assert len(set(targets)) == 3
    for target in targets:
        assert text.count(f'id="{target}"') == 1


def test_asset_cache_keys_match_deployed_version(client, monkeypatch):
    monkeypatch.setenv("GAE_VERSION", "indexing-test")
    text = client.get("/").get_data(as_text=True)
    assert 'href="/static/css/style.css?v=indexing-test"' in text
    games_text = client.get("/games").get_data(as_text=True)
    assert 'data-library="/static/games/index.json?v=indexing-test"' in games_text


def test_gallery_links_reuse_readable_theme_colours():
    stylesheet = (Path(main.app.static_folder) / "css" / "style.css").read_text(
        encoding="utf-8"
    )
    rule = re.search(r"\.gallery-header a\s*\{([^}]+)}", stylesheet)
    assert rule is not None
    assert "color: var(--tint-cyan)" in rule.group(1)


def test_robots_exposes_canonical_sitemap(client):
    response = client.get("/robots.txt")
    assert response.status_code == 200
    assert response.mimetype == "text/plain"
    assert f"Sitemap: {main.CANONICAL_ORIGIN}/sitemap.xml" in response.get_data(
        as_text=True
    )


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


def test_sign_in_without_credential_is_rejected(client):
    response = client.post("/auth/google")
    assert response.status_code == 400


def test_navigation_offers_only_the_current_auth_action(client, monkeypatch):
    monkeypatch.setattr(main, "GOOGLE_CLIENT_ID", "navigation-test")
    def menu_html():
        page = client.get("/about").get_data(as_text=True)
        return page.split('<nav class="main-nav"', 1)[1].split("</nav>", 1)[0]

    assert 'class="g_id_signin"' in menu_html()
    with client.session_transaction() as session:
        session["user_email"] = "reader@example.test"
    signed_in = menu_html()
    assert 'href="/auth/logout"' in signed_in
    assert 'class="g_id_signin"' not in signed_in


def test_logout_clears_session(client):
    with client.session_transaction() as session:
        session["user_email"] = "test@example.com"
    response = client.get("/auth/logout")
    assert response.status_code == 302
    assert response.headers["Location"] == "/"
    with client.session_transaction() as session:
        assert "user_email" not in session


GAMES_INDEX = Path(main.app.static_folder) / "games" / "index.json"


def test_games_page_is_the_assembly_lab_set_up_for_games(client):
    text = client.get("/games").get_data(as_text=True)
    assert 'data-library="/static/games/index.json?v=' in text
    assert 'data-joystick="2"' in text
    assert "data-reset-on-run" in text
    games = json.loads(GAMES_INDEX.read_text(encoding="utf-8"))["examples"]
    for game in games:
        assert f'data-sample="{game["id"]}"' in text
        assert f"runSample('{game['id']}')" in text
    assert "<h3>ZZ</h3>" in text
    assert re.search(r'<a href="https://zacwalk\.com/?"[^>]*>zacwalk\.com</a>', text)


def test_assembly_page_keeps_its_own_samples(client):
    text = client.get("/asm").get_data(as_text=True)
    assert '<div class="c64-page" id="asmLab">' in text
    assert "game-card" not in text
