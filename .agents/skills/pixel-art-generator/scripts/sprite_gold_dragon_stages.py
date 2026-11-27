"""
Queue 17 / Phase 3 Unified Dragon Sprite Generator:
Golden Dragon Stages 2, 3 & 4 — Anatomically Consistent 3D-Projected Rig Across All
8-Way Orientations (5 dirs + mirror), 4-Frame Ground Walk/Idle, 4-Frame Aerial Soaring,
4-Frame Claw-Carry Flight, Wing-Gust (3f), Flame Roar (3f), Claw Grab Swoop (2f),
Eat (2f), and Stage 2 Guard Tackle Pounce (2f).

Canonical Lore Rule: Preserves obsidian-black (`O0`-`O3`) and luminous royal-gold
(`Y0`-`Y3`) filigree across all stages, with consistent per-stage canvas sizes:
  - Stage 2 Fledgling: `44x38`
  - Stage 3 Saddled Young Drake: `60x52`
  - Stage 4 Awakened Sovereign Wyrm: `76x64`
"""

import math
import os
from pixel_art_lib import PixelCanvas


STAGE_SPECS = {
    2: {"w": 44, "h": 38, "scale": 1.00, "saddle": False, "crown_spikes": False},
    3: {"w": 60, "h": 52, "scale": 1.36, "saddle": True, "crown_spikes": False},
    4: {"w": 76, "h": 64, "scale": 1.72, "saddle": True, "crown_spikes": True},
}


def _save(c: PixelCanvas, sprites_dir: str, fname: str) -> None:
    c.save_png(os.path.join(sprites_dir, fname))


def _fill_wing_poly(
    c: PixelCanvas,
    sh: tuple,
    elb: tuple,
    wri: tuple,
    tips: list,
    gold_spars: bool = True,
    rib_gold: bool = True,
) -> None:
    """Draw a sculpted scalloped obsidian wing with royal-gold leading spar & wrist talon."""
    segs = [(sh, wri, tips[-1])]
    for i in range(len(tips) - 1):
        segs.append((wri, tips[i], tips[i + 1]))
    cw, ch = c.w, c.h
    for p0, p1, p2 in segs:
        minx = max(0, int(min(p0[0], p1[0], p2[0])))
        maxx = min(cw - 1, int(max(p0[0], p1[0], p2[0])))
        miny = max(0, int(min(p0[1], p1[1], p2[1])))
        maxy = min(ch - 1, int(max(p0[1], p1[1], p2[1])))
        denom = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
        if abs(denom) < 1e-5:
            continue
        for py in range(miny, maxy + 1):
            for px in range(minx, maxx + 1):
                a = ((p1[1] - p2[1]) * (px - p2[0]) + (p2[0] - p1[0]) * (py - p2[1])) / denom
                b = ((p2[1] - p0[1]) * (px - p2[0]) + (p0[0] - p2[0]) * (py - p2[1])) / denom
                d = 1.0 - a - b
                if a >= -0.02 and b >= -0.02 and d >= -0.02:
                    if p0 == wri and a < 0.22 and abs(b - d) < 0.34:
                        scallop = 0.28 * (1.0 - abs(b - d) * 2.8)
                        if a + scallop < 0.19:
                            continue
                    if a > 0.64:
                        col = "O2"
                    elif a < 0.14:
                        col = "O0"
                    elif (px + py) % 9 == 0:
                        col = "O2"
                    else:
                        col = "O1"
                    c.pset(px, py, col)

    # Finger ribs
    for ti, tip in enumerate(tips):
        src = wri if ti < len(tips) - 1 else sh
        rcol = "Y0" if (rib_gold and ti < 2) else "O3"
        c.line(int(src[0]), int(src[1]), int(tip[0]), int(tip[1]), rcol)
        c.pset(int(tip[0]), int(tip[1]), "O3")

    # Shaded leading spar + luminous royal-gold outer rim
    shx, shy = int(sh[0]), int(sh[1])
    elbx, elby = int(elb[0]), int(elb[1])
    wrx, wry = int(wri[0]), int(wri[1])
    t0x, t0y = int(tips[0][0]), int(tips[0][1])
    c.line(shx, shy + 1, elbx, elby + 1, "O0")
    c.line(elbx, elby + 1, wrx, wry + 1, "O0")
    c.line(shx, shy, elbx, elby, "Y1" if gold_spars else "O3")
    c.line(elbx, elby, wrx, wry, "Y2" if gold_spars else "O3")
    c.line(wrx, wry, t0x, t0y, "Y1" if gold_spars else "O3")
    c.pset(wrx, wry - 1, "Y3")
    c.pset(t0x, t0y, "C4")


def _draw_saddle(c: PixelCanvas, sx: float, sy: float, sc: float, view: str = "side") -> None:
    """Consistent Brotherhood emerald-and-leather saddle + brass girth buckle across all views."""
    rx = max(2.2, (3.8 if view in ("down", "up") else 4.2) * sc)
    ry = max(1.6, (2.2 if view in ("down", "up") else 2.5) * sc)
    c.ellipse(sx, sy + 1, rx + 0.7, ry + 0.5, "T0")
    c.ellipse(sx, sy, rx, ry, "T2")
    c.ellipse(sx, sy - 0.5, rx * 0.65, ry * 0.58, "E1")
    # Brass pommel & girth buckle
    c.pset(int(round(sx)), int(round(sy - ry * 0.55)), "Y2")
    c.pset(int(round(sx)), int(round(sy + ry * 0.7)), "Y2")


def _draw_tail(
    c: PixelCanvas,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    sc: float,
    wag: float = 0.0,
    segs: int = 10,
) -> None:
    """Tapered sinuous obsidian tail with royal-gold spine flecks & diamond fluke."""
    prev_x, prev_y = x0, y0
    for i in range(1, segs + 1):
        u = i / float(segs)
        px = x0 + (x1 - x0) * u
        py = y0 + (y1 - y0) * u + math.sin(u * math.pi * 1.35) * wag * u
        r = max(0.8, (2.1 - 1.3 * u) * sc)
        c.ellipse(px, py + 0.6, r, r * 0.85, "O0")
        c.ellipse(px, py, r * 0.82, r * 0.72, "O1")
        if i % 3 == 0:
            c.pset(int(round(px)), int(round(py - r * 0.4)), "Y2")
        prev_x, prev_y = px, py
    # Diamond gilded tail fluke
    fx, fy = int(round(prev_x)), int(round(prev_y))
    c.ellipse(fx, fy, 2.2 * sc, 1.3 * sc, "Y1")
    c.ellipse(fx, fy - 0.3, 1.3 * sc, 0.8 * sc, "Y3")


def _draw_dragon_head(
    c: PixelCanvas,
    hx: float,
    hy: float,
    sc: float,
    view: str,
    stage: int,
    open_jaw: float = 0.0,
    squint: bool = False,
) -> None:
    """
    Consistent sculpted horned dragon head across all 5 views (`down`, `diag_down`, `side`, `diag_up`, `up`).
    Maintains the same skull width, tapered snout, cheek-frills, swept horns & golden eyes everywhere.
    """
    crown = STAGE_SPECS[stage]["crown_spikes"]
    ix, iy = int(round(hx)), int(round(hy))

    if view == "up":
        # Back of sculpted skull & sweeping horns away from camera
        c.ellipse(hx, hy, 4.0 * sc, 3.4 * sc, "O0")
        c.ellipse(hx, hy - 0.5, 3.1 * sc, 2.5 * sc, "O1")
        c.ellipse(hx, hy - 1.2 * sc, 1.9 * sc, 1.3 * sc, "O2")
        for s in (-1, 1):
            c.line(ix + s * int(round(2.4 * sc)), iy - int(round(2.0 * sc)), ix + s * int(round(5.4 * sc)), iy - int(round(5.8 * sc)), "C3")
            c.pset(ix + s * int(round(4.0 * sc)), iy - int(round(4.0 * sc)), "Y2")
            c.line(ix + s * int(round(3.6 * sc)), iy + int(round(0.5 * sc)), ix + s * int(round(5.4 * sc)), iy + int(round(1.0 * sc)), "O3")
            if crown:
                c.line(ix + s * int(round(1.1 * sc)), iy - int(round(2.6 * sc)), ix + s * int(round(2.4 * sc)), iy - int(round(6.0 * sc)), "Y2")
                c.pset(ix + s * int(round(2.4 * sc)), iy - int(round(6.0 * sc)), "Y3")
        c.pset(ix, iy - int(round(1.6 * sc)), "Y2")
        return

    if view == "down":
        # Fierce front-facing dragon skull + foreshortened tapered snout + cheek frills
        c.ellipse(hx, hy, 4.5 * sc, 3.6 * sc, "O0")
        c.ellipse(hx, hy - 0.6, 3.6 * sc, 2.8 * sc, "O1")
        c.ellipse(hx, hy - 1.5 * sc, 2.3 * sc, 1.5 * sc, "O2")
        # Tapered downward snout bridge (fixes round cute face mismatch)
        c.ellipse(hx, hy + 2.1 * sc, 2.5 * sc, 2.2 * sc, "O0")
        c.ellipse(hx, hy + 1.9 * sc, 1.9 * sc, 1.8 * sc, "O1")
        c.line(ix, iy, ix, iy + int(round(3.4 * sc)), "O2")
        for s in (-1, 1):
            c.pset(ix + s * int(round(0.9 * sc)), iy + int(round(2.8 * sc)), "Y2")  # nostril glint
            # Cheek frills
            c.line(ix + s * int(round(3.6 * sc)), iy + int(round(0.2 * sc)), ix + s * int(round(5.8 * sc)), iy + int(round(1.2 * sc)), "O3")
            # Swept horns
            c.line(ix + s * int(round(2.6 * sc)), iy - int(round(2.4 * sc)), ix + s * int(round(5.4 * sc)), iy - int(round(6.2 * sc)), "C3")
            c.pset(ix + s * int(round(4.0 * sc)), iy - int(round(4.3 * sc)), "Y2")
            if crown:
                c.line(ix + s * int(round(1.1 * sc)), iy - int(round(3.0 * sc)), ix + s * int(round(2.2 * sc)), iy - int(round(6.4 * sc)), "Y2")
                c.pset(ix + s * int(round(2.2 * sc)), iy - int(round(6.4 * sc)), "Y3")
            # Eyes beneath brow ridge
            ex = ix + s * int(round(2.1 * sc))
            ey = iy - int(round(0.2 * sc))
            if squint:
                c.pset(ex, ey, "Y3")
            else:
                c.rect(ex - (1 if s < 0 else 0), ey, max(2, int(round(1.4 * sc))), max(2, int(round(1.2 * sc))), "Y2")
                c.pset(ex, ey, "Y3")
        c.pset(ix, iy - int(round(2.0 * sc)), "Y2")
        if open_jaw > 0.2:
            c.rect(ix - int(round(1.4 * sc)), iy + int(round(2.8 * sc)), max(3, int(round(2.8 * sc))), max(2, int(round(2.2 * sc))), "Y2")
            c.pset(ix, iy + int(round(3.4 * sc)), "Y3")
        return

    if view == "diag_up":
        # 3/4 back-right skull with profile snout peeking right & swept horns
        c.ellipse(hx, hy, 3.9 * sc, 3.2 * sc, "O0")
        c.ellipse(hx, hy - 0.5, 3.0 * sc, 2.4 * sc, "O1")
        c.rect(ix + int(round(2.0 * sc)), iy - int(round(1.0 * sc)), max(2, int(round(3.4 * sc))), max(2, int(round(2.0 * sc))), "O1")
        c.pset(ix + int(round(5.0 * sc)), iy, "Y2")
        for off in (-1, 1):
            c.line(ix - int(round(1.0 * sc)), iy - int(round(2.2 * sc)), ix - int(round(4.8 * sc)) + off, iy - int(round(5.8 * sc)), "C3")
        c.pset(ix - int(round(2.8 * sc)), iy - int(round(4.0 * sc)), "Y2")
        if crown:
            c.line(ix, iy - int(round(2.8 * sc)), ix - int(round(2.2 * sc)), iy - int(round(6.2 * sc)), "Y2")
        c.pset(ix + int(round(2.6 * sc)), iy - int(round(0.4 * sc)), "Y3")
        return

    if view == "diag_down":
        # 3/4 front-right skull with clear tapered muzzle, both eyes & swept horns
        c.ellipse(hx, hy, 4.2 * sc, 3.4 * sc, "O0")
        c.ellipse(hx, hy - 0.6, 3.3 * sc, 2.6 * sc, "O1")
        c.ellipse(hx - 0.5, hy - 1.4 * sc, 2.0 * sc, 1.3 * sc, "O2")
        # Tapered muzzle down-right
        sn_len = max(4, int(round(5.2 * sc)))
        for si in range(sn_len):
            u = si / max(1, sn_len - 1)
            sx = ix + int(round(2.2 * sc + u * sn_len * 0.85))
            sy = iy + int(round(0.6 * sc + u * 2.0 * sc))
            rh = max(1, int(round(2.0 * sc * (1.0 - u * 0.42))))
            c.line(sx, sy - rh, sx, sy + rh, "O1")
            c.pset(sx, sy - rh, "O2")
        c.pset(ix + int(round(6.2 * sc)), iy + int(round(2.0 * sc)), "Y2")
        c.line(ix - int(round(3.0 * sc)), iy + int(round(0.5 * sc)), ix - int(round(5.0 * sc)), iy + int(round(1.2 * sc)), "O3")
        # Horns
        c.line(ix - int(round(1.5 * sc)), iy - int(round(2.4 * sc)), ix - int(round(5.2 * sc)), iy - int(round(5.8 * sc)), "C3")
        c.line(ix + int(round(1.2 * sc)), iy - int(round(2.2 * sc)), ix - int(round(2.0 * sc)), iy - int(round(5.4 * sc)), "C4")
        c.pset(ix - int(round(3.2 * sc)), iy - int(round(4.0 * sc)), "Y2")
        if crown:
            c.line(ix, iy - int(round(2.8 * sc)), ix - int(round(2.2 * sc)), iy - int(round(6.4 * sc)), "Y2")
            c.pset(ix - int(round(2.2 * sc)), iy - int(round(6.4 * sc)), "Y3")
        # Eyes
        if squint:
            c.pset(ix + int(round(1.5 * sc)), iy - int(round(0.4 * sc)), "Y3")
        else:
            c.rect(ix - int(round(0.8 * sc)), iy - int(round(0.6 * sc)), max(2, int(round(1.2 * sc))), max(2, int(round(1.2 * sc))), "Y2")
            c.rect(ix + int(round(1.8 * sc)), iy - int(round(0.4 * sc)), max(2, int(round(1.3 * sc))), max(2, int(round(1.2 * sc))), "Y2")
            c.pset(ix + int(round(2.0 * sc)), iy - int(round(0.4 * sc)), "Y3")
        if open_jaw > 0.2:
            c.rect(ix + int(round(2.2 * sc)), iy + int(round(1.6 * sc)), max(3, int(round(3.8 * sc))), max(2, int(round(2.0 * sc))), "Y2")
            c.pset(ix + int(round(4.0 * sc)), iy + int(round(2.2 * sc)), "Y3")
        return

    # view == "side" (facing RIGHT cleanly for flip_h)
    c.ellipse(hx, hy, 4.0 * sc, 3.2 * sc, "O0")
    c.ellipse(hx, hy - 0.6, 3.1 * sc, 2.4 * sc, "O1")
    c.ellipse(hx - 0.5, hy - 1.3 * sc, 1.9 * sc, 1.2 * sc, "O2")
    sn_len = max(4, int(round(6.0 * sc)))
    jaw_drop = open_jaw * 2.4 * sc
    for si in range(sn_len):
        u = si / max(1, sn_len - 1)
        sx = ix + int(round(2.2 * sc + u * sn_len * 0.92))
        sy = iy - int(round(0.4 * sc + open_jaw * 0.8 * sc))
        rh = max(1, int(round(1.8 * sc * (1.0 - u * 0.42))))
        c.line(sx, sy - rh, sx, sy + rh, "O1")
        c.pset(sx, sy - rh, "O2")
    c.pset(ix + int(round(7.2 * sc)), iy - int(round(0.2 * sc + open_jaw * 0.8 * sc)), "Y2")
    if open_jaw > 0.2:
        # Glowing ember mouth & parted lower jaw
        c.rect(ix + int(round(2.2 * sc)), iy + int(round(0.2 * sc)), max(3, int(round(4.2 * sc))), max(2, int(round(2.2 * sc))), "Y2")
        c.pset(ix + int(round(4.8 * sc)), iy + int(round(0.6 * sc)), "Y3")
        c.line(ix + int(round(1.8 * sc)), iy + int(round(1.8 * sc)), ix + int(round(6.8 * sc)), iy + int(round(2.0 * sc + jaw_drop)), "O1", max(1, int(round(1.3 * sc))))
    else:
        c.line(ix + int(round(2.0 * sc)), iy + int(round(1.4 * sc)), ix + int(round(6.4 * sc)), iy + int(round(1.4 * sc)), "O0")
    c.line(ix - int(round(2.5 * sc)), iy + int(round(0.5 * sc)), ix - int(round(4.8 * sc)), iy + int(round(1.2 * sc)), "O3")
    # Swept horns
    c.line(ix - int(round(1.4 * sc)), iy - int(round(2.2 * sc)), ix - int(round(5.6 * sc)), iy - int(round(5.6 * sc)), "C3")
    c.line(ix + int(round(0.8 * sc)), iy - int(round(2.2 * sc)), ix - int(round(3.4 * sc)), iy - int(round(5.2 * sc)), "C4")
    c.pset(ix - int(round(3.6 * sc)), iy - int(round(3.8 * sc)), "Y2")
    if crown:
        c.line(ix - int(round(0.2 * sc)), iy - int(round(2.8 * sc)), ix - int(round(2.6 * sc)), iy - int(round(6.4 * sc)), "Y2")
        c.pset(ix - int(round(2.6 * sc)), iy - int(round(6.4 * sc)), "Y3")
    # Eye
    if squint:
        c.pset(ix + int(round(1.2 * sc)), iy - int(round(0.8 * sc)), "Y3")
        c.pset(ix + int(round(2.2 * sc)), iy - int(round(1.4 * sc)), "Y3")
    else:
        c.rect(ix + int(round(1.0 * sc)), iy - int(round(0.9 * sc)), max(2, int(round(1.4 * sc))), max(2, int(round(1.3 * sc))), "Y2")
        c.pset(ix + int(round(1.3 * sc)), iy - int(round(0.9 * sc)), "Y3")


def _wing_pose_params(phase_4: int, mode: str, sc: float) -> tuple:
    """Return (elb_dy, wri_dy, tip_spread_x, tip_dy, body_dy, tail_wag) for smooth 4-frame cycles."""
    if mode in ("fly", "carry"):
        # 0: High V-Upstroke | 1: Full-Span Power Downstroke | 2: Low Down-Sweep | 3: Sleek Glide Recovery
        table = [
            (-9.5, -15.5, 1.02, -10.5, -0.8, -1.6),
            (-3.2, -5.5,  1.24,  1.5,   0.0,  0.4),
            ( 2.8,  5.2,  1.06,  8.5,  -1.4,  2.0),
            (-4.2, -7.2,  1.12, -2.5,  -0.4, -0.4),
        ]
        t = table[phase_4 % 4]
        return tuple(v * sc if idx != 2 else v for idx, v in enumerate(t))
    # Ground walk/idle breathing (subtle, grounded)
    table_g = [
        (-5.5, -9.0, 0.94, -2.0,  0.0, -0.8),
        (-6.8, -10.6, 0.97, -3.2, -0.6, 0.0),
        (-5.8, -9.4, 0.95, -2.2,  0.0,  0.8),
        (-6.4, -10.2, 0.96, -2.8, -0.4, 0.2),
    ]
    t = table_g[phase_4 % 4]
    return tuple(v * sc if idx != 2 else v for idx, v in enumerate(t))


def _paint_dragon_view(stage: int, view: str, phase_4: int, mode: str) -> PixelCanvas:
    """Unified 3D-projected dragon renderer for ground walk (`ground`), soaring (`fly`), and claw-carry (`carry`)."""
    spec = STAGE_SPECS[stage]
    w, h, sc = spec["w"], spec["h"], spec["scale"]
    has_saddle = spec["saddle"]
    c = PixelCanvas(w, h)

    cx = w * 0.50
    cy = h * (0.58 if mode == "ground" else 0.52)
    elb_dy, wri_dy, spread_m, tip_dy, body_dy, tail_wag = _wing_pose_params(phase_4, mode, sc)
    cy += body_dy

    if mode == "ground":
        c.ellipse(cx, h - 3.0 * sc, 9.0 * sc, 2.4 * sc, (12, 14, 18, 88))

    stride_wave = (0.0, 1.8, 0.0, -1.8)[phase_4 % 4] * sc
    claw_col = "Y3" if stage >= 4 else "C4"

    def _wing_pair_sym(sh_x_off: float, sh_y_off: float) -> None:
        for s in (-1, 1):
            sh = (cx + s * sh_x_off, cy + sh_y_off)
            elb = (cx + s * 8.0 * sc * spread_m, cy + elb_dy)
            wri = (cx + s * 12.6 * sc * spread_m, cy + wri_dy)
            tips = [
                (max(1, min(w - 2, cx + s * 17.8 * sc * spread_m)), cy + tip_dy - 2.0 * sc),
                (max(2, min(w - 3, cx + s * 15.0 * sc * spread_m)), cy + tip_dy + 4.8 * sc),
                (max(3, min(w - 4, cx + s * 8.6 * sc * spread_m)),  cy + max(1.0 * sc, tip_dy * 0.4 + 4.6 * sc)),
            ]
            _fill_wing_poly(c, sh, elb, wri, tips, gold_spars=True)

    if view == "down":
        if mode == "ground":
            _draw_tail(c, cx + 3.5 * sc, cy + 3.0 * sc, cx + 10.5 * sc, cy + 5.8 * sc, sc, wag=tail_wag)
        else:
            _draw_tail(c, cx + 2.8 * sc, cy + 3.2 * sc, cx + 7.2 * sc, cy + 6.2 * sc, sc, wag=tail_wag * 0.5)
        _wing_pair_sym(3.6 * sc, -2.0 * sc)
        # Torso + golden chest keel
        c.ellipse(cx, cy, 5.4 * sc, 5.2 * sc, "O0")
        c.ellipse(cx, cy - 0.8 * sc, 4.3 * sc, 4.1 * sc, "O1")
        c.ellipse(cx, cy, 2.5 * sc, 3.0 * sc, "O2")
        for gy in range(-2, 4):
            py = int(round(cy + gy * 1.1 * sc))
            c.line(int(round(cx - 1.4 * sc)), py, int(round(cx + 1.4 * sc)), py, "Y3" if gy % 2 == 0 else "Y1")
        # Legs / Carrying Talons
        for s in (-1, 1):
            lx = int(round(cx + s * 3.6 * sc))
            if mode == "carry":
                ly = int(round(cy + 4.2 * sc))
                c.line(lx, ly - 1, lx - s * int(round(0.8 * sc)), ly + int(round(4.8 * sc)), "O2", max(2, int(round(1.6 * sc))))
                for cxo in (-1, 0, 1):
                    c.pset(lx - s * int(round(0.8 * sc)) + cxo, ly + int(round(5.4 * sc)), claw_col)
            elif mode == "fly":
                ly = int(round(cy + 4.0 * sc))
                c.rect(lx - 1, ly, max(2, int(round(2.0 * sc))), max(2, int(round(2.2 * sc))), "O2")
                c.pset(lx, ly + max(2, int(round(2.2 * sc))), claw_col)
            else:
                l_off = stride_wave if s < 0 else -stride_wave
                ly = int(round(cy + 4.4 * sc + l_off * 0.5))
                c.rect(lx - 1, ly, max(2, int(round(2.2 * sc))), max(2, int(round(3.2 * sc))), "O2")
                c.pset(lx, ly + max(2, int(round(3.2 * sc))), "C4")
        if has_saddle:
            _draw_saddle(c, cx, cy - 4.2 * sc, sc * 0.72, "down")
        _draw_dragon_head(c, cx, cy - 7.4 * sc, sc, "down", stage)

    elif view == "up":
        _wing_pair_sym(3.8 * sc, -1.8 * sc)
        c.ellipse(cx, cy - 0.8 * sc, 5.0 * sc, 5.4 * sc, "O0")
        c.ellipse(cx, cy - 0.8 * sc, 3.9 * sc, 4.3 * sc, "O1")
        if has_saddle:
            _draw_saddle(c, cx, cy - 2.0 * sc, sc * 0.78, "up")
        for sy in range(-4, 5):
            c.pset(int(round(cx)), int(round(cy + sy * 1.0 * sc)), "Y3" if sy % 2 == 0 else "Y1")
        for s in (-1, 1):
            lx = int(round(cx + s * 3.4 * sc))
            if mode == "carry":
                ly = int(round(cy + 4.0 * sc))
                c.line(lx, ly, lx, ly + int(round(4.6 * sc)), "O2", max(2, int(round(1.5 * sc))))
                c.pset(lx, ly + int(round(5.0 * sc)), claw_col)
            elif mode == "ground":
                l_off = stride_wave if s < 0 else -stride_wave
                ly = int(round(cy + 4.2 * sc + l_off * 0.5))
                c.rect(lx - 1, ly, max(2, int(round(2.0 * sc))), max(2, int(round(2.8 * sc))), "O1")
        _draw_tail(c, cx, cy + 4.0 * sc, cx + tail_wag * 1.4, cy + (10.5 if mode == "ground" else 9.0) * sc, sc, wag=tail_wag)
        _draw_dragon_head(c, cx, cy - 7.4 * sc, sc, "up", stage)

    elif view == "side":
        # Facing RIGHT cleanly (`flip_h` mirrors left)
        cx_s = cx - 1.2 * sc
        # Far wing silhouette behind neck/back when flying — arched upward/forward for grand 3/4 wingspan
        if mode in ("fly", "carry"):
            far_lift = (-4.5, -1.5, 2.0, -2.5)[phase_4 % 4] * sc
            _fill_wing_poly(
                c,
                (cx_s + 1.5 * sc, cy - 2.6 * sc),
                (cx_s + 0.5 * sc, cy + elb_dy - 4.2 * sc + far_lift),
                (cx_s - 2.5 * sc, cy + wri_dy - 5.2 * sc + far_lift),
                [
                    (max(2, cx_s - 12.0 * sc * spread_m), cy + tip_dy - 6.0 * sc + far_lift),
                    (max(3, cx_s - 8.5 * sc * spread_m), cy + tip_dy + 0.5 * sc + far_lift),
                    (cx_s - 2.5 * sc, cy + 0.5 * sc),
                ],
                gold_spars=True,
            )
        _draw_tail(c, cx_s - 4.2 * sc, cy + 0.8 * sc, cx_s - 15.0 * sc, cy + (1.4 * sc if mode == "ground" else -1.5 * sc) + tail_wag, sc, wag=tail_wag)
        # Near wing
        _fill_wing_poly(
            c,
            (cx_s - 0.8 * sc, cy - 2.2 * sc),
            (cx_s - 6.6 * sc, cy + elb_dy),
            (cx_s - 11.0 * sc, cy + wri_dy),
            [
                (max(1, cx_s - 17.2 * sc * spread_m), cy + tip_dy - 1.4 * sc),
                (max(2, cx_s - 14.0 * sc * spread_m), cy + tip_dy + 5.2 * sc),
                (cx_s - 6.2 * sc, cy + max(1.0 * sc, tip_dy * 0.4 + 3.4 * sc)),
            ],
            gold_spars=True,
        )
        # Legs
        if mode == "carry":
            for lx_o in (-3.2, 2.8):
                lx = int(round(cx_s + lx_o * sc))
                ly = int(round(cy + 3.4 * sc))
                c.line(lx, ly, lx + int(round(1.2 * sc)), ly + int(round(5.4 * sc)), "O2", max(2, int(round(1.7 * sc))))
                c.pset(lx + int(round(0.4 * sc)), ly + int(round(5.8 * sc)), claw_col)
                c.pset(lx + int(round(2.2 * sc)), ly + int(round(5.8 * sc)), claw_col)
        elif mode == "fly":
            for lx_o in (-3.6, 2.6):
                lx = int(round(cx_s + lx_o * sc))
                ly = int(round(cy + 3.2 * sc))
                c.line(lx, ly, lx - int(round(2.2 * sc)), ly + int(round(3.0 * sc)), "O1", max(2, int(round(1.4 * sc))))
                c.pset(lx - int(round(2.5 * sc)), ly + int(round(3.4 * sc)), claw_col)
        else:
            c.rect(int(round(cx_s - 4.8 * sc - stride_wave)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.2 * sc))), "O1")
            c.rect(int(round(cx_s + 2.8 * sc + stride_wave)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.2 * sc))), "O2")
            c.pset(int(round(cx_s - 3.8 * sc - stride_wave)), int(round(cy + 8.0 * sc)), "C4")
            c.pset(int(round(cx_s + 3.8 * sc + stride_wave)), int(round(cy + 8.0 * sc)), "C4")

        # Streamlined fuselage + gold flank seam + arched neck
        c.ellipse(cx_s, cy, 6.8 * sc, 4.4 * sc, "O0")
        c.ellipse(cx_s, cy - 0.7 * sc, 5.5 * sc, 3.5 * sc, "O1")
        c.ellipse(cx_s + 0.8 * sc, cy - 1.4 * sc, 3.6 * sc, 1.9 * sc, "O2")
        c.line(int(round(cx_s - 3.0 * sc)), int(round(cy + 1.0 * sc)), int(round(cx_s + 3.6 * sc)), int(round(cy + 1.0 * sc)), "Y1")
        c.pset(int(round(cx_s + 1.2 * sc)), int(round(cy + 0.6 * sc)), "Y3")
        if has_saddle:
            _draw_saddle(c, cx_s - 0.6 * sc, cy - 3.4 * sc, sc * 0.74, "side")
        nx = cx_s + 7.2 * sc
        ny = cy - (5.6 if mode == "ground" else 4.2) * sc
        c.line(int(round(cx_s + 3.2 * sc)), int(round(cy - 1.5 * sc)), int(round(nx)), int(round(ny)), "O1", max(3, int(round(3.0 * sc))))
        _draw_dragon_head(c, nx, ny, sc, "side", stage)

    elif view == "diag_down":
        # Facing DOWN-RIGHT cleanly (`flip_h` mirrors down-left)
        _draw_tail(c, cx - 3.2 * sc, cy + 2.2 * sc, cx - 12.2 * sc, cy - 2.0 * sc + tail_wag, sc, wag=tail_wag)
        # Left & right angled wings
        _fill_wing_poly(
            c,
            (cx - 3.2 * sc, cy - 2.2 * sc),
            (cx - 8.4 * sc, cy + elb_dy),
            (cx - 12.8 * sc, cy + wri_dy),
            [(max(1, cx - 17.0 * sc * spread_m), cy + tip_dy - 1.5 * sc), (max(2, cx - 13.6 * sc * spread_m), cy + tip_dy + 4.8 * sc), (cx - 5.4 * sc, cy + 3.2 * sc)],
            gold_spars=True,
        )
        _fill_wing_poly(
            c,
            (cx + 3.0 * sc, cy - 2.2 * sc),
            (cx + 7.4 * sc, cy + elb_dy + 0.8 * sc),
            (cx + 11.4 * sc, cy + wri_dy + 0.8 * sc),
            [(min(w - 2, cx + 16.4 * sc * spread_m), cy + tip_dy - 0.5 * sc), (min(w - 3, cx + 12.6 * sc * spread_m), cy + tip_dy + 5.0 * sc), (cx + 5.2 * sc, cy + 3.2 * sc)],
            gold_spars=True,
        )
        # Legs
        if mode == "carry":
            for lx_o in (-3.0, 2.8):
                lx = int(round(cx + lx_o * sc))
                ly = int(round(cy + 3.8 * sc))
                c.line(lx, ly, lx, ly + int(round(5.2 * sc)), "O2", max(2, int(round(1.6 * sc))))
                c.pset(lx - 1, ly + int(round(5.6 * sc)), claw_col)
                c.pset(lx + 1, ly + int(round(5.6 * sc)), claw_col)
        elif mode == "fly":
            for lx_o in (-3.2, 2.4):
                lx = int(round(cx + lx_o * sc))
                ly = int(round(cy + 3.6 * sc))
                c.line(lx, ly, lx - int(round(1.6 * sc)), ly + int(round(2.8 * sc)), "O1", max(2, int(round(1.4 * sc))))
                c.pset(lx - int(round(1.8 * sc)), ly + int(round(3.0 * sc)), claw_col)
        else:
            c.rect(int(round(cx - 4.0 * sc - stride_wave)), int(round(cy + 3.4 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(4.8 * sc))), "O1")
            c.rect(int(round(cx + 2.6 * sc + stride_wave)), int(round(cy + 3.4 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(4.8 * sc))), "O2")
            c.pset(int(round(cx - 3.0 * sc - stride_wave)), int(round(cy + 8.2 * sc)), "C4")
            c.pset(int(round(cx + 3.6 * sc + stride_wave)), int(round(cy + 8.2 * sc)), "C4")

        c.ellipse(cx, cy, 5.8 * sc, 4.6 * sc, "O0")
        c.ellipse(cx, cy - 0.8 * sc, 4.6 * sc, 3.7 * sc, "O1")
        c.line(int(round(cx - 0.5 * sc)), int(round(cy - 1.5 * sc)), int(round(cx + 2.0 * sc)), int(round(cy + 3.2 * sc)), "Y2")
        c.pset(int(round(cx + 1.0 * sc)), int(round(cy + 1.0 * sc)), "Y3")
        if has_saddle:
            _draw_saddle(c, cx - 0.8 * sc, cy - 3.4 * sc, sc * 0.72, "diag_down")
        _draw_dragon_head(c, cx + 3.6 * sc, cy - 6.4 * sc, sc, "diag_down", stage)

    else:  # diag_up (facing UP-RIGHT cleanly)
        _fill_wing_poly(
            c,
            (cx - 2.6 * sc, cy - 2.0 * sc),
            (cx - 7.8 * sc, cy + elb_dy),
            (cx - 12.2 * sc, cy + wri_dy),
            [(max(1, cx - 16.8 * sc * spread_m), cy + tip_dy - 1.5 * sc), (max(2, cx - 13.0 * sc * spread_m), cy + tip_dy + 4.8 * sc), (cx - 5.2 * sc, cy + 3.0 * sc)],
            gold_spars=True,
        )
        _fill_wing_poly(
            c,
            (cx + 2.8 * sc, cy - 2.0 * sc),
            (cx + 7.2 * sc, cy + elb_dy + 0.6 * sc),
            (cx + 11.2 * sc, cy + wri_dy + 0.6 * sc),
            [(min(w - 2, cx + 15.8 * sc * spread_m), cy + tip_dy - 0.8 * sc), (min(w - 3, cx + 12.0 * sc * spread_m), cy + tip_dy + 4.8 * sc), (cx + 5.0 * sc, cy + 3.0 * sc)],
            gold_spars=True,
        )
        if mode == "carry":
            for lx_o in (-2.8, 2.4):
                lx = int(round(cx + lx_o * sc))
                ly = int(round(cy + 3.6 * sc))
                c.line(lx, ly, lx, ly + int(round(4.8 * sc)), "O2", max(2, int(round(1.5 * sc))))
                c.pset(lx, ly + int(round(5.2 * sc)), claw_col)
        elif mode == "ground":
            c.rect(int(round(cx - 3.8 * sc - stride_wave)), int(round(cy + 3.2 * sc)), max(2, int(round(2.2 * sc))), max(3, int(round(4.6 * sc))), "O1")
            c.rect(int(round(cx + 2.2 * sc + stride_wave)), int(round(cy + 3.2 * sc)), max(2, int(round(2.2 * sc))), max(3, int(round(4.6 * sc))), "O2")
        c.ellipse(cx, cy - 0.8 * sc, 5.2 * sc, 4.8 * sc, "O0")
        c.ellipse(cx, cy - 0.8 * sc, 4.1 * sc, 3.8 * sc, "O1")
        for sy in range(-3, 4):
            c.pset(int(round(cx - 0.5 * sc)), int(round(cy + sy * sc)), "Y3" if sy % 2 == 0 else "Y1")
        if has_saddle:
            _draw_saddle(c, cx, cy - 2.8 * sc, sc * 0.72, "diag_up")
        _draw_tail(c, cx - 2.2 * sc, cy + 3.0 * sc, cx - 10.2 * sc, cy + 8.6 * sc + tail_wag, sc, wag=tail_wag)
        _draw_dragon_head(c, cx + 3.0 * sc, cy - 7.0 * sc, sc, "diag_up", stage)

    c.add_outline("DO", selective_hue=True)
    return c


def _paint_gust_action(stage: int, frame: int) -> PixelCanvas:
    """3-frame Wing-Gust across Stages 2-4: _0 reared windup, _1 forward blast clap, _2 follow-through."""
    spec = STAGE_SPECS[stage]
    w, h, sc, has_saddle = spec["w"], spec["h"], spec["scale"], spec["saddle"]
    c = PixelCanvas(w, h)
    cx, cy = w * 0.44, h * 0.60
    c.ellipse(cx, h - 3.0 * sc, 9.2 * sc, 2.4 * sc, (12, 14, 18, 86))
    _draw_tail(c, cx - 4.0 * sc, cy + 1.0 * sc, cx - 14.0 * sc, cy + (2.0 if frame == 0 else -1.5) * sc, sc, wag=1.5)

    # Braced legs (always grounded cleanly)
    c.rect(int(round(cx - 4.4 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O1")
    c.rect(int(round(cx + 2.8 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O2")
    c.pset(int(round(cx - 3.4 * sc)), int(round(cy + 8.0 * sc)), "C4")
    c.pset(int(round(cx + 3.8 * sc)), int(round(cy + 8.0 * sc)), "C4")

    if frame == 0:
        # Deep reared wing windup with bright gold energy glint
        _fill_wing_poly(c, (cx - 1.5 * sc, cy - 2.0 * sc), (cx - 8.0 * sc, cy - 11.0 * sc), (cx - 13.0 * sc, cy - 16.0 * sc),
                        [(max(1, cx - 17.5 * sc), cy - 6.0 * sc), (max(2, cx - 14.5 * sc), cy + 2.0 * sc), (cx - 6.5 * sc, cy + 3.0 * sc)])
        _fill_wing_poly(c, (cx + 1.5 * sc, cy - 2.0 * sc), (cx - 4.0 * sc, cy - 12.0 * sc), (cx - 8.5 * sc, cy - 17.5 * sc),
                        [(max(3, cx - 13.5 * sc), cy - 10.0 * sc), (cx - 11.0 * sc, cy - 2.0 * sc), (cx - 4.5 * sc, cy + 1.0 * sc)])
    elif frame == 1:
        # Explosive forward wing-clap thrust right + golden wind-blade streaks
        _fill_wing_poly(c, (cx - 1.0 * sc, cy - 1.5 * sc), (cx + 5.0 * sc, cy - 10.0 * sc), (cx + 11.0 * sc, cy - 13.5 * sc),
                        [(min(w - 2, cx + 18.0 * sc), cy - 5.0 * sc), (min(w - 3, cx + 15.5 * sc), cy + 4.5 * sc), (cx + 6.5 * sc, cy + 4.0 * sc)])
        for wy_o in (-6.5, -1.5, 3.5):
            c.line(int(round(cx + 10.0 * sc)), int(round(cy + wy_o * sc)), min(w - 2, int(round(cx + 21.0 * sc))), int(round(cy + (wy_o + 1.2) * sc)), "Y2")
            c.pset(min(w - 2, int(round(cx + 21.0 * sc))), int(round(cy + (wy_o + 1.2) * sc)), "Y3")
    else:
        # Follow-through recoil with trailing gust arcs
        _fill_wing_poly(c, (cx - 1.0 * sc, cy - 2.0 * sc), (cx - 4.0 * sc, cy - 8.5 * sc), (cx - 8.5 * sc, cy - 11.0 * sc),
                        [(max(1, cx - 15.0 * sc), cy - 2.0 * sc), (cx - 12.0 * sc, cy + 4.5 * sc), (cx - 5.0 * sc, cy + 3.0 * sc)])
        c.line(int(round(cx + 12.0 * sc)), int(round(cy - 3.0 * sc)), min(w - 2, int(round(cx + 19.0 * sc))), int(round(cy - 1.0 * sc)), "Y1")

    c.ellipse(cx, cy, 6.6 * sc, 4.4 * sc, "O0")
    c.ellipse(cx, cy - 0.7 * sc, 5.4 * sc, 3.5 * sc, "O1")
    c.line(int(round(cx - 2.8 * sc)), int(round(cy + 1.0 * sc)), int(round(cx + 3.2 * sc)), int(round(cy + 1.0 * sc)), "Y1")
    c.pset(int(round(cx + 1.0 * sc)), int(round(cy + 0.6 * sc)), "Y3")
    if has_saddle:
        _draw_saddle(c, cx - 0.6 * sc, cy - 3.4 * sc, sc * 0.74, "side")
    _draw_dragon_head(c, cx + 6.6 * sc, cy - (6.4 if frame == 0 else 4.8) * sc, sc, "side", stage, open_jaw=(1.0 if frame == 1 else 0.0))
    c.add_outline("DO", selective_hue=True)
    return c


def _paint_flame_action(stage: int, frame: int) -> PixelCanvas:
    """3-frame Flame / Napalm Roar: _0 coiled glowing inhale, _1 wide molten roar, _2 sweeping breath."""
    spec = STAGE_SPECS[stage]
    w, h, sc, has_saddle = spec["w"], spec["h"], spec["scale"], spec["saddle"]
    c = PixelCanvas(w, h)
    cx, cy = w * 0.42, h * 0.60
    c.ellipse(cx, h - 3.0 * sc, 9.2 * sc, 2.4 * sc, (12, 14, 18, 86))
    _draw_tail(c, cx - 4.0 * sc, cy + 1.0 * sc, cx - 14.5 * sc, cy - (1.0 if frame > 0 else 3.0) * sc, sc, wag=1.0)
    _fill_wing_poly(c, (cx - 1.0 * sc, cy - 2.2 * sc), (cx - 7.0 * sc, cy - 10.5 * sc), (cx - 11.5 * sc, cy - 14.5 * sc),
                    [(max(1, cx - 16.5 * sc), cy - 4.0 * sc), (max(2, cx - 13.5 * sc), cy + 3.5 * sc), (cx - 5.5 * sc, cy + 3.0 * sc)])

    c.rect(int(round(cx - 4.2 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O1")
    c.rect(int(round(cx + 3.0 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O2")
    c.ellipse(cx, cy, 6.6 * sc, 4.4 * sc, "O0")
    c.ellipse(cx, cy - 0.7 * sc, 5.4 * sc, 3.5 * sc, "O1")
    if has_saddle:
        _draw_saddle(c, cx - 0.8 * sc, cy - 3.4 * sc, sc * 0.74, "side")

    if frame == 0:
        # Coiled throat glowing gold inhale
        nx, ny = cx + 4.8 * sc, cy - 6.8 * sc
        c.ellipse(nx - 1.0 * sc, ny + 2.4 * sc, 2.4 * sc, 2.0 * sc, "Y1")
        c.pset(int(round(nx - 1.0 * sc)), int(round(ny + 2.4 * sc)), "Y3")
        _draw_dragon_head(c, nx, ny, sc, "side", stage, open_jaw=0.2)
    else:
        # Forward roaring lunge with blazing muzzle jet
        nx, ny = cx + (7.4 if frame == 1 else 8.2) * sc, cy - (4.8 if frame == 1 else 4.0) * sc
        c.line(int(round(cx + 3.0 * sc)), int(round(cy - 1.5 * sc)), int(round(nx)), int(round(ny)), "O1", max(3, int(round(3.0 * sc))))
        _draw_dragon_head(c, nx, ny, sc, "side", stage, open_jaw=1.0)
        # Molten gold & ember flame plume bursting from jaws
        fx0 = int(round(nx + 5.8 * sc))
        fy0 = int(round(ny + 0.4 * sc))
        plen = (6.5 if frame == 1 else 8.5) * sc
        c.ellipse(fx0 + plen * 0.45, fy0, plen * 0.55, 2.6 * sc, "R3")
        c.ellipse(fx0 + plen * 0.35, fy0, plen * 0.40, 1.8 * sc, "Y1")
        c.ellipse(fx0 + plen * 0.22, fy0, plen * 0.24, 1.0 * sc, "Y3")

    c.add_outline("DO", selective_hue=True)
    return c


def _paint_eat_action(stage: int, frame: int) -> PixelCanvas:
    """2-frame Eat: _0 open-jaw bite lunge, _1 happy upturned swallow with squint eye."""
    spec = STAGE_SPECS[stage]
    w, h, sc, has_saddle = spec["w"], spec["h"], spec["scale"], spec["saddle"]
    c = PixelCanvas(w, h)
    cx, cy = w * 0.44, h * 0.62
    c.ellipse(cx, h - 3.0 * sc, 9.2 * sc, 2.4 * sc, (12, 14, 18, 86))
    _draw_tail(c, cx - 4.0 * sc, cy + 0.8 * sc, cx - 13.5 * sc, cy - (2.0 if frame == 0 else 7.0) * sc, sc, wag=1.5)
    _fill_wing_poly(c, (cx - 1.0 * sc, cy - 2.2 * sc), (cx - 6.6 * sc, cy - 10.5 * sc), (cx - 11.0 * sc, cy - 14.0 * sc),
                    [(max(1, cx - 16.0 * sc), cy - 4.5 * sc), (max(2, cx - 13.0 * sc), cy + 2.5 * sc), (cx - 5.5 * sc, cy + 2.5 * sc)])
    c.rect(int(round(cx - 4.2 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O1")
    c.rect(int(round(cx + 2.8 * sc)), int(round(cy + 3.0 * sc)), max(2, int(round(2.4 * sc))), max(3, int(round(5.0 * sc))), "O2")
    c.ellipse(cx, cy, 6.6 * sc, 4.4 * sc, "O0")
    c.ellipse(cx, cy - 0.7 * sc, 5.4 * sc, 3.5 * sc, "O1")
    if has_saddle:
        _draw_saddle(c, cx - 0.6 * sc, cy - 3.4 * sc, sc * 0.74, "side")
    if frame == 0:
        _draw_dragon_head(c, cx + 7.2 * sc, cy - 4.0 * sc, sc, "side", stage, open_jaw=0.95)
    else:
        c.ellipse(cx + 5.0 * sc, cy - 4.2 * sc, 2.2 * sc, 2.0 * sc, "Y1")
        _draw_dragon_head(c, cx + 5.8 * sc, cy - 6.8 * sc, sc, "side", stage, open_jaw=0.0, squint=True)
    c.add_outline("DO", selective_hue=True)
    return c


def _paint_grab_swoop(stage: int, frame: int) -> PixelCanvas:
    """2-frame Claw Grab Swoop (Stages 3-4): _0 diving talon reach, _1 clenched pull-out."""
    spec = STAGE_SPECS[stage]
    w, h, sc, has_saddle = spec["w"], spec["h"], spec["scale"], spec["saddle"]
    c = PixelCanvas(w, h)
    cx, cy = w * 0.46, h * (0.48 if frame == 0 else 0.44)
    claw_col = "Y3" if stage >= 4 else "C4"

    _draw_tail(c, cx - 4.0 * sc, cy, cx - 14.5 * sc, cy - (4.5 if frame == 0 else 1.5) * sc, sc, wag=1.2)
    _fill_wing_poly(c, (cx - 1.0 * sc, cy - 2.2 * sc), (cx - 7.5 * sc, cy - 11.5 * sc), (cx - 12.0 * sc, cy - 15.5 * sc),
                    [(max(1, cx - 17.0 * sc), cy - 6.0 * sc), (max(2, cx - 13.5 * sc), cy + 2.5 * sc), (cx - 5.5 * sc, cy + 2.5 * sc)])

    # Prominent gripping talons thrusting downward
    reach_y = 8.4 if frame == 0 else 5.6
    for lx_o in (-2.8, 3.2):
        lx = int(round(cx + lx_o * sc))
        ly = int(round(cy + 3.2 * sc))
        c.line(lx, ly, lx + int(round(1.6 * sc)), int(round(cy + reach_y * sc)), "O2", max(2, int(round(1.9 * sc))))
        tip_y = int(round(cy + (reach_y + 1.0) * sc))
        if frame == 0:
            c.pset(lx, tip_y, claw_col)
            c.pset(lx + int(round(2.4 * sc)), tip_y, claw_col)
            c.pset(lx + int(round(3.6 * sc)), tip_y - 1, claw_col)
        else:
            c.rect(lx + int(round(0.5 * sc)), tip_y - 1, max(2, int(round(2.2 * sc))), max(2, int(round(2.0 * sc))), claw_col)

    c.ellipse(cx, cy, 6.8 * sc, 4.4 * sc, "O0")
    c.ellipse(cx, cy - 0.7 * sc, 5.5 * sc, 3.5 * sc, "O1")
    if has_saddle:
        _draw_saddle(c, cx - 0.6 * sc, cy - 3.4 * sc, sc * 0.74, "side")
    _draw_dragon_head(c, cx + 7.4 * sc, cy - (2.6 if frame == 0 else 4.6) * sc, sc, "side", stage, open_jaw=(0.5 if frame == 0 else 0.0))
    c.add_outline("DO", selective_hue=True)
    return c


def _paint_stage2_tackle(frame: int) -> PixelCanvas:
    """2-frame Stage 2 Guard Tackle Pounce (44x38): _0 coiled crouch, _1 leaping pounce."""
    spec = STAGE_SPECS[2]
    w, h, sc = spec["w"], spec["h"], spec["scale"]
    c = PixelCanvas(w, h)
    cx = w * (0.42 if frame == 0 else 0.50)
    cy = h * (0.64 if frame == 0 else 0.50)
    if frame == 0:
        c.ellipse(cx, h - 3.0 * sc, 9.0 * sc, 2.4 * sc, (12, 14, 18, 88))
    _draw_tail(c, cx - 4.0 * sc, cy + 1.0 * sc, cx - 14.0 * sc, cy + (2.0 if frame == 0 else -3.0) * sc, sc)
    _fill_wing_poly(c, (cx - 1.0 * sc, cy - 2.0 * sc), (cx - 7.0 * sc, cy - 9.5 * sc), (cx - 11.5 * sc, cy - 12.5 * sc),
                    [(max(1, cx - 16.0 * sc), cy - 3.0 * sc), (cx - 12.5 * sc, cy + 4.0 * sc), (cx - 5.0 * sc, cy + 3.0 * sc)])
    if frame == 0:
        c.rect(int(round(cx - 4.0 * sc)), int(round(cy + 2.8 * sc)), 3, 4, "O1")
        c.rect(int(round(cx + 2.8 * sc)), int(round(cy + 2.8 * sc)), 3, 4, "O2")
    else:
        c.line(int(round(cx + 3.0 * sc)), int(round(cy + 1.5 * sc)), int(round(cx + 9.5 * sc)), int(round(cy + 4.5 * sc)), "O2", 2)
        c.pset(int(round(cx + 10.0 * sc)), int(round(cy + 4.5 * sc)), "C4")
        c.line(int(round(cx - 4.0 * sc)), int(round(cy + 2.0 * sc)), int(round(cx - 8.5 * sc)), int(round(cy + 5.5 * sc)), "O1", 2)
    c.ellipse(cx, cy, 6.6 * sc, 4.2 * sc, "O0")
    c.ellipse(cx, cy - 0.6 * sc, 5.4 * sc, 3.3 * sc, "O1")
    _draw_dragon_head(c, cx + 6.8 * sc, cy - (4.2 if frame == 0 else 3.2) * sc, sc, "side", 2, open_jaw=(0.2 if frame == 0 else 0.7))
    c.add_outline("DO", selective_hue=True)
    return c


def generate_gold_dragon_stages(sprites_dir: str) -> None:
    dirs = ("down", "up", "side", "diag_down", "diag_up")

    for stage in (2, 3, 4):
        # 1. Ground 8-way (4 smooth frames per direction)
        for d in dirs:
            for f in range(4):
                _save(_paint_dragon_view(stage, d, f, "ground"), sprites_dir, f"dragon_gold_s{stage}_{d}_{f}.png")

        # 2. Actions: Gust (3f), Flame (3f), Eat (2f)
        for f in range(3):
            _save(_paint_gust_action(stage, f), sprites_dir, f"dragon_gold_s{stage}_gust_{f}.png")
            _save(_paint_flame_action(stage, f), sprites_dir, f"dragon_gold_s{stage}_flame_{f}.png")
        for f in range(2):
            _save(_paint_eat_action(stage, f), sprites_dir, f"dragon_gold_s{stage}_eat_{f}.png")

        # 3. Stage 3 & 4: 8-Way 4-Frame Aerial Flight & Claw-Carry + Grab Swoop (2f)
        if stage >= 3:
            for d in dirs:
                for f in range(4):
                    fly_c = _paint_dragon_view(stage, d, f, "fly")
                    _save(fly_c, sprites_dir, f"dragon_gold_s{stage}_fly_{d}_{f}.png")
                    _save(_paint_dragon_view(stage, d, f, "carry"), sprites_dir, f"dragon_gold_s{stage}_carry_{d}_{f}.png")
                    # Backwards-compatible aliases
                    if d == "side" and f == 0:
                        _save(fly_c, sprites_dir, f"dragon_gold_s{stage}_fly_0.png")
                    elif d == "side" and f == 2:
                        _save(fly_c, sprites_dir, f"dragon_gold_s{stage}_fly_1.png")
            for f in range(2):
                _save(_paint_grab_swoop(stage, f), sprites_dir, f"dragon_gold_s{stage}_grab_{f}.png")

    # Stage 2 Guard Tackle Pounce (2f)
    for f in range(2):
        _save(_paint_stage2_tackle(f), sprites_dir, f"dragon_gold_s2_tackle_{f}.png")
