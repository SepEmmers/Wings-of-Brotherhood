"""
8-way (5-direction + horizontal mirror) 32-color Medieval Flemish Saddle & Draft Horse sprites
plus dedicated 4-frame Walk/Trot cycles, dedicated 4-frame Sprint/Gallop cycles,
Rear-Up, Back-Kick, and 15 Seated Boy Riding poses for Wings of the Brotherhood.
All asymmetric views face RIGHT (+X) so flip_h = (view_dir.x < 0.0) aligns cleanly.
"""

import os
from pixel_art_lib import PixelCanvas


def _save(c: PixelCanvas, sprites_dir: str, fname: str) -> None:
    c.add_outline("DK", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, fname))


def _leg2(c: PixelCanvas, sx: int, sy: int, kx: int, ky: int, hx: int, hy: int, upper_col: str, fet_col: str) -> None:
    """Draw articulated 2-joint equine leg (upper thigh/arm -> bent knee/hock -> fetlock -> hoof)."""
    c.line(sx, sy, kx, ky, upper_col, 2)
    c.line(kx, ky, hx, hy - 1, fet_col, 2)
    c.rect(hx - 1, hy - 1, 2, 2, "C0")


# ============================================================================
# 1. SMOOTH 4-PHASE WALK / TROT SPRITES (`animal_horse_{dir}_{0..3}.png`)
# ============================================================================

def _draw_horse_side(frame: int) -> PixelCanvas:
    # 34x30 side walk/trot facing RIGHT (+X) with articulated knee & hock bends
    c = PixelCanvas(34, 30)
    bob = -1 if frame in (1, 3) else 0
    hy_dip = 1 if frame == 1 else (-1 if frame == 3 else 0)
    c.ellipse(17, 27, 10.5, 2.0, (14, 14, 18, 92))

    # Gentle flowing tail
    t_sw = -1 if frame in (1, 2) else 1
    c.line(8, 13 + bob, 4, 17 + bob + t_sw, "B0", 2)
    c.line(5, 16 + bob + t_sw, 3, 21 + bob + t_sw, "B1", 2)
    c.pset(3, 22 + bob + t_sw, "K")

    # Far legs (upper T0, fetlock L2)
    if frame == 0:
        _leg2(c, 10, 17 + bob, 8, 21, 7, 25, "T0", "L2")      # far hind push-off back
        _leg2(c, 21, 17 + bob, 20, 21, 20, 25, "T0", "L2")    # far fore planted
    elif frame == 1:
        _leg2(c, 10, 17 + bob, 11, 21, 10, 25, "T0", "L2")    # far hind stepping forward
        _leg2(c, 21, 17 + bob, 20, 22, 18, 25, "T0", "L2")    # far fore pushing back
    elif frame == 2:
        _leg2(c, 10, 17 + bob, 12, 21, 12, 25, "T0", "L2")    # far hind planted under hip
        _leg2(c, 21, 17 + bob, 23, 20, 25, 25, "T0", "L2")    # far fore reaching ahead
    else:  # frame == 3: far fore passing lift with bent knee
        _leg2(c, 10, 17 + bob, 9, 21, 8, 24, "T0", "L2")
        _leg2(c, 21, 17 + bob, 24, 19, 22, 22, "T0", "L2")    # bent knee lifted!

    # Muscular bay barrel + saddle + brass stirrup
    c.ellipse(15, 14 + bob, 7.6, 4.4, "T1")
    c.ellipse(15, 13 + bob, 6.2, 3.3, "T2")
    c.ellipse(10, 13 + bob, 3.6, 3.6, "T1")
    c.ellipse(10, 12 + bob, 2.5, 2.5, "T2")
    c.ellipse(20, 13 + bob, 3.8, 3.7, "T2")
    c.line(12, 11 + bob, 19, 11 + bob, "T3")

    c.rect(12, 10 + bob, 7, 4, "E1")
    c.line(12, 10 + bob, 18, 10 + bob, "E2")
    c.rect(13, 9 + bob, 5, 2, "R1")
    c.pset(13, 8 + bob, "T0")
    c.pset(18, 9 + bob, "T0")
    c.line(15, 11 + bob, 15, 15 + bob, "T0")
    c.pset(15, 16 + bob, "Y2")

    # Near legs (brighter T1/T2, white L0 feathered fetlocks)
    if frame == 0:
        _leg2(c, 9, 16 + bob, 11, 21, 10, 25, "T1", "L0")     # near hind braced
        _leg2(c, 22, 16 + bob, 24, 20, 26, 25, "T1", "L0")    # near fore reaching ahead
    elif frame == 1:
        _leg2(c, 9, 16 + bob, 7, 20, 7, 23, "T1", "L0")       # near hind lifting forward
        _leg2(c, 22, 16 + bob, 25, 19, 23, 22, "T1", "L0")    # near fore bent-knee passing lift!
    elif frame == 2:
        _leg2(c, 9, 16 + bob, 7, 21, 6, 25, "T1", "L0")       # near hind extended back
        _leg2(c, 22, 16 + bob, 21, 21, 21, 25, "T1", "L0")    # near fore planted mid
    else:  # frame == 3: near hind folding ahead, near fore pushing back
        _leg2(c, 9, 16 + bob, 11, 20, 12, 24, "T1", "L0")
        _leg2(c, 22, 16 + bob, 20, 21, 19, 25, "T1", "L0")

    # Arched neck & calm head with white blaze + subtle walking nod
    c.line(22, 12 + bob, 26, 6 + bob + hy_dip, "T2", 4)
    c.line(21, 11 + bob, 25, 5 + bob + hy_dip, "B0", 2)
    c.line(23, 12 + bob, 27, 7 + bob + hy_dip, "T3")
    c.ellipse(27, 6 + bob + hy_dip, 3.4, 2.2, "T2")
    c.line(28, 6 + bob + hy_dip, 31, 8 + bob + hy_dip, "T1", 3)
    c.line(28, 5 + bob + hy_dip, 31, 7 + bob + hy_dip, "L0")
    c.pset(31, 8 + bob + hy_dip, "T0")
    c.pset(28, 5 + bob + hy_dip, "S")
    c.pset(29, 5 + bob + hy_dip, "EW")
    c.line(25, 4 + bob + hy_dip, 24, 2 + bob + hy_dip, "T1")
    c.line(26, 4 + bob + hy_dip, 26, 2 + bob + hy_dip, "T2")
    c.line(27, 4 + bob + hy_dip, 29, 8 + bob + hy_dip, "T0")
    c.pset(30, 8 + bob + hy_dip, "Y2")
    return c


def _draw_horse_diag_down(frame: int) -> PixelCanvas:
    # 32x30 3/4 front-right smooth walk facing down-right (+X, +Y)
    c = PixelCanvas(32, 30)
    bob = -1 if frame in (1, 3) else 0
    c.ellipse(16, 27, 8.5, 2.2, (14, 14, 18, 92))
    c.line(8, 13 + bob, 4, 18 + bob + (1 if frame % 2 else 0), "B0", 2)

    # Far legs
    s_far = (0, -2, 2, -1)[frame]
    fy_far = 22 if frame == 3 else 25
    _leg2(c, 10, 16 + bob, 10 - s_far, 21, 9 - s_far, 25, "T0", "L2")
    _leg2(c, 19, 17 + bob, 20 + s_far, 20, 20 + s_far, fy_far, "T0", "L2")

    # Oblique barrel & saddle
    c.ellipse(14, 14 + bob, 6.2, 4.3, "T1")
    c.ellipse(15, 13 + bob, 5.0, 3.4, "T2")
    c.rect(12, 10 + bob, 6, 4, "E1")
    c.rect(13, 9 + bob, 4, 2, "R1")
    c.pset(15, 15 + bob, "Y2")

    # Near legs with alternating knee lift on frame 1
    nh_x = (10, 7, 7, 11)[frame]
    nf_x = (19, 18, 16, 17)[frame]
    nf_y = 22 if frame == 1 else 26
    _leg2(c, 9, 15 + bob, (nh_x + 9) // 2, 20, nh_x, 25, "T1", "L0")
    _leg2(c, 17, 17 + bob, 18 if frame == 1 else (nf_x + 17) // 2, 20 if frame == 1 else 22, nf_x, nf_y, "T2", "L0")

    # Neck & 3/4 head
    hd = 1 if frame == 1 else 0
    c.line(18, 12 + bob, 22, 7 + bob + hd, "T2", 4)
    c.line(17, 11 + bob, 20, 6 + bob + hd, "B0", 2)
    c.ellipse(23, 7 + bob + hd, 3.0, 2.4, "T2")
    c.line(24, 8 + bob + hd, 26, 11 + bob + hd, "T1", 3)
    c.line(23, 7 + bob + hd, 25, 11 + bob + hd, "L0")
    c.pset(22, 7 + bob + hd, "S")
    c.pset(25, 7 + bob + hd, "S")
    c.line(21, 5 + bob + hd, 20, 2 + bob + hd, "T2")
    c.line(24, 5 + bob + hd, 25, 2 + bob + hd, "T2")
    c.pset(25, 11 + bob + hd, "Y2")
    return c


def _draw_horse_diag_up(frame: int) -> PixelCanvas:
    # 32x30 3/4 rear-right smooth walk facing away-right (+X, -Y)
    c = PixelCanvas(32, 30)
    bob = -1 if frame in (1, 3) else 0
    c.ellipse(16, 27, 8.5, 2.2, (14, 14, 18, 92))
    s_f = (2, 0, -2, 0)[frame]
    _leg2(c, 20, 15 + bob, 21 + s_f, 20, 21 + s_f, 22 if frame == 3 else 25, "T0", "L2")

    # Neck & head peeking away-right
    c.line(19, 10 + bob, 22, 5 + bob, "T1", 4)
    c.line(18, 10 + bob, 20, 4 + bob, "B0", 2)
    c.ellipse(23, 5 + bob, 2.8, 2.2, "T2")
    c.line(24, 5 + bob, 27, 7 + bob, "T1", 2)
    c.pset(25, 4 + bob, "S")
    c.line(21, 3 + bob, 21, 1 + bob, "T2")
    c.line(24, 3 + bob, 25, 1 + bob, "T2")

    # Body from 3/4 rear
    c.ellipse(14, 13 + bob, 6.0, 4.2, "T1")
    c.ellipse(13, 12 + bob, 4.6, 3.2, "T2")
    c.rect(13, 9 + bob, 5, 4, "E1")
    c.rect(14, 9 + bob, 4, 2, "R1")

    _leg2(c, 18, 16 + bob, 19, 20, 18 - s_f, 22 if frame == 1 else 25, "T1", "L0")
    _leg2(c, 11, 16 + bob, 11 + s_f, 21, 11 + s_f, 23 if frame == 2 else 26, "T1", "L0")
    _leg2(c, 9, 15 + bob, 8 - s_f, 20, 8 - s_f, 22 if frame == 0 else 25, "T0", "L2")

    sw = -1 if frame == 1 else (1 if frame == 3 else 0)
    c.line(9, 13 + bob, 6 + sw, 19 + bob, "B0", 3)
    c.line(6 + sw, 19 + bob, 5 + sw, 23 + bob, "B1", 2)
    return c


def _draw_horse_down(frame: int) -> PixelCanvas:
    # 24x30 polished front walk facing camera (+Y)
    c = PixelCanvas(24, 30)
    bob = -1 if frame in (1, 3) else 0
    l_y = (25, 22, 25, 24)[frame]
    r_y = (25, 24, 25, 22)[frame]
    c.ellipse(12, 27, 7.2, 2.2, (14, 14, 18, 96))

    # Rear legs peeking outside flanks
    c.line(6, 17 + bob, 6, 25 if frame != 3 else 23, "T0", 2)
    c.rect(5, 24 if frame != 3 else 22, 2, 2, "C0")
    c.line(18, 17 + bob, 18, 25 if frame != 1 else 23, "T0", 2)
    c.rect(17, 24 if frame != 1 else 22, 2, 2, "C0")

    # Saddle flanks + stirrup glints
    c.rect(6, 11 + bob, 12, 4, "E1")
    c.line(6, 11 + bob, 17, 11 + bob, "E2")
    c.pset(6, 15 + bob, "Y2")
    c.pset(17, 15 + bob, "Y2")

    # Muscular chest & leather pommel
    c.ellipse(12, 16 + bob, 5.8, 4.4, "T1")
    c.ellipse(12, 15 + bob, 4.5, 3.3, "T2")
    c.line(10, 13 + bob, 14, 13 + bob, "T3")
    c.rect(9, 10 + bob, 6, 2, "R1")

    # Forelegs alternating smooth stride
    c.line(9, 18 + bob, 9, l_y - 1, "T1", 2)
    c.line(9, l_y - 3, 9, l_y, "L0", 2)
    c.rect(8, l_y, 2, 2, "C0")
    c.line(15, 18 + bob, 15, r_y - 1, "T1", 2)
    c.line(15, r_y - 3, 15, r_y, "L0", 2)
    c.rect(14, r_y, 2, 2, "C0")

    # Sculpted head lowered cleanly below saddle seat + crisp blaze + brass bridle
    head_y = 10 + bob + (1 if frame == 1 else 0)
    c.rect(8, head_y - 2, 8, 5, "B0")
    c.rect(9, head_y - 1, 6, 5, "T1")
    c.ellipse(12, head_y + 1, 3.4, 3.0, "T2")
    c.rect(10, head_y + 2, 4, 5, "T1")
    c.rect(10, head_y + 6, 4, 2, "T0")
    c.line(12, head_y, 12, head_y + 6, "L0")
    c.pset(9, head_y + 1, "S")
    c.pset(15, head_y + 1, "S")
    c.pset(9, head_y, "L0")
    c.pset(15, head_y, "L0")
    c.line(9, head_y + 2, 9, head_y + 6, "R1")
    c.line(15, head_y + 2, 15, head_y + 6, "R1")
    c.pset(9, head_y + 6, "Y2")
    c.pset(15, head_y + 6, "Y2")
    c.line(9, head_y - 2, 8, head_y - 5, "T2")
    c.line(15, head_y - 2, 16, head_y - 5, "T2")
    c.rect(11, head_y - 3, 2, 2, "B0")
    return c


def _draw_horse_up(frame: int) -> PixelCanvas:
    # 24x30 rear walk facing away (-Y)
    c = PixelCanvas(24, 30)
    bob = -1 if frame in (1, 3) else 0
    l_y = (25, 22, 25, 24)[frame]
    r_y = (25, 24, 25, 22)[frame]
    c.ellipse(12, 27, 6.5, 2.2, (14, 14, 18, 94))
    c.rect(10, 4 + bob, 4, 6, "T1")
    c.rect(11, 3 + bob, 2, 5, "B0")
    c.line(10, 4 + bob, 9, 2 + bob, "T2")
    c.line(14, 4 + bob, 15, 2 + bob, "T2")
    c.ellipse(12, 13 + bob, 5.2, 4.2, "T1")
    c.ellipse(12, 12 + bob, 4.0, 3.0, "T2")
    c.rect(8, 8 + bob, 8, 3, "E1")
    c.rect(9, 7 + bob, 6, 2, "R1")
    c.line(9, 16 + bob, 9, l_y - 1, "T1", 2)
    c.line(9, l_y - 3, 9, l_y, "L0", 2)
    c.rect(8, l_y, 2, 2, "C0")
    c.line(15, 16 + bob, 15, r_y - 1, "T1", 2)
    c.line(15, r_y - 3, 15, r_y, "L0", 2)
    c.rect(14, r_y, 2, 2, "C0")
    sw = (-1, 0, 1, 0)[frame]
    c.line(12, 12 + bob, 12 + sw, 22 + bob, "B0", 3)
    c.line(12 + sw, 14 + bob, 12 + sw, 21 + bob, "B1")
    return c


# ============================================================================
# 2. DEDICATED 4-PHASE SPRINT / GALLOP CYCLES (`animal_horse_{dir}_gallop_{0..3}.png`)
# 0 = Collected airborne (legs tucked tight under belly)
# 1 = Fore-reach strike (both forelegs thrust ahead)
# 2 = Full-stretch flying gallop (horizontal tail, legs spread mid-air)
# 3 = Hind-drive push-off (hind legs punching deep under hips)
# ============================================================================

def _draw_horse_side_gallop(frame: int) -> PixelCanvas:
    c = PixelCanvas(34, 30)
    bob = (-2, 0, -2, 0)[frame]
    sh_rx = 7.5 if frame in (0, 2) else 10.2
    c.ellipse(17, 28, sh_rx, 1.8, (14, 14, 18, 82))

    # Whipping horizontal tail streaming behind (-X)
    t_wave = (1, 0, -1, 0)[frame]
    c.line(8, 12 + bob, 3, 11 + bob + t_wave, "B0", 2)
    c.line(4, 11 + bob + t_wave, 1, 13 + bob + t_wave, "B1", 2)

    # Far legs
    if frame == 0:  # collected airborne tuck
        _leg2(c, 10, 16 + bob, 13, 19, 14, 21, "T0", "L2")
        _leg2(c, 21, 16 + bob, 19, 19, 17, 21, "T0", "L2")
    elif frame == 1:  # fore-reach
        _leg2(c, 10, 16 + bob, 6, 20, 5, 23, "T0", "L2")
        _leg2(c, 22, 16 + bob, 26, 20, 29, 23, "T0", "L2")
    elif frame == 2:  # flying full stretch
        _leg2(c, 10, 16 + bob, 5, 18, 2, 20, "T0", "L2")
        _leg2(c, 22, 16 + bob, 28, 17, 31, 20, "T0", "L2")
    else:  # hind-drive push
        _leg2(c, 10, 16 + bob, 11, 22, 10, 25, "T0", "L2")
        _leg2(c, 21, 16 + bob, 20, 20, 18, 22, "T0", "L2")

    # Elongated racing barrel & forward saddle
    c.ellipse(15, 13 + bob, 8.2, 4.1, "T1")
    c.ellipse(16, 12 + bob, 6.8, 3.0, "T2")
    c.ellipse(10, 12 + bob, 3.6, 3.3, "T1")
    c.ellipse(21, 12 + bob, 3.8, 3.4, "T2")
    c.line(12, 10 + bob, 21, 10 + bob, "T3")
    c.rect(13, 9 + bob, 6, 4, "E1")
    c.rect(14, 8 + bob, 4, 2, "R1")
    c.pset(16, 15 + bob, "Y2")

    # Near legs (dramatically tucked / stretched!)
    if frame == 0:
        _leg2(c, 9, 15 + bob, 13, 18, 15, 20, "T1", "L0")
        _leg2(c, 22, 15 + bob, 20, 19, 17, 20, "T1", "L0")
    elif frame == 1:
        _leg2(c, 9, 15 + bob, 7, 19, 6, 22, "T1", "L0")
        _leg2(c, 22, 15 + bob, 27, 19, 30, 24, "T1", "L0")
    elif frame == 2:
        _leg2(c, 9, 15 + bob, 4, 17, 1, 19, "T1", "L0")
        _leg2(c, 22, 15 + bob, 29, 16, 32, 19, "T1", "L0")
    else:
        _leg2(c, 9, 15 + bob, 12, 21, 12, 25, "T1", "L0")
        _leg2(c, 22, 15 + bob, 23, 19, 20, 22, "T1", "L0")

    # Low stretched racing neck, flying mane, forward head & laid-back ears
    c.line(22, 11 + bob, 28, 7 + bob, "T2", 4)
    c.line(20, 10 + bob, 26, 6 + bob, "B0", 2)
    c.line(23, 11 + bob, 28, 8 + bob, "T3")
    c.ellipse(29, 7 + bob, 3.2, 2.0, "T2")
    c.line(29, 7 + bob, 32, 9 + bob, "T1", 3)
    c.line(29, 6 + bob, 32, 8 + bob, "L0")
    c.pset(32, 9 + bob, "T0")
    c.pset(29, 6 + bob, "S")
    c.pset(30, 6 + bob, "EW")
    # Pinned-back aerodynamic ears
    c.line(27, 5 + bob, 25, 4 + bob, "T1")
    c.line(28, 5 + bob, 26, 4 + bob, "T2")
    c.pset(31, 9 + bob, "Y2")
    return c


def _draw_horse_diag_down_gallop(frame: int) -> PixelCanvas:
    c = PixelCanvas(32, 30)
    bob = (-2, 0, -2, 0)[frame]
    c.ellipse(16, 28, 7.0 if frame in (0, 2) else 9.0, 2.0, (14, 14, 18, 84))
    # Horizontal whip tail
    c.line(8, 12 + bob, 2, 12 + bob, "B0", 2)
    c.line(3, 12 + bob, 1, 14 + bob, "B1")

    if frame == 0:  # tucked mid-air
        _leg2(c, 10, 15 + bob, 12, 19, 13, 21, "T0", "L2")
        _leg2(c, 19, 16 + bob, 18, 19, 17, 21, "T0", "L2")
    elif frame == 1:  # reach forward-right
        _leg2(c, 10, 15 + bob, 7, 20, 6, 23, "T0", "L2")
        _leg2(c, 19, 16 + bob, 23, 21, 24, 25, "T0", "L2")
    elif frame == 2:  # stretched leap
        _leg2(c, 10, 15 + bob, 5, 18, 3, 20, "T0", "L2")
        _leg2(c, 19, 16 + bob, 24, 19, 27, 22, "T0", "L2")
    else:  # hind push
        _leg2(c, 10, 15 + bob, 10, 22, 9, 25, "T0", "L2")
        _leg2(c, 19, 16 + bob, 18, 20, 16, 22, "T0", "L2")

    c.ellipse(14, 13 + bob, 6.6, 4.1, "T1")
    c.ellipse(15, 12 + bob, 5.4, 3.2, "T2")
    c.rect(12, 9 + bob, 6, 4, "E1")
    c.rect(13, 8 + bob, 4, 2, "R1")
    c.pset(15, 14 + bob, "Y2")

    if frame == 0:
        _leg2(c, 9, 15 + bob, 12, 18, 13, 20, "T1", "L0")
        _leg2(c, 17, 16 + bob, 16, 19, 15, 21, "T2", "L0")
    elif frame == 1:
        _leg2(c, 9, 15 + bob, 6, 19, 5, 22, "T1", "L0")
        _leg2(c, 17, 16 + bob, 21, 21, 22, 26, "T2", "L0")
    elif frame == 2:
        _leg2(c, 9, 15 + bob, 4, 17, 2, 20, "T1", "L0")
        _leg2(c, 17, 16 + bob, 22, 19, 25, 22, "T2", "L0")
    else:
        _leg2(c, 9, 15 + bob, 9, 21, 8, 26, "T1", "L0")
        _leg2(c, 17, 16 + bob, 16, 20, 14, 22, "T2", "L0")

    # Stretched forward-leaning neck & head
    c.line(19, 11 + bob, 24, 8 + bob, "T2", 4)
    c.line(18, 10 + bob, 22, 6 + bob, "B0", 2)
    c.ellipse(25, 8 + bob, 3.0, 2.2, "T2")
    c.line(25, 9 + bob, 28, 12 + bob, "T1", 3)
    c.line(24, 8 + bob, 27, 12 + bob, "L0")
    c.pset(24, 8 + bob, "S")
    c.pset(27, 8 + bob, "S")
    c.line(22, 6 + bob, 21, 4 + bob, "T2")
    c.line(25, 6 + bob, 24, 4 + bob, "T2")
    c.pset(27, 12 + bob, "Y2")
    return c


def _draw_horse_diag_up_gallop(frame: int) -> PixelCanvas:
    c = PixelCanvas(32, 30)
    bob = (-2, 0, -2, 0)[frame]
    c.ellipse(16, 28, 7.0 if frame in (0, 2) else 9.0, 2.0, (14, 14, 18, 84))

    if frame == 0:
        _leg2(c, 20, 15 + bob, 19, 18, 18, 20, "T0", "L2")
    elif frame == 1:
        _leg2(c, 20, 15 + bob, 24, 19, 26, 22, "T0", "L2")
    elif frame == 2:
        _leg2(c, 20, 15 + bob, 25, 17, 28, 19, "T0", "L2")
    else:
        _leg2(c, 20, 15 + bob, 19, 20, 18, 23, "T0", "L2")

    c.line(20, 10 + bob, 24, 6 + bob, "T1", 4)
    c.line(19, 9 + bob, 22, 5 + bob, "B0", 2)
    c.ellipse(25, 6 + bob, 2.8, 2.0, "T2")
    c.line(25, 6 + bob, 28, 8 + bob, "T1", 2)
    c.pset(26, 5 + bob, "S")

    c.ellipse(14, 12 + bob, 6.2, 4.0, "T1")
    c.ellipse(13, 11 + bob, 4.8, 3.0, "T2")
    c.rect(13, 8 + bob, 5, 4, "E1")
    c.rect(14, 8 + bob, 4, 2, "R1")

    if frame == 0:
        _leg2(c, 10, 15 + bob, 12, 18, 13, 21, "T1", "L0")
        _leg2(c, 18, 15 + bob, 17, 19, 16, 21, "T1", "L0")
    elif frame == 1:
        _leg2(c, 10, 15 + bob, 7, 19, 6, 22, "T1", "L0")
        _leg2(c, 18, 15 + bob, 22, 20, 24, 24, "T1", "L0")
    elif frame == 2:
        _leg2(c, 10, 15 + bob, 5, 17, 3, 20, "T1", "L0")
        _leg2(c, 18, 15 + bob, 23, 18, 26, 21, "T1", "L0")
    else:
        _leg2(c, 10, 15 + bob, 10, 21, 9, 26, "T1", "L0")
        _leg2(c, 18, 15 + bob, 17, 19, 15, 22, "T1", "L0")

    # Whipping horizontal tail back-left
    c.line(9, 12 + bob, 3, 14 + bob, "B0", 3)
    c.line(4, 14 + bob, 1, 16 + bob, "B1", 2)
    return c


def _draw_horse_down_gallop(frame: int) -> PixelCanvas:
    # 24x30 bounding chest-forward gallop facing camera (+Y)
    c = PixelCanvas(24, 30)
    bob = (-2, 1, -2, 0)[frame]
    c.ellipse(12, 28, 6.2 if frame in (0, 2) else 7.6, 2.0, (14, 14, 18, 86))

    # Hind hooves kicking wide outside flanks on leap/drive
    if frame in (2, 3):
        c.line(6, 16 + bob, 4, 22, "T0", 2)
        c.rect(3, 21, 2, 2, "C0")
        c.line(18, 16 + bob, 20, 22, "T0", 2)
        c.rect(19, 21, 2, 2, "C0")

    c.rect(6, 11 + bob, 12, 4, "E1")
    c.line(6, 11 + bob, 17, 11 + bob, "E2")
    c.pset(6, 15 + bob, "Y2")
    c.pset(17, 15 + bob, "Y2")
    c.ellipse(12, 16 + bob, 5.8, 4.4, "T1")
    c.ellipse(12, 15 + bob, 4.5, 3.3, "T2")
    c.line(10, 13 + bob, 14, 13 + bob, "T3")
    c.rect(9, 10 + bob, 6, 2, "R1")

    # Paired bounding forelegs (tucked high vs splayed wide landing!)
    if frame in (0, 2):  # airborne forelegs tucked high with bright white fetlocks!
        c.line(9, 17 + bob, 8, 20 + bob, "T1", 2)
        c.rect(7, 20 + bob, 2, 2, "L0")
        c.rect(7, 21 + bob, 2, 2, "C0")
        c.line(15, 17 + bob, 16, 20 + bob, "T1", 2)
        c.rect(15, 20 + bob, 2, 2, "L0")
        c.rect(15, 21 + bob, 2, 2, "C0")
    else:  # wide splayed striking forelegs
        c.line(9, 17 + bob, 7, 25, "T1", 2)
        c.line(7, 23, 7, 25, "L0", 2)
        c.rect(6, 25, 2, 2, "C0")
        c.line(15, 17 + bob, 17, 25, "T1", 2)
        c.line(17, 23, 17, 25, "L0", 2)
        c.rect(16, 25, 2, 2, "C0")

    # Plunging lowered head & swept ears
    head_y = 11 + bob + (1 if frame == 1 else 0)
    c.rect(8, head_y - 2, 8, 5, "B0")
    c.rect(9, head_y - 1, 6, 5, "T1")
    c.ellipse(12, head_y + 1, 3.4, 3.0, "T2")
    c.rect(10, head_y + 2, 4, 5, "T1")
    c.rect(10, head_y + 6, 4, 2, "T0")
    c.line(12, head_y, 12, head_y + 6, "L0")
    c.pset(9, head_y + 1, "S")
    c.pset(15, head_y + 1, "S")
    c.line(9, head_y + 2, 9, head_y + 6, "R1")
    c.line(15, head_y + 2, 15, head_y + 6, "R1")
    c.pset(9, head_y + 6, "Y2")
    c.pset(15, head_y + 6, "Y2")
    c.line(9, head_y - 2, 7, head_y - 3, "T2")
    c.line(15, head_y - 2, 17, head_y - 3, "T2")
    c.rect(11, head_y - 3, 2, 2, "B0")
    return c


def _draw_horse_up_gallop(frame: int) -> PixelCanvas:
    # 24x30 bounding gallop facing away (-Y)
    c = PixelCanvas(24, 30)
    bob = (-2, 1, -2, 0)[frame]
    c.ellipse(12, 28, 6.2 if frame in (0, 2) else 7.4, 2.0, (14, 14, 18, 86))
    c.rect(10, 5 + bob, 4, 5, "T1")
    c.rect(11, 4 + bob, 2, 4, "B0")
    c.ellipse(12, 13 + bob, 5.4, 4.2, "T1")
    c.ellipse(12, 12 + bob, 4.2, 3.0, "T2")
    c.rect(8, 8 + bob, 8, 3, "E1")
    c.rect(9, 7 + bob, 6, 2, "R1")

    # Paired bounding hind legs tucking high under rump on 0/2 vs wide drive on 1/3
    hy = 20 + bob if frame in (0, 2) else 25
    sx = 1 if frame in (1, 3) else 0
    c.line(9, 16 + bob, 9 - sx, hy - 1, "T1", 2)
    c.line(9 - sx, hy - 2, 9 - sx, hy, "L0", 2)
    c.rect(8 - sx, hy, 2, 2, "C0")
    c.line(15, 16 + bob, 15 + sx, hy - 1, "T1", 2)
    c.line(15 + sx, hy - 2, 15 + sx, hy, "L0", 2)
    c.rect(14 + sx, hy, 2, 2, "C0")

    # Billowing lifted gallop tail
    tl_y = 19 + bob if frame in (0, 2) else 22
    c.line(12, 12 + bob, 12, tl_y, "B0", 3)
    c.line(12, 13 + bob, 12, tl_y - 1, "B1")
    return c


# ============================================================================
# 3. COMBAT / SPECIAL POSES (REAR-UP & BACK-KICK) + 15 SEATED BOY RIDERS
# ============================================================================

def _draw_horse_rear() -> PixelCanvas:
    c = PixelCanvas(34, 32)
    c.ellipse(14, 29, 8.5, 2.0, (14, 14, 18, 96))
    c.line(9, 20, 4, 25, "B0", 2)
    c.line(5, 24, 3, 27, "B1", 2)
    _leg2(c, 10, 21, 9, 24, 9, 27, "T0", "L2")
    _leg2(c, 12, 20, 14, 23, 14, 27, "T1", "L0")
    c.line(11, 20, 20, 11, "T1", 6)
    c.line(12, 19, 21, 11, "T2", 4)
    c.rect(14, 14, 4, 3, "E1")
    c.rect(15, 13, 3, 2, "R1")
    c.pset(16, 16, "Y2")
    c.line(20, 12, 24, 15, "T1", 2)
    c.line(24, 15, 22, 18, "L0", 2)
    c.pset(22, 19, "C0")
    c.line(21, 11, 27, 13, "T2", 2)
    c.line(27, 13, 26, 16, "L0", 2)
    c.pset(26, 17, "C0")
    c.line(21, 10, 24, 4, "T2", 4)
    c.line(19, 9, 22, 3, "B0", 2)
    c.ellipse(26, 4, 3.0, 2.0, "T2")
    c.line(27, 4, 30, 6, "T1", 2)
    c.line(27, 3, 30, 5, "L0")
    c.pset(28, 3, "S")
    c.pset(24, 2, "T2")
    c.pset(29, 6, "Y2")
    return c


def _draw_horse_side_kick() -> PixelCanvas:
    c = PixelCanvas(34, 30)
    c.ellipse(19, 27, 8.0, 2.0, (14, 14, 18, 92))
    _leg2(c, 21, 16, 22, 21, 22, 25, "T1", "L0")
    _leg2(c, 19, 17, 19, 21, 19, 24, "T0", "L2")
    c.ellipse(17, 14, 6.8, 4.0, "T1")
    c.ellipse(17, 13, 5.4, 3.0, "T2")
    c.ellipse(12, 12, 3.6, 3.2, "T2")
    c.rect(14, 10, 6, 4, "E1")
    c.rect(15, 9, 5, 2, "R1")
    c.line(11, 13, 4, 8, "T1", 2)
    c.line(5, 9, 2, 7, "L0", 2)
    c.rect(1, 6, 2, 2, "C0")
    c.line(12, 14, 6, 12, "T0", 2)
    c.line(6, 12, 4, 11, "L1", 2)
    c.rect(3, 10, 2, 2, "C0")
    c.line(11, 10, 7, 5, "B0", 2)
    c.line(7, 5, 5, 4, "B1")
    c.line(21, 13, 25, 10, "T2", 4)
    c.line(20, 12, 23, 8, "B0", 2)
    c.ellipse(26, 10, 2.8, 2.2, "T2")
    c.line(27, 11, 29, 14, "T1", 2)
    c.pset(26, 9, "S")
    c.line(25, 8, 25, 5, "T2")
    c.pset(28, 14, "Y2")
    return c


def _draw_boy_ride(dir_key: str, tier: int) -> PixelCanvas:
    c = PixelCanvas(24, 28)
    t_dk, t_md, t_lt = (("U0", "U1", "U2") if tier == 12 else (("T0", "T1", "T2") if tier == 14 else ("E0", "E1", "E2")))
    buckle = "Y2" if tier == 17 else "H1"
    if dir_key == "down":
        c.ellipse(12, 6, 4.4, 3.8, "B1")
        c.line(9, 3, 15, 3, "B2")
        c.rect(8, 6, 8, 5, "P2")
        c.line(9, 6, 14, 6, "P3")
        c.pset(10, 8, "S")
        c.pset(14, 8, "S")
        c.pset(12, 10, "P1")
        c.rect(8, 11, 8, 7, t_md)
        c.line(9, 12, 14, 12, t_lt)
        c.line(8, 16, 15, 16, "T0")
        c.pset(12, 16, buckle)
        c.rect(6, 12, 2, 4, t_dk)
        c.rect(16, 12, 2, 4, t_dk)
        c.rect(7, 15, 2, 2, "P2")
        c.rect(15, 15, 2, 2, "P2")
        c.rect(5, 17, 3, 4, "S")
        c.rect(16, 17, 3, 4, "S")
        c.rect(5, 21, 3, 3, "T0")
        c.rect(16, 21, 3, 3, "T0")
    elif dir_key == "diag_down":
        c.ellipse(12, 6, 4.2, 3.6, "B1")
        c.line(9, 3, 14, 3, "B2")
        c.rect(9, 6, 7, 5, "P2")
        c.pset(11, 8, "S")
        c.pset(14, 8, "S")
        c.rect(8, 11, 8, 7, t_md)
        c.line(10, 12, 14, 12, t_lt)
        c.line(8, 16, 15, 16, "T0")
        c.pset(13, 16, buckle)
        c.line(15, 13, 18, 15, t_dk, 2)
        c.rect(17, 15, 2, 2, "P2")
        c.rect(10, 18, 4, 3, "S")
        c.rect(9, 21, 3, 3, "T0")
    elif dir_key == "side":
        c.ellipse(11, 6, 4.0, 3.6, "B1")
        c.line(8, 4, 13, 3, "B2")
        c.rect(11, 6, 5, 5, "P2")
        c.pset(14, 8, "S")
        c.rect(8, 11, 7, 7, t_md)
        c.line(9, 12, 13, 12, t_lt)
        c.line(8, 16, 14, 16, "T0")
        c.pset(13, 16, buckle)
        c.line(13, 13, 18, 14, t_lt, 2)
        c.rect(18, 14, 2, 2, "P2")
        c.rect(10, 18, 5, 2, "S")
        c.rect(11, 20, 3, 2, "S")
        c.rect(10, 22, 3, 2, "T0")
    elif dir_key == "diag_up":
        c.ellipse(12, 6, 4.2, 3.8, "B0")
        c.ellipse(11, 5, 3.2, 2.6, "B1")
        c.pset(15, 8, "P2")
        c.rect(8, 11, 8, 7, t_dk)
        c.rect(9, 11, 6, 5, t_md)
        c.line(8, 16, 15, 16, "T0")
        c.rect(10, 18, 4, 3, "S")
        c.rect(9, 21, 3, 3, "T0")
    else:
        c.ellipse(12, 6, 4.4, 3.8, "B0")
        c.ellipse(12, 5, 3.4, 2.6, "B1")
        c.line(10, 3, 14, 3, "B2")
        c.rect(8, 11, 8, 7, t_dk)
        c.rect(9, 11, 6, 5, t_md)
        c.line(8, 16, 15, 16, "T0")
        c.rect(5, 17, 3, 4, "S")
        c.rect(16, 17, 3, 4, "S")
        c.rect(5, 21, 3, 3, "T0")
        c.rect(16, 21, 3, 3, "T0")
    return c


def generate_horses(sprites_dir: str) -> None:
    os.makedirs(sprites_dir, exist_ok=True)
    for f in range(4):
        _save(_draw_horse_side(f), sprites_dir, f"animal_horse_side_{f}.png")
        _save(_draw_horse_diag_down(f), sprites_dir, f"animal_horse_diag_down_{f}.png")
        _save(_draw_horse_diag_up(f), sprites_dir, f"animal_horse_diag_up_{f}.png")
        _save(_draw_horse_down(f), sprites_dir, f"animal_horse_down_{f}.png")
        _save(_draw_horse_up(f), sprites_dir, f"animal_horse_up_{f}.png")
        _save(_draw_horse_side_gallop(f), sprites_dir, f"animal_horse_side_gallop_{f}.png")
        _save(_draw_horse_diag_down_gallop(f), sprites_dir, f"animal_horse_diag_down_gallop_{f}.png")
        _save(_draw_horse_diag_up_gallop(f), sprites_dir, f"animal_horse_diag_up_gallop_{f}.png")
        _save(_draw_horse_down_gallop(f), sprites_dir, f"animal_horse_down_gallop_{f}.png")
        _save(_draw_horse_up_gallop(f), sprites_dir, f"animal_horse_up_gallop_{f}.png")
    _save(_draw_horse_rear(), sprites_dir, "animal_horse_side_rear.png")
    _save(_draw_horse_side_kick(), sprites_dir, "animal_horse_side_kick.png")
    for tier, pref in ((12, "boy"), (14, "boy14"), (17, "boy17")):
        for d in ("down", "diag_down", "side", "diag_up", "up"):
            _save(_draw_boy_ride(d, tier), sprites_dir, f"{pref}_ride_{d}.png")
