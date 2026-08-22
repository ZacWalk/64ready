"""Generate the favicons and social (Open Graph) image from the page logo.

The logo, icons/logo.svg, is a hand-drawn vector on a transparent
background. It is rendered afresh at every size, rather than scaled down from
one large picture, and set on the brand colour:

    icons/favicon-<n>.png     square, on the brand colour
    icons/favicon.ico         16, 32 and 48 pixels
    icons/og-image.png        1200x630, the logo on a C64 screen

The tab icon matches the graphite masthead. The social image keeps the
actual blue and light-blue VIC-II screen colours.

Needs Pillow and resvg-py, which renders SVG without a browser.
"""

import io
import re
from pathlib import Path

import resvg_py
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "web" / "static" / "icons"
LOGO = OUT_DIR / "logo.svg"

BRAND_BG = (0x26, 0x27, 0x28)
C64_BLUE = (0x35, 0x28, 0x79)
C64_LIGHT_BLUE = (0x6C, 0x5E, 0xB5)

ICON_SIZES = [16, 32, 48, 180, 192, 256, 512]
ICO_SIZES = [16, 32, 48]
# Breathing room around the logo in the square icons
ICON_MARGIN = 0.06
OG_SIZE = (1200, 630)


def logo_size() -> tuple[float, float]:
    """The logo's width and height, from its viewBox."""
    view_box = re.search(r'viewBox="([^"]+)"', LOGO.read_text(encoding="utf-8"))
    _, _, width, height = (float(v) for v in view_box.group(1).split())
    return width, height


def render(width: int, height: int) -> Image.Image:
    """The logo as large as fits in width x height pixels, on transparency."""
    logo_w, logo_h = logo_size()
    scale = min(width / logo_w, height / logo_h)
    png = resvg_py.svg_to_bytes(
        svg_path=str(LOGO),
        width=max(1, round(logo_w * scale)),
        height=max(1, round(logo_h * scale)),
        skip_system_fonts=True,  # the logo is all shapes, no text
    )
    return Image.open(io.BytesIO(png)).convert("RGBA")


def centred(art: Image.Image, canvas: Image.Image, box=None) -> Image.Image:
    """The artwork centred in box, by default the whole canvas."""
    left, top, right, bottom = box or (0, 0, *canvas.size)
    out = canvas.copy()
    out.alpha_composite(
        art,
        (
            left + (right - left - art.width) // 2,
            top + (bottom - top - art.height) // 2,
        ),
    )
    return out.convert("RGB")


def save(img: Image.Image, name: str, **kwargs) -> None:
    path = OUT_DIR / name
    img.save(path, optimize=True, **kwargs)
    print(f"  wrote {path.relative_to(ROOT)}")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    width, height = logo_size()
    print(f"Logo: {LOGO.relative_to(ROOT)}, {width:g}x{height:g}")

    icons = {}
    for size in ICON_SIZES:
        inner = round(size * (1 - 2 * ICON_MARGIN))
        square = Image.new("RGBA", (size, size), BRAND_BG)
        icons[size] = centred(render(inner, inner), square)
        save(icons[size], f"favicon-{size}.png")

    # The .ico holds the same renderings as the small PNGs; Pillow takes the
    # largest as the image and the others as extra sizes.
    largest, *smaller = (icons[size] for size in sorted(ICO_SIZES, reverse=True))
    save(
        largest, "favicon.ico", sizes=[(s, s) for s in ICO_SIZES], append_images=smaller
    )

    # The C64's own screen: a light blue border round a blue picture, in the
    # proportions of its 384x272 display.
    w, h = OG_SIZE
    side, top = round(w * 32 / 384), round(h * 36 / 272)
    picture = (side, top, w - side, h - top)
    screen = Image.new("RGBA", OG_SIZE, C64_LIGHT_BLUE)
    screen.paste(C64_BLUE, picture)
    logo_height = round((picture[3] - picture[1]) * 0.9)
    save(centred(render(w, logo_height), screen, picture), "og-image.png")


if __name__ == "__main__":
    main()
