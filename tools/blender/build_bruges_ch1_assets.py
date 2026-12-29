"""Blender 4.5 Hero Asset Builder for Chapter 1: Port of Bruges.

Builds four studio-grade PBR GLBs into `assets/models/village_poc/`:
  - `cog_de_zwaan.glb`         — Curved Hanseatic merchant cog *De Zwaan* (clinker hull,
                                 planked deck, hatch grate, forecastle/sterncastle, leaded
                                 stern cabin windows, carved white swan figurehead, mainmast,
                                 crow's nest, standing shrouds, furled linen sail, Flemish pennant,
                                 brass bow cleat, coiled ropes, barrels, stern lantern).
  - `bruges_noticeboard.glb`   — Oak harbor ordinance board with pitched slate shingle roof,
                                 custom painted parchment decree texture (wax seal + pinned note!).
  - `church_pulpit.glb`        — Carved oak preaching pulpit with 3 access steps, lectern,
                                 open ledger, glowing wrought-iron brazier, and custom heraldic
                                 crimson-gold Inquisition banner tapestry.
  - `willem_cottage_props.glb` — Storytelling interior props for Uncle Willem's cottage
                                 (glowing hearth fire logs + hanging iron stew pot, two straw
                                 pallet beds with wool blankets & pillows, supper table loaf/bowls/
                                 pitcher/candle, woven Flemish rug, coiled hemp rope, hanging herbs).
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from blender_kit_utils import (
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_loft_tube,
    bm_add_sphere,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    make_mesh_object,
    uv_box_project,
)
from pbr_textures import write_png_rgb, generate_all_textures, make_pbr_material


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (_lin(r), _lin(g), _lin(b), a)


def _make_custom_image_mat(name: str, png_path: str, roughness: float = 0.85, metallic: float = 0.0, emission_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(png_path, check_existing=True)
    img.colorspace_settings.name = "sRGB"
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emission_strength > 0.0:
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _planar_uv_front(obj: bpy.types.Object, axis: str = "Y") -> None:
    """Map mesh bounds cleanly 0..1 across a single flat face (decree sheet, tapestry, rug)."""
    mesh = obj.data
    uv_layer = mesh.uv_layers.new(name="UVMap") if not mesh.uv_layers else mesh.uv_layers[0]
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    if axis == "Z":
        u0, u1 = min(xs), max(xs)
        v0, v1 = min(ys), max(ys)
    else:
        u0, u1 = min(xs), max(xs)
        v0, v1 = min(zs), max(zs)
    du = max(u1 - u0, 1e-4)
    dv = max(v1 - v0, 1e-4)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if axis == "Z":
                uv_layer.data[li].uv = ((co.x - u0) / du, (co.y - v0) / dv)
            else:
                uv_layer.data[li].uv = ((co.x - u0) / du, (co.z - v0) / dv)


def _generate_notice_decree_tex(tex_dir: str) -> str:
    os.makedirs(tex_dir, exist_ok=True)
    path = os.path.join(tex_dir, "bruges_notice_decree.png")
    w, h = 512, 360
    rng = np.random.default_rng(771)
    # Warm aged oak backing edge
    img = np.zeros((h, w, 3), dtype=np.float32)
    img[:, :] = np.array([218.0, 200.0, 158.0])
    # Subtle parchment fiber grain + vignette
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    grain = rng.normal(0.0, 4.5, (h, w)) + np.sin(xx * 0.08) * 3.0 + np.cos(yy * 0.11) * 2.5
    vig = np.clip(((xx - w * 0.5) / (w * 0.5)) ** 2 + ((yy - h * 0.5) / (h * 0.5)) ** 2, 0.0, 1.0)
    img += grain[:, :, None] - vig[:, :, None] * np.array([36.0, 32.0, 24.0])

    # Left main proclamation sheet border
    img[22:34, 24:312] = np.array([128.0, 32.0, 26.0])
    img[324:332, 24:312] = np.array([94.0, 26.0, 22.0])
    img[22:332, 24:30] = np.array([94.0, 26.0, 22.0])
    img[22:332, 306:312] = np.array([94.0, 26.0, 22.0])

    # Ornate dark-crimson header crest bar
    img[42:66, 46:290] = np.array([112.0, 24.0, 24.0])
    img[48:60, 148:188] = np.array([214.0, 174.0, 72.0])  # Gold heraldic emblem

    # Inked medieval script lines (varied word breaks)
    for row_i, ry in enumerate(range(88, 276, 20)):
        cx = 44
        while cx < 278:
            wl = int(rng.integers(14, 48))
            if cx + wl > 286:
                break
            lh = 6 if row_i == 0 else 4
            shade = np.array([46.0, 34.0, 26.0]) if row_i > 0 else np.array([72.0, 24.0, 20.0])
            img[ry : ry + lh, cx : cx + wl] = shade
            if rng.random() > 0.45:
                img[ry - 2 : ry + lh + 1, cx + 2 : cx + 5] = shade
            cx += wl + int(rng.integers(8, 16))

    # Red Magistrate wax seal in bottom-right of decree
    scx, scy = 266.0, 294.0
    dist = np.sqrt((xx - scx) ** 2 + (yy - scy) ** 2)
    seal_m = dist < 24.0 + np.sin(np.arctan2(yy - scy, xx - scx) * 7.0) * 2.4
    img[seal_m] = np.array([152.0, 26.0, 22.0])
    inner_m = (dist > 11.0) & (dist < 14.5)
    img[inner_m] = np.array([196.0, 52.0, 40.0])
    # Ribbons below seal
    img[308:334, 256:263] = np.array([138.0, 24.0, 22.0])
    img[308:338, 269:276] = np.array([138.0, 24.0, 22.0])

    # Pinned faded grey secondary note on right (missing Louvain Hunter Guilders!)
    img[84:248, 336:482] = np.array([188.0, 184.0, 172.0]) + rng.normal(0.0, 3.0, (164, 146, 1))
    img[84:88, 336:482] = np.array([120.0, 114.0, 102.0])
    img[244:248, 336:482] = np.array([120.0, 114.0, 102.0])
    img[84:248, 336:340] = np.array([120.0, 114.0, 102.0])
    img[84:248, 478:482] = np.array([120.0, 114.0, 102.0])
    for ry in range(112, 226, 18):
        cx = 350
        while cx < 462:
            wl = int(rng.integers(12, 34))
            if cx + wl > 468:
                break
            img[ry : ry + 3, cx : cx + wl] = np.array([62.0, 58.0, 52.0])
            cx += wl + int(rng.integers(6, 12))
    # Iron nail pin at top of grey note
    pin_m = np.sqrt((xx - 409.0) ** 2 + (yy - 95.0) ** 2) < 5.0
    img[pin_m] = np.array([58.0, 58.0, 62.0])

    write_png_rgb(path, np.clip(img, 0, 255).astype(np.uint8))
    return path


def _generate_inquisition_banner_tex(tex_dir: str) -> str:
    os.makedirs(tex_dir, exist_ok=True)
    path = os.path.join(tex_dir, "bruges_inquisition_banner.png")
    w, h = 256, 384
    rng = np.random.default_rng(772)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # Rich woven crimson velvet
    weave = (np.sin(xx * 1.1) * 4.0 + np.cos(yy * 1.1) * 4.0) + rng.normal(0.0, 2.5, (h, w))
    img = np.zeros((h, w, 3), dtype=np.float32)
    img[:, :] = np.array([118.0, 24.0, 24.0]) + weave[:, :, None]
    # Vertical fabric fold shading
    img *= (0.86 + 0.14 * np.cos(xx * 0.095))[:, :, None]

    # Gold brocade border frame
    gold = np.array([218.0, 178.0, 74.0])
    dark_gold = np.array([154.0, 118.0, 38.0])
    border = (xx < 18) | (xx > w - 18) | (yy < 18) | (yy > h - 30)
    inner = (xx > 22) & (xx < 28) & (yy > 22) & (yy < h - 34)
    inner |= (xx > w - 28) & (xx < w - 22) & (yy > 22) & (yy < h - 34)
    img[border] = gold
    img[inner] = dark_gold

    # Stylized Inquisition flaming cross & sunburst emblem
    cx, cy = w * 0.5, h * 0.44
    dx, dy = xx - cx, yy - cy
    dist = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    # Sunburst rays
    ray_m = (dist > 34.0) & (dist < 76.0 + np.cos(ang * 12.0) * 14.0) & (np.abs(np.cos(ang * 12.0)) > 0.72)
    img[ray_m] = dark_gold
    # Outer ring
    ring_m = (dist > 38.0) & (dist < 46.0)
    img[ring_m] = gold
    # Central iron-gold cross
    cross_m = ((np.abs(dx) < 10.0) & (dy > -96.0) & (dy < 118.0)) | ((np.abs(dy + 8.0) < 10.0) & (np.abs(dx) < 62.0))
    img[cross_m] = gold
    cross_in = ((np.abs(dx) < 4.5) & (dy > -88.0) & (dy < 110.0)) | ((np.abs(dy + 8.0) < 4.5) & (np.abs(dx) < 54.0))
    img[cross_in] = np.array([242.0, 214.0, 128.0])
    # Gold bottom fringe tassels
    tassel = (yy > h - 22) & ((xx.astype(np.int32) % 10) < 5)
    img[tassel] = gold

    write_png_rgb(path, np.clip(img, 0, 255).astype(np.uint8))
    return path


def _generate_woven_rug_tex(tex_dir: str) -> str:
    os.makedirs(tex_dir, exist_ok=True)
    path = os.path.join(tex_dir, "flemish_woven_rug.png")
    w, h = 256, 192
    rng = np.random.default_rng(773)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.zeros((h, w, 3), dtype=np.float32)
    img[:, :] = np.array([124.0, 44.0, 38.0])  # Madder red wool
    weave = (np.sin(xx * 1.6) * 5.0 + np.cos(yy * 1.8) * 5.0) + rng.normal(0.0, 3.0, (h, w))
    # Border bands (ochre & dark indigo)
    b1 = (xx < 20) | (xx > w - 20) | (yy < 18) | (yy > h - 18)
    b2 = (xx >= 20) & (xx < 30) | (xx <= w - 20) & (xx > w - 30)
    b2 |= (yy >= 18) & (yy < 28) | (yy <= h - 18) & (yy > h - 28)
    img[b1] = np.array([42.0, 52.0, 66.0])
    img[b2] = np.array([196.0, 158.0, 86.0])
    # Center Flemish diamond medallion
    cx, cy = w * 0.5, h * 0.5
    md = np.abs(xx - cx) / 56.0 + np.abs(yy - cy) / 38.0
    img[(md > 0.78) & (md < 1.0)] = np.array([196.0, 158.0, 86.0])
    img[md <= 0.78] = np.array([48.0, 62.0, 74.0])
    img[md <= 0.36] = np.array([216.0, 184.0, 114.0])
    img += weave[:, :, None]
    write_png_rgb(path, np.clip(img, 0, 255).astype(np.uint8))
    return path


def _add_col_box(col: bpy.types.Collection, name: str, size: tuple[float, float, float], center: tuple[float, float, float], rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
    bm = bmesh.new()
    bm_add_box(bm, size, center=center, rot_euler=rot_euler, mat_idx=0)
    obj = make_mesh_object(f"{name}-colonly", bm, col)
    obj.hide_render = True
    return obj


def _make_hull_loft(bm: bmesh.types.BMesh, mat_idx: int, z_offset: float = 0.0) -> None:
    """True curved Hanseatic clinker merchant cog hull along Y (-7.2 bow .. +7.2 stern).

    Bug #9 fix: The inner hull cross-section steps DOWN to `z_in <= 0.50m` (below the
    `z = 0.65m` planked main deck & `cog_deck` collider) instead of bridging flat across
    at gunwale height `zr` (`0.81..0.91m`), which previously buried the planked deck and
    sank character feet 16-26cm into dark-oak hull geometry.
    """
    # Stations: (y, half_beam_bot, half_beam_mid, half_beam_top, z_keel, z_rail)
    stations = [
        (-7.4, 0.06, 0.22, 0.42, -0.30, 1.38),
        (-6.2, 0.52, 1.28, 1.56, -0.92, 1.18),
        (-4.4, 1.18, 2.15, 2.38, -1.16, 0.84),
        (-1.6, 1.48, 2.52, 2.66, -1.24, 0.72),
        (1.6,  1.48, 2.52, 2.66, -1.24, 0.72),
        (4.4,  1.16, 2.10, 2.34, -1.14, 0.84),
        (6.4,  0.58, 1.46, 1.82, -0.84, 1.22),
        (7.4,  0.18, 0.95, 1.46, -0.38, 1.38),
    ]
    rings = []
    for y, hb0, hb1, hb2, zk, zr in stations:
        zm1 = zk + (zr - zk) * 0.34
        zm2 = zk + (zr - zk) * 0.72
        z_rail = zr + z_offset
        # Keep the open hull trough cleanly below the z=0.65m planked main deck
        z_in = min(z_rail - 0.14, 0.50)
        # Cross-section CCW around ship axis: keel -> stbd -> gunwale -> recessed bilge trough -> port
        ring = [
            bm.verts.new((0.0, y, zk + z_offset)),
            bm.verts.new((hb0, y, zm1 + z_offset)),
            bm.verts.new((hb1, y, zm2 + z_offset)),
            bm.verts.new((hb2, y, z_rail)),
            bm.verts.new((hb2 * 0.92, y, z_rail)),
            bm.verts.new((hb2 * 0.88, y, z_in)),
            bm.verts.new((-hb2 * 0.88, y, z_in)),
            bm.verts.new((-hb2 * 0.92, y, z_rail)),
            bm.verts.new((-hb2, y, z_rail)),
            bm.verts.new((-hb1, y, zm2 + z_offset)),
            bm.verts.new((-hb0, y, zm1 + z_offset)),
        ]
        rings.append(ring)

    n = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(n):
            kn = (k + 1) % n
            f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            f.material_index = mat_idx
            f.smooth = False
    # Cap bow and stern cleanly
    for r, rev in ((rings[0], True), (rings[-1], False)):
        verts = list(reversed(r)) if rev else r
        try:
            f = bm.faces.new(verts)
            f.material_index = mat_idx
        except ValueError:
            pass


def build_cog_de_zwaan(tex_paths: dict[str, tuple[str, str, str]], tex_dir: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_cog_de_zwaan")
    mat_dark_oak = make_pbr_material("Mat_Cog_DarkOak", tex_paths["timber_dark"], roughness=0.80, normal_strength=0.95)
    mat_deck = make_pbr_material("Mat_Cog_DeckPlanks", tex_paths["wood_planks"], roughness=0.78, normal_strength=0.90)
    mat_oak = make_pbr_material("Mat_Cog_Oak", tex_paths["oak_timber"], roughness=0.82, normal_strength=0.85)
    mat_sail = make_pbr_material("Mat_Cog_SailLinen", tex_paths["cloth_linen_cream"], roughness=0.92, normal_strength=0.65)
    mat_pennant = make_pbr_material("Mat_Cog_PennantCrimson", tex_paths["cloth_crimson_wool"], roughness=0.88)
    mat_gold = make_pbr_material("Mat_Cog_BrassGold", None, base_color=_srgb(0.84, 0.66, 0.24), metallic=0.82, roughness=0.34)
    mat_iron = make_pbr_material("Mat_Cog_Iron", tex_paths["iron_dark"], metallic=0.76, roughness=0.48)
    mat_swan = make_pbr_material("Mat_Cog_SwanIvory", None, base_color=_srgb(0.92, 0.89, 0.82), roughness=0.52)
    mat_window = make_pbr_material("Mat_Cog_CabinWindow", tex_paths["window_leaded"], roughness=0.28, emission_color=_srgb(1.0, 0.72, 0.34), emission_strength=0.85)
    mat_rope = make_pbr_material("Mat_Cog_HempRope", None, base_color=_srgb(0.68, 0.56, 0.36), roughness=0.94)

    mats = [mat_dark_oak, mat_deck, mat_oak, mat_sail, mat_pennant, mat_gold, mat_iron, mat_swan, mat_window, mat_rope]
    bm = bmesh.new()

    # 1. Curved clinker-planked hull body + keel + stem & stern posts
    _make_hull_loft(bm, mat_idx=0, z_offset=-0.05)
    bm_add_box(bm, (0.30, 13.8, 0.48), center=(0.0, 0.0, -1.32), mat_idx=0)  # Keel
    bm_add_box(bm, (0.32, 0.58, 3.1), center=(0.0, -7.25, 0.65), rot_euler=(-0.34, 0.0, 0.0), mat_idx=0)  # Curved stempost
    bm_add_box(bm, (0.34, 0.52, 2.75), center=(0.0, 7.25, 0.45), rot_euler=(0.18, 0.0, 0.0), mat_idx=0)   # Sternpost

    # External hull rubbing strakes (gives rich clinker silhouette!)
    for sz in (0.12, 0.48):
        for sx in (-1.0, 1.0):
            bm_add_box(bm, (0.12, 9.6, 0.14), center=(sx * 2.54, 0.0, sz), mat_idx=2)

    # 2. Planked main deck flush at z = 0.65m (wide & crisp, spanning between forecastle & sterncastle) + low walkable cargo hatch grate
    bm_add_box(bm, (4.72, 8.2, 0.22), center=(0.0, 0.0, 0.54), mat_idx=1)
    # Low flush-proud hatch coaming & grate (top = 0.695m -> matched by cog_hatch collider so feet never sink!)
    bm_add_box(bm, (2.1, 2.6, 0.06), center=(0.0, 1.65, 0.66), mat_idx=2)
    bm_add_box(bm, (1.76, 2.26, 0.04), center=(0.0, 1.65, 0.67), mat_idx=0)
    for gy in (-0.8, -0.4, 0.0, 0.4, 0.8):
        bm_add_box(bm, (1.70, 0.08, 0.03), center=(0.0, 1.65 + gy, 0.68), mat_idx=2)

    # 3. Port & Starboard bulwark rails (starboard gap at y = -1.2 .. +1.2 for gangplank!)
    bm_add_box(bm, (0.24, 13.0, 0.82), center=(-2.52, 0.0, 1.08), mat_idx=0)
    bm_add_box(bm, (0.30, 13.2, 0.10), center=(-2.52, 0.0, 1.51), mat_idx=2)  # Cap rail
    bm_add_box(bm, (0.24, 5.1, 0.82), center=(2.52, -3.95, 1.08), mat_idx=0)
    bm_add_box(bm, (0.30, 5.3, 0.10), center=(2.52, -3.95, 1.51), mat_idx=2)
    bm_add_box(bm, (0.24, 5.1, 0.82), center=(2.52, 3.95, 1.08), mat_idx=0)
    bm_add_box(bm, (0.30, 5.3, 0.10), center=(2.52, 3.95, 1.51), mat_idx=2)

    # 4. Raised Forecastle & Sterncastle with cabin door, leaded windows & gilded trim
    bm_add_box(bm, (4.05, 3.05, 1.12), center=(0.0, -5.05, 1.22), mat_idx=0)
    bm_add_box(bm, (4.22, 3.22, 0.14), center=(0.0, -5.05, 1.82), mat_idx=1)  # Fore deck
    for fx in (-1.92, -0.96, 0.0, 0.96, 1.92):
        bm_add_box(bm, (0.18, 0.18, 0.72), center=(fx, -6.52, 2.22), mat_idx=2)
    bm_add_box(bm, (4.08, 0.16, 0.14), center=(0.0, -6.52, 2.58), mat_idx=5)  # Gold forecastle rail

    # Sterncastle cabin house
    bm_add_box(bm, (4.30, 3.35, 1.65), center=(0.0, 5.10, 1.48), mat_idx=0)
    bm_add_box(bm, (4.48, 3.52, 0.14), center=(0.0, 5.10, 2.34), mat_idx=1)  # Poop deck
    bm_add_box(bm, (4.54, 0.18, 0.16), center=(0.0, 6.82, 2.34), mat_idx=5)  # Gilded stern trim
    # Glowing leaded stern cabin windows (3 across stern transom!)
    for wx in (-1.22, 0.0, 1.22):
        bm_add_box(bm, (0.68, 0.08, 0.68), center=(wx, 6.79, 1.62), mat_idx=8)
        bm_add_box(bm, (0.80, 0.12, 0.08), center=(wx, 6.81, 1.98), mat_idx=5)
        bm_add_box(bm, (0.80, 0.12, 0.08), center=(wx, 6.81, 1.26), mat_idx=5)
    # Cabin forward door facing deck
    bm_add_box(bm, (0.96, 0.10, 1.46), center=(0.0, 3.40, 1.38), mat_idx=2)
    bm_add_sphere(bm, 0.06, center=(0.34, 3.32, 1.34), subdivisions=1, mat_idx=5)
    # Stern rails & hanging stern lantern
    bm_add_box(bm, (4.38, 0.14, 0.68), center=(0.0, 6.74, 2.72), mat_idx=2)
    bm_add_cylinder(bm, 0.16, 0.12, 0.42, segments=8, center=(0.0, 7.05, 2.65), mat_idx=8)
    bm_add_cylinder(bm, 0.22, 0.16, 0.12, segments=8, center=(0.0, 7.05, 2.90), mat_idx=6)

    # 5. Carved White Swan Figurehead (*De Zwaan*!) sweeping gracefully from bow stempost!
    swan_pts = [
        (0.0, -7.25, 1.65),
        (0.0, -7.85, 1.95),
        (0.0, -8.32, 2.52),
        (0.0, -8.52, 2.96),
        (0.0, -8.80, 2.98),
    ]
    swan_radii = [0.28, 0.24, 0.17, 0.14, 0.11]
    bm_add_loft_tube(bm, swan_pts, swan_radii, segments=10, mat_idx=7)
    bm_add_box(bm, (0.09, 0.26, 0.08), center=(0.0, -9.00, 2.95), rot_euler=(-0.15, 0.0, 0.0), mat_idx=5)  # Golden beak
    for sx in (-1.0, 1.0):
        # Swept swan wooden carved wings flanking bow
        bm_add_box(bm, (0.14, 1.15, 0.48), center=(sx * 0.34, -7.52, 1.92), rot_euler=(0.24, 0.0, -sx * 0.28), mat_idx=7)

    # 6. Tapered Mainmast, Crow's Nest, Yardarm, Furled Linen Sail, Rigging Shrouds & Flemish Pennant
    bm_add_cylinder(bm, 0.18, 0.36, 12.2, segments=14, center=(0.0, -0.35, 6.75), mat_idx=0)
    # Iron mast bands
    for mz in (2.2, 4.4, 6.6, 8.8):
        bm_add_cylinder(bm, 0.34 - mz * 0.015, 0.35 - mz * 0.015, 0.14, segments=14, center=(0.0, -0.35, mz), mat_idx=6)
    # Crow's nest fighting top
    bm_add_cylinder(bm, 0.88, 0.66, 0.72, segments=12, center=(0.0, -0.35, 9.65), mat_idx=2)
    bm_add_cylinder(bm, 0.92, 0.92, 0.10, segments=12, center=(0.0, -0.35, 10.02), mat_idx=6)

    # Yardarm & smooth lashed furled square linen sail roll (NOT spheres!)
    bm_add_cylinder(bm, 0.12, 0.12, 8.4, segments=10, center=(0.0, 0.05, 8.55), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=2)
    bm_add_cylinder(bm, 0.30, 0.30, 7.1, segments=14, center=(0.0, 0.14, 8.12), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=3)
    for sx in (-3.55, 3.55):
        bm_add_cylinder(bm, 0.22, 0.30, 0.36, segments=14, center=(sx, 0.14, 8.12), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=3)
    for sx in (-2.7, -1.35, 0.0, 1.35, 2.7):
        bm_add_cylinder(bm, 0.325, 0.325, 0.065, segments=14, center=(sx, 0.14, 8.12), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=9)
    # Billowing tapered crimson-and-gold Flemish pennant at masthead
    pen_pts = [
        (0.0, -0.25, 12.48),
        (0.0, 0.75, 12.42),
        (0.0, 1.75, 12.50),
        (0.0, 2.80, 12.38),
    ]
    pen_radii = [0.28, 0.22, 0.14, 0.05]
    bm_add_loft_tube(bm, pen_pts, pen_radii, segments=6, mat_idx=4)

    # Standing shrouds & stays rigging (port & starboard diagonal cables + ratlines feel!)
    for sx in (-1.0, 1.0):
        for sy in (-1.6, -0.5, 0.6):
            p0 = Vector((sx * 2.48, sy, 1.50))
            p1 = Vector((sx * 0.24, -0.35, 9.45))
            mid = (p0 + p1) * 0.5
            d = p1 - p0
            quat = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
            bm_add_cylinder(bm, 0.028, 0.028, d.length, segments=6, center=tuple(mid), rot_euler=tuple(quat.to_euler()), mat_idx=9)
    # Forestay & backstay
    for target_y, target_z in ((-7.2, 1.95), (6.6, 2.38)):
        p0 = Vector((0.0, target_y, target_z))
        p1 = Vector((0.0, -0.35, 11.45))
        d = p1 - p0
        quat = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
        bm_add_cylinder(bm, 0.032, 0.032, d.length, segments=6, center=tuple((p0 + p1) * 0.5), rot_euler=tuple(quat.to_euler()), mat_idx=9)

    # 7. Brass Starboard Bow Mooring Cleat (matches gameplay CLEAT_POS!), Coiled Rope & Deck Barrels
    bm_add_cylinder(bm, 0.14, 0.18, 0.55, segments=10, center=(2.35, -2.0, 1.56), mat_idx=5)
    bm_add_box(bm, (0.20, 0.72, 0.12), center=(2.35, -2.0, 1.84), mat_idx=5)
    for rx, ry in ((1.65, -2.8), (-1.65, 2.4)):
        for rr in (0.18, 0.28, 0.38):
            bm_add_cylinder(bm, rr, rr, 0.08, segments=12, center=(rx, ry, 0.69), mat_idx=9)
    for bx, by in ((-1.75, -2.35), (-1.20, -2.85), (-1.75, 0.65)):
        bm_add_cylinder(bm, 0.28, 0.31, 0.82, segments=10, center=(bx, by, 1.06), mat_idx=2)
        for bz in (0.82, 1.30):
            bm_add_cylinder(bm, 0.32, 0.32, 0.06, segments=10, center=(bx, by, bz), mat_idx=6)

    obj = make_mesh_object("cog_de_zwaan_mesh", bm, col, mat=mats)
    uv_box_project(obj, 0.55)
    bake_collection_vertex_ao(col, samples=10, max_dist=1.4, min_ao=0.58, apply_mods=False)

    # Crisp -colonly collision proxies matched to exact visual deck heights (main=0.65m, hatch=0.695m, fore=1.89m, stern=2.41m)
    _add_col_box(col, "cog_deck", (4.8, 13.4, 1.4), (0.0, 0.0, -0.05))
    _add_col_box(col, "cog_hatch", (2.1, 2.6, 0.09), (0.0, 1.65, 0.65))
    _add_col_box(col, "cog_rail_port", (0.3, 13.2, 1.1), (-2.52, 0.0, 1.15))
    _add_col_box(col, "cog_rail_stbd_fwd", (0.3, 5.2, 1.1), (2.52, -3.95, 1.15))
    _add_col_box(col, "cog_rail_stbd_aft", (0.3, 5.2, 1.1), (2.52, 3.95, 1.15))
    _add_col_box(col, "cog_forecastle", (4.18, 3.18, 1.36), (0.0, -5.05, 1.21))
    _add_col_box(col, "cog_sterncastle", (4.44, 3.48, 1.86), (0.0, 5.10, 1.48))
    return col


def build_bruges_noticeboard(tex_paths: dict[str, tuple[str, str, str]], tex_dir: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_bruges_noticeboard")
    decree_png = _generate_notice_decree_tex(tex_dir)
    mat_oak = make_pbr_material("Mat_NB_Oak", tex_paths["timber_dark"], roughness=0.84)
    mat_slate = make_pbr_material("Mat_NB_Slate", tex_paths["slate_roof"], roughness=0.72)
    mat_iron = make_pbr_material("Mat_NB_Iron", tex_paths["iron_dark"], metallic=0.76, roughness=0.45)
    mat_decree = _make_custom_image_mat("Mat_NB_Decree", decree_png, roughness=0.88)

    bm = bmesh.new()
    # Twin chamfered oak posts + stone base plinths
    for sx in (-0.86, 0.86):
        bm_add_box(bm, (0.28, 0.28, 0.18), center=(sx, 0.0, 0.09), mat_idx=2)
        bm_add_box(bm, (0.16, 0.16, 2.28), center=(sx, 0.0, 1.24), mat_idx=0)
        # Angled corner knee brace
        bm_add_box(bm, (0.11, 0.11, 0.56), center=(sx * 0.78, 0.0, 2.02), rot_euler=(0.0, sx * 0.78, 0.0), mat_idx=0)
    # Recessed framed oak bulletin board
    bm_add_box(bm, (1.84, 0.12, 1.28), center=(0.0, 0.0, 1.56), mat_idx=0)
    # Slanted pitched slate roof protecting the proclamation
    bm_add_box(bm, (2.28, 0.56, 0.09), center=(0.0, -0.22, 2.38), rot_euler=(0.42, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (2.28, 0.56, 0.09), center=(0.0, 0.22, 2.38), rot_euler=(-0.42, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (2.34, 0.12, 0.10), center=(0.0, 0.0, 2.52), mat_idx=0)
    obj = make_mesh_object("noticeboard_frame", bm, col, mat=[mat_oak, mat_slate, mat_iron])
    uv_box_project(obj, 0.8)

    # Separate front decree quad offset cleanly 6cm in front of oak posts & frame (zero Z-fighting!)
    bm_d = bmesh.new()
    bm_add_box(bm_d, (1.54, 0.025, 1.04), center=(0.0, -0.135, 1.56), mat_idx=0)
    decree_obj = make_mesh_object("noticeboard_decree", bm_d, col, mat=[mat_decree])
    _planar_uv_front(decree_obj, axis="Y")

    bake_collection_vertex_ao(col, samples=10, max_dist=0.9, min_ao=0.58, apply_mods=False)
    _add_col_box(col, "noticeboard", (2.1, 0.65, 2.5), (0.0, 0.0, 1.25))
    return col


def build_church_pulpit(tex_paths: dict[str, tuple[str, str, str]], tex_dir: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_church_pulpit")
    banner_png = _generate_inquisition_banner_tex(tex_dir)
    mat_oak = make_pbr_material("Mat_Pulpit_Oak", tex_paths["timber_dark"], roughness=0.78)
    mat_trim = make_pbr_material("Mat_Pulpit_OakTrim", tex_paths["oak_timber"], roughness=0.74)
    mat_iron = make_pbr_material("Mat_Pulpit_Iron", tex_paths["iron_dark"], metallic=0.80, roughness=0.42)
    mat_fire = make_pbr_material("Mat_Pulpit_Ember", None, base_color=_srgb(1.0, 0.48, 0.14), emission_color=_srgb(1.0, 0.56, 0.18), emission_strength=3.6, roughness=0.5)
    mat_page = make_pbr_material("Mat_Pulpit_Ledger", None, base_color=_srgb(0.90, 0.84, 0.70), roughness=0.92)
    mat_banner = _make_custom_image_mat("Mat_Pulpit_Banner", banner_png, roughness=0.88)

    bm = bmesh.new()
    # Raised timber platform deck + carved paneled front/side walls
    bm_add_box(bm, (2.72, 2.32, 0.66), center=(0.0, 0.0, 0.33), mat_idx=0)
    bm_add_box(bm, (2.82, 2.42, 0.10), center=(0.0, 0.0, 0.68), mat_idx=1)
    # Front parapet + side rails
    bm_add_box(bm, (2.72, 0.18, 1.06), center=(0.0, -1.06, 1.24), mat_idx=0)
    bm_add_box(bm, (2.86, 0.28, 0.10), center=(0.0, -1.06, 1.80), mat_idx=1)
    for sx in (-1.26, 1.26):
        bm_add_box(bm, (0.18, 2.12, 0.96), center=(sx, 0.0, 1.18), mat_idx=0)
        bm_add_box(bm, (0.24, 2.22, 0.09), center=(sx, 0.0, 1.68), mat_idx=1)
    # Decorative vertical carved balusters on front face
    for px in (-1.05, -0.58, 0.58, 1.05):
        bm_add_box(bm, (0.14, 0.08, 0.84), center=(px, -1.17, 1.22), mat_idx=1)
    # 3 Rear access steps
    for si in range(3):
        sh = 0.22 * (si + 1)
        bm_add_box(bm, (1.12, 0.42, sh), center=(0.0, 2.15 - si * 0.40, sh * 0.5), mat_idx=1)
    # Angled oak lectern + open ledger
    bm_add_box(bm, (0.76, 0.48, 0.10), center=(0.0, -0.82, 1.94), rot_euler=(-0.38, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (0.62, 0.36, 0.05), center=(0.0, -0.81, 2.00), rot_euler=(-0.38, 0.0, 0.0), mat_idx=4)
    # Wrought-iron glowing brazier flanking the pulpit
    bm_add_cylinder(bm, 0.10, 0.18, 1.38, segments=8, center=(-1.82, -0.95, 0.69), mat_idx=2)
    bm_add_cylinder(bm, 0.32, 0.18, 0.26, segments=8, center=(-1.82, -0.95, 1.48), mat_idx=2)
    bm_add_sphere(bm, 0.22, center=(-1.82, -0.95, 1.62), subdivisions=1, mat_idx=3)
    obj = make_mesh_object("pulpit_structure", bm, col, mat=[mat_oak, mat_trim, mat_iron, mat_fire, mat_page])
    uv_box_project(obj, 0.8)

    # Draped heraldic Inquisition crimson-gold banner tapestry on front!
    bm_b = bmesh.new()
    bm_add_box(bm_b, (0.86, 0.035, 1.24), center=(0.0, -1.19, 1.12), mat_idx=0)
    banner_obj = make_mesh_object("pulpit_banner", bm_b, col, mat=[mat_banner])
    _planar_uv_front(banner_obj, axis="Y")

    bake_collection_vertex_ao(col, samples=10, max_dist=1.0, min_ao=0.58, apply_mods=False)
    _add_col_box(col, "pulpit", (2.8, 2.5, 1.85), (0.0, 0.0, 0.92))
    return col


def build_willem_cottage_props(tex_paths: dict[str, tuple[str, str, str]], tex_dir: str) -> bpy.types.Collection:
    """Interior storytelling prop bundle positioned in player_house_hero.glb local coords (floor z=0.56)."""
    col = get_or_create_collection("col_willem_cottage_props")
    rug_png = _generate_woven_rug_tex(tex_dir)
    mat_oak = make_pbr_material("Mat_WC_Oak", tex_paths["oak_timber"], roughness=0.80)
    mat_straw = make_pbr_material("Mat_WC_Straw", tex_paths["thatch_roof"], roughness=0.95)
    mat_wool_sage = make_pbr_material("Mat_WC_WoolSage", tex_paths["cloth_sage_wool"], roughness=0.90)
    mat_wool_burg = make_pbr_material("Mat_WC_WoolBurg", tex_paths["cloth_burgundy_wool"], roughness=0.90)
    mat_linen = make_pbr_material("Mat_WC_Linen", tex_paths["cloth_linen_cream"], roughness=0.88)
    mat_iron = make_pbr_material("Mat_WC_Iron", tex_paths["iron_dark"], metallic=0.78, roughness=0.45)
    mat_fire = make_pbr_material("Mat_WC_Fire", None, base_color=_srgb(1.0, 0.50, 0.14), emission_color=_srgb(1.0, 0.54, 0.14), emission_strength=4.2, roughness=0.4)
    mat_bread = make_pbr_material("Mat_WC_Bread", None, base_color=_srgb(0.62, 0.39, 0.18), roughness=0.88)
    mat_clay = make_pbr_material("Mat_WC_Clay", None, base_color=_srgb(0.58, 0.40, 0.28), roughness=0.78)
    mat_rope = make_pbr_material("Mat_WC_Rope", None, base_color=_srgb(0.68, 0.56, 0.36), roughness=0.94)
    mat_rug = _make_custom_image_mat("Mat_WC_Rug", rug_png, roughness=0.94)
    mats = [mat_oak, mat_straw, mat_wool_sage, mat_wool_burg, mat_linen, mat_iron, mat_fire, mat_bread, mat_clay, mat_rope]

    bm = bmesh.new()
    fz = 0.595  # Clear 3.5cm lift above player_house_hero plank floor (z=0.56) so zero coplanar Z-fighting!

    # 1. Hearth Firewood Logs, Glowing Embers & Hanging Black-Iron Stew Pot (hearth center ~ x=-0.1, y=1.85)
    bm_add_cylinder(bm, 0.08, 0.08, 0.62, segments=8, center=(0.0, 1.52, fz + 0.10), rot_euler=(0.0, math.pi * 0.5, 0.22), mat_idx=0)
    bm_add_cylinder(bm, 0.07, 0.07, 0.58, segments=8, center=(0.04, 1.56, fz + 0.16), rot_euler=(0.0, math.pi * 0.5, -0.30), mat_idx=0)
    bm_add_sphere(bm, 0.18, center=(0.0, 1.54, fz + 0.14), subdivisions=1, mat_idx=6)
    bm_add_sphere(bm, 0.24, center=(0.0, 1.52, fz + 0.52), subdivisions=2, mat_idx=5)  # Stew pot
    bm_add_cylinder(bm, 0.03, 0.03, 0.55, segments=6, center=(0.0, 1.52, fz + 0.92), mat_idx=5)  # Hanging iron hook

    # 2. Two Cozy Straw Pallet Beds with Wool Blankets & Linen Pillows pulled cleanly away from walls
    for bx, by, bw, bl, bmat in (
        (-2.12, 1.02, 1.12, 1.78, 2),  # Boy's sage-wool pallet
        (2.12, 1.02, 1.12, 1.78, 3),   # Clara's burgundy-wool pallet
    ):
        bm_add_box(bm, (bw + 0.10, bl + 0.10, 0.18), center=(bx, by, fz + 0.09), mat_idx=0)  # Timber bedframe
        bm_add_box(bm, (bw, bl, 0.16), center=(bx, by, fz + 0.24), mat_idx=1)                # Straw mattress
        bm_add_box(bm, (bw - 0.02, bl * 0.68, 0.10), center=(bx, by - 0.22, fz + 0.34), mat_idx=bmat)  # Wool blanket
        bm_add_box(bm, (bw * 0.62, 0.34, 0.14), center=(bx, by + 0.64, fz + 0.36), mat_idx=4)          # Linen pillow

    # 3. Coiled Bruges Ropewalk Hemp Rope & Stool near the doorway
    for rr in (0.18, 0.28, 0.38):
        bm_add_cylinder(bm, rr, rr, 0.09, segments=12, center=(-2.25, -1.25, fz + 0.05), mat_idx=9)
    bm_add_cylinder(bm, rr, rr, 0.09, segments=12, center=(-2.25, -1.25, fz + 0.14), mat_idx=9)
    bm_add_cylinder(bm, 0.22, 0.22, 0.06, segments=10, center=(2.10, -1.10, fz + 0.44), mat_idx=0)
    for lx in (-0.12, 0.12):
        for ly in (-0.12, 0.12):
            bm_add_cylinder(bm, 0.03, 0.025, 0.42, segments=6, center=(2.10 + lx, -1.10 + ly, fz + 0.21), mat_idx=0)

    # 4. Supper Table Dressing (resting cleanly on player_house_hero interior table ~ y=-0.45, z=1.32)
    tx, ty, tz = 1.65, -0.35, 0.56 + 0.78
    bm_add_sphere(bm, 0.14, center=(tx - 0.22, ty, tz + 0.06), subdivisions=2, mat_idx=7)  # Round rye bread loaf
    bm_add_cylinder(bm, 0.11, 0.07, 0.08, segments=10, center=(tx + 0.16, ty + 0.18, tz + 0.04), mat_idx=8)  # Ceramic bowl
    bm_add_cylinder(bm, 0.11, 0.07, 0.08, segments=10, center=(tx + 0.16, ty - 0.20, tz + 0.04), mat_idx=8)  # Ceramic bowl
    bm_add_cylinder(bm, 0.07, 0.09, 0.24, segments=10, center=(tx - 0.04, ty - 0.30, tz + 0.12), mat_idx=5)  # Pewter pitcher
    bm_add_cylinder(bm, 0.022, 0.022, 0.16, segments=8, center=(tx - 0.36, ty + 0.26, tz + 0.08), mat_idx=4) # Beeswax candle
    bm_add_sphere(bm, 0.028, center=(tx - 0.36, ty + 0.26, tz + 0.18), subdivisions=1, mat_idx=6)            # Flame

    obj = make_mesh_object("willem_props_mesh", bm, col, mat=mats)
    uv_box_project(obj, 0.8)

    # 5. Woven Flemish Hearth Rug resting 4cm above floorboards (zero Z-fighting!)
    bm_r = bmesh.new()
    bm_add_box(bm_r, (2.25, 1.48, 0.022), center=(0.0, 0.45, 0.602), mat_idx=0)
    rug_obj = make_mesh_object("willem_hearth_rug", bm_r, col, mat=[mat_rug])
    _planar_uv_front(rug_obj, axis="Z")

    bake_collection_vertex_ao(col, samples=10, max_dist=0.9, min_ao=0.60, apply_mods=False)
    return col


BUILDERS = {
    "cog_de_zwaan": build_cog_de_zwaan,
    "bruges_noticeboard": build_bruges_noticeboard,
    "church_pulpit": build_church_pulpit,
    "willem_cottage_props": build_willem_cottage_props,
}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    parser.add_argument("--only", default="")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")
    os.makedirs(out_dir, exist_ok=True)

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)
    only_set = {s.strip() for s in args.only.split(",") if s.strip()}

    for name, fn in BUILDERS.items():
        if only_set and name not in only_set:
            continue
        clear_scene()
        col = fn(tex_paths, tex_dir)
        out_path = os.path.join(out_dir, f"{name}.glb")
        metrics = export_collection_glb(col, out_path, auto_fix_zfight=True)
        print(f"[EXPORTED_CH1_ASSET] {name}: {metrics}")


if __name__ == "__main__":
    main()
