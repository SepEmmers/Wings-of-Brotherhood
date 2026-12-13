"""
Deterministic HD-2D Surface Texture & Sprite Normal-Map Baker
==============================================================
Generates tileable 64x64 pixel-art PBR surface textures (+ wrap-seamless Sobel
normal maps) in `assets/hd2d/textures/` and height-field tangent normal maps in
`assets/hd2d/normals/` for existing Brabant Reed-Fens sprites in `assets/sprites/`.
Zero AI image generation: pure deterministic math + pixel height fields.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np
from PIL import Image

ROOT_DIR = Path(__file__).resolve().parent.parent
SPRITES_DIR = ROOT_DIR / "assets" / "sprites"
TEX_OUT_DIR = ROOT_DIR / "assets" / "hd2d" / "textures"
NORM_OUT_DIR = ROOT_DIR / "assets" / "hd2d" / "normals"

BAYER_2X2 = np.array([[0.0, 0.5], [0.75, 0.25]], dtype=np.float32)

SPRITE_PREFIXES = (
    "boy",
    "npc_",
    "dragon_",
    "animal_",
    "prop_",
    "bldg_",
    "building_",
    "city_",
    "furn_",
)

SPRITE_EXACT = {
    "boy_kneel.png",
    "building_baker.png",
    "building_house.png",
    "building_outpost.png",
    "building_ropewalk.png",
    "building_warehouse.png",
    "merchant_cog.png",
    "prop_ale_barrel_rack.png",
    "prop_ballista_wagon.png",
    "prop_bed.png",
    "prop_bed_sleeping.png",
    "prop_pine_dark.png",
    "prop_pine_tree.png",
    "prop_fern_cluster.png",
    "prop_campfire_0.png",
    "prop_campfire_1.png",
    "prop_wall_brazier.png",
    "prop_wall_banner.png",
    "prop_bramble_thicket_1.png",
    "prop_bramble_thicket.png",
    "prop_crate.png",
    "prop_cairn_stone.png",
    "prop_cloth_bales.png",
    "prop_dropped_note.png",
    "prop_drying_herbs.png",
    "prop_garrison_rack.png",
    "prop_hay_bale.png",
    "prop_hearth.png",
    "prop_herb_planter.png",
    "prop_hunter_bolt.png",
    "prop_iron_chain_wagon.png",
    "prop_knot_clue.png",
    "prop_noticeboard.png",
    "prop_milestone.png",
    "prop_bollard.png",
    "prop_lantern.png",
    "prop_river_stone_0.png",
    "prop_medieval_lever_idle.png",
    "prop_medieval_lever_pulled.png",
    "prop_culvert_tunnel_h.png",
    "prop_dragon_vent_grate.png",
    "prop_mutton_joint.png",
    "prop_meat_cut.png",
    "prop_rope_coil.png",
    "prop_hatchling_sling.png",
    "prop_barrel.png",
    "prop_bread_loaf.png",
    "prop_brick_bread_oven.png",
    "prop_canal_barge_h.png",
    "prop_canal_barge_h_cargo.png",
    "prop_canal_barge_v.png",
    "prop_canal_barge_v_cargo.png",
    "prop_church_pulpit.png",
    "prop_flour_sack_stack.png",
    "prop_herring_bucket.png",
    "prop_herring_fish.png",
    "prop_lime_tree.png",
    "prop_pier_wake_0.png",
    "prop_pier_wake_1.png",
    "prop_port_gatehouse.png",
    "prop_rigging_post.png",
    "prop_rope_windlass.png",
    "prop_shuttle_pouch.png",
    "prop_stall_food.png",
    "prop_stall_gear.png",
    "prop_stone_fountain.png",
    "prop_table_supper.png",
    "prop_tavern_table.png",
    "prop_treasure_chest_closed.png",
    "prop_twine_cache.png",
    "prop_water_trough.png",
    "prop_wine_cask_cart.png",
    "prop_winch_post.png",
    "prop_slash_arc.png",
}


def _hash_noise(w: int, h: int, seed: int) -> np.ndarray:
    return np.random.default_rng(seed).random((h, w), dtype=np.float32)


def _bake_tileable_surface(
    rgb: np.ndarray,
    height: np.ndarray,
    out_path: Path,
    quantize_steps: int = 6,
    normal_strength: float = 1.15,
) -> None:
    """Applies subtle Bayer pixel dithering, AO, and wrap-seamless Sobel normal map."""
    h, w, _ = rgb.shape
    pad_z = np.pad(height, 1, mode="wrap")
    gx = (pad_z[1:-1, 2:] - pad_z[1:-1, :-2]) * normal_strength
    gy = (pad_z[2:, 1:-1] - pad_z[:-2, 1:-1]) * normal_strength
    gz = np.ones_like(gx) * 1.35
    inv_len = 1.0 / np.sqrt(gx * gx + gy * gy + gz * gz + 1e-8)
    nx = -gx * inv_len
    ny = -gy * inv_len
    nz = gz * inv_len

    dot = np.clip(nx * (-0.42) + ny * (-0.64) + nz * 0.64, -0.35, 1.0)
    bayer = np.tile(BAYER_2X2, (h // 2 + 1, w // 2 + 1))[:h, :w]
    lit = np.clip((dot + 0.35) / 1.35, 0.0, 1.0)
    q = np.floor(lit * quantize_steps + (bayer - 0.5) * 0.32) / float(quantize_steps)
    height_ao = np.clip(0.84 + 0.18 * (height / (float(np.max(height)) + 1e-4)), 0.72, 1.05)
    shade = (0.72 + 0.34 * q) * height_ao

    out_rgb = np.clip(rgb * shade[:, :, None], 0.0, 255.0).astype(np.uint8)
    Image.fromarray(out_rgb, "RGB").save(out_path)

    n_rgb = np.zeros((h, w, 3), dtype=np.uint8)
    n_rgb[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgb[:, :, 1] = np.clip((-ny * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgb[:, :, 2] = np.clip(nz * 255.0, 128, 255).astype(np.uint8)
    Image.fromarray(n_rgb, "RGB").save(out_path.with_name(f"{out_path.stem}_n.png"))


def _sculpt_fen_moss(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 2101)
    n2 = _hash_noise(s, s, 2102)
    wave = 0.5 + 0.5 * np.sin(xx * 0.29 + yy * 0.19) * np.cos(yy * 0.24 - xx * 0.15)
    tuft = np.clip(n1 * 0.62 + wave * 0.38, 0.0, 1.0)

    moss = np.array([56.0, 86.0, 48.0], dtype=np.float32)
    deep_fen = np.array([40.0, 62.0, 38.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = moss[c] * tuft + deep_fen[c] * (1.0 - tuft)

    reed_tip = (n2 > 0.91) & ((xx + yy) % 2 == 0)
    clover = (n2 > 0.85) & (n2 <= 0.88)
    rgb[reed_tip] = np.array([86.0, 112.0, 58.0], dtype=np.float32)
    rgb[clover] = np.array([72.0, 94.0, 64.0], dtype=np.float32)

    height = 1.1 + tuft * 1.4 + np.where(reed_tip, 1.0, 0.0) + n2 * 0.4
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=0.65)


def _sculpt_fen_peat(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 2201)
    n2 = _hash_noise(s, s, 2202)
    swell = 0.5 + 0.5 * np.sin(xx * 0.24 + yy * 0.18)
    peat = np.array([62.0, 54.0, 44.0], dtype=np.float32)
    damp = np.array([44.0, 48.0, 38.0], dtype=np.float32)
    mix = np.clip(n1 * 0.6 + swell * 0.4, 0.0, 1.0)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = peat[c] * mix + damp[c] * (1.0 - mix)
    sedge = n2 > 0.90
    rgb[sedge] = np.array([72.0, 92.0, 56.0], dtype=np.float32)
    height = 1.0 + mix * 1.5 + np.where(sedge, 1.1, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.15)


def _sculpt_fen_dirt(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 2301)
    n2 = _hash_noise(s, s, 2302)
    rut = 0.5 + 0.5 * np.sin(xx * 0.196)
    base = np.array([96.0, 72.0, 50.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = base[c] + (n1 - 0.5) * 18.0 - rut * 10.0
    pebble = n2 > 0.92
    rgb[pebble] = np.array([118.0, 112.0, 102.0], dtype=np.float32)
    height = 1.4 + n1 * 1.2 - rut * 0.5 + np.where(pebble, 0.9, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=0.72)


def _sculpt_flemish_cobble(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 16
    col_w = 24
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 12
    bx = (xx + shift) % col_w
    b_id = (row * 7 + ((xx + shift) // col_w) * 13) % 11
    mortar = (ry == 0) | (ry == 15) | (bx == 0) | (bx == col_w - 1)
    edge_dist = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)

    n = _hash_noise(s, s, 2401)
    base = np.array([84.0, 86.0, 94.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 5.0) * 3.2 + (n - 0.5) * 8.0
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = base[c] + tint
    moss_mortar = mortar & (n > 0.58)
    mortar_col = (44.0, 46.0, 50.0)
    moss_col = (54.0, 74.0, 48.0)
    for c in range(3):
        rgb[:, :, c] = np.where(mortar, mortar_col[c], rgb[:, :, c])
        rgb[:, :, c] = np.where(moss_mortar, moss_col[c], rgb[:, :, c])
    height = np.where(mortar, 0.4, 1.5 + np.minimum(edge_dist, 3.0) * 0.35 + n * 0.30)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=0.78)


def _sculpt_oak_planks(out_path: Path, dark: bool = False) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    plank_h = 16
    plank_idx = yy // plank_h
    in_plank_y = yy % plank_h
    joint_x = ((xx + plank_idx * 32) % 64) == 0
    seam_y = in_plank_y == 0
    is_seam = seam_y | joint_x

    rng = np.random.default_rng(2509 if dark else 2505)
    plank_tint = rng.uniform(-9.0, 9.0, size=4)
    grain_noise = rng.uniform(-7.0, 7.0, size=(s, s // 4))
    grain = np.repeat(grain_noise, 4, axis=1) + rng.uniform(-3.0, 3.0, size=(s, s))

    base = np.array([82.0, 56.0, 38.0] if dark else [136.0, 94.0, 58.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = base[c] + plank_tint[plank_idx] + grain * 0.85

    height = 2.6 + np.sin(in_plank_y / float(plank_h) * np.pi) * 0.9 + grain * 0.05
    seam_col = (30.0, 20.0, 16.0) if dark else (48.0, 32.0, 20.0)
    peg_col = (48.0, 44.0, 46.0) if dark else (72.0, 48.0, 30.0)
    for py in range(4):
        yc = py * plank_h
        offset_x = (py * 32) % 64
        for dx, dy in ((3, 4), (3, 11), (61, 4), (61, 11)):
            px = (offset_x + dx) % 64
            py_c = (yc + dy) % 64
            rgb[py_c, px] = peg_col
            height[py_c, px] = 3.8 if dark else 3.0
    for c in range(3):
        rgb[:, :, c] = np.where(is_seam, seam_col[c], rgb[:, :, c])
    height = np.where(is_seam, 0.3, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.25)


def _sculpt_weir_stone(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 16
    col_w = 32
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * (col_w // 2)
    bx = (xx + shift) % col_w
    b_id = (row * 5 + ((xx + shift) // col_w) * 11) % 9
    mortar = (ry == 0) | (ry == 15) | (bx == 0) | (bx == col_w - 1)
    edge_dist = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)

    n = _hash_noise(s, s, 2601)
    base = np.array([128.0, 124.0, 116.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 4.0) * 3.2 + (n - 0.5) * 11.0
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = base[c] + tint
    moss = mortar & (n > 0.68)
    for c in range(3):
        rgb[:, :, c] = np.where(mortar, (62.0, 60.0, 58.0)[c], rgb[:, :, c])
        rgb[:, :, c] = np.where(moss, (70.0, 92.0, 60.0)[c], rgb[:, :, c])
    height = np.where(mortar, 0.2, 1.5 + np.minimum(edge_dist, 4.0) * 0.55 + n * 0.4)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.35)


def _sculpt_plaster_timber(out_path: Path) -> None:
    """Half-timbered medieval Flemish cream plaster framed by dark oak cross-beams."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n = _hash_noise(s, s, 2701)
    beam = (yy < 6) | (yy >= 58) | (xx < 6) | (xx >= 58) | ((xx >= 29) & (xx <= 34))
    plaster = np.array([168.0, 154.0, 128.0], dtype=np.float32)
    timber = np.array([68.0, 46.0, 32.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        p_col = plaster[c] + (n - 0.5) * 12.0
        t_col = timber[c] + (n - 0.5) * 8.0
        rgb[:, :, c] = np.where(beam, t_col, p_col)
    height = np.where(beam, 3.2 + n * 0.4, 1.4 + n * 0.35)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.25)


def _sculpt_clay_roof(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 16
    col_w = 16
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 8
    bx = (xx + shift) % col_w
    seam = (ry == 15) | (bx == 0)
    n = _hash_noise(s, s, 2801)
    tid = (row * 5 + ((xx + shift) // col_w) * 9) % 7
    base = np.array([154.0, 68.0, 52.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = np.where(seam, 54.0, base[c] + (tid - 3.0) * 5.0 + (n - 0.5) * 10.0)
    moss = (ry >= 12) & (n > 0.84)
    rgb[moss] = np.array([82.0, 102.0, 62.0], dtype=np.float32)
    height = np.where(seam, 0.3, 1.0 + ry * 0.16 + n * 0.35)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.3)


def _sculpt_slate_roof(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 16
    col_w = 16
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 8
    bx = (xx + shift) % col_w
    seam = (ry == 15) | (bx == 0)
    n = _hash_noise(s, s, 2901)
    tid = (row * 5 + ((xx + shift) // col_w) * 9) % 7
    base = np.array([68.0, 76.0, 92.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = np.where(seam, 36.0, base[c] + (tid - 3.0) * 4.0 + (n - 0.5) * 8.0)
    height = np.where(seam, 0.3, 1.0 + ry * 0.15 + n * 0.3)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.3)


def _sculpt_flemish_brick(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 8
    col_w = 16
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 8
    bx = (xx + shift) % col_w
    mortar = (ry == 0) | (bx == 0)
    n = _hash_noise(s, s, 3101)
    bid = (row * 7 + ((xx + shift) // col_w) * 11) % 7
    ochre_warm = (row + ((xx + shift) // col_w)) % 4 == 0
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    base_brick = np.array([138.0, 74.0, 56.0], dtype=np.float32)
    alt_ochre = np.array([154.0, 102.0, 66.0], dtype=np.float32)
    mortar_col = np.array([152.0, 142.0, 122.0], dtype=np.float32)
    for c in range(3):
        b_col = np.where(ochre_warm, alt_ochre[c], base_brick[c]) + (bid - 3.0) * 6.0 + (n - 0.5) * 12.0
        m_col = mortar_col[c] + (n - 0.5) * 10.0
        rgb[:, :, c] = np.where(mortar, m_col, b_col)
    bevel = ((ry == 1) | (ry == 7) | (bx == 1) | (bx == 15)) & (~mortar)
    height = np.where(mortar, 0.35 + n * 0.15, np.where(bevel, 1.4 + n * 0.25, 2.25 + n * 0.35))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.35)


def _sculpt_harbor_cobble(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    row_h = 8
    col_w = 10
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 5
    bx = (xx + shift) % col_w
    seam = (ry == 0) | (bx == 0)
    n = _hash_noise(s, s, 3201)
    sid = (row * 5 + ((xx + shift) // col_w) * 9) % 6
    base = np.array([92.0, 98.0, 108.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        stone = base[c] + (sid - 2.5) * 7.5 + (n - 0.5) * 14.0
        rgb[:, :, c] = np.where(seam, 38.0 + n * 8.0, stone)
    # Subtle Zwin sea-damp & dockside moss tint in crevices
    damp_crevice = (ry <= 1) & (n > 0.78)
    rgb[damp_crevice] = np.array([58.0, 74.0, 62.0], dtype=np.float32)
    bevel = ((ry == 1) | (ry == 7) | (bx == 1) | (bx == 9)) & (~seam)
    height = np.where(seam, 0.25, np.where(bevel, 1.35 + n * 0.25, 2.15 + n * 0.40))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.40)


def _sculpt_sail_canvas(out_path: Path) -> None:
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n = _hash_noise(s, s, 3301)
    # Vertical cloth panels + horizontal reefing seams
    panel_seam = (xx % 16 == 0)
    reef_seam = (yy % 21 == 10)
    weave = (((xx + yy) % 2) * 2.0 - 1.0) * 4.5
    base = np.array([214.0, 198.0, 168.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    salt_stain = (n < 0.28)
    for c in range(3):
        cloth = base[c] + weave + (n - 0.5) * 16.0 - np.where(salt_stain, 12.0, 0.0)
        cloth = np.where(panel_seam, cloth - 26.0, cloth)
        cloth = np.where(reef_seam, cloth - 20.0, cloth)
        rgb[:, :, c] = cloth
    height = 1.6 + weave * 0.04 + n * 0.30
    height = np.where(panel_seam, 2.25, height)
    height = np.where(reef_seam, 2.05, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.05)


def _sculpt_horizon_treeline(out_path: Path) -> None:
    """256x80 pixel-art distant Brabant treeline & far Louvain belfry spire silhouette."""
    w, h = 256, 80
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    height_map = np.zeros((h, w), dtype=np.float32)
    rng = np.random.default_rng(3001)

    for x in range(w):
        ridge_h = int(22 + 12 * np.sin(x * 0.055) + 7 * np.cos(x * 0.14) + rng.integers(-2, 3))
        if x % 14 < 10:
            pine_bump = int(10 * (1.0 - abs((x % 14) - 5) / 5.0))
            ridge_h += pine_bump
        # Distant Louvain spire silhouette near x=196..218
        if 194 <= x <= 218:
            dx = abs(x - 206)
            if dx <= 2:
                ridge_h = max(ridge_h, 66 - dx * 4)
            elif dx <= 7:
                ridge_h = max(ridge_h, 46)
            else:
                ridge_h = max(ridge_h, 36)

        ridge_h = min(h - 2, max(6, ridge_h))
        for y in range(h - ridge_h, h):
            elev = (y - (h - ridge_h)) / max(1.0, float(ridge_h))
            is_spire = 194 <= x <= 218 and (h - y) > 34
            if is_spire:
                col = (52, 56, 74) if elev < 0.4 else (38, 42, 58)
            else:
                col = (44, 62, 54) if elev < 0.35 else ((34, 48, 44) if elev < 0.72 else (26, 36, 36))
            rgba[y, x, :3] = col
            rgba[y, x, 3] = 255
            height_map[y, x] = 2.0 + (1.0 - elev) * 2.5

    Image.fromarray(rgba, "RGBA").save(out_path)

    pad_z = np.pad(height_map, 1, mode="edge")
    gx = (pad_z[1:-1, 2:] - pad_z[1:-1, :-2]) * 0.9
    gy = (pad_z[2:, 1:-1] - pad_z[:-2, 1:-1]) * 0.9
    gz = np.ones_like(gx) * 1.6
    inv = 1.0 / np.sqrt(gx * gx + gy * gy + gz * gz + 1e-8)
    nx, ny, nz = -gx * inv, -gy * inv, gz * inv
    n_rgba = np.zeros((h, w, 4), dtype=np.uint8)
    mask = rgba[:, :, 3] > 0
    n_rgba[mask, 0] = np.clip((nx[mask] * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgba[mask, 1] = np.clip((-ny[mask] * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgba[mask, 2] = np.clip(nz[mask] * 255.0, 128, 255).astype(np.uint8)
    n_rgba[mask, 3] = 255
    Image.fromarray(n_rgba, "RGBA").save(out_path.with_name(f"{out_path.stem}_n.png"))


def _bake_sprite_normal(src_path: Path, out_path: Path) -> None:
    """Builds a tangent-space normal map from sprite alpha dome + luminance relief."""
    img = Image.open(src_path).convert("RGBA")
    arr = np.asarray(img, dtype=np.float32)
    alpha = arr[:, :, 3] > 128.0
    h, w = alpha.shape

    # Exact integer Manhattan-to-Euclidean pillow dome inside opaque silhouette
    dist = np.zeros((h, w), dtype=np.float32)
    if np.any(alpha):
        cur = alpha.copy()
        for step in range(1, 14):
            pad = np.pad(cur, 1, mode="constant", constant_values=False)
            eroded = pad[1:-1, 1:-1] & pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
            dist[cur & (~eroded)] = float(step)
            if not np.any(eroded):
                break
            cur = eroded
        if np.any(cur):
            dist[cur] = 14.0
        dist_norm = np.clip(dist / max(1.0, float(np.max(dist))), 0.0, 1.0)
        dome = np.sqrt(dist_norm)
    else:
        dome = np.zeros((h, w), dtype=np.float32)

    lum = (0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]) / 255.0
    height = np.where(alpha, dome * 2.8 + lum * 1.1, 0.0)

    pad_z = np.pad(height, 1, mode="edge")
    gx = (pad_z[1:-1, 2:] - pad_z[1:-1, :-2]) * 0.95
    gy = (pad_z[2:, 1:-1] - pad_z[:-2, 1:-1]) * 0.95
    gz = np.ones_like(gx) * 1.55
    inv = 1.0 / np.sqrt(gx * gx + gy * gy + gz * gz + 1e-8)
    nx = -gx * inv
    ny = -gy * inv
    nz = gz * inv

    n_rgba = np.zeros((h, w, 4), dtype=np.uint8)
    n_rgba[:, :, 0] = 128
    n_rgba[:, :, 1] = 128
    n_rgba[:, :, 2] = 255
    n_rgba[alpha, 0] = np.clip((nx[alpha] * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgba[alpha, 1] = np.clip((-ny[alpha] * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgba[alpha, 2] = np.clip(nz[alpha] * 255.0, 128, 255).astype(np.uint8)
    n_rgba[alpha, 3] = 255
    Image.fromarray(n_rgba, "RGBA").save(out_path)


def _sculpt_louvain_speklagen(out_path: Path) -> None:
    """Alternating red Flemish brick courses & pale Gobertange sandstone bands."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n = _hash_noise(s, s, 3401)
    band_y = yy % 16
    is_stone_band = band_y >= 11
    row = yy // 4
    ry = yy % 4
    bx = (xx + (row % 2) * 8) % 16
    sx = (xx + ((yy // 16) % 2) * 10) % 20
    mortar_brick = (~is_stone_band) & ((ry == 0) | (bx == 0))
    mortar_stone = is_stone_band & ((band_y == 11) | (band_y == 15) | (sx == 0))
    mortar = mortar_brick | mortar_stone
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    b_tid = (row * 5 + ((xx + (row % 2) * 8) // 16) * 11) % 4
    brick_col = np.array([152.0, 74.0, 56.0], dtype=np.float32)
    stone_col = np.array([216.0, 204.0, 178.0], dtype=np.float32)
    m_col = np.array([98.0, 92.0, 86.0], dtype=np.float32)
    for c in range(3):
        b = brick_col[c] + (b_tid - 1.5) * 9.0 + (n - 0.5) * 14.0
        st = stone_col[c] + (n - 0.5) * 12.0
        wall = np.where(is_stone_band, st, b)
        rgb[:, :, c] = np.where(mortar, m_col[c] + n * 8.0, wall)
    height = np.where(mortar, 0.35, np.where(is_stone_band, 2.35 + n * 0.35, 1.95 + n * 0.30))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.35)


def _sculpt_gothic_tracery(out_path: Path) -> None:
    """Gobertange limestone ashlar with recessed vertical lancet tracery bays."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n = _hash_noise(s, s, 3501)
    bx = xx % 16
    ry = yy % 16
    in_lancet = (bx >= 3) & (bx <= 12) & (yy % 32 >= 4) & (yy % 32 <= 28)
    arch_groove = ((yy % 32 == 4) | (yy % 32 == 5)) & (bx >= 5) & (bx <= 10)
    seam = (bx == 0) | (ry == 0)
    base = np.array([204.0, 194.0, 174.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        col = base[c] + (n - 0.5) * 12.0
        col = np.where(in_lancet, col - 24.0, col)
        col = np.where(arch_groove | seam, col - 38.0, col)
        rgb[:, :, c] = col
    height = np.where(seam | arch_groove, 0.40, np.where(in_lancet, 1.15 + n * 0.25, 2.35 + n * 0.30))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.40)


def _sculpt_shrine_basalt(out_path: Path) -> None:
    """Dark subterranean basalt masonry with mossy mortar crevices and faint bronze veins."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n = _hash_noise(s, s, 3601)
    row = yy // 12
    ry = yy % 12
    bx = (xx + (row % 2) * 10) % 20
    seam = (ry == 0) | (bx == 0)
    moss = (ry <= 1) & (n > 0.72)
    gold_fleck = (~seam) & (n > 0.94)
    base = np.array([56.0, 58.0, 68.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        rgb[:, :, c] = np.where(seam, 24.0 + n * 8.0, base[c] + (n - 0.5) * 18.0)
    rgb[moss] = np.array([54.0, 86.0, 58.0], dtype=np.float32)
    rgb[gold_fleck] = np.array([196.0, 156.0, 74.0], dtype=np.float32)
    height = np.where(seam, 0.25, 2.10 + n * 0.45)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.45)


def _sculpt_pine_needles(out_path: Path) -> None:
    """Forest floor pine-needle carpet over dark damp moss loam."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 3701)
    n2 = _hash_noise(s, s, 3702)
    is_needle = ((xx * 3 + yy * 5) % 11 == 0) & (n1 > 0.45)
    is_moss = n2 > 0.68
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    loam = np.array([58.0, 48.0, 36.0], dtype=np.float32)
    needle = np.array([104.0, 74.0, 44.0], dtype=np.float32)
    moss_c = np.array([48.0, 78.0, 46.0], dtype=np.float32)
    for c in range(3):
        val = loam[c] + (n1 - 0.5) * 14.0
        val = np.where(is_moss, moss_c[c] + (n2 - 0.5) * 12.0, val)
        val = np.where(is_needle, needle[c] + (n1 - 0.5) * 10.0, val)
        rgb[:, :, c] = val
    height = 1.0 + n1 * 0.45 + np.where(is_needle, 0.35, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.15)


def _sculpt_tree_bark(out_path: Path) -> None:
    """Gnarled vertical tree bark ridges with deep vertical crevices and rough plates."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 3801)
    n2 = _hash_noise(s, s, 3802)
    # Periodic vertical bark plates warped smoothly along Y
    warp = np.sin(yy * (2.0 * np.pi / 32.0) + np.cos(xx * (2.0 * np.pi / 16.0)) * 0.8) * 1.4
    col_coord = (xx.astype(np.float32) + warp) % 8.0
    crevice = (col_coord < 1.3) | ((col_coord > 4.2) & (col_coord < 4.9) & (n2 > 0.45))
    plate_edge = (col_coord >= 1.3) & (col_coord < 2.2)
    lichen = (~crevice) & (n1 > 0.90) & (n2 > 0.65)
    # Vertical fiber striations
    fiber = np.sin(xx * (2.0 * np.pi / 4.0) + yy * (2.0 * np.pi / 64.0) * 2.0) * 0.5 + 0.5
    base = np.array([92.0, 62.0, 40.0], dtype=np.float32)
    deep = np.array([38.0, 24.0, 16.0], dtype=np.float32)
    hi = np.array([124.0, 88.0, 58.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = base[c] + (fiber - 0.5) * 16.0 + (n1 - 0.5) * 18.0
        val = np.where(plate_edge, hi[c] + (n2 - 0.5) * 12.0, val)
        val = np.where(crevice, deep[c] + n2 * 10.0, val)
        rgb[:, :, c] = val
    rgb[lichen] = np.array([86.0, 106.0, 68.0], dtype=np.float32)
    height = np.where(crevice, 0.25 + n2 * 0.25, np.where(plate_edge, 2.35 + n1 * 0.35, 1.85 + fiber * 0.35 + n1 * 0.30))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.55)


def _sculpt_conifer_boughs(out_path: Path) -> None:
    """Layered dark evergreen pine needle clusters & bough scallops matching prop_tree_pine.png."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 3901)
    n2 = _hash_noise(s, s, 3902)
    # Overlapping downward-draping needle tiers (tileable 16px rows, 16px columns staggered)
    row = yy // 16
    ry = yy % 16
    bx = (xx + (row % 2) * 8) % 16
    scallop_y = ry.astype(np.float32) - np.abs(bx.astype(np.float32) - 7.5) * 0.45
    under_shadow = scallop_y > 11.5
    tip_hi = (scallop_y >= 2.0) & (scallop_y <= 5.5) & ((bx + ry) % 3 == 0)
    needle_stroke = ((bx * 2 + ry) % 4 == 0) & (n1 > 0.35)
    deep_c = np.array([24.0, 52.0, 38.0], dtype=np.float32)
    mid_c = np.array([42.0, 86.0, 56.0], dtype=np.float32)
    hi_c = np.array([72.0, 126.0, 74.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = mid_c[c] + (n1 - 0.5) * 16.0
        val = np.where(needle_stroke, hi_c[c] * 0.85 + mid_c[c] * 0.15 + (n2 - 0.5) * 10.0, val)
        val = np.where(tip_hi, hi_c[c] + n2 * 12.0, val)
        val = np.where(under_shadow, deep_c[c] + n1 * 10.0, val)
        rgb[:, :, c] = val
    height = np.where(under_shadow, 0.45 + n1 * 0.25, np.where(tip_hi, 2.30 + n2 * 0.30, 1.55 + n1 * 0.40))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.40)


def _sculpt_leaf_canopy(out_path: Path) -> None:
    """Clustered oak & lime foliage clumps matching prop_tree_oak.png and prop_bush.png."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4001)
    n2 = _hash_noise(s, s, 4002)
    row = yy // 16
    ry = (yy % 16).astype(np.float32) - 7.5
    rx = ((xx + (row % 2) * 8) % 16).astype(np.float32) - 7.5
    dist = np.sqrt(rx * rx + ry * ry)
    crevice = dist > 7.4
    leaf_rim = (dist >= 4.2) & (dist <= 6.8) & (ry < 1.5)
    leaf_speck = (~crevice) & ((xx * 3 + yy * 7) % 7 <= 1) & (n2 > 0.40)
    deep_c = np.array([34.0, 68.0, 34.0], dtype=np.float32)
    mid_c = np.array([64.0, 114.0, 50.0], dtype=np.float32)
    hi_c = np.array([106.0, 158.0, 68.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = mid_c[c] + (n1 - 0.5) * 16.0
        val = np.where(leaf_rim | leaf_speck, hi_c[c] + (n2 - 0.5) * 14.0, val)
        val = np.where(crevice, deep_c[c] + n1 * 10.0, val)
        rgb[:, :, c] = val
    height = np.where(crevice, 0.35 + n1 * 0.25, np.where(leaf_rim, 2.35 + n2 * 0.30, 1.75 + n1 * 0.45))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.42)


def _sculpt_straw_thatch(out_path: Path) -> None:
    """Bundled golden-ochre reed thatch & straw stalks for cottages, hay bales & nests."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4101)
    n2 = _hash_noise(s, s, 4102)
    tier_y = yy % 16
    eave_shadow = tier_y >= 14
    stalk = (xx + (yy // 16) * 5) % 3 == 0
    stalk_hi = stalk & (n1 > 0.38)
    deep_c = np.array([112.0, 82.0, 36.0], dtype=np.float32)
    mid_c = np.array([168.0, 132.0, 60.0], dtype=np.float32)
    hi_c = np.array([212.0, 174.0, 88.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = mid_c[c] + (n1 - 0.5) * 18.0
        val = np.where(stalk_hi, hi_c[c] + (n2 - 0.5) * 14.0, val)
        val = np.where(eave_shadow | ((~stalk) & (n2 < 0.25)), deep_c[c] + n1 * 10.0, val)
        rgb[:, :, c] = val
    height = np.where(eave_shadow, 0.35 + n2 * 0.25, np.where(stalk_hi, 2.15 + n1 * 0.35, 1.45 + n2 * 0.40))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.35)


def _sculpt_gold_hoard(out_path: Path) -> None:
    """Overlapping stamped Flemish gold coins & bullion gleam with deep rim occlusion."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4201)
    n2 = _hash_noise(s, s, 4202)
    row = yy // 8
    cy = (yy % 8).astype(np.float32) - 3.5
    cx = ((xx + (row % 2) * 4) % 8).astype(np.float32) - 3.5
    dist = np.sqrt(cx * cx + cy * cy)
    coin_edge = (dist >= 2.7) & (dist <= 3.7)
    coin_face = dist < 2.7
    rim_glint = (dist >= 1.8) & (dist < 2.7) & ((cx + cy) < 0.0)
    deep_c = np.array([128.0, 82.0, 18.0], dtype=np.float32)
    mid_c = np.array([218.0, 162.0, 42.0], dtype=np.float32)
    hi_c = np.array([252.0, 224.0, 108.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = deep_c[c] + n1 * 18.0
        val = np.where(coin_face, mid_c[c] + (n2 - 0.5) * 22.0, val)
        val = np.where(rim_glint, hi_c[c] + (n1 - 0.5) * 12.0, val)
        val = np.where(coin_edge, deep_c[c] + 10.0, val)
        rgb[:, :, c] = val
    height = np.where(coin_edge, 0.35 + n1 * 0.20, np.where(rim_glint, 2.35 + n2 * 0.25, 1.75 + n1 * 0.35))
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.45)


def _sculpt_burlap_weave(out_path: Path) -> None:
    """Coarse medieval Flemish hemp burlap sack weave with natural warp/weft relief."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4301)
    n2 = _hash_noise(s, s, 4302)
    warp = (xx % 4 == 0) | (xx % 4 == 1)
    weft = (yy % 4 == 0) | (yy % 4 == 1)
    cross = ((xx // 4 + yy // 4) % 2 == 0)
    ridge = np.where(cross, warp, weft)
    deep_c = np.array([118.0, 92.0, 58.0], dtype=np.float32)
    mid_c = np.array([166.0, 134.0, 86.0], dtype=np.float32)
    hi_c = np.array([198.0, 166.0, 112.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = np.where(ridge, mid_c[c] + (n1 - 0.5) * 16.0, deep_c[c] + (n2 - 0.5) * 14.0)
        val = np.where(ridge & (n2 > 0.72), hi_c[c], val)
        rgb[:, :, c] = val
    height = np.where(ridge, 1.95 + n1 * 0.35, 0.75 + n2 * 0.30)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=5, normal_strength=1.30)


def _sculpt_tilled_soil(out_path: Path) -> None:
    """Parallel plowed Flemish peat soil furrow ridges with damp dark troughs."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4401)
    n2 = _hash_noise(s, s, 4402)
    wave = np.sin((yy.astype(np.float32) + np.sin(xx * (2.0 * np.pi / 32.0)) * 0.8) * (2.0 * np.pi / 8.0))
    clod = n1 * 0.45 + n2 * 0.55
    deep_c = np.array([34.0, 24.0, 18.0], dtype=np.float32)
    mid_c = np.array([66.0, 44.0, 30.0], dtype=np.float32)
    hi_c = np.array([96.0, 66.0, 44.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = mid_c[c] + wave * 18.0 + (clod - 0.5) * 16.0
        val = np.where(wave < -0.45, deep_c[c] + clod * 10.0, val)
        val = np.where((wave > 0.55) & (n2 > 0.45), hi_c[c] + (n1 - 0.5) * 10.0, val)
        rgb[:, :, c] = val
    height = 1.45 + wave * 0.85 + clod * 0.35
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.50)


def _sculpt_charred_soil(out_path: Path) -> None:
    """Dragon-scorched potash & charcoal furrow ridges with scattered warm ember ash."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4501)
    n2 = _hash_noise(s, s, 4502)
    wave = np.sin((yy.astype(np.float32) + np.sin(xx * (2.0 * np.pi / 32.0)) * 0.8) * (2.0 * np.pi / 8.0))
    ember = (n1 > 0.965) & (n2 > 0.55)
    ash = (wave > 0.4) & (n2 > 0.78)
    deep_c = np.array([20.0, 18.0, 22.0], dtype=np.float32)
    mid_c = np.array([40.0, 36.0, 40.0], dtype=np.float32)
    ash_c = np.array([82.0, 76.0, 74.0], dtype=np.float32)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = np.where(wave < -0.35, deep_c[c] + n1 * 8.0, mid_c[c] + (n2 - 0.5) * 12.0)
        val = np.where(ash, ash_c[c], val)
        rgb[:, :, c] = val
    rgb[ember] = np.array([232.0, 132.0, 38.0], dtype=np.float32)
    height = 1.35 + wave * 0.80 + n1 * 0.35
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.45)


def _sculpt_cliff_earth_fluted(out_path: Path) -> None:
    """Octopath-style vertical fluted dark umber earth & stratified weathered stone cliff face."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4601)
    n2 = _hash_noise(s, s, 4602)

    # Periodic vertical flutes (8 columns across 64px) with gentle organic Y-warp
    warp = (
        np.sin(yy * (2.0 * np.pi / 64.0) * 2.0) * 0.95
        + np.cos(yy * (2.0 * np.pi / 32.0) + xx * (2.0 * np.pi / 32.0)) * 0.55
    )
    flute_u = (xx.astype(np.float32) + warp) % 8.0
    flute_id = (np.floor((xx.astype(np.float32) + warp) / 8.0).astype(np.int32)) % 8

    # Deep vertical crevices + subtle secondary striations
    crevice_v = (flute_u < 1.35) | (flute_u > 7.15)
    sub_crack = (flute_u > 3.7) & (flute_u < 4.35) & (n2 > 0.36)
    flute_dome = np.sin(np.clip((flute_u - 1.0) / 6.2, 0.0, 1.0) * np.pi)

    # Horizontal sedimentary strata bands (periodic in 64px)
    strata_warp = np.sin(xx * (2.0 * np.pi / 64.0) * 2.0) * 1.0
    sy = (yy.astype(np.float32) + strata_warp) % 16.0
    strata_crack = (sy < 1.25) & (n1 > 0.22)
    strata_ledge = (sy >= 1.25) & (sy < 4.4)
    deep_band = ((yy + strata_warp.astype(np.int32)) % 32 >= 18) & ((yy + strata_warp.astype(np.int32)) % 32 <= 23)

    # Palette: iconic dark umber crevices, warm earth ridges, weathered ochre-stone strata
    crevice_c = np.array([32.0, 22.0, 18.0], dtype=np.float32)
    dark_earth = np.array([66.0, 46.0, 32.0], dtype=np.float32)
    mid_earth = np.array([102.0, 72.0, 48.0], dtype=np.float32)
    stone_band = np.array([134.0, 104.0, 74.0], dtype=np.float32)
    moss_speck = np.array([48.0, 74.0, 36.0], dtype=np.float32)

    col_var = ((flute_id * 5) % 7 - 3.0) * 3.8
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = dark_earth[c] + (mid_earth[c] - dark_earth[c]) * flute_dome + col_var + (n1 - 0.5) * 14.0
        val = np.where(deep_band, val * 0.84, val)
        val = np.where(strata_ledge, val * 0.45 + stone_band[c] * 0.55 + (n2 - 0.5) * 10.0, val)
        val = np.where(sub_crack, dark_earth[c] * 0.72 + n2 * 8.0, val)
        val = np.where(crevice_v | strata_crack, crevice_c[c] + n2 * 8.0, val)
        rgb[:, :, c] = val

    moss_mask = strata_ledge & (~crevice_v) & (n2 > 0.84)
    rgb[moss_mask] = moss_speck

    height = 0.9 + flute_dome * 1.55 + np.where(strata_ledge, 0.45, 0.0) + n1 * 0.25
    height = np.where(sub_crack, 0.55, height)
    height = np.where(crevice_v | strata_crack, 0.15 + n2 * 0.10, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.60)


def _sculpt_cliff_rock_strata(out_path: Path) -> None:
    """Layered mossy grey-brown gorge limestone & slate rock strata for gorges & coastal bluffs."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4701)
    n2 = _hash_noise(s, s, 4702)

    # Organic periodic wave along X so horizontal rock strata look fractured
    wave_y = np.round(np.sin(xx * (2.0 * np.pi / 64.0) * 2.0) * 1.2 + np.cos(xx * (2.0 * np.pi / 32.0)) * 0.6).astype(np.int32)
    wy = (yy + wave_y) % 64

    # 7 variable-thickness strata summing to 64px: [8, 10, 6, 8, 12, 8, 12]
    edges = [0, 8, 18, 24, 32, 44, 52, 64]
    layer_id = np.zeros((s, s), dtype=np.int32)
    in_layer_y = np.zeros((s, s), dtype=np.int32)
    layer_h = np.ones((s, s), dtype=np.int32)
    for idx in range(len(edges) - 1):
        y0, y1 = edges[idx], edges[idx + 1]
        m = (wy >= y0) & (wy < y1)
        layer_id[m] = idx
        in_layer_y[m] = wy[m] - y0
        layer_h[m] = y1 - y0

    # Staggered vertical fracture joints per stratum
    shift_x = ((layer_id * 11) % 32)
    slab_w = 16
    bx = (xx + shift_x) % slab_w
    slab_id = (layer_id * 7 + ((xx + shift_x) // slab_w) * 13) % 9

    h_seam = (in_layer_y == 0)
    v_seam = (bx == 0) & ((slab_id % 3 != 0) | (in_layer_y > 1))
    seam = h_seam | v_seam
    top_lip = (in_layer_y == 1) & (~v_seam)
    bot_shadow = (in_layer_y == layer_h - 1) & (~v_seam)

    crevice_c = np.array([30.0, 32.0, 36.0], dtype=np.float32)
    slate_dark = np.array([66.0, 66.0, 64.0], dtype=np.float32)
    lime_mid = np.array([102.0, 96.0, 86.0], dtype=np.float32)
    lime_hi = np.array([138.0, 130.0, 114.0], dtype=np.float32)
    moss_c = np.array([46.0, 78.0, 40.0], dtype=np.float32)

    slab_tint = (slab_id.astype(np.float32) - 4.0) * 4.2
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = lime_mid[c] + slab_tint + (n1 - 0.5) * 15.0
        val = np.where((layer_id % 2) == 0, val * 0.88 + slate_dark[c] * 0.12, val)
        val = np.where(top_lip, lime_hi[c] + (n2 - 0.5) * 10.0, val)
        val = np.where(bot_shadow, slate_dark[c] + n1 * 10.0, val)
        val = np.where(seam, crevice_c[c] + n2 * 8.0, val)
        rgb[:, :, c] = val

    # Mossy ledges clinging to upper strata seams
    moss_mask = ((in_layer_y <= 2) & (n2 > 0.68)) | (h_seam & (n1 > 0.62))
    for c in range(3):
        rgb[:, :, c] = np.where(moss_mask, moss_c[c] + (n1 - 0.5) * 14.0, rgb[:, :, c])

    slab_elev = 1.45 + ((slab_id % 4).astype(np.float32)) * 0.28
    height = slab_elev + n1 * 0.35
    height = np.where(top_lip, slab_elev + 0.55, height)
    height = np.where(bot_shadow, slab_elev - 0.35, height)
    height = np.where(seam, 0.18 + n2 * 0.10, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.55)


def _sculpt_turf_overhang(out_path: Path) -> None:
    """Rich deep lush mossy-emerald turf cap with warm sunlit grass blades (zero row banding)."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4801)
    n2 = _hash_noise(s, s, 4802)
    n3 = _hash_noise(s, s, 4803)

    # Organic undulating mossy patches (wrap-seamless in 64x64)
    swell = (
        0.5
        + 0.24 * np.sin(xx * (2.0 * np.pi / 32.0) + yy * (2.0 * np.pi / 64.0))
        + 0.20 * np.cos(yy * (2.0 * np.pi / 32.0) - xx * (2.0 * np.pi / 32.0))
        + 0.12 * np.sin((xx + yy) * (2.0 * np.pi / 16.0))
    )
    # Organic diagonal/scattered pixel grass-blade tufts without horizontal row seams
    tuft_center = ((xx * 5 + yy * 7) % 13 == 0) & (n2 > 0.35)
    tuft_above = np.roll(tuft_center, -1, axis=0)
    tuft_above2 = np.roll(tuft_center, -2, axis=0)
    tuft_below = np.roll(tuft_center, 1, axis=0)

    blade_stroke = tuft_center | tuft_above | (((xx * 3 + yy * 11) % 17 == 0) & (n1 > 0.42))
    tip_bright = tuft_above2 & (n3 > 0.30)
    tuft_shadow = tuft_below & (~blade_stroke) & (n1 < 0.72)
    clover_dot = (n2 > 0.955) & (~tuft_shadow)

    deep_moss = np.array([22.0, 48.0, 26.0], dtype=np.float32)
    mid_emerald = np.array([38.0, 80.0, 34.0], dtype=np.float32)
    sun_blade = np.array([74.0, 120.0, 44.0], dtype=np.float32)
    gold_tip = np.array([112.0, 152.0, 56.0], dtype=np.float32)

    mix_t = np.clip(swell * 0.58 + n1 * 0.42, 0.0, 1.0)
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = deep_moss[c] * (1.0 - mix_t) + mid_emerald[c] * mix_t + (n3 - 0.5) * 10.0
        val = np.where(blade_stroke, sun_blade[c] + (n1 - 0.5) * 14.0, val)
        val = np.where(tip_bright, gold_tip[c] + (n2 - 0.5) * 12.0, val)
        val = np.where(tuft_shadow, deep_moss[c] * 0.80 + n1 * 8.0, val)
        rgb[:, :, c] = val

    rgb[clover_dot] = np.array([134.0, 166.0, 74.0], dtype=np.float32)

    height = 1.05 + mix_t * 0.75 + np.where(blade_stroke, 0.60, 0.0) + np.where(tip_bright, 0.35, 0.0)
    height = np.where(tuft_shadow, 0.50 + n1 * 0.15, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.10)


def _sculpt_stone_stairs(out_path: Path) -> None:
    """Beveled medieval stone staircase treads with dark mortar lines & mossy corners."""
    s = 64
    yy, xx = np.mgrid[0:s, 0:s]
    n1 = _hash_noise(s, s, 4901)
    n2 = _hash_noise(s, s, 4902)

    step_h = 16
    step_idx = yy // step_h
    ry = yy % step_h
    shift = (step_idx % 2) * 16
    block_w = 32
    bx = (xx + shift) % block_w
    block_id = (step_idx * 5 + ((xx + shift) // block_w) * 11) % 7

    riser_dark = (ry == 0) | (ry == 15)
    lip_bevel = (ry == 1) | (ry == 2)
    rear_groove = (ry == 13) | (ry == 14)
    v_mortar = (bx == 0) | (bx == block_w - 1)
    corner_moss = ((ry <= 2) | (ry >= 13)) & ((bx <= 3) | (bx >= block_w - 4)) & (n2 > 0.46)

    mortar_c = np.array([34.0, 34.0, 38.0], dtype=np.float32)
    tread_mid = np.array([104.0, 100.0, 94.0], dtype=np.float32)
    lip_hi = np.array([148.0, 142.0, 128.0], dtype=np.float32)
    rear_c = np.array([62.0, 60.0, 58.0], dtype=np.float32)
    moss_c = np.array([50.0, 84.0, 42.0], dtype=np.float32)

    b_tint = (block_id.astype(np.float32) - 3.0) * 4.5
    rgb = np.zeros((s, s, 3), dtype=np.float32)
    for c in range(3):
        val = tread_mid[c] + b_tint + (n1 - 0.5) * 14.0
        val = np.where(lip_bevel, lip_hi[c] + b_tint * 0.5 + (n2 - 0.5) * 10.0, val)
        val = np.where(rear_groove, rear_c[c] + (n1 - 0.5) * 8.0, val)
        val = np.where(v_mortar | riser_dark, mortar_c[c] + n2 * 6.0, val)
        rgb[:, :, c] = val

    for c in range(3):
        rgb[:, :, c] = np.where(corner_moss, moss_c[c] + (n1 - 0.5) * 14.0, rgb[:, :, c])

    height = 2.0 + n1 * 0.30
    height = np.where(lip_bevel, 2.85 + n2 * 0.20, height)
    height = np.where(rear_groove, 0.95 + n1 * 0.15, height)
    height = np.where(v_mortar, 0.40, height)
    height = np.where(riser_dark, 0.15, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=6, normal_strength=1.50)


def _add_pixel_outline(tile: np.ndarray, outline_rgb: tuple[int, int, int], wrap_x: bool = False) -> None:
    """Adds a crisp 1px dark pixel-art outline around opaque alpha regions."""
    h, w, _ = tile.shape
    opaque = tile[:, :, 3] > 128
    if wrap_x:
        pad = np.pad(opaque, ((1, 1), (0, 0)), mode="constant", constant_values=False)
        pad = np.pad(pad, ((0, 0), (1, 1)), mode="wrap")
    else:
        pad = np.pad(opaque, 1, mode="constant", constant_values=False)
    dilated = (
        pad[1:-1, 1:-1]
        | pad[:-2, 1:-1]
        | pad[2:, 1:-1]
        | pad[1:-1, :-2]
        | pad[1:-1, 2:]
    )
    ring = dilated & (~opaque)
    tile[ring, 0] = outline_rgb[0]
    tile[ring, 1] = outline_rgb[1]
    tile[ring, 2] = outline_rgb[2]
    tile[ring, 3] = 255


def _draw_grass_blade(
    tile: np.ndarray,
    x0: float,
    y0: float,
    length: float,
    bend: float,
    base_half_w: float,
    c_base: tuple[int, int, int],
    c_mid: tuple[int, int, int],
    c_tip: tuple[int, int, int],
) -> None:
    h, w, _ = tile.shape
    steps = max(8, int(length * 2.0))
    for i in range(steps + 1):
        t = i / float(steps)
        px = x0 + bend * (t * t)
        py = y0 - length * t
        hw = max(0.45, base_half_w * (1.0 - t * 0.85))
        if t < 0.35:
            col = c_base
        elif t < 0.78:
            col = c_mid
        else:
            col = c_tip
        iy = int(round(py))
        if 1 <= iy < h:
            ix0 = max(1, int(round(px - hw)))
            ix1 = min(w - 2, int(round(px + hw)))
            tile[iy, ix0 : ix1 + 1, :3] = col
            tile[iy, ix0 : ix1 + 1, 3] = 255


def _draw_leaf_puff(
    tile: np.ndarray,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    c_dark: tuple[int, int, int],
    c_mid: tuple[int, int, int],
    c_hi: tuple[int, int, int],
    rng: np.random.Generator,
) -> None:
    h, w, _ = tile.shape
    y0 = max(1, int(cy - ry - 2))
    y1 = min(h - 2, int(cy + ry + 2))
    x0 = max(1, int(cx - rx - 2))
    x1 = min(w - 2, int(cx + rx + 2))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dx = (x - cx) / max(1.0, rx)
            dy = (y - cy) / max(1.0, ry)
            d = dx * dx + dy * dy
            jitter = (rng.random() - 0.5) * 0.22
            if d + jitter <= 1.0:
                shade = -dx * 0.35 - dy * 0.75 + (rng.random() - 0.5) * 0.25
                if shade > 0.32:
                    col = c_hi
                elif shade > -0.22:
                    col = c_mid
                else:
                    col = c_dark
                tile[y, x, :3] = col
                tile[y, x, 3] = 255


def _sculpt_foliage_cards_atlas(out_path: Path) -> None:
    """256x128 RGBA alpha-cutout pixel-art foliage sprite atlas (4 cols x 2 rows of 64x64 tiles)."""
    atlas = np.zeros((128, 256, 4), dtype=np.uint8)
    rng = np.random.default_rng(5050)
    outline_dark = (18, 28, 18)

    # Palette ramps
    g_shadow = (22, 48, 26)
    g_dark = (32, 68, 32)
    g_mid = (54, 104, 42)
    g_hi = (92, 146, 54)
    g_sun = (132, 178, 68)

    p_shadow = (16, 36, 28)
    p_dark = (26, 58, 42)
    p_mid = (42, 88, 56)
    p_hi = (76, 128, 74)

    # --- (col=0, row=0): Tall lush emerald/olive grass blade tuft ---
    t00 = np.zeros((64, 64, 4), dtype=np.uint8)
    # Back shadow blades
    for bx, blen, bend in [
        (16, 34, -10), (22, 42, -7), (28, 46, -3), (34, 48, 2), (40, 43, 7), (47, 35, 11),
        (12, 26, -12), (51, 27, 12),
    ]:
        _draw_grass_blade(t00, bx, 62, blen, bend, 2.2, g_shadow, g_dark, g_mid)
    # Mid & sunlit foreground blades
    for bx, blen, bend in [
        (19, 32, -9), (25, 40, -5), (31, 45, -1), (36, 44, 4), (43, 36, 9),
        (29, 34, 3), (38, 30, -4), (15, 24, -10), (48, 25, 9),
    ]:
        _draw_grass_blade(t00, bx, 62, blen, bend, 1.8, g_dark, g_mid, g_sun)
    _add_pixel_outline(t00, outline_dark)
    atlas[0:64, 0:64] = t00

    # --- (col=1, row=0): Wildflower clump (rich green blades + white, gold & pale-lavender blossoms) ---
    t10 = np.zeros((64, 64, 4), dtype=np.uint8)
    for bx, blen, bend in [
        (16, 28, -9), (22, 34, -5), (29, 36, -2), (35, 38, 2), (42, 33, 6), (48, 27, 9),
        (26, 28, 3), (39, 26, -3),
    ]:
        _draw_grass_blade(t10, bx, 62, blen, bend, 1.8, g_shadow, g_dark, g_mid)
    # Slender flower stems + blossoms
    blossoms = [
        (18, 26, (242, 238, 224), (228, 178, 54)),   # white daisy, gold center
        (28, 18, (244, 202, 68), (168, 96, 28)),     # gold buttercup
        (37, 21, (206, 186, 238), (242, 214, 96)),   # pale lavender
        (46, 27, (242, 238, 224), (228, 178, 54)),   # white daisy
        (23, 33, (206, 186, 238), (242, 214, 96)),   # lavender lower
        (41, 34, (244, 202, 68), (168, 96, 28)),     # gold lower
        (33, 29, (246, 244, 234), (228, 178, 54)),   # center white
    ]
    for fx, fy, petal_c, center_c in blossoms:
        stem_x0 = 32 + (fx - 32) * 0.45
        _draw_grass_blade(t10, stem_x0, 61, 61 - fy, fx - stem_x0, 0.9, g_dark, g_mid, g_hi)
    for fx, fy, petal_c, center_c in blossoms:
        for dx, dy in [(-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, -1), (-1, 1), (1, 1), (-1, 0), (1, 0), (0, -1), (0, 1)]:
            px, py = fx + dx, fy + dy
            if 2 <= px < 62 and 2 <= py < 62:
                t10[py, px, :3] = petal_c
                t10[py, px, 3] = 255
        t10[fy, fx, :3] = center_c
        t10[fy, fx, 3] = 255
    _add_pixel_outline(t10, outline_dark)
    atlas[0:64, 64:128] = t10

    # --- (col=2, row=0): Deep woodland fern frond cluster ---
    t20 = np.zeros((64, 64, 4), dtype=np.uint8)
    fronds = [
        (32, 61, -24, -22, False),
        (32, 61, 24, -22, False),
        (32, 61, -18, -36, True),
        (32, 61, 18, -36, True),
        (32, 61, -3, -44, True),
        (32, 61, 6, -40, True),
    ]
    for x0, y0, dx_end, dy_end, bright in fronds:
        steps = 22
        for i in range(steps + 1):
            t = i / float(steps)
            # Arching curve
            fx = x0 + dx_end * t
            fy = y0 + dy_end * (t * (1.35 - 0.35 * t))
            ix, iy = int(round(fx)), int(round(fy))
            stem_c = g_dark if t < 0.5 else g_mid
            if 2 <= ix < 62 and 2 <= iy < 62:
                t20[iy, ix, :3] = stem_c
                t20[iy, ix, 3] = 255
            # Feathered pinnae leaflets along the frond
            if 2 <= i <= steps - 1 and i % 2 == 0:
                span = int(round(6.5 * np.sin(t * np.pi) + 1.5))
                # Perpendicular direction
                tx = dx_end
                ty = dy_end * (1.35 - 0.7 * t)
                mag = max(1e-4, float(np.hypot(tx, ty)))
                nx, ny = -ty / mag, tx / mag
                leaf_c = g_hi if (bright and t > 0.48) else (g_mid if t > 0.25 else g_dark)
                if bright and t > 0.75:
                    leaf_c = g_sun
                for side in (-1, 1):
                    for k in range(1, span + 1):
                        lx = int(round(fx + nx * side * k))
                        ly = int(round(fy + ny * side * k - k * 0.25))
                        if 2 <= lx < 62 and 2 <= ly < 62:
                            t20[ly, lx, :3] = leaf_c if k > 1 else g_dark
                            t20[ly, lx, 3] = 255
    _add_pixel_outline(t20, outline_dark)
    atlas[0:64, 128:192] = t20

    # --- (col=3, row=0): Plump rounded leafy hedgerow bush ---
    t30 = np.zeros((64, 64, 4), dtype=np.uint8)
    # Dark grounded base puffs
    for cx, cy, rx, ry in [
        (22, 50, 14, 11), (42, 50, 14, 11), (32, 52, 16, 10),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_shadow, g_dark, g_mid, rng)
    # Mid-canopy lush puffs
    for cx, cy, rx, ry in [
        (17, 40, 12, 11), (47, 40, 12, 11), (32, 39, 15, 13), (24, 33, 12, 11), (40, 33, 12, 11),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_dark, g_mid, g_hi, rng)
    # Sunlit golden-green crown puffs
    for cx, cy, rx, ry in [
        (26, 25, 10, 8), (38, 26, 10, 8), (32, 21, 9, 7),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_mid, g_hi, g_sun, rng)
    # Tiny warm berry/blossom accents
    for bx, by in [(21, 35), (36, 28), (44, 41), (28, 43), (33, 22)]:
        t30[by, bx, :3] = (232, 198, 92)
        t30[by, bx, 3] = 255
    _add_pixel_outline(t30, outline_dark)
    atlas[0:64, 192:256] = t30

    # --- (col=0, row=1): Rich layered conifer pine bough silhouette card ---
    t01 = np.zeros((64, 64, 4), dtype=np.uint8)
    # 4 tiered overlapping pine boughs from bottom to top with jagged needle scallops
    tiers = [
        (46, 28, 15, p_shadow, p_dark, p_mid),
        (34, 24, 14, p_shadow, p_dark, p_mid),
        (22, 18, 13, p_dark, p_mid, p_hi),
        (11, 11, 11, p_dark, p_mid, p_hi),
    ]
    for cy_top, half_w, tier_h, c0, c1, c2 in tiers:
        for dy in range(tier_h):
            t = dy / max(1.0, float(tier_h - 1))
            y = cy_top + dy
            if y < 2 or y >= 62:
                continue
            cur_w = int(round(half_w * (0.25 + 0.85 * t)))
            for x in range(32 - cur_w, 32 + cur_w + 1):
                if x < 2 or x >= 62:
                    continue
                # Jagged drooping needle fringe along lower edge
                droop = int(3 * abs(np.sin(x * 0.72)))
                if dy >= tier_h - 3 and ((x + dy) % 3 == 0) and dy + droop > tier_h:
                    continue
                if t > 0.72:
                    col = c0
                elif t > 0.35:
                    col = c1 if ((x + y) % 3 != 0) else c2
                else:
                    col = c2 if (x < 36) else c1
                t01[y, x, :3] = col
                t01[y, x, 3] = 255
    # Pointed pine spire tip
    for y in range(4, 12):
        hw = max(0, (y - 4) // 2)
        t01[y, 32 - hw : 32 + hw + 1, :3] = p_hi
        t01[y, 32 - hw : 32 + hw + 1, 3] = 255
    _add_pixel_outline(t01, (14, 24, 20))
    atlas[64:128, 0:64] = t01

    # --- (col=1, row=1): Lush broadleaf oak foliage cluster card ---
    t11 = np.zeros((64, 64, 4), dtype=np.uint8)
    # Deep olive underside lobes
    for cx, cy, rx, ry in [
        (20, 44, 14, 12), (44, 44, 14, 12), (32, 47, 16, 12),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_shadow, g_dark, g_mid, rng)
    # Broad billowing oak mid-lobes
    for cx, cy, rx, ry in [
        (14, 32, 11, 11), (50, 32, 11, 11), (26, 33, 14, 12), (39, 34, 14, 12), (32, 26, 14, 12),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_dark, g_mid, g_hi, rng)
    # Sunlit golden-green leaf crown
    for cx, cy, rx, ry in [
        (22, 20, 10, 9), (38, 19, 10, 9), (30, 14, 10, 8), (45, 24, 8, 7), (17, 25, 8, 7),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_mid, g_hi, g_sun, rng)
    _add_pixel_outline(t11, outline_dark)
    atlas[64:128, 64:128] = t11

    # --- (col=2, row=1): Hanging scalloped mossy grass cliff-lip fringe (horizontally tileable!) ---
    t21 = np.zeros((64, 64, 4), dtype=np.uint8)
    # Top 20px solid lush turf hanging down in organic scalloped grass blades over alpha
    for x in range(64):
        # Periodic scalloped fringe depth (28..52px) wrapping seamlessly across x=0..63
        wave1 = np.sin(x * (2.0 * np.pi / 64.0) * 4.0) * 6.5
        wave2 = np.cos(x * (2.0 * np.pi / 64.0) * 9.0 + 0.7) * 3.8
        blade_jag = ((x * 5) % 7) * 1.4
        hang_y = int(round(32.0 + wave1 + wave2 + blade_jag))
        hang_y = max(23, min(56, hang_y))
        for y in range(0, hang_y):
            if y < 6:
                col = g_sun if ((x + y) % 3 == 0) else g_hi
            elif y < 16:
                col = g_hi if ((x * 2 + y) % 4 == 0) else g_mid
            elif y < 22:
                col = g_mid if ((x + y) % 2 == 0) else g_dark
            else:
                # Hanging blade shading: darker in upper recess, sunlit tips on longer blades
                dist_tip = hang_y - 1 - y
                if dist_tip <= 2:
                    col = g_hi if (x % 3 != 0) else g_mid
                elif dist_tip <= 6:
                    col = g_mid if ((x + y) % 2 == 0) else g_dark
                else:
                    col = g_dark if ((x + y) % 3 != 0) else g_shadow
            t21[y, x, :3] = col
            t21[y, x, 3] = 255
    _add_pixel_outline(t21, outline_dark, wrap_x=True)
    # Keep top edge crisp green (remove outline along y=0 if any, since top is solid turf)
    t21[0, :, :3] = g_hi
    t21[0, :, 3] = 255
    atlas[64:128, 128:192] = t21

    # --- (col=3, row=1): Tall wild riverbank reeds / meadow tuft ---
    t31 = np.zeros((64, 64, 4), dtype=np.uint8)
    reed_dark = (34, 64, 34)
    reed_mid = (62, 102, 46)
    reed_hi = (118, 148, 62)
    cattail_dark = (72, 42, 24)
    cattail_mid = (112, 66, 36)
    cattail_hi = (146, 94, 52)
    # Tall slender sedge & reed blades
    for bx, blen, bend in [
        (14, 42, -9), (20, 50, -6), (25, 55, -2), (31, 57, 1), (37, 54, 4),
        (43, 49, 7), (49, 41, 10), (28, 44, -4), (35, 46, 5), (18, 32, -8), (46, 33, 8),
    ]:
        _draw_grass_blade(t31, bx, 62, blen, bend, 1.4, reed_dark, reed_mid, reed_hi)
    # 3 cattail heads perched on tall stalks
    for cx, cy in [(22, 16), (33, 12), (43, 18)]:
        for dy in range(-5, 6):
            for dx in range(-1, 2):
                px, py = cx + dx, cy + dy
                if 2 <= px < 62 and 2 <= py < 62:
                    if dx == -1 and dy < 2:
                        col = cattail_hi
                    elif dx == 1 or dy > 3:
                        col = cattail_dark
                    else:
                        col = cattail_mid
                    t31[py, px, :3] = col
                    t31[py, px, 3] = 255
        # Tiny top spike
        if cy - 7 >= 2:
            t31[cy - 7 : cy - 5, cx, :3] = cattail_hi
            t31[cy - 7 : cy - 5, cx, 3] = 255
    _add_pixel_outline(t31, outline_dark)
    atlas[64:128, 192:256] = t31

    Image.fromarray(atlas, "RGBA").save(out_path)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Deterministic HD-2D Surface Texture & Sprite Normal-Map Baker"
    )
    parser.add_argument(
        "--incremental",
        action="store_true",
        help="Skip textures/normals whose outputs are newer than their inputs",
    )
    parser.add_argument(
        "--textures-only",
        action="store_true",
        help="Only bake surface textures in assets/hd2d/textures/",
    )
    parser.add_argument(
        "--normals-only",
        action="store_true",
        help="Only bake sprite normal maps in assets/hd2d/normals/",
    )
    parser.add_argument(
        "--filter",
        default="",
        help="Comma-separated substring filter on output filename",
    )
    args = parser.parse_args()
    filters = [f.strip().lower() for f in args.filter.split(",") if f.strip()]
    script_mtime = Path(__file__).stat().st_mtime

    def _matches(name: str) -> bool:
        if not filters:
            return True
        low = name.lower()
        return any(f in low for f in filters)

    TEX_OUT_DIR.mkdir(parents=True, exist_ok=True)
    NORM_OUT_DIR.mkdir(parents=True, exist_ok=True)

    tex_specs = [
        ("tex_fen_moss.png", lambda p: _sculpt_fen_moss(p)),
        ("tex_fen_peat.png", lambda p: _sculpt_fen_peat(p)),
        ("tex_fen_dirt.png", lambda p: _sculpt_fen_dirt(p)),
        ("tex_flemish_cobble.png", lambda p: _sculpt_flemish_cobble(p)),
        ("tex_oak_planks.png", lambda p: _sculpt_oak_planks(p, dark=False)),
        ("tex_dark_timber.png", lambda p: _sculpt_oak_planks(p, dark=True)),
        ("tex_weir_stone.png", lambda p: _sculpt_weir_stone(p)),
        ("tex_plaster_timber.png", lambda p: _sculpt_plaster_timber(p)),
        ("tex_clay_roof.png", lambda p: _sculpt_clay_roof(p)),
        ("tex_slate_roof.png", lambda p: _sculpt_slate_roof(p)),
        ("tex_flemish_brick.png", lambda p: _sculpt_flemish_brick(p)),
        ("tex_harbor_cobble.png", lambda p: _sculpt_harbor_cobble(p)),
        ("tex_sail_canvas.png", lambda p: _sculpt_sail_canvas(p)),
        ("tex_louvain_speklagen.png", lambda p: _sculpt_louvain_speklagen(p)),
        ("tex_gothic_tracery.png", lambda p: _sculpt_gothic_tracery(p)),
        ("tex_shrine_basalt.png", lambda p: _sculpt_shrine_basalt(p)),
        ("tex_pine_needles.png", lambda p: _sculpt_pine_needles(p)),
        ("tex_tree_bark.png", lambda p: _sculpt_tree_bark(p)),
        ("tex_conifer_boughs.png", lambda p: _sculpt_conifer_boughs(p)),
        ("tex_leaf_canopy.png", lambda p: _sculpt_leaf_canopy(p)),
        ("tex_straw_thatch.png", lambda p: _sculpt_straw_thatch(p)),
        ("tex_gold_hoard.png", lambda p: _sculpt_gold_hoard(p)),
        ("tex_burlap_weave.png", lambda p: _sculpt_burlap_weave(p)),
        ("tex_tilled_soil.png", lambda p: _sculpt_tilled_soil(p)),
        ("tex_charred_soil.png", lambda p: _sculpt_charred_soil(p)),
        ("tex_horizon_treeline.png", lambda p: _sculpt_horizon_treeline(p)),
        ("tex_cliff_earth_fluted.png", lambda p: _sculpt_cliff_earth_fluted(p)),
        ("tex_cliff_rock_strata.png", lambda p: _sculpt_cliff_rock_strata(p)),
        ("tex_turf_overhang.png", lambda p: _sculpt_turf_overhang(p)),
        ("tex_stone_stairs.png", lambda p: _sculpt_stone_stairs(p)),
        ("tex_foliage_cards_atlas.png", lambda p: _sculpt_foliage_cards_atlas(p)),
    ]

    tex_count = 0
    tex_skipped = 0
    if not args.normals_only:
        for fname, fn in tex_specs:
            if not _matches(fname):
                continue
            out_p = TEX_OUT_DIR / fname
            if args.incremental and out_p.exists() and out_p.stat().st_mtime >= script_mtime:
                tex_skipped += 1
                continue
            fn(out_p)
            tex_count += 1

    norm_count = 0
    norm_skipped = 0
    if not args.textures_only:
        for p in sorted(SPRITES_DIR.glob("*.png")):
            name = p.name
            if not (name in SPRITE_EXACT or name.startswith(SPRITE_PREFIXES)):
                continue
            if not _matches(name):
                continue
            out_n = NORM_OUT_DIR / f"{p.stem}_n.png"
            if args.incremental and out_n.exists():
                src_t = max(p.stat().st_mtime, script_mtime)
                if out_n.stat().st_mtime >= src_t:
                    norm_skipped += 1
                    continue
            _bake_sprite_normal(p, out_n)
            norm_count += 1

    if args.incremental or args.textures_only or args.normals_only or filters:
        print(
            f"HD2D_FORGE_DONE textures={tex_count} (skipped={tex_skipped}) "
            f"normals={norm_count} (skipped={norm_skipped})"
        )
    else:
        print(f"HD2D_FORGE_DONE textures={tex_count} normals={norm_count}")


if __name__ == "__main__":
    main()
