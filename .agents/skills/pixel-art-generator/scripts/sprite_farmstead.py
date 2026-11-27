"""
Queue 15 & 16 Pixel-Art Sprites: Brabant Farmstead Hub, Crops, Crows, Icons & Fen Hen Livestock.
Palette-locked to the 32-color Medieval Flemish & Dragon Palette (pixel_art_lib.PAL).
"""

import os
from pixel_art_lib import PAL, PixelCanvas


def _save(c: PixelCanvas, sprites_dir: str, fname: str) -> None:
    c.save_png(os.path.join(sprites_dir, fname))


def _make_mail_perch(sprites_dir: str) -> None:
    """24x28: Mortised oak perch post with mossy base, brass finial & crimson-waxed courier satchel."""
    c = PixelCanvas(24, 28)
    c.ellipse(12, 26, 7.0, 2.0, (14, 16, 18, 95))
    # Mossy stone collar at base
    c.ellipse(12, 24, 5.2, 2.4, "C1")
    c.ellipse(12, 23, 4.0, 1.8, "C2")
    c.pset(9, 23, "G2")
    c.pset(15, 24, "G1")
    # Vertical oak post with woodgrain highlights
    c.rect(10, 6, 4, 18, "T0")
    c.rect(11, 6, 2, 18, "T2")
    c.line(11, 8, 11, 22, "T3")
    # Beveled cross-bar perch & brass finial cap
    c.rect(4, 6, 16, 3, "T1")
    c.line(4, 6, 19, 6, "T3")
    c.rect(11, 3, 2, 3, "Y1")
    c.pset(11, 3, "Y3")
    c.pset(4, 7, "Y1")
    c.pset(19, 7, "Y1")
    # Hanging leather courier satchel with parchment scroll & crimson wax seal
    c.line(8, 9, 8, 12, "T0")
    c.line(15, 9, 15, 12, "T0")
    c.rect(6, 12, 12, 10, "T1")
    c.rect(7, 13, 10, 8, "T2")
    # Overhanging cream-linen/parchment satchel flap + buckle + crimson seal
    c.rect(6, 12, 12, 5, "L1")
    c.line(7, 12, 16, 12, "L0")
    c.line(7, 16, 16, 16, "L2")
    c.rect(10, 15, 4, 4, "I0")
    c.rect(11, 15, 2, 3, "I1")
    c.pset(11, 16, "I2")
    c.add_outline("DK", selective_hue=True)
    _save(c, sprites_dir, "prop_farm_mail_perch.png")


def _make_signpost(sprites_dir: str) -> None:
    """26x30: Timber Brabant travel fingerpost with 3 staggered pointed wooden arrow boards."""
    c = PixelCanvas(26, 30)
    c.ellipse(13, 28, 7.0, 2.0, (14, 16, 18, 95))
    c.ellipse(13, 26, 4.8, 2.2, "C1")
    c.ellipse(13, 25, 3.6, 1.5, "C2")
    # Main post
    c.rect(11, 3, 4, 23, "T0")
    c.rect(12, 4, 2, 21, "T2")
    c.pset(12, 3, "T3")
    # Top board pointing LEFT (Louvain)
    c.rect(5, 5, 13, 5, "T2")
    c.line(6, 5, 17, 5, "T3")
    c.line(5, 9, 17, 9, "T1")
    for dy in range(1, 4):
        c.line(5 - (2 if dy == 2 else 1), 5 + dy, 5, 5 + dy, "T2")
    c.pset(3, 7, "T3")
    c.line(7, 7, 14, 7, "T0")
    c.rect(12, 5, 2, 5, "C1")
    # Middle board pointing RIGHT (Bruges)
    c.rect(8, 12, 13, 5, "T2")
    c.line(8, 12, 20, 12, "T3")
    c.line(8, 16, 20, 16, "T1")
    for dy in range(1, 4):
        c.line(21, 12 + dy, 21 + (2 if dy == 2 else 1), 12 + dy, "T2")
    c.pset(23, 14, "T3")
    c.line(10, 14, 18, 14, "T0")
    c.rect(12, 12, 2, 5, "C1")
    # Lower board pointing LEFT (Namur / Meuse)
    c.rect(4, 19, 12, 5, "T1")
    c.line(5, 19, 15, 19, "T3")
    for dy in range(1, 4):
        c.line(4 - (2 if dy == 2 else 1), 19 + dy, 4, 19 + dy, "T2")
    c.line(6, 21, 13, 21, "T0")
    c.rect(12, 19, 2, 5, "C1")
    c.add_outline("DK", selective_hue=True)
    _save(c, sprites_dir, "prop_farm_signpost.png")


def _make_seed_shed(sprites_dir: str) -> None:
    """52x42: Roofed timber homestead seed stall with thatch eaves, tied burlap sacks & open ledger."""
    c = PixelCanvas(52, 42)
    c.ellipse(26, 39, 23.0, 3.0, (14, 16, 18, 95))
    # Rear posts & shaded interior backdrop
    c.rect(6, 16, 40, 20, "T0")
    c.rect(8, 17, 36, 16, "T1")
    # Front support posts
    for px in (6, 43):
        c.rect(px, 14, 3, 24, "T1")
        c.line(px + 1, 14, px + 1, 37, "T3")
    # Planked oak counter
    c.rect(5, 25, 42, 12, "T2")
    c.line(5, 25, 46, 25, "T4")
    c.line(5, 26, 46, 26, "T3")
    c.line(5, 31, 46, 31, "T1")
    c.line(5, 36, 46, 36, "T0")
    # Tied burlap seed sacks on left & center
    for sx, sy, w, h, col_m, col_h in (
        (10, 18, 8, 8, "H0", "H2"),
        (19, 19, 8, 7, "L2", "L0"),
    ):
        c.ellipse(sx + w // 2, sy + h // 2 + 1, w * 0.5, h * 0.45, col_m)
        c.ellipse(sx + w // 2, sy + h // 2, w * 0.42, h * 0.35, col_h)
        c.rect(sx + 2, sy, w - 4, 2, "T2")  # cinched tie neck
        c.line(sx + 1, sy + 2, sx + w - 2, sy + 2, "T0")
    # Seed jar + Open Homestead Ledger on right counter
    c.rect(29, 20, 4, 5, "C2")
    c.rect(30, 19, 2, 1, "T2")
    c.rect(34, 19, 10, 6, "T0")
    c.rect(35, 20, 4, 4, "L0")
    c.rect(40, 20, 3, 4, "L1")
    c.line(36, 21, 38, 21, "C1")
    c.line(36, 23, 38, 23, "C1")
    c.line(41, 21, 42, 21, "I1")
    # Pitched golden straw-thatch roof with tiered eaves & ridge beam
    for ry in range(4, 17):
        u = (ry - 4) / 12.0
        half_w = int(12 + u * 13)
        x0 = 26 - half_w
        x1 = 26 + half_w
        for rx in range(x0, x1 + 1):
            if ry <= 6:
                col = "T2" if ry == 4 else "H3"
            elif ry >= 15:
                col = "H0"
            elif (rx + ry * 2) % 4 == 0:
                col = "H2"
            elif (rx + ry) % 5 == 0:
                col = "H0"
            else:
                col = "H1"
            c.pset(rx, ry, col)
    c.line(14, 4, 38, 4, "T3")
    c.add_outline("DK", selective_hue=True)
    _save(c, sprites_dir, "prop_farm_seed_shed.png")


def _make_hoard_alcove(sprites_dir: str) -> None:
    """44x32: Timber-framed golden straw roost piled with coins, silver chalice & ruby treasure."""
    c = PixelCanvas(44, 32)
    c.ellipse(22, 29, 20.0, 3.0, (14, 16, 18, 95))
    # Oak timber roost platform frame
    c.rect(3, 18, 38, 10, "T0")
    c.rect(4, 19, 36, 8, "T2")
    c.line(4, 19, 39, 19, "T3")
    # Golden straw bed
    c.ellipse(22, 21, 16.5, 5.0, "H0")
    c.ellipse(22, 20, 15.0, 4.2, "H1")
    c.ellipse(22, 19, 12.5, 3.2, "H2")
    # Crimson velvet banner cloth drape
    c.rect(17, 22, 10, 6, "I0")
    c.rect(18, 22, 8, 5, "I1")
    c.line(18, 26, 25, 26, "Y2")
    # Mound of stamped gold coins
    c.ellipse(21, 17, 10.5, 4.5, "Y0")
    c.ellipse(21, 16, 8.5, 3.8, "Y1")
    c.ellipse(20, 15, 5.8, 2.5, "Y2")
    for cx, cy in ((13, 18), (16, 16), (19, 14), (22, 13), (25, 15), (28, 17), (18, 18), (24, 18)):
        c.pset(cx, cy, "Y3")
        c.pset(cx + 1, cy + 1, "Y0")
    # Tilted silver chalice on right + ruby crown jewel atop mound
    c.rect(29, 11, 5, 5, "SG2")
    c.line(29, 11, 33, 11, "SG3")
    c.rect(31, 16, 2, 3, "SG1")
    c.rect(29, 19, 6, 1, "SG3")
    c.rect(20, 11, 4, 3, "Y2")
    c.pset(21, 11, "I2")
    c.pset(22, 10, "Y3")
    c.add_outline("DK", selective_hue=True)
    _save(c, sprites_dir, "prop_farm_hoard_alcove.png")


def _make_farm_plots(sprites_dir: str) -> None:
    """32x32 tilled dark peat bed & 32x32 ember-dusted potash-charred bed."""
    for charred in (False, True):
        c = PixelCanvas(32, 32)
        frame_dark = "C0" if charred else "T0"
        frame_mid = "T0" if charred else "T1"
        frame_hi = "T1" if charred else "T2"
        # Outer timber frame with corner pegs
        c.rect(1, 1, 30, 30, frame_dark)
        c.rect(2, 2, 28, 28, frame_mid)
        c.line(2, 2, 29, 2, frame_hi)
        c.line(2, 2, 2, 29, frame_hi)
        for px, py in ((2, 2), (28, 2), (2, 28), (28, 28)):
            c.rect(px, py, 2, 2, "T3" if not charred else "C1")

        # Plowed soil bed
        c.rect(4, 4, 24, 24, "C0" if charred else "B0")
        for ry in range(5, 27):
            ridge = (ry - 5) % 4
            for rx in range(5, 27):
                if charred:
                    col = "C1" if ridge == 1 else ("S" if ridge == 2 else "C0")
                    if (rx * 7 + ry * 11) % 19 == 0:
                        col = "C2"
                else:
                    col = "B1" if ridge == 1 else ("T1" if ridge == 2 else "B0")
                    if (rx * 7 + ry * 11) % 17 == 0:
                        col = "T0"
                c.pset(rx, ry, col)
        if charred:
            # Scattered glowing amber embers in potash furrows
            for ex, ey, ecol in (
                (8, 9, "Y2"), (9, 9, "R3"), (20, 10, "Y1"),
                (14, 17, "Y2"), (15, 17, "Y3"), (23, 21, "R3"),
                (9, 24, "Y1"), (10, 24, "Y2"),
            ):
                c.pset(ex, ey, ecol)
        _save(c, sprites_dir, "prop_farm_plot_charred.png" if charred else "prop_farm_plot_soil.png")


def _make_crops(sprites_dir: str) -> None:
    """Queue 15 crops: sprout (20x20), turnip (22x22), barley/hops/flax/fen_herb (22x24)."""
    # 1. Young crop sprout (20x20)
    sp = PixelCanvas(20, 20)
    sp.ellipse(10, 17, 6.5, 2.0, "B0")
    for bx, h, lean in ((6, 6, -1), (10, 8, 0), (14, 6, 1)):
        sp.line(bx, 17, bx, 17 - h, "G1")
        sp.ellipse(bx - 2 + lean, 16 - h, 2.0, 1.3, "G2")
        sp.ellipse(bx + 2 + lean, 16 - h, 2.0, 1.3, "G3")
        sp.pset(bx + 2 + lean, 15 - h, "E3")
    sp.add_outline("DE", selective_hue=True)
    _save(sp, sprites_dir, "prop_crop_sprout.png")

    # 2. Ripe Flemish Turnip (22x22)
    tu = PixelCanvas(22, 22)
    tu.ellipse(11, 19, 7.5, 2.0, (14, 16, 18, 85))
    # Lush fanned leafy tops
    for lx, ly, rx, ry, col in (
        (6, 7, 3.2, 2.4, "G1"), (16, 7, 3.2, 2.4, "G1"),
        (8, 5, 3.0, 2.6, "G2"), (14, 5, 3.0, 2.6, "G2"),
        (11, 4, 3.2, 2.8, "G3"),
    ):
        tu.ellipse(lx, ly, rx, ry, col)
    tu.line(11, 6, 11, 11, "G1")
    # Plump white-and-purple-crowned turnip bulbs
    for tx, ty, rad in ((7, 15, 3.0), (15, 15, 2.8), (11, 16, 3.5)):
        tu.ellipse(tx, ty, rad, rad * 0.92, "L1")
        tu.ellipse(tx, ty + 0.5, rad * 0.72, rad * 0.65, "L0")
        tu.ellipse(tx, ty - rad * 0.55, rad * 0.85, 1.6, "D1")
        tu.pset(tx - 1, ty - int(rad * 0.55), "D2")
        tu.pset(tx, ty + int(rad) + 1, "L2")
    tu.add_outline("DK", selective_hue=True)
    _save(sp if False else tu, sprites_dir, "prop_crop_turnip.png")

    # 3. Ripe Golden Brabant Barley (22x24)
    ba = PixelCanvas(22, 24)
    ba.ellipse(11, 21, 7.0, 2.0, (14, 16, 18, 85))
    for sx, top_y, tilt in ((6, 7, -1), (9, 4, 0), (13, 5, 0), (16, 8, 1)):
        ba.line(sx, 21, sx + tilt, top_y + 5, "H0")
        ba.line(sx + 1, 21, sx + tilt + 1, top_y + 5, "H1")
        # Bearded golden grain ear
        for gy in range(top_y, top_y + 7, 2):
            ba.rect(sx + tilt - 1, gy, 3, 2, "Y1" if gy > top_y + 1 else "Y2")
            ba.pset(sx + tilt, gy, "Y3")
        ba.line(sx + tilt, top_y, sx + tilt - 1, top_y - 2, "H3")
        ba.line(sx + tilt + 1, top_y, sx + tilt + 2, top_y - 2, "H3")
    ba.line(5, 17, 3, 12, "G2")
    ba.line(17, 18, 19, 13, "G2")
    ba.add_outline("DK", selective_hue=True)
    _save(ba, sprites_dir, "prop_crop_barley.png")

    # 4. Trellised Fen Hops (22x24)
    ho = PixelCanvas(22, 24)
    ho.ellipse(11, 21, 6.5, 2.0, (14, 16, 18, 85))
    ho.rect(10, 2, 2, 19, "T1")
    ho.pset(10, 2, "T3")
    # Climbing leafy bine & emerald hop cones
    ho.line(8, 20, 14, 14, "G0")
    ho.line(14, 14, 8, 8, "G1")
    for lx, ly in ((6, 15), (15, 13), (7, 9), (14, 6), (11, 4)):
        ho.ellipse(lx, ly, 2.5, 2.0, "G1")
    for cx, cy in ((7, 11), (14, 9), (9, 6), (14, 16), (8, 17)):
        ho.ellipse(cx, cy, 2.2, 2.8, "G2")
        ho.ellipse(cx, cy - 0.5, 1.5, 1.8, "G3")
        ho.pset(cx, cy - 1, "E3")
    ho.add_outline("DE", selective_hue=True)
    _save(ho, sprites_dir, "prop_crop_hops.png")

    # 5. Sky-Blue Flowering Bruges Flax (22x24)
    fl = PixelCanvas(22, 24)
    fl.ellipse(11, 21, 6.5, 2.0, (14, 16, 18, 85))
    for bx, tx, ty in ((8, 5, 7), (11, 11, 4), (14, 17, 8), (10, 14, 12), (12, 7, 13)):
        fl.line(bx, 20, tx, ty + 2, "G1")
        fl.line(bx + 1, 19, tx, ty + 3, "G2")
        # 5-petal flax blossom
        fl.ellipse(tx, ty, 2.4, 2.2, "W3")
        fl.pset(tx - 1, ty - 1, "W4")
        fl.pset(tx + 1, ty - 1, "W5")
        fl.pset(tx, ty + 1, "W4")
        fl.pset(tx, ty, "Y2")
    fl.add_outline("DE", selective_hue=True)
    _save(fl, sprites_dir, "prop_crop_flax.png")

    # 6. Luminous Alchemical Fen-Herb (22x24)
    fh = PixelCanvas(22, 24)
    fh.ellipse(11, 21, 7.0, 2.0, (14, 16, 18, 85))
    for fx, fy, rx, ry, col in (
        (6, 14, 3.5, 4.0, "E0"), (16, 14, 3.5, 4.0, "E0"),
        (8, 11, 3.2, 4.2, "E1"), (14, 11, 3.2, 4.2, "E1"),
        (11, 10, 3.5, 4.8, "E2"),
    ):
        fh.ellipse(fx, fy, rx, ry, col)
    fh.line(11, 6, 11, 17, "E3")
    # Glowing amber-gold alchemical buds
    for gx, gy in ((6, 10), (11, 5), (16, 10), (9, 14), (14, 14)):
        fh.ellipse(gx, gy, 1.8, 1.8, "Y1")
        fh.pset(gx, gy, "Y3")
    fh.add_outline("DE", selective_hue=True)
    _save(fh, sprites_dir, "prop_crop_fen_herb.png")


def _make_crows_and_icons(sprites_dir: str) -> None:
    """Raiding Fen Crows (18x16 x2), Groschen Coin (16x16), Seed Pouch (16x16), and Fen Hens (16x14 x2)."""
    # 1. Raiding Fen Crows facing LEFT cleanly
    for f in (0, 1):
        cr = PixelCanvas(18, 16)
        cr.ellipse(9, 14, 5.0, 1.5, (14, 16, 18, 85))
        # Legs
        cr.line(8, 11, 7, 14, "T1")
        cr.line(11, 11, 11 + f, 14, "T1")
        if f == 0:
            # Upright alert stance
            cr.ellipse(10, 9, 4.2, 3.0, "O1")
            cr.ellipse(10, 8, 3.0, 2.0, "O2")
            cr.line(13, 10, 16, 12, "O0", 2)  # tail
            cr.ellipse(6, 5, 2.6, 2.4, "O1")
            cr.pset(6, 4, "O3")
            cr.line(4, 5, 1, 6, "Y1")  # beak
            cr.pset(5, 5, "Y3")        # eye
        else:
            # Pecking forward stance
            cr.ellipse(9, 10, 4.4, 2.6, "O1")
            cr.ellipse(10, 9, 2.8, 1.8, "O3")  # ruffled wing flash
            cr.line(13, 9, 16, 7, "O0", 2)     # lifted tail
            cr.ellipse(4, 10, 2.4, 2.2, "O1")
            cr.line(2, 11, 1, 13, "Y1")        # dipped beak
            cr.pset(4, 9, "Y3")
        cr.add_outline("DO", selective_hue=True)
        _save(cr, sprites_dir, f"prop_farm_crow_{f}.png")

    # 2. Minted Flemish Gold Groschen Icon (16x16)
    gc = PixelCanvas(16, 16)
    gc.ellipse(8, 8, 6.2, 6.2, "Y0")
    gc.ellipse(8, 8, 5.2, 5.2, "Y1")
    gc.ellipse(8, 7, 4.2, 4.2, "Y2")
    # Inner stamped rim & Flemish lion/cross emblem
    gc.ellipse(8, 8, 3.0, 3.0, "Y0")
    gc.ellipse(8, 8, 2.4, 2.4, "Y1")
    gc.line(8, 5, 8, 10, "Y3")
    gc.line(6, 7, 10, 7, "Y3")
    gc.pset(5, 4, "Y3")
    gc.add_outline("DK", selective_hue=True)
    _save(gc, sprites_dir, "icon_groschen.png")

    # 3. Tied Linen Seed Pouch Icon (16x16)
    sp = PixelCanvas(16, 16)
    sp.ellipse(8, 10, 5.0, 4.5, "T1")
    sp.ellipse(8, 10, 4.0, 3.6, "T2")
    sp.ellipse(7, 9, 2.6, 2.2, "H1")
    # Cinched burlap collar + hemp tie
    sp.rect(5, 3, 6, 3, "H1")
    sp.line(6, 3, 9, 3, "H2")
    sp.line(5, 6, 10, 6, "T0")
    sp.pset(8, 6, "Y1")
    # Sprout emblem stamped on pouch belly
    sp.line(8, 9, 8, 12, "G1")
    sp.pset(7, 9, "G3")
    sp.pset(9, 9, "G3")
    sp.add_outline("DK", selective_hue=True)
    _save(sp, sprites_dir, "icon_seed_pouch.png")

    # 4. Brabant Fen Hen (16x14, facing RIGHT cleanly for flip_h)
    for f in (0, 1):
        ch = PixelCanvas(16, 14)
        ch.ellipse(7, 12, 4.5, 1.5, (14, 16, 18, 80))
        # Feet
        ch.line(6, 10, 6 - f, 12, "Y1")
        ch.line(9, 10, 9 + f, 12, "Y1")
        # Plump cream-and-russet body + upturned tail plume
        ch.ellipse(7, 8, 4.2, 3.0, "L1")
        ch.ellipse(7, 7, 3.2, 2.2, "L0")
        ch.ellipse(7, 8, 2.4, 1.6, "T3")  # russet wing feather patch
        ch.line(3, 7, 1, 4, "T2", 2)
        ch.pset(1, 3, "T3")
        if f == 0:
            # Upright alert hen head
            ch.ellipse(11, 5, 2.2, 2.2, "L0")
            ch.rect(10, 2, 2, 2, "I1")  # scarlet comb
            ch.pset(11, 1, "I2")
            ch.pset(12, 6, "I1")        # wattle
            ch.line(13, 5, 14, 5, "Y1") # beak
            ch.pset(12, 4, "K")         # eye
        else:
            # Pecking down
            ch.ellipse(12, 7, 2.2, 2.0, "L0")
            ch.rect(12, 4, 2, 2, "I1")
            ch.pset(13, 8, "I1")
            ch.line(14, 8, 15, 10, "Y1")
            ch.pset(13, 6, "K")
        ch.add_outline("DK", selective_hue=True)
        _save(ch, sprites_dir, f"animal_chicken_{f}.png")


def generate_farmstead_sprites(sprites_dir: str) -> None:
    _make_mail_perch(sprites_dir)
    _make_signpost(sprites_dir)
    _make_seed_shed(sprites_dir)
    _make_hoard_alcove(sprites_dir)
    _make_farm_plots(sprites_dir)
    _make_crops(sprites_dir)
    _make_crows_and_icons(sprites_dir)
