"""Deterministic 1024x1024 stylized semi-realistic medieval Flemish PBR texture generator & material factory.

Generates rich, painterly-yet-grounded Albedo / Roughness / Normal PNG triplets (and RGBA alpha-cutout
textures for stylized foliage leaf cards & ivy) into `.tmp/textures/` and copies ground/environment
textures to `assets/models/village_poc/textures/` for Godot terrain & foliage shaders.

All materials are 100% Godot 4 glTF-safe Principled BSDF graphs using packed ShaderNodeTexImage nodes
only (plus optional glTF-native Vertex Color AO multiply).
"""

from __future__ import annotations

import os
import shutil
import struct
import zlib
import numpy as np
import bpy


# ---------------------------------------------------------------------------
# Fast pure-NumPy PNG writers (RGB8 and RGBA8) — zero external PIL dependency
# ---------------------------------------------------------------------------

def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)


def write_png_rgb(filepath: str, rgb: np.ndarray) -> None:
    """Write an (H, W, 3) uint8 RGB array to a PNG file."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    h, w, c = rgb.shape
    assert c == 3
    raw_rows = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 2, 0, 0, 0)
    idat = zlib.compress(raw_rows, level=5)
    with open(filepath, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


def write_png_rgba(filepath: str, rgba: np.ndarray) -> None:
    """Write an (H, W, 4) uint8 RGBA array to a PNG file."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    h, w, c = rgba.shape
    assert c == 4
    raw_rows = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 6, 0, 0, 0)
    idat = zlib.compress(raw_rows, level=5)
    with open(filepath, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


def write_png_gray(filepath: str, gray: np.ndarray) -> None:
    """Write an (H, W) uint8 grayscale array as RGB PNG."""
    rgb = np.stack([gray, gray, gray], axis=-1)
    write_png_rgb(filepath, rgb)


# ---------------------------------------------------------------------------
# Seamless tileable procedural noise & height-to-normal helpers
# ---------------------------------------------------------------------------

def _tileable_fbm(
    size: int,
    seed: int,
    octaves: list[tuple[int, float]],
    stretch_x: float = 1.0,
    stretch_y: float = 1.0,
) -> np.ndarray:
    """Generate seamless tileable 2D FBM in [0, 1] with optional anisotropic frequency stretch."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    for freq, weight in octaves:
        fx_n = max(1, int(round(freq * stretch_x)))
        fy_n = max(1, int(round(freq * stretch_y)))
        grid = rng.random((fy_n, fx_n), dtype=np.float32)
        fx = (xx * fx_n) % fx_n
        fy = (yy * fy_n) % fy_n
        x0 = np.floor(fx).astype(np.int32) % fx_n
        y0 = np.floor(fy).astype(np.int32) % fy_n
        x1 = (x0 + 1) % fx_n
        y1 = (y0 + 1) % fy_n
        tx = fx - np.floor(fx)
        ty = fy - np.floor(fy)
        sx = tx * tx * (3.0 - 2.0 * tx)
        sy = ty * ty * (3.0 - 2.0 * ty)
        c00 = grid[y0, x0]
        c10 = grid[y0, x1]
        c01 = grid[y1, x0]
        c11 = grid[y1, x1]
        nx0 = c00 * (1.0 - sx) + c10 * sx
        nx1 = c01 * (1.0 - sx) + c11 * sx
        val = nx0 * (1.0 - sy) + nx1 * sy
        acc += val * weight
        weight_sum += weight
    return np.clip(acc / max(weight_sum, 1e-6), 0.0, 1.0)


def _height_to_normal(height: np.ndarray, strength: float = 2.4) -> np.ndarray:
    """Convert seamless [0,1] heightmap to tangent-space RGB uint8 normal map."""
    dx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    dy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(height, dtype=np.float32)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= length
    ny /= length
    nz /= length
    r = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    g = np.clip(((-ny) * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    b = np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    return np.stack([r, g, b], axis=-1)


def _lerp_color(c0: tuple[float, float, float], c1: tuple[float, float, float], t: np.ndarray) -> np.ndarray:
    t3 = np.clip(t, 0.0, 1.0)[..., None]
    a = np.array(c0, dtype=np.float32)[None, None, :]
    b = np.array(c1, dtype=np.float32)[None, None, :]
    return np.clip((a * (1.0 - t3) + b * t3) * 255.0, 0, 255).astype(np.uint8)


def _blend_rgb(rgb0: np.ndarray, rgb1: np.ndarray, mask: np.ndarray) -> np.ndarray:
    m = np.clip(mask, 0.0, 1.0)[..., None]
    return np.clip(rgb0.astype(np.float32) * (1.0 - m) + rgb1.astype(np.float32) * m, 0, 255).astype(np.uint8)


def _generate_leaf_cluster_rgba(size: int, seed: int = 1201, palette_mode: str = "oak") -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Generate a crisp painterly stylized spray of 60+ distinct small oak/ivy leaves with airy sky gaps."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    cx = xx - 0.5
    cy = yy - 0.5

    alpha = np.zeros((size, size), dtype=np.float32)
    height = np.zeros((size, size), dtype=np.float32)
    tone = np.zeros((size, size), dtype=np.float32)
    vein = np.zeros((size, size), dtype=np.float32)

    # 5 organic sub-sprigs grouped in a natural airy silhouette (never a solid giant blob)
    sub_centers = [
        (0.00, 0.02, 0.14),
        (-0.20, 0.12, 0.12),
        (0.21, 0.10, 0.12),
        (-0.14, -0.17, 0.12),
        (0.16, -0.15, 0.12),
        (0.01, 0.23, 0.11),
    ]
    leaves_per_sub = 13 if palette_mode == "oak" else 11
    idx_total = 0
    total_leaves = len(sub_centers) * leaves_per_sub

    for scx, scy, srad in sub_centers:
        for i in range(leaves_per_sub):
            idx_total += 1
            ang = (i / float(leaves_per_sub)) * np.pi * 2.0 + rng.uniform(-0.32, 0.32)
            r_dist = rng.uniform(0.01, srad)
            lx = scx + r_dist * np.cos(ang)
            ly = scy + r_dist * np.sin(ang)
            rot = ang + rng.uniform(-0.55, 0.55)
            ca, sa = np.cos(rot), np.sin(rot)
            rx = (cx - lx) * ca + (cy - ly) * sa
            ry = -(cx - lx) * sa + (cy - ly) * ca

            leaf_len = rng.uniform(0.062, 0.098) if palette_mode == "oak" else rng.uniform(0.054, 0.086)
            leaf_wid = leaf_len * rng.uniform(0.46, 0.64)

            u = rx / leaf_len
            v = ry / leaf_wid
            # Crisp oak-leaf scalloped silhouette
            lobe = 1.0 + 0.18 * np.sin(u * 12.0) * np.clip(1.0 - u * u, 0.0, 1.0)
            dist = np.sqrt((u * u) + (v / np.maximum(lobe, 0.45)) ** 2)
            tip_pinch = np.clip(1.0 - np.maximum(0.0, u - 0.10) * 0.40, 0.50, 1.0)
            leaf_sdf = dist / tip_pinch
            mask = leaf_sdf < 1.0

            # Distinct per-leaf value contrast (creates rich sunlit dappling across the crown!)
            leaf_tone = np.clip(
                0.20 + 0.46 * (ly + 0.45) + rng.uniform(-0.22, 0.28) + 0.16 * (1.0 - leaf_sdf),
                0.0,
                1.0,
            )
            leaf_h = np.clip((1.0 - leaf_sdf) * 0.72 + 0.28 * (idx_total / float(total_leaves)), 0.0, 1.0)
            midrib = np.exp(-((v * 8.0) ** 2)) * np.clip(1.0 - np.abs(u), 0.0, 1.0)

            alpha = np.where(mask, 1.0, alpha)
            tone = np.where(mask, leaf_tone, tone)
            height = np.where(mask, leaf_h, height)
            vein = np.where(mask, midrib, vein)

    n_detail = _tileable_fbm(size, seed + 5, [(16, 0.5), (48, 0.5)])
    if palette_mode == "ivy":
        dark_col = (0.10, 0.21, 0.08)
        mid_col = (0.21, 0.35, 0.13)
        tip_col = (0.37, 0.49, 0.19)
    else:
        dark_col = (0.11, 0.20, 0.07)
        mid_col = (0.26, 0.38, 0.14)
        tip_col = (0.50, 0.58, 0.21)

    t_val = np.clip(tone * 0.84 + n_detail * 0.16 + vein * 0.10, 0.0, 1.0)
    low_rgb = _lerp_color(dark_col, mid_col, np.clip(t_val * 2.0, 0.0, 1.0))
    high_rgb = _lerp_color(mid_col, tip_col, np.clip((t_val - 0.5) * 2.0, 0.0, 1.0))
    final_rgb = np.where((t_val > 0.5)[..., None], high_rgb, low_rgb)

    # Dilate leaf RGB into transparent margin so mipmapping never bleeds black fringes!
    for _ in range(4):
        empty = alpha < 0.5
        shifted = (
            np.roll(final_rgb, 1, axis=0).astype(np.float32) * (np.roll(alpha, 1, axis=0) > 0.5)[..., None]
            + np.roll(final_rgb, -1, axis=0).astype(np.float32) * (np.roll(alpha, -1, axis=0) > 0.5)[..., None]
            + np.roll(final_rgb, 1, axis=1).astype(np.float32) * (np.roll(alpha, 1, axis=1) > 0.5)[..., None]
            + np.roll(final_rgb, -1, axis=1).astype(np.float32) * (np.roll(alpha, -1, axis=1) > 0.5)[..., None]
        )
        cnt = (
            (np.roll(alpha, 1, axis=0) > 0.5).astype(np.float32)
            + (np.roll(alpha, -1, axis=0) > 0.5).astype(np.float32)
            + (np.roll(alpha, 1, axis=1) > 0.5).astype(np.float32)
            + (np.roll(alpha, -1, axis=1) > 0.5).astype(np.float32)
        )
        fill_mask = empty & (cnt > 0.0)
        avg_col = np.clip(shifted / np.maximum(cnt[..., None], 1.0), 0, 255).astype(np.uint8)
        final_rgb = np.where(fill_mask[..., None], avg_col, final_rgb)

    # Fill any remaining outer pixels with deep olive green so distant mip levels stay lush green
    bg_fill = np.array([int(mid_col[0] * 255), int(mid_col[1] * 255), int(mid_col[2] * 255)], dtype=np.uint8)
    still_black = (final_rgb.sum(axis=-1) == 0)
    final_rgb = np.where(still_black[..., None], bg_fill[None, None, :], final_rgb)

    a_u8 = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    rgba = np.concatenate([final_rgb, a_u8[..., None]], axis=-1)
    rgh = np.clip((0.68 + (1.0 - height) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    nrm = _height_to_normal(height * 0.65 + n_detail * 0.20, 1.8)
    return rgba, rgh, nrm


def _generate_hair_card_rgba(
    size: int = 512,
    seed: int = 1501,
    style: str = "crew_brown",
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Generate realistic studio-grade RGBA alpha-cutout fibrous hair-card textures (v=0 root -> v=1 wispy tips).

    Styles:
      - `crew_brown`      : Fine short warm-brown crew/buzz cut bristles with feathered root & feathery wispy tips
      - `ribbon_brunette` : Sweeping silky chestnut-brunette hair lock ribbon splitting into tapered wispy tips
      - `beard_dark`      : Rugged short textured dark-brown facial hair / cropped hair tuft with soft cheek fade
    """
    rng = np.random.default_rng(seed)
    # Row 0 = bottom (v=0 root in Blender UV after flip? Wait: write_png_rgba writes row 0 at TOP of PNG!)
    # In Blender UV: v=0 is BOTTOM of image (row size-1), v=1 is TOP of image (row 0)!
    yy_img, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    vv = 1.0 - yy_img  # v=0 at bottom (root), v=1 at top (tip)!

    alpha = np.zeros((size, size), dtype=np.float32)
    height = np.zeros((size, size), dtype=np.float32)
    tone = np.zeros((size, size), dtype=np.float32)
    strand_id = np.zeros((size, size), dtype=np.float32)

    if style == "crew_brown":
        n_strands = 92
        dark_col = (0.14, 0.095, 0.062)
        mid_col = (0.31, 0.22, 0.145)
        tip_col = (0.48, 0.36, 0.24)
        base_rgh = 0.56
    elif style == "ribbon_brunette":
        n_strands = 105
        dark_col = (0.11, 0.068, 0.044)
        mid_col = (0.26, 0.165, 0.105)
        tip_col = (0.43, 0.295, 0.19)
        base_rgh = 0.44
    else:  # beard_dark
        n_strands = 88
        dark_col = (0.08, 0.055, 0.042)
        mid_col = (0.19, 0.135, 0.098)
        tip_col = (0.33, 0.24, 0.17)
        base_rgh = 0.60

    for i in range(n_strands):
        frac = (i + 0.5) / float(n_strands)
        if style == "crew_brown":
            u0 = 0.07 + frac * 0.86 + rng.uniform(-0.015, 0.015)
            # Soft arched bristle tuft silhouette (shorter at card edges, fuller in middle)
            edge_arch = 1.0 - ((u0 - 0.5) * 1.95) ** 2
            v_start = max(0.0, rng.uniform(0.00, 0.14) + (1.0 - max(0.0, edge_arch)) * 0.10)
            v_end = np.clip(0.54 + 0.38 * max(0.0, edge_arch) + rng.uniform(-0.14, 0.10), 0.32, 0.985)
            wave_amp = rng.uniform(0.006, 0.022)
            wave_freq = rng.uniform(2.5, 5.5)
            splay = (u0 - 0.5) * rng.uniform(0.04, 0.14)
            base_w = rng.uniform(0.009, 0.017)
        elif style == "ribbon_brunette":
            # Group into 3 soft sub-locks near tips so the ends look feathery & separated!
            sub_idx = i % 3
            sub_center = (0.24, 0.50, 0.76)[sub_idx]
            u0 = 0.09 + frac * 0.82 + rng.uniform(-0.012, 0.012)
            v_start = rng.uniform(0.0, 0.04)
            edge_arch = 1.0 - ((u0 - 0.5) * 1.85) ** 2
            v_end = np.clip(0.68 + 0.28 * max(0.0, edge_arch) + rng.uniform(-0.16, 0.06), 0.45, 0.99)
            wave_amp = rng.uniform(0.010, 0.026)
            wave_freq = rng.uniform(3.0, 5.0)
            # Gently pull strands slightly toward their sub-lock tip
            splay = (sub_center - u0) * rng.uniform(0.18, 0.38)
            base_w = rng.uniform(0.009, 0.016)
        else:  # beard_dark
            u0 = 0.08 + frac * 0.84 + rng.uniform(-0.016, 0.016)
            edge_arch = 1.0 - ((u0 - 0.5) * 1.92) ** 2
            v_start = rng.uniform(0.00, 0.18) + (1.0 - max(0.0, edge_arch)) * 0.08
            v_end = np.clip(0.56 + 0.38 * max(0.0, edge_arch) + rng.uniform(-0.16, 0.09), 0.34, 0.985)
            wave_amp = rng.uniform(0.014, 0.032)
            wave_freq = rng.uniform(4.5, 8.5)
            splay = (u0 - 0.5) * rng.uniform(-0.12, 0.10)
            base_w = rng.uniform(0.009, 0.017)

        phase = rng.uniform(0.0, np.pi * 2.0)
        t_len = np.clip((vv - v_start) / max(v_end - v_start, 0.05), 0.0, 1.0)
        in_span = (vv >= v_start) & (vv <= v_end)

        # Strand centerline curving smoothly from root to tip
        u_curve = u0 + splay * (t_len ** 1.4) + wave_amp * np.sin(t_len * wave_freq + phase) * (0.25 + 0.75 * t_len)
        # Taper softly at root (for feathered hairline!) and sharply to a fine bristle tip
        root_taper = np.clip(t_len * 5.5 + (0.45 if style == "ribbon_brunette" else 0.15), 0.25, 1.0)
        tip_taper = np.clip((1.0 - t_len) * 2.4, 0.06, 1.0) ** 0.78
        w = base_w * root_taper * tip_taper

        du = np.abs(xx - u_curve) / np.maximum(w, 1e-4)
        mask = in_span & (du < 1.0)
        profile = np.sqrt(np.clip(1.0 - du * du, 0.0, 1.0))

        # Per-strand shade + root-to-tip warmth (darker near roots, brighter warm sheen mid-to-tip!)
        s_var = rng.uniform(-0.22, 0.24)
        s_tone = np.clip(0.18 + 0.52 * (t_len ** 0.85) + 0.18 * profile + s_var, 0.0, 1.0)
        # Slight depth layering so overlapping strands have crisp normal separation
        s_h = np.clip(profile * 0.65 + (i / float(n_strands)) * 0.35, 0.0, 1.0)

        # Smooth antialiased alpha edge at very outer fiber rim
        s_alpha = np.where(mask, np.clip((1.0 - du) * 3.0, 0.0, 1.0), 0.0)
        take = s_alpha > (alpha * 0.55)
        alpha = np.maximum(alpha, s_alpha)
        tone = np.where(mask & take, s_tone, tone)
        height = np.where(mask & take, s_h, height)
        strand_id = np.where(mask & take, frac, strand_id)

    # Subtle micro-fiber highlight grain along hair direction
    n_fine = _tileable_fbm(size, seed + 17, [(24, 0.5), (72, 0.5)], stretch_x=3.5, stretch_y=0.5)
    t_val = np.clip(tone * 0.88 + n_fine * 0.12, 0.0, 1.0)
    low_rgb = _lerp_color(dark_col, mid_col, np.clip(t_val * 2.0, 0.0, 1.0))
    high_rgb = _lerp_color(mid_col, tip_col, np.clip((t_val - 0.5) * 2.0, 0.0, 1.0))
    final_rgb = np.where((t_val > 0.5)[..., None], high_rgb, low_rgb)

    # Dilate hair RGB cleanly into transparent margins so mipmapping NEVER creates dark fringes!
    for _ in range(5):
        empty = alpha < 0.35
        shifted = (
            np.roll(final_rgb, 1, axis=0).astype(np.float32) * (np.roll(alpha, 1, axis=0) >= 0.35)[..., None]
            + np.roll(final_rgb, -1, axis=0).astype(np.float32) * (np.roll(alpha, -1, axis=0) >= 0.35)[..., None]
            + np.roll(final_rgb, 1, axis=1).astype(np.float32) * (np.roll(alpha, 1, axis=1) >= 0.35)[..., None]
            + np.roll(final_rgb, -1, axis=1).astype(np.float32) * (np.roll(alpha, -1, axis=1) >= 0.35)[..., None]
        )
        cnt = (
            (np.roll(alpha, 1, axis=0) >= 0.35).astype(np.float32)
            + (np.roll(alpha, -1, axis=0) >= 0.35).astype(np.float32)
            + (np.roll(alpha, 1, axis=1) >= 0.35).astype(np.float32)
            + (np.roll(alpha, -1, axis=1) >= 0.35).astype(np.float32)
        )
        fill_mask = empty & (cnt > 0.0)
        avg_col = np.clip(shifted / np.maximum(cnt[..., None], 1.0), 0, 255).astype(np.uint8)
        final_rgb = np.where(fill_mask[..., None], avg_col, final_rgb)

    bg_fill = np.array([int(mid_col[0] * 255), int(mid_col[1] * 255), int(mid_col[2] * 255)], dtype=np.uint8)
    still_black = final_rgb.sum(axis=-1) == 0
    final_rgb = np.where(still_black[..., None], bg_fill[None, None, :], final_rgb)

    a_u8 = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    rgba = np.concatenate([final_rgb, a_u8[..., None]], axis=-1)
    # Glossy hair highlight band along mid-shaft + softer matte roots/tips
    sheen_band = np.exp(-(((vv - 0.52) * 3.2) ** 2)) * 0.14
    rgh = np.clip((base_rgh + (1.0 - height) * 0.24 - sheen_band) * 255.0, 0, 255).astype(np.uint8)
    nrm = _height_to_normal(height * 0.78 + n_fine * 0.22, 2.8)
    return rgba, rgh, nrm


# ---------------------------------------------------------------------------
# 16 High-Craft Stylized Semi-Realistic Medieval PBR Textures (1024x1024)
# ---------------------------------------------------------------------------

def generate_all_textures(
    tex_dir: str,
    godot_ground_dir: str | None = None,
    size: int = 1024,
    force: bool = True,
) -> dict[str, tuple[str, str, str]]:
    """Generate all stylized PBR texture triplets (RGB or RGBA) and sync Godot ground/foliage maps."""
    os.makedirs(tex_dir, exist_ok=True)
    all_prefixes = (
        "plaster_warm", "oak_timber", "oak_bark", "brick_flemish", "stone_masonry",
        "slate_roof", "terracotta_roof", "cobble_stone", "dirt_path", "grass_meadow",
        "iron_dark", "awning_striped", "window_leaded", "shutter_green",
        "thatch_roof", "timber_dark", "wood_planks", "limestone_dressed", "stained_glass_church",
        "dragon_obsidian", "dragon_wing_leather", "dragon_royal_gold",
        "cloth_sage_wool", "cloth_burgundy_wool", "cloth_crimson_wool", "cloth_slate_wool",
        "cloth_linen_cream", "leather_saddle", "leather_boot_dark", "steel_forged",
        "hair_brown_short", "hair_dark_strands", "skin_warm",
        "leaf_cluster_oak", "leaf_cluster_ivy",
        "hair_card_crew_brown", "hair_card_ribbon_brunette", "hair_card_beard_dark",
    )
    if not force:
        cached_paths: dict[str, tuple[str, str, str]] = {}
        all_exist = True
        for prefix in all_prefixes:
            p_alb = os.path.join(tex_dir, f"{prefix}_albedo.png")
            p_rgh = os.path.join(tex_dir, f"{prefix}_rough.png")
            p_nrm = os.path.join(tex_dir, f"{prefix}_normal.png")
            if os.path.exists(p_alb) and os.path.exists(p_rgh) and os.path.exists(p_nrm):
                cached_paths[prefix] = (p_alb, p_rgh, p_nrm)
            else:
                all_exist = False
                break
        if all_exist:
            return cached_paths
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    specs: dict[str, tuple[np.ndarray, np.ndarray, np.ndarray]] = {}

    # 1. plaster_warm: Weathered ochre-cream Flemish limewash with plaster trowel marks, stains & hairline cracks
    n_pl1 = _tileable_fbm(size, 101, [(3, 0.40), (8, 0.30), (20, 0.20), (56, 0.10)])
    n_damp = _tileable_fbm(size, 103, [(4, 0.6), (12, 0.4)], stretch_x=1.5, stretch_y=0.5)
    n_crack = _tileable_fbm(size, 104, [(10, 0.5), (28, 0.5)])
    crack_line = np.clip(1.0 - np.abs(n_crack - 0.5) * 44.0, 0.0, 1.0) * 0.45
    plaster_h = np.clip(n_pl1 * 0.85 - crack_line * 0.28 + 0.10, 0.0, 1.0)
    plaster_base = _lerp_color((0.64, 0.56, 0.43), (0.82, 0.74, 0.59), plaster_h)
    plaster_stain = _lerp_color((0.46, 0.40, 0.31), (0.58, 0.51, 0.40), n_pl1)
    stain_mask = np.clip((n_damp - 0.56) * 2.2, 0.0, 0.52) + crack_line * 0.55
    plaster_alb = _blend_rgb(plaster_base, plaster_stain, stain_mask)
    plaster_rgh = np.clip((0.82 + (1.0 - plaster_h) * 0.14) * 255.0, 0, 255).astype(np.uint8)
    specs["plaster_warm"] = (plaster_alb, plaster_rgh, _height_to_normal(plaster_h, 2.0))

    # 2. oak_timber: Rich aged dark Flemish oak beams with strong longitudinal wood grain & plank grooves
    grain_long = _tileable_fbm(size, 201, [(6, 0.35), (20, 0.35), (56, 0.30)], stretch_x=0.5, stretch_y=3.5)
    grain_fine = _tileable_fbm(size, 202, [(16, 0.5), (48, 0.5)], stretch_x=1.0, stretch_y=4.0)
    plank_y = (yy * 4.0) % 1.0
    plank_id = np.floor(yy * 4.0).astype(np.int32)
    seam = np.clip(np.minimum(plank_y, 1.0 - plank_y) * 26.0, 0.0, 1.0)
    p_shift = ((plank_id * 37) % 7) / 6.0 * 0.18
    wood_t = np.clip((grain_long * 0.55 + grain_fine * 0.35 + p_shift) * (0.35 + 0.65 * seam), 0.0, 1.0)
    oak_alb = _lerp_color((0.14, 0.09, 0.055), (0.35, 0.23, 0.14), wood_t)
    oak_rgh = np.clip((0.72 + (1.0 - wood_t) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["oak_timber"] = (oak_alb, oak_rgh, _height_to_normal(wood_t, 2.6))

    # 3. oak_bark: Deeply furrowed dark oak trunk bark with warm lichen accents
    bark_f = _tileable_fbm(size, 251, [(8, 0.4), (24, 0.35), (64, 0.25)], stretch_x=3.0, stretch_y=0.5)
    bark_ridge = np.abs(np.sin(xx * np.pi * 16.0 + bark_f * 4.5))
    bark_h = np.clip(bark_ridge * 0.62 + bark_f * 0.38, 0.0, 1.0)
    bark_base = _lerp_color((0.13, 0.095, 0.07), (0.31, 0.24, 0.18), bark_h)
    lichen_n = _tileable_fbm(size, 252, [(6, 0.6), (18, 0.4)])
    lichen_mask = np.clip((lichen_n - 0.68) * 3.5, 0.0, 0.55) * bark_h
    bark_alb = _blend_rgb(bark_base, _lerp_color((0.28, 0.33, 0.21), (0.42, 0.46, 0.30), lichen_n), lichen_mask)
    bark_rgh = np.clip((0.84 + (1.0 - bark_h) * 0.14) * 255.0, 0, 255).astype(np.uint8)
    specs["oak_bark"] = (bark_alb, bark_rgh, _height_to_normal(bark_h, 3.8))

    # 4. brick_flemish: Handmade medieval Flemish running-bond brick (dense 16x8, rich kiln variation & sandy mortar)
    rows, cols = 16.0, 8.0
    wobble = (_tileable_fbm(size, 305, [(8, 0.6), (24, 0.4)]) - 0.5) * 0.025
    by = ((yy + wobble * 0.5) * rows) % 1.0
    row_idx = np.floor((yy + wobble * 0.5) * rows).astype(np.int32)
    bx = ((xx + wobble * 0.3) * cols + (row_idx % 2) * 0.5) % 1.0
    col_idx = np.floor((xx + wobble * 0.3) * cols + (row_idx % 2) * 0.5).astype(np.int32)
    edge_y = np.minimum(by, 1.0 - by)
    edge_x = np.minimum(bx, 1.0 - bx)
    mortar_soft = np.clip(np.minimum((edge_y - 0.075) / 0.055, (edge_x - 0.038) / 0.035), 0.0, 1.0)
    brick_n = _tileable_fbm(size, 301, [(6, 0.45), (20, 0.35), (56, 0.20)])
    per_brick = ((col_idx * 73 + row_idx * 151) % 23) / 22.0
    soot_brick = ((col_idx * 41 + row_idx * 97) % 11 == 0).astype(np.float32) * 0.35
    brick_h = np.clip(mortar_soft * (0.55 + brick_n * 0.30 + per_brick * 0.15) + (1.0 - mortar_soft) * (0.14 + brick_n * 0.10), 0.0, 1.0)
    brick_col = _lerp_color((0.36, 0.18, 0.12), (0.60, 0.32, 0.20), np.clip(per_brick * 0.55 + brick_n * 0.45 - soot_brick, 0.0, 1.0))
    mortar_col = _lerp_color((0.46, 0.42, 0.35), (0.59, 0.54, 0.46), brick_n)
    brick_alb = _blend_rgb(mortar_col, brick_col, mortar_soft)
    # Subtle moss pockets
    b_moss = np.clip((_tileable_fbm(size, 309, [(5, 0.6), (14, 0.4)]) - 0.69) * 3.8, 0.0, 0.45) * (1.0 - mortar_soft * 0.5)
    brick_alb = _blend_rgb(brick_alb, _lerp_color((0.20, 0.27, 0.13), (0.31, 0.38, 0.18), brick_n), b_moss)
    brick_rgh = np.clip((0.78 + (1.0 - brick_h) * 0.17) * 255.0, 0, 255).astype(np.uint8)
    specs["brick_flemish"] = (brick_alb, brick_rgh, _height_to_normal(brick_h, 3.4))

    # 5. stone_masonry: Coursed medieval grey-ochre rubble/ashlar masonry with mossy mortar (tavern base, canal quay, bridge, well)
    s_rows, s_cols = 10.0, 6.0
    swob = (_tileable_fbm(size, 340, [(6, 0.6), (18, 0.4)]) - 0.5) * 0.06
    sy_m = ((yy + swob) * s_rows) % 1.0
    s_ri = np.floor((yy + swob) * s_rows).astype(np.int32)
    row_stretch = 0.85 + ((s_ri * 13) % 5) * 0.09
    sx_m = ((xx * row_stretch + swob * 0.7) * s_cols + (s_ri % 2) * 0.48) % 1.0
    s_ci = np.floor((xx * row_stretch + swob * 0.7) * s_cols + (s_ri % 2) * 0.48).astype(np.int32)
    s_edge = np.minimum(np.minimum(sy_m, 1.0 - sy_m) * 1.4, np.minimum(sx_m, 1.0 - sx_m))
    stone_mask = np.clip((s_edge - 0.045) / 0.055, 0.0, 1.0)
    st_n = _tileable_fbm(size, 341, [(8, 0.4), (24, 0.35), (64, 0.25)])
    st_id = ((s_ci * 59 + s_ri * 131) % 19) / 18.0
    stone_h = np.clip(stone_mask * (0.48 + 0.32 * np.sqrt(np.clip(s_edge * 3.0, 0.0, 1.0)) + 0.20 * st_n) + (1.0 - stone_mask) * 0.10, 0.0, 1.0)
    st_rgb = _lerp_color((0.28, 0.27, 0.24), (0.50, 0.47, 0.41), np.clip(st_id * 0.55 + st_n * 0.45, 0.0, 1.0))
    st_mort = _lerp_color((0.18, 0.19, 0.15), (0.31, 0.31, 0.26), st_n)
    st_alb = _blend_rgb(st_mort, st_rgb, stone_mask)
    st_moss = np.clip((_tileable_fbm(size, 345, [(4, 0.5), (12, 0.5)]) - 0.58) * 2.8, 0.0, 0.65) * (1.0 - stone_mask * 0.62)
    st_alb = _blend_rgb(st_alb, _lerp_color((0.18, 0.26, 0.11), (0.32, 0.40, 0.17), st_n), st_moss)
    st_rgh = np.clip((0.74 + (1.0 - stone_h) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["stone_masonry"] = (st_alb, st_rgh, _height_to_normal(stone_h, 3.8))

    # 6. slate_roof: Aged mottled charcoal-blue Flemish slate shingles with olive moss streaks
    sr, sc = 14.0, 10.0
    sy = (yy * sr) % 1.0
    sri = np.floor(yy * sr).astype(np.int32)
    sx = (xx * sc + (sri % 2) * 0.5) % 1.0
    sci = np.floor(xx * sc + (sri % 2) * 0.5).astype(np.int32)
    s_id = ((sci * 43 + sri * 89) % 17) / 16.0
    s_gap = np.clip(np.minimum(np.minimum(sx, 1.0 - sx) / 0.04, sy / 0.06), 0.0, 1.0)
    shingle_grad = np.clip(1.0 - sy * 0.55, 0.0, 1.0)
    sl_n = _tileable_fbm(size, 401, [(6, 0.45), (20, 0.35), (56, 0.20)])
    slate_h = np.clip(s_gap * (0.30 + shingle_grad * 0.50 + sl_n * 0.20), 0.0, 1.0)
    slate_base = _lerp_color((0.16, 0.19, 0.22), (0.31, 0.34, 0.37), np.clip(s_id * 0.55 + sl_n * 0.45, 0.0, 1.0))
    sl_moss = np.clip((_tileable_fbm(size, 405, [(5, 0.6), (16, 0.4)]) - 0.60) * 2.8, 0.0, 0.58)
    slate_alb = _blend_rgb(slate_base, _lerp_color((0.20, 0.28, 0.14), (0.33, 0.39, 0.18), sl_n), sl_moss)
    slate_alb = (slate_alb.astype(np.float32) * (0.48 + 0.52 * s_gap)[..., None]).astype(np.uint8)
    slate_rgh = np.clip((0.64 + (1.0 - slate_h) * 0.26) * 255.0, 0, 255).astype(np.uint8)
    specs["slate_roof"] = (slate_alb, slate_rgh, _height_to_normal(slate_h, 3.2))

    # 7. terracotta_roof: Mottled weathered terracotta + mixed slate-brown antique Flemish roof tiles with moss!
    tr, tc = 14.0, 12.0
    ty = (yy * tr) % 1.0
    tri = np.floor(yy * tr).astype(np.int32)
    tx = (xx * tc + (tri % 2) * 0.5) % 1.0
    tci = np.floor(xx * tc + (tri % 2) * 0.5).astype(np.int32)
    t_id = ((tci * 67 + tri * 113) % 29) / 28.0
    t_gap = np.clip(np.minimum(np.minimum(tx, 1.0 - tx) / 0.04, ty / 0.07), 0.0, 1.0)
    t_curve = np.sin(tx * np.pi) * 0.25 + (1.0 - ty) * 0.55
    t_n = _tileable_fbm(size, 501, [(6, 0.45), (18, 0.35), (48, 0.20)])
    terra_h = np.clip(t_gap * (0.20 + t_curve * 0.62 + t_n * 0.18), 0.0, 1.0)
    # Mix warm terracotta tiles with weathered dark slate-brown replacement tiles (like ref_tavern_hero!)
    warm_tile = _lerp_color((0.36, 0.18, 0.12), (0.58, 0.30, 0.19), np.clip(t_id * 0.65 + t_n * 0.35, 0.0, 1.0))
    aged_tile = _lerp_color((0.23, 0.22, 0.21), (0.37, 0.33, 0.29), t_n)
    is_aged = (((tci * 31 + tri * 71) % 7) == 0).astype(np.float32) * 0.85
    terra_base = _blend_rgb(warm_tile, aged_tile, is_aged)
    t_moss = np.clip((_tileable_fbm(size, 506, [(5, 0.6), (14, 0.4)]) - 0.62) * 3.0, 0.0, 0.62)
    terra_alb = _blend_rgb(terra_base, _lerp_color((0.22, 0.29, 0.13), (0.34, 0.41, 0.18), t_n), t_moss)
    terra_alb = (terra_alb.astype(np.float32) * (0.45 + 0.55 * t_gap)[..., None]).astype(np.uint8)
    terra_rgh = np.clip((0.70 + (1.0 - terra_h) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["terracotta_roof"] = (terra_alb, terra_rgh, _height_to_normal(terra_h, 3.4))

    # 8. cobble_stone: Dense small rounded rectangular BLUE-SLATE Belgian setts (matching Bruges HD-2D & canon!)
    c_rows, c_cols = 18.0, 12.0
    cwob = (_tileable_fbm(size, 605, [(6, 0.6), (18, 0.4)]) - 0.5) * 0.022
    cy_c = ((yy + cwob) * c_rows) % 1.0
    c_ri = np.floor((yy + cwob) * c_rows).astype(np.int32)
    cx_c = ((xx + cwob * 0.8) * c_cols + (c_ri % 2) * 0.48 + ((c_ri * 17) % 5) * 0.05) % 1.0
    c_ci = np.floor((xx + cwob * 0.8) * c_cols + (c_ri % 2) * 0.48 + ((c_ri * 17) % 5) * 0.05).astype(np.int32)
    dx_s = np.maximum(np.abs(cx_c - 0.5) - 0.34, 0.0)
    dy_s = np.maximum(np.abs(cy_c - 0.5) - 0.30, 0.0)
    corner_d = np.sqrt(dx_s * dx_s + dy_s * dy_s)
    sett_mask = np.clip((0.14 - corner_d) / 0.075, 0.0, 1.0)
    sett_dome = np.clip(1.0 - ((cx_c - 0.5) ** 2 * 2.1 + (cy_c - 0.5) ** 2 * 2.4), 0.0, 1.0)
    c_n = _tileable_fbm(size, 602, [(8, 0.4), (24, 0.35), (64, 0.25)])
    c_id = ((c_ci * 47 + c_ri * 109) % 23) / 22.0
    cobble_h = np.clip(sett_mask * (0.38 + sett_dome * 0.44 + c_n * 0.18) + (1.0 - sett_mask) * (0.08 + c_n * 0.08), 0.0, 1.0)
    # Canonical Flanders blue-grey porphyry Belgian setts with warm taupe variation
    stone_slate = _lerp_color((0.24, 0.27, 0.31), (0.44, 0.47, 0.50), np.clip(c_id * 0.55 + c_n * 0.45, 0.0, 1.0))
    stone_warm = _lerp_color((0.34, 0.32, 0.29), (0.48, 0.45, 0.40), c_n)
    warm_mix = (((c_ci * 29 + c_ri * 53) % 5) == 0).astype(np.float32) * 0.55
    stone_final = _blend_rgb(stone_slate, stone_warm, warm_mix)
    crevice_dirt = _lerp_color((0.14, 0.15, 0.14), (0.23, 0.22, 0.19), c_n)
    cobble_alb = _blend_rgb(crevice_dirt, stone_final, sett_mask)
    c_moss = np.clip((_tileable_fbm(size, 608, [(5, 0.6), (14, 0.4)]) - 0.55) * 2.8, 0.0, 0.65) * (1.0 - sett_mask * 0.80)
    cobble_alb = _blend_rgb(cobble_alb, _lerp_color((0.17, 0.25, 0.11), (0.29, 0.37, 0.16), c_n), c_moss)
    cobble_rgh = np.clip((0.64 + (1.0 - sett_dome * sett_mask) * 0.28) * 255.0, 0, 255).astype(np.uint8)
    specs["cobble_stone"] = (cobble_alb, cobble_rgh, _height_to_normal(cobble_h, 3.6))

    # 9. dirt_path: Warm trodden medieval dirt lane with tiny pebbles & organic soil variation
    d_n1 = _tileable_fbm(size, 651, [(4, 0.40), (12, 0.35), (36, 0.25)])
    d_peb = _tileable_fbm(size, 652, [(28, 0.5), (72, 0.5)])
    peb_mask = np.clip((d_peb - 0.68) * 4.0, 0.0, 1.0)
    dirt_h = np.clip(d_n1 * 0.65 + peb_mask * 0.35, 0.0, 1.0)
    dirt_base = _lerp_color((0.28, 0.22, 0.15), (0.48, 0.39, 0.28), d_n1)
    dirt_alb = _blend_rgb(dirt_base, _lerp_color((0.38, 0.35, 0.31), (0.52, 0.49, 0.43), d_peb), peb_mask * 0.65)
    dirt_rgh = np.clip((0.86 + (1.0 - dirt_h) * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["dirt_path"] = (dirt_alb, dirt_rgh, _height_to_normal(dirt_h, 2.2))

    # 10. grass_meadow: Rich muted olive-meadow Flanders grass with dry straw wisps & clover patches
    g_n1 = _tileable_fbm(size, 701, [(3, 0.40), (10, 0.35), (28, 0.25)])
    g_blades = _tileable_fbm(size, 702, [(24, 0.5), (72, 0.5)], stretch_x=1.5, stretch_y=0.7)
    grass_h = np.clip(g_n1 * 0.55 + g_blades * 0.45, 0.0, 1.0)
    grass_base = _lerp_color((0.16, 0.23, 0.10), (0.33, 0.41, 0.17), grass_h)
    dry_mask = np.clip((g_n1 - 0.62) * 2.4, 0.0, 0.45)
    grass_alb = _blend_rgb(grass_base, _lerp_color((0.38, 0.36, 0.20), (0.48, 0.44, 0.25), g_blades), dry_mask)
    grass_rgh = np.clip((0.86 + (1.0 - grass_h) * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["grass_meadow"] = (grass_alb, grass_rgh, _height_to_normal(grass_h, 1.8))

    # 11. iron_dark: Forged charcoal wrought iron with subtle hammered dimples & warm rust dust
    iron_n = _tileable_fbm(size, 801, [(8, 0.4), (24, 0.4), (64, 0.2)])
    iron_base = _lerp_color((0.09, 0.095, 0.11), (0.21, 0.22, 0.24), iron_n)
    rust_m = np.clip((_tileable_fbm(size, 805, [(6, 0.6), (18, 0.4)]) - 0.68) * 3.0, 0.0, 0.45)
    iron_alb = _blend_rgb(iron_base, _lerp_color((0.26, 0.14, 0.08), (0.36, 0.20, 0.10), iron_n), rust_m)
    iron_rgh = np.clip((0.34 + (1.0 - iron_n) * 0.26 + rust_m * 0.35) * 255.0, 0, 255).astype(np.uint8)
    specs["iron_dark"] = (iron_alb, iron_rgh, _height_to_normal(iron_n, 2.2))

    # 12. awning_striped: Weathered muted crimson, ochre & linen striped Flemish market canvas
    stripe_phase = (xx * 6.0) % 1.0
    weave = _tileable_fbm(size, 901, [(24, 0.5), (72, 0.5)])
    wear = _tileable_fbm(size, 902, [(5, 0.6), (14, 0.4)])
    col_crimson = _lerp_color((0.38, 0.12, 0.11), (0.50, 0.17, 0.14), weave)
    col_linen = _lerp_color((0.64, 0.58, 0.45), (0.76, 0.70, 0.56), weave)
    col_ochre = _lerp_color((0.52, 0.39, 0.18), (0.64, 0.49, 0.24), weave)
    awning_alb = np.where((stripe_phase < 0.34)[..., None], col_crimson, np.where((stripe_phase < 0.68)[..., None], col_linen, col_ochre))
    awning_alb = _blend_rgb(awning_alb, _lerp_color((0.32, 0.28, 0.22), (0.45, 0.40, 0.32), weave), np.clip((wear - 0.62) * 1.5, 0.0, 0.28))
    awning_rgh = np.clip((0.86 + weave * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["awning_striped"] = (awning_alb, awning_rgh, _height_to_normal(weave, 1.3))

    # 13. window_leaded: Warm 4-pane medieval Flemish timber-mullion glass with subtle candlelit amber glow (NEVER blinding white!)
    mullion_v = (np.abs(xx - 0.5) < 0.042) | (xx < 0.045) | (xx > 0.955)
    mullion_h = (np.abs(yy - 0.5) < 0.042) | (yy < 0.045) | (yy > 0.955)
    diag1 = np.abs(((xx + yy) * 6.0) % 1.0 - 0.5)
    diag2 = np.abs(((xx - yy + 2.0) * 6.0) % 1.0 - 0.5)
    lead_mask = (diag1 < 0.028) | (diag2 < 0.028)
    wood_frame = mullion_v | mullion_h
    win_n = _tileable_fbm(size, 951, [(8, 0.5), (24, 0.5)])
    # Soft warm interior amber glow strongest near pane centers, shaded near frames
    px = np.abs((xx * 2.0) % 1.0 - 0.5) * 2.0
    py = np.abs((yy * 2.0) % 1.0 - 0.5) * 2.0
    pane_rad = np.sqrt(px * px + py * py)
    warm_core = np.clip(1.0 - pane_rad * 0.72, 0.0, 1.0)
    glass_col = _lerp_color((0.20, 0.14, 0.08), (0.72, 0.48, 0.20), np.clip(warm_core * 0.78 + win_n * 0.22, 0.0, 1.0))
    lead_col = _lerp_color((0.10, 0.08, 0.06), (0.16, 0.13, 0.10), win_n)
    frame_col = _lerp_color((0.14, 0.09, 0.055), (0.24, 0.16, 0.10), win_n)
    win_alb = np.where(wood_frame[..., None], frame_col, np.where(lead_mask[..., None], lead_col, glass_col))
    win_rgh = np.where(wood_frame, 210, np.where(lead_mask, 165, np.clip((0.18 + win_n * 0.14) * 255.0, 0, 255).astype(np.uint8)))
    win_h = np.where(wood_frame, 0.92, np.where(lead_mask, 0.55, 0.28 + win_n * 0.10))
    specs["window_leaded"] = (win_alb, win_rgh, _height_to_normal(win_h, 2.2))

    # 13b. shutter_green: Canonical weathered Flemish forest-green painted plank shutters
    sh_grain = _tileable_fbm(size, 961, [(6, 0.4), (20, 0.35), (56, 0.25)], stretch_x=3.5, stretch_y=0.6)
    sh_plank = (xx * 4.0) % 1.0
    sh_seam = np.clip(np.minimum(sh_plank, 1.0 - sh_plank) * 26.0, 0.0, 1.0)
    sh_t = np.clip(sh_grain * (0.45 + 0.55 * sh_seam), 0.0, 1.0)
    sh_alb = _lerp_color((0.10, 0.20, 0.11), (0.22, 0.36, 0.19), sh_t)
    sh_rgh = np.clip((0.72 + (1.0 - sh_t) * 0.20) * 255.0, 0, 255).astype(np.uint8)
    specs["shutter_green"] = (sh_alb, sh_rgh, _height_to_normal(sh_t, 2.4))

    # 13c. thatch_roof: Layered golden-ochre reed/straw thatch courses with horizontal drip seams
    th_fibers = _tileable_fbm(size, 971, [(12, 0.30), (36, 0.40), (96, 0.30)], stretch_x=5.2, stretch_y=0.55)
    th_weath = _tileable_fbm(size, 977, [(4, 0.55), (12, 0.45)])
    th_course = (yy * 7.0 + th_weath * 0.18) % 1.0
    th_drip = np.clip((th_course - 0.08) * 3.8, 0.0, 1.0)
    th_shadow = np.where(th_course < 0.14, 0.48 + th_course * 3.2, 0.86 + 0.14 * (1.0 - th_course))
    th_h = np.clip((th_fibers * 0.62 + th_drip * 0.26 + th_weath * 0.12) * th_shadow, 0.0, 1.0)
    th_alb = _lerp_color((0.30, 0.23, 0.11), (0.72, 0.58, 0.28), th_h)
    # Subtle mossy weathering on lower edges of thatch courses
    th_moss = np.clip((1.0 - th_course * 4.5) * (th_weath - 0.42) * 2.2, 0.0, 0.42)
    th_alb = _blend_rgb(th_alb, _lerp_color((0.20, 0.26, 0.12), (0.34, 0.40, 0.18), th_weath), th_moss)
    th_rgh = np.clip((0.86 + (1.0 - th_h) * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["thatch_roof"] = (th_alb, th_rgh, _height_to_normal(th_h, 3.6))

    # 13d. timber_dark: Aged tarred/smoked dark oak structural beam wood
    td_grain = _tileable_fbm(size, 983, [(6, 0.35), (20, 0.40), (64, 0.25)], stretch_x=0.75, stretch_y=4.8)
    td_knot = _tileable_fbm(size, 991, [(5, 0.6), (16, 0.4)])
    td_check = np.exp(-((np.abs(td_grain - 0.48) * 24.0) ** 2)) * 0.28
    td_h = np.clip(td_grain * 0.72 + td_knot * 0.28 - td_check, 0.0, 1.0)
    td_alb = _lerp_color((0.085, 0.058, 0.038), (0.24, 0.165, 0.105), td_h)
    td_rgh = np.clip((0.72 + (1.0 - td_h) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["timber_dark"] = (td_alb, td_rgh, _height_to_normal(td_h, 2.8))

    # 13e. wood_planks: Weathered medieval oak weatherboarding & floorboards with beveled seams & nail heads
    wp_rows = 8.0
    wp_ri = np.floor(yy * wp_rows).astype(np.int32)
    wp_v = (yy * wp_rows) % 1.0
    wp_seam_y = np.clip(np.minimum(wp_v, 1.0 - wp_v) * 28.0, 0.0, 1.0)
    wp_u = (xx * 2.0 + (wp_ri % 3) * 0.37) % 1.0
    wp_seam_x = np.clip(np.minimum(wp_u, 1.0 - wp_u) * 38.0, 0.0, 1.0)
    wp_grain = _tileable_fbm(size, 997, [(8, 0.35), (24, 0.40), (72, 0.25)], stretch_x=0.65, stretch_y=5.2)
    wp_board_tone = ((np.sin(wp_ri * 2.71 + 0.4) * 0.5 + 0.5) * 0.26 - 0.13)
    # Small wrought iron nail heads near plank ends
    nail_d = np.minimum(
        np.hypot((wp_u - 0.035) * 2.0, (wp_v - 0.26)),
        np.hypot((wp_u - 0.035) * 2.0, (wp_v - 0.74)),
    )
    nail_mask = (nail_d < 0.022).astype(np.float32)
    wp_h = np.clip((wp_grain * 0.78 + 0.22 + wp_board_tone) * wp_seam_y * (0.45 + 0.55 * wp_seam_x), 0.0, 1.0)
    wp_alb = _lerp_color((0.20, 0.135, 0.082), (0.46, 0.32, 0.20), wp_h)
    wp_alb = _blend_rgb(wp_alb, _lerp_color((0.08, 0.08, 0.09), (0.16, 0.16, 0.17), wp_grain), nail_mask * 0.9)
    wp_rgh = np.clip((0.70 + (1.0 - wp_h) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["wood_planks"] = (wp_alb, wp_rgh, _height_to_normal(wp_h, 3.0))

    # 13f. limestone_dressed: Pale warm-buff Brabant/Tournai dressed ashlar limestone blocks
    ls_rows = 6.0
    ls_cols = 4.0
    ls_ri = np.floor(yy * ls_rows).astype(np.int32)
    ls_v = (yy * ls_rows) % 1.0
    ls_u = (xx * ls_cols + (ls_ri % 2) * 0.5) % 1.0
    ls_bi = np.floor(xx * ls_cols + (ls_ri % 2) * 0.5).astype(np.int32)
    ls_mortar = np.clip(np.minimum(np.minimum(ls_u, 1.0 - ls_u) * 26.0, np.minimum(ls_v, 1.0 - ls_v) * 22.0), 0.0, 1.0)
    ls_n = _tileable_fbm(size, 1013, [(6, 0.45), (20, 0.35), (64, 0.20)])
    ls_block_var = (np.sin(ls_ri * 3.17 + ls_bi * 5.41) * 0.5 + 0.5) * 0.18 - 0.09
    ls_h = np.clip((0.68 + ls_n * 0.28 + ls_block_var) * (0.28 + 0.72 * ls_mortar), 0.0, 1.0)
    ls_alb = _lerp_color((0.52, 0.49, 0.42), (0.82, 0.78, 0.69), ls_h)
    ls_rgh = np.clip((0.78 + (1.0 - ls_h) * 0.16) * 255.0, 0, 255).astype(np.uint8)
    specs["limestone_dressed"] = (ls_alb, ls_rgh, _height_to_normal(ls_h, 2.5))

    # 13g. stained_glass_church: Gothic diamond-leaded amber/cobalt/ruby cathedral glass
    sg_d1 = np.abs(((xx + yy) * 8.0) % 1.0 - 0.5)
    sg_d2 = np.abs(((xx - yy + 2.0) * 8.0) % 1.0 - 0.5)
    sg_lead = (sg_d1 < 0.042) | (sg_d2 < 0.042) | (np.abs(xx - 0.5) < 0.032) | (xx < 0.04) | (xx > 0.96)
    sg_cell_a = np.floor((xx + yy) * 8.0).astype(np.int32)
    sg_cell_b = np.floor((xx - yy + 2.0) * 8.0).astype(np.int32)
    sg_idx = (sg_cell_a * 3 + sg_cell_b * 5) % 5
    sg_n = _tileable_fbm(size, 1021, [(8, 0.55), (24, 0.45)])
    sg_amber = _lerp_color((0.46, 0.28, 0.06), (0.94, 0.68, 0.22), sg_n)
    sg_cobalt = _lerp_color((0.08, 0.18, 0.48), (0.24, 0.46, 0.86), sg_n)
    sg_ruby = _lerp_color((0.42, 0.08, 0.09), (0.82, 0.20, 0.18), sg_n)
    sg_glass = np.where((sg_idx == 0)[..., None], sg_cobalt, np.where((sg_idx == 1)[..., None], sg_ruby, sg_amber))
    sg_lead_col = _lerp_color((0.07, 0.07, 0.08), (0.14, 0.13, 0.12), sg_n)
    sg_alb = np.where(sg_lead[..., None], sg_lead_col, sg_glass)
    sg_rgh = np.where(sg_lead, 175, np.clip((0.14 + sg_n * 0.12) * 255.0, 0, 255).astype(np.uint8))
    sg_h = np.where(sg_lead, 0.88, 0.26 + sg_n * 0.12)
    specs["stained_glass_church"] = (sg_alb, sg_rgh, _height_to_normal(sg_h, 2.4))

    # 14. dragon_obsidian: Bold, readable stylized overlapping obsidian dragon scales (matte-satin, ZERO black latex!)
    sc_r, sc_c = 14.0, 12.0
    scy = (yy * sc_r) % 1.0
    scri = np.floor(yy * sc_r).astype(np.int32)
    scx = (xx * sc_c + (scri % 2) * 0.5) % 1.0
    dx_sc = np.abs(scx - 0.5) * 2.0
    dy_sc = (scy - 0.12) * 1.16
    diamond = np.clip(1.0 - (dx_sc * 0.80 + np.abs(dy_sc - 0.44) * 0.92), 0.0, 1.0)
    ridge_center = np.exp(-((dx_sc * 3.8) ** 2)) * diamond * 0.28
    scale_lip = np.exp(-(((scy - 0.80) * 8.5) ** 2)) * diamond * 0.22
    dr_n = _tileable_fbm(size, 1101, [(8, 0.45), (24, 0.35), (64, 0.20)])
    scale_h = np.clip(diamond * 0.74 + ridge_center + scale_lip + dr_n * 0.14, 0.0, 1.0)
    # Matte-satin charcoal-obsidian scales (roughness 0.60-0.86 — zero rubber/vinyl shine!)
    dr_alb = _lerp_color((0.052, 0.056, 0.072), (0.215, 0.225, 0.265), np.clip(scale_h * 0.82 + dr_n * 0.18, 0.0, 1.0))
    dr_rgh = np.clip((0.60 + (1.0 - scale_h) * 0.26) * 255.0, 0, 255).astype(np.uint8)
    specs["dragon_obsidian"] = (dr_alb, dr_rgh, _height_to_normal(scale_h, 5.2))

    # 14b. dragon_wing_leather: Veined dark smoky charcoal-umber bat-wing membrane with organic stretch wrinkles!
    wl_macro = _tileable_fbm(size, 1121, [(4, 0.45), (12, 0.35), (32, 0.20)])
    wl_stretch = _tileable_fbm(size, 1129, [(6, 0.4), (20, 0.4), (60, 0.2)], stretch_x=0.55, stretch_y=3.8)
    wl_vein_a = np.exp(-((np.abs(_tileable_fbm(size, 1137, [(6, 0.5), (18, 0.5)]) - 0.5) * 18.0) ** 2))
    wl_h = np.clip(wl_macro * 0.42 + wl_stretch * 0.42 + wl_vein_a * 0.22, 0.0, 1.0)
    wl_alb = _lerp_color((0.08, 0.065, 0.075), (0.24, 0.185, 0.175), wl_h)
    wl_rgh = np.clip((0.52 + (1.0 - wl_h) * 0.32) * 255.0, 0, 255).astype(np.uint8)
    specs["dragon_wing_leather"] = (wl_alb, wl_rgh, _height_to_normal(wl_h, 3.0))

    # 14c. dragon_royal_gold: Hammered antique burnished royal-gold metallic filigree!
    rg_hammer = _tileable_fbm(size, 1147, [(10, 0.45), (28, 0.35), (72, 0.20)])
    rg_brush = _tileable_fbm(size, 1153, [(8, 0.5), (36, 0.5)], stretch_x=4.5, stretch_y=0.5)
    rg_h = np.clip(rg_hammer * 0.65 + rg_brush * 0.35, 0.0, 1.0)
    rg_alb = _lerp_color((0.56, 0.39, 0.12), (0.94, 0.76, 0.32), rg_h)
    rg_rgh = np.clip((0.20 + (1.0 - rg_h) * 0.24) * 255.0, 0, 255).astype(np.uint8)
    specs["dragon_royal_gold"] = (rg_alb, rg_rgh, _height_to_normal(rg_h, 2.0))

    # 15. Character PBR Fabric, Leather, Forged Steel, Hair & Skin Textures (512x512 crisp tiled micro-craft!)
    cs = min(size, 512)
    cyy, cxx = np.meshgrid(np.linspace(0.0, 1.0, cs, endpoint=False), np.linspace(0.0, 1.0, cs, endpoint=False), indexing="ij")
    # Woven medieval wool base pattern (herringbone/plain cross-weave + organic slub!)
    tau = np.pi * 2.0
    w_warp = 0.5 + 0.5 * np.sin(cxx * tau * 48.0)
    w_weft = 0.5 + 0.5 * np.sin(cyy * tau * 48.0 + ((np.floor(cxx * 48.0) % 2) * np.pi))
    w_slub = _tileable_fbm(cs, 1301, [(6, 0.45), (18, 0.35), (48, 0.20)])
    wool_h = np.clip((w_warp * 0.35 + w_weft * 0.35) * 0.55 + w_slub * 0.45, 0.0, 1.0)
    wool_nrm = _height_to_normal(wool_h, 2.2)
    wool_rgh = np.clip((0.76 + (1.0 - wool_h) * 0.18) * 255.0, 0, 255).astype(np.uint8)

    specs["cloth_sage_wool"] = (_lerp_color((0.12, 0.24, 0.16), (0.28, 0.44, 0.30), wool_h), wool_rgh, wool_nrm)
    specs["cloth_burgundy_wool"] = (_lerp_color((0.26, 0.08, 0.11), (0.52, 0.19, 0.24), wool_h), wool_rgh, wool_nrm)
    specs["cloth_crimson_wool"] = (_lerp_color((0.32, 0.07, 0.08), (0.60, 0.18, 0.17), wool_h), wool_rgh, wool_nrm)
    specs["cloth_slate_wool"] = (_lerp_color((0.12, 0.13, 0.15), (0.26, 0.28, 0.31), wool_h), wool_rgh, wool_nrm)

    # Fine unbleached medieval linen weave (apron, coif, cuffs, shirt)
    l_weave = 0.5 + 0.25 * np.sin(cxx * tau * 64.0) + 0.25 * np.sin(cyy * tau * 64.0)
    l_n = _tileable_fbm(cs, 1319, [(8, 0.5), (28, 0.5)])
    lin_h = np.clip(l_weave * 0.45 + l_n * 0.55, 0.0, 1.0)
    specs["cloth_linen_cream"] = (
        _lerp_color((0.68, 0.62, 0.52), (0.88, 0.84, 0.75), lin_h),
        np.clip((0.78 + (1.0 - lin_h) * 0.16) * 255.0, 0, 255).astype(np.uint8),
        _height_to_normal(lin_h, 1.6),
    )

    # Pebbled worn saddle leather & dark riding boot leather
    le_peb = _tileable_fbm(cs, 1331, [(16, 0.4), (44, 0.4), (96, 0.2)])
    le_crease = _tileable_fbm(cs, 1343, [(4, 0.5), (12, 0.5)], stretch_x=2.2, stretch_y=0.7)
    le_h = np.clip(le_peb * 0.58 + le_crease * 0.42, 0.0, 1.0)
    le_nrm = _height_to_normal(le_h, 2.8)
    specs["leather_saddle"] = (
        _lerp_color((0.20, 0.10, 0.05), (0.42, 0.24, 0.13), le_h),
        np.clip((0.46 + (1.0 - le_h) * 0.28) * 255.0, 0, 255).astype(np.uint8),
        le_nrm,
    )
    specs["leather_boot_dark"] = (
        _lerp_color((0.11, 0.07, 0.05), (0.26, 0.17, 0.12), le_h),
        np.clip((0.42 + (1.0 - le_h) * 0.30) * 255.0, 0, 255).astype(np.uint8),
        le_nrm,
    )

    # Brushed forged medieval steel (halberd blade, spearpoint, kettle helm!)
    st_brush = _tileable_fbm(cs, 1361, [(6, 0.35), (22, 0.35), (68, 0.30)], stretch_x=0.45, stretch_y=5.0)
    st_dimp = _tileable_fbm(cs, 1367, [(12, 0.6), (32, 0.4)])
    st_h = np.clip(st_brush * 0.62 + st_dimp * 0.38, 0.0, 1.0)
    specs["steel_forged"] = (
        _lerp_color((0.44, 0.48, 0.54), (0.78, 0.81, 0.86), st_h),
        np.clip((0.18 + (1.0 - st_h) * 0.26) * 255.0, 0, 255).astype(np.uint8),
        _height_to_normal(st_h, 2.0),
    )

    # Textured short hair strands (crisp buzz/crew-cut scalp stubble so under-cap blends with alpha hair cards!)
    hr_str = _tileable_fbm(cs, 1381, [(22, 0.35), (64, 0.40), (128, 0.25)], stretch_x=2.6, stretch_y=0.70)
    hr_patch = _tileable_fbm(cs, 1389, [(8, 0.5), (20, 0.5)])
    hr_h = np.clip(hr_str * 0.72 + hr_patch * 0.28, 0.0, 1.0)
    hr_nrm = _height_to_normal(hr_h, 2.8)
    hr_rgh = np.clip((0.68 + (1.0 - hr_h) * 0.20) * 255.0, 0, 255).astype(np.uint8)
    specs["hair_brown_short"] = (_lerp_color((0.18, 0.125, 0.085), (0.38, 0.275, 0.185), hr_h), hr_rgh, hr_nrm)
    specs["hair_dark_strands"] = (_lerp_color((0.11, 0.075, 0.055), (0.26, 0.18, 0.125), hr_h), hr_rgh, hr_nrm)

    # Stylized warm natural skin with subtle soft micro-texture
    sk_n = _tileable_fbm(cs, 1409, [(6, 0.45), (20, 0.35), (56, 0.20)])
    specs["skin_warm"] = (
        _lerp_color((0.77, 0.57, 0.46), (0.89, 0.71, 0.59), sk_n),
        np.clip((0.56 + (1.0 - sk_n) * 0.16) * 255.0, 0, 255).astype(np.uint8),
        _height_to_normal(sk_n, 0.55),
    )

    # 16, 17 & 18. Alpha-cutout painterly foliage leaf-cluster cards + realistic fibrous hair cards (512x512 RGBA!)
    fol_size = min(size, 512)
    specs["leaf_cluster_oak"] = _generate_leaf_cluster_rgba(fol_size, seed=1201, palette_mode="oak")
    specs["leaf_cluster_ivy"] = _generate_leaf_cluster_rgba(fol_size, seed=1209, palette_mode="ivy")
    specs["hair_card_crew_brown"] = _generate_hair_card_rgba(fol_size, seed=1501, style="crew_brown")
    specs["hair_card_ribbon_brunette"] = _generate_hair_card_rgba(fol_size, seed=1511, style="ribbon_brunette")
    specs["hair_card_beard_dark"] = _generate_hair_card_rgba(fol_size, seed=1521, style="beard_dark")

    paths: dict[str, tuple[str, str, str]] = {}
    for prefix, (alb, rgh, nrm) in specs.items():
        p_alb = os.path.join(tex_dir, f"{prefix}_albedo.png")
        p_rgh = os.path.join(tex_dir, f"{prefix}_rough.png")
        p_nrm = os.path.join(tex_dir, f"{prefix}_normal.png")
        if force or not os.path.exists(p_alb):
            if alb.shape[-1] == 4:
                write_png_rgba(p_alb, alb)
            else:
                write_png_rgb(p_alb, alb)
        if force or not os.path.exists(p_rgh):
            write_png_gray(p_rgh, rgh)
        if force or not os.path.exists(p_nrm):
            write_png_rgb(p_nrm, nrm)
        paths[prefix] = (p_alb, p_rgh, p_nrm)

    if godot_ground_dir:
        os.makedirs(godot_ground_dir, exist_ok=True)
        for ground_key in (
            "cobble_stone",
            "dirt_path",
            "grass_meadow",
            "stone_masonry",
            "brick_flemish",
            "oak_timber",
            "leaf_cluster_oak",
            "leaf_cluster_ivy",
        ):
            for src_path in paths[ground_key]:
                dst_path = os.path.join(godot_ground_dir, os.path.basename(src_path))
                shutil.copy2(src_path, dst_path)

    return paths


# ---------------------------------------------------------------------------
# Godot-Safe Blender Material Factory (Packed Textures + Vertex Color AO + Alpha Clip)
# ---------------------------------------------------------------------------

def _load_image_packed(filepath: str, colorspace: str) -> bpy.types.Image:
    name = os.path.basename(filepath)
    existing = bpy.data.images.get(name)
    if existing is not None:
        return existing
    img = bpy.data.images.load(filepath, check_existing=False)
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def make_pbr_material(
    mat_name: str,
    tex_paths: tuple[str, str, str] | None = None,
    base_color: tuple[float, float, float, float] = (0.7, 0.7, 0.7, 1.0),
    metallic: float = 0.0,
    roughness: float = 0.65,
    specular: float = 0.50,
    emission_color: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
    normal_strength: float = 0.85,
    alpha_clip: bool = False,
    alpha_threshold: float = 0.45,
    double_sided: bool = False,
    use_vertex_ao: bool = True,
) -> bpy.types.Material:
    """Create a 100% Godot glTF-compatible Principled BSDF material with optional alpha clip & vertex AO."""
    existing = bpy.data.materials.get(mat_name)
    if existing is not None:
        return existing

    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided
    if alpha_clip:
        if hasattr(mat, "blend_method"):
            mat.blend_method = "CLIP"
        if hasattr(mat, "alpha_threshold"):
            mat.alpha_threshold = alpha_threshold

    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular

    if emission_color is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    albedo_socket = None
    if tex_paths is not None:
        p_alb, p_rgh, p_nrm = tex_paths

        tex_alb = nt.nodes.new("ShaderNodeTexImage")
        tex_alb.location = (-460, 260)
        tex_alb.image = _load_image_packed(p_alb, "sRGB")
        albedo_socket = tex_alb.outputs["Color"]
        if alpha_clip:
            nt.links.new(tex_alb.outputs["Alpha"], bsdf.inputs["Alpha"])

        tex_rgh = nt.nodes.new("ShaderNodeTexImage")
        tex_rgh.location = (-460, -20)
        tex_rgh.image = _load_image_packed(p_rgh, "Non-Color")
        nt.links.new(tex_rgh.outputs["Color"], bsdf.inputs["Roughness"])

        tex_nrm = nt.nodes.new("ShaderNodeTexImage")
        tex_nrm.location = (-460, -280)
        tex_nrm.image = _load_image_packed(p_nrm, "Non-Color")
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nrm_map.location = (-160, -280)
        nrm_map.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex_nrm.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])

    # Wire glTF-native Vertex Color AO multiply (Color attribute "Col" -> Mix Multiply -> Base Color)
    if use_vertex_ao:
        vcol = nt.nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        vcol.location = (-460, 480)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.location = (-120, 280)
        mix.inputs["Factor"].default_value = 1.0
        if albedo_socket is not None:
            nt.links.new(albedo_socket, mix.inputs[6])
        else:
            mix.inputs[6].default_value = base_color
        nt.links.new(vcol.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    elif albedo_socket is not None:
        nt.links.new(albedo_socket, bsdf.inputs["Base Color"])

    return mat
