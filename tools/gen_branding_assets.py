"""Generate taskbar icon (PNG + multi-res ICO) and boot splash PNG for Wings of the Brotherhood."""

from pathlib import Path
import math
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "branding"
OUT_DIR.mkdir(parents=True, exist_ok=True)

BG_OBSIDIAN = (12, 11, 18, 255)
EMERALD_DEEP = (20, 56, 48, 255)
EMERALD_MID = (32, 86, 70, 255)
GOLD_BRIGHT = (252, 224, 126, 255)
GOLD_MID = (224, 174, 58, 255)
GOLD_DARK = (156, 102, 26, 255)
OUTLINE_DARK = (14, 10, 14, 255)
OBSIDIAN_SCALE = (26, 24, 34, 255)
CRIMSON_GEM = (176, 42, 40, 255)


def draw_wing_crest(draw: ImageDraw.ImageDraw, cx: float, cy: float, scale: float) -> None:
    """Draw the golden dragon wings + obsidian gold-veined medallion crest."""
    # Medallion outer brass ring + deep emerald inner shield
    r_outer = 104.0 * scale
    r_inner = 86.0 * scale
    draw.ellipse((cx - r_outer - 4 * scale, cy - r_outer - 4 * scale, cx + r_outer + 4 * scale, cy + r_outer + 4 * scale), fill=OUTLINE_DARK)
    draw.ellipse((cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer), fill=GOLD_MID, outline=GOLD_BRIGHT, width=max(1, int(4 * scale)))
    draw.ellipse((cx - r_inner, cy - r_inner, cx + r_inner, cy + r_inner), fill=EMERALD_DEEP, outline=GOLD_DARK, width=max(1, int(3 * scale)))
    r_ring = 72.0 * scale
    draw.ellipse((cx - r_ring, cy - r_ring, cx + r_ring, cy + r_ring), fill=EMERALD_MID, outline=(46, 116, 94, 255), width=max(1, int(2 * scale)))

    # Spread symmetrical golden dragon wings breaking cleanly past the medallion rim
    for sign in (-1.0, 1.0):
        wing_poly = [
            (cx + sign * 18 * scale, cy + 4 * scale),
            (cx + sign * 48 * scale, cy - 34 * scale),
            (cx + sign * 116 * scale, cy - 64 * scale),
            (cx + sign * 106 * scale, cy - 18 * scale),
            (cx + sign * 88 * scale, cy + 12 * scale),
            (cx + sign * 68 * scale, cy + 24 * scale),
            (cx + sign * 44 * scale, cy + 28 * scale),
            (cx + sign * 22 * scale, cy + 20 * scale),
        ]
        draw.polygon(wing_poly, fill=GOLD_MID, outline=OUTLINE_DARK)
        # Highlight upper wing spar + feather ribs
        highlight = [
            (cx + sign * 22 * scale, cy + 2 * scale),
            (cx + sign * 52 * scale, cy - 30 * scale),
            (cx + sign * 110 * scale, cy - 58 * scale),
            (cx + sign * 96 * scale, cy - 30 * scale),
            (cx + sign * 48 * scale, cy - 6 * scale),
        ]
        draw.polygon(highlight, fill=GOLD_BRIGHT)
        for rib in (0.35, 0.58, 0.80):
            rx = cx + sign * (26 + 76 * rib) * scale
            ry0 = cy + (-10 - 38 * rib) * scale
            ry1 = cy + (20 - 10 * rib) * scale
            draw.line([(rx, ry0), (rx - sign * 14 * scale, ry1)], fill=GOLD_DARK, width=max(1, int(3 * scale)))

    # Central obsidian dragon egg / crest with luminous royal-gold filigree veins
    ew = 33.0 * scale
    eh = 46.0 * scale
    egg_pts = []
    for i in range(36):
        a = (i / 36.0) * math.tau
        # Smooth continuous egg taper (narrower top, fuller base)
        taper = 0.88 - 0.14 * math.sin(a)
        egg_pts.append((cx + math.cos(a) * ew * taper, cy + math.sin(a) * eh))
    draw.polygon(egg_pts, fill=OBSIDIAN_SCALE, outline=GOLD_BRIGHT)
    draw.line([(cx, cy - eh * 0.85), (cx, cy + eh * 0.85)], fill=GOLD_MID, width=max(1, int(3 * scale)))
    draw.line([(cx - ew * 0.65, cy - eh * 0.15), (cx, cy + eh * 0.12), (cx + ew * 0.65, cy - eh * 0.15)], fill=GOLD_BRIGHT, width=max(1, int(3 * scale)))
    draw.line([(cx - ew * 0.52, cy + eh * 0.35), (cx, cy + eh * 0.15), (cx + ew * 0.52, cy + eh * 0.35)], fill=GOLD_MID, width=max(1, int(2 * scale)))

    # Central crimson-ruby diamond gem
    gr = 10.0 * scale
    gem = [(cx, cy - gr), (cx + gr * 0.82, cy), (cx, cy + gr), (cx - gr * 0.82, cy)]
    draw.polygon(gem, fill=CRIMSON_GEM, outline=GOLD_BRIGHT)

    # 8-point brass rivet studs on outer ring
    for i in range(8):
        ang = i * (math.tau / 8.0)
        sx = cx + math.cos(ang) * (r_outer - 9.0 * scale)
        sy = cy + math.sin(ang) * (r_outer - 9.0 * scale)
        sr = 3.2 * scale
        draw.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=GOLD_BRIGHT)


def generate_icon() -> Image.Image:
    size = 256
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw_wing_crest(draw, size * 0.5, size * 0.52, 1.0)
    png_path = OUT_DIR / "app_icon.png"
    ico_path = OUT_DIR / "app_icon.ico"
    img.save(png_path, format="PNG")
    img.save(
        ico_path,
        format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print(f"Wrote {png_path} and {ico_path}")
    return img


def _load_font(sz: int) -> ImageFont.ImageFont:
    for candidate in (
        "C:/Windows/Fonts/georgiab.ttf",
        "C:/Windows/Fonts/georgia.ttf",
        "C:/Windows/Fonts/timesbd.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
    ):
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, sz)
    return ImageFont.load_default()


def generate_boot_splash(icon_img: Image.Image) -> None:
    w, h = 1280, 720
    img = Image.new("RGBA", (w, h), BG_OBSIDIAN)
    draw = ImageDraw.Draw(img)

    # Soft radial golden-amber aura behind the crest (true alpha composite)
    cx, cy = w // 2, int(h * 0.43)
    glow_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    glow_px = glow_layer.load()
    max_r = 260.0
    for y in range(max(0, cy - int(max_r)), min(h, cy + int(max_r))):
        dy = y - cy
        for x in range(max(0, cx - int(max_r)), min(w, cx + int(max_r))):
            dx = x - cx
            d = math.hypot(dx, dy)
            if d < max_r:
                t = 1.0 - (d / max_r)
                a = int(48.0 * (t * t * t))
                glow_px[x, y] = (218, 166, 56, a)
    img.alpha_composite(glow_layer)
    draw = ImageDraw.Draw(img)

    # Subtle medieval filigree border matching BootLoadingOverlay.gd
    draw.rectangle((18, 18, w - 18, h - 18), outline=(140, 108, 48, 175), width=2)
    draw.rectangle((26, 26, w - 26, h - 26), outline=(88, 68, 34, 130), width=1)
    for bx, by in ((26, 26), (w - 26, 26), (26, h - 26), (w - 26, h - 26)):
        draw.rectangle((bx - 4, by - 4, bx + 4, by + 4), fill=GOLD_MID)

    # Paste centered crest
    crest_sz = 196
    crest = icon_img.resize((crest_sz, crest_sz), Image.Resampling.LANCZOS)
    img.alpha_composite(crest, (cx - crest_sz // 2, cy - crest_sz // 2))

    # Title + subtitle
    title_font = _load_font(36)
    sub_font = _load_font(15)
    title_txt = "WINGS OF THE BROTHERHOOD"
    sub_txt = "FLANDERS  ·  BRABANT  ·  THE GOLDEN PROPHECY"
    tb = draw.textbbox((0, 0), title_txt, font=title_font)
    tw = tb[2] - tb[0]
    tx = (w - tw) // 2
    ty = cy + 114
    draw.text((tx + 2, ty + 3), title_txt, font=title_font, fill=(6, 5, 10, 235))
    draw.text((tx, ty), title_txt, font=title_font, fill=GOLD_BRIGHT)

    sb = draw.textbbox((0, 0), sub_txt, font=sub_font)
    sw = sb[2] - sb[0]
    sx = (w - sw) // 2
    sy = ty + 48
    draw.text((sx, sy), sub_txt, font=sub_font, fill=(212, 206, 184, 215))

    splash_path = OUT_DIR / "boot_splash.png"
    img.convert("RGB").save(splash_path, format="PNG")
    print(f"Wrote {splash_path}")


if __name__ == "__main__":
    icon = generate_icon()
    generate_boot_splash(icon)
