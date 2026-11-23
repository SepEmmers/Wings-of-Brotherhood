"""
Animated dragon sprites (Virelai, Greyling, Dying Black Dragon, Wild Reapers/Longwings, Hatchling).
"""

import math
import os
import random
from pixel_art_lib import PAL, PixelCanvas, blend_color

# ============================================================================
# 4. ANIMATED DRAGONS (VIRELAI, GREYLING, DYING BLACK-SCALED DRAGON)
# ============================================================================

def make_dragons(sprites_dir: str):
    def _draw_wing_quad(
        canvas: PixelCanvas,
        sh: tuple,
        elb: tuple,
        wri: tuple,
        tips: list,
        colors: dict,
        arch_depth: float = 2.6,
    ):
        """Draw a single 3/4 elevated anatomical bat-wing (shoulder -> elbow -> wrist -> 3 trailing scalloped cusps)."""
        shx, shy = sh
        elbx, elby = elb
        wrx, wry = wri
        bays = len(tips) - 1
        pts_all = [sh] + tips
        # Rasterize triangle strips from shoulder/wrist out to wingtip rays with scalloped trailing arch
        segs = [(sh, wri, tips[-1])]
        for bi in range(bays):
            segs.append((wri, tips[bi], tips[bi + 1]))
        cw, ch = canvas.w, canvas.h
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
                    c = 1.0 - a - b
                    if a >= -0.02 and b >= -0.02 and c >= -0.02:
                        # Subtle scalloped curve between adjacent wing-finger tips (b & c near trailing edge)
                        if p0 == wri and a < 0.24 and abs(b - c) < 0.34:
                            scallop = (0.14 * arch_depth * 0.4) * (1.0 - abs(b - c) * 2.8)
                            if a + scallop < 0.20:
                                continue
                        if a > 0.62:
                            col = colors["hi"]
                        elif a < 0.16:
                            col = colors["rim"]
                        elif (px + py) % colors.get("pat_mod", 7) == 0:
                            col = colors["pat"]
                        else:
                            col = colors["mid"]
                        canvas.pset(px, py, col)

        # Trailing wing-finger ribs fanning from wrist to finger tips
        for ti, tip in enumerate(tips):
            src = wri if ti < len(tips) - 1 else sh
            canvas.line(int(src[0]), int(src[1]), int(tip[0]), int(tip[1]), colors["rib"])
        # Shaded leading arm spar + outer wingtip leading edge
        canvas.line(int(shx), int(shy) + 1, int(elbx), int(elby) + 1, colors["bone_shad"])
        canvas.line(int(elbx), int(elby) + 1, int(wrx), int(wry) + 1, colors["bone_shad"])
        canvas.line(int(wrx), int(wry) + 1, int(tips[0][0]), int(tips[0][1]) + 1, colors["bone_shad"])
        canvas.line(int(shx), int(shy), int(elbx), int(elby), colors["bone"])
        canvas.line(int(elbx), int(elby), int(wrx), int(wry), colors["bone"])
        canvas.line(int(wrx), int(wry), int(tips[0][0]), int(tips[0][1]), colors.get("outer_bone", colors["bone"]))
        # Ivory wrist thumb-spur & outer wingtip talon
        canvas.pset(int(wrx), int(wry) - 1, colors["claw"])
        canvas.pset(int(wrx) + (1 if wrx > shx else -1), int(wry) - 1, colors["claw"])
        canvas.pset(int(tips[0][0]), int(tips[0][1]), colors["claw"])

    def _paint_34_dragon_head(
        canvas: PixelCanvas,
        hx: int,
        hy: int,
        col_hi: str,
        col_mid: str,
        col_rim: str,
        col_horn: str,
        col_eye: str,
        scale: float = 1.0,
        open_mouth: bool = False,
        facing_dir: int = 1,
    ):
        """Draw a proud 3/4 elevated horned dragon head with tapered snout, jaw & gleaming eyes."""
        hrx = max(3.0, 5.8 * scale)
        hry = max(2.6, 4.8 * scale)
        canvas.ellipse(hx, hy, hrx + 1.0, hry + 0.9, col_rim)
        canvas.ellipse(hx, hy, hrx, hry, col_mid)
        canvas.ellipse(hx - facing_dir, hy - 1, hrx * 0.65, hry * 0.62, col_hi)

        # Tapered 3/4 muzzle pointing down-forward
        sn_len = max(4, int(round(8 * scale)))
        for si in range(sn_len):
            u = si / max(1, sn_len - 1)
            sx = hx + facing_dir * int(round(3 * scale + u * sn_len))
            sy = hy + int(round(1.0 + u * 2.2 * scale))
            r_half = max(1, int(round((3.0 * scale) * (1.0 - u * 0.45))))
            for py in range(sy - r_half, sy + r_half + 1):
                canvas.pset(sx, py, col_hi if py == sy - r_half else (col_rim if py == sy + r_half else col_mid))
        # Nose tip + nostril crest
        ntx = hx + facing_dir * int(round(3 * scale + sn_len))
        nty = hy + int(round(2.5 * scale))
        canvas.pset(ntx - facing_dir, nty - 1, col_hi)
        canvas.pset(ntx, nty, col_rim)

        if open_mouth:
            jaw_x0 = hx + facing_dir * int(round(2 * scale))
            jaw_x1 = ntx
            canvas.line(jaw_x0, hy + int(round(3.5 * scale)), jaw_x1, nty + int(round(4.0 * scale)), col_mid)
            canvas.rect(min(jaw_x0, jaw_x1) + 1, hy + int(round(2.2 * scale)), max(2, abs(jaw_x1 - jaw_x0) - 2), 2, "I1")
            canvas.pset(jaw_x1 - facing_dir, nty + int(round(2.0 * scale)), "L0")
            canvas.pset(jaw_x0 + facing_dir * 2, hy + int(round(2.0 * scale)), "L0")

        # Swept ivory/cream crown horns arching back-upward
        h1x = hx - facing_dir * int(round(2 * scale))
        h1y = hy - int(round(3 * scale))
        canvas.line(h1x, h1y, h1x - facing_dir * int(round(6 * scale)), h1y - int(round(6 * scale)), col_horn)
        canvas.line(h1x + facing_dir, h1y, h1x - facing_dir * int(round(4 * scale)), h1y - int(round(5 * scale)), "C4")
        h2x = hx + facing_dir * int(round(1 * scale))
        canvas.line(h2x, h1y, h2x - facing_dir * int(round(4 * scale)), h1y - int(round(5 * scale)), col_horn)

        # Near & far golden eyes with pupil slit
        canvas.rect(hx + facing_dir * int(round(1 * scale)), hy - 1, 2, 2, col_eye)
        canvas.pset(hx + facing_dir * int(round(2 * scale)), hy, "K")
        if scale >= 0.75:
            canvas.pset(hx + facing_dir * int(round(4 * scale)), hy - 1, col_eye)

    # 1. Anna's Emerald Dragon 'Virelai' (88x72, true 3/4 elevated perched HD-2D pose: idle 0/1 & eat_0/eat_1)
    def _paint_virelai(frame: int, eat_mode: bool = False) -> None:
        da = PixelCanvas(88, 72)
        flap = -3 if frame == 1 else 0
        bob = -1 if frame == 1 else 0

        # Subtle ground shadow anchor at base
        da.ellipse(43, 66, 23.0, 4.0, (12, 16, 18, 86))

        # Far/Left & Near/Right Arched Wings rising majestically above the shoulders (never flat top-down)
        w_cols = {"hi": "E2", "mid": "E1", "rim": "E0", "pat": "E2", "pat_mod": 7, "bone": "E3", "bone_shad": "G2", "rib": "E2", "claw": "C4"}
        _draw_wing_quad(
            da,
            sh=(36, 36 + bob), elb=(27, 23 + flap), wri=(21, 13 + flap),
            tips=[(6, 22 + flap), (12, 36 + flap), (21, 41 + flap), (30, 42 + bob)],
            colors=w_cols, arch_depth=2.5,
        )
        _draw_wing_quad(
            da,
            sh=(48, 36 + bob), elb=(58, 22 + flap), wri=(65, 13 + flap),
            tips=[(82, 21 + flap), (76, 35 + flap), (66, 40 + flap), (55, 42 + bob)],
            colors=w_cols, arch_depth=2.5,
        )

        # Low sinuous coiled armored emerald tail resting along the ground left of hip (no vertical needle)
        tail_wag = 0.0 if not eat_mode else (-2.5 if frame == 0 else 2.5)
        for ti in range(26):
            u = ti / 25.0
            tx = int(round(33 - u * 24 + math.sin(u * math.pi * 1.4) * 2.0))
            ty = int(round(52 + math.sin(u * math.pi * 1.1) * 8.0 - u * 4.0 + tail_wag * u))
            tr = max(1.2, 3.4 * (1.0 - u * 0.60))
            da.ellipse(tx, ty + 1, tr, tr * 0.85, "E0")
            da.ellipse(tx, ty, tr * 0.82, tr * 0.72, "E1")
            if ti % 4 == 0:
                da.pset(tx, ty - int(tr * 0.6), "E3")
        da.ellipse(8, 49 + tail_wag, 3.8, 2.2, "E2")
        da.pset(6, int(49 + tail_wag), "E3")

        # Far & near hind legs with 3-toed ivory claws resting firmly on ground (`y = 63..66`)
        for hx_c, hcol in ((31, "E0"), (53, "E1")):
            da.ellipse(hx_c, 53 + bob, 6.0, 6.2, "E0")
            da.ellipse(hx_c, 52 + bob, 4.6, 4.8, hcol)
            da.rect(hx_c - 2, 57 + bob, 4, 7, hcol)
            da.ellipse(hx_c, 65, 4.2, 2.2, "E0")
            da.pset(hx_c - 3, 66, "C4")
            da.pset(hx_c, 67, "C4")
            da.pset(hx_c + 3, 66, "C4")

        # 3/4 Muscular Barrel Torso & Warm Cream-Gold Ventral Sternum
        da.ellipse(43, 45 + bob, 13.5, 11.2, "E0")
        da.ellipse(43, 44 + bob, 11.8, 9.6, "E1")
        da.ellipse(44, 42 + bob, 8.6, 6.8, "E2")
        # Lighter emerald/brass chest keel in front
        da.ellipse(47, 48 + bob, 6.5, 5.2, "E3")
        for sy in range(35, 54, 3):
            da.rect(36 + (sy % 2), sy + bob, 2, 2, "E3")

        # Brotherhood Oiled-Leather Saddle, Girth Strap & Saddlebags on Upper Withers (`y = 31..43`)
        da.ellipse(42, 37 + bob, 8.2, 4.8, "T0")
        da.ellipse(42, 36 + bob, 6.8, 3.6, "T2")
        da.line(37, 34 + bob, 47, 34 + bob, "T3")  # saddle pommel crest
        # Girth belt & hemp shoulder harness around front chest
        da.line(36, 40 + bob, 48, 43 + bob, "H1")
        da.line(36, 41 + bob, 48, 44 + bob, "H2")
        da.line(43, 39 + bob, 54, 44 + bob, "T1")
        da.pset(42, 41 + bob, "Y2")
        da.pset(49, 44 + bob, "Y3")
        # Flank saddlebags
        da.rect(32, 39 + bob, 5, 6, "T0")
        da.rect(33, 40 + bob, 3, 4, "T2")
        da.rect(48, 40 + bob, 5, 6, "T0")
        da.rect(49, 41 + bob, 3, 4, "T2")

        # Forelegs planted cleanly at bottom (`y = 63..67`)
        for fx_c in (39, 51):
            da.rect(fx_c - 2, 50 + bob, 4, 14, "E1")
            da.line(fx_c - 1, 51 + bob, fx_c - 1, 62 + bob, "E2")
            da.ellipse(fx_c, 65, 3.6, 2.0, "E0")
            da.pset(fx_c - 2, 66, "C4")
            da.pset(fx_c + 1, 67, "C4")
            da.pset(fx_c + 3, 66, "C4")

        # Arched Sinuous Neck + Noble 3/4 Horned Head
        hdx = 0 if not eat_mode else (4 if frame == 0 else -1)
        hdy = 0 if not eat_mode else (7 if frame == 0 else -4)
        for ni in range(10):
            u = ni / 9.0
            nx = int(round(46 + u * (4 + hdx * 0.6)))
            ny = int(round(41 + bob - u * (16 - hdy * 0.85)))
            nr = 4.6 - u * 1.1
            da.ellipse(nx, ny, nr + 0.8, nr, "E0")
            da.ellipse(nx, ny, nr, nr * 0.85, "E1")
            da.ellipse(nx + 1, ny + 1, nr * 0.55, nr * 0.55, "E3" if ni % 2 == 0 else "E2")

        _paint_34_dragon_head(
            da, 51 + hdx, 24 + bob + hdy,
            col_hi="E2", col_mid="E1", col_rim="E0", col_horn="C3", col_eye="Y2",
            scale=1.12, open_mouth=(eat_mode and frame == 0), facing_dir=1,
        )
        if eat_mode and frame == 1:
            for sx, sy in ((60, 14), (66, 20), (42, 14), (64, 28)):
                da.pset(sx, sy, "Y2")
                da.pset(sx, sy - 1, "Y3")

        da.add_outline("DE", selective_hue=True)
        out_name = f"dragon_anna_eat_{frame}.png" if eat_mode else f"dragon_anna_{frame}.png"
        da.save_png(os.path.join(sprites_dir, out_name))
        if not eat_mode and frame == 0:
            da.save_png(os.path.join(sprites_dir, "dragon_anna.png"))

    for frame in (0, 1):
        _paint_virelai(frame, eat_mode=False)
        _paint_virelai(frame, eat_mode=True)

        # 3/4 Elevated Rider sitting upright in saddle facing down-right (20x22)
        sr = PixelCanvas(20, 22)
        bob_r = -1 if frame == 1 else 0
        # Stirrup legs straddling barrel below
        sr.rect(5, 13 + bob_r, 3, 6, "T0")
        sr.rect(6, 14 + bob_r, 1, 4, "T2")
        sr.rect(12, 13 + bob_r, 3, 6, "T0")
        sr.rect(13, 14 + bob_r, 1, 4, "T2")
        # Flight jacket torso + diagonal Brotherhood hemp strap + buckle
        sr.ellipse(10, 11 + bob_r, 4.2, 4.4, "U0")
        sr.ellipse(10, 11 + bob_r, 3.2, 3.5, "U1")
        sr.line(7, 9 + bob_r, 13, 14 + bob_r, "H1")
        sr.pset(10, 12 + bob_r, "Y2")
        # Reins gripping hands reaching forward-right
        sr.rect(12, 10 + bob_r, 3, 3, "U2")
        sr.rect(14, 12 + bob_r, 2, 2, "P2")
        sr.line(15, 13 + bob_r, 18, 17, "T0")
        # 3/4 Head & chestnut hair crown at top
        sr.ellipse(10, 6 + bob_r, 3.4, 3.4, "P1")
        sr.ellipse(11, 7 + bob_r, 2.2, 2.2, "P2")
        sr.ellipse(9, 4 + bob_r, 3.6, 2.6, "B0")
        sr.ellipse(9, 4 + bob_r, 2.6, 1.8, "B2")
        sr.pset(12, 6 + bob_r, "K")
        sr.add_outline("DK", selective_hue=True)
        sr.save_png(os.path.join(sprites_dir, f"boy_saddle_{frame}.png"))

    # 2. Kestrel (Silver-Slate Greyling) — True 3/4 Elevated Perched 3-Stage Growth
    def _paint_greyling(stage: str, frame: int = 0, hurt: bool = False) -> PixelCanvas:
        dims = {"y1": (48, 40), "y3": (64, 52), "y5": (76, 62)}
        w, h = dims[stage]
        sc = w / 76.0
        cx = int(round(w * 0.50))
        dg = PixelCanvas(w, h)
        flap = -int(round(3 * sc)) if (frame == 1 and not hurt) else 0
        bob = -1 if (frame == 1 and not hurt) else 0
        drop = 2 if hurt else 0

        dg.ellipse(cx, h - 4, int(round(16 * sc)), max(2, int(round(3 * sc))), (14, 16, 22, 85))

        w_cols = {
            "hi": "SG2", "mid": "SG1", "rim": "SG0",
            "pat": "SG3" if stage == "y1" else "W5", "pat_mod": 8 if stage == "y5" else 9,
            "bone": "SG3", "outer_bone": "W5", "bone_shad": "SG0", "rib": "SG2", "claw": "C4",
        }
        sh_y = int(round(h * 0.50)) + bob + drop
        if hurt:
            # Asymmetric drooping bruised wing on ground
            for s_side, droop_dy in ((-1, 5), (1, 1)):
                for i in range(int(round(13 * sc))):
                    wx = cx + s_side * (int(round(4 * sc)) + i)
                    ty0 = sh_y - int(round(2 * sc)) + i // 4 + droop_dy
                    ty1 = sh_y + int(round(5 * sc)) - i // 5 + droop_dy
                    for wy in range(max(1, ty0), min(h - 3, ty1 + 1)):
                        dg.pset(wx, wy, "SG2" if wy == ty0 else "SG1")
                dg.line(cx + s_side * 3, sh_y + droop_dy, cx + s_side * 12, sh_y + 2 + droop_dy, "SG3")
            dg.pset(cx - 8, sh_y + 5, "BLD")
            dg.pset(cx - 7, sh_y + 6, "BLD2")
        else:
            _draw_wing_quad(
                dg,
                sh=(cx - int(round(5 * sc)), sh_y),
                elb=(cx - int(round(15 * sc)), int(round(h * 0.30)) + flap),
                wri=(cx - int(round(20 * sc)), int(round(h * 0.16)) + flap),
                tips=[
                    (max(2, cx - int(round(34 * sc))), int(round(h * 0.30)) + flap),
                    (max(3, cx - int(round(28 * sc))), int(round(h * 0.48)) + flap),
                    (max(5, cx - int(round(18 * sc))), int(round(h * 0.56)) + bob),
                ],
                colors=w_cols, arch_depth=2.0,
            )
            _draw_wing_quad(
                dg,
                sh=(cx + int(round(5 * sc)), sh_y),
                elb=(cx + int(round(15 * sc)), int(round(h * 0.28)) + flap),
                wri=(cx + int(round(21 * sc)), int(round(h * 0.16)) + flap),
                tips=[
                    (min(w - 3, cx + int(round(34 * sc))), int(round(h * 0.28)) + flap),
                    (min(w - 4, cx + int(round(28 * sc))), int(round(h * 0.47)) + flap),
                    (min(w - 6, cx + int(round(18 * sc))), int(round(h * 0.56)) + bob),
                ],
                colors=w_cols, arch_depth=2.0,
            )

        # Low S-curved silver courier tail with diamond rudder fluke behind left hip
        wag = (-1.5 if frame == 0 else 1.5) if not hurt else -2.5
        for ti in range(18):
            u = ti / 17.0
            tx = int(round(cx - 6 * sc - u * 21 * sc))
            ty = int(round(h * 0.72 + math.sin(u * math.pi * 1.1) * (5 * sc) - u * 3 * sc + wag * u))
            tr = max(1.0, 2.6 * sc * (1.0 - u * 0.55))
            dg.ellipse(tx, ty + 1, tr, tr * 0.8, "SG0")
            dg.ellipse(tx, ty, tr * 0.8, tr * 0.7, "SG1")
        tip_x = max(3, int(round(cx - 27 * sc)))
        tip_y = min(h - 4, int(round(h * 0.70 + wag)))
        dg.ellipse(tip_x, tip_y, max(2.0, 3.0 * sc), max(1.4, 2.0 * sc), "SG3")
        dg.pset(tip_x - 1, tip_y, "W5")

        # Grounded hind & fore talons at bottom (`y = h - 4`)
        foot_y = h - 5
        for lx in (cx - int(round(7 * sc)), cx - int(round(2 * sc)), cx + int(round(5 * sc))):
            dg.rect(lx - 1, int(round(h * 0.68)) + bob + drop, max(2, int(round(2.5 * sc))), max(4, foot_y - int(round(h * 0.66))), "SG0")
            dg.ellipse(lx, foot_y, max(2.0, 2.6 * sc), 1.4, "SG0")
            dg.pset(lx - 1, foot_y + 1, "C4")
            dg.pset(lx + 1, foot_y + 1, "C4")

        # Sleek silver chest & muscular torso
        cy_t = int(round(h * 0.62)) + bob + drop
        trx = max(4.8, 9.8 * sc)
        try_v = max(4.2, 8.2 * sc)
        dg.ellipse(cx, cy_t, trx, try_v, "SG0")
        dg.ellipse(cx, cy_t - 1, trx - 1.2, try_v - 1.0, "SG1")
        dg.ellipse(cx + int(round(2 * sc)), cy_t + 1, trx * 0.58, try_v * 0.62, "SG2")
        if stage == "y5":
            dg.ellipse(cx + 2, cy_t + 2, trx * 0.36, try_v * 0.42, "W5")

        # Timeline Equipment (Year 1 bandage -> Year 3 scar & strap -> Year 5 courier X-harness + tubes)
        if stage == "y1" and not hurt:
            dg.line(cx - 4, cy_t - 2, cx, cy_t - 5, "L0")
            dg.line(cx - 4, cy_t - 1, cx, cy_t - 4, "L1")
            dg.pset(cx - 2, cy_t - 3, "E2")
        elif stage == "y3":
            dg.line(cx - 5, cy_t - 2, cx - 3, cy_t - 4, "W5")
            dg.line(cx - 5, cy_t + 1, cx + 6, cy_t + 2, "T0")
            dg.line(cx - 4, cy_t + 2, cx + 5, cy_t + 3, "T2")
            dg.rect(cx + 1, cy_t + 1, 2, 2, "Y2")
        elif stage == "y5":
            dg.line(cx - 6, cy_t - 3, cx + 7, cy_t + 4, "T0")
            dg.line(cx - 6, cy_t + 4, cx + 7, cy_t - 3, "T0")
            dg.line(cx - 5, cy_t - 2, cx + 6, cy_t + 3, "T2")
            dg.rect(cx + 1, cy_t - 1, 3, 3, "Y1")
            dg.pset(cx + 2, cy_t, "Y3")
            dg.rect(cx - 9, cy_t - 4, 3, 5, "H0")
            dg.rect(cx - 8, cy_t - 3, 2, 3, "H2")
            dg.rect(cx + 6, cy_t - 4, 3, 5, "H0")
            dg.rect(cx + 6, cy_t - 3, 2, 3, "H2")

        # Slender arched neck & falcon head
        neck_top_y = int(round(h * 0.36)) + bob + drop
        for ni in range(7):
            u = ni / 6.0
            nx = int(round(cx + 2 * sc + u * 3 * sc))
            ny = int(round(cy_t - 4 * sc - u * (cy_t - 4 * sc - neck_top_y)))
            nr = max(1.8, 3.2 * sc * (1.0 - u * 0.25))
            dg.ellipse(nx, ny, nr, nr * 0.9, "SG1")
            dg.ellipse(nx + 1, ny, nr * 0.55, nr * 0.55, "SG2")

        hx = cx + int(round(5 * sc))
        hy = int(round(h * 0.32)) + bob + drop
        _paint_34_dragon_head(
            dg, hx, hy,
            col_hi="SG2", col_mid="SG1", col_rim="SG0", col_horn="SG3", col_eye="Y2",
            scale=max(0.58, sc * 0.82), open_mouth=False, facing_dir=1,
        )
        # Double swept silver ear-crest plumes characteristic of Silver-Slate Greylings
        p_dx = max(4, int(round(9 * sc)))
        p_dy = max(3, int(round(7 * sc)))
        dg.line(hx - 2, hy - 2, hx - p_dx, hy - p_dy, "SG3")
        dg.line(hx - 2, hy - 1, hx - p_dx + 1, hy - p_dy + 1, "W5")
        if stage in ("y3", "y5"):
            dg.line(hx - 3, hy, hx - p_dx - 2, hy - p_dy + 3, "SG3")
            dg.pset(hx - p_dx - 2, hy - p_dy + 3, "W5")

        dg.add_outline("DN", selective_hue=True)
        return dg

    for frame in (0, 1):
        dg1 = _paint_greyling("y1", frame=frame, hurt=False)
        dg1.save_png(os.path.join(sprites_dir, f"dragon_greyling_{frame}.png"))
        if frame == 0:
            dg1.save_png(os.path.join(sprites_dir, "dragon_greyling.png"))
        _paint_greyling("y3", frame=frame, hurt=False).save_png(os.path.join(sprites_dir, f"dragon_greyling_y3_{frame}.png"))
        _paint_greyling("y5", frame=frame, hurt=False).save_png(os.path.join(sprites_dir, f"dragon_greyling_y5_{frame}.png"))

    _paint_greyling("y1", frame=0, hurt=True).save_png(os.path.join(sprites_dir, "dragon_greyling_hurt.png"))

    # Helper: Sculpted Dying / Reveal / Dead Unseen Black-Scaled Dragon (112x84 -> 224x168)
    def _build_fallen_black_dragon(mode: str, breath: int = 0) -> PixelCanvas:
        db = PixelCanvas(112, 84)
        slump = 3 if mode == "dead" else 0
        by = slump

        # Grounded ash crater shadow beneath chest, flank & tail (fractional radii prevent cardinal spikes)
        db.ellipse(54, 60, 41.3, 15.3, (16, 15, 22, 122))
        db.ellipse(48, 57, 29.4, 11.4, (12, 10, 16, 136))

        # Sinuous tapering S-curved tail cradling bottom edge toward nest hollow
        tail_pts = []
        for s in range(52):
            t = s / 51.0
            if t < 0.45:
                u = t / 0.45
                tx = 38 - u * 21 + math.sin(u * math.pi) * -3
                ty = 48 + by + u * 16
            else:
                u = (t - 0.45) / 0.55
                tx = 17 + u * 66
                ty = 64 + by * 0.6 + math.sin(u * math.pi) * 7.5 - u * 3.0
            rad = max(1.3, 5.2 * (1.0 - t * 0.76))
            tail_pts.append((int(round(tx)), int(round(ty)), rad, s))
        for tx, ty, rad, s in tail_pts:
            db.ellipse(tx, ty + 1, rad, max(1.0, rad * 0.78), "O0")
            db.ellipse(tx, ty, max(1.0, rad * 0.85), max(1.0, rad * 0.68), "O1")
            if s % 4 == 0:
                db.pset(tx, ty - max(1, int(rad * 0.55)), "O3")
                if s % 8 == 0 and rad > 1.8:
                    db.pset(tx + 1, ty - max(1, int(rad * 0.55)), "CS2")
            elif s % 4 == 2:
                db.pset(tx, ty, "O2")
        # Barbed tail spade tip pointing lovingly near the egg hollow
        sp_x, sp_y = tail_pts[-1][0], tail_pts[-1][1]
        db.line(sp_x, sp_y, sp_x + 5, sp_y - 2, "O2")
        db.line(sp_x + 1, sp_y + 1, sp_x + 4, sp_y + 2, "O0")
        db.pset(sp_x + 5, sp_y - 2, "O3")

        # Far/Left tattered anatomical bat-wing splayed behind torso
        l_sh = (44, 38 + by)
        l_elb = (31, 27 + by)
        l_wri = (24, 21 + by)
        l_tips = [(8, 37 + by), (16, 48 + by), (26, 51 + by), (35, 48 + by)]
        # Polygon-free triangle fan membrane fill with scalloped edges & torn hunter notch
        def _fill_tri_wing(p0, p1, p2, notch_hole=False):
            minx = max(0, min(p0[0], p1[0], p2[0]))
            maxx = min(111, max(p0[0], p1[0], p2[0]))
            miny = max(0, min(p0[1], p1[1], p2[1]))
            maxy = min(83, max(p0[1], p1[1], p2[1]))
            denom = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
            if denom == 0:
                return
            for py in range(miny, maxy + 1):
                for px in range(minx, maxx + 1):
                    a = ((p1[1] - p2[1]) * (px - p2[0]) + (p2[0] - p1[0]) * (py - p2[1])) / denom
                    b = ((p2[1] - p0[1]) * (px - p2[0]) + (p0[0] - p2[0]) * (py - p2[1])) / denom
                    c = 1.0 - a - b
                    if a >= 0.0 and b >= 0.0 and c >= 0.0:
                        # Scallop trim along trailing web (b+c near 1, middle between b & c)
                        if a < 0.22 and abs(b - c) < 0.28 and (a + 0.14 * (1.0 - abs(b - c) * 3.0)) < 0.22:
                            continue
                        if notch_hole and abs(px - 19) <= 2 and abs(py - (35 + by)) <= 2:
                            continue
                        if a > 0.65:
                            col = "O2" if (px + py) % 2 else "O1"
                        elif b < 0.15 or c < 0.15:
                            col = "O0"
                        else:
                            col = "O1" if ((px * 3 + py * 5) % 7) else "O2"
                        db.pset(px, py, col)

        _fill_tri_wing(l_wri, l_tips[0], l_tips[1], notch_hole=True)
        _fill_tri_wing(l_wri, l_tips[1], l_tips[2], notch_hole=True)
        _fill_tri_wing(l_sh, l_wri, l_tips[2])
        _fill_tri_wing(l_sh, l_tips[2], l_tips[3])
        db.line(l_sh[0], l_sh[1], l_elb[0], l_elb[1], "O3")
        db.line(l_elb[0], l_elb[1], l_wri[0], l_wri[1], "O3")
        for ti, tip in enumerate(l_tips):
            src = l_wri if ti < 3 else l_sh
            db.line(src[0], src[1], tip[0], tip[1], "O2" if ti > 0 else "O3")
        db.rect(l_wri[0] - 1, l_wri[1] - 2, 2, 2, "C4")

        # Hind thigh & coiled clawed leg anchored in dirt
        db.ellipse(38, 49 + by, 10.5, 8.5, "O0")
        db.ellipse(38, 48 + by, 8.5, 6.8, "O1")
        db.ellipse(36, 45 + by, 5.5, 4.0, "O2")
        db.line(33, 55 + by, 28, 59 + by, "O1")
        db.pset(27, 60 + by, "C3")

        # Sculpted heavy obsidian ribcage & shoulder mass (gentle chest heave in frame 1)
        rb = by - breath
        db.ellipse(50, 44 + rb, 17.5, 13.0, "O0")
        db.ellipse(50, 43 + rb, 15.2, 10.8, "O1")
        db.ellipse(48, 39 + rb, 11.5, 7.6, "O2")
        # Carapace scale plate bands & moonlight dorsal ridge spines
        for idx, rx in enumerate(range(37, 62, 4)):
            plate_y = 33 + rb + abs(rx - 49) // 5
            db.line(rx, plate_y + 1, rx - 2, plate_y + 7, "O0")
            db.line(rx + 1, plate_y + 1, rx - 1, plate_y + 6, "O2")
            db.rect(rx, plate_y - 2, 2, 3, "O3")
            if idx % 2 == 0:
                db.pset(rx, plate_y - 3, "CS2")
        # Sinuous plated neck connecting chest smoothly forward-right to cranium
        for i in range(18):
            u = i / 17.0
            nx = int(58 + u * 16)
            ny = int(43 + by + math.sin(u * math.pi) * -2.5 + u * 7.5)
            nrad = 6.2 - u * 1.3
            db.ellipse(nx, ny + 1, nrad, nrad * 0.88, "O0")
            db.ellipse(nx, ny, nrad * 0.82, nrad * 0.72, "O1")
            if i % 3 == 0:
                db.pset(nx, ny - int(nrad * 0.65), "O3")
                db.pset(nx + 1, ny + int(nrad * 0.55), "CS")

        # Heavy foreleg braced forward under chest & gripping earth beside head
        db.ellipse(57, 50 + by, 6.0, 5.0, "O0")
        db.ellipse(57, 49 + by, 4.6, 3.8, "O2")
        db.line(58, 52 + by, 63, 58 + by, "O1")
        db.line(59, 52 + by, 64, 58 + by, "O2")
        db.ellipse(67, 59 + by, 4.8, 2.8, "O0")
        db.ellipse(66, 58 + by, 3.8, 2.0, "O1")
        for cx_t, cy_t in ((69, 60 + by), (72, 59 + by), (66, 61 + by)):
            db.line(cx_t, cy_t, cx_t + 2, cy_t + 1, "C4")

        # Anatomical Near/Right Wing: protective cape in dying, raised canopy in reveal/breath, limp in dead
        r_sh = (54, 41 + rb)
        if mode in ("reveal", "breath"):
            r_elb = (53, 25)
            r_wri = (56, 15)
            r_tips = [(85, 16), (80, 29), (71, 36), (62, 36)]
        elif mode == "dead":
            r_elb = (59, 36 + by)
            r_wri = (68, 34 + by)
            r_tips = [(91, 44 + by), (83, 51 + by), (72, 51 + by), (63, 47 + by)]
        else:
            r_elb = (59, 30 + rb)
            r_wri = (68, 25 + rb)
            r_tips = [(88, 33 + rb), (84, 44 + rb), (75, 47 + rb), (66, 44 + rb)]

        _fill_tri_wing(r_wri, r_tips[0], r_tips[1])
        _fill_tri_wing(r_wri, r_tips[1], r_tips[2])
        _fill_tri_wing(r_sh, r_wri, r_tips[2])
        _fill_tri_wing(r_sh, r_tips[2], r_tips[3])
        db.line(r_sh[0], r_sh[1], r_elb[0], r_elb[1], "O3")
        db.line(r_elb[0], r_elb[1], r_wri[0], r_wri[1], "CS2")
        for ti, tip in enumerate(r_tips):
            src = r_wri if ti < 3 else r_sh
            db.line(src[0], src[1], tip[0], tip[1], "O3" if ti < 2 else "O2")
        db.rect(r_wri[0], r_wri[1] - 1, 2, 2, "C4")

        # Sculpted Horned Dragon Head & Tapered Jaws facing down-right (or braced east in breath)
        hx, hy = (77, 48 + by - breath) if mode == "breath" else (77, 50 + by)
        db.ellipse(hx, hy, 8.3, 6.2, "O0")
        db.ellipse(hx, hy - 1, 7.1, 4.9, "O1")
        db.ellipse(hx - 1, hy - 2, 4.6, 2.9, "O2")
        # Tapered sculpted snout bridge & subtle flared muzzle
        for step_s in range(15):
            u = step_s / 14.0
            sx = int(hx + 3 + u * 14)
            sy = int(hy + u * (1.2 if mode == "breath" else 3.0))
            half_h = max(2, int(3.8 * (1.0 - u * 0.50)))
            for py in range(sy - half_h, sy + half_h):
                col = "O2" if py <= sy - half_h + 1 else ("O0" if py == sy + half_h - 1 else "O1")
                db.pset(sx, py, col)
            if step_s in (3, 7, 11):
                db.pset(sx, sy - half_h, "O3")
        db.rect(hx + 14, hy + (0 if mode == "breath" else 1), 2, 2, "O3")  # flared nostril crest
        # Parted lower mandible (widely flared with amber throat glow when clearing Stone Causeway)
        if mode == "breath":
            db.line(hx + 2, hy + 4, hx + 16, hy + 8, "O0")
            db.line(hx + 3, hy + 5, hx + 15, hy + 9, "O1")
            db.line(hx + 6, hy + 3, hx + 16, hy + 4, "Y1")
            db.line(hx + 8, hy + 4, hx + 17, hy + 5, "Y3")
            db.pset(hx + 14, hy + 6, "L0")
            db.pset(hx + 11, hy + 6, "L1")
        else:
            db.line(hx + 2, hy + 4, hx + 15, hy + 5, "O0")
            db.line(hx + 3, hy + 5, hx + 14, hy + 6, "O1")
            db.pset(hx + 13, hy + 4, "L0")  # lower canine fang
            db.pset(hx + 10, hy + 4, "L1")
        # Sweeping ribbed slate-ivory horns & jaw spurs
        for off_y, col_h in ((0, "C3"), (-1, "C2"), (1, "C0")):
            db.line(hx - 3, hy - 4 + off_y, hx - 12, hy - 13 + off_y, col_h)
            db.line(hx - 12, hy - 13 + off_y, hx - 17, hy - 15 + off_y, "C4" if off_y == 0 else col_h)
        db.line(hx - 5, hy - 1, hx - 13, hy - 7, "C2")
        db.line(hx - 5, hy + 3, hx - 11, hy + 1, "O3")  # cheek frill spikes
        # Soulful amber dragon eye (bright & protective in dying/reveal/breath, gently closed in dead)
        if mode == "dead":
            db.line(hx + 2, hy - 1, hx + 6, hy, "K")
            db.line(hx + 2, hy - 2, hx + 6, hy - 1, "O3")
        else:
            db.line(hx + 1, hy - 3, hx + 6, hy - 2, "O3")  # brow ridge
            db.rect(hx + 2, hy - 1, 4, 2, "Y1")
            db.pset(hx + 2, hy - 1, "Y3")
            db.pset(hx + 4, hy, "K")
            db.pset(hx + 4, hy - 1, "Y0")

        # Deep Crimson Wound & Embedded Iron-Bound Church Ballista Quarrel
        wx, wy = 45, 39 + rb
        db.ellipse(wx, wy, 3.4, 2.3, "DO")
        db.ellipse(wx, wy, 2.6, 1.8, "BLD")
        db.pset(wx + 1, wy, "BLD2")
        db.line(wx - 1, wy + 2, wx + 1, wy + 5, "BLD")  # blood trickle down scale seam
        db.line(wx, wy - 1, wx - 11, wy - 18, "T0")
        db.line(wx + 1, wy - 1, wx - 10, wy - 18, "T2")
        db.pset(wx - 1, wy - 2, "C3")  # iron socket collar
        db.pset(wx, wy - 3, "C4")
        db.line(wx - 9, wy - 16, wx - 13, wy - 21, "I0")
        db.rect(wx - 13, wy - 21, 5, 4, "I0")
        db.line(wx - 12, wy - 20, wx - 9, wy - 17, "I1")
        db.pset(wx - 11, wy - 20, "Y1")

        db.add_outline("DO", selective_hue=True)
        return db

    # 3. Dying Unseen Black-Scaled Dragon (112x84 -> 224x168, 2 gentle breath frames)
    for frame in (0, 1):
        db = _build_fallen_black_dragon("dying", breath=1 if frame == 1 else 0)
        db.save_png(os.path.join(sprites_dir, f"dragon_black_dying_{frame}.png"))
        if frame == 0:
            db.save_png(os.path.join(sprites_dir, "dragon_black_dying.png"))

    # Helper for 3/4 Elevated Aerial Flight Dragons (Reaper, Longwing, Black Fly)
    def _paint_34_flying_dragon(w: int, h: int, frame: int, colors: dict, outline: str, wounded: bool = False) -> PixelCanvas:
        df = PixelCanvas(w, h)
        cx, cy = int(round(w * 0.48)), int(round(h * 0.56))
        sc = w / 88.0
        upstroke = frame == 0
        # Sweeping wing beat: high V arch on frame 0, powerful downstroke sweep on frame 1
        l_elb = (cx - int(round(12 * sc)), cy - int(round((14 if upstroke else 2) * sc)))
        l_wri = (cx - int(round(20 * sc)), cy - int(round((24 if upstroke else 4) * sc)))
        l_tips = [
            (max(2, cx - int(round(39 * sc))), cy - int(round((14 if upstroke else -12) * sc))),
            (max(4, cx - int(round(32 * sc))), cy + int(round((2 if upstroke else 16) * sc))),
            (max(6, cx - int(round(21 * sc))), cy + int(round((6 if upstroke else 14) * sc))),
        ]
        r_elb = (cx + int(round(10 * sc)), cy - int(round((16 if upstroke else 4) * sc)))
        r_wri = (cx + int(round(17 * sc)), cy - int(round((26 if upstroke else 6) * sc)))
        r_tips = [
            (min(w - 3, cx + int(round(37 * sc))), cy - int(round((16 if upstroke else -10) * sc))),
            (min(w - 5, cx + int(round(30 * sc))), cy + int(round((0 if upstroke else 14) * sc))),
            (min(w - 7, cx + int(round(19 * sc))), cy + int(round((4 if upstroke else 12) * sc))),
        ]
        _draw_wing_quad(df, (cx - int(round(4 * sc)), cy - int(round(3 * sc))), l_elb, l_wri, l_tips, colors, arch_depth=2.2)
        _draw_wing_quad(df, (cx + int(round(5 * sc)), cy - int(round(3 * sc))), r_elb, r_wri, r_tips, colors, arch_depth=2.2)

        # Whipping sinuous aerial tail trailing back-left
        wag = -2.0 if frame == 0 else 2.0
        for ti in range(20):
            u = ti / 19.0
            tx = int(round(cx - 8 * sc - u * 23 * sc))
            ty = int(round(cy + 2 * sc + math.sin(u * math.pi * 1.3) * 4 * sc - u * 11 * sc + wag * u))
            tr = max(1.1, 3.0 * sc * (1.0 - u * 0.6))
            df.ellipse(tx, ty + 1, tr, tr * 0.8, colors["rim"])
            df.ellipse(tx, ty, tr * 0.85, tr * 0.72, colors["mid"])
        df.ellipse(max(3, int(round(cx - 31 * sc))), max(4, int(round(cy - 8 * sc + wag))), 3.0 * sc, 1.8 * sc, colors["hi"])

        # Tucked clawed hind legs in flight
        for lx_off in (-5, 4):
            lx = cx + int(round(lx_off * sc))
            ly = cy + int(round(9 * sc))
            df.line(lx, ly - 3, lx - 3, ly + 4, colors["mid"])
            df.pset(lx - 4, ly + 5, colors["claw"])
            df.pset(lx - 2, ly + 5, colors["claw"])

        # Aerodynamic pitched 3/4 chest & scaled back
        df.ellipse(cx, cy, 11.5 * sc, 7.6 * sc, colors["rim"])
        df.ellipse(cx, cy - 1, 10.0 * sc, 6.4 * sc, colors["mid"])
        df.ellipse(cx + 1, cy - 2, 6.6 * sc, 4.0 * sc, colors["hi"])

        # Forward-thrust arched neck & horned head facing 3/4 down-right
        hx = cx + int(round(13 * sc))
        hy = cy - int(round(7 * sc))
        for ni in range(7):
            u = ni / 6.0
            nx = int(round(cx + 5 * sc + u * (hx - cx - 5 * sc)))
            ny = int(round(cy - 2 * sc + u * (hy - cy + 2 * sc)))
            nr = max(2.2, 4.0 * sc * (1.0 - u * 0.25))
            df.ellipse(nx, ny, nr, nr * 0.9, colors["mid"])
            df.ellipse(nx, ny - 1, nr * 0.6, nr * 0.55, colors["hi"])
        _paint_34_dragon_head(
            df, hx, hy,
            col_hi=colors["hi"], col_mid=colors["mid"], col_rim=colors["rim"],
            col_horn=colors["horn"], col_eye=colors["eye"],
            scale=sc * 0.95, open_mouth=False, facing_dir=1,
        )

        if wounded:
            wx, wy = cx - int(round(3 * sc)), cy - int(round(2 * sc))
            df.ellipse(wx, wy, 3.0, 2.0, "BLD")
            df.line(wx, wy - 1, wx - 8, wy - 10, "T2")
            df.rect(wx - 10, wy - 13, 4, 4, "I1")

        df.add_outline(outline, selective_hue=True)
        return df

    # 4. Wild Yellow Reaper Middleweight (80x64, 3/4 aerial flight)
    reaper_cols = {"hi": "BL2", "mid": "Y1", "rim": "BL1", "pat": "Y0", "pat_mod": 8, "bone": "Y2", "bone_shad": "BL1", "rib": "BL2", "claw": "C4", "horn": "C3", "eye": "I1"}
    for frame in (0, 1):
        dr = _paint_34_flying_dragon(80, 64, frame, reaper_cols, "DK", wounded=False)
        dr.save_png(os.path.join(sprites_dir, f"dragon_reaper_{frame}.png"))
        if frame == 0:
            dr.save_png(os.path.join(sprites_dir, "dragon_reaper.png"))

    # 5. Wild Longwing Acid-Breather (84x68, 3/4 aerial flight)
    longwing_cols = {"hi": "R4", "mid": "R3", "rim": "D1", "pat": "D1", "pat_mod": 9, "bone": "R4", "outer_bone": "Y2", "bone_shad": "D0", "rib": "Y2", "claw": "C4", "horn": "Y2", "eye": "E2"}
    for frame in (0, 1):
        dl = _paint_34_flying_dragon(84, 68, frame, longwing_cols, "DR", wounded=False)
        dl.save_png(os.path.join(sprites_dir, f"dragon_longwing_{frame}.png"))
        if frame == 0:
            dl.save_png(os.path.join(sprites_dir, "dragon_longwing.png"))

    # 6. Black-Scaled Dragon Variants: Wing-Lift Reveal, Breath Blast & Dead Stillness (112x84 -> 224x168)
    for variant in ("reveal", "dead"):
        dv = _build_fallen_black_dragon(variant, breath=0)
        dv.save_png(os.path.join(sprites_dir, f"dragon_black_{variant}.png"))
    for frame in (0, 1):
        dbr = _build_fallen_black_dragon("breath", breath=frame)
        dbr.save_png(os.path.join(sprites_dir, f"dragon_black_breath_{frame}.png"))

    # 8. Flying Wild Black-Scaled Dragon for Sky Attack Cutscene (96x72, 3/4 aerial flight)
    blk_cols = {"hi": "O2", "mid": "O1", "rim": "O0", "pat": "CS2", "pat_mod": 9, "bone": "O3", "bone_shad": "O0", "rib": "O2", "claw": "C4", "horn": "C3", "eye": "Y2"}
    for frame in (0, 1):
        dbf = _paint_34_flying_dragon(96, 72, frame, blk_cols, "DO", wounded=True)
        dbf.save_png(os.path.join(sprites_dir, f"dragon_black_fly_{frame}.png"))

    # 9. Coal-Black Obsidian Hatchling (32x32, 2 wing-flutter frames)
    for frame in (0, 1):
        dh = PixelCanvas(32, 32)
        dh.ellipse(16, 26, 7, 3, (18, 18, 22, 95))
        lift = -2 if frame == 1 else 0
        # Stubby little bat wings
        for side in (-1, 1):
            wx0 = 16 + side * 4
            wx1 = 16 + side * 12
            step = 1 if side > 0 else -1
            for wx in range(wx0, wx1 + step, step):
                dist = abs(wx - wx0)
                top_y = 14 + dist // 3 + lift
                bot_y = 21 - dist // 3 + lift
                for wy in range(top_y, bot_y):
                    dh.pset(wx, wy, "O2" if wy == top_y else "O1")
            dh.line(wx0, 14 + lift, wx1, 16 + lift, "O3")
        # Curled small tail
        dh.line(15, 22, 10, 25, "O1")
        dh.line(10, 25, 8, 23, "O2")
        # Plump round black hatchling belly & chest
        dh.ellipse(16, 19, 4.8, 5.2, "O0")
        dh.ellipse(16, 19, 3.6, 4.0, "O1")
        dh.ellipse(16, 18, 2.2, 2.5, "O2")
        # Large expressive hatchling head + stub horns + glowing amber eyes
        dh.ellipse(16, 12, 5.0, 4.5, "O0")
        dh.ellipse(16, 12, 4.0, 3.6, "O1")
        dh.ellipse(16, 11, 2.8, 2.2, "O2")
        dh.line(13, 8, 11, 5, "C3")
        dh.line(19, 8, 21, 5, "C3")
        dh.rect(13, 12, 2, 2, "Y2")
        dh.rect(17, 12, 2, 2, "Y2")
        dh.pset(13, 12, "Y3")
        dh.pset(17, 12, "Y3")
        dh.add_outline("DO", selective_hue=True)
        dh.save_png(os.path.join(sprites_dir, f"dragon_black_hatchling_{frame}.png"))

    # 10. Stage 1 Golden Prophecy Hatchling (24x22, 3 dirs x 2 flutter/step frames)
    # Cat-sized soot-obsidian newborn dragonet with cracking molten-gold seams beneath.
    for frame in (0, 1):
        lift = -2 if frame == 1 else 0
        stride = 1 if frame == 1 else -1

        # DOWN (facing viewer, 3/4 top-down)
        hd = PixelCanvas(24, 22)
        hd.ellipse(12, 18, 5.5, 2.2, (12, 14, 18, 95))
        # Whipping curled tail peeking behind right hip
        hd.line(15, 16, 19 + frame, 18, "O0")
        hd.line(15, 15, 19 + frame, 17, "O2")
        hd.pset(20 if frame == 1 else 19, 17, "Y2")
        # Fluttering soot wings with glowing gold wing-joint bone
        for side in (-1, 1):
            for i in range(1, 7):
                wx = 12 + side * (3 + i)
                top_y = 8 + lift + (i // 3)
                bot_y = 14 + lift - (i // 3)
                for wy in range(top_y, bot_y + 1):
                    col = "O0" if wy == bot_y else ("O1" if i < 5 else "O2")
                    hd.pset(wx, wy, col)
            # Leading gold-seamed spar & tiny claw spark
            hd.line(12 + side * 4, 9 + lift, 12 + side * 8, 9 + lift, "Y1")
            hd.pset(12 + side * 4, 8 + lift, "Y2")
            hd.pset(12 + side * 9, 9 + lift, "C4")
        # Plump dragonet torso & stepping fore/hind paws
        hd.ellipse(12, 14, 4.2, 4.4, "O0")
        hd.ellipse(12, 14, 3.3, 3.5, "O1")
        hd.ellipse(12, 13, 2.2, 2.2, "O2")
        # Molten gold scale-cracks showing on chest & ribs
        hd.line(11, 13, 11, 16, "Y1")
        hd.pset(12, 13, "Y2")
        hd.pset(12, 15, "Y3")
        hd.pset(10, 14, "Y1")
        hd.pset(14, 14, "Y1")
        hd.rect(8, 17 + (0 if frame == 0 else -1), 2, 2, "O2")
        hd.rect(14, 17 + (-1 if frame == 0 else 0), 2, 2, "O2")
        # Expressive soot-black head, stub horns, bright amber eyes
        hd.ellipse(12, 8, 4.4, 3.8, "O0")
        hd.ellipse(12, 8, 3.5, 3.0, "O1")
        hd.ellipse(12, 7, 2.4, 1.8, "O2")
        hd.line(9, 4, 8, 2, "C3")
        hd.line(15, 4, 16, 2, "C3")
        hd.pset(12, 5, "Y2")  # forehead gold diamond seam
        hd.pset(12, 6, "Y1")
        for ex in (9, 14):
            hd.rect(ex, 8, 2, 2, "Y2")
            hd.pset(ex, 8, "Y3")
        hd.rect(11, 10, 2, 1, "O3")
        hd.add_outline("DO", selective_hue=True)
        hd.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_down_{frame}.png"))

        # UP (facing away, golden dorsal ridge & animated tail)
        hu = PixelCanvas(24, 22)
        hu.ellipse(12, 18, 5.5, 2.2, (12, 14, 18, 95))
        for side in (-1, 1):
            for i in range(1, 7):
                wx = 12 + side * (3 + i)
                top_y = 7 + lift + (i // 3)
                bot_y = 13 + lift - (i // 3)
                for wy in range(top_y, bot_y + 1):
                    hu.pset(wx, wy, "O2" if wy == top_y else "O1")
            hu.line(12 + side * 4, 8 + lift, 12 + side * 8, 8 + lift, "Y1")
            hu.pset(12 + side * 9, 8 + lift, "C4")
        # Back torso + glowing shedding dorsal spine
        hu.ellipse(12, 12, 4.0, 4.4, "O0")
        hu.ellipse(12, 12, 3.0, 3.5, "O1")
        hu.line(12, 9, 12, 16, "Y1")
        hu.pset(12, 10, "Y3")
        hu.pset(12, 13, "Y2")
        hu.pset(12, 15, "Y3")
        # Curving agile tail towards camera
        t_dx = -1 if frame == 0 else 1
        hu.line(12, 16, 12 + t_dx, 19, "O1")
        hu.line(12 + t_dx, 19, 13 + t_dx * 2, 20, "Y1")
        hu.pset(13 + t_dx * 2, 20, "Y2")
        # Crown back & swept horns
        hu.ellipse(12, 7, 3.8, 3.2, "O0")
        hu.ellipse(12, 7, 2.8, 2.4, "O1")
        hu.line(9, 4, 8, 2, "C3")
        hu.line(15, 4, 16, 2, "C3")
        hu.pset(12, 5, "Y2")
        hu.add_outline("DO", selective_hue=True)
        hu.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_up_{frame}.png"))

        # SIDE (facing RIGHT cleanly for flip_h left/right mirroring)
        hs = PixelCanvas(24, 22)
        hs.ellipse(12, 18, 6.2, 2.2, (12, 14, 18, 95))
        # Whip tail streaming left with gold tip spark
        tail_y = 14 if frame == 0 else 12
        hs.line(8, 14, 4, tail_y, "O1")
        hs.line(4, tail_y, 2, tail_y + (1 if frame == 0 else -1), "O2")
        hs.pset(2, tail_y + (1 if frame == 0 else -1), "Y2")
        # Hind & fore stepping legs
        hs.rect(8 - stride, 16, 2, 3, "O1")
        hs.rect(14 + stride, 16, 2, 3, "O2")
        hs.pset(9 - stride, 18, "C3")
        hs.pset(15 + stride, 18, "C3")
        # Plump dragonet fuselage with flank gold seams peeking beneath obsidian
        hs.ellipse(11, 13, 4.8, 3.5, "O0")
        hs.ellipse(11, 13, 3.8, 2.6, "O1")
        hs.ellipse(11, 12, 2.6, 1.6, "O2")
        hs.pset(10, 12, "Y2")
        hs.pset(11, 13, "Y3")
        hs.pset(13, 13, "Y1")
        # Upper fluttering wing arching back-up
        wing_lift = -2 if frame == 1 else 0
        for i in range(7):
            wx = 11 - i
            top_y = 6 + wing_lift + i // 3
            bot_y = 11 + wing_lift - i // 4
            for wy in range(top_y, bot_y + 1):
                hs.pset(wx, wy, "O2" if wy == top_y else ("O1" if (wx + wy) % 3 else "O0"))
        hs.line(12, 9 + wing_lift, 6, 6 + wing_lift, "Y1")
        hs.pset(6, 6 + wing_lift, "Y2")
        # Alert head & tapered muzzle facing right
        hs.ellipse(16, 9, 3.6, 3.2, "O0")
        hs.ellipse(16, 9, 2.8, 2.4, "O1")
        hs.rect(18, 8, 4, 3, "O1")
        hs.line(18, 8, 21, 8, "O2")
        hs.pset(21, 9, "Y1")      # tiny nostril glint
        hs.line(15, 6, 13, 3, "C3") # swept ear-horn
        hs.pset(15, 6, "Y2")
        hs.rect(17, 8, 2, 2, "Y2")
        hs.pset(17, 8, "Y3")
        hs.add_outline("DO", selective_hue=True)
        hs.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_side_{frame}.png"))

        # DIAGONAL DOWN-RIGHT (3/4 front-right cute walking dragonet; flip_h mirrors left)
        hdd = PixelCanvas(24, 22)
        hdd.ellipse(12, 18, 5.8, 2.2, (12, 14, 18, 95))
        # Whip tail curving away up-left with gold tip glint
        tail_dy = 1 if frame == 0 else -1
        hdd.line(9, 15, 5, 13 + tail_dy, "O0")
        hdd.line(5, 13 + tail_dy, 3, 10 + tail_dy, "O2")
        hdd.pset(3, 10 + tail_dy, "Y2")
        # Far-left raised wing + near-left tucked wing with gold spar
        for side_w, (wx_off, wy_off, span) in ((-1, (-4, 0, 5)), (1, (4, 1, 4))):
            for i in range(span):
                wx = 11 + side_w * (3 + i)
                top_y = 7 + lift + wy_off + i // 3
                bot_y = 13 + lift + wy_off - i // 3
                for wy in range(top_y, bot_y + 1):
                    hdd.pset(wx, wy, "O0" if wy == bot_y else ("O1" if i < span - 1 else "O2"))
            hdd.line(11 + side_w * 3, 8 + lift + wy_off, 11 + side_w * (2 + span), 8 + lift + wy_off, "Y1")
            hdd.pset(11 + side_w * (2 + span), 8 + lift + wy_off, "C4")
        # Plump chest angled down-right + alternating stepping paws
        hdd.ellipse(12, 14, 4.4, 3.8, "O0")
        hdd.ellipse(12, 14, 3.4, 2.9, "O1")
        hdd.pset(12, 13, "Y2")
        hdd.pset(13, 14, "Y3")
        hdd.pset(13, 16, "Y1")
        hdd.rect(9 - stride, 16, 2, 3, "O1")
        hdd.rect(14 + stride, 16, 2, 3, "O2")
        # 3/4 cute rounded head, tiny muzzle toward bottom-right, both bright eyes visible
        hdd.ellipse(14, 9, 4.2, 3.5, "O0")
        hdd.ellipse(14, 9, 3.3, 2.7, "O1")
        hdd.ellipse(14, 8, 2.1, 1.6, "O2")
        hdd.line(11, 5, 9, 3, "C3")
        hdd.line(15, 5, 16, 3, "C3")
        hdd.pset(14, 6, "Y2")
        hdd.rect(16, 9, 3, 2, "O1")
        hdd.pset(18, 10, "Y1")
        hdd.rect(12, 8, 2, 2, "Y2")
        hdd.pset(12, 8, "Y3")
        hdd.rect(15, 8, 2, 2, "Y2")
        hdd.pset(15, 8, "Y3")
        hdd.add_outline("DO", selective_hue=True)
        hdd.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_diag_down_{frame}.png"))

        # DIAGONAL UP-RIGHT (3/4 back-right cute walking dragonet; flip_h mirrors left)
        hdu = PixelCanvas(24, 22)
        hdu.ellipse(12, 18, 5.6, 2.2, (12, 14, 18, 95))
        # Stepped legs
        hdu.rect(9 - stride, 16, 2, 3, "O1")
        hdu.rect(14 + stride, 16, 2, 3, "O2")
        # Fluttering back wings across diagonal shoulders
        for i in range(6):
            wx = 10 - i
            top_y = 6 + lift + i // 3
            bot_y = 12 + lift - i // 3
            for wy in range(top_y, bot_y + 1):
                hdu.pset(wx, wy, "O2" if wy == top_y else "O1")
        hdu.line(10, 7 + lift, 5, 7 + lift, "Y1")
        hdu.pset(5, 7 + lift, "C4")
        # 3/4 back torso + glowing shedding dorsal spine seams
        hdu.ellipse(12, 13, 4.2, 4.0, "O0")
        hdu.ellipse(12, 13, 3.2, 3.1, "O1")
        hdu.line(11, 10, 12, 16, "Y1")
        hdu.pset(11, 11, "Y3")
        hdu.pset(12, 14, "Y2")
        # Curving agile tail trailing bottom-left with gold tip spark
        t_off = -1 if frame == 0 else 1
        hdu.line(10, 16, 6, 18 + t_off, "O1")
        hdu.line(6, 18 + t_off, 4, 19 + t_off, "Y1")
        hdu.pset(4, 19 + t_off, "Y2")
        # Crown & swept horns + small profile cheek eye glint on right
        hdu.ellipse(14, 8, 3.8, 3.2, "O0")
        hdu.ellipse(14, 8, 2.8, 2.4, "O1")
        hdu.line(11, 5, 9, 2, "C3")
        hdu.line(15, 5, 16, 2, "C3")
        hdu.pset(13, 6, "Y2")
        hdu.pset(17, 8, "Y3")
        hdu.add_outline("DO", selective_hue=True)
        hdu.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_diag_up_{frame}.png"))

    # EATING / EMBER-BREATH ACTION FRAMES (`dragon_gold_s1_eat_0.png` & `_1.png`, `24x22` side-right mirrorable)
    #   eat_0: lowered eager open-jaw chomp lunge forward-right (also reads crisply for ember-spew posture!)
    #   eat_1: head tossed happily up swallowing with crescent squint, puffed gold throat & high wagging tail
    for ef in range(2):
        he = PixelCanvas(24, 22)
        he.ellipse(12, 18, 6.2, 2.2, (12, 14, 18, 95))
        # Tail curling enthusiastically high on swallow `_1`
        if ef == 0:
            he.line(7, 14, 3, 12, "O1")
            he.pset(2, 11, "Y2")
        else:
            he.line(7, 13, 3, 9, "O1")
            he.line(3, 9, 2, 6, "O2")
            he.pset(2, 6, "Y3")
        # Planted bracing paws
        he.rect(8, 16, 2, 3, "O1")
        he.rect(14, 16, 2, 3, "O2")
        he.pset(9, 18, "C3")
        he.pset(15, 18, "C3")
        # Torso leaning forward (`ef == 0`) or upright happy swallow (`ef == 1`)
        ty = 13 if ef == 0 else 12
        he.ellipse(11, ty, 4.6, 3.4, "O0")
        he.ellipse(11, ty, 3.6, 2.5, "O1")
        he.pset(11, ty, "Y2")
        he.pset(13, ty + 1, "Y3")
        # Excited fluttering wing raised back-up
        wl = -2 if ef == 0 else -1
        for i in range(6):
            wx = 10 - i
            for wy in range(6 + wl + i // 3, 11 + wl - i // 4 + 1):
                he.pset(wx, wy, "O2" if wy == 6 + wl + i // 3 else "O1")
        he.line(11, 8 + wl, 5, 5 + wl, "Y2")
        he.pset(5, 5 + wl, "Y3")

        if ef == 0:
            # Lunging forward-right with WIDE OPEN EMBER-LIT JAWS (`x=15..22, y=7..15`)
            he.ellipse(16, 10, 3.6, 3.0, "O0")
            he.ellipse(16, 10, 2.8, 2.2, "O1")
            he.line(18, 8, 22, 8, "O2", 2)      # upper snout open high
            he.rect(18, 10, 3, 2, "Y2")         # warm golden inner mouth glow
            he.pset(20, 10, "Y3")
            he.line(18, 13, 22, 14, "O1", 2)    # lowered open jaw snapping down
            he.line(15, 7, 13, 4, "C3")
            he.rect(16, 8, 2, 2, "Y2")
            he.pset(17, 8, "EW")
        else:
            # Tilted happily upward swallowing with happy closed crescent eye (`^`) & glowing cheek!
            he.ellipse(15, 8, 3.6, 3.2, "O0")
            he.ellipse(15, 8, 2.8, 2.4, "O1")
            he.line(17, 6, 21, 5, "O2", 2)      # upturned happy snout
            he.rect(14, 10, 3, 2, "Y1")         # warm swallowed throat pulse
            he.pset(15, 10, "Y3")
            he.line(14, 5, 12, 2, "C3")
            # Happy curved eye glint (`Y3`)
            he.pset(16, 7, "Y3")
            he.pset(17, 6, "Y3")
            he.pset(18, 7, "Y2")

        he.add_outline("DO", selective_hue=True)
        he.save_png(os.path.join(sprites_dir, f"dragon_gold_s1_eat_{ef}.png"))

    # Warm carved ration steak morsel (`prop_meat_cut.png`, `12x12`) tossed on feeding
    mc = PixelCanvas(12, 12)
    mc.ellipse(6, 7, 4.5, 3.0, "R0")
    mc.ellipse(6, 6, 3.8, 2.4, "R2")
    mc.ellipse(5, 5, 2.2, 1.4, "R3")
    mc.rect(8, 5, 2, 2, "L0")  # marrow bone gleam
    mc.pset(4, 6, "R4")
    mc.add_outline("DK", selective_hue=True)
    mc.save_png(os.path.join(sprites_dir, "prop_meat_cut.png"))



