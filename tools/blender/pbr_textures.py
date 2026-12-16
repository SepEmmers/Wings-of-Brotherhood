"""Deterministic 512x512 stylized painterly PBR texture generator & material factory for Blender 4.5.

Generates seamless Albedo / Roughness / Normal PNG triplets into `.tmp/textures/` (and copies
ground textures to `assets/models/village_poc/textures/` for Godot terrain), then builds
100% Godot-safe Principled BSDF materials using packed ShaderNodeTexImage nodes only.
"""

from __future__ import annotations

import os
import shutil
import struct
import zlib
import numpy as np
import bpy


# ---------------------------------------------------------------------------
# Minimal fast pure-NumPy PNG writer (RGBA8, 8-bit) so we have zero PIL dependency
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
    idat = zlib.compress(raw_rows, level=6)
    with open(filepath, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


def write_png_gray(filepath: str, gray: np.ndarray) -> None:
    """Write an (H, W) uint8 grayscale array as RGB PNG (fast Godot/Blender import)."""
    rgb = np.stack([gray, gray, gray], axis=-1)
    write_png_rgb(filepath, rgb)


# ---------------------------------------------------------------------------
# Seamless tileable procedural noise & height-to-normal helpers
# ---------------------------------------------------------------------------

def _tileable_fbm(size: int, seed: int, octaves: list[tuple[int, float]]) -> np.ndarray:
    """Generate seamless tileable 2D FBM in [0, 1] using periodic bilinear interpolation."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    for freq, weight in octaves:
        grid = rng.random((freq, freq), dtype=np.float32)
        fx = (xx * freq) % freq
        fy = (yy * freq) % freq
        x0 = np.floor(fx).astype(np.int32) % freq
        y0 = np.floor(fy).astype(np.int32) % freq
        x1 = (x0 + 1) % freq
        y1 = (y0 + 1) % freq
        tx = fx - np.floor(fx)
        ty = fy - np.floor(fy)
        # Smoothstep interpolation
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
    out = acc / max(weight_sum, 1e-6)
    return np.clip(out, 0.0, 1.0)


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
    t3 = t[..., None]
    a = np.array(c0, dtype=np.float32)[None, None, :]
    b = np.array(c1, dtype=np.float32)[None, None, :]
    return np.clip((a * (1.0 - t3) + b * t3) * 255.0, 0, 255).astype(np.uint8)


# ---------------------------------------------------------------------------
# 11 Stylized Semi-Realistic PBR Texture Generators (512x512)
# ---------------------------------------------------------------------------

def generate_all_textures(tex_dir: str, godot_ground_dir: str | None = None, size: int = 512) -> dict[str, tuple[str, str, str]]:
    """Generate all 11 PBR texture triplets if missing, returning {prefix: (albedo, rough, normal)}."""
    os.makedirs(tex_dir, exist_ok=True)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    specs: dict[str, tuple[np.ndarray, np.ndarray, np.ndarray]] = {}

    # 1. plaster_warm: Aged Flemish limewash cream/ochre with trowel texture
    n_plaster = _tileable_fbm(size, 101, [(4, 0.45), (10, 0.35), (28, 0.20)])
    n_stroke = _tileable_fbm(size, 102, [(8, 0.5), (24, 0.5)])
    plaster_h = np.clip(n_plaster * 0.7 + n_stroke * 0.3, 0.0, 1.0)
    plaster_alb = _lerp_color((0.73, 0.65, 0.51), (0.91, 0.85, 0.72), plaster_h)
    plaster_rgh = np.clip((0.78 + (1.0 - plaster_h) * 0.16) * 255.0, 0, 255).astype(np.uint8)
    specs["plaster_warm"] = (plaster_alb, plaster_rgh, _height_to_normal(plaster_h, 1.5))

    # 2. oak_timber: Weathered oak grain + plank seam grooves
    grain = _tileable_fbm(size, 201, [(6, 0.35), (24, 0.35), (64, 0.30)])
    # Stretch along X for wood grain
    grain_x = _tileable_fbm(size, 202, [(4, 0.4), (16, 0.4), (48, 0.2)])
    plank_seam = np.abs(np.sin(yy * np.pi * 6.0))
    seam_mask = np.clip((plank_seam - 0.06) / 0.10, 0.0, 1.0)
    wood_t = np.clip((grain * 0.45 + grain_x * 0.55) * seam_mask, 0.0, 1.0)
    oak_alb = _lerp_color((0.16, 0.10, 0.06), (0.36, 0.24, 0.14), wood_t)
    oak_rgh = np.clip((0.68 + (1.0 - wood_t) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    specs["oak_timber"] = (oak_alb, oak_rgh, _height_to_normal(wood_t, 2.2))

    # 3. brick_flemish: Running-bond medieval Flemish terracotta/ochre brick
    rows = 10.0
    cols = 5.0
    by = (yy * rows) % 1.0
    row_idx = np.floor(yy * rows).astype(np.int32)
    bx = (xx * cols + (row_idx % 2) * 0.5) % 1.0
    mortar = (np.minimum(by, 1.0 - by) > 0.09) & (np.minimum(bx, 1.0 - bx) > 0.045)
    brick_var = _tileable_fbm(size, 301, [(6, 0.5), (18, 0.35), (42, 0.15)])
    per_brick = ((np.floor(xx * cols + (row_idx % 2) * 0.5).astype(np.int32) * 73 + row_idx * 151) % 17) / 16.0
    brick_h = np.where(mortar, 0.55 + brick_var * 0.35 + per_brick * 0.1, 0.12 + brick_var * 0.1)
    brick_col = _lerp_color((0.42, 0.21, 0.15), (0.64, 0.34, 0.22), np.clip(brick_var * 0.6 + per_brick * 0.4, 0.0, 1.0))
    mortar_col = _lerp_color((0.46, 0.42, 0.36), (0.58, 0.54, 0.47), brick_var)
    brick_alb = np.where(mortar[..., None], brick_col, mortar_col)
    brick_rgh = np.clip((0.76 + (1.0 - brick_h) * 0.18) * 255.0, 0, 255).astype(np.uint8)
    specs["brick_flemish"] = (brick_alb, brick_rgh, _height_to_normal(brick_h, 3.0))

    # 4. slate_roof: Overlapping dark blue-slate shingles
    s_rows = 12.0
    s_cols = 8.0
    sy = (yy * s_rows) % 1.0
    s_row_i = np.floor(yy * s_rows).astype(np.int32)
    sx = (xx * s_cols + (s_row_i % 2) * 0.5) % 1.0
    gap = (np.minimum(sx, 1.0 - sx) > 0.03) & (sy > 0.05)
    shingle_grad = np.clip(1.0 - sy * 0.65, 0.0, 1.0)
    slate_n = _tileable_fbm(size, 401, [(8, 0.5), (24, 0.5)])
    slate_h = np.where(gap, 0.35 + shingle_grad * 0.5 + slate_n * 0.15, 0.08)
    slate_alb = _lerp_color((0.13, 0.16, 0.21), (0.27, 0.31, 0.37), np.clip(slate_h, 0.0, 1.0))
    slate_rgh = np.clip((0.55 + (1.0 - slate_h) * 0.28) * 255.0, 0, 255).astype(np.uint8)
    specs["slate_roof"] = (slate_alb, slate_rgh, _height_to_normal(slate_h, 2.8))

    # 5. terracotta_roof: Curved burnt-orange Flemish roof tiles
    t_rows = 10.0
    t_cols = 10.0
    ty = (yy * t_rows) % 1.0
    tx = (xx * t_cols) % 1.0
    ridge = np.sin(tx * np.pi)
    t_noise = _tileable_fbm(size, 501, [(8, 0.6), (24, 0.4)])
    terra_h = np.clip(ridge * 0.55 + (1.0 - ty) * 0.30 + t_noise * 0.15, 0.0, 1.0)
    terra_alb = _lerp_color((0.40, 0.18, 0.11), (0.68, 0.33, 0.19), terra_h)
    terra_rgh = np.clip((0.64 + (1.0 - terra_h) * 0.24) * 255.0, 0, 255).astype(np.uint8)
    specs["terracotta_roof"] = (terra_alb, terra_rgh, _height_to_normal(terra_h, 2.9))

    # 6. cobble_stone: Rounded medieval cobbles with mossy crevices (Voronoi-like)
    rng_c = np.random.default_rng(601)
    cells = 8
    pts_x = (np.arange(cells)[None, :] + 0.2 + 0.6 * rng_c.random((cells, cells))) / cells
    pts_y = (np.arange(cells)[:, None] + 0.2 + 0.6 * rng_c.random((cells, cells))) / cells
    d1 = np.full((size, size), 999.0, dtype=np.float32)
    d2 = np.full((size, size), 999.0, dtype=np.float32)
    cell_id = np.zeros((size, size), dtype=np.float32)
    for cy in range(cells):
        for cx in range(cells):
            px = pts_x[cy, cx]
            py = pts_y[cy, cx]
            dx = np.abs(xx - px)
            dx = np.minimum(dx, 1.0 - dx)
            dy = np.abs(yy - py)
            dy = np.minimum(dy, 1.0 - dy)
            dist = np.sqrt(dx * dx + dy * dy)
            mask1 = dist < d1
            d2 = np.where(mask1, d1, np.minimum(d2, dist))
            d1 = np.where(mask1, dist, d1)
            cid = ((cy * 37 + cx * 91) % 19) / 18.0
            cell_id = np.where(mask1, cid, cell_id)
    edge = np.clip((d2 - d1) * cells * 2.2, 0.0, 1.0)
    stone_dome = np.clip(np.sqrt(edge), 0.0, 1.0)
    stone_n = _tileable_fbm(size, 602, [(12, 0.5), (36, 0.5)])
    cobble_h = np.clip(stone_dome * 0.78 + stone_n * 0.22, 0.0, 1.0)
    stone_rgb = _lerp_color((0.30, 0.29, 0.27), (0.56, 0.53, 0.47), np.clip(cell_id * 0.45 + stone_n * 0.55, 0.0, 1.0))
    crevice_rgb = _lerp_color((0.15, 0.16, 0.13), (0.24, 0.26, 0.18), stone_n)
    cobble_alb = np.where((edge > 0.16)[..., None], stone_rgb, crevice_rgb)
    cobble_rgh = np.clip((0.52 + (1.0 - stone_dome) * 0.38) * 255.0, 0, 255).astype(np.uint8)
    specs["cobble_stone"] = (cobble_alb, cobble_rgh, _height_to_normal(cobble_h, 3.6))

    # 7. grass_meadow: Stylized painterly Flanders meadow grass & clover
    g_n1 = _tileable_fbm(size, 701, [(4, 0.45), (12, 0.35), (32, 0.20)])
    g_blades = _tileable_fbm(size, 702, [(24, 0.5), (64, 0.5)])
    grass_h = np.clip(g_n1 * 0.65 + g_blades * 0.35, 0.0, 1.0)
    grass_alb = _lerp_color((0.15, 0.26, 0.11), (0.31, 0.43, 0.17), grass_h)
    grass_rgh = np.clip((0.82 + (1.0 - grass_h) * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["grass_meadow"] = (grass_alb, grass_rgh, _height_to_normal(grass_h, 1.6))

    # 8. iron_dark: Hammered wrought iron
    iron_n = _tileable_fbm(size, 801, [(8, 0.4), (24, 0.4), (56, 0.2)])
    iron_alb = _lerp_color((0.12, 0.12, 0.14), (0.26, 0.27, 0.30), iron_n)
    iron_rgh = np.clip((0.32 + (1.0 - iron_n) * 0.28) * 255.0, 0, 255).astype(np.uint8)
    specs["iron_dark"] = (iron_alb, iron_rgh, _height_to_normal(iron_n, 2.0))

    # 9. awning_striped: Crimson & warm cream striped Flemish market canvas
    stripe = (np.sin(xx * np.pi * 10.0) > 0.0).astype(np.float32)
    weave = _tileable_fbm(size, 901, [(20, 0.5), (64, 0.5)])
    awning_h = np.clip(weave * 0.7 + stripe * 0.3, 0.0, 1.0)
    col_a = _lerp_color((0.46, 0.11, 0.11), (0.58, 0.15, 0.14), weave)
    col_b = _lerp_color((0.76, 0.70, 0.57), (0.88, 0.82, 0.70), weave)
    awning_alb = np.where((stripe > 0.5)[..., None], col_a, col_b)
    awning_rgh = np.clip((0.84 + weave * 0.12) * 255.0, 0, 255).astype(np.uint8)
    specs["awning_striped"] = (awning_alb, awning_rgh, _height_to_normal(awning_h, 1.2))

    # 10. foliage_oak: Layered stylized oak foliage
    fol_n = _tileable_fbm(size, 1001, [(6, 0.4), (16, 0.35), (40, 0.25)])
    fol_alb = _lerp_color((0.11, 0.22, 0.09), (0.28, 0.42, 0.15), fol_n)
    fol_rgh = np.clip((0.76 + (1.0 - fol_n) * 0.18) * 255.0, 0, 255).astype(np.uint8)
    specs["foliage_oak"] = (fol_alb, fol_rgh, _height_to_normal(fol_n, 2.0))

    # 11. dragon_obsidian: Deep obsidian-black scales with subtle royal-gold filigree seams
    sc_rows = 22.0
    sc_cols = 18.0
    scy = (yy * sc_rows) % 1.0
    sc_ri = np.floor(yy * sc_rows).astype(np.int32)
    scx = (xx * sc_cols + (sc_ri % 2) * 0.5) % 1.0
    dist_sc = np.sqrt((scx - 0.5) ** 2 + (scy - 0.55) ** 2)
    scale_dome = np.clip(1.0 - dist_sc * 1.85, 0.0, 1.0)
    seam_gold = np.clip(1.0 - np.abs(dist_sc - 0.47) * 20.0, 0.0, 1.0) * 0.55
    dr_n = _tileable_fbm(size, 1101, [(12, 0.5), (36, 0.5)])
    obsidian = _lerp_color((0.02, 0.02, 0.035), (0.08, 0.08, 0.11), np.clip(scale_dome * 0.7 + dr_n * 0.3, 0.0, 1.0))
    gold = _lerp_color((0.68, 0.48, 0.10), (0.96, 0.76, 0.22), dr_n)
    dr_alb = np.clip(obsidian * (1.0 - seam_gold[..., None]) + gold * seam_gold[..., None], 0, 255).astype(np.uint8)
    dr_rgh = np.clip((0.28 + (1.0 - scale_dome) * 0.22 - seam_gold * 0.14) * 255.0, 0, 255).astype(np.uint8)
    dr_h = np.clip(scale_dome * 0.85 + seam_gold * 0.15, 0.0, 1.0)
    specs["dragon_obsidian"] = (dr_alb, dr_rgh, _height_to_normal(dr_h, 2.8))

    paths: dict[str, tuple[str, str, str]] = {}
    for prefix, (alb, rgh, nrm) in specs.items():
        p_alb = os.path.join(tex_dir, f"{prefix}_albedo.png")
        p_rgh = os.path.join(tex_dir, f"{prefix}_rough.png")
        p_nrm = os.path.join(tex_dir, f"{prefix}_normal.png")
        if prefix == "dragon_obsidian" or not os.path.exists(p_alb):
            write_png_rgb(p_alb, alb)
        if prefix == "dragon_obsidian" or not os.path.exists(p_rgh):
            write_png_gray(p_rgh, rgh)
        if prefix == "dragon_obsidian" or not os.path.exists(p_nrm):
            write_png_rgb(p_nrm, nrm)
        paths[prefix] = (p_alb, p_rgh, p_nrm)

    if godot_ground_dir:
        os.makedirs(godot_ground_dir, exist_ok=True)
        for ground_key in ("cobble_stone", "grass_meadow", "brick_flemish", "oak_timber"):
            for src_path in paths[ground_key]:
                dst_path = os.path.join(godot_ground_dir, os.path.basename(src_path))
                if not os.path.exists(dst_path):
                    shutil.copy2(src_path, dst_path)

    return paths


# ---------------------------------------------------------------------------
# Godot-Safe Blender Material Factory (Packed Image Textures + Principled BSDF)
# ---------------------------------------------------------------------------

def _load_image_packed(filepath: str, colorspace: str) -> bpy.types.Image:
    name = os.path.basename(filepath)
    existing = bpy.data.images.get(name)
    if existing is not None:
        return existing
    img = bpy.data.images.load(filepath, check_existing=True)
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def make_pbr_material(
    mat_name: str,
    tex_paths: tuple[str, str, str] | None = None,
    base_color: tuple[float, float, float, float] = (0.7, 0.7, 0.7, 1.0),
    metallic: float = 0.0,
    roughness: float = 0.65,
    emission_color: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
    normal_strength: float = 0.85,
) -> bpy.types.Material:
    """Create a 100% Godot glTF-compatible Principled BSDF material."""
    existing = bpy.data.materials.get(mat_name)
    if existing is not None:
        return existing

    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (420, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (80, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    if emission_color is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    if tex_paths is not None:
        p_alb, p_rgh, p_nrm = tex_paths

        tex_alb = nt.nodes.new("ShaderNodeTexImage")
        tex_alb.location = (-360, 240)
        tex_alb.image = _load_image_packed(p_alb, "sRGB")
        nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

        tex_rgh = nt.nodes.new("ShaderNodeTexImage")
        tex_rgh.location = (-360, -20)
        tex_rgh.image = _load_image_packed(p_rgh, "Non-Color")
        nt.links.new(tex_rgh.outputs["Color"], bsdf.inputs["Roughness"])

        tex_nrm = nt.nodes.new("ShaderNodeTexImage")
        tex_nrm.location = (-360, -280)
        tex_nrm.image = _load_image_packed(p_nrm, "Non-Color")
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nrm_map.location = (-120, -280)
        nrm_map.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex_nrm.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])

    return mat
