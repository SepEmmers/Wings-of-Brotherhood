"""Blender 4.5 Hero Stylized Bruges Visual-Slice Environment & Cycles Bake Builder.

Generates:
  1. Custom 1024x1024 hand-painted stylized PBR texture sets (`assets/models/toon_slice/textures/`):
     - `cobble_{albedo,normal,rough}.png`: Large chunky beveled Flemish cobblestones with warm/cool
       per-stone palette variation, satin tops, and matte deep mortar.
     - `brick_{albedo,normal,rough}.png`: Warm painterly Bruges red-terracotta/burnt-sienna brick.
     - `plaster_{albedo,normal,rough}.png`: Warm cream limewash plaster with subtle brush washes.
     - `timber_{albedo,normal,rough}.png`: Hand-painted beveled dark oak timber beams.
     - `shutter_{albedo,normal,rough}.png`: Deep forest-green weathered plank shutters.
     - `awning_stripe_{albedo,normal,rough}.png`: Warm crimson & cream woven canvas stripes.
     - `leaded_glass_{albedo,normal,rough}.png`: Dark reflective diamond-leaded Flemish glass.
  2. Cycles-baked Hero Visual-Slice GLBs (`assets/models/toon_slice/`):
     - `hero_lantern_stylized.glb`: Ornate fluted wrought-iron street lantern on stepped stone
       plinth, curved iron scroll bracket, hanging 4-sided tapered frosted glowing amber lantern.
     - `hero_guildhouse_right.glb`: Right-foreground 2-story Flemish brick & overhanging half-timbered
       guildhouse with chunky chamfered limestone corner quoins, stone 3-step entrance stoop, recessed
       wooden door, dark diamond-leaded windows with open dark-green shutters & windowbox, terracotta
       overhanging roof, and Cycles-baked AO + curvature vertex/albedo shading.
     - `hero_market_stall.glb`: Dark beveled timber market stall with scalloped crimson-and-cream
       striped awning, counter, woven baskets overflowing with stylized produce, and 2 hooped oak
       barrels tucked neatly beside its right post.
"""

from __future__ import annotations

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import write_png_gray, write_png_rgb, _tileable_fbm, _height_to_normal
from blender_kit_utils import (
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_loft_tube,
    bm_add_sphere,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    link_to_collection,
    make_mesh_object,
    uv_box_project,
)

OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "toon_slice")
TEX_DIR = os.path.join(OUT_DIR, "textures")


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (_lin(r), _lin(g), _lin(b), a)


# ---------------------------------------------------------------------------
# 1. Painterly Stylized 1024x1024 Texture Generators (Pure NumPy, Deterministic)
# ---------------------------------------------------------------------------

def generate_stylized_cobble_textures(size: int = 1024) -> dict[str, str]:
    """Generate chunky, softly rounded hand-painted Flemish cobblestones matching the reference."""
    os.makedirs(TEX_DIR, exist_ok=True)
    alb_p = os.path.join(TEX_DIR, "cobble_albedo.png")
    nrm_p = os.path.join(TEX_DIR, "cobble_normal.png")
    rgh_p = os.path.join(TEX_DIR, "cobble_rough.png")

    rng = np.random.default_rng(707)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    # 8 rows x 6 chunky rectangular cobbles per tile (large, super readable stylized pavers!)
    rows = 10
    cols = 6
    # Subtle organic row warp so joints look hand-laid, never rigid graph paper
    warp_x = (_tileable_fbm(size, 711, [(4, 0.7), (10, 0.3)]) - 0.5) * 0.018
    warp_y = (_tileable_fbm(size, 713, [(4, 0.7), (10, 0.3)]) - 0.5) * 0.014

    u = (xx + warp_x) % 1.0
    v = (yy + warp_y) % 1.0

    ry_f = v * rows
    row_i = np.floor(ry_f).astype(np.int32) % rows
    ly = ry_f - np.floor(ry_f)  # 0..1 within row

    # Brick-bond stagger per row
    stagger = (row_i % 2) * 0.5 + ((row_i * 37) % 7) * 0.03
    rx_f = (u * cols + stagger) % cols
    col_i = np.floor(rx_f).astype(np.int32) % cols
    lx = rx_f - np.floor(rx_f)  # 0..1 within stone

    # Rounded-rectangle signed distance inside each stone cell (tighter mortar, cleaner pavers!)
    hx, hy = 0.455, 0.438
    rad = 0.105
    dx = np.maximum(np.abs(lx - 0.5) - (hx - rad), 0.0)
    dy = np.maximum(np.abs(ly - 0.5) - (hy - rad), 0.0)
    dist = np.sqrt(dx * dx + dy * dy) - rad

    stone_mask = np.clip(-dist / 0.070, 0.0, 1.0)
    stone_dome = np.power(stone_mask, 0.56)

    # Warm harmonious sunlit Flemish cobblestone palette (ochre-sandstone + warm taupe + soft slate)
    palette = np.array([
        [0.64, 0.57, 0.50],
        [0.61, 0.55, 0.49],
        [0.57, 0.53, 0.51],
        [0.67, 0.60, 0.52],
        [0.55, 0.52, 0.51],
        [0.62, 0.56, 0.49],
        [0.59, 0.55, 0.50],
        [0.65, 0.58, 0.51],
    ], dtype=np.float32)

    cell_hash = (row_i * 73 + col_i * 197 + (row_i ^ col_i) * 31) % len(palette)
    stone_base = palette[cell_hash]

    # Per-stone tilt & slight value variation so low sun catches individual stones
    tilt_x = ((row_i * 29 + col_i * 53) % 11 - 5.0) * 0.016
    tilt_y = ((row_i * 41 + col_i * 17) % 11 - 5.0) * 0.016
    stone_h = stone_dome * (0.86 + tilt_x * (lx - 0.5) + tilt_y * (ly - 0.5))

    # Soft painterly surface brush/chisel texture (low frequency — zero noisy photo grit!)
    brush = _tileable_fbm(size, 719, [(8, 0.55), (18, 0.30), (36, 0.15)])
    stone_h = np.clip(stone_h + (brush - 0.5) * 0.11 * stone_mask, 0.0, 1.0)

    # Subtle bright beveled edge catch on stone rims (classic stylized hand-painted look!)
    edge_band = np.clip(1.0 - np.abs(stone_mask - 0.72) / 0.28, 0.0, 1.0) * 0.10
    top_light = (0.90 + 0.18 * stone_dome) + edge_band

    stone_col = stone_base * top_light[..., None] * (0.93 + 0.14 * brush[..., None])

    # Warm sunlit sandy mortar (softer, cohesive sunlit Bruges cobble plaza!)
    mortar_col = np.array([0.46, 0.42, 0.39], dtype=np.float32)[None, None, :] * (0.90 + 0.20 * brush[..., None])

    blend = np.clip(stone_mask * 1.15, 0.0, 1.0)[..., None]
    albedo = np.clip(mortar_col * (1.0 - blend) + stone_col * blend, 0.0, 1.0)

    # Roughness: smooth satin stone tops (0.35..0.52), dead-matte mortar (0.94)
    rough = np.clip(0.95 * (1.0 - stone_mask) + (0.34 + 0.22 * brush) * stone_mask, 0.0, 1.0)

    normal = _height_to_normal(stone_h, strength=5.2)

    write_png_rgb(alb_p, (albedo * 255.0).astype(np.uint8))
    write_png_rgb(nrm_p, normal)
    write_png_gray(rgh_p, (rough * 255.0).astype(np.uint8))
    return {"albedo": alb_p, "normal": nrm_p, "rough": rgh_p}


def generate_stylized_arch_textures(size: int = 1024) -> dict[str, dict[str, str]]:
    """Generate cohesive painterly Flemish brick, plaster, timber, shutter, awning & leaded glass textures."""
    os.makedirs(TEX_DIR, exist_ok=True)
    out: dict[str, dict[str, str]] = {}
    out["cobble"] = generate_stylized_cobble_textures(size)

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    # --- 1. Painterly Flemish Red-Terracotta Brick ---
    rows, cols = 16, 8
    warp_x = (_tileable_fbm(size, 801, [(6, 0.7), (16, 0.3)]) - 0.5) * 0.008
    warp_y = (_tileable_fbm(size, 803, [(6, 0.7), (16, 0.3)]) - 0.5) * 0.006
    u = (xx + warp_x) % 1.0
    v = (yy + warp_y) % 1.0
    ry_f = v * rows
    row_i = np.floor(ry_f).astype(np.int32) % rows
    ly = ry_f - np.floor(ry_f)
    rx_f = (u * cols + (row_i % 2) * 0.5) % cols
    col_i = np.floor(rx_f).astype(np.int32) % cols
    lx = rx_f - np.floor(rx_f)

    dx = np.maximum(np.abs(lx - 0.5) - 0.42, 0.0)
    dy = np.maximum(np.abs(ly - 0.5) - 0.39, 0.0)
    dist = np.sqrt(dx * dx + dy * dy) - 0.04
    bmask = np.clip(-dist / 0.06, 0.0, 1.0)

    bpal = np.array([
        [0.40, 0.19, 0.15],
        [0.35, 0.16, 0.13],
        [0.45, 0.22, 0.16],
        [0.31, 0.15, 0.13],
        [0.42, 0.20, 0.15],
        [0.37, 0.18, 0.15],
    ], dtype=np.float32)
    bhash = (row_i * 59 + col_i * 131 + (row_i ^ col_i) * 19) % len(bpal)
    bcol = bpal[bhash]
    bbrush = _tileable_fbm(size, 809, [(10, 0.6), (26, 0.4)])
    bmortar = np.array([0.27, 0.23, 0.21], dtype=np.float32)[None, None, :] * (0.90 + 0.20 * bbrush[..., None])
    edge_hi = np.clip(1.0 - np.abs(bmask - 0.75) / 0.25, 0.0, 1.0) * 0.08
    brick_alb = np.clip(
        bmortar * (1.0 - bmask[..., None])
        + (bcol * (0.90 + 0.20 * bbrush[..., None] + edge_hi[..., None])) * bmask[..., None],
        0.0, 1.0,
    )
    brick_h = np.clip(np.power(bmask, 0.6) * 0.85 + (bbrush - 0.5) * 0.12 * bmask, 0.0, 1.0)
    brick_rgh = np.clip(0.94 * (1.0 - bmask) + (0.72 + 0.16 * bbrush) * bmask, 0.0, 1.0)
    out["brick"] = _write_set("brick", brick_alb, _height_to_normal(brick_h, 4.2), brick_rgh)

    # --- 2. Warm Cream Limewash Plaster ---
    p_n = _tileable_fbm(size, 821, [(4, 0.55), (12, 0.30), (28, 0.15)])
    p_n2 = _tileable_fbm(size, 823, [(8, 0.6), (20, 0.4)])
    p_c0 = np.array([0.74, 0.68, 0.59], dtype=np.float32)
    p_c1 = np.array([0.85, 0.80, 0.70], dtype=np.float32)
    plaster_alb = np.clip(p_c0 * (1.0 - p_n[..., None]) + p_c1 * p_n[..., None], 0.0, 1.0)
    plaster_rgh = np.clip(0.84 + 0.12 * p_n2, 0.0, 1.0)
    out["plaster"] = _write_set("plaster", plaster_alb, _height_to_normal(p_n * 0.6 + p_n2 * 0.4, 1.4), plaster_rgh)

    # --- 3. Painterly Dark Oak Timber ---
    grain = _tileable_fbm(size, 831, [(6, 0.45), (18, 0.35), (42, 0.20)], stretch_x=0.35, stretch_y=3.2)
    plank_seam = np.exp(-((np.abs((xx * 4.0) % 1.0 - 0.5) - 0.48) / 0.015) ** 2)
    t_c0 = np.array([0.21, 0.14, 0.10], dtype=np.float32)
    t_c1 = np.array([0.35, 0.24, 0.17], dtype=np.float32)
    timber_alb = np.clip((t_c0 * (1.0 - grain[..., None]) + t_c1 * grain[..., None]) * (1.0 - 0.35 * plank_seam[..., None]), 0.0, 1.0)
    timber_h = np.clip(grain * 0.8 - plank_seam * 0.45, 0.0, 1.0)
    timber_rgh = np.clip(0.68 + 0.22 * (1.0 - grain), 0.0, 1.0)
    out["timber"] = _write_set("timber", timber_alb, _height_to_normal(timber_h, 2.8), timber_rgh)

    # --- 4. Red & Cream Striped Market Stall Canvas ---
    stripes = (np.floor(xx * 14.0).astype(np.int32) % 2).astype(np.float32)
    weave = _tileable_fbm(size, 841, [(12, 0.5), (36, 0.5)])
    c_red = np.array([0.62, 0.20, 0.16], dtype=np.float32)
    c_cream = np.array([0.85, 0.78, 0.64], dtype=np.float32)
    awn_alb = np.clip(
        (c_red * stripes[..., None] + c_cream * (1.0 - stripes[..., None])) * (0.90 + 0.18 * weave[..., None]),
        0.0, 1.0,
    )
    awn_rgh = np.clip(0.84 + 0.10 * weave, 0.0, 1.0)
    out["awning_stripe"] = _write_set("awning_stripe", awn_alb, _height_to_normal(weave, 1.2), awn_rgh)

    # --- 5. Dark Reflective Diamond-Leaded Glass ---
    d1 = np.abs(((xx + yy) * 7.0) % 1.0 - 0.5)
    d2 = np.abs(((xx - yy + 2.0) * 7.0) % 1.0 - 0.5)
    lead = np.clip(1.0 - np.minimum(d1, d2) / 0.045, 0.0, 1.0)
    gvar = _tileable_fbm(size, 851, [(6, 0.6), (14, 0.4)])
    glass_bg = np.array([0.13, 0.14, 0.15], dtype=np.float32) + np.array([0.10, 0.07, 0.03], dtype=np.float32) * (1.0 - yy[..., None]) * gvar[..., None]
    lead_col = np.array([0.07, 0.07, 0.08], dtype=np.float32)
    glass_alb = np.clip(glass_bg * (1.0 - lead[..., None]) + lead_col * lead[..., None], 0.0, 1.0)
    glass_rgh = np.clip(0.18 * (1.0 - lead) + 0.72 * lead, 0.0, 1.0)
    out["leaded_glass"] = _write_set("leaded_glass", glass_alb, _height_to_normal(lead, 2.0), glass_rgh)

    # --- 6. Weathered Limestone Quoins & Steps (natural warm stone, blends seamlessly with brick!) ---
    sn = _tileable_fbm(size, 861, [(6, 0.55), (16, 0.30), (36, 0.15)])
    sc0 = np.array([0.48, 0.47, 0.45], dtype=np.float32)
    sc1 = np.array([0.62, 0.60, 0.57], dtype=np.float32)
    stone_alb = np.clip(sc0 * (1.0 - sn[..., None]) + sc1 * sn[..., None], 0.0, 1.0)
    stone_rgh = np.clip(0.72 + 0.18 * sn, 0.0, 1.0)
    out["stone_quoin"] = _write_set("stone_quoin", stone_alb, _height_to_normal(sn, 2.4), stone_rgh)

    return out


def _write_set(name: str, alb: np.ndarray, nrm: np.ndarray, rgh: np.ndarray) -> dict[str, str]:
    ap = os.path.join(TEX_DIR, f"{name}_albedo.png")
    np_ = os.path.join(TEX_DIR, f"{name}_normal.png")
    rp = os.path.join(TEX_DIR, f"{name}_rough.png")
    write_png_rgb(ap, (np.clip(alb, 0.0, 1.0) * 255.0).astype(np.uint8))
    write_png_rgb(np_, nrm)
    write_png_gray(rp, (np.clip(rgh, 0.0, 1.0) * 255.0).astype(np.uint8))
    return {"albedo": ap, "normal": np_, "rough": rp}


def _make_mat(
    name: str,
    tex_set: dict[str, str] | None = None,
    base_srgb: tuple[float, float, float] = (0.7, 0.7, 0.7),
    rough: float = 0.78,
    metal: float = 0.0,
    emission_srgb: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    normal_strength: float = 0.9,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if tex_set is not None:
        img_a = bpy.data.images.load(tex_set["albedo"], check_existing=True)
        img_a.pack()
        ta = nt.nodes.new("ShaderNodeTexImage")
        ta.image = img_a
        nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])

        if "rough" in tex_set and os.path.exists(tex_set["rough"]):
            img_r = bpy.data.images.load(tex_set["rough"], check_existing=True)
            img_r.colorspace_settings.name = "Non-Color"
            img_r.pack()
            tr = nt.nodes.new("ShaderNodeTexImage")
            tr.image = img_r
            nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])

        if "normal" in tex_set and os.path.exists(tex_set["normal"]):
            img_n = bpy.data.images.load(tex_set["normal"], check_existing=True)
            img_n.colorspace_settings.name = "Non-Color"
            img_n.pack()
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = img_n
            nmap = nt.nodes.new("ShaderNodeNormalMap")
            nmap.inputs["Strength"].default_value = normal_strength
            nt.links.new(tn.outputs["Color"], nmap.inputs["Color"])
            nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        bsdf.inputs["Base Color"].default_value = _srgb(*base_srgb)

    if emission_srgb is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = _srgb(*emission_srgb)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def _add_bevel_smooth(obj: bpy.types.Object, width: float = 0.014, segs: int = 2) -> None:
    bev = obj.modifiers.new("Bevel", "BEVEL")
    bev.width = width
    bev.segments = segs
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(32.0)
    bev.harden_normals = False
    tri = obj.modifiers.new("Triangulate", "TRIANGULATE")
    tri.quad_method = "BEAUTY"
    tri.ngon_method = "BEAUTY"
    for p in obj.data.polygons:
        p.use_smooth = True


def _wire_vertex_ao_on_collection(col: bpy.types.Collection) -> None:
    """Wire Vertex Color attribute 'Col' into Principled BSDF Base Color so glTF exports BVH AO!"""
    wired: set[int] = set()
    for obj in col.objects:
        if obj.type != "MESH":
            continue
        for mat in obj.data.materials:
            if mat is None or id(mat) in wired or not mat.use_nodes:
                continue
            wired.add(id(mat))
            nt = mat.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None:
                continue
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            bc = bsdf.inputs["Base Color"]
            if bc.is_linked:
                src = bc.links[0].from_socket
                nt.links.remove(bc.links[0])
                nt.links.new(src, mix.inputs["A"])
            else:
                mix.inputs["A"].default_value = tuple(bc.default_value)
            nt.links.new(vc.outputs["Color"], mix.inputs["B"])
            nt.links.new(mix.outputs["Result"], bc)


def _box(bm: bmesh.types.BMesh, center: Vector, size: Vector, mat_index: int = 0) -> None:
    bm_add_box(bm, (size.x, size.y, size.z), (center.x, center.y, center.z), mat_idx=mat_index)


def _sphere(bm: bmesh.types.BMesh, center: Vector, rad: float, mat_index: int = 0, subdiv: int = 2) -> None:
    bm_add_sphere(bm, rad, (center.x, center.y, center.z), subdivisions=subdiv, mat_idx=mat_index)


def _tube(bm: bmesh.types.BMesh, stations: list[tuple[Vector, float, float]], segs: int = 12, mat_index: int = 0) -> None:
    pts = [(p.x, p.y, p.z) for p, _, _ in stations]
    rads = [(rx, ry) for _, rx, ry in stations]
    bm_add_loft_tube(bm, pts, rads, segments=segs, mat_idx=mat_index)


# ---------------------------------------------------------------------------
# 2. Hero Foreground Ornate Wrought-Iron Street Lantern
# ---------------------------------------------------------------------------

def build_hero_lantern(tex_sets: dict[str, dict[str, str]]) -> None:
    clear_scene()
    col = get_or_create_collection("col_hero_lantern")

    m_stone = _make_mat("Mat_Lantern_Stone", tex_sets["stone_quoin"], rough=0.80)
    m_iron = _make_mat("Mat_Lantern_Iron", None, base_srgb=(0.14, 0.15, 0.17), rough=0.42, metal=0.72)
    m_glass = _make_mat(
        "Mat_Lantern_FrostedGlass",
        None,
        base_srgb=(1.0, 0.90, 0.56),
        rough=0.22,
        emission_srgb=(1.0, 0.80, 0.36),
        emission_strength=1.55,
    )
    m_core = _make_mat(
        "Mat_Lantern_WarmCore",
        None,
        base_srgb=(1.0, 0.96, 0.78),
        rough=0.10,
        emission_srgb=(1.0, 0.92, 0.62),
        emission_strength=2.2,
    )

    bm = bmesh.new()
    # Stepped chamfered stone plinth (matches reference left foreground lantern!)
    _box(bm, Vector((0, 0, 0.07)), Vector((0.50, 0.50, 0.14)), mat_index=0)
    _box(bm, Vector((0, 0, 0.19)), Vector((0.40, 0.40, 0.11)), mat_index=0)
    _box(bm, Vector((0, 0, 0.27)), Vector((0.32, 0.32, 0.06)), mat_index=0)

    # Ornate cast-iron base pedestal & tapered fluted post
    post_stations = [
        (Vector((0, 0, 0.29)), 0.13, 0.13),
        (Vector((0, 0, 0.42)), 0.115, 0.115),
        (Vector((0, 0, 0.52)), 0.088, 0.088),
        (Vector((0, 0, 0.64)), 0.075, 0.075),
        (Vector((0, 0, 0.92)), 0.092, 0.092),
        (Vector((0, 0, 1.00)), 0.068, 0.068),
        (Vector((0, 0, 2.25)), 0.056, 0.056),
        (Vector((0, 0, 2.34)), 0.072, 0.072),
        (Vector((0, 0, 2.42)), 0.054, 0.054),
        (Vector((0, 0, 3.28)), 0.048, 0.048),
        (Vector((0, 0, 3.42)), 0.060, 0.060),
        (Vector((0, 0, 3.60)), 0.022, 0.022),
        (Vector((0, 0, 3.74)), 0.004, 0.004),
    ]
    _tube(bm, post_stations, segs=12, mat_index=1)

    # Graceful curved wrought-iron bracket arm extending to +X (toward center square)
    arm_pts = []
    for i in range(13):
        t = i / 12.0
        x = 0.04 + t * 0.68
        z = 3.16 + math.sin(t * math.pi * 0.85) * 0.28 - (t * t) * 0.10
        r = 0.028 * (1.0 - 0.30 * t)
        arm_pts.append((Vector((x, 0.0, z)), r, r))
    _tube(bm, arm_pts, segs=8, mat_index=1)

    # Decorative lower S-scroll brace under bracket arm
    brace_pts = []
    for i in range(11):
        t = i / 10.0
        x = 0.05 + t * 0.44
        z = 2.66 + t * 0.56 + math.sin(t * math.pi) * 0.09
        brace_pts.append((Vector((x, 0.0, z)), 0.015, 0.015))
    _tube(bm, brace_pts, segs=8, mat_index=1)

    # Hanging lantern assembly centered at x = 0.70, z = 2.95
    lx = 0.70
    # Hanging loop & finial cap
    _tube(bm, [
        (Vector((lx, 0, 3.30)), 0.018, 0.018),
        (Vector((lx, 0, 3.19)), 0.045, 0.045),
        (Vector((lx, 0, 3.06)), 0.165, 0.165),
        (Vector((lx, 0, 2.99)), 0.255, 0.255),
        (Vector((lx, 0, 2.94)), 0.225, 0.225),
    ], segs=4, mat_index=1)

    # Glowing tapered frosted amber glass core
    _tube(bm, [
        (Vector((lx, 0, 2.95)), 0.185, 0.185),
        (Vector((lx, 0, 2.52)), 0.135, 0.135),
    ], segs=4, mat_index=2)
    # Inner bright warm flame glow core
    _sphere(bm, Vector((lx, 0, 2.74)), 0.065, mat_index=3, subdiv=2)

    # 4 corner wrought-iron cage ribs
    for k in range(4):
        ang = (k + 0.5) * (math.pi * 0.5)
        ca, sa = math.cos(ang), math.sin(ang)
        p_top = Vector((lx + ca * 0.195, sa * 0.195, 2.96))
        p_bot = Vector((lx + ca * 0.145, sa * 0.145, 2.50))
        _tube(bm, [(p_top, 0.014, 0.014), (p_bot, 0.014, 0.014)], segs=6, mat_index=1)

    # Lower iron collar & finial drop
    _tube(bm, [
        (Vector((lx, 0, 2.53)), 0.165, 0.165),
        (Vector((lx, 0, 2.46)), 0.125, 0.125),
        (Vector((lx, 0, 2.38)), 0.036, 0.036),
        (Vector((lx, 0, 2.31)), 0.008, 0.008),
    ], segs=8, mat_index=1)

    obj = make_mesh_object("HeroLantern_Mesh", bm, col, [m_stone, m_iron, m_glass, m_core])
    uv_box_project(obj, tex_scale=1.2)
    _add_bevel_smooth(obj, width=0.006, segs=1)
    bake_collection_vertex_ao(col, samples=20, max_dist=1.6)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_lantern_stylized.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


# ---------------------------------------------------------------------------
# 3. Hero Right-Foreground Flemish Brick & Half-Timbered Guildhouse
# ---------------------------------------------------------------------------

def build_hero_guildhouse_right(tex_sets: dict[str, dict[str, str]]) -> None:
    """Build the iconic 2-story brick + overhanging half-timbered Bruges guildhouse on the right."""
    clear_scene()
    col = get_or_create_collection("col_hero_guildhouse")

    m_brick = _make_mat("Mat_GH_Brick", tex_sets["brick"], rough=0.82, normal_strength=1.05)
    m_plaster = _make_mat("Mat_GH_Plaster", tex_sets["plaster"], rough=0.86, normal_strength=0.6)
    m_timber = _make_mat("Mat_GH_Timber", tex_sets["timber"], rough=0.76, normal_strength=0.9)
    m_quoin = _make_mat("Mat_GH_QuoinStone", tex_sets["stone_quoin"], rough=0.78, normal_strength=0.85)
    m_glass = _make_mat("Mat_GH_LeadedGlass", tex_sets["leaded_glass"], rough=0.22, normal_strength=0.7)
    m_shutter = _make_mat("Mat_GH_ShutterGreen", None, base_srgb=(0.19, 0.27, 0.21), rough=0.80)
    m_roof = _make_mat("Mat_GH_RoofTile", tex_sets["brick"], rough=0.74, normal_strength=0.95)
    m_foliage = _make_mat("Mat_GH_FlowerGreen", None, base_srgb=(0.24, 0.36, 0.18), rough=0.82)

    mats = [m_brick, m_plaster, m_timber, m_quoin, m_glass, m_shutter, m_roof, m_foliage]

    bm = bmesh.new()
    W, D = 6.6, 7.2
    H1 = 3.25
    H2 = 2.85

    # 1. Ground-floor stone foundation plinth
    _box(bm, Vector((0, 0, 0.22)), Vector((W + 0.22, D + 0.22, 0.44)), mat_index=3)

    # 2. Ground-floor Flemish brick masonry block
    _box(bm, Vector((0, 0, 0.44 + (H1 - 0.44) * 0.5)), Vector((W, D, H1 - 0.44)), mat_index=0)

    # 3. Prominent alternating chamfered weathered stone quoins on ALL 4 corners!
    quoin_h = 0.34
    for cx_s in (-1.0, 1.0):
        for cy_s in (-1.0, 1.0):
            for qi in range(8):
                qz = 0.44 + (qi + 0.5) * quoin_h
                long_x = (qi % 2 == 0)
                qx_sz = 0.52 if long_x else 0.30
                qy_sz = 0.30 if long_x else 0.52
                px = cx_s * (W * 0.5 + 0.032 - qx_sz * 0.5)
                py = cy_s * (D * 0.5 + 0.032 - qy_sz * 0.5)
                _box(bm, Vector((px, py, qz)), Vector((qx_sz, qy_sz, quoin_h - 0.030)), mat_index=3)

    # 4. Windows helper
    def _add_window(center: Vector, face_dir: str, ww: float, wh: float, with_shutters: bool = True, with_box: bool = False) -> None:
        if face_dir == "-Y":
            y0 = -D * 0.5 if center.z < H1 else -(D + 0.44) * 0.5
            _box(bm, Vector((center.x, y0 - 0.05, center.z)), Vector((ww + 0.22, 0.14, wh + 0.22)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.09, center.z)), Vector((ww, 0.06, wh)), mat_index=4)
            _box(bm, Vector((center.x, y0 - 0.13, center.z)), Vector((0.07, 0.05, wh)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.13, center.z)), Vector((ww, 0.05, 0.07)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.14, center.z - wh * 0.5 - 0.09)), Vector((ww + 0.34, 0.24, 0.13)), mat_index=3)
            if with_shutters:
                sw = ww * 0.46
                for side in (-1.0, 1.0):
                    _box(bm, Vector((center.x + side * (ww * 0.5 + sw * 0.5 + 0.08), y0 - 0.12, center.z)), Vector((sw, 0.06, wh + 0.06)), mat_index=5)
            if with_box:
                _box(bm, Vector((center.x, y0 - 0.20, center.z - wh * 0.5 - 0.02)), Vector((ww * 0.92, 0.18, 0.16)), mat_index=2)
                _box(bm, Vector((center.x, y0 - 0.20, center.z - wh * 0.5 + 0.10)), Vector((ww * 0.84, 0.16, 0.14)), mat_index=7)
        elif face_dir == "-X":
            x0 = -W * 0.5 if center.z < H1 else -(W + 0.44) * 0.5
            _box(bm, Vector((x0 - 0.05, center.y, center.z)), Vector((0.14, ww + 0.22, wh + 0.22)), mat_index=2)
            _box(bm, Vector((x0 - 0.09, center.y, center.z)), Vector((0.06, ww, wh)), mat_index=4)
            _box(bm, Vector((x0 - 0.13, center.y, center.z)), Vector((0.05, 0.07, wh)), mat_index=2)
            _box(bm, Vector((x0 - 0.13, center.y, center.z)), Vector((0.05, ww, 0.07)), mat_index=2)
            _box(bm, Vector((x0 - 0.14, center.y, center.z - wh * 0.5 - 0.09)), Vector((0.24, ww + 0.34, 0.13)), mat_index=3)
            if with_shutters:
                sw = ww * 0.46
                for side in (-1.0, 1.0):
                    _box(bm, Vector((x0 - 0.12, center.y + side * (ww * 0.5 + sw * 0.5 + 0.08), center.z)), Vector((0.06, sw, wh + 0.06)), mat_index=5)
            if with_box:
                _box(bm, Vector((x0 - 0.20, center.y, center.z - wh * 0.5 - 0.02)), Vector((0.18, ww * 0.92, 0.16)), mat_index=2)
                _box(bm, Vector((x0 - 0.20, center.y, center.z - wh * 0.5 + 0.10)), Vector((0.16, ww * 0.84, 0.14)), mat_index=7)

    # Front (-Y) brick-floor window
    _add_window(Vector((-0.3, 0, 1.78)), "-Y", 1.15, 1.18, with_shutters=True)
    # Left (-X) brick-floor door + 3-step stone stoop + shuttered window!
    door_y = 0.65
    _box(bm, Vector((-W * 0.5 - 0.06, door_y, 1.48)), Vector((0.16, 1.32, 2.25)), mat_index=2)
    _box(bm, Vector((-W * 0.5 - 0.10, door_y, 1.44)), Vector((0.08, 1.06, 2.08)), mat_index=2)
    for si in range(3):
        sh = 0.16 * (3 - si)
        sx = -W * 0.5 - 0.25 - si * 0.28
        _box(bm, Vector((sx, door_y, sh * 0.5)), Vector((0.36, 1.68, sh)), mat_index=3)
    _add_window(Vector((0, -1.65, 1.78)), "-X", 0.95, 1.08, with_shutters=True, with_box=True)

    # 5. Jettied overhanging 2nd story
    W2, D2 = W + 0.44, D + 0.44
    _box(bm, Vector((0, 0, H1 + 0.11)), Vector((W2 + 0.10, D2 + 0.10, 0.24)), mat_index=2)
    for cx in np.linspace(-W * 0.45, W * 0.45, 5):
        _box(bm, Vector((cx, -D * 0.5 - 0.12, H1 - 0.16)), Vector((0.18, 0.30, 0.34)), mat_index=2)
    for cy in np.linspace(-D * 0.45, D * 0.45, 5):
        _box(bm, Vector((-W * 0.5 - 0.12, cy, H1 - 0.16)), Vector((0.30, 0.18, 0.34)), mat_index=2)

    _box(bm, Vector((0, 0, H1 + 0.22 + (H2 - 0.22) * 0.5)), Vector((W2, D2, H2 - 0.22)), mat_index=1)

    z_top = H1 + H2
    _box(bm, Vector((0, 0, z_top - 0.10)), Vector((W2 + 0.12, D2 + 0.12, 0.22)), mat_index=2)
    _box(bm, Vector((0, 0, H1 + 1.32)), Vector((W2 + 0.08, D2 + 0.08, 0.16)), mat_index=2)
    for vx in np.linspace(-W2 * 0.5, W2 * 0.5, 5):
        _box(bm, Vector((vx, -D2 * 0.5 - 0.03, H1 + H2 * 0.5)), Vector((0.20, 0.10, H2)), mat_index=2)
        _box(bm, Vector((vx, D2 * 0.5 + 0.03, H1 + H2 * 0.5)), Vector((0.20, 0.10, H2)), mat_index=2)
    for vy in np.linspace(-D2 * 0.5, D2 * 0.5, 5):
        _box(bm, Vector((-W2 * 0.5 - 0.03, vy, H1 + H2 * 0.5)), Vector((0.10, 0.20, H2)), mat_index=2)
        _box(bm, Vector((W2 * 0.5 + 0.03, vy, H1 + H2 * 0.5)), Vector((0.10, 0.20, H2)), mat_index=2)

    _add_window(Vector((-0.3, 0, H1 + 1.55)), "-Y", 1.05, 1.32, with_shutters=False)
    _add_window(Vector((0, -1.65, H1 + 1.55)), "-X", 0.92, 1.15, with_shutters=True)
    _add_window(Vector((0, 0.85, H1 + 1.55)), "-X", 0.92, 1.15, with_shutters=True)

    # 6. Steep pitched Flemish gable roof
    ridge_h = 3.2
    ov_x = 0.52
    ov_y = 0.58
    for ys in (-1.0, 1.0):
        vy0 = ys * (D2 * 0.5)
        vy1 = ys * (D2 * 0.5 - 0.35)
        v_bl = bm.verts.new((-W2 * 0.5, vy0, z_top))
        v_br = bm.verts.new((W2 * 0.5, vy0, z_top))
        v_tp = bm.verts.new((0.0, vy0, z_top + ridge_h))
        v_bl2 = bm.verts.new((-W2 * 0.5, vy1, z_top))
        v_br2 = bm.verts.new((W2 * 0.5, vy1, z_top))
        v_tp2 = bm.verts.new((0.0, vy1, z_top + ridge_h))
        f1 = bm.faces.new((v_bl, v_br, v_tp) if ys < 0 else (v_br, v_bl, v_tp))
        f1.material_index = 1
        f2 = bm.faces.new((v_br2, v_bl2, v_tp2) if ys < 0 else (v_bl2, v_br2, v_tp2))
        f2.material_index = 1

    slope_len = math.hypot(W2 * 0.5 + ov_x, ridge_h)
    slope_ang = math.atan2(ridge_h, W2 * 0.5 + ov_x)
    for side in (-1.0, 1.0):
        mid_x = side * (W2 * 0.5 + ov_x) * 0.5
        mid_z = z_top + ridge_h * 0.5 + 0.10
        rot = Euler((0.0, side * slope_ang, 0.0), "XYZ").to_matrix().to_4x4()
        mat_xform = Matrix.Translation((mid_x, 0.0, mid_z)) @ rot
        ret = bmesh.ops.create_cube(bm, size=1.0)
        for v in ret["verts"]:
            v.co = mat_xform @ Vector((v.co.x * (slope_len + 0.25), v.co.y * (D2 + ov_y * 2.0), v.co.z * 0.24))
        for f in set(f for v in ret["verts"] for f in v.link_faces):
            f.material_index = 6

    _box(bm, Vector((0, 0, z_top + ridge_h + 0.20)), Vector((0.30, D2 + ov_y * 2.1, 0.26)), mat_index=2)
    _box(bm, Vector((0.9, 1.4, z_top + ridge_h + 0.45)), Vector((0.88, 0.88, 1.8)), mat_index=0)
    _box(bm, Vector((0.9, 1.4, z_top + ridge_h + 1.42)), Vector((1.02, 1.02, 0.18)), mat_index=3)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = make_mesh_object("HeroGuildhouseRight_Mesh", bm, col, mats)
    uv_box_project(obj, tex_scale=0.45)
    _add_bevel_smooth(obj, width=0.016, segs=1)
    bake_collection_vertex_ao(col, samples=24, max_dist=2.4)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_guildhouse_right.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


# ---------------------------------------------------------------------------
# 4. Hero Foreground Market Stall + Produce Baskets + 2 Hooped Oak Barrels
# ---------------------------------------------------------------------------

def build_hero_market_stall(tex_sets: dict[str, dict[str, str]]) -> None:
    clear_scene()
    col = get_or_create_collection("col_hero_market_stall")

    m_timber = _make_mat("Mat_Stall_Timber", tex_sets["timber"], rough=0.78, normal_strength=0.9)
    m_awning = _make_mat("Mat_Stall_Awning", tex_sets["awning_stripe"], rough=0.86, normal_strength=0.6)
    m_iron = _make_mat("Mat_Stall_Iron", None, base_srgb=(0.18, 0.18, 0.20), rough=0.46, metal=0.72)
    m_wicker = _make_mat("Mat_Stall_Wicker", None, base_srgb=(0.56, 0.42, 0.26), rough=0.88)
    m_greens = _make_mat("Mat_Stall_ProduceGreen", None, base_srgb=(0.25, 0.42, 0.18), rough=0.72)
    m_orange = _make_mat("Mat_Stall_ProduceOrange", None, base_srgb=(0.74, 0.36, 0.14), rough=0.68)
    m_bread = _make_mat("Mat_Stall_ProduceBread", None, base_srgb=(0.68, 0.48, 0.25), rough=0.78)
    mats = [m_timber, m_awning, m_iron, m_wicker, m_greens, m_orange, m_bread]

    bm = bmesh.new()
    W, D = 3.25, 1.55

    _box(bm, Vector((0, 0, 0.44)), Vector((W - 0.10, D - 0.10, 0.88)), mat_index=0)
    _box(bm, Vector((0, 0, 0.92)), Vector((W + 0.14, D + 0.16, 0.10)), mat_index=0)

    for sx in (-1.0, 1.0):
        _box(bm, Vector((sx * (W * 0.5 - 0.08), -D * 0.5 + 0.08, 1.18)), Vector((0.12, 0.12, 2.36)), mat_index=0)
        _box(bm, Vector((sx * (W * 0.5 - 0.08), D * 0.5 - 0.08, 1.32)), Vector((0.12, 0.12, 2.64)), mat_index=0)
    _box(bm, Vector((0, -D * 0.5 + 0.08, 2.30)), Vector((W + 0.18, 0.11, 0.11)), mat_index=0)
    _box(bm, Vector((0, D * 0.5 - 0.08, 2.58)), Vector((W + 0.18, 0.11, 0.11)), mat_index=0)

    rot_awn = Euler((math.radians(-14.0), 0.0, 0.0), "XYZ").to_matrix().to_4x4()
    ret = bmesh.ops.create_cube(bm, size=1.0)
    for v in ret["verts"]:
        v.co = (Matrix.Translation((0.0, 0.0, 2.50)) @ rot_awn) @ Vector((v.co.x * (W + 0.58), v.co.y * (D + 0.72), v.co.z * 0.07))
    for f in set(f for v in ret["verts"] for f in v.link_faces):
        f.material_index = 1

    # Hanging front awning valance flap seamlessly meeting the sloped awning lip!
    _box(bm, Vector((0.0, -D * 0.5 - 0.33, 2.24)), Vector((W + 0.56, 0.05, 0.22)), mat_index=1)

    for bi, (bx, mat_prod) in enumerate([(-1.05, 4), (-0.35, 5), (0.35, 4), (1.05, 6)]):
        _box(bm, Vector((bx, -0.05, 1.07)), Vector((0.56, 0.62, 0.20)), mat_index=3)
        for pi in range(5):
            ang = pi * 1.25 + bi
            px = bx + math.cos(ang) * 0.14
            py = -0.05 + math.sin(ang) * 0.16
            _sphere(bm, Vector((px, py, 1.19 + (pi % 2) * 0.04)), 0.11, mat_index=mat_prod, subdiv=1)

    def _add_barrel(cx: float, cy: float, h: float, r_mid: float) -> None:
        r_end = r_mid * 0.80
        st = [
            (Vector((cx, cy, 0.0)), r_end, r_end),
            (Vector((cx, cy, h * 0.22)), r_mid * 0.94, r_mid * 0.94),
            (Vector((cx, cy, h * 0.50)), r_mid, r_mid),
            (Vector((cx, cy, h * 0.78)), r_mid * 0.94, r_mid * 0.94),
            (Vector((cx, cy, h)), r_end, r_end),
        ]
        _tube(bm, st, segs=14, mat_index=0)
        for hz, hr in [(h * 0.18, r_mid * 0.94), (h * 0.82, r_mid * 0.94)]:
            _tube(bm, [
                (Vector((cx, cy, hz - 0.03)), hr + 0.014, hr + 0.014),
                (Vector((cx, cy, hz + 0.03)), hr + 0.014, hr + 0.014),
            ], segs=14, mat_index=2)

    _add_barrel(W * 0.5 + 0.44, -0.22, 0.92, 0.34)
    _add_barrel(W * 0.5 + 0.98, 0.24, 0.86, 0.31)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = make_mesh_object("HeroMarketStall_Mesh", bm, col, mats)
    uv_box_project(obj, tex_scale=0.65)
    _add_bevel_smooth(obj, width=0.010, segs=1)
    bake_collection_vertex_ao(col, samples=20, max_dist=1.8)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_market_stall.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    tex_sets = generate_stylized_arch_textures(1024)
    build_hero_lantern(tex_sets)
    build_hero_guildhouse_right(tex_sets)
    build_hero_market_stall(tex_sets)
    print("ALL HERO TOON SLICE ENV ASSETS BUILT!")


if __name__ == "__main__":
    main()
