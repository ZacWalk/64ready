import functools
import hmac
import json
import os
import secrets
from datetime import date
from typing import NamedTuple
from urllib.parse import urlparse

from flask import (
    Flask,
    g,
    render_template,
    redirect,
    url_for,
    abort,
    session,
    request,
    Response,
    make_response,
)
from markupsafe import Markup
from werkzeug.exceptions import HTTPException

app = Flask(__name__)

_IS_PROD = os.environ.get("GAE_ENV", "").startswith("standard")
_secret = os.environ.get("SECRET_KEY")
if not _secret:
    if _IS_PROD:
        raise RuntimeError("SECRET_KEY environment variable must be set in production")
    _secret = os.urandom(24)
app.secret_key = _secret

app.config.update(
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=_IS_PROD,
)


def csp_nonce():
    """Return a per-request CSP nonce, generating one on first use."""
    nonce = getattr(g, "csp_nonce", None)
    if nonce is None:
        nonce = secrets.token_urlsafe(16)
        g.csp_nonce = nonce
    return nonce


def _build_csp():
    """Build the Content-Security-Policy header for the current response."""
    nonce = getattr(g, "csp_nonce", None)
    script_src = ["'self'"]
    if nonce:
        script_src.append(f"'nonce-{nonce}'")
    if request.endpoint in {"hardware", "sid"}:
        # hardware.html and sid.html load Three.js via a nonced import map.
        script_src.append("https://unpkg.com")
    if request.endpoint == "sid":
        # sid-player.js registers its AudioWorklet processor from a Blob URL.
        script_src.append("blob:")

    style_src = ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com"]
    connect_src = ["'self'"]
    frame_src = ["'none'"]

    if GOOGLE_CLIENT_ID:
        script_src.append("https://accounts.google.com/gsi/client")
        style_src.append("https://accounts.google.com/gsi/style")
        connect_src.append("https://accounts.google.com")
        frame_src = ["https://accounts.google.com"]

    directives = [
        "default-src 'self'",
        f"script-src {' '.join(script_src)}",
        f"style-src {' '.join(style_src)}",
        "font-src 'self' https://fonts.gstatic.com",
        "img-src 'self' data:",
        f"connect-src {' '.join(connect_src)}",
        "worker-src 'self' blob:",
        f"frame-src {' '.join(frame_src)}",
        "object-src 'none'",
        "base-uri 'none'",
        "frame-ancestors 'self'",
        "form-action 'self'",
    ]
    return "; ".join(directives)


@app.after_request
def _security_headers(response):
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "SAMEORIGIN")
    response.headers.setdefault("Referrer-Policy", "strict-origin-when-cross-origin")
    response.headers.setdefault(
        "Permissions-Policy",
        "geolocation=(), microphone=(), camera=(), payment=()",
    )
    response.headers.setdefault("Content-Security-Policy", _build_csp())
    if _IS_PROD:
        response.headers.setdefault(
            "Strict-Transport-Security", "max-age=31536000; includeSubDomains"
        )
    if request.path == "/health" or request.path.startswith("/auth/"):
        response.headers.setdefault("Cache-Control", "no-store")
    elif response.status_code == 200 and response.mimetype == "text/html":
        if session.get("user_email"):
            response.headers.setdefault("Cache-Control", "private, no-store")
        else:
            response.headers.setdefault(
                "Cache-Control",
                "public, max-age=300, stale-while-revalidate=3600",
            )
    return response


# Canonical public host. All SEO URLs (canonical, OG, sitemap) are built from
# this, and any request hitting a different host (e.g. the default
# *.appspot.com URL) is 301-redirected here so search engines only see one
# domain.
CANONICAL_HOST = os.environ.get("CANONICAL_HOST", "64ready.com")
CANONICAL_SCHEME = os.environ.get("CANONICAL_SCHEME", "https")
CANONICAL_ORIGIN = f"{CANONICAL_SCHEME}://{CANONICAL_HOST}"

# Hosts that should NOT be redirected (local dev, health checks, etc.).
_LOCAL_HOSTS = {"localhost", "127.0.0.1", "0.0.0.0"}


@app.before_request
def _redirect_to_canonical_host():
    """301-redirect any non-canonical, non-local host to CANONICAL_HOST."""
    if request.path == "/health":
        return None
    host = (request.host or "").split(":")[0].lower()
    if not host or host == CANONICAL_HOST or host in _LOCAL_HOSTS:
        return None
    # Preserve path + query string.
    target = f"{CANONICAL_ORIGIN}{request.full_path if request.query_string else request.path}"
    # request.full_path always appends '?' even with no query; trim it.
    if target.endswith("?"):
        target = target[:-1]
    return redirect(target, code=301 if request.method in {"GET", "HEAD"} else 308)


def canonical_url_for(endpoint, **values):
    """Build an absolute URL on CANONICAL_HOST regardless of request host."""
    path = url_for(endpoint, **values)
    return f"{CANONICAL_ORIGIN}{path}"


def canonical_static_url(filename):
    """Absolute URL to a static asset on CANONICAL_HOST."""
    return canonical_url_for("static", filename=filename)


@app.context_processor
def inject_canonical():
    """Make canonical helpers available to all templates."""
    return {
        "CANONICAL_ORIGIN": CANONICAL_ORIGIN,
        "canonical_url_for": canonical_url_for,
        "canonical_static_url": canonical_static_url,
        "CURRENT_YEAR": date.today().year,
        "ASSET_VERSION": os.environ.get("GAE_VERSION", "dev"),
        "csp_nonce": csp_nonce,
    }


# Google OAuth2 Client ID (set in environment or app.yaml)
GOOGLE_CLIENT_ID = os.environ.get("GOOGLE_CLIENT_ID", "")


def _safe_redirect_target(target):
    """Return target if it is a same-host relative URL, else the index URL.

    Prevents open-redirect attacks via attacker-supplied `next` values.
    """
    if not target:
        return url_for("index")
    parsed = urlparse(target)
    # Reject absolute URLs (any scheme or host) and protocol-relative URLs.
    if parsed.scheme or parsed.netloc:
        return url_for("index")
    if not target.startswith("/") or target.startswith("//"):
        return url_for("index")
    return target


def _get_csrf_token():
    """Return the per-session CSRF token, creating one on demand."""
    token = session.get("csrf_token")
    if not token:
        token = secrets.token_urlsafe(32)
        session["csrf_token"] = token
    return token


def get_user_info():
    """Get the current logged-in user info from session."""
    return {
        "email": session.get("user_email"),
        "name": session.get("user_name"),
        "picture": session.get("user_picture"),
    }


@app.context_processor
def inject_user():
    """Inject user info into all templates."""
    return {
        "user": get_user_info(),
        "google_client_id": GOOGLE_CLIENT_ID,
        "csrf_token": _get_csrf_token,
    }


def __getattr__(name):
    """Lazily expose Google auth modules so cold starts skip importing them."""
    if name == "id_token":
        from google.oauth2 import id_token as _id_token

        globals()["id_token"] = _id_token
        return _id_token
    if name == "google_requests":
        from google.auth.transport import requests as _google_requests

        globals()["google_requests"] = _google_requests
        return _google_requests
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


def _tokens_match(expected, provided):
    """Compare two CSRF tokens in constant time; a missing one never matches."""
    if not expected or not provided:
        return False
    # compare_digest raises TypeError on str values that are not ASCII.
    return hmac.compare_digest(
        expected.encode("utf-8", "surrogatepass"),
        provided.encode("utf-8", "surrogatepass"),
    )


@app.route("/auth/google", methods=["POST"])
def google_auth():
    """Handle Google Sign-In callback."""
    csrf_cookie = request.cookies.get("g_csrf_token")
    csrf_body = request.form.get("g_csrf_token")
    if not _tokens_match(csrf_cookie, csrf_body):
        abort(400, "Google sign-in CSRF check failed. Try signing in again.")

    token = request.form.get("credential")
    if not token:
        abort(400, "Google sign-in sent no credential. Try signing in again.")

    token_module = globals().get("id_token")
    if token_module is None:
        from google.oauth2 import id_token as token_module

        globals()["id_token"] = token_module
    requests_module = globals().get("google_requests")
    if requests_module is None:
        from google.auth.transport import requests as requests_module

        globals()["google_requests"] = requests_module

    try:
        idinfo = token_module.verify_oauth2_token(
            token, requests_module.Request(), GOOGLE_CLIENT_ID
        )

        # Wipe any pre-login state (e.g. CSRF token of an unauth'd visitor)
        # before stamping the verified identity onto the session.
        session.clear()
        session["csrf_token"] = secrets.token_urlsafe(32)
        session["user_email"] = idinfo.get("email")
        session["user_name"] = idinfo.get("name")
        # Only trust an https:// picture URL. Refuse javascript:/data:/etc.
        picture = idinfo.get("picture") or ""
        if isinstance(picture, str) and urlparse(picture).scheme == "https":
            session["user_picture"] = picture

        return redirect(_safe_redirect_target(request.form.get("next")))
    except Exception as e:
        # verify_oauth2_token can raise ValueError or google.auth exceptions.
        # Log details server-side; never echo them back to the client.
        app.logger.warning("Google token verification failed: %s", e)
        abort(401, "Google sign-in could not be verified. Try signing in again.")


@app.route("/auth/logout", methods=["POST"])
def logout():
    """Log out the current user."""
    expected = session.get("csrf_token")
    provided = request.form.get("csrf_token")
    if not _tokens_match(expected, provided):
        abort(400, "Invalid logout request. Reload the page and try again.")
    session.clear()
    return redirect(url_for("index"))


# ---------------------------------------------------------------------------
# Site structure
# ---------------------------------------------------------------------------


class Page(NamedTuple):
    """A public page: its nav entry and its sitemap metadata."""

    endpoint: str
    label: str  # Nav label
    blurb: str  # One-line "what is this page for", shown as a nav tooltip
    changefreq: str
    priority: str


# Single source of truth for the public site. Adding a page here wires up both
# the nav and the sitemap.
SITE_PAGES = [
    Page(
        "index",
        "Emulator",
        "A Commodore 64 in your browser: BASIC, assembly, games and your own disks",
        "monthly",
        "1.0",
    ),
    Page(
        "hardware",
        "Hardware",
        "Watch the chips talk over the address and data buses",
        "monthly",
        "0.9",
    ),
    Page(
        "memmap",
        "Memory",
        "See how banking maps ROM, RAM and I/O into 64 KB",
        "monthly",
        "0.9",
    ),
    Page(
        "sid", "SID", "Play SID tunes and watch the sound chip work", "monthly", "0.9"
    ),
    Page("about", "About", "What this site is and who made it", "yearly", "0.5"),
]


@app.context_processor
def inject_nav():
    """Expose the nav as (path, label, blurb) triples for base.html."""
    return {
        "NAV_ITEMS": [
            (url_for(page.endpoint), page.label, page.blurb) for page in SITE_PAGES
        ]
    }


# The emulator page's modes. The address names one in its fragment (#asm);
# the server only sees ?mode=, which the old pages redirect to.
EMULATOR_MODES = ("basic", "asm", "games", "load")

# Each mode with a library reads it from static/<folder>/index.json. The
# python3 runtime lets the app read static files too (gcloud rejects
# application_readable), so the page can list them without a fetch.
LIBRARY_FOLDERS = {"basic": "basic", "asm": "assembly", "games": "games"}


@functools.lru_cache(maxsize=None)
def _load_library(folder):
    """The examples listed in static/<folder>/index.json, in their order."""
    index = os.path.join(app.static_folder, folder, "index.json")
    with open(index, encoding="utf-8") as f:
        return tuple(json.load(f)["examples"])


def _by_category(examples):
    """(category, examples) pairs in the order each category first appears."""
    groups = {}
    for example in examples:
        groups.setdefault(example["category"], []).append(example)
    return tuple((category, tuple(items)) for category, items in groups.items())


@functools.lru_cache(maxsize=None)
def _grouped_library(folder):
    """Memoized category groupings for static/<folder>/index.json."""
    return _by_category(_load_library(folder))


@functools.lru_cache(maxsize=1)
def _emulator_library_bundle():
    """Memoized libraries, category groups, and pre-serialized JSON for emulator.html."""
    libraries = {
        name: _load_library(folder) for name, folder in LIBRARY_FOLDERS.items()
    }
    grouped = {
        name: _grouped_library(folder) for name, folder in LIBRARY_FOLDERS.items()
    }
    raw_json = (
        json.dumps(libraries)
        .replace("<", "\\u003c")
        .replace(">", "\\u003e")
        .replace("&", "\\u0026")
        .replace("'", "\\u0027")
    )
    return libraries, grouped, Markup(raw_json)


@functools.lru_cache(maxsize=1)
def _load_emulator_boot_js():
    """Read the tiny first-paint bootstrap script once for nonced inlining."""
    boot_path = os.path.join(app.static_folder, "js", "lab", "emulator-boot.js")
    with open(boot_path, encoding="utf-8") as f:
        return Markup(f.read().strip())


# Additional crawlable entry points included in sitemap.xml (not repeated in
# the main nav, where Emulator opens all four modes in one page).
SITEMAP_EXTRA_PAGES = [
    Page(
        "asm",
        "Assembly",
        "Write, assemble and step 6502 code on a C64",
        "monthly",
        "0.9",
    ),
    Page(
        "games",
        "Games",
        "Play C64 games in 6502 assembly and edit their source",
        "monthly",
        "0.9",
    ),
]

# Per-mode metadata when the emulator is opened at /, /asm or /games.
EMULATOR_PAGE_META = {
    "basic": {
        "title": "Commodore 64 Emulator Online: BASIC, 6502, Games & Disks | 64Ready",
        "description": (
            "A Commodore 64 in your browser. Write BASIC, assemble and single-step "
            "6502 code, play C64 games and change their source, or load your own disks "
            "and cartridges."
        ),
        "heading": "Commodore 64 Emulator Online",
    },
    "asm": {
        "title": "6502 Assembler & Debugger · Commodore 64 Emulator Online | 64Ready",
        "description": (
            "Write, assemble and single-step 6502 machine code in a browser-based "
            "Commodore 64 emulator with live CPU registers, flags and memory inspection."
        ),
        "heading": "Commodore 64 6502 Assembler and Debugger",
    },
    "games": {
        "title": "C64 Games with Source · Commodore 64 Emulator Online | 64Ready",
        "description": (
            "Play Commodore 64 games in your browser, read their 6502 assembly source, "
            "change the code and re-assemble on a live emulated C64."
        ),
        "heading": "Commodore 64 Games Online with 6502 Source",
    },
}


def _render_emulator(mode, *, meta_key=None):
    if mode not in EMULATOR_MODES:
        mode = "basic"
    libraries, grouped, libraries_json = _emulator_library_bundle()
    page_kind = meta_key or (mode if mode in EMULATOR_PAGE_META else "basic")
    meta = EMULATOR_PAGE_META.get(page_kind, EMULATOR_PAGE_META["basic"])
    return render_template(
        "emulator.html",
        initial_mode=mode,
        page_kind=page_kind,
        page_title=meta["title"],
        page_description=meta["description"],
        page_heading=meta["heading"],
        libraries=libraries,
        libraries_json=libraries_json,
        grouped=grouped,
        emulator_boot_js=_load_emulator_boot_js(),
    )


@app.route("/")
def index():
    """Render the emulator: BASIC, assembly, games and loading in one page."""
    return _render_emulator(request.args.get("mode", "basic"), meta_key="basic")


@app.route("/asm")
def asm():
    """Render the emulator opened in ASSEMBLY mode as a crawlable entry page."""
    return _render_emulator("asm", meta_key="asm")


@app.route("/games")
def games():
    """Render the emulator opened in GAMES mode as a crawlable entry page."""
    return _render_emulator("games", meta_key="games")


@app.route("/hardware")
def hardware():
    """Render the C64 hardware diagram page."""
    return render_template("hardware.html")


@app.route("/memmap")
def memmap():
    """Render the C64 memory map page."""
    return render_template("memmap.html")


@app.route("/sid")
def sid():
    """Render the SID chip information page."""
    return render_template("sid.html")


@app.route("/about")
def about():
    """Render the about page."""
    return render_template("about.html")


# ---------------------------------------------------------------------------
# Error pages
# ---------------------------------------------------------------------------


def _c64_screen(error):
    """The error as a C64 would print it, shown on the error page's screen."""
    if error.code == 404:
        # The missing page as a file name: a C64 one is at most 16 characters.
        name = request.path.lstrip("/").upper()[:16]
        lines = [
            f'LOAD"{name}",8',
            "",
            f"SEARCHING FOR {name}",
            "?FILE NOT FOUND  ERROR",
        ]
    else:
        # BASIC's own spacing: two spaces before ERROR.
        lines = [f"?{error.name.upper().removesuffix(' ERROR')}  ERROR"]
    return "\n".join(lines + ["READY.", ""])


@app.errorhandler(HTTPException)
def http_error(error):
    """Render an HTTP error (a 404, a 405, a 500 in production) in the site's layout."""
    page = render_template(
        "error.html",
        error=error,
        title="Page not found" if error.code == 404 else error.name.capitalize(),
        screen=_c64_screen(error),
    )
    response = make_response(page, error.code)
    # Keep the headers the error carries, such as Allow on a 405.
    for key, value in error.get_headers():
        if key.lower() != "content-type":
            response.headers[key] = value
    return response


# ---------------------------------------------------------------------------
# SEO: robots.txt and sitemap.xml
# ---------------------------------------------------------------------------


@app.route("/health")
def health():
    """Lightweight health check endpoint."""
    response = Response("ok", status=200, mimetype="text/plain")
    response.headers["Cache-Control"] = "no-store"
    return response


@app.route("/robots.txt")
def robots_txt():
    """Serve robots.txt allowing crawl of public pages."""
    sitemap_url = canonical_url_for("sitemap_xml")
    body = (
        "User-agent: *\n"
        "Allow: /\n"
        "Disallow: /auth/\n"
        "Disallow: /health\n"
        "\n"
        f"Sitemap: {sitemap_url}\n"
    )
    response = Response(body, mimetype="text/plain")
    response.headers["Cache-Control"] = "public, max-age=3600"
    response.add_etag()
    return response.make_conditional(request)


@app.route("/sitemap.xml")
def sitemap_xml():
    """Serve a sitemap.xml listing all public pages."""
    urls = []
    for page in (*SITE_PAGES, *SITEMAP_EXTRA_PAGES):
        urls.append(
            {
                "loc": canonical_url_for(page.endpoint),
                "changefreq": page.changefreq,
                "priority": page.priority,
            }
        )
    xml = render_template("sitemap.xml", urls=urls)
    response = make_response(xml)
    response.headers["Content-Type"] = "application/xml"
    response.headers["Cache-Control"] = "public, max-age=3600"
    response.add_etag()
    return response.make_conditional(request)


if __name__ == "__main__":
    # This is used when running locally only. When deploying to Google App
    # Engine, a webserver process such as Gunicorn will serve the app. This
    # can be configured by adding an `entrypoint` to app.yaml.
    app.run(host="127.0.0.1", port=8082, debug=True)
