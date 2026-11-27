"""
Bespoke 15th-Century Ghent Metropolis Landmark Buildings & Craft Props
for Temeraire: Wings of the Brotherhood.

Palette-locked to pixel_art_lib.PAL for crisp nearest-neighbor 3/4 top-down rendering:
  1.  bldg_ghent_gravensteen.png  (208x152) Moated dark-stone Gravensteen fortress castle
  2.  bldg_ghent_belfry.png       (96x176)  Soaring Ghent Belfry + clock + gilded dragon weathervane
  3.  bldg_ghent_st_bavo.png      (160x160) Brabantine Gothic St. Bavo's Cathedral facade
  4.  bldg_ghent_vleeshuis.png    (144x104) Groot Vleeshuis stepped-gable market hall & hanging hams
  5.  bldg_ghent_guildhouse_a.png (88x108)  Ornate Korenlei sandstone & gilded scrolled guildhouse
  6.  bldg_ghent_guildhouse_b.png (88x108)  Graslei stepped-gable red-brick & timber merchant hall
  7.  bldg_ghent_tavern.png       (104x92)  The Crooked Loom half-timbered Patershol tavern
  8.  bldg_ghent_foundry.png      (120x96)  Stone & soot-brick blacksmith/alchemist foundry
  9.  prop_ghent_crane.png        (56x64)   Kraanlei wooden treadwheel harbour crane
  10. prop_dye_vat.png            (28x24)   Wooden weaver's cloth dye vat with indigo/crimson dye
  11. prop_evidence_chest.png     (28x24)   Iron-banded Bailiff's evidence strongbox with wax seal
  12. prop_anvil_forge.png        (32x24)   Blacksmith anvil on oak stump beside glowing coal brazier
  13. prop_tavern_sign.png        (24x28)   Wrought-iron hanging signboard with crooked loom emblem
"""

import math
import os
import random
from pixel_art_lib import PAL, PixelCanvas
from sprite_world_buildings import _draw_brick_wall, _draw_shingles
from sprite_bruges_landmarks import _draw_lancet_window, _draw_slate_spire
from sprite_bruges_forts_water import _draw_stone_masonry_rect


def _draw_dark_fortress_stone(
    c: PixelCanvas,
    x: int,
    y: int,
    w: int,
    h: int,
    seed: int = 71,
    row_h: int = 5,
    blk_w: int = 10,
    moss: bool = True,
) -> None:
    """Dark Tournai-limestone fortress ashlar (S/C0/CS/C1/CS2) for Gravensteen."""
    rng = random.Random(seed)
    c.rect(x, y, w, h, "S")
    for r_i, py in enumerate(range(y, y + h, row_h)):
        bh = min(row_h - 1, y + h - py)
        if bh <= 0:
            break
        off = (blk_w // 2) if (r_i % 2 == 1) else 0
        px = x - off
        while px < x + w:
            sx = max(x, px)
            ex = min(x + w, px + blk_w - 1)
            bw = ex - sx
            if bw > 0:
                roll = rng.random()
                face = "CS" if roll < 0.42 else ("C1" if roll < 0.72 else ("C0" if roll < 0.90 else "CS2"))
                c.rect(sx, py, bw, bh, face)
                hi = "CS2" if face in ("CS", "CS2") else "C2"
                c.line(sx, py, ex - 1, py, hi)
                if bh >= 2:
                    c.line(sx, py + bh - 1, ex - 1, py + bh - 1, "S")
            px += blk_w
    if moss:
        for _ in range(max(2, (w * h) // 90)):
            mx = rng.randint(x, max(x, x + w - 2))
            my = rng.randint(y + max(0, (h * 2) // 3), max(y, y + h - 1))
            c.pset(mx, my, "E0")
            if mx + 1 < x + w and rng.random() < 0.55:
                c.pset(mx + 1, my, "G0")


def _draw_sandstone_ashlar(c: PixelCanvas, x: int, y: int, w: int, h: int, seed: int = 31) -> None:
    """Warm Brabantine sandy limestone courses (L2/L1/H2/L0) with soft mortar."""
    rng = random.Random(seed)
    c.rect(x, y, w, h, "C2")
    for row, py in enumerate(range(y, y + h, 4)):
        off = 4 if (row % 2) else 0
        bh = min(3, y + h - py)
        for px in range(x - off, x + w, 8):
            sx = max(x, px)
            ex = min(x + w, px + 7)
            if ex > sx:
                roll = rng.random()
                col = "L1" if roll < 0.55 else ("H2" if roll < 0.80 else "L2")
                c.rect(sx, py, ex - sx, bh, col)
                if bh >= 2 and roll < 0.45:
                    c.line(sx, py, ex - 1, py, "L0")
        if py + 3 < y + h:
            c.line(x, py + 3, x + w - 1, py + 3, "C2")


def _draw_arrow_slit(c: PixelCanvas, cx: int, y: int, h: int = 10) -> None:
    """Cruciform medieval fortress arrow slit."""
    c.rect(cx - 1, y, 2, h, "N")
    c.line(cx - 2, y + h // 2, cx + 2, y + h // 2, "N")
    c.line(cx - 2, y, cx - 2, y + h - 1, "C0")
    c.line(cx + 1, y, cx + 1, y + h - 1, "CS2")


def _draw_merlons(c: PixelCanvas, x0: int, x1: int, y: int, mw: int = 6, gap: int = 4, h: int = 6,
                  body="C1", hi="C3", dark="S") -> None:
    """Crenellated parapet merlons with beveled limestone coping."""
    x = x0
    while x + mw <= x1:
        c.rect(x, y, mw, h, body)
        c.line(x, y, x + mw - 1, y, hi)
        c.line(x, y + 1, x + mw - 1, y + 1, "C2")
        c.line(x, y, x, y + h - 1, dark)
        c.line(x + mw - 1, y, x + mw - 1, y + h - 1, dark)
        x += mw + gap


def _draw_pointed_arch(c: PixelCanvas, cx: int, y_top: int, half_w: int, h: int, fill="N", rim="C2") -> None:
    """Draw a Gothic pointed arch opening with stone voussoir rim."""
    arch_h = max(4, half_w + 2)
    for dy in range(h):
        y = y_top + dy
        if dy < arch_h:
            t = dy / float(arch_h)
            cur_hw = max(1, int(round(half_w * math.sqrt(t))))
        else:
            cur_hw = half_w
        c.line(cx - cur_hw - 1, y, cx + cur_hw + 1, y, rim)
        c.line(cx - cur_hw, y, cx + cur_hw, y, fill)


def _draw_mullioned_window(c: PixelCanvas, x: int, y: int, w: int, h: int, lit: bool = True,
                           frame="C0", sill="L1", glass_a="Y1", glass_b="Y2") -> None:
    """Flemish tall cross-mullioned window with stone sill and warm leaded panes."""
    c.rect(x, y, w, h, frame)
    inner_w = max(1, w - 2)
    inner_h = max(1, h - 2)
    fill = glass_a if lit else "CS"
    c.rect(x + 1, y + 1, inner_w, inner_h, fill)
    if lit:
        c.rect(x + 1, y + 1, max(1, inner_w // 2), max(1, inner_h // 2), glass_b)
        if inner_w >= 4 and inner_h >= 6:
            c.pset(x + 2, y + 2, "Y3")
    else:
        c.line(x + 1, y + 1, x + inner_w, y + 1, "CS2")
    # Cross mullions
    mx = x + w // 2
    my = y + h // 2
    c.line(mx, y, mx, y + h - 1, frame)
    c.line(x, my, x + w - 1, my, frame)
    # Stone sill & lintel
    c.line(x - 1, y + h, x + w, y + h, sill)
    c.line(x, y - 1, x + w - 1, y - 1, "C3")


def _draw_heraldic_banner(c: PixelCanvas, x: int, y: int, w: int, h: int, main="I1", hi="I2", trim="Y2") -> None:
    """Swallowtail Flemish guild/castle banner hanging from an iron rod."""
    c.line(x - 1, y, x + w, y, "C0")
    c.pset(x - 1, y, "Y1")
    c.pset(x + w, y, "Y1")
    for dy in range(1, h):
        y_cur = y + dy
        if dy >= h - 3:
            # Swallowtail notch
            notch = dy - (h - 4)
            c.line(x, y_cur, x + max(0, w // 2 - notch), y_cur, main)
            c.line(x + min(w - 1, w // 2 + notch), y_cur, x + w - 1, y_cur, main)
        else:
            c.rect(x, y_cur, w, 1, main)
            c.pset(x + 1, y_cur, hi)
    # Gold chevron / lion charge
    cy = y + h // 2 - 1
    cx = x + w // 2
    c.rect(cx - 1, cy - 1, 2, 3, trim)
    c.pset(cx, cy - 2, trim)
    c.line(x, y + 1, x + w - 1, y + 1, trim)


# ============================================================================
# 1. bldg_ghent_gravensteen.png (208x152)
# ============================================================================

def make_bldg_ghent_gravensteen(sprites_dir: str) -> None:
    """208x152 Moated dark-stone Gravensteen fortress castle."""
    c = PixelCanvas(208, 152)

    # Moat water basin wrapping the castle plinth (y=124..149)
    c.ellipse(104, 138, 98, 11, "W0")
    c.ellipse(104, 137, 94, 9, "W1")
    for wy, wx0, wx1, col in [
        (134, 18, 58, "W2"), (136, 142, 188, "W2"), (140, 26, 76, "W3"),
        (142, 128, 178, "W3"), (144, 52, 92, "W2"), (138, 16, 36, "W4"),
        (141, 166, 186, "W4"),
    ]:
        c.line(wx0, wy, wx1, wy, col)

    # --- Central Donjon / Keep rising behind the curtain walls (x=62..146, y=14..82) ---
    _draw_dark_fortress_stone(c, 64, 22, 80, 62, seed=1180, row_h=5, blk_w=10, moss=False)
    # Vertical keep buttress pilasters
    for bx in (64, 82, 120, 138):
        c.rect(bx, 22, 6, 60, "C1")
        c.line(bx, 22, bx, 81, "CS2")
        c.line(bx + 5, 22, bx + 5, 81, "S")
    # Keep pitched dark-slate roof peek + battlements
    _draw_shingles(c, 70, 12, 68, 12, "N", "S", "CS")
    c.line(70, 12, 137, 12, "CS2")
    c.rect(62, 20, 84, 4, "C2")
    _draw_merlons(c, 63, 146, 15, mw=6, gap=4, h=6, body="C1", hi="C3", dark="S")
    # Keep corner watch-turrets (bartizans)
    for tx in (60, 142):
        c.rect(tx - 4, 18, 10, 22, "CS")
        c.line(tx - 4, 18, tx - 4, 39, "C2")
        _draw_slate_spire(c, tx + 1, 7, 6, 11)
        c.line(tx + 1, 4, tx + 1, 7, "Y2")
    # Keep Romanesque paired windows & arrow slits
    for wx in (73, 96, 108, 128):
        _draw_lancet_window(c, wx, 34, 6, 12, glass="Y1", lit=(wx in (96, 108)))
    for wx in (75, 130):
        _draw_arrow_slit(c, wx + 2, 52, 10)
    # Central royal Flanders flag atop the Donjon
    c.line(104, 2, 104, 14, "T2")
    c.rect(105, 3, 12, 7, "Y2")
    c.rect(107, 4, 4, 5, "K")
    c.line(105, 3, 116, 3, "Y3")

    # --- Outer Curtain Walls (left x=18..82, right x=126..190, y=68..134) ---
    _draw_dark_fortress_stone(c, 18, 72, 172, 64, seed=1185, row_h=5, blk_w=10, moss=True)
    # Battered stone plinth at moat waterline
    c.rect(16, 126, 176, 10, "C0")
    for px in range(18, 188, 10):
        c.rect(px, 127, 8, 4, "CS")
        c.line(px, 127, px + 7, 127, "C2")
        c.rect(px + 3, 132, 7, 3, "C1")
    # Machicolated parapet corbel course
    c.rect(16, 70, 176, 5, "C2")
    for mx in range(18, 190, 6):
        c.rect(mx, 75, 3, 3, "C0")
        c.pset(mx + 1, 75, "C2")
    _draw_merlons(c, 18, 82, 65, mw=6, gap=4, h=6, body="C1", hi="C3", dark="S")
    _draw_merlons(c, 126, 190, 65, mw=6, gap=4, h=6, body="C1", hi="C3", dark="S")
    # Curtain wall arrow slits
    for ax in (38, 54, 70, 138, 154, 170):
        _draw_arrow_slit(c, ax, 86, 12)
        _draw_arrow_slit(c, ax, 106, 10)

    # --- 4 Cylindrical Flanking & Corner Turrets ---
    turret_specs = [
        (20, 56, 12, 80, True),    # Far-left corner bastion
        (60, 60, 10, 74, False),   # Mid-left bartizan
        (148, 60, 10, 74, False),  # Mid-right bartizan
        (188, 56, 12, 80, True),   # Far-right corner bastion
    ]
    for cx, ty, hw, th, is_corner in turret_specs:
        _draw_dark_fortress_stone(c, cx - hw, ty, hw * 2, th, seed=cx * 13, row_h=5, blk_w=8, moss=is_corner)
        # Cylindrical shading strips
        c.rect(cx - hw, ty, 3, th, "S")
        c.rect(cx - hw + 3, ty, 3, th, "C2")
        c.rect(cx + hw - 4, ty, 4, th, "C0")
        # Corbel collar
        c.rect(cx - hw - 1, ty - 2, hw * 2 + 2, 4, "C3")
        c.line(cx - hw - 1, ty + 2, cx + hw, ty + 2, "S")
        # Conical slate turret roof
        spire_h = 22 if is_corner else 17
        _draw_slate_spire(c, cx, ty - 2 - spire_h, hw + 2, spire_h)
        c.line(cx, ty - 5 - spire_h, cx, ty - 2 - spire_h, "Y2")
        c.pset(cx, ty - 6 - spire_h, "Y3")
        # Slits & torch glow
        _draw_arrow_slit(c, cx, ty + 14, 11)
        _draw_arrow_slit(c, cx, ty + 42, 11)

    # --- Central Fortified Gatehouse & Portcullis (x=80..128, y=50..138) ---
    _draw_dark_fortress_stone(c, 80, 52, 48, 86, seed=1199, row_h=5, blk_w=9, moss=False)
    # Twin projecting gatehouse drum piers
    for gx in (80, 116):
        c.rect(gx, 48, 12, 90, "CS")
        _draw_dark_fortress_stone(c, gx + 1, 50, 10, 86, seed=gx * 17, row_h=5, blk_w=6, moss=True)
        c.line(gx + 2, 50, gx + 2, 135, "CS2")
        c.rect(gx - 1, 46, 14, 4, "C3")
        _draw_merlons(c, gx, gx + 12, 42, mw=4, gap=2, h=4, body="C2", hi="C4", dark="S")
        _draw_arrow_slit(c, gx + 6, 68, 11)
    # Gatehouse center parapet + murder-hole machicolation
    c.rect(92, 50, 24, 5, "C3")
    _draw_merlons(c, 92, 116, 45, mw=5, gap=3, h=5, body="C2", hi="C4", dark="S")
    # Carved stone heraldic shield above portcullis
    c.rect(100, 62, 8, 9, "C3")
    c.rect(101, 63, 6, 7, "I1")
    c.rect(103, 65, 2, 4, "Y2")

    # Deep pointed portcullis archway (cx=104, y=82..136)
    _draw_pointed_arch(c, 104, 82, 14, 54, fill="N", rim="C2")
    _draw_pointed_arch(c, 104, 84, 12, 52, fill="N", rim="C0")
    # Raised iron portcullis grate (top half of arch)
    for px in range(94, 115, 4):
        c.line(px, 86, px, 110, "SG1")
        c.pset(px, 111, "SG2")
    for py in (92, 99, 106):
        c.line(93, py, 115, py, "SG1")
    # Gatehouse wall torches
    for lx in (87, 120):
        c.rect(lx, 102, 2, 5, "C0")
        c.rect(lx, 98, 2, 4, "Y1")
        c.pset(lx, 97, "Y3")
        c.pset(lx + 1, 99, "Y2")
    # Heraldic castle banners flanking gatehouse
    _draw_heraldic_banner(c, 72, 78, 6, 18, "I1", "I2", "Y2")
    _draw_heraldic_banner(c, 130, 78, 6, 18, "I1", "I2", "Y2")

    # Timber drawbridge & stone causeway crossing the moat (x=90..118, y=132..149)
    c.rect(90, 134, 28, 15, "T0")
    for py in range(135, 148, 3):
        c.rect(92, py, 24, 2, "T2")
        c.line(92, py, 115, py, "T3")
    # Iron drawbridge chains
    c.line(91, 92, 91, 136, "SG1")
    c.line(117, 92, 117, 136, "SG1")
    c.rect(88, 134, 3, 15, "C2")
    c.rect(117, 134, 3, 15, "C2")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_gravensteen.png"))


# ============================================================================
# 2. bldg_ghent_belfry.png (96x176)
# ============================================================================

def make_bldg_ghent_belfry(sprites_dir: str) -> None:
    """96x176 Soaring Ghent Belfry stone tower with clock, bell chamber & gilded dragon."""
    c = PixelCanvas(96, 176)

    # Ground drop shadow
    c.ellipse(48, 170, 38, 4.5, (14, 12, 18, 120))

    # --- Base Cloth-Hall Plinth & Buttressed Lower Tower (x=14..82, y=126..170) ---
    _draw_stone_masonry_rect(c, 16, 126, 64, 44, seed=1313, row_h=4, blk_w=8, moss=True)
    # Heavy stepped corner buttresses
    for bx in (12, 78):
        c.rect(bx, 118, 6, 52, "C2")
        c.line(bx, 118, bx, 169, "C3")
        c.line(bx + 5, 118, bx + 5, 169, "C0")
        c.rect(bx - 1, 116, 8, 3, "C4")
    # Recessed gothic double portal & stone steps
    _draw_pointed_arch(c, 48, 136, 11, 34, fill="T0", rim="C3")
    c.rect(39, 145, 18, 25, "T1")
    c.rect(40, 146, 7, 23, "T2")
    c.rect(49, 146, 7, 23, "T2")
    c.line(48, 145, 48, 169, "T0")
    # Portal iron straps & brass lanterns
    for py in (152, 161):
        c.line(40, py, 46, py, "C0")
        c.line(49, py, 55, py, "C0")
    for lx in (32, 62):
        c.rect(lx, 148, 2, 5, "Y1")
        c.pset(lx, 149, "Y3")
    # Stone entrance steps
    c.rect(34, 167, 28, 3, "C3")
    c.line(34, 167, 61, 167, "L1")
    # Flanking lancet windows on base
    _draw_lancet_window(c, 22, 140, 6, 14, glass="Y1", lit=True)
    _draw_lancet_window(c, 68, 140, 6, 14, glass="Y1", lit=True)

    # --- Middle Tower Shaft (x=22..74, y=68..128) ---
    _draw_sandstone_ashlar(c, 22, 68, 52, 60, seed=1330)
    # Stone stringcourse ledges
    for sy in (68, 102, 126):
        c.rect(20, sy, 56, 3, "C3")
        c.line(20, sy, 75, sy, "L0")
        c.line(20, sy + 3, 75, sy + 3, "C0")
    # Vertical corner pilasters & blind gothic tracery ribs
    for px in (22, 70):
        c.rect(px, 46, 4, 82, "C3")
        c.line(px + 1, 46, px + 1, 127, "L0")
    # Lower shaft twin gothic lancet windows
    _draw_lancet_window(c, 31, 108, 7, 15, glass="Y1", lit=True)
    _draw_lancet_window(c, 58, 108, 7, 15, glass="Y1", lit=True)
    # Central Flemish shield plaque between windows
    c.rect(44, 111, 8, 9, "C0")
    c.rect(45, 112, 6, 7, "Y2")
    c.rect(47, 114, 2, 4, "K")

    # --- Grand Ghent Belfry Clock Face (cx=48, cy=86, r=10) ---
    c.circle(48, 86, 11, "C0")
    c.circle(48, 86, 10, "Y1")
    c.circle(48, 86, 9, "L1")
    c.circle(48, 86, 8, "L0")
    # Cardinal hour marks
    for dx, dy in ((0, -7), (0, 7), (-7, 0), (7, 0), (-5, -5), (5, -5), (-5, 5), (5, 5)):
        c.pset(48 + dx, 86 + dy, "Y0")
    # Clock hands & gilded hub
    c.line(48, 86, 48, 80, "K")
    c.line(48, 86, 53, 84, "K")
    c.circle(48, 86, 1, "Y2")

    # --- Belfry Bell Chamber (x=22..74, y=44..68) ---
    _draw_sandstone_ashlar(c, 22, 44, 52, 24, seed=1360)
    # Tall gothic louvred bell arches (twin openings)
    for bx in (35, 61):
        _draw_pointed_arch(c, bx, 48, 7, 18, fill="N", rim="C3")
        for ly in range(52, 65, 2):
            c.line(bx - 5, ly, bx + 5, ly, "S")
        # Bronze carillon bell glinting inside
        c.rect(bx - 3, 53, 6, 6, "Y0")
        c.line(bx - 2, 54, bx + 1, 54, "Y2")
        c.line(bx - 4, 59, bx + 4, 59, "Y1")
    # Ornate Gothic parapet balustrade at y=41..45
    c.rect(19, 42, 58, 4, "C3")
    c.line(19, 42, 76, 42, "L0")
    for mx in range(21, 75, 5):
        c.rect(mx, 39, 3, 3, "L1")
        c.pset(mx + 1, 38, "Y2")

    # 4 Corner Bartizan Turrets with slender slate spirelets
    for tx in (20, 76):
        c.rect(tx - 4, 34, 8, 12, "C2")
        c.line(tx - 3, 34, tx - 3, 45, "L0")
        _draw_slate_spire(c, tx, 21, 5, 13)
        c.line(tx, 18, tx, 21, "Y2")

    # --- Octagonal Belfry Lantern & Steep Slate Spire (y=14..42) ---
    c.rect(32, 30, 32, 12, "C2")
    c.rect(35, 30, 26, 12, "L1")
    for lx in (35, 42, 51, 58):
        c.rect(lx, 32, 3, 8, "N")
        c.pset(lx + 1, 35, "Y1")
    _draw_slate_spire(c, 48, 14, 15, 17)
    # Gilded spire crockets & orb
    c.circle(48, 14, 2, "Y1")
    c.pset(48, 13, "Y3")

    # --- Iconic Gilded Dragon Weathervane of Ghent (y=2..14) ---
    c.line(48, 7, 48, 14, "Y1")
    # Dragon body (facing left)
    c.line(41, 8, 53, 8, "Y1")
    c.line(42, 7, 52, 7, "Y2")
    # Raised dragon head & neck (left)
    c.line(41, 7, 38, 4, "Y2")
    c.pset(37, 4, "Y3")
    c.pset(38, 5, "Y1")
    # Swept gilded dragon wings
    c.line(45, 7, 47, 2, "Y2")
    c.line(46, 7, 49, 3, "Y2")
    c.line(47, 6, 51, 4, "Y1")
    c.pset(47, 2, "Y3")
    # Curled dragon tail (right)
    c.line(53, 8, 57, 6, "Y1")
    c.line(57, 6, 56, 4, "Y2")
    c.pset(58, 5, "Y3")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_belfry.png"))


# ============================================================================
# 3. bldg_ghent_st_bavo.png (160x160)
# ============================================================================

def make_bldg_ghent_st_bavo(sprites_dir: str) -> None:
    """160x160 Grand Brabantine Gothic St. Bavo's Cathedral facade."""
    c = PixelCanvas(160, 160)

    # Ground drop shadow
    c.ellipse(80, 154, 72, 5.5, (14, 12, 18, 125))

    # --- Side Aisles & Transept Wings (x=12..148, y=78..154) ---
    _draw_sandstone_ashlar(c, 14, 86, 132, 68, seed=1462)
    c.rect(14, 145, 132, 9, "C1")
    for sx in range(16, 144, 8):
        c.rect(sx, 146, 6, 5, "C2")
    # Steep slate aisle roofs
    _draw_shingles(c, 12, 68, 42, 20, "N", "S", "CS")
    _draw_shingles(c, 106, 68, 42, 20, "N", "S", "CS")
    c.line(12, 68, 53, 68, "CS2")
    c.line(106, 68, 147, 68, "CS2")

    # Side aisle stained-glass lancet windows
    for wx, col in ((22, "I1"), (37, "U2"), (116, "U2"), (131, "I1")):
        _draw_lancet_window(c, wx, 98, 7, 22, glass=col, lit=True)
        c.pset(wx + 3, 104, "Y2")
        c.pset(wx + 3, 111, "Y1")

    # --- Flying Buttresses & Outer Pinnacled Piers ---
    for bx, sign in ((14, 1), (31, 1), (125, -1), (142, -1)):
        c.rect(bx, 76, 5, 78, "L1")
        c.line(bx, 76, bx, 153, "L0")
        c.line(bx + 4, 76, bx + 4, 153, "C2")
        # Pinnacle cap
        _draw_slate_spire(c, bx + 2, 64, 3, 12)
        c.pset(bx + 2, 62, "Y2")
    # Graceful stone flying buttress arches bridging outer piers to central tower
    for y_arch in (68, 82):
        c.line(18, y_arch + 10, 48, y_arch, "L1", thickness=2)
        c.line(18, y_arch + 9, 48, y_arch - 1, "L0", thickness=1)
        c.line(142, y_arch + 10, 112, y_arch, "L1", thickness=2)
        c.line(142, y_arch + 9, 112, y_arch - 1, "L0", thickness=1)

    # --- Grand Central Brabantine Gothic Tower (x=48..112, y=18..154) ---
    _draw_sandstone_ashlar(c, 48, 22, 64, 132, seed=1534)
    # Tall stepped corner buttresses on central tower
    for bx in (46, 108):
        c.rect(bx, 18, 6, 136, "L1")
        c.line(bx, 18, bx, 153, "L0")
        c.line(bx + 5, 18, bx + 5, 153, "C2")
        # Stepped weatherings
        for sy in (46, 78, 112):
            c.rect(bx - 1, sy, 8, 3, "L0")
            c.line(bx - 1, sy + 3, bx + 6, sy + 3, "C1")

    # Horizontal traceried stringcourses
    for sy in (52, 96):
        c.rect(48, sy, 64, 4, "C3")
        c.line(48, sy, 111, sy, "L0")
        c.line(48, sy + 4, 111, sy + 4, "C1")

    # Upper belfry stage: triple tall gothic lancet sound-windows
    for lx in (60, 76, 92):
        _draw_pointed_arch(c, lx + 3, 28, 4, 22, fill="N", rim="L0")
        for ly in range(33, 49, 2):
            c.line(lx, ly, lx + 6, ly, "S")

    # Tower crown balustrade & 4 soaring corner pinnacle turrets
    c.rect(45, 18, 70, 5, "L1")
    for mx in range(48, 112, 6):
        c.rect(mx, 15, 3, 3, "L0")
        c.pset(mx + 1, 14, "Y2")
    for px, sh in ((48, 14), (62, 10), (98, 10), (112, 14)):
        c.rect(px - 3, 14, 6, 10, "L1")
        _draw_slate_spire(c, px, 14 - sh, 4, sh)
        c.pset(px, 12 - sh, "Y2")
    # Central crossing spirelet & gilded cathedral cross
    _draw_slate_spire(c, 80, 6, 8, 12)
    c.line(80, 1, 80, 7, "Y2")
    c.line(77, 3, 83, 3, "Y2")

    # --- Grand Stained-Glass Rose Window (cx=80, cy=74, r=14) ---
    c.circle(80, 74, 15, "C0")
    c.circle(80, 74, 14, "L1")
    c.circle(80, 74, 12, "N")
    c.circle(80, 74, 11, "U2")
    c.circle(80, 74, 8, "I1")
    c.circle(80, 74, 5, "Y1")
    c.circle(80, 74, 2, "Y3")
    # Radial stone tracery spokes & jewel petals
    for deg in range(0, 360, 45):
        rad = math.radians(deg)
        c.line(80, 74, int(round(80 + math.cos(rad) * 11)), int(round(74 + math.sin(rad) * 11)), "C1")
        px = int(round(80 + math.cos(rad + 0.39) * 9))
        py = int(round(74 + math.sin(rad + 0.39) * 9))
        c.pset(px, py, "W4" if (deg % 90 == 0) else "Y2")

    # --- Carved Gothic Portal & Wimperg Gablet (x=58..102, y=104..154) ---
    # Triangular carved gablet above arch
    for dy in range(14):
        c.line(80 - dy - 4, 102 + dy, 80 + dy + 4, 102 + dy, "L1")
        c.pset(80 - dy - 4, 102 + dy, "L0")
        c.pset(80 + dy + 4, 102 + dy, "C2")
    c.line(80, 97, 80, 102, "Y2")
    # Deeply recessed splayed arch & double oak cathedral doors
    _draw_pointed_arch(c, 80, 110, 16, 44, fill="C1", rim="L0")
    _draw_pointed_arch(c, 80, 114, 13, 40, fill="T0", rim="C2")
    c.rect(70, 124, 20, 30, "T1")
    c.rect(71, 125, 8, 28, "T2")
    c.rect(81, 125, 8, 28, "T2")
    c.line(80, 124, 80, 153, "T0")
    # Ornate iron door hinges
    for hy in (132, 144):
        c.line(71, hy, 78, hy, "C0")
        c.line(82, hy, 89, hy, "C0")
    # Wide cathedral steps
    c.rect(58, 150, 44, 4, "L1")
    c.line(58, 150, 101, 150, "L0")
    c.rect(54, 153, 52, 2, "C3")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_st_bavo.png"))


# ============================================================================
# 4. bldg_ghent_vleeshuis.png (144x104)
# ============================================================================

def make_bldg_ghent_vleeshuis(sprites_dir: str) -> None:
    """144x104 Groot Vleeshuis (Great Butchers' Hall) with stepped brick gables & hanging hams."""
    c = PixelCanvas(144, 104)

    # Ground drop shadow
    c.ellipse(72, 98, 66, 4.5, (14, 12, 18, 115))

    # --- Broad Pitched Slate Roof (x=12..132, y=22..56) ---
    _draw_shingles(c, 12, 22, 120, 34, "N", "S", "CS")
    c.line(12, 22, 131, 22, "CS2")
    # 4 timber roof dormers
    for dx in (28, 54, 84, 110):
        c.rect(dx - 4, 30, 9, 10, "T1")
        _draw_shingles(c, dx - 5, 26, 11, 5, "N", "S", "CS")
        c.rect(dx - 2, 32, 5, 6, "Y1")
        c.pset(dx - 1, 33, "Y2")
    # Central roof ridge louver lantern
    c.rect(67, 13, 10, 11, "T1")
    c.rect(69, 15, 6, 6, "N")
    _draw_slate_spire(c, 72, 5, 6, 8)
    c.line(72, 2, 72, 5, "Y2")

    # --- Left & Right Stepped Brick Gables (Trapgevels) ---
    for gx_left in (True, False):
        steps = [(8, 16, 42, 14), (10, 12, 34, 8), (12, 8, 27, 7), (14, 4, 22, 5)]
        for sx, sw, sy, sh in steps:
            rx = sx if gx_left else (144 - sx - sw)
            _draw_brick_wall(c, rx, sy, sw, sh, "R0", "R2", "R3")
            c.line(rx, sy, rx + sw - 1, sy, "L1")

    # --- Main Hall Wall & Open Timber Market Arcade (x=10..134, y=54..98) ---
    _draw_brick_wall(c, 10, 54, 124, 16, "R0", "R1", "R2")
    c.rect(9, 53, 126, 3, "T1")
    c.line(9, 53, 134, 53, "T3")
    # Upper clerestory hall windows
    for wx in (22, 42, 62, 82, 102, 120):
        _draw_mullioned_window(c, wx, 57, 7, 9, lit=True)

    # Open timber market arcade bays (y=68..98)
    c.rect(12, 68, 120, 30, "T0")
    c.rect(14, 70, 116, 28, "S")
    # Interior warm lamp glow & butcher stalls behind timber posts
    for bay_x in (16, 36, 56, 80, 100, 118):
        # Warm backlit stall interior
        c.rect(bay_x, 71, 16, 18, "T1")
        c.rect(bay_x + 2, 72, 12, 9, "Y0")
        c.rect(bay_x + 4, 73, 8, 5, "Y1")
        # Hanging smoked Ganda hams suspended from iron beam!
        c.line(bay_x + 1, 73, bay_x + 14, 73, "C0")
        for hx in (bay_x + 3, bay_x + 8, bay_x + 12):
            c.line(hx, 73, hx, 75, "H1")
            c.rect(hx - 1, 75, 3, 5, "R2")
            c.pset(hx, 76, "R3")
            c.pset(hx, 80, "L0")  # bone tip
        # Oak butcher counter slab
        c.rect(bay_x, 86, 16, 11, "T2")
        c.line(bay_x, 86, bay_x + 15, 86, "T4")
        c.line(bay_x, 89, bay_x + 15, 89, "T0")

    # Heavy oak arcade posts & diagonal knee braces
    for px in (12, 33, 53, 76, 97, 115, 130):
        c.rect(px, 68, 4, 30, "T1")
        c.line(px + 1, 68, px + 1, 97, "T3")
        c.line(px - 2, 72, px, 70, "T2")
        c.line(px + 4, 70, px + 6, 72, "T2")

    # Central arched butcher's entrance & hanging butcher sign (x=66..78)
    c.rect(64, 70, 16, 28, "C1")
    c.rect(66, 73, 12, 25, "T0")
    c.rect(68, 75, 8, 23, "T2")
    # Red-and-cream striped market awnings flanking entrance
    for ax in (16, 36, 80, 100):
        for sx in range(ax, ax + 16, 4):
            col = "I1" if ((sx - ax) // 4) % 2 == 0 else "L0"
            c.rect(sx, 67, 4, 5, col)
            c.line(sx, 72, sx + 3, 72, "I0" if col == "I1" else "L2")
    # Hanging butcher signboard with cleaver emblem
    c.line(72, 65, 72, 69, "C0")
    c.rect(67, 62, 10, 7, "T1")
    c.rect(68, 63, 8, 5, "L1")
    c.rect(70, 64, 4, 3, "SG2")
    c.pset(74, 66, "T0")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_vleeshuis.png"))


# ============================================================================
# 5. bldg_ghent_guildhouse_a.png (88x108)
# ============================================================================

def make_bldg_ghent_guildhouse_a(sprites_dir: str) -> None:
    """88x108 Ornate Korenlei riverfront guildhouse (sandstone, gilded scrolled gable, cargo hoist)."""
    c = PixelCanvas(88, 108)

    # Ground drop shadow
    c.ellipse(44, 102, 34, 4.0, (14, 12, 18, 115))

    # --- Slate Roof Peek Behind Scrolled Gable ---
    _draw_shingles(c, 16, 20, 56, 24, "N", "S", "CS")

    # --- Ornate Sandstone & Gilded Scrolled Gable (y=12..44) ---
    gable_tiers = [
        (16, 56, 36, 8),
        (20, 48, 28, 8),
        (26, 36, 21, 7),
        (34, 20, 15, 6),
    ]
    for gx, gw, gy, gh in gable_tiers:
        _draw_sandstone_ashlar(c, gx, gy, gw, gh, seed=gx * 19)
        # Gilded scrollwork volutes on left & right shoulders
        c.rect(gx - 2, gy + 1, 3, gh - 1, "Y1")
        c.pset(gx - 1, gy + 1, "Y2")
        c.rect(gx + gw - 1, gy + 1, 3, gh - 1, "Y1")
        c.pset(gx + gw, gy + 1, "Y2")
        c.line(gx, gy, gx + gw - 1, gy, "L0")
    # Crown pediment & gilded finial
    c.rect(38, 11, 12, 4, "L1")
    c.line(44, 5, 44, 11, "Y2")
    c.circle(44, 9, 2, "Y1")
    c.pset(44, 8, "Y3")

    # Cargo hoist beam at gable apex with dangling hemp pulley rope!
    c.rect(42, 16, 16, 3, "T1")
    c.line(42, 16, 57, 16, "T3")
    c.circle(55, 20, 2, "C0")
    c.pset(55, 20, "Y1")
    c.line(55, 22, 55, 34, "H1")
    c.pset(55, 35, "SG1")
    # Attic loading hatch below hoist
    c.rect(38, 25, 12, 12, "T0")
    c.rect(40, 27, 8, 8, "T2")
    c.line(44, 27, 44, 34, "T0")

    # --- Main 3-Storey Sandstone Guildhouse Facade (x=14..74, y=44..102) ---
    _draw_sandstone_ashlar(c, 14, 44, 60, 58, seed=1510)
    # Granite riverside basement plinth
    c.rect(14, 92, 60, 10, "C1")
    for sx in range(16, 72, 8):
        c.rect(sx, 93, 6, 4, "C2")
    # Gilded horizontal cornices & relief medallions between floors
    for cy in (43, 63, 81):
        c.rect(12, cy, 64, 3, "L0")
        c.line(12, cy + 2, 75, cy + 2, "Y1")
    for mx in (24, 44, 64):
        c.circle(mx, 64, 2, "Y2")
        c.pset(mx, 64, "Y3")

    # Tall closely-spaced mullioned windows (upper & middle floors)
    for wy in (48, 67):
        for wx in (19, 31, 49, 61):
            _draw_mullioned_window(c, wx, wy, 8, 12, lit=(wy == 67 or wx in (31, 49)))
    # Central guild crest cartouche
    c.rect(40, 48, 8, 11, "Y1")
    c.rect(41, 49, 6, 9, "U1")
    c.rect(43, 51, 2, 5, "Y2")

    # Ground floor arched guild portal + flanking mullioned shop windows
    _draw_pointed_arch(c, 44, 83, 7, 19, fill="T0", rim="L0")
    c.rect(39, 88, 10, 14, "T2")
    c.line(44, 88, 44, 101, "T0")
    c.rect(36, 100, 16, 2, "L1")
    _draw_mullioned_window(c, 19, 85, 11, 11, lit=True)
    _draw_mullioned_window(c, 58, 85, 11, 11, lit=True)

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_guildhouse_a.png"))


# ============================================================================
# 6. bldg_ghent_guildhouse_b.png (88x108)
# ============================================================================

def make_bldg_ghent_guildhouse_b(sprites_dir: str) -> None:
    """88x108 Graslei stepped-gable red-brick & timber riverfront merchant hall."""
    c = PixelCanvas(88, 108)

    # Ground drop shadow
    c.ellipse(44, 102, 34, 4.0, (14, 12, 18, 115))

    # Dark slate roof edge behind brick stepped gable
    _draw_shingles(c, 14, 18, 60, 26, "N", "S", "CS")

    # --- Stepped Red-Brick Gable (Trapgevel, y=10..44) ---
    steps = [
        (14, 60, 38, 6),
        (18, 52, 32, 6),
        (23, 42, 26, 6),
        (28, 32, 20, 6),
        (34, 20, 14, 6),
        (39, 10, 9, 5),
    ]
    for sx, sw, sy, sh in steps:
        _draw_brick_wall(c, sx, sy, sw, sh, "R0", "R2", "R3")
        c.line(sx, sy, sx + sw - 1, sy, "L1")
        c.line(sx, sy + 1, sx + sw - 1, sy + 1, "C3")
    # Attic hoist beam & loft shutters
    c.rect(43, 14, 11, 2, "T1")
    c.line(52, 16, 52, 26, "H1")
    c.rect(39, 22, 10, 11, "T0")
    c.rect(40, 23, 8, 9, "T2")
    c.line(44, 23, 44, 31, "T0")

    # --- Red-Brick & Half-Timbered Merchant Hall Body (x=14..74, y=44..102) ---
    _draw_brick_wall(c, 14, 44, 60, 42, "R0", "R1", "R2")
    # Dark oak timber beams & braces
    for ty in (44, 64, 84):
        c.rect(13, ty, 62, 3, "T0")
        c.line(13, ty, 74, ty, "T2")
    for tx in (14, 34, 52, 71):
        c.rect(tx, 44, 3, 42, "T0")
        c.line(tx + 1, 44, tx + 1, 85, "T2")
    # Wrought-iron S-shaped wall anchors
    for ax in (25, 43, 62):
        c.line(ax, 49, ax, 53, "C0")
        c.pset(ax + 1, 50, "SG1")

    # Shuttered mullioned windows
    for wy in (49, 68):
        for wx in (20, 39, 58):
            _draw_mullioned_window(c, wx, wy, 9, 11, lit=(wy == 68 or wx == 39))
            # Side wooden shutters
            c.rect(wx - 2, wy, 2, 11, "E1")
            c.rect(wx + 9, wy, 2, 11, "E1")

    # --- Granite Riverfront Plinth & Twin Arched Cellar Doors (y=84..102) ---
    _draw_stone_masonry_rect(c, 14, 85, 60, 17, seed=1490, row_h=4, blk_w=8, moss=True)
    # Left & right arched cargo cellar doors
    for cx in (26, 62):
        _draw_pointed_arch(c, cx, 88, 6, 14, fill="T0", rim="C3")
        c.rect(cx - 4, 92, 8, 10, "T2")
        c.line(cx, 92, cx, 101, "T0")
        c.line(cx - 4, 96, cx + 4, 96, "C0")
    # Central merchant door
    c.rect(39, 87, 10, 15, "T0")
    c.rect(40, 88, 8, 14, "T1")
    c.rect(41, 89, 6, 5, "Y1")

    # Heraldic Guild Banner hanging from iron bracket on right facade
    _draw_heraldic_banner(c, 67, 50, 8, 20, "E1", "E2", "Y2")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_guildhouse_b.png"))


# ============================================================================
# 7. bldg_ghent_tavern.png (104x92)
# ============================================================================

def make_bldg_ghent_tavern(sprites_dir: str) -> None:
    """104x92 The Crooked Loom half-timbered Patershol tavern with amber windows & barrel porch."""
    c = PixelCanvas(104, 92)

    # Ground drop shadow
    c.ellipse(52, 86, 44, 4.5, (14, 12, 18, 120))

    # --- Brick Chimney & Soft Smoke Puffs (right roof, x=74..86, y=2..30) ---
    _draw_brick_wall(c, 74, 12, 10, 20, "R0", "R1", "R2")
    c.rect(73, 11, 12, 3, "C2")
    # Translucent chimney smoke curls
    c.ellipse(80, 8, 4, 2.5, (162, 154, 148, 165))
    c.ellipse(84, 5, 5, 2.5, (208, 198, 180, 125))
    c.ellipse(89, 3, 4, 2.0, (236, 228, 212, 90))

    # --- Steep Terracotta & Patched Slate Roof (x=8..96, y=14..42) ---
    _draw_shingles(c, 10, 16, 84, 26, "R0", "R1", "R2")
    # Weathered slate patch on left slope
    _draw_shingles(c, 18, 20, 20, 12, "N", "S", "CS")
    c.line(10, 16, 93, 16, "R3")
    # Crooked center gable dormer
    for dy in range(12):
        hw = 3 + dy
        c.line(48 - hw, 12 + dy, 48 + hw, 12 + dy, "L1")
        c.pset(48 - hw, 12 + dy, "T0")
        c.pset(48 + hw, 12 + dy, "T0")
    c.rect(44, 19, 8, 8, "T0")
    c.rect(45, 20, 6, 6, "Y2")
    c.line(48, 20, 48, 25, "T0")

    # --- Overhanging Half-Timbered Upper Jetty (x=9..95, y=40..62) ---
    c.rect(10, 40, 84, 22, "L1")
    for py in range(42, 60, 4):
        c.line(11, py, 92, py, "L2")
    # Heavy dark-oak timber framing & crooked diagonal braces
    c.rect(9, 40, 86, 3, "T0")
    c.rect(9, 59, 86, 4, "T0")
    c.line(9, 60, 94, 60, "T2")
    for tx in (10, 30, 50, 70, 91):
        c.rect(tx, 40, 3, 22, "T0")
        c.line(tx + 1, 40, tx + 1, 61, "T2")
    # Diagonal X-braces
    c.line(13, 43, 29, 58, "T1", thickness=1)
    c.line(73, 58, 90, 43, "T1", thickness=1)
    # Warm amber lit upper windows
    for wx in (17, 36, 56, 76):
        _draw_mullioned_window(c, wx, 45, 9, 11, lit=True, glass_a="Y1", glass_b="Y2")
    # Carved oak jetty corbel brackets casting shadow onto ground floor
    c.rect(13, 63, 78, 3, "T0")
    for bx in (15, 31, 51, 71, 87):
        c.rect(bx, 63, 3, 5, "T1")
        c.pset(bx + 1, 64, "T3")

    # --- Recessed Ground Floor & Barrel Porch (x=13..91, y=64..86) ---
    _draw_brick_wall(c, 14, 65, 76, 21, "R0", "R1", "R2")
    c.rect(14, 80, 76, 6, "C1")
    # Glowing tavern ground windows
    _draw_mullioned_window(c, 19, 68, 13, 11, lit=True, glass_a="Y1", glass_b="Y3")
    _draw_mullioned_window(c, 71, 68, 13, 11, lit=True, glass_a="Y1", glass_b="Y3")

    # Covered timber barrel porch & arched tavern doorway (x=38..66, y=64..86)
    c.rect(39, 64, 26, 4, "T1")
    c.line(39, 64, 64, 64, "T3")
    _draw_pointed_arch(c, 52, 68, 7, 18, fill="T0", rim="T2")
    c.rect(47, 71, 10, 15, "T2")
    c.line(52, 71, 52, 85, "T0")
    # Porch lantern glowing warmly
    c.rect(59, 69, 3, 5, "Y1")
    c.pset(60, 70, "Y3")
    # Stacked oak ale barrels flanking the porch
    for bx, by in ((34, 77), (40, 78), (62, 77), (68, 78)):
        c.rect(bx, by, 6, 8, "T2")
        c.line(bx, by, bx + 5, by, "T3")
        c.line(bx, by + 2, bx + 5, by + 2, "C0")
        c.line(bx, by + 6, bx + 5, by + 6, "C0")
        c.line(bx + 2, by + 1, bx + 2, by + 7, "T3")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_tavern.png"))


# ============================================================================
# 8. bldg_ghent_foundry.png (120x96)
# ============================================================================

def make_bldg_ghent_foundry(sprites_dir: str) -> None:
    """120x96 Stone & soot-brick blacksmith/alchemist foundry with glowing hearth arch & bellows lean-to."""
    c = PixelCanvas(120, 96)

    # Ground drop shadow
    c.ellipse(60, 90, 54, 4.5, (14, 12, 18, 125))

    # --- Tall Iron & Soot-Brick Chimney Stack (x=72..90, y=6..46) ---
    _draw_brick_wall(c, 74, 10, 14, 34, "R0", "R1", "C0")
    # Iron reinforcing bands
    for iy in (12, 20, 28, 36):
        c.rect(73, iy, 16, 2, "O1")
        c.line(74, iy, 87, iy, "SG1")
    # Ember-lit smoke plume above flue
    c.ellipse(81, 7, 5, 2.5, (68, 63, 67, 175))
    c.ellipse(86, 4, 6, 2.5, (96, 89, 90, 125))
    c.pset(80, 9, "Y1")
    c.pset(83, 8, "R2")

    # --- Main Foundry Roof & Vented Ridge Monitor (x=10..94, y=24..50) ---
    _draw_shingles(c, 10, 26, 84, 24, "N", "S", "CS")
    c.line(10, 26, 93, 26, "C2")
    # Raised forge smoke vent monitor
    c.rect(28, 20, 32, 7, "C0")
    c.line(28, 20, 59, 20, "C2")
    for vx in range(31, 58, 4):
        c.rect(vx, 22, 2, 4, "Y0")

    # --- Stone & Soot-Brick Foundry Hall (x=12..92, y=48..90) ---
    _draw_dark_fortress_stone(c, 12, 48, 80, 42, seed=1414, row_h=5, blk_w=10, moss=False)
    # Soot-brick upper band & patches
    _draw_brick_wall(c, 14, 48, 76, 12, "R0", "R1", "C0")
    # Iron tie-rod stars
    for ix in (20, 62, 84):
        c.rect(ix, 53, 3, 3, "SG1")

    # --- Glowing Orange Forge Hearth Arch (x=22..56, y=58..90) ---
    _draw_pointed_arch(c, 39, 58, 15, 32, fill="N", rim="C2")
    _draw_pointed_arch(c, 39, 61, 13, 29, fill="R0", rim="C0")
    # Layered roaring furnace glow
    c.ellipse(39, 80, 11, 8, "R2")
    c.ellipse(39, 81, 9, 6, "Y0")
    c.ellipse(39, 82, 6, 4, "Y1")
    c.ellipse(39, 83, 4, 2.5, "Y2")
    c.rect(37, 83, 4, 2, "Y3")
    # Warm firelight spill onto cobble threshold
    c.ellipse(39, 90, 14, 2.5, (226, 152, 48, 115))
    # Iron hearth grate bars
    for gx in (31, 35, 43, 47):
        c.line(gx, 66, gx, 88, "O0")

    # Foundry side door & alchemist retort window
    c.rect(64, 68, 12, 22, "T0")
    c.rect(65, 69, 10, 21, "T1")
    c.line(65, 75, 74, 75, "C0")
    c.line(65, 83, 74, 83, "C0")
    _draw_mullioned_window(c, 79, 64, 9, 11, lit=True, glass_a="Y0", glass_b="Y2")

    # --- Timber Bellows Lean-To Shed (x=90..114, y=52..90) ---
    # Slanted timber roof
    for dy in range(10):
        c.line(90, 52 + dy, 96 + dy * 2, 52 + dy, "T1" if dy % 2 == 0 else "T2")
    c.line(90, 52, 114, 61, "T3")
    # Timber support posts & open shed bay
    c.rect(91, 61, 22, 29, "S")
    c.rect(91, 61, 3, 29, "T1")
    c.rect(110, 61, 3, 29, "T1")
    # Oversized leather-and-oak forge bellows inside lean-to
    c.rect(94, 70, 14, 9, "T2")
    c.line(94, 70, 107, 70, "T4")
    c.line(94, 74, 107, 74, "T0")
    c.line(94, 78, 107, 78, "T3")
    # Brass bellows nozzle pointing into foundry wall
    c.rect(91, 73, 4, 3, "Y1")
    c.pset(92, 74, "Y2")
    # Coal heap & water quench trough at bottom
    c.ellipse(102, 87, 7, 3, "O0")
    c.pset(100, 86, "SG1")
    c.pset(104, 86, "C1")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "bldg_ghent_foundry.png"))


# ============================================================================
# 9. prop_ghent_crane.png (56x64)
# ============================================================================

def make_prop_ghent_crane(sprites_dir: str) -> None:
    """56x64 Medieval Ghent Kraanlei wooden treadwheel harbour crane."""
    c = PixelCanvas(56, 64)

    # Ground drop shadow
    c.ellipse(24, 59, 18, 3.5, (14, 12, 18, 115))

    # --- Timber Wharf Plinth & Wheelhouse (x=7..33, y=24..58) ---
    # Heavy braced timber pedestal
    c.rect(9, 48, 22, 10, "T0")
    for px in range(10, 30, 4):
        c.rect(px, 49, 3, 8, "T2")
    c.line(9, 48, 30, 48, "T3")
    c.line(10, 57, 17, 49, "T1")
    c.line(29, 57, 22, 49, "T1")

    # Wooden treadwheel house
    c.rect(8, 26, 24, 23, "T1")
    for px in range(9, 31, 3):
        c.line(px, 26, px, 48, "T0")
        c.line(px + 1, 26, px + 1, 48, "T2")
    # Open side cutout revealing the wooden treadwheel
    c.rect(12, 30, 16, 16, "N")
    c.circle(20, 38, 7, "T2")
    c.circle(20, 38, 5, "T0")
    c.circle(20, 38, 4, "N")
    # Treadwheel spokes & axle hub
    c.line(14, 38, 26, 38, "T3")
    c.line(20, 32, 20, 44, "T3")
    c.line(16, 34, 24, 42, "T2")
    c.line(24, 34, 16, 42, "T2")
    c.circle(20, 38, 2, "C2")
    # Conical slate-shingle wheelhouse roof
    _draw_slate_spire(c, 20, 14, 13, 13)
    c.line(20, 11, 20, 14, "Y1")

    # --- Angled Timber Jib Boom, Pulley & Suspended Hook ---
    # Main boom beam from wheelhouse to top-right
    c.line(26, 29, 49, 7, "T0", thickness=3)
    c.line(26, 29, 49, 7, "T2", thickness=2)
    c.line(26, 28, 48, 6, "T3", thickness=1)
    # Diagonal support strut
    c.line(30, 40, 44, 14, "T0", thickness=2)
    c.line(30, 40, 44, 14, "T2", thickness=1)
    # Iron collar bands & top pulley sheave
    c.rect(47, 6, 4, 4, "C0")
    c.circle(49, 10, 2, "SG1")
    c.pset(49, 10, "Y1")
    # Taut hemp hoist rope (from wheelhouse -> boom tip -> hanging down)
    c.line(28, 24, 48, 8, "H1")
    c.line(49, 12, 49, 44, "H1")
    c.line(48, 14, 48, 42, "H2")
    # Heavy forged iron pulley block & cargo hook
    c.rect(47, 43, 5, 5, "C1")
    c.pset(49, 45, "Y1")
    c.line(49, 48, 49, 52, "SG2")
    c.line(49, 52, 46, 53, "SG2")
    c.line(46, 53, 45, 51, "SG1")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_ghent_crane.png"))


# ============================================================================
# 10. prop_dye_vat.png (28x24)
# ============================================================================

def make_prop_dye_vat(sprites_dir: str) -> None:
    """28x24 Wooden weaver's cloth dye vat brimming with rich indigo/crimson dye & draped cloth."""
    c = PixelCanvas(28, 24)

    # Ground shadow
    c.ellipse(14, 21, 10, 2.5, (14, 12, 18, 110))

    # Oak stave vat body (x=4..23, y=8..21)
    c.rect(5, 9, 18, 11, "T1")
    c.ellipse(14, 20, 9, 2.5, "T0")
    for sx in range(6, 22, 3):
        c.line(sx, 10, sx, 20, "T0")
        c.line(sx + 1, 10, sx + 1, 20, "T2")
    c.line(9, 10, 9, 20, "T3")
    # Iron hoop bands
    c.line(5, 13, 22, 13, "C0")
    c.line(6, 13, 14, 13, "SG1")
    c.line(5, 18, 22, 18, "C0")
    c.line(6, 18, 14, 18, "SG1")

    # Vat rim & brimming rich indigo/crimson dye surface
    c.ellipse(14, 9, 9.5, 3.5, "T2")
    c.ellipse(14, 9, 8.2, 2.7, "U0")
    c.ellipse(13, 9, 7.0, 2.2, "U1")
    c.ellipse(12, 8.5, 4.5, 1.5, "U2")
    # Swirl of crimson madder dye & wet specular highlight
    c.ellipse(17, 9.5, 3.5, 1.3, "I1")
    c.pset(11, 8, "W4")
    c.pset(18, 9, "I2")

    # Wooden stirring paddle leaning out of the vat
    c.line(8, 2, 13, 9, "T2", thickness=2)
    c.line(8, 2, 12, 8, "T4", thickness=1)

    # Freshly dyed crimson wool cloth draped over the right rim
    c.rect(18, 9, 5, 9, "I1")
    c.line(19, 9, 19, 17, "I2")
    c.line(21, 10, 21, 18, "I0")
    c.rect(19, 17, 4, 2, "D2")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_dye_vat.png"))


# ============================================================================
# 11. prop_evidence_chest.png (28x24)
# ============================================================================

def make_prop_evidence_chest(sprites_dir: str) -> None:
    """28x24 Iron-banded Bailiff's confiscated evidence strongbox with wax seal & brass lock."""
    c = PixelCanvas(28, 24)

    # Ground shadow
    c.ellipse(14, 21, 11, 2.5, (14, 12, 18, 115))

    # Domed oak strongbox lid (y=5..12)
    c.rect(4, 6, 20, 6, "T2")
    c.line(5, 5, 22, 5, "T3")
    c.line(5, 6, 22, 6, "T4")
    c.line(4, 11, 23, 11, "T0")
    # Chest lower box body (y=12..20)
    c.rect(4, 12, 20, 9, "T1")
    for py in (14, 17):
        c.line(5, py, 22, py, "T0")
    c.line(4, 20, 23, 20, "T0")

    # Heavy riveted iron corner & vertical straps
    for ix in (4, 8, 18, 22):
        c.rect(ix, 6, 2, 15, "C0")
        c.line(ix, 6, ix, 20, "SG1")
        for ry in (7, 13, 18):
            c.pset(ix, ry, "SG2")
    c.line(4, 12, 23, 12, "C0")

    # Gleaming brass lock plate & padlock at center
    c.rect(12, 10, 4, 5, "Y1")
    c.line(12, 10, 15, 10, "Y2")
    c.pset(13, 12, "K")
    c.pset(14, 12, "K")
    c.pset(13, 13, "Y0")

    # Official Bailiff's crimson wax seal & parchment ribbon across lid seam
    c.rect(18, 11, 3, 5, "L1")
    c.line(19, 11, 19, 15, "L0")
    c.circle(19, 11, 2, "I1")
    c.pset(18, 10, "BLD2")
    c.pset(19, 11, "Y2")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_evidence_chest.png"))


# ============================================================================
# 12. prop_anvil_forge.png (32x24)
# ============================================================================

def make_prop_anvil_forge(sprites_dir: str) -> None:
    """32x24 Blacksmith anvil on oak stump beside a glowing coal brazier."""
    c = PixelCanvas(32, 24)

    # Ground shadows
    c.ellipse(10, 21, 7, 2.2, (14, 12, 18, 110))
    c.ellipse(24, 21, 6, 2.2, (14, 12, 18, 110))

    # --- Left: Oak Stump & Horned Steel Anvil (x=2..17, y=7..21) ---
    # Bark-textured oak stump
    c.rect(5, 14, 10, 7, "T1")
    c.line(6, 14, 6, 20, "T2")
    c.line(9, 14, 9, 20, "T0")
    c.line(12, 14, 12, 20, "T2")
    c.line(5, 14, 14, 14, "T3")
    # Forged blacksmith anvil
    c.rect(6, 12, 8, 2, "C0")         # base foot
    c.rect(8, 10, 4, 2, "C1")         # waist
    c.rect(5, 7, 10, 3, "SG1")        # top working face
    c.line(5, 7, 14, 7, "SG3")        # bright steel bevel
    # Pointed anvil horn (left)
    c.line(2, 8, 5, 7, "SG2")
    c.line(3, 9, 5, 9, "C1")
    # Heel & hardy hole (right)
    c.rect(15, 7, 2, 2, "SG1")
    c.pset(13, 8, "N")

    # --- Right: Wrought-Iron Coal Brazier (x=18..30, y=6..21) ---
    # Tripod iron legs
    c.line(20, 15, 19, 21, "O1")
    c.line(24, 16, 24, 21, "C0")
    c.line(28, 15, 29, 21, "O1")
    # Iron brazier bowl
    c.rect(19, 11, 10, 5, "O1")
    c.line(19, 11, 28, 11, "SG1")
    c.line(20, 14, 27, 14, "C0")
    # Glowing mound of hot coals & embers
    c.ellipse(24, 10.5, 4.5, 2.2, "R1")
    c.ellipse(24, 10.0, 3.5, 1.6, "Y0")
    c.ellipse(23.5, 9.5, 2.2, 1.1, "Y1")
    c.pset(23, 9, "Y2")
    c.pset(25, 10, "Y2")
    # Rising forge sparks
    c.pset(22, 6, "Y2")
    c.pset(25, 5, "Y3")
    c.pset(27, 7, "Y1")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_anvil_forge.png"))


# ============================================================================
# 13. prop_tavern_sign.png (24x28)
# ============================================================================

def make_prop_tavern_sign(sprites_dir: str) -> None:
    """24x28 Wrought-iron hanging tavern signboard with a crooked loom emblem."""
    c = PixelCanvas(24, 28)

    # Subtle base shadow
    c.ellipse(6, 26, 4, 1.5, (14, 12, 18, 105))

    # Timber mounting post (left, x=3..6, y=3..26)
    c.rect(3, 3, 4, 23, "T1")
    c.line(4, 3, 4, 25, "T3")
    c.line(6, 3, 6, 25, "T0")
    c.rect(2, 2, 6, 2, "T2")

    # Scrolled wrought-iron bracket arm (x=6..21, y=5..9)
    c.line(6, 6, 21, 6, "C0")
    c.line(7, 5, 20, 5, "SG1")
    # Decorative iron scroll curl
    c.line(7, 10, 11, 6, "C0")
    c.pset(21, 5, "SG2")
    c.pset(21, 7, "C0")
    # Twin hanging iron rings
    for rx in (10, 18):
        c.line(rx, 7, rx, 9, "SG1")

    # Hanging oak-framed tavern signboard (x=8..20, y=9..21)
    c.rect(8, 9, 13, 12, "T0")
    c.rect(9, 10, 11, 10, "T2")
    c.rect(10, 11, 9, 8, "L1")
    c.line(10, 11, 18, 11, "L0")

    # Crooked Loom emblem painted on signboard face
    # Slightly tilted oak loom frame
    c.line(11, 12, 12, 18, "T0")
    c.line(16, 12, 17, 18, "T0")
    c.line(11, 13, 17, 12, "T2")
    c.line(12, 17, 17, 16, "T2")
    # Woven crimson & gold warp/shuttle threads
    c.line(13, 13, 13, 16, "I1")
    c.line(15, 13, 15, 16, "Y1")
    c.line(12, 15, 16, 14, "Y2")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_tavern_sign.png"))


# ============================================================================
# 14. prop_ferry_skiff.png (44x24)
# ============================================================================

def make_prop_ferry_skiff(sprites_dir: str) -> None:
    """44x24 Clinker-oak Ghent canal water-taxi skiff with oars, bench & brass bow lantern."""
    c = PixelCanvas(44, 24)

    # Subtle water wake ripples beneath hull
    c.ellipse(22, 16, 20, 5.5, (44, 93, 122, 130))
    c.line(4, 18, 12, 18, "W3")
    c.line(30, 19, 39, 19, "W4")

    # Clinker-oak pointed hull (bow right, stern left)
    for y in range(6, 19):
        if y < 12:
            t = (y - 6) / 6.0
            x0 = int(round(6 - 3 * t))
            x1 = int(round(35 + 6 * t))
        else:
            t = (y - 12) / 6.0
            x0 = int(round(3 + 4 * t))
            x1 = int(round(41 - 6 * t))
        c.line(x0, y, x1, y, "T1" if y % 2 == 0 else "T2")
        c.pset(x0, y, "T0")
        c.pset(x1, y, "T0")
    # Dark interior deck & plank ribs
    c.rect(8, 9, 25, 6, "T0")
    for rx in (11, 17, 23, 29):
        c.line(rx, 9, rx, 14, "T1")
    # Gunwale rim highlight
    c.line(6, 7, 36, 7, "T3")
    c.line(6, 16, 35, 16, "T0")

    # Passenger wooden thwarts & emerald cloth seat cushion
    c.rect(14, 8, 5, 8, "T2")
    c.rect(15, 9, 3, 6, "E1")
    c.line(15, 9, 15, 14, "E2")
    c.rect(24, 8, 4, 8, "T3")

    # Twin timber oars resting along gunwales
    c.line(10, 4, 28, 9, "T2")
    c.line(10, 3, 14, 4, "T4")
    c.line(12, 20, 28, 15, "T2")
    c.line(11, 20, 15, 19, "T4")

    # Brass bow lantern & mooring coil at prow (right)
    c.circle(34, 12, 2, "H1")
    c.pset(34, 12, "H2")
    c.rect(38, 9, 3, 4, "Y1")
    c.pset(39, 10, "Y3")

    c.add_outline("K", selective_hue=True)
    c.save_png(os.path.join(sprites_dir, "prop_ferry_skiff.png"))


# ============================================================================
# ENTRYPOINT
# ============================================================================

def make_ghent_landmarks(sprites_dir: str) -> None:
    """Generate all 14 bespoke Grand Metropolis of Ghent landmark & prop sprites."""
    make_bldg_ghent_gravensteen(sprites_dir)
    make_bldg_ghent_belfry(sprites_dir)
    make_bldg_ghent_st_bavo(sprites_dir)
    make_bldg_ghent_vleeshuis(sprites_dir)
    make_bldg_ghent_guildhouse_a(sprites_dir)
    make_bldg_ghent_guildhouse_b(sprites_dir)
    make_bldg_ghent_tavern(sprites_dir)
    make_bldg_ghent_foundry(sprites_dir)
    make_prop_ghent_crane(sprites_dir)
    make_prop_dye_vat(sprites_dir)
    make_prop_evidence_chest(sprites_dir)
    make_prop_anvil_forge(sprites_dir)
    make_prop_tavern_sign(sprites_dir)
    make_prop_ferry_skiff(sprites_dir)
