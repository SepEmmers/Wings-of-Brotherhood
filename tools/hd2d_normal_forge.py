"""
Deterministic HD-2D Surface Texture & Sprite Normal-Map Baker
==============================================================
Generates tileable 128x128 wrap-seamless pixel-art PBR surface textures (+ wrap-seamless
Sobel normal maps) in `assets/hd2d/textures/` (36 tileable 128x128 surfaces plus
`tex_horizon_treeline.png` 256x80 and `tex_foliage_cards_atlas.png` 256x128) and
height-field tangent normal maps in `assets/hd2d/normals/` for sprites in `assets/sprites/`.
Zero AI image generation: pure deterministic math + periodic value-noise height fields.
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

TEX_SIZE = 128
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


def _tileable_value_noise(s: int, period: int, seed: int) -> np.ndarray:
    """Wrap-seamless smoothstep-interpolated value noise with exact integer period."""
    rng = np.random.default_rng(seed)
    grid = rng.random((period, period), dtype=np.float32)
    coords = np.arange(s, dtype=np.float32) * (float(period) / float(s))
    i0 = np.floor(coords).astype(np.int32) % period
    i1 = (i0 + 1) % period
    f = coords - np.floor(coords)
    u = f * f * (3.0 - 2.0 * f)
    v00 = grid[i0[:, None], i0[None, :]]
    v10 = grid[i0[:, None], i1[None, :]]
    v01 = grid[i1[:, None], i0[None, :]]
    v11 = grid[i1[:, None], i1[None, :]]
    top = v00 * (1.0 - u[None, :]) + v10 * u[None, :]
    bot = v01 * (1.0 - u[None, :]) + v11 * u[None, :]
    return (top * (1.0 - u[:, None]) + bot * u[:, None]).astype(np.float32)


def _tileable_fbm(
    s: int,
    octaves: tuple[tuple[int, float], ...] = ((4, 0.45), (8, 0.30), (16, 0.16), (32, 0.09)),
    seed: int = 1001,
) -> np.ndarray:
    """Multi-octave wrap-seamless periodic fBM in [0, 1]."""
    acc = np.zeros((s, s), dtype=np.float32)
    w_sum = 0.0
    for idx, (period, amp) in enumerate(octaves):
        acc += _tileable_value_noise(s, period, seed + idx * 97) * float(amp)
        w_sum += float(amp)
    return np.clip(acc / max(1e-6, w_sum), 0.0, 1.0)


def _periodic_angles(s: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Returns integer (yy, xx) and exact periodic radian grids (v, u) in [0, 2*pi)."""
    yy, xx = np.mgrid[0:s, 0:s]
    step = (2.0 * np.pi) / float(s)
    return yy, xx, yy.astype(np.float32) * step, xx.astype(np.float32) * step


def _bake_tileable_surface(
    rgb: np.ndarray,
    height: np.ndarray,
    out_path: Path,
    quantize_steps: int = 8,
    normal_strength: float = 1.25,
    shade_strength: float = 0.28,
) -> None:
    """Applies subtle Bayer pixel dithering, AO, and wrap-seamless 3x3 Sobel normal map."""
    h, w, _ = rgb.shape
    pad_z = np.pad(height.astype(np.float32), 1, mode="wrap")
    gx = (
        (pad_z[:-2, 2:] + 2.0 * pad_z[1:-1, 2:] + pad_z[2:, 2:])
        - (pad_z[:-2, :-2] + 2.0 * pad_z[1:-1, :-2] + pad_z[2:, :-2])
    ) * (0.25 * normal_strength)
    gy = (
        (pad_z[2:, :-2] + 2.0 * pad_z[2:, 1:-1] + pad_z[2:, 2:])
        - (pad_z[:-2, :-2] + 2.0 * pad_z[:-2, 1:-1] + pad_z[:-2, 2:])
    ) * (0.25 * normal_strength)
    gz = np.ones_like(gx) * 1.25
    inv_len = 1.0 / np.sqrt(gx * gx + gy * gy + gz * gz + 1e-8)
    nx = -gx * inv_len
    ny = -gy * inv_len
    nz = gz * inv_len

    dot = np.clip(nx * (-0.40) + ny * (-0.64) + nz * 0.65, -0.35, 1.0)
    bayer = np.tile(BAYER_2X2, (h // 2 + 1, w // 2 + 1))[:h, :w]
    lit = np.clip((dot + 0.35) / 1.35, 0.0, 1.0)
    q = np.floor(lit * quantize_steps + (bayer - 0.5) * 0.26) / float(quantize_steps)
    h_min = float(np.min(height))
    h_span = max(1e-4, float(np.max(height)) - h_min)
    h_norm = (height - h_min) / h_span
    height_ao = np.clip(0.84 + 0.18 * h_norm, 0.72, 1.05)
    shade = ((1.0 - shade_strength * 0.65) + shade_strength * q) * height_ao

    out_rgb = np.clip(rgb * shade[:, :, None], 0.0, 255.0).astype(np.uint8)
    Image.fromarray(out_rgb).save(out_path)

    n_rgb = np.zeros((h, w, 3), dtype=np.uint8)
    n_rgb[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgb[:, :, 1] = np.clip((-ny * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    n_rgb[:, :, 2] = np.clip(nz * 255.0, 128, 255).astype(np.uint8)
    Image.fromarray(n_rgb).save(out_path.with_name(f"{out_path.stem}_n.png"))


# ==============================================================================
# 36 Tileable 128x128 Wrap-Seamless HD-2D PBR Surface Generators
# ==============================================================================


def _sculpt_fen_moss(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.17), (32, 0.08)), 2101)
    fine = _tileable_value_noise(s, 32, 2109)
    n_speck = _hash_noise(s, s, 2117)
    tuft = np.clip(fbm * 0.80 + fine * 0.20, 0.0, 1.0)

    deep_fen = np.array([44.0, 72.0, 38.0], dtype=np.float32)
    moss = np.array([70.0, 102.0, 54.0], dtype=np.float32)
    rgb = deep_fen[None, None, :] * (1.0 - tuft[:, :, None]) + moss[None, None, :] * tuft[:, :, None]

    reed_tip = (n_speck > 0.945) & (fbm > 0.52)
    clover = (n_speck > 0.895) & (n_speck <= 0.920) & (fine > 0.55)
    rgb[reed_tip] = np.array([92.0, 120.0, 62.0], dtype=np.float32)
    rgb[clover] = np.array([76.0, 104.0, 64.0], dtype=np.float32)

    height = 1.2 + tuft * 0.55 + np.where(reed_tip, 0.25, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.35, shade_strength=0.14)


def _sculpt_fen_peat(out_path: Path) -> None:
    s = TEX_SIZE
    fbm = _tileable_fbm(s, ((4, 0.44), (8, 0.32), (16, 0.16), (32, 0.08)), 2201)
    fine = _tileable_value_noise(s, 32, 2209)
    n2 = _hash_noise(s, s, 2217)
    mix = np.clip(fbm * 0.78 + fine * 0.22, 0.0, 1.0)

    damp = np.array([46.0, 44.0, 34.0], dtype=np.float32)
    peat = np.array([62.0, 58.0, 46.0], dtype=np.float32)
    rgb = damp[None, None, :] * (1.0 - mix[:, :, None]) + peat[None, None, :] * mix[:, :, None]

    sedge = (n2 > 0.94) & (fbm > 0.48)
    rgb[sedge] = np.array([68.0, 82.0, 50.0], dtype=np.float32)
    height = 1.0 + mix * 0.90 + np.where(sedge, 0.35, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.65, shade_strength=0.16)


def _sculpt_fen_dirt(out_path: Path) -> None:
    s = TEX_SIZE
    _, _, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.48), (8, 0.30), (16, 0.14), (32, 0.08)), 2301)
    n2 = _hash_noise(s, s, 2309)
    rut = 0.5 + 0.5 * np.sin(u * 2.0 + np.cos(v) * 0.4)

    loam = np.array([104.0, 78.0, 54.0], dtype=np.float32)
    dry = np.array([124.0, 96.0, 68.0], dtype=np.float32)
    mix = np.clip(fbm * 0.82 + (1.0 - rut) * 0.18, 0.0, 1.0)
    rgb = loam[None, None, :] * (1.0 - mix[:, :, None]) + dry[None, None, :] * mix[:, :, None]

    pebble = (n2 > 0.965)
    rgb[pebble] = np.array([138.0, 128.0, 112.0], dtype=np.float32)
    height = 1.3 + mix * 0.65 + np.where(pebble, 0.35, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.45, shade_strength=0.14)


def _sculpt_flemish_cobble(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 16
    col_w = 16
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * (col_w // 2) + ((row * 3) % 4) * 2
    col = ((xx + shift) % s) // col_w
    bx = (xx + shift) % col_w
    b_id = (row * 17 + col * 31) % 13

    # Rounded cobble corners via superellipse mask
    cx = (bx.astype(np.float32) + 0.5) / float(col_w) - 0.5
    cy = (ry.astype(np.float32) + 0.5) / float(row_h) - 0.5
    rad = np.power(np.abs(cx * 2.0), 3.0) + np.power(np.abs(cy * 2.0), 3.0)
    mortar = (rad > 0.88) | (ry == 0) | (bx == 0)
    bevel = np.clip((0.88 - rad) * 2.2, 0.0, 1.0)

    fbm = _tileable_fbm(s, ((8, 0.5), (16, 0.3), (32, 0.2)), 2401)
    warm_pick = ((b_id == 2) | (b_id == 7) | (b_id == 11)).astype(np.float32)
    base_cool = np.array([86.0, 92.0, 102.0], dtype=np.float32)
    base_warm = np.array([108.0, 96.0, 84.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 6.0) * 3.6 + (fbm - 0.5) * 18.0
    rgb = (
        base_cool[None, None, :] * (1.0 - warm_pick[:, :, None])
        + base_warm[None, None, :] * warm_pick[:, :, None]
        + tint[:, :, None]
    )

    mortar_col = np.array([34.0, 36.0, 40.0], dtype=np.float32)
    moss_col = np.array([52.0, 74.0, 46.0], dtype=np.float32)
    moss_m = mortar & (fbm > 0.56)
    rgb = np.where(mortar[:, :, None], mortar_col[None, None, :], rgb)
    rgb = np.where(moss_m[:, :, None], moss_col[None, None, :], rgb)

    height = np.where(mortar, 0.25, 1.45 + np.sqrt(bevel) * 1.45 + fbm * 0.25)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.45, shade_strength=0.30)


def _sculpt_oak_planks(out_path: Path, dark: bool = False) -> None:
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    # 6 wrap-seamless horizontal planks summing exactly to 128px (22, 21, 21, 22, 21, 21)
    bounds = [0, 22, 43, 64, 86, 107, 128]
    plank_idx = np.zeros((s, s), dtype=np.int32)
    in_plank_y = np.zeros((s, s), dtype=np.int32)
    plank_h_arr = np.zeros((s, s), dtype=np.int32)
    for pi in range(6):
        y0, y1 = bounds[pi], bounds[pi + 1]
        plank_idx[y0:y1, :] = pi
        in_plank_y[y0:y1, :] = np.arange(y1 - y0)[:, None]
        plank_h_arr[y0:y1, :] = y1 - y0

    joint_offsets = np.array([18, 82, 44, 104, 28, 70], dtype=np.int32)
    jx = (xx - joint_offsets[plank_idx]) % s
    seam_y = (in_plank_y == 0) | (in_plank_y == plank_h_arr - 1)
    seam_x = jx <= 1
    is_seam = seam_y | seam_x

    rng = np.random.default_rng(2509 if dark else 2505)
    plank_tint = rng.uniform(-11.0, 11.0, size=6).astype(np.float32)
    fbm = _tileable_fbm(s, ((4, 0.4), (16, 0.35), (32, 0.25)), 2513 if dark else 2511)
    grain = (
        np.sin(v * 24.0 + np.sin(u * 2.0 + plank_idx * 1.4) * 2.4 + fbm * 4.5) * 0.55
        + np.sin(v * 48.0 + u * 1.0) * 0.25
    )

    base = np.array([74.0, 50.0, 34.0] if dark else [128.0, 90.0, 54.0], dtype=np.float32)
    seam_col = np.array([28.0, 18.0, 12.0] if dark else [50.0, 32.0, 18.0], dtype=np.float32)
    tint_map = plank_tint[plank_idx] + grain * (8.5 if dark else 13.0) + (fbm - 0.5) * 14.0
    rgb = base[None, None, :] + tint_map[:, :, None]

    # Chamfer highlight on upper edge & shadow on lower edge of each plank
    rgb = np.where((in_plank_y == 1)[:, :, None], rgb * 1.08, rgb)
    rgb = np.where((in_plank_y == plank_h_arr - 2)[:, :, None], rgb * 0.86, rgb)
    rgb = np.where(is_seam[:, :, None], seam_col[None, None, :], rgb)

    # Wrought-iron nail studs flanking end joints
    nail_mask = ((jx == 5) | (jx == s - 4)) & ((in_plank_y == 5) | (in_plank_y == plank_h_arr - 6))
    nail_dil = (
        nail_mask
        | np.roll(nail_mask, 1, axis=1)
        | np.roll(nail_mask, 1, axis=0)
    )
    rgb = np.where(nail_dil[:, :, None], np.array([32.0, 24.0, 20.0], dtype=np.float32)[None, None, :], rgb)

    edge_d = np.minimum(in_plank_y, plank_h_arr - 1 - in_plank_y).astype(np.float32)
    height = np.where(is_seam, 0.20, 1.55 + np.minimum(edge_d, 3.0) * 0.25 + grain * 0.22)
    height = np.where(nail_dil, 1.05, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.25, shade_strength=0.26)


def _sculpt_weir_stone(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 16
    col_w = 32
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 16
    col = ((xx + shift) % s) // col_w
    bx = (xx + shift) % col_w
    b_id = (row * 13 + col * 19) % 9

    mortar = (ry == 0) | (ry == row_h - 1) | (bx == 0) | (bx == col_w - 1)
    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 2601)

    cool_flag = ((b_id % 3) == 0).astype(np.float32)
    warm_stone = np.array([112.0, 108.0, 102.0], dtype=np.float32)
    slate_stone = np.array([96.0, 108.0, 122.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 4.0) * 4.0 + (fbm - 0.5) * 16.0
    rgb = (
        warm_stone[None, None, :] * (1.0 - cool_flag[:, :, None])
        + slate_stone[None, None, :] * cool_flag[:, :, None]
        + tint[:, :, None]
    )

    mortar_col = np.array([44.0, 48.0, 48.0], dtype=np.float32)
    moss_col = np.array([58.0, 86.0, 52.0], dtype=np.float32)
    moss = (mortar | (edge_d <= 1.0)) & (fbm > 0.62)
    rgb = np.where(mortar[:, :, None], mortar_col[None, None, :], rgb)
    rgb = np.where(moss[:, :, None], moss_col[None, None, :], rgb)

    height = np.where(mortar, 0.25, 1.5 + np.minimum(edge_d, 3.0) * 0.45 + fbm * 0.35)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.45, shade_strength=0.28)


def _sculpt_plaster_timber(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)), 2701)
    # Two stacked half-timbered limewash panels framed by crisp oak beams
    beam_h = (yy < 6) | (yy >= s - 6) | ((yy >= 60) & (yy < 68))
    beam_v = (xx < 6) | (xx >= s - 6)
    is_beam = beam_h | beam_v
    bevel_edge = (
        ((yy == 6) | (yy == s - 7) | (yy == 59) | (yy == 68) | (xx == 6) | (xx == s - 7))
        & (~is_beam)
    )

    plaster = np.array([196.0, 184.0, 160.0], dtype=np.float32)
    timber = np.array([76.0, 56.0, 38.0], dtype=np.float32)
    grain = np.sin(xx.astype(np.float32) * (2.0 * np.pi / 16.0) + fbm * 2.5) * 6.0
    rgb = plaster[None, None, :] + (fbm - 0.5)[:, :, None] * 16.0
    rgb = np.where(bevel_edge[:, :, None], rgb * 0.84, rgb)
    rgb = np.where(is_beam[:, :, None], timber[None, None, :] + grain[:, :, None], rgb)

    height = np.where(is_beam, 2.35 + fbm * 0.20, 1.45 + fbm * 0.22)
    height = np.where(bevel_edge, 1.15, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.10, shade_strength=0.20)


def _sculpt_clay_roof(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    col_w = 16
    row_h = 32
    col = xx // col_w
    row = yy // row_h
    cx = xx % col_w
    ry = yy % row_h

    # Curved barrel pantile profile across each 16px column
    phase = (cx.astype(np.float32) + 0.5) / float(col_w)
    arch = np.sin(phase * np.pi)
    t_id = (row * 11 + col * 7) % 7
    fbm = _tileable_fbm(s, ((8, 0.5), (16, 0.3), (32, 0.2)), 2801)

    overlap_lip = ry >= (row_h - 3)
    valley = (cx == 0) | (cx == col_w - 1)
    base = np.array([162.0, 84.0, 60.0], dtype=np.float32)
    tint = (t_id.astype(np.float32) - 3.0) * 5.2 + (fbm - 0.5) * 14.0
    rgb = base[None, None, :] * (0.72 + 0.42 * arch[:, :, None]) + tint[:, :, None]
    rgb = np.where(valley[:, :, None], rgb * 0.56, rgb)
    rgb = np.where(overlap_lip[:, :, None], rgb * 0.62, rgb)

    # Gradual overlap height ramp per course
    course_ramp = (ry.astype(np.float32) / float(row_h)) * 0.65
    height = 0.85 + arch * 1.45 + course_ramp
    height = np.where(valley, 0.35, height)
    height = np.where(overlap_lip, 0.30, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.55, shade_strength=0.28)


def _sculpt_slate_roof(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 16
    col_w = 16
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * (col_w // 2)
    col = ((xx + shift) % s) // col_w
    cx = (xx + shift) % col_w
    t_id = (row * 13 + col * 23) % 11
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 2901)

    # Gently rounded slate bottom corners
    corner_cut = (ry >= row_h - 2) & ((cx <= 1) | (cx >= col_w - 2))
    seam_v = (cx == 0) | corner_cut
    seam_h = ry == row_h - 1
    lip_hi = ry == row_h - 2

    base = np.array([78.0, 86.0, 102.0], dtype=np.float32)
    tint = (t_id.astype(np.float32) - 5.0) * 3.4 + (fbm - 0.5) * 14.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(lip_hi[:, :, None], rgb * 1.12, rgb)
    rgb = np.where((seam_v | seam_h)[:, :, None], np.array([34.0, 40.0, 50.0], dtype=np.float32)[None, None, :], rgb)

    height = 1.2 + (ry.astype(np.float32) / float(row_h)) * 0.95 + fbm * 0.20
    height = np.where(seam_v, 0.45, height)
    height = np.where(seam_h, 0.22, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.26)


def _sculpt_flemish_brick(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    # 16 courses of 8px each; authentic alternating Flemish bond (12px header + 20px stretcher = 32px period)
    row_h = 8
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 16
    x_mod = (xx + shift) % 32
    pair_idx = ((xx + shift) % s) // 32
    is_header = x_mod < 12
    bx = np.where(is_header, x_mod, x_mod - 12)
    bw = np.where(is_header, 12, 20)
    b_id = (row * 17 + pair_idx * 11 + is_header.astype(np.int32) * 5) % 13

    mortar = (ry == 0) | (bx == 0)
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 3101)
    base = np.array([144.0, 82.0, 62.0], dtype=np.float32)
    hue_var = np.stack([
        (b_id.astype(np.float32) - 6.0) * 3.8,
        (b_id.astype(np.float32) - 6.0) * 2.4,
        (b_id.astype(np.float32) - 6.0) * 1.6,
    ], axis=-1)
    rgb = base[None, None, :] + hue_var + (fbm - 0.5)[:, :, None] * 18.0
    # Subtle kiln-darkened headers
    kiln = ((b_id == 0) | (b_id == 9)) & (~mortar)
    rgb = np.where(kiln[:, :, None], rgb * 0.78, rgb)

    mortar_col = np.array([152.0, 142.0, 126.0], dtype=np.float32)
    rgb = np.where(mortar[:, :, None], mortar_col[None, None, :] + (fbm - 0.5)[:, :, None] * 12.0, rgb)

    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, bw - 1 - bx)).astype(np.float32)
    height = np.where(mortar, 0.30, 1.65 + np.minimum(edge_d, 2.0) * 0.45 + fbm * 0.25)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.50, shade_strength=0.28)


def _sculpt_harbor_cobble(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 8
    col_w = 8
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 4
    col = ((xx + shift) % s) // col_w
    bx = (xx + shift) % col_w
    b_id = (row * 19 + col * 11) % 11
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 3201)

    mortar = (ry == 0) | (bx == 0)
    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)
    base = np.array([76.0, 86.0, 96.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 5.0) * 3.2 + (fbm - 0.5) * 16.0
    rgb = base[None, None, :] + tint[:, :, None]
    wet_sheen = (edge_d >= 2.0) & (fbm > 0.55)
    rgb = np.where(wet_sheen[:, :, None], rgb * 1.12, rgb)
    rgb = np.where(mortar[:, :, None], np.array([28.0, 34.0, 42.0], dtype=np.float32)[None, None, :], rgb)

    height = np.where(mortar, 0.20, 1.50 + np.minimum(edge_d, 2.5) * 0.48 + fbm * 0.22)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.60, shade_strength=0.30)


def _sculpt_sail_canvas(out_path: Path) -> None:
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)), 3301)
    # Stitched 32x32 cloth panel grid + crisp linen weave
    panel_v = (xx % 32 == 0) | (xx % 32 == 1)
    panel_h = (yy % 32 == 16)
    weave = (((xx // 2 + yy // 2) % 2) * 2.0 - 1.0) * 5.0

    base = np.array([216.0, 202.0, 174.0], dtype=np.float32)
    rgb = base[None, None, :] + weave[:, :, None] + (fbm - 0.5)[:, :, None] * 14.0
    rgb = np.where(panel_v[:, :, None], rgb - 22.0, rgb)
    rgb = np.where(panel_h[:, :, None], rgb - 16.0, rgb)

    height = 1.5 + weave * 0.06 + fbm * 0.22
    height = np.where(panel_v, 2.25, height)
    height = np.where(panel_h, 2.05, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.15, shade_strength=0.16)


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

    Image.fromarray(rgba).save(out_path)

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
    Image.fromarray(n_rgba).save(out_path.with_name(f"{out_path.stem}_n.png"))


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
    """Alternating red Flemish brick courses & pale Gobertange sandstone bands (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 8
    row = yy // row_h
    ry = yy % row_h
    is_stone_band = (row % 4) == 3

    col_w = np.where(is_stone_band, 32, 16)
    shift = np.where(is_stone_band, (row // 4) * 16, (row % 2) * 8)
    bx = (xx + shift) % col_w
    col = ((xx + shift) % s) // col_w
    b_id = (row * 11 + col * 17) % 11
    mortar = (ry == 0) | (bx == 0)

    fbm = _tileable_fbm(s, ((8, 0.5), (16, 0.3), (32, 0.2)), 3401)
    brick_c = np.array([142.0, 76.0, 58.0], dtype=np.float32)
    stone_c = np.array([206.0, 198.0, 180.0], dtype=np.float32)
    mortar_c = np.array([154.0, 144.0, 128.0], dtype=np.float32)

    tint = (b_id.astype(np.float32) - 5.0) * 3.8 + (fbm - 0.5) * 16.0
    rgb = np.where(is_stone_band[:, :, None], stone_c[None, None, :], brick_c[None, None, :]) + tint[:, :, None]
    rgb = np.where(mortar[:, :, None], mortar_c[None, None, :] + (fbm - 0.5)[:, :, None] * 10.0, rgb)

    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)
    height = np.where(mortar, 0.30, np.where(is_stone_band, 2.05, 1.65) + np.minimum(edge_d, 2.0) * 0.35 + fbm * 0.22)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.45, shade_strength=0.26)


def _sculpt_gothic_tracery(out_path: Path) -> None:
    """Brabant limestone pointed Gothic lancet blind-arcade panels (2 rows x 4 arches, 128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    bay_w = 32
    bay_h = 64
    lx = xx % bay_w
    ly = yy % bay_h

    # Pointed ogive arch recess inside each 32x64 bay
    dx = np.abs(lx.astype(np.float32) - 15.5)
    spring_y = 26.0
    in_shaft = (ly >= spring_y) & (ly < 54) & (dx <= 10.5)
    arch_span = np.clip((ly.astype(np.float32) - 8.0) / (spring_y - 8.0), 0.0, 1.0)
    arch_half_w = 10.5 * np.power(arch_span, 0.68)
    in_arch = (ly >= 8) & (ly < spring_y) & (dx <= arch_half_w)
    recess = in_shaft | in_arch

    outer_w = 13.0 * np.power(np.clip((ly.astype(np.float32) - 5.0) / (spring_y - 5.0), 0.0, 1.0), 0.68)
    arch_mould = ((ly >= 5) & (ly < spring_y) & (dx <= outer_w) & (~recess)) | ((ly >= spring_y) & (ly < 55) & (dx <= 12.5) & (~recess))
    sill_band = (ly == 55) | (ly == 56) | (ly == 0) | (ly == 1)

    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 3501)
    stone_hi = np.array([196.0, 188.0, 168.0], dtype=np.float32)
    mould_hi = np.array([212.0, 204.0, 184.0], dtype=np.float32)
    recess_c = np.array([148.0, 140.0, 124.0], dtype=np.float32)

    rgb = stone_hi[None, None, :] + (fbm - 0.5)[:, :, None] * 14.0
    rgb = np.where(arch_mould[:, :, None], mould_hi[None, None, :] + (fbm - 0.5)[:, :, None] * 12.0, rgb)
    rgb = np.where(recess[:, :, None], recess_c[None, None, :] + (fbm - 0.5)[:, :, None] * 10.0, rgb)
    rgb = np.where(sill_band[:, :, None], stone_hi[None, None, :] * 0.84, rgb)

    height = np.where(recess, 0.65, np.where(arch_mould, 2.55, 2.05)) + fbm * 0.18
    height = np.where(sill_band, 2.70, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.45, shade_strength=0.26)


def _sculpt_shrine_basalt(out_path: Path) -> None:
    """Dark dressed shrine basalt with royal-gold prophecy fracture veins (128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    row_h = 16
    col_w = 32
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 16
    bx = (xx + shift) % col_w
    col = ((xx + shift) % s) // col_w
    b_id = (row * 13 + col * 7) % 9

    mortar = (ry == 0) | (bx == 0)
    fbm1 = _tileable_fbm(s, ((4, 0.45), (8, 0.35), (16, 0.20)), 3601)
    fbm2 = _tileable_fbm(s, ((8, 0.50), (16, 0.35), (32, 0.15)), 3607)

    # Sinuous fracture cracks filled with luminous royal-gold veins
    crack_field = np.abs(fbm1 - 0.50)
    gold_vein = (crack_field < 0.016) & (fbm2 > 0.54)
    gold_halo = (crack_field < 0.028) & (fbm2 > 0.54) & (~gold_vein)

    base = np.array([50.0, 56.0, 68.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 4.0) * 3.0 + (fbm2 - 0.5) * 12.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(mortar[:, :, None], np.array([26.0, 30.0, 38.0], dtype=np.float32)[None, None, :], rgb)
    rgb = np.where(gold_halo[:, :, None], np.array([148.0, 112.0, 38.0], dtype=np.float32)[None, None, :], rgb)
    rgb = np.where(gold_vein[:, :, None], np.array([242.0, 202.0, 74.0], dtype=np.float32)[None, None, :], rgb)

    height = np.where(mortar, 0.30, 1.85 + fbm2 * 0.25)
    height = np.where(gold_vein, 0.85, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.30, shade_strength=0.22)


def _sculpt_pine_needles(out_path: Path) -> None:
    """Woodland floor mixing warm fallen pine needle litter with lush moss patches (128x128)."""
    s = TEX_SIZE
    fbm = _tileable_fbm(s, ((4, 0.52), (8, 0.30), (16, 0.12), (32, 0.06)), 3701)
    fine = _hash_noise(s, s, 3709)
    n2 = _hash_noise(s, s, 3717)

    litter_dark = np.array([62.0, 48.0, 34.0], dtype=np.float32)
    moss_mid = np.array([46.0, 74.0, 38.0], dtype=np.float32)
    moss_mask = np.clip((fbm - 0.44) * 5.0, 0.0, 1.0)
    rgb = litter_dark[None, None, :] * (1.0 - moss_mask[:, :, None]) + moss_mid[None, None, :] * moss_mask[:, :, None]

    # Warm rust-ochre pine needle flecks clustered on litter edges
    needle_fleck = (fine > 0.78) & (fbm < 0.54)
    gold_needle = (n2 > 0.90) & (fbm < 0.50)
    rgb[needle_fleck] = np.array([104.0, 74.0, 42.0], dtype=np.float32)
    rgb[gold_needle] = np.array([128.0, 88.0, 44.0], dtype=np.float32)

    height = 1.1 + moss_mask * 0.55 + np.where(needle_fleck, 0.25, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.55, shade_strength=0.16)


def _sculpt_tree_bark(out_path: Path) -> None:
    """Deep vertical sinusoidal furrowed oak/pine bark ridges with mossy crevices (128x128)."""
    s = TEX_SIZE
    _, _, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.17), (32, 0.08)), 3801)
    warp = np.sin(v * 2.0 + fbm * 1.4) * 0.16 + np.cos(v * 4.0) * 0.08
    ridge1 = np.sin((u + warp) * 12.0)
    ridge2 = np.sin((u - warp * 0.5) * 24.0 + fbm * 2.2) * 0.36
    furrow = np.clip(0.5 + 0.38 * ridge1 + 0.20 * ridge2, 0.0, 1.0)

    crevice_c = np.array([42.0, 28.0, 18.0], dtype=np.float32)
    bark_mid = np.array([96.0, 68.0, 44.0], dtype=np.float32)
    bark_hi = np.array([124.0, 92.0, 60.0], dtype=np.float32)
    rgb = crevice_c[None, None, :] * (1.0 - furrow[:, :, None]) + bark_mid[None, None, :] * furrow[:, :, None]
    rgb = np.where((furrow > 0.78)[:, :, None], bark_hi[None, None, :], rgb)

    moss_crevice = (furrow < 0.24) & (fbm > 0.56)
    rgb[moss_crevice] = np.array([56.0, 82.0, 44.0], dtype=np.float32)

    height = 0.40 + furrow * 2.35 + fbm * 0.25
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.65, shade_strength=0.30)


def _sculpt_conifer_boughs(out_path: Path) -> None:
    """Layered horizontal spruce/pine boughs with scalloped sunlit needle fringes (128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    tier_h = 16
    scallop = np.round(np.sin(u * 8.0) * 2.5 + np.cos(u * 16.0) * 1.4).astype(np.int32)
    y_eff = (yy + scallop) % s
    ty = y_eff % tier_h
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 3901)
    n_needle = _hash_noise(s, s, 3907)

    t_norm = ty.astype(np.float32) / float(tier_h - 1)
    shadow_c = np.array([24.0, 52.0, 34.0], dtype=np.float32)
    mid_c = np.array([46.0, 84.0, 50.0], dtype=np.float32)
    sun_c = np.array([76.0, 122.0, 64.0], dtype=np.float32)

    rgb = shadow_c[None, None, :] * (1.0 - t_norm[:, :, None]) + mid_c[None, None, :] * t_norm[:, :, None]
    fringe = (ty >= tier_h - 5) & (ty <= tier_h - 2)
    rgb = np.where(fringe[:, :, None], sun_c[None, None, :] * (0.85 + 0.25 * n_needle[:, :, None]), rgb)
    undercut = ty == tier_h - 1
    rgb = np.where(undercut[:, :, None], shadow_c[None, None, :] * 0.72, rgb)
    rgb += (fbm - 0.5)[:, :, None] * 14.0

    height = 0.65 + t_norm * 1.75 + np.where(fringe, 0.45, 0.0) + n_needle * 0.25
    height = np.where(undercut, 0.25, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.40, shade_strength=0.28)


def _sculpt_leaf_canopy(out_path: Path) -> None:
    """Organic broadleaf oak canopy foliage clusters with sunlit chartreuse highlights (128x128)."""
    s = TEX_SIZE
    fbm1 = _tileable_fbm(s, ((4, 0.42), (8, 0.32), (16, 0.18), (32, 0.08)), 4001)
    fbm2 = _tileable_fbm(s, ((8, 0.50), (16, 0.32), (32, 0.18)), 4009)
    lobe = np.clip(fbm1 * 0.65 + fbm2 * 0.35, 0.0, 1.0)

    c_deep = np.array([28.0, 56.0, 28.0], dtype=np.float32)
    c_mid = np.array([48.0, 86.0, 38.0], dtype=np.float32)
    c_hi = np.array([84.0, 124.0, 50.0], dtype=np.float32)
    rgb = c_deep[None, None, :] * (1.0 - lobe[:, :, None]) + c_mid[None, None, :] * lobe[:, :, None]
    sun_crown = lobe > 0.68
    rgb = np.where(sun_crown[:, :, None], c_hi[None, None, :] * (0.88 + 0.24 * fbm2[:, :, None]), rgb)

    height = 0.8 + lobe * 1.35 + np.where(sun_crown, 0.30, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.80, shade_strength=0.20)


def _sculpt_straw_thatch(out_path: Path) -> None:
    """4 overlapping bundled golden-ochre reed thatch courses with combed vertical stalks (128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    tier_h = 32
    wobble = np.round(np.sin(u * 4.0) * 2.2 + np.cos(u * 12.0) * 1.1).astype(np.int32)
    y_eff = (yy + wobble) % s
    ty = y_eff % tier_h

    stalk_n = _tileable_value_noise(s, 64, 4101)
    fbm = _tileable_fbm(s, ((4, 0.4), (16, 0.35), (32, 0.25)), 4109)
    # Strong vertical combed straw lines
    stalk_col = np.sin(u * 32.0 + fbm * 2.8) * 0.5 + 0.5
    straw = np.clip(stalk_col * 0.60 + stalk_n * 0.40, 0.0, 1.0)

    dark_straw = np.array([124.0, 94.0, 44.0], dtype=np.float32)
    gold_straw = np.array([186.0, 152.0, 82.0], dtype=np.float32)
    rgb = dark_straw[None, None, :] * (1.0 - straw[:, :, None]) + gold_straw[None, None, :] * straw[:, :, None]

    # Shadowed bundled eaves undercut at bottom of each 32px tier
    eave_lip = ty >= tier_h - 3
    eave_shade = ty < 3
    rgb = np.where(eave_lip[:, :, None], rgb * 0.55, rgb)
    rgb = np.where(eave_shade[:, :, None], rgb * 0.78, rgb)

    height = 0.8 + (ty.astype(np.float32) / float(tier_h)) * 0.85 + straw * 0.65
    height = np.where(eave_lip, 0.22, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.26)


def _sculpt_gold_hoard(out_path: Path) -> None:
    """Dense diamond-packed overlapping medieval gold florins/coins with gleams (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    # Overlapping hexagonal/diamond coin packing (8px spacing)
    pitch_x = 8
    pitch_y = 8
    row = yy // pitch_y
    ry = (yy % pitch_y).astype(np.float32) - 3.5
    shift = (row % 2) * (pitch_x // 2)
    col = ((xx + shift) % s) // pitch_x
    rx = ((xx + shift) % pitch_x).astype(np.float32) - 3.5
    dist = np.sqrt(rx * rx + ry * ry)
    coin_id = (row * 17 + col * 29) % 11
    n = _hash_noise(s, s, 4201)

    in_coin = dist <= 3.6
    rim = (dist > 2.6) & in_coin
    dome = np.clip(1.0 - (dist / 3.8) ** 2, 0.0, 1.0)

    crevice = np.array([72.0, 44.0, 12.0], dtype=np.float32)
    gold_mid = np.array([186.0, 134.0, 34.0], dtype=np.float32)
    gold_hi = np.array([248.0, 212.0, 88.0], dtype=np.float32)

    tint = (coin_id.astype(np.float32) - 5.0) * 4.5
    coin_rgb = gold_mid[None, None, :] * (0.72 + 0.50 * dome[:, :, None]) + tint[:, :, None]
    coin_rgb = np.where(rim[:, :, None], coin_rgb * 0.84, coin_rgb)
    gleam = in_coin & (rx < -0.5) & (ry < -0.5) & (dist < 2.4)
    coin_rgb = np.where(gleam[:, :, None], gold_hi[None, None, :], coin_rgb)
    rgb = np.where(in_coin[:, :, None], coin_rgb, crevice[None, None, :] + n[:, :, None] * 18.0)

    height = np.where(in_coin, 1.1 + dome * 2.1, 0.20)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.90, shade_strength=0.32)


def _sculpt_burlap_weave(out_path: Path) -> None:
    """Crisp diagonal herringbone twill burlap weave in warm tan/ochre fibers (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.4), (8, 0.35), (16, 0.25)), 4301)

    # Herringbone twill pattern (period 8x8 -> divides 128 exactly)
    col_block = (xx // 4) % 2
    diag = np.where(col_block == 0, (xx + yy) % 4, (xx - yy) % 4)
    warp_hi = (diag == 0) | (diag == 1)
    crevice = diag == 3

    tan_hi = np.array([164.0, 134.0, 88.0], dtype=np.float32)
    tan_mid = np.array([128.0, 100.0, 64.0], dtype=np.float32)
    tan_dark = np.array([82.0, 62.0, 38.0], dtype=np.float32)

    rgb = np.where(warp_hi[:, :, None], tan_hi[None, None, :], tan_mid[None, None, :])
    rgb = np.where(crevice[:, :, None], tan_dark[None, None, :], rgb)
    rgb += (fbm - 0.5)[:, :, None] * 18.0

    height = np.where(warp_hi, 2.25, np.where(crevice, 0.45, 1.35)) + fbm * 0.25
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.75, shade_strength=0.26)


def _sculpt_tilled_soil(out_path: Path) -> None:
    """Dark moist brown wavy horizontal plowed farm soil furrows (128x128)."""
    s = TEX_SIZE
    _, _, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.42), (8, 0.32), (16, 0.16), (32, 0.10)), 4401)
    wave_y = v * 8.0 + np.sin(u * 2.0) * 0.65 + np.cos(u * 4.0) * 0.25
    ridge = 0.5 + 0.5 * np.sin(wave_y)

    trough = np.array([38.0, 26.0, 18.0], dtype=np.float32)
    crest = np.array([96.0, 70.0, 48.0], dtype=np.float32)
    rgb = trough[None, None, :] * (1.0 - ridge[:, :, None]) + crest[None, None, :] * ridge[:, :, None]
    rgb += (fbm - 0.5)[:, :, None] * 16.0

    height = 0.55 + ridge * 1.95 + fbm * 0.30
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.28)


def _sculpt_charred_soil(out_path: Path) -> None:
    """Scorched soot-black wavy earth ridges with warm glowing ember specks (128x128)."""
    s = TEX_SIZE
    _, _, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)), 4501)
    n_ember = _hash_noise(s, s, 4509)
    wave = 0.5 + 0.5 * np.sin(v * 8.0 + np.sin(u * 2.0) * 0.70)

    soot = np.array([22.0, 20.0, 24.0], dtype=np.float32)
    ash = np.array([58.0, 52.0, 56.0], dtype=np.float32)
    rgb = soot[None, None, :] * (1.0 - wave[:, :, None]) + ash[None, None, :] * wave[:, :, None]
    rgb += (fbm - 0.5)[:, :, None] * 12.0

    ember_hot = (n_ember > 0.986) & (fbm > 0.45)
    ember_warm = (n_ember > 0.972) & (n_ember <= 0.986) & (fbm > 0.45)
    rgb[ember_warm] = np.array([188.0, 96.0, 32.0], dtype=np.float32)
    rgb[ember_hot] = np.array([248.0, 178.0, 74.0], dtype=np.float32)

    height = 0.55 + wave * 1.75 + fbm * 0.30
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.30, shade_strength=0.26)


def _sculpt_cliff_earth_fluted(out_path: Path) -> None:
    """Octopath-style warm brown fluted cliff earth courses with fissures & moss (128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)), 4601)

    # 4 gently wavy horizontal earthen strata bands (32px each) + staggered vertical erosion cracks
    strata_warp = np.round(np.sin(u * 2.0) * 1.6 + np.cos(u * 4.0) * 0.8).astype(np.int32)
    y_eff = (yy + strata_warp) % s
    band = y_eff // 32
    by = y_eff % 32

    crack_shift = (band * 23) % 32
    x_warp = (xx + crack_shift + np.round(np.sin(v * 4.0) * 1.0).astype(np.int32)) % 32
    h_crack = by <= 1
    v_crack = x_warp <= 1
    is_crack = h_crack | v_crack

    earth_dark = np.array([72.0, 56.0, 42.0], dtype=np.float32)
    earth_warm = np.array([108.0, 86.0, 64.0], dtype=np.float32)
    band_shade = ((band % 2) * 8.0 - 4.0).astype(np.float32)
    flute = 0.5 + 0.5 * np.sin(u * 8.0 + band * 1.2)
    mix = np.clip(fbm * 0.65 + flute * 0.35, 0.0, 1.0)

    rgb = earth_dark[None, None, :] * (1.0 - mix[:, :, None]) + earth_warm[None, None, :] * mix[:, :, None] + band_shade[:, :, None]
    rgb = np.where(is_crack[:, :, None], np.array([34.0, 26.0, 20.0], dtype=np.float32)[None, None, :], rgb)
    moss = (by <= 3) & (fbm > 0.60) & (~h_crack)
    rgb[moss] = np.array([62.0, 88.0, 48.0], dtype=np.float32)

    height = np.where(is_crack, 0.25, 1.55 + mix * 0.95)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.28)


def _sculpt_cliff_rock_strata(out_path: Path) -> None:
    """Octopath-style cool grey-brown stepped cliff rock strata with mossy mortar (128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.42), (8, 0.32), (16, 0.16), (32, 0.10)), 4701)

    # 8 stratified stone courses (16px each) with subtle organic horizontal beds
    bed_warp = np.round(np.sin(u * 2.0) * 1.0 + np.cos(u * 6.0) * 0.6).astype(np.int32)
    y_eff = (yy + bed_warp) % s
    row = y_eff // 16
    ry = y_eff % 16
    shift = (row % 2) * 16 + ((row * 7) % 5) * 4
    col = ((xx + shift) % s) // 32
    bx = (xx + shift) % 32
    b_id = (row * 13 + col * 19) % 11

    mortar = (ry <= 1) | (bx <= 1)
    edge_d = np.minimum(np.minimum(ry, 15 - ry), np.minimum(bx, 31 - bx)).astype(np.float32)
    base = np.array([102.0, 98.0, 90.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 5.0) * 4.2 + (fbm - 0.5) * 18.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(mortar[:, :, None], np.array([34.0, 36.0, 36.0], dtype=np.float32)[None, None, :], rgb)
    moss = (ry <= 2) & (fbm > 0.58)
    rgb[moss] = np.array([58.0, 88.0, 48.0], dtype=np.float32)

    height = np.where(mortar, 0.22, 1.55 + np.minimum(edge_d, 3.0) * 0.42 + fbm * 0.32)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.45, shade_strength=0.28)


def _sculpt_turf_overhang(out_path: Path) -> None:
    """Lush meadow overhang turf with subtle clover & sunlit grass tips (128x128)."""
    s = TEX_SIZE
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.30), (16, 0.16), (32, 0.09)), 4801)
    n2 = _hash_noise(s, s, 4809)

    deep = np.array([34.0, 62.0, 28.0], dtype=np.float32)
    lush = np.array([62.0, 96.0, 44.0], dtype=np.float32)
    rgb = deep[None, None, :] * (1.0 - fbm[:, :, None]) + lush[None, None, :] * fbm[:, :, None]

    blade_hi = (n2 > 0.92) & (fbm > 0.46)
    rgb[blade_hi] = np.array([92.0, 128.0, 56.0], dtype=np.float32)

    height = 1.0 + fbm * 0.80 + np.where(blade_hi, 0.35, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.60, shade_strength=0.16)


def _sculpt_stone_stairs(out_path: Path) -> None:
    """8 horizontal dressed grey stone stair treads with beveled nosing & dark risers (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    step_h = 16
    row = yy // step_h
    ry = yy % step_h
    shift = (row % 2) * 16 + (row % 3) * 8
    bx = (xx + shift) % 32
    col = ((xx + shift) % s) // 32
    b_id = (row * 11 + col * 17) % 9
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 4901)

    riser_dark = ry <= 2
    lip_bevel = (ry >= 3) & (ry <= 5)
    rear_groove = ry >= step_h - 2
    v_mortar = (bx == 0) & (~riser_dark)

    tread_mid = np.array([104.0, 102.0, 94.0], dtype=np.float32)
    lip_hi = np.array([136.0, 132.0, 122.0], dtype=np.float32)
    rear_c = np.array([76.0, 74.0, 68.0], dtype=np.float32)
    mortar_c = np.array([34.0, 34.0, 36.0], dtype=np.float32)

    tint = (b_id.astype(np.float32) - 4.0) * 3.8 + (fbm - 0.5) * 14.0
    rgb = tread_mid[None, None, :] + tint[:, :, None]
    rgb = np.where(lip_bevel[:, :, None], lip_hi[None, None, :] + tint[:, :, None] * 0.5, rgb)
    rgb = np.where(rear_groove[:, :, None], rear_c[None, None, :] + (fbm - 0.5)[:, :, None] * 8.0, rgb)
    rgb = np.where((v_mortar | riser_dark)[:, :, None], mortar_c[None, None, :], rgb)

    corner_moss = ((ry == 3) | (ry == step_h - 1)) & (fbm > 0.68)
    rgb[corner_moss] = np.array([62.0, 88.0, 50.0], dtype=np.float32)

    height = 1.9 + fbm * 0.28
    height = np.where(lip_bevel, 2.75 + fbm * 0.18, height)
    height = np.where(rear_groove, 1.05, height)
    height = np.where(v_mortar, 0.45, height)
    height = np.where(riser_dark, 0.18, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.55, shade_strength=0.28)


# --- 7 Upgraded Architectural & Prop 128x128 Surfaces ---


def _sculpt_wattle_plaster(out_path: Path) -> None:
    """Warm cream-buff limewashed wattle-and-daub plaster with trowel grain & hairline cracks (128x128)."""
    s = TEX_SIZE
    fbm_broad = _tileable_fbm(s, ((4, 0.50), (8, 0.30), (16, 0.14), (32, 0.06)), 5101)
    fbm_crack = _tileable_fbm(s, ((8, 0.55), (16, 0.30), (32, 0.15)), 5109)
    n_grit = _hash_noise(s, s, 5117)

    cream = np.array([202.0, 188.0, 160.0], dtype=np.float32)
    ochre = np.array([178.0, 164.0, 136.0], dtype=np.float32)
    rgb = ochre[None, None, :] * (1.0 - fbm_broad[:, :, None]) + cream[None, None, :] * fbm_broad[:, :, None]
    rgb += (n_grit - 0.5)[:, :, None] * 10.0

    # Sparse fine shrinkage hairline cracks
    crack = (np.abs(fbm_crack - 0.50) < 0.008) & (fbm_broad > 0.48)
    rgb = np.where(crack[:, :, None], rgb * 0.62, rgb)

    height = 1.45 + fbm_broad * 0.50 - np.where(crack, 0.55, 0.0)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=0.65, shade_strength=0.14)


def _sculpt_leaded_glass(out_path: Path) -> None:
    """Warm amber-gold medieval diamond quarry panes framed by dark-iron lead cames (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    # Exact 16px diagonal diamond lattice (128 / 16 = 8 seamless diamond repeats)
    period = 16
    d1 = (xx + yy) % period
    d2 = (xx - yy) % period
    dist1 = np.minimum(d1, period - d1)
    dist2 = np.minimum(d2, period - d2)
    edge_d = np.minimum(dist1, dist2).astype(np.float32)
    is_lead = edge_d <= 1.1

    pane_id = (((xx + yy) // period) * 11 + ((xx - yy) // period) * 17) % 9
    fbm = _tileable_fbm(s, ((4, 0.5), (8, 0.3), (16, 0.2)), 5201)

    # Crowned warm candlelight glass glow inside each diamond quarry
    pane_glow = np.clip((edge_d - 1.0) / 6.5, 0.0, 1.0)
    amber_edge = np.array([152.0, 108.0, 44.0], dtype=np.float32)
    amber_core = np.array([248.0, 206.0, 118.0], dtype=np.float32)
    tint = (pane_id.astype(np.float32) - 4.0) * 6.0 + (fbm - 0.5) * 16.0
    rgb = amber_edge[None, None, :] * (1.0 - pane_glow[:, :, None]) + amber_core[None, None, :] * pane_glow[:, :, None] + tint[:, :, None]
    rgb = np.where(is_lead[:, :, None], np.array([24.0, 22.0, 26.0], dtype=np.float32)[None, None, :], rgb)

    height = np.where(is_lead, 2.65, 1.05 + pane_glow * 0.45)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.55, shade_strength=0.18)


def _sculpt_limestone_ashlar(out_path: Path) -> None:
    """Bright warm-cream Brabant dressed limestone ashlar blocks (8 rows x 4 cols, 128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 16
    col_w = 32
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 16
    col = ((xx + shift) % s) // col_w
    bx = (xx + shift) % col_w
    b_id = (row * 13 + col * 23) % 11
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 5301)

    mortar = (ry == 0) | (bx == 0)
    bevel_hi = ((ry == 1) | (bx == 1)) & (~mortar)
    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)

    base = np.array([196.0, 188.0, 168.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 5.0) * 3.5 + (fbm - 0.5) * 14.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(bevel_hi[:, :, None], rgb * 1.06, rgb)
    rgb = np.where(mortar[:, :, None], np.array([98.0, 92.0, 80.0], dtype=np.float32)[None, None, :], rgb)

    height = np.where(mortar, 0.30, 1.85 + np.minimum(edge_d, 2.5) * 0.32 + fbm * 0.20)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.22)


def _sculpt_cobble_flagstone(out_path: Path) -> None:
    """Dressed cool grey-tan courtyard flagstones (8 rows x 4 cols running bond, 128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    row_h = 16
    col_w = 32
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 16
    col = ((xx + shift) % s) // col_w
    bx = (xx + shift) % col_w
    b_id = (row * 17 + col * 13) % 11
    fbm = _tileable_fbm(s, ((8, 0.45), (16, 0.35), (32, 0.20)), 5401)

    mortar = (ry == 0) | (bx == 0)
    edge_d = np.minimum(np.minimum(ry, row_h - 1 - ry), np.minimum(bx, col_w - 1 - bx)).astype(np.float32)
    base = np.array([138.0, 134.0, 126.0], dtype=np.float32)
    tint = (b_id.astype(np.float32) - 5.0) * 3.6 + (fbm - 0.5) * 14.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(mortar[:, :, None], np.array([62.0, 60.0, 56.0], dtype=np.float32)[None, None, :], rgb)

    height = np.where(mortar, 0.30, 1.75 + np.minimum(edge_d, 2.5) * 0.34 + fbm * 0.22)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.30, shade_strength=0.24)


def _sculpt_wood_shingles(out_path: Path) -> None:
    """Warm cedar/oak staggered vertical roof shakes (8 rows x 16 shakes, 128x128)."""
    s = TEX_SIZE
    yy, xx, v, u = _periodic_angles(s)
    row_h = 16
    col_w = 8
    row = yy // row_h
    ry = yy % row_h
    shift = (row % 2) * 4
    col = ((xx + shift) % s) // col_w
    cx = (xx + shift) % col_w
    t_id = (row * 19 + col * 11) % 11
    fbm = _tileable_fbm(s, ((8, 0.4), (16, 0.35), (32, 0.25)), 5501)

    seam_v = cx == 0
    seam_h = ry == row_h - 1
    lip_shadow = ry == 0
    grain = np.sin(u * 48.0 + t_id.astype(np.float32) * 1.3 + fbm * 2.5) * 6.5

    base = np.array([106.0, 78.0, 54.0], dtype=np.float32)
    tint = (t_id.astype(np.float32) - 5.0) * 3.2 + grain + (fbm - 0.5) * 12.0
    rgb = base[None, None, :] + tint[:, :, None]
    rgb = np.where(lip_shadow[:, :, None], rgb * 0.78, rgb)
    rgb = np.where((seam_v | seam_h)[:, :, None], np.array([42.0, 30.0, 20.0], dtype=np.float32)[None, None, :], rgb)

    height = 1.15 + (ry.astype(np.float32) / float(row_h)) * 0.95 + grain * 0.03
    height = np.where(seam_v, 0.45, height)
    height = np.where(seam_h, 0.22, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.35, shade_strength=0.26)


def _sculpt_woven_canvas(out_path: Path) -> None:
    """Bright off-white coarse woven linen/hemp cloth with over-under warp-weft relief (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.45), (8, 0.35), (16, 0.20)), 5601)

    # 4x4 over-under coarse canvas weave
    wx = xx % 4
    wy = yy % 4
    phase = ((xx // 4 + yy // 4) % 2) == 0
    warp = np.where(phase, (wx == 1) | (wx == 2), (wy == 1) | (wy == 2))
    gap = (wx == 0) & (wy == 0)

    hi = np.array([228.0, 222.0, 210.0], dtype=np.float32)
    mid = np.array([204.0, 198.0, 186.0], dtype=np.float32)
    dark = np.array([174.0, 168.0, 156.0], dtype=np.float32)

    rgb = np.where(warp[:, :, None], hi[None, None, :], mid[None, None, :])
    rgb = np.where(gap[:, :, None], dark[None, None, :], rgb)
    rgb += (fbm - 0.5)[:, :, None] * 10.0

    height = np.where(warp, 1.95, 1.35)
    height = np.where(gap, 0.65, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.15, shade_strength=0.14)


def _sculpt_wrought_iron(out_path: Path) -> None:
    """Dark blue-charcoal forged iron plates with horizontal lap seams & diamond rivets (128x128)."""
    s = TEX_SIZE
    yy, xx, _, _ = _periodic_angles(s)
    fbm = _tileable_fbm(s, ((4, 0.40), (8, 0.32), (16, 0.18), (32, 0.10)), 5701)

    band_h = 32
    ry = yy % band_h
    lap_seam = (ry == 0) | (ry == 1)
    lap_bevel = ry == 2

    # Diamond-shaped embossed rivets along each horizontal band seam (period 16px)
    rx_c = (xx % 16) - 8
    ry_c = ry - 6
    rivet_d = np.abs(rx_c) + np.abs(ry_c)
    is_rivet = rivet_d <= 2
    rivet_top = rivet_d <= 1

    base = np.array([62.0, 66.0, 74.0], dtype=np.float32)
    rgb = base[None, None, :] + (fbm - 0.5)[:, :, None] * 14.0
    rgb = np.where(lap_bevel[:, :, None], rgb * 1.14, rgb)
    rgb = np.where(lap_seam[:, :, None], np.array([36.0, 40.0, 46.0], dtype=np.float32)[None, None, :], rgb)
    rgb = np.where(is_rivet[:, :, None], np.array([86.0, 92.0, 102.0], dtype=np.float32)[None, None, :], rgb)
    rgb = np.where(rivet_top[:, :, None], np.array([108.0, 114.0, 126.0], dtype=np.float32)[None, None, :], rgb)

    height = 1.45 + fbm * 0.25
    height = np.where(lap_seam, 0.55, height)
    height = np.where(lap_bevel, 1.85, height)
    height = np.where(is_rivet, 2.35, height)
    height = np.where(rivet_top, 2.85, height)
    _bake_tileable_surface(rgb, height, out_path, quantize_steps=8, normal_strength=1.05, shade_strength=0.18)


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
    for bx, blen, bend in [
        (16, 34, -10), (22, 42, -7), (28, 46, -3), (34, 48, 2), (40, 43, 7), (47, 35, 11),
        (12, 26, -12), (51, 27, 12),
    ]:
        _draw_grass_blade(t00, bx, 62, blen, bend, 2.2, g_shadow, g_dark, g_mid)
    for bx, blen, bend in [
        (19, 32, -9), (25, 40, -5), (31, 45, -1), (36, 44, 4), (43, 36, 9),
        (29, 34, 3), (38, 30, -4), (15, 24, -10), (48, 25, 9),
    ]:
        _draw_grass_blade(t00, bx, 62, blen, bend, 1.8, g_dark, g_mid, g_sun)
    _add_pixel_outline(t00, outline_dark)
    atlas[0:64, 0:64] = t00

    # --- (col=1, row=0): Wildflower clump ---
    t10 = np.zeros((64, 64, 4), dtype=np.uint8)
    for bx, blen, bend in [
        (16, 28, -9), (22, 34, -5), (29, 36, -2), (35, 38, 2), (42, 33, 6), (48, 27, 9),
        (26, 28, 3), (39, 26, -3),
    ]:
        _draw_grass_blade(t10, bx, 62, blen, bend, 1.8, g_shadow, g_dark, g_mid)
    blossoms = [
        (18, 26, (242, 238, 224), (228, 178, 54)),
        (28, 18, (244, 202, 68), (168, 96, 28)),
        (37, 21, (206, 186, 238), (242, 214, 96)),
        (46, 27, (242, 238, 224), (228, 178, 54)),
        (23, 33, (206, 186, 238), (242, 214, 96)),
        (41, 34, (244, 202, 68), (168, 96, 28)),
        (33, 29, (246, 244, 234), (228, 178, 54)),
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
            fx = x0 + dx_end * t
            fy = y0 + dy_end * (t * (1.35 - 0.35 * t))
            ix, iy = int(round(fx)), int(round(fy))
            stem_c = g_dark if t < 0.5 else g_mid
            if 2 <= ix < 62 and 2 <= iy < 62:
                t20[iy, ix, :3] = stem_c
                t20[iy, ix, 3] = 255
            if 2 <= i <= steps - 1 and i % 2 == 0:
                span = int(round(6.5 * np.sin(t * np.pi) + 1.5))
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
    for cx, cy, rx, ry in [
        (22, 50, 14, 11), (42, 50, 14, 11), (32, 52, 16, 10),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_shadow, g_dark, g_mid, rng)
    for cx, cy, rx, ry in [
        (17, 40, 12, 11), (47, 40, 12, 11), (32, 39, 15, 13), (24, 33, 12, 11), (40, 33, 12, 11),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_dark, g_mid, g_hi, rng)
    for cx, cy, rx, ry in [
        (26, 25, 10, 8), (38, 26, 10, 8), (32, 21, 9, 7),
    ]:
        _draw_leaf_puff(t30, cx, cy, rx, ry, g_mid, g_hi, g_sun, rng)
    for bx, by in [(21, 35), (36, 28), (44, 41), (28, 43), (33, 22)]:
        t30[by, bx, :3] = (232, 198, 92)
        t30[by, bx, 3] = 255
    _add_pixel_outline(t30, outline_dark)
    atlas[0:64, 192:256] = t30

    # --- (col=0, row=1): Rich layered conifer pine bough silhouette card ---
    t01 = np.zeros((64, 64, 4), dtype=np.uint8)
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
    for y in range(4, 12):
        hw = max(0, (y - 4) // 2)
        t01[y, 32 - hw : 32 + hw + 1, :3] = p_hi
        t01[y, 32 - hw : 32 + hw + 1, 3] = 255
    _add_pixel_outline(t01, (14, 24, 20))
    atlas[64:128, 0:64] = t01

    # --- (col=1, row=1): Lush broadleaf oak foliage cluster card ---
    t11 = np.zeros((64, 64, 4), dtype=np.uint8)
    for cx, cy, rx, ry in [
        (20, 44, 14, 12), (44, 44, 14, 12), (32, 47, 16, 12),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_shadow, g_dark, g_mid, rng)
    for cx, cy, rx, ry in [
        (14, 32, 11, 11), (50, 32, 11, 11), (26, 33, 14, 12), (39, 34, 14, 12), (32, 26, 14, 12),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_dark, g_mid, g_hi, rng)
    for cx, cy, rx, ry in [
        (22, 20, 10, 9), (38, 19, 10, 9), (30, 14, 10, 8), (45, 24, 8, 7), (17, 25, 8, 7),
    ]:
        _draw_leaf_puff(t11, cx, cy, rx, ry, g_mid, g_hi, g_sun, rng)
    _add_pixel_outline(t11, outline_dark)
    atlas[64:128, 64:128] = t11

    # --- (col=2, row=1): Hanging scalloped mossy grass cliff-lip fringe ---
    t21 = np.zeros((64, 64, 4), dtype=np.uint8)
    for x in range(64):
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
    for bx, blen, bend in [
        (14, 42, -9), (20, 50, -6), (25, 55, -2), (31, 57, 1), (37, 54, 4),
        (43, 49, 7), (49, 41, 10), (28, 44, -4), (35, 46, 5), (18, 32, -8), (46, 33, 8),
    ]:
        _draw_grass_blade(t31, bx, 62, blen, bend, 1.4, reed_dark, reed_mid, reed_hi)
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
        if cy - 7 >= 2:
            t31[cy - 7 : cy - 5, cx, :3] = cattail_hi
            t31[cy - 7 : cy - 5, cx, 3] = 255
    _add_pixel_outline(t31, outline_dark)
    atlas[64:128, 192:256] = t31

    Image.fromarray(atlas).save(out_path)


def get_texture_specs() -> list[tuple[str, object]]:
    """Canonical list of all 36 128x128 wrap-seamless PBR surfaces + 2 panoramic/atlas textures."""
    return [
        # 29 upgraded 128x128 surfaces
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
        ("tex_cliff_earth_fluted.png", lambda p: _sculpt_cliff_earth_fluted(p)),
        ("tex_cliff_rock_strata.png", lambda p: _sculpt_cliff_rock_strata(p)),
        ("tex_turf_overhang.png", lambda p: _sculpt_turf_overhang(p)),
        ("tex_stone_stairs.png", lambda p: _sculpt_stone_stairs(p)),
        # 7 new 128x128 surfaces
        ("tex_wattle_plaster.png", lambda p: _sculpt_wattle_plaster(p)),
        ("tex_leaded_glass.png", lambda p: _sculpt_leaded_glass(p)),
        ("tex_limestone_ashlar.png", lambda p: _sculpt_limestone_ashlar(p)),
        ("tex_cobble_flagstone.png", lambda p: _sculpt_cobble_flagstone(p)),
        ("tex_wood_shingles.png", lambda p: _sculpt_wood_shingles(p)),
        ("tex_woven_canvas.png", lambda p: _sculpt_woven_canvas(p)),
        ("tex_wrought_iron.png", lambda p: _sculpt_wrought_iron(p)),
        # Panoramic & alpha-cutout atlases
        ("tex_horizon_treeline.png", lambda p: _sculpt_horizon_treeline(p)),
        ("tex_foliage_cards_atlas.png", lambda p: _sculpt_foliage_cards_atlas(p)),
    ]


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Deterministic HD-2D 128x128 Surface Texture & Sprite Normal-Map Baker"
    )
    parser.add_argument(
        "--incremental",
        action="store_true",
        help="Skip textures/normals whose outputs are newer than their inputs",
    )
    parser.add_argument(
        "--textures-only",
        action="store_true",
        help="Only bake surface textures",
    )
    parser.add_argument(
        "--normals-only",
        action="store_true",
        help="Only bake sprite normal maps",
    )
    parser.add_argument(
        "--filter",
        default="",
        help="Comma-separated substring filter on output filename",
    )
    parser.add_argument(
        "--out-dir",
        default="",
        help="Optional custom output directory (writes textures into <out-dir>/textures or directly when --textures-only, without touching assets/hd2d/)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List textures/normals that would be baked without writing any files",
    )
    args = parser.parse_args()
    filters = [f.strip().lower() for f in args.filter.split(",") if f.strip()]
    script_mtime = Path(__file__).stat().st_mtime

    def _matches(name: str) -> bool:
        if not filters:
            return True
        low = name.lower()
        return any(f in low for f in filters)

    if args.out_dir:
        custom_root = Path(args.out_dir).resolve()
        tex_out_dir = custom_root if args.textures_only else (custom_root / "textures")
        norm_out_dir = custom_root if args.normals_only else (custom_root / "normals")
    else:
        tex_out_dir = TEX_OUT_DIR
        norm_out_dir = NORM_OUT_DIR

    if not args.dry_run:
        if not args.normals_only:
            tex_out_dir.mkdir(parents=True, exist_ok=True)
        if not args.textures_only:
            norm_out_dir.mkdir(parents=True, exist_ok=True)

    tex_specs = get_texture_specs()

    tex_count = 0
    tex_skipped = 0
    if not args.normals_only:
        for fname, fn in tex_specs:
            if not _matches(fname):
                continue
            out_p = tex_out_dir / fname
            if args.incremental and out_p.exists() and out_p.stat().st_mtime >= script_mtime:
                tex_skipped += 1
                continue
            if args.dry_run:
                print(f"[DRY-RUN] texture -> {out_p}")
            else:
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
            out_n = norm_out_dir / f"{p.stem}_n.png"
            if args.incremental and out_n.exists():
                src_t = max(p.stat().st_mtime, script_mtime)
                if out_n.stat().st_mtime >= src_t:
                    norm_skipped += 1
                    continue
            if args.dry_run:
                print(f"[DRY-RUN] normal  -> {out_n}")
            else:
                _bake_sprite_normal(p, out_n)
            norm_count += 1

    tag = "HD2D_FORGE_DRY_RUN" if args.dry_run else "HD2D_FORGE_DONE"
    if args.incremental or args.textures_only or args.normals_only or filters or args.out_dir or args.dry_run:
        print(
            f"{tag} textures={tex_count} (skipped={tex_skipped}) "
            f"normals={norm_count} (skipped={norm_skipped})"
        )
    else:
        print(f"{tag} textures={tex_count} normals={norm_count}")


if __name__ == "__main__":
    main()
