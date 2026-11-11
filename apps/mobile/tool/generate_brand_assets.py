#!/usr/bin/env python3
"""Generate Android launcher and splash assets from the real logo.

Run from apps/mobile: python3 tool/generate_brand_assets.py

Rule: the logo is never cropped. The source is square with a solid black
background, so every canvas is filled with the same black and the logo is
contained (whole image, aspect kept) inside the canvas. Margins therefore
disappear into the background, and launcher masks only ever clip black.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]          # apps/mobile
LOGO = ROOT.parents[1] / "assets" / "logo.png"      # repo root assets/logo.png
RES = ROOT / "android" / "app" / "src" / "main" / "res"

BLACK = (0, 0, 0)
DENSITIES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}

# dp sizes
LAUNCHER_DP = 48          # legacy ic_launcher
LAUNCHER_LOGO_DP = 46     # 1dp black margin, full logo visible
ROUND_LOGO_DP = 34        # inside a 48dp circular mask
FOREGROUND_DP = 108       # adaptive icon canvas
FOREGROUND_LOGO_DP = 72   # corners of the square are black; 72dp stays inside the mask
SPLASH_LOGO_DP = 160      # pre-Android-12 launch screen
SPLASH_ICON_DP = 288      # Android 12 splash icon canvas
SPLASH_ICON_LOGO_DP = 160


def contained_on(img: Image.Image, canvas_dp: int, logo_dp: int, scale: float, opaque: bool) -> Image.Image:
    canvas_px = round(canvas_dp * scale)
    logo_px = round(logo_dp * scale)
    scaled = img.copy()
    scaled.thumbnail((logo_px, logo_px), Image.LANCZOS)
    mode = "RGB" if opaque else "RGBA"
    fill = BLACK + ((255,) if not opaque else ())
    canvas = Image.new(mode, (canvas_px, canvas_px), fill)
    canvas.paste(
        scaled,
        ((canvas_px - scaled.width) // 2, (canvas_px - scaled.height) // 2),
    )
    return canvas


def save(img: Image.Image, folder: str, name: str) -> None:
    out = RES / folder
    out.mkdir(parents=True, exist_ok=True)
    img.save(out / name, "PNG", optimize=True)
    print(f"{folder}/{name} {img.width}x{img.height}")


def main() -> None:
    logo = Image.open(LOGO).convert("RGB")
    if logo.width != logo.height:
        raise SystemExit(f"logo must be square, got {logo.size}")

    for suffix, scale in DENSITIES.items():
        save(contained_on(logo, LAUNCHER_DP, LAUNCHER_LOGO_DP, scale, True),
             f"mipmap-{suffix}", "ic_launcher.png")
        save(contained_on(logo, LAUNCHER_DP, ROUND_LOGO_DP, scale, True),
             f"mipmap-{suffix}", "ic_launcher_round.png")
        save(contained_on(logo, FOREGROUND_DP, FOREGROUND_LOGO_DP, scale, False),
             f"mipmap-{suffix}", "ic_launcher_foreground.png")
        save(contained_on(logo, SPLASH_LOGO_DP, SPLASH_LOGO_DP, scale, True),
             f"drawable-{suffix}", "splash_logo.png")
        save(contained_on(logo, SPLASH_ICON_DP, SPLASH_ICON_LOGO_DP, scale, False),
             f"drawable-{suffix}", "splash_icon.png")


if __name__ == "__main__":
    main()
