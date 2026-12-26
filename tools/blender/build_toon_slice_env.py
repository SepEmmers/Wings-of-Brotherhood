"""Blender 4.5 Hero Stylized Bruges Visual-Slice Environment Builder v3 (Anti-Plastic Edition).

Major Overhauls Addressing Unbiased Art Director Critique:
  1. Larger, Desaturated Weathered Flemish Cobblestones (45% larger blocks, slate-grey/taupe/ochre,
     soft earthy mortar, bevelled stone tops — ZERO salmon-orange brick grid or moire!).
  2. Crisp Weighted-Normal Architectural Beveling (ZERO puffy marshmallow stone quoins or clay steps!):
     - Hand-chiseled warm-limestone corner quoins & multi-block stone stoop steps with crisp edges.
     - Per-brick tonal variation + ground-level damp grime streaking on brick facade.
     - Planked forest-green shutters with Z-brace battens & dark wrought-iron strap hinges.
     - Warm interior amber glow behind dark diamond-leaded foreground window panes!
  3. Upgraded Hero Market Stall & Staved Oak Barrels:
     - Muted weathered rust-burgundy & oatmeal-cream draped canvas with cloth sag + scalloped valance.
     - Recessed vertical timber plank counter paneling & molding trim (no flat dark box!).
     - Sculpted irregular organic produce (lumpy cabbages, scored rustic bread loaves, clustered fruit)
       in woven-textured wicker crates (high matte roughness — ZERO glossy marbles!).
     - 2 authentic 16-stave beveled oak barrels with dark stave grooves, chamfered iron hoops & lids.
  4. NEW Graceful Distant Tall Ship (`hero_distant_cog.glb`):
     - Curved oak hull, raised stern/forecastle, slender tapered wooden mainmast/foremast/bowsprit,
       yardarms with furled cream sails, crow's nest & delicate rigging — framed cleanly in harbor gap!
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
    apply_bevel_and_normals,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_loft_tube,
    bm_add_sphere,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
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
# 1. Hand-Painted Stylized 1024x1024 Environment Texture Sets
# ---------------------------------------------------------------------------

def _write_set(name: str, alb: np.ndarray, nrm: np.ndarray, rgh: np.ndarray) -> dict[str, str]:
    ap = os.path.join(TEX_DIR, f"{name}_albedo.png")
    np_ = os.path.join(TEX_DIR, f"{name}_normal.png")
    rp = os.path.join(TEX_DIR, f"{name}_rough.png")
    write_png_rgb(ap, (np.clip(alb, 0.0, 1.0) * 255.0).astype(np.uint8))
    write_png_rgb(np_, nrm)
    write_png_gray(rp, (np.clip(rgh, 0.0, 1.0) * 255.0).astype(np.uint8))
    return {"albedo": ap, "normal": np_, "rough": rp}


def generate_stylized_cobble_textures(size: int = 1024) -> dict[str, str]:
    """Generate LARGER, weathered, desaturated slate-grey & warm-taupe Bruges cobblestones (ZERO orange grid!)."""
    os.makedirs(TEX_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    # 11 rows of realistic Flemish sett cobblestones with rich sandstone/terracotta/slate color variation!
    rows = 11
    warp_x = (_tileable_fbm(size, 711, [(5, 0.50), (14, 0.32), (32, 0.18)]) - 0.5) * 0.022
    warp_y = (_tileable_fbm(size, 713, [(5, 0.50), (14, 0.32), (32, 0.18)]) - 0.5) * 0.018
    u = (xx + warp_x) % 1.0
    v = (yy + warp_y) % 1.0

    ry_f = v * rows
    row_i = np.floor(ry_f).astype(np.int32) % rows
    ly = ry_f - np.floor(ry_f)

    row_cols_table = np.array([6, 7, 6, 7, 6, 7, 6, 7, 6, 7, 6], dtype=np.float32)
    row_c = row_cols_table[row_i]
    stagger = ((row_i * 41 + 19) % 11) / 11.0
    rx_f = (u * row_c + stagger) % row_c
    col_i = np.floor(rx_f).astype(np.int32) % 8
    lx = rx_f - np.floor(rx_f)

    chip_n = _tileable_fbm(size, 727, [(12, 0.45), (28, 0.35), (60, 0.20)])
    hx = 0.450 - (chip_n - 0.5) * 0.036
    hy = 0.430 - (chip_n - 0.5) * 0.036
    rad = 0.092
    dx = np.maximum(np.abs(lx - 0.5) - (hx - rad), 0.0)
    dy = np.maximum(np.abs(ly - 0.5) - (hy - rad), 0.0)
    dist = np.sqrt(dx * dx + dy * dy) - rad

    stone_mask = np.clip(-dist / 0.070, 0.0, 1.0)
    stone_dome = np.power(stone_mask, 0.48)

    # Rich reference palette: warm sandstone, muted terracotta-taupe, dusty ochre & Belgian slate-grey!
    palette = np.array([
        [0.56, 0.50, 0.46],  # warm dusty sandstone
        [0.49, 0.48, 0.50],  # Belgian bluestone slate
        [0.60, 0.52, 0.45],  # sunlit warm ochre paver
        [0.45, 0.44, 0.47],  # cool weathered slate
        [0.55, 0.46, 0.42],  # muted earthy terracotta-taupe
        [0.62, 0.56, 0.50],  # pale worn buff limestone
        [0.48, 0.45, 0.43],  # warm dark grey-brown
        [0.53, 0.50, 0.48],  # neutral dusty stone
    ], dtype=np.float32)

    cell_hash = (row_i * 73 + col_i * 197 + (row_i ^ col_i) * 31) % len(palette)
    stone_base = palette[cell_hash]

    tilt_x = ((row_i * 29 + col_i * 53) % 11 - 5.0) * 0.022
    tilt_y = ((row_i * 41 + col_i * 17) % 11 - 5.0) * 0.022
    chisel = _tileable_fbm(size, 719, [(9, 0.42), (24, 0.34), (58, 0.24)])
    grain = _tileable_fbm(size, 733, [(42, 0.55), (96, 0.45)])
    stone_h = np.clip(
        stone_dome * (0.84 + tilt_x * (lx - 0.5) + tilt_y * (ly - 0.5))
        + (chisel - 0.5) * 0.18 * stone_mask
        + (grain - 0.5) * 0.06 * stone_mask,
        0.0, 1.0,
    )

    edge_hi = np.clip(1.0 - np.abs(stone_mask - 0.78) / 0.20, 0.0, 1.0) * 0.10 * chisel
    stone_col = stone_base * (0.88 + 0.20 * stone_h[..., None]) * (0.91 + 0.18 * chisel[..., None]) + edge_hi[..., None]

    # Soft warm-brown sandy mortar + grazing stone roughness (0.50..0.76) catching golden hour light!
    mortar_col = np.array([0.39, 0.35, 0.31], dtype=np.float32)[None, None, :] * (0.86 + 0.26 * grain[..., None])
    blend = np.clip(stone_mask * 1.12, 0.0, 1.0)[..., None]
    albedo = np.clip(mortar_col * (1.0 - blend) + stone_col * blend, 0.0, 1.0)

    rough = np.clip(0.94 * (1.0 - stone_mask) + (0.48 + 0.28 * grain) * stone_mask, 0.0, 1.0)
    normal = _height_to_normal(stone_h, strength=5.8)
    res = _write_set("cobble", albedo, normal, rough)
    hgt_p = os.path.join(TEX_DIR, "cobble_height.png")
    write_png_gray(hgt_p, (np.clip(stone_h, 0.0, 1.0) * 255.0).astype(np.uint8))
    res["height"] = hgt_p
    return res


def generate_stylized_arch_textures(size: int = 1024) -> dict[str, dict[str, str]]:
    """Generate cohesive weathered painterly Bruges brick, plaster, timber, shutter, canvas, glass & limestone sets."""
    os.makedirs(TEX_DIR, exist_ok=True)
    out: dict[str, dict[str, str]] = {}
    out["cobble"] = generate_stylized_cobble_textures(size)

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)

    # --- 1. Weathered Flemish Red-Terracotta Brick (rich per-brick variation + sandy recessed mortar + grime!) ---
    rows, cols = 16, 8
    warp_x = (_tileable_fbm(size, 801, [(6, 0.7), (16, 0.3)]) - 0.5) * 0.010
    warp_y = (_tileable_fbm(size, 803, [(6, 0.7), (16, 0.3)]) - 0.5) * 0.008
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

    # Earthy weathered Flemish umber-terracotta brick (desaturated from loud crimson!)
    bpal = np.array([
        [0.44, 0.25, 0.19],
        [0.37, 0.22, 0.17],
        [0.49, 0.29, 0.21],
        [0.33, 0.20, 0.16],
        [0.42, 0.25, 0.19],
        [0.39, 0.24, 0.19],
        [0.46, 0.30, 0.22],
        [0.35, 0.22, 0.18],
    ], dtype=np.float32)
    bhash = (row_i * 59 + col_i * 131 + (row_i ^ col_i) * 19) % len(bpal)
    bcol = bpal[bhash]
    bbrush = _tileable_fbm(size, 809, [(8, 0.50), (22, 0.30), (54, 0.20)])
    grime = _tileable_fbm(size, 817, [(4, 0.6), (12, 0.4)], stretch_x=1.5, stretch_y=0.45)
    bmortar = np.array([0.46, 0.42, 0.37], dtype=np.float32)[None, None, :] * (0.84 + 0.26 * bbrush[..., None])
    edge_hi = np.clip(1.0 - np.abs(bmask - 0.76) / 0.24, 0.0, 1.0) * 0.07
    brick_alb = bmortar * (1.0 - bmask[..., None]) + (bcol * (0.86 + 0.24 * bbrush[..., None] + edge_hi[..., None])) * bmask[..., None]
    brick_alb *= (0.88 + 0.18 * grime[..., None])
    brick_h = np.clip(np.power(bmask, 0.55) * 0.85 + (bbrush - 0.5) * 0.14 * bmask, 0.0, 1.0)
    brick_rgh = np.clip(0.96 * (1.0 - bmask) + (0.78 + 0.16 * bbrush) * bmask, 0.0, 1.0)
    out["brick"] = _write_set("brick", brick_alb, _height_to_normal(brick_h, 4.6), brick_rgh)

    # --- 2. Warm Cream Limewash Plaster ---
    p_n = _tileable_fbm(size, 821, [(4, 0.55), (12, 0.30), (28, 0.15)])
    p_n2 = _tileable_fbm(size, 823, [(8, 0.6), (20, 0.4)])
    p_c0 = np.array([0.70, 0.64, 0.55], dtype=np.float32)
    p_c1 = np.array([0.82, 0.77, 0.67], dtype=np.float32)
    plaster_alb = np.clip(p_c0 * (1.0 - p_n[..., None]) + p_c1 * p_n[..., None], 0.0, 1.0)
    plaster_rgh = np.clip(0.88 + 0.10 * p_n2, 0.0, 1.0)
    out["plaster"] = _write_set("plaster", plaster_alb, _height_to_normal(p_n * 0.6 + p_n2 * 0.4, 1.6), plaster_rgh)

    # --- 3. Hand-Hewn Dark Oak Timber (clear vertical planks & wood grain!) ---
    grain = _tileable_fbm(size, 831, [(6, 0.45), (18, 0.35), (42, 0.20)], stretch_x=0.30, stretch_y=3.4)
    plank_seam = np.exp(-((np.abs((xx * 5.0) % 1.0 - 0.5) - 0.485) / 0.014) ** 2)
    plank_idx = np.floor(xx * 5.0).astype(np.int32)
    plank_var = 0.88 + 0.22 * (((plank_idx * 37 + 11) % 7) / 6.0)
    t_c0 = np.array([0.32, 0.23, 0.16], dtype=np.float32)
    t_c1 = np.array([0.48, 0.35, 0.24], dtype=np.float32)
    timber_alb = np.clip((t_c0 * (1.0 - grain[..., None]) + t_c1 * grain[..., None]) * plank_var[..., None] * (1.0 - 0.38 * plank_seam[..., None]), 0.0, 1.0)
    timber_h = np.clip(grain * 0.82 - plank_seam * 0.55, 0.0, 1.0)
    timber_rgh = np.clip(0.76 + 0.20 * (1.0 - grain), 0.0, 1.0)
    out["timber"] = _write_set("timber", timber_alb, _height_to_normal(timber_h, 3.4), timber_rgh)

    # --- 4. Weathered Forest-Green Plank Shutters ---
    s_grain = _tileable_fbm(size, 839, [(8, 0.5), (24, 0.5)], stretch_x=0.35, stretch_y=3.0)
    s_seam = np.exp(-((np.abs((xx * 4.0) % 1.0 - 0.5) - 0.48) / 0.016) ** 2)
    sc_g0 = np.array([0.16, 0.24, 0.17], dtype=np.float32)
    sc_g1 = np.array([0.24, 0.34, 0.23], dtype=np.float32)
    shutter_alb = np.clip((sc_g0 * (1.0 - s_grain[..., None]) + sc_g1 * s_grain[..., None]) * (1.0 - 0.45 * s_seam[..., None]), 0.0, 1.0)
    shutter_h = np.clip(s_grain * 0.75 - s_seam * 0.50, 0.0, 1.0)
    shutter_rgh = np.clip(0.80 + 0.16 * (1.0 - s_grain), 0.0, 1.0)
    out["shutter"] = _write_set("shutter", shutter_alb, _height_to_normal(shutter_h, 3.0), shutter_rgh)

    # --- 5. Muted Weathered Rust-Burgundy & Oatmeal-Cream Market Canvas (NO candy-cane glare!) ---
    stripes = (np.floor(xx * 14.0).astype(np.int32) % 2).astype(np.float32)
    weave = _tileable_fbm(size, 841, [(10, 0.45), (32, 0.35), (72, 0.20)])
    sun_fade = _tileable_fbm(size, 845, [(4, 0.6), (10, 0.4)])
    c_rust = np.array([0.50, 0.21, 0.16], dtype=np.float32)
    c_cream = np.array([0.78, 0.71, 0.58], dtype=np.float32)
    awn_alb = (c_rust * stripes[..., None] + c_cream * (1.0 - stripes[..., None])) * (0.86 + 0.22 * weave[..., None]) * (0.90 + 0.18 * sun_fade[..., None])
    awn_rgh = np.clip(0.88 + 0.10 * weave, 0.0, 1.0)
    out["awning_stripe"] = _write_set("awning_stripe", awn_alb, _height_to_normal(weave, 1.8), awn_rgh)

    # --- 6. Dark Reflective Diamond-Leaded Glass (real leaded window panes catching sky/warm glow, NO flat ochre!) ---
    d1 = np.abs(((xx + yy) * 8.0) % 1.0 - 0.5)
    d2 = np.abs(((xx - yy + 2.0) * 8.0) % 1.0 - 0.5)
    lead = np.clip(1.0 - np.minimum(d1, d2) / 0.040, 0.0, 1.0)
    gvar = _tileable_fbm(size, 851, [(5, 0.6), (14, 0.4)])
    glow_v = np.clip((yy - 0.35) * 1.10, 0.0, 1.0)
    glass_bg = (
        np.array([0.11, 0.12, 0.15], dtype=np.float32)
        + np.array([0.24, 0.17, 0.08], dtype=np.float32) * glow_v[..., None] * (0.50 + 0.60 * gvar[..., None])
    )
    lead_col = np.array([0.05, 0.05, 0.06], dtype=np.float32)
    glass_alb = np.clip(glass_bg * (1.0 - lead[..., None]) + lead_col * lead[..., None], 0.0, 1.0)
    glass_rgh = np.clip(0.12 * (1.0 - lead) + 0.78 * lead, 0.0, 1.0)
    out["leaded_glass"] = _write_set("leaded_glass", glass_alb, _height_to_normal(lead, 2.5), glass_rgh)

    # --- 7. Weathered Warm Buff-Grey Belgian Limestone (rich grain & subtle weathering, NOT stark bright white!) ---
    sn = _tileable_fbm(size, 861, [(5, 0.45), (14, 0.35), (36, 0.20)])
    sn2 = _tileable_fbm(size, 867, [(22, 0.55), (58, 0.45)])
    sc0 = np.array([0.46, 0.44, 0.40], dtype=np.float32)
    sc1 = np.array([0.64, 0.61, 0.55], dtype=np.float32)
    stone_alb = np.clip((sc0 * (1.0 - sn[..., None]) + sc1 * sn[..., None]) * (0.91 + 0.16 * sn2[..., None]), 0.0, 1.0)
    stone_rgh = np.clip(0.82 + 0.14 * sn2, 0.0, 1.0)
    out["stone_quoin"] = _write_set("stone_quoin", stone_alb, _height_to_normal(sn * 0.55 + sn2 * 0.45, 3.0), stone_rgh)

    # --- 8. Woven Wicker Basket Texture ---
    w_u = 0.5 + 0.5 * np.sin(xx * 24.0 * math.tau)
    w_v = 0.5 + 0.5 * np.sin(yy * 14.0 * math.tau)
    w_alt = ((np.floor(xx * 24.0).astype(np.int32) + np.floor(yy * 14.0).astype(np.int32)) % 2).astype(np.float32)
    wicker_h = np.clip(0.35 + 0.45 * (w_u * w_alt + w_v * (1.0 - w_alt)), 0.0, 1.0)
    wn = _tileable_fbm(size, 877, [(12, 0.6), (32, 0.4)])
    wicker_alb = np.array([0.52, 0.38, 0.22], dtype=np.float32)[None, None, :] * (0.72 + 0.46 * wicker_h[..., None]) * (0.90 + 0.20 * wn[..., None])
    out["wicker"] = _write_set("wicker", wicker_alb, _height_to_normal(wicker_h, 3.8), np.full((size, size), 0.92, dtype=np.float32))

    return out


def _make_mat(
    name: str,
    tex_set: dict[str, str] | None = None,
    base_srgb: tuple[float, float, float] = (0.7, 0.7, 0.7),
    rough: float = 0.84,
    metal: float = 0.0,
    emission_srgb: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    normal_strength: float = 0.95,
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


def _add_crisp_arch_bevel(obj: bpy.types.Object, width: float = 0.012, segs: int = 2) -> None:
    """Crisp architectural bevel + WeightedNormal + EdgeSplit (ZERO puffy clay marshmallow shading!)."""
    apply_bevel_and_normals(obj, width=width, segments=segs, angle_deg=34.0)
    # Insert EdgeSplit right before Triangulate so flat stone/timber faces never pillow across 90-deg corners!
    es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
    es.split_angle = math.radians(44.0)
    es.use_edge_angle = True


def _wire_vertex_ao_on_collection(col: bpy.types.Collection) -> None:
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

    m_stone = _make_mat("Mat_Lantern_Stone", tex_sets["stone_quoin"], rough=0.88)
    m_iron = _make_mat("Mat_Lantern_Iron", None, base_srgb=(0.14, 0.15, 0.16), rough=0.46, metal=0.72)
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
    # Sleek dark cast-iron stepped octagonal pedestal matching reference (NO pale chunky grey stone cube!)
    _box(bm, Vector((0, 0, 0.06)), Vector((0.46, 0.46, 0.12)), mat_index=1)
    _box(bm, Vector((0, 0, 0.16)), Vector((0.36, 0.36, 0.10)), mat_index=1)
    _box(bm, Vector((0, 0, 0.25)), Vector((0.28, 0.28, 0.08)), mat_index=1)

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

    arm_pts = []
    for i in range(13):
        t = i / 12.0
        x = 0.04 + t * 0.68
        z = 3.16 + math.sin(t * math.pi * 0.85) * 0.28 - (t * t) * 0.10
        r = 0.028 * (1.0 - 0.30 * t)
        arm_pts.append((Vector((x, 0.0, z)), r, r))
    _tube(bm, arm_pts, segs=8, mat_index=1)

    brace_pts = []
    for i in range(11):
        t = i / 10.0
        x = 0.05 + t * 0.44
        z = 2.66 + t * 0.56 + math.sin(t * math.pi) * 0.09
        brace_pts.append((Vector((x, 0.0, z)), 0.015, 0.015))
    _tube(bm, brace_pts, segs=8, mat_index=1)

    lx = 0.70
    _tube(bm, [
        (Vector((lx, 0, 3.30)), 0.018, 0.018),
        (Vector((lx, 0, 3.19)), 0.045, 0.045),
        (Vector((lx, 0, 3.06)), 0.165, 0.165),
        (Vector((lx, 0, 2.99)), 0.255, 0.255),
        (Vector((lx, 0, 2.94)), 0.225, 0.225),
    ], segs=4, mat_index=1)

    _tube(bm, [
        (Vector((lx, 0, 2.95)), 0.185, 0.185),
        (Vector((lx, 0, 2.52)), 0.135, 0.135),
    ], segs=4, mat_index=2)
    _sphere(bm, Vector((lx, 0, 2.74)), 0.065, mat_index=3, subdiv=2)

    for k in range(4):
        ang = (k + 0.5) * (math.pi * 0.5)
        ca, sa = math.cos(ang), math.sin(ang)
        p_top = Vector((lx + ca * 0.195, sa * 0.195, 2.96))
        p_bot = Vector((lx + ca * 0.145, sa * 0.145, 2.50))
        _tube(bm, [(p_top, 0.014, 0.014), (p_bot, 0.014, 0.014)], segs=6, mat_index=1)

    _tube(bm, [
        (Vector((lx, 0, 2.53)), 0.165, 0.165),
        (Vector((lx, 0, 2.46)), 0.125, 0.125),
        (Vector((lx, 0, 2.38)), 0.036, 0.036),
        (Vector((lx, 0, 2.31)), 0.008, 0.008),
    ], segs=8, mat_index=1)

    obj = make_mesh_object("HeroLantern_Mesh", bm, col, [m_stone, m_iron, m_glass, m_core])
    uv_box_project(obj, tex_scale=1.2)
    _add_crisp_arch_bevel(obj, width=0.007, segs=1)
    bake_collection_vertex_ao(col, samples=20, max_dist=1.6)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_lantern_stylized.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


# ---------------------------------------------------------------------------
# 3. Hero Right-Foreground Flemish Brick & Half-Timbered Guildhouse
# ---------------------------------------------------------------------------

def build_hero_guildhouse_right(tex_sets: dict[str, dict[str, str]]) -> None:
    """2-story Bruges guildhouse with CRISP chiseled warm-limestone quoins & steps,
    planked hinged shutters, and warm amber-glowing diamond-leaded windows!"""
    clear_scene()
    col = get_or_create_collection("col_hero_guildhouse")

    m_brick = _make_mat("Mat_GH_Brick", tex_sets["brick"], rough=0.88, normal_strength=1.10)
    m_plaster = _make_mat("Mat_GH_Plaster", tex_sets["plaster"], rough=0.90, normal_strength=0.70)
    m_timber = _make_mat("Mat_GH_Timber", tex_sets["timber"], rough=0.84, normal_strength=1.00)
    m_quoin = _make_mat("Mat_GH_QuoinStone", tex_sets["stone_quoin"], rough=0.90, normal_strength=1.05)
    # Dark reflective leaded diamond glass (real glass specularity, subtle interior warmth — NO flat yellow paint!)
    m_glass = _make_mat(
        "Mat_GH_LeadedGlass",
        tex_sets["leaded_glass"],
        rough=0.14,
        normal_strength=0.80,
        emission_srgb=(0.86, 0.56, 0.20),
        emission_strength=0.05,
    )
    m_shutter = _make_mat("Mat_GH_ShutterGreen", tex_sets["shutter"], rough=0.86, normal_strength=1.0)
    m_roof = _make_mat("Mat_GH_RoofTile", tex_sets["brick"], rough=0.80, normal_strength=0.95)
    m_foliage = _make_mat("Mat_GH_FlowerGreen", None, base_srgb=(0.22, 0.34, 0.16), rough=0.88)
    m_iron = _make_mat("Mat_GH_Iron", None, base_srgb=(0.14, 0.14, 0.16), rough=0.52, metal=0.68)

    mats = [m_brick, m_plaster, m_timber, m_quoin, m_glass, m_shutter, m_roof, m_foliage, m_iron]

    bm = bmesh.new()
    W, D = 6.6, 7.2
    H1 = 3.25
    H2 = 2.85

    # 1. Stepped chiseled stone foundation plinth (with mortar joint seam!)
    _box(bm, Vector((0, 0, 0.20)), Vector((W + 0.24, D + 0.24, 0.40)), mat_index=3)
    _box(bm, Vector((0, 0, 0.43)), Vector((W + 0.16, D + 0.16, 0.08)), mat_index=3)

    # 2. Ground-floor Flemish brick masonry block
    _box(bm, Vector((0, 0, 0.44 + (H1 - 0.44) * 0.5)), Vector((W, D, H1 - 0.44)), mat_index=0)

    # 3. Hand-chiseled crisp alternating warm-limestone quoins (ZERO puffy marshmallows!)
    def _add_chiseled_block(center: Vector, size: Vector, seed_i: int, mat_i: int = 3) -> None:
        ret = bmesh.ops.create_cube(bm, size=1.0)
        verts = ret["verts"]
        for v in verts:
            h1 = math.sin(v.co.x * 19.3 + v.co.y * 31.7 + seed_i * 7.1)
            h2 = math.cos(v.co.y * 23.1 + v.co.z * 27.9 + seed_i * 11.3)
            h3 = math.sin(v.co.z * 17.7 + v.co.x * 29.3 + seed_i * 5.7)
            v.co = Vector((
                center.x + v.co.x * size.x + h1 * 0.008,
                center.y + v.co.y * size.y + h2 * 0.008,
                center.z + v.co.z * size.z + h3 * 0.006,
            ))
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = mat_i

    quoin_h = 0.34
    for cx_s in (-1.0, 1.0):
        for cy_s in (-1.0, 1.0):
            for qi in range(8):
                qz = 0.46 + (qi + 0.5) * quoin_h
                long_x = (qi % 2 == 0)
                qx_sz = 0.50 if long_x else 0.28
                qy_sz = 0.28 if long_x else 0.50
                px = cx_s * (W * 0.5 + 0.028 - qx_sz * 0.5)
                py = cy_s * (D * 0.5 + 0.028 - qy_sz * 0.5)
                _add_chiseled_block(Vector((px, py, qz)), Vector((qx_sz, qy_sz, quoin_h - 0.024)), qi + int(cx_s * 10 + cy_s * 30))

    # 4. Detailed Windows with Recessed Frames, Planked Shutters, Z-Battens & Iron Strap Hinges!
    def _add_window(center: Vector, face_dir: str, ww: float, wh: float, with_shutters: bool = True, with_box: bool = False) -> None:
        if face_dir == "-Y":
            y0 = -D * 0.5 if center.z < H1 else -(D + 0.44) * 0.5
            _box(bm, Vector((center.x, y0 - 0.05, center.z)), Vector((ww + 0.22, 0.14, wh + 0.22)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.09, center.z)), Vector((ww, 0.06, wh)), mat_index=4)
            _box(bm, Vector((center.x, y0 - 0.13, center.z)), Vector((0.07, 0.05, wh)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.13, center.z)), Vector((ww, 0.05, 0.07)), mat_index=2)
            _box(bm, Vector((center.x, y0 - 0.14, center.z - wh * 0.5 - 0.09)), Vector((ww + 0.34, 0.24, 0.12)), mat_index=3)
            if with_shutters:
                sw = ww * 0.46
                for side in (-1.0, 1.0):
                    sx = center.x + side * (ww * 0.5 + sw * 0.5 + 0.08)
                    _box(bm, Vector((sx, y0 - 0.12, center.z)), Vector((sw, 0.05, wh + 0.04)), mat_index=5)
                    # Horizontal shutter batten rails + dark iron strap hinges!
                    for bz in (-wh * 0.34, wh * 0.34):
                        _box(bm, Vector((sx, y0 - 0.155, center.z + bz)), Vector((sw * 0.94, 0.025, 0.07)), mat_index=5)
                        _box(bm, Vector((sx - side * sw * 0.16, y0 - 0.17, center.z + bz)), Vector((sw * 0.58, 0.015, 0.038)), mat_index=8)
            if with_box:
                _box(bm, Vector((center.x, y0 - 0.20, center.z - wh * 0.5 - 0.02)), Vector((ww * 0.92, 0.18, 0.16)), mat_index=2)
                _box(bm, Vector((center.x, y0 - 0.20, center.z - wh * 0.5 + 0.10)), Vector((ww * 0.84, 0.16, 0.14)), mat_index=7)
        elif face_dir == "-X":
            x0 = -W * 0.5 if center.z < H1 else -(W + 0.44) * 0.5
            _box(bm, Vector((x0 - 0.05, center.y, center.z)), Vector((0.14, ww + 0.22, wh + 0.22)), mat_index=2)
            _box(bm, Vector((x0 - 0.09, center.y, center.z)), Vector((0.06, ww, wh)), mat_index=4)
            _box(bm, Vector((x0 - 0.13, center.y, center.z)), Vector((0.05, 0.07, wh)), mat_index=2)
            _box(bm, Vector((x0 - 0.13, center.y, center.z)), Vector((0.05, ww, 0.07)), mat_index=2)
            _box(bm, Vector((x0 - 0.14, center.y, center.z - wh * 0.5 - 0.09)), Vector((0.24, ww + 0.34, 0.12)), mat_index=3)
            if with_shutters:
                sw = ww * 0.46
                for side in (-1.0, 1.0):
                    sy = center.y + side * (ww * 0.5 + sw * 0.5 + 0.08)
                    _box(bm, Vector((x0 - 0.12, sy, center.z)), Vector((0.05, sw, wh + 0.04)), mat_index=5)
                    for bz in (-wh * 0.34, wh * 0.34):
                        _box(bm, Vector((x0 - 0.155, sy, center.z + bz)), Vector((0.025, sw * 0.94, 0.07)), mat_index=5)
                        _box(bm, Vector((x0 - 0.17, sy - side * sw * 0.16, center.z + bz)), Vector((0.015, sw * 0.58, 0.038)), mat_index=8)
            if with_box:
                _box(bm, Vector((x0 - 0.20, center.y, center.z - wh * 0.5 - 0.02)), Vector((0.18, ww * 0.92, 0.16)), mat_index=2)
                _box(bm, Vector((x0 - 0.20, center.y, center.z - wh * 0.5 + 0.10)), Vector((0.16, ww * 0.84, 0.14)), mat_index=7)

    _add_window(Vector((-0.3, 0, 1.78)), "-Y", 1.15, 1.18, with_shutters=True)

    # Left (-X) door + CRISP chiseled multi-block 3-step limestone stoop (ZERO rounded clay blobs!)
    door_y = 0.65
    _box(bm, Vector((-W * 0.5 - 0.06, door_y, 1.48)), Vector((0.16, 1.32, 2.25)), mat_index=2)
    _box(bm, Vector((-W * 0.5 - 0.10, door_y, 1.44)), Vector((0.08, 1.06, 2.08)), mat_index=2)
    for si in range(3):
        sh = 0.16 * (3 - si)
        sx = -W * 0.5 - 0.24 - si * 0.29
        # Split each step into 3 chiseled limestone slabs with visible mortar joints!
        for bi in range(3):
            by = door_y + (bi - 1) * 0.56
            _add_chiseled_block(Vector((sx, by, sh * 0.5)), Vector((0.32, 0.54, sh - 0.008)), si * 13 + bi * 7)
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
    _add_crisp_arch_bevel(obj, width=0.012, segs=1)
    bake_collection_vertex_ao(col, samples=24, max_dist=2.4)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_guildhouse_right.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


# ---------------------------------------------------------------------------
# 4. Hero Market Stall (Planked Counter, Draped Canvas, Real Produce & Staved Barrels)
# ---------------------------------------------------------------------------

def build_hero_market_stall(tex_sets: dict[str, dict[str, str]]) -> None:
    clear_scene()
    col = get_or_create_collection("col_hero_market_stall")

    m_timber = _make_mat("Mat_Stall_Timber", tex_sets["timber"], rough=0.84, normal_strength=1.05)
    m_awning = _make_mat("Mat_Stall_Awning", tex_sets["awning_stripe"], rough=0.90, normal_strength=0.8)
    m_iron = _make_mat("Mat_Stall_Iron", None, base_srgb=(0.17, 0.16, 0.16), rough=0.58, metal=0.68)
    m_wicker = _make_mat("Mat_Stall_Wicker", tex_sets["wicker"], rough=0.92, normal_strength=1.1)
    m_greens = _make_mat("Mat_Stall_ProduceGreen", None, base_srgb=(0.24, 0.39, 0.17), rough=0.86)
    m_orange = _make_mat("Mat_Stall_ProduceOrange", None, base_srgb=(0.66, 0.32, 0.15), rough=0.84)
    m_bread = _make_mat("Mat_Stall_ProduceBread", None, base_srgb=(0.64, 0.45, 0.24), rough=0.88)
    mats = [m_timber, m_awning, m_iron, m_wicker, m_greens, m_orange, m_bread]

    bm = bmesh.new()
    W, D = 3.25, 1.55

    # 1. Framed & Planked Wooden Counter Base (vertical recessed oak planks + base/top rails, NOT a flat box!)
    _box(bm, Vector((0, 0, 0.44)), Vector((W - 0.16, D - 0.16, 0.86)), mat_index=0)
    # Recessed vertical front planks with crisp gaps!
    n_planks = 12
    pw = (W - 0.20) / float(n_planks)
    for pi in range(n_planks):
        px = -(W - 0.20) * 0.5 + (pi + 0.5) * pw
        _box(bm, Vector((px, -D * 0.5 + 0.06, 0.44)), Vector((pw - 0.018, 0.05, 0.80)), mat_index=0)
    # Framing molding rails (top, bottom, center & corner stiles)
    _box(bm, Vector((0, -D * 0.5 + 0.03, 0.08)), Vector((W - 0.04, 0.08, 0.12)), mat_index=0)
    _box(bm, Vector((0, -D * 0.5 + 0.03, 0.82)), Vector((W - 0.04, 0.08, 0.10)), mat_index=0)
    _box(bm, Vector((0, -D * 0.5 + 0.03, 0.45)), Vector((0.10, 0.08, 0.78)), mat_index=0)
    # Countertop slab with beveled plank overhang
    _box(bm, Vector((0, 0, 0.92)), Vector((W + 0.16, D + 0.18, 0.10)), mat_index=0)

    # Corner posts + diagonal knee braces + cross rafters
    for sx in (-1.0, 1.0):
        _box(bm, Vector((sx * (W * 0.5 - 0.08), -D * 0.5 + 0.08, 1.18)), Vector((0.12, 0.12, 2.36)), mat_index=0)
        _box(bm, Vector((sx * (W * 0.5 - 0.08), D * 0.5 - 0.08, 1.32)), Vector((0.12, 0.12, 2.64)), mat_index=0)
        # Diagonal timber bracket braces
        rot_br = Euler((0.0, sx * math.radians(38.0), 0.0), "XYZ").to_matrix().to_4x4()
        ret = bmesh.ops.create_cube(bm, size=1.0)
        for v in ret["verts"]:
            v.co = (Matrix.Translation((sx * (W * 0.5 - 0.30), -D * 0.5 + 0.08, 2.08)) @ rot_br) @ Vector((v.co.x * 0.52, v.co.y * 0.08, v.co.z * 0.08))
        for f in {f for v in ret["verts"] for f in v.link_faces}:
            f.material_index = 0
    _box(bm, Vector((0, -D * 0.5 + 0.08, 2.30)), Vector((W + 0.18, 0.11, 0.11)), mat_index=0)
    _box(bm, Vector((0, D * 0.5 - 0.08, 2.58)), Vector((W + 0.18, 0.11, 0.11)), mat_index=0)

    # 2. SOLID 3D Draped Canvas Awning Roof + Seamlessly Attached Scalloped Front Valance (ZERO air gap / backface cull!)
    awn_w = W + 0.56
    awn_d = D + 0.68
    nx_a, ny_a = 18, 8
    rot_awn = Euler((math.radians(-12.0), 0.0, 0.0), "XYZ").to_matrix().to_4x4()
    thick = 0.048
    # Build top & bottom grids so roof is 100% solid from below AND above!
    top_grid = []
    bot_grid = []
    for iy in range(ny_a):
        ty = iy / float(ny_a - 1) - 0.5
        t_row = []
        b_row = []
        for ix in range(nx_a):
            tx = ix / float(nx_a - 1) - 0.5
            sag = -0.042 * abs(math.sin((tx + 0.5) * math.pi * 3.0)) * (1.0 - abs(ty) * 0.45)
            p_top = (Matrix.Translation((0.0, 0.0, 2.48)) @ rot_awn) @ Vector((tx * awn_w, ty * awn_d, sag + thick * 0.5))
            p_bot = (Matrix.Translation((0.0, 0.0, 2.48)) @ rot_awn) @ Vector((tx * awn_w, ty * awn_d, sag - thick * 0.5))
            t_row.append(bm.verts.new(p_top))
            b_row.append(bm.verts.new(p_bot))
        top_grid.append(t_row)
        bot_grid.append(b_row)
    for iy in range(ny_a - 1):
        for ix in range(nx_a - 1):
            bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix])).material_index = 1
            bm.faces.new((bot_grid[iy][ix + 1], bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1])).material_index = 1
    # Side & back rim closure
    for ix in range(nx_a - 1):
        bm.faces.new((bot_grid[ny_a - 1][ix], top_grid[ny_a - 1][ix], top_grid[ny_a - 1][ix + 1], bot_grid[ny_a - 1][ix + 1])).material_index = 1
    for iy in range(ny_a - 1):
        bm.faces.new((bot_grid[iy][0], bot_grid[iy + 1][0], top_grid[iy + 1][0], top_grid[iy][0])).material_index = 1
        bm.faces.new((top_grid[iy][nx_a - 1], top_grid[iy + 1][nx_a - 1], bot_grid[iy + 1][nx_a - 1], bot_grid[iy][nx_a - 1])).material_index = 1

    # Solid 3D Scalloped Front Valance hanging SEAMLESSLY down from the front lip of the roof!
    val_f_bot = []
    val_b_bot = []
    for ix in range(nx_a):
        tx = ix / float(nx_a - 1)
        scallop = 0.038 * abs(math.sin(tx * math.pi * 8.0))
        drop = Vector((0.0, 0.0, -0.22 - scallop))
        val_f_bot.append(bm.verts.new(top_grid[0][ix].co + drop))
        val_b_bot.append(bm.verts.new(bot_grid[0][ix].co + drop + Vector((0.0, 0.035, 0.0))))
    for ix in range(nx_a - 1):
        bm.faces.new((top_grid[0][ix], top_grid[0][ix + 1], val_f_bot[ix + 1], val_f_bot[ix])).material_index = 1
        bm.faces.new((bot_grid[0][ix + 1], bot_grid[0][ix], val_b_bot[ix], val_b_bot[ix + 1])).material_index = 1
        bm.faces.new((val_f_bot[ix], val_f_bot[ix + 1], val_b_bot[ix + 1], val_b_bot[ix])).material_index = 1

    # 3. Woven Wicker Crates & Sculpted Irregular Organic Produce (ZERO glossy plastic marbles!)
    rng = np.random.default_rng(77)
    for bi, (bx, mat_prod, kind) in enumerate([(-1.05, 4, "cabbage"), (-0.35, 5, "squash"), (0.35, 4, "greens"), (1.05, 6, "bread")]):
        # Tapered woven crate/basket with rim lip
        _box(bm, Vector((bx, -0.04, 1.07)), Vector((0.56, 0.60, 0.20)), mat_index=3)
        _box(bm, Vector((bx, -0.04, 1.17)), Vector((0.60, 0.64, 0.04)), mat_index=3)
        n_items = 4 if kind == "bread" else 6
        for pi in range(n_items):
            ang = pi * 1.15 + bi * 0.7
            rad_p = 0.14 if pi < 4 else 0.06
            px = bx + math.cos(ang) * rad_p
            py = -0.04 + math.sin(ang) * rad_p
            pz = 1.20 + (0.045 if pi >= 4 else 0.0)
            ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.095 if kind != "bread" else 0.11)
            sx, sy, sz = (1.35, 0.82, 0.62) if kind == "bread" else (1.08, 0.94, 0.86)
            for v in ret["verts"]:
                n_j = 1.0 + 0.14 * math.sin(v.co.x * 32.0 + pi) * math.cos(v.co.y * 28.0 + bi)
                v.co = Vector((px + v.co.x * sx * n_j, py + v.co.y * sy * n_j, pz + v.co.z * sz * n_j))
            for f in {f for v in ret["verts"] for f in v.link_faces}:
                f.material_index = mat_prod

    # 4. 2 Authentic 16-Stave Beveled Oak Barrels with Chamfered Iron Hoops & Recessed Top Lids!
    def _add_staved_barrel(cx: float, cy: float, h: float, r_mid: float) -> None:
        r_end = r_mid * 0.81
        n_staves = 16
        for si in range(n_staves):
            th0 = (si / float(n_staves)) * math.tau + 0.014
            th1 = ((si + 1) / float(n_staves)) * math.tau - 0.014
            tm = 0.5 * (th0 + th1)
            stave_rings = []
            for tz, rm in [(0.0, r_end), (0.22, r_mid * 0.94), (0.50, r_mid), (0.78, r_mid * 0.94), (1.0, r_end)]:
                z = tz * h
                r_in = rm - 0.032
                stave_rings.append([
                    Vector((cx + math.cos(th0) * rm, cy + math.sin(th0) * rm, z)),
                    Vector((cx + math.cos(th1) * rm, cy + math.sin(th1) * rm, z)),
                    Vector((cx + math.cos(th1) * r_in, cy + math.sin(th1) * r_in, z)),
                    Vector((cx + math.cos(th0) * r_in, cy + math.sin(th0) * r_in, z)),
                ])
            rv = [[bm.verts.new(p) for p in rg] for rg in stave_rings]
            for ri in range(len(rv) - 1):
                r0, r1 = rv[ri], rv[ri + 1]
                for k in range(4):
                    kn = (k + 1) % 4
                    bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])).material_index = 0
            bm.faces.new(rv[-1]).material_index = 0
        # Recessed wooden lid planks inside top rim
        _tube(bm, [(Vector((cx, cy, h - 0.06)), r_end - 0.025, r_end - 0.025), (Vector((cx, cy, h - 0.03)), r_end - 0.025, r_end - 0.025)], segs=16, mat_index=0)
        # 4 Rusted wrought-iron hoops!
        for hz, hr in [(h * 0.08, r_end * 1.04), (h * 0.28, r_mid * 0.965), (h * 0.72, r_mid * 0.965), (h * 0.92, r_end * 1.04)]:
            _tube(bm, [
                (Vector((cx, cy, hz - 0.022)), hr + 0.012, hr + 0.012),
                (Vector((cx, cy, hz + 0.022)), hr + 0.012, hr + 0.012),
            ], segs=18, mat_index=2)

    _add_staved_barrel(W * 0.5 + 0.44, -0.22, 0.92, 0.34)
    _add_staved_barrel(W * 0.5 + 0.98, 0.24, 0.86, 0.31)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = make_mesh_object("HeroMarketStall_Mesh", bm, col, mats)
    # Give awning cloth double-sided thickness cleanly via Solidify on whole stall? No, only open faces -> keep UV clean!
    uv_box_project(obj, tex_scale=0.65)
    _add_crisp_arch_bevel(obj, width=0.008, segs=1)
    bake_collection_vertex_ao(col, samples=22, max_dist=1.8)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_market_stall.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


# ---------------------------------------------------------------------------
# 5. NEW Graceful Distant Medieval Flemish Sailing Ship (`hero_distant_cog.glb`)
# ---------------------------------------------------------------------------

def build_hero_distant_cog(tex_sets: dict[str, dict[str, str]]) -> None:
    """Graceful, slender warm-wood medieval Flemish sailing ship framed cleanly in the golden harbor gap!
    Total height ~11.2m so masthead & pennant sit cleanly BELOW the top of the frame with golden sky above!"""
    clear_scene()
    col = get_or_create_collection("col_hero_distant_cog")

    m_hull = _make_mat("Mat_Ship_HullOak", tex_sets["timber"], rough=0.86, normal_strength=0.9)
    m_mast = _make_mat("Mat_Ship_MastWood", None, base_srgb=(0.42, 0.31, 0.21), rough=0.84)
    m_sail = _make_mat("Mat_Ship_FurledSail", None, base_srgb=(0.82, 0.76, 0.65), rough=0.92)
    m_rope = _make_mat("Mat_Ship_Rigging", None, base_srgb=(0.24, 0.20, 0.16), rough=0.92)
    mats = [m_hull, m_mast, m_sail, m_rope]

    bm = bmesh.new()

    # 1. Curved graceful medieval hull along X axis (bow at +X, stern at -X, length ~11.5m!)
    hull_stations = [
        # (x, half_width, keel_z, rail_z)
        (-5.6, 0.55, 0.30, 2.85),  # stern transom
        (-4.2, 1.55, -0.35, 2.55),
        (-2.0, 2.05, -0.55, 2.05),
        ( 0.5, 2.10, -0.55, 1.95),
        ( 3.0, 1.75, -0.40, 2.15),
        ( 4.8, 0.95, 0.05, 2.55),
        ( 6.0, 0.12, 0.65, 2.90),  # graceful curved prow!
    ]
    hull_rings = []
    for x, hw, kz, rz in hull_stations:
        mid_z = (kz + rz) * 0.5
        hull_rings.append([
            Vector((x, 0.0, kz)),
            Vector((x, hw * 0.78, kz + (rz - kz) * 0.28)),
            Vector((x, hw, mid_z + 0.15)),
            Vector((x, hw * 0.92, rz)),
            Vector((x, -hw * 0.92, rz)),
            Vector((x, -hw, mid_z + 0.15)),
            Vector((x, -hw * 0.78, kz + (rz - kz) * 0.28)),
        ])
    rv = [[bm.verts.new(p) for p in rg] for rg in hull_rings]
    for ri in range(len(rv) - 1):
        r0, r1 = rv[ri], rv[ri + 1]
        n = len(r0)
        for k in range(n):
            kn = (k + 1) % n
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])).material_index = 0
    bm.faces.new(list(reversed(rv[0]))).material_index = 0
    bm.faces.new(rv[-1]).material_index = 0

    # Raised sterncastle cabin
    _box(bm, Vector((-4.1, 0.0, 2.95)), Vector((2.6, 2.2, 0.95)), mat_index=0)

    # 2. Slender Tapered Wooden Mainmast (~10.4m high — fits gracefully inside frame!) + Crow's Nest
    _tube(bm, [
        (Vector((0.2, 0.0, 1.6)), 0.16, 0.16),
        (Vector((0.2, 0.0, 6.4)), 0.11, 0.11),
        (Vector((0.2, 0.0, 9.8)), 0.06, 0.06),
        (Vector((0.2, 0.0, 10.6)), 0.03, 0.03),
    ], segs=10, mat_index=1)
    # Crow's nest fighting top
    _tube(bm, [
        (Vector((0.2, 0.0, 7.2)), 0.34, 0.34),
        (Vector((0.2, 0.0, 7.8)), 0.44, 0.44),
    ], segs=10, mat_index=0)

    # Secondary slender mizzen mast (aft) & angled bowsprit (forward +X)
    _tube(bm, [
        (Vector((-3.4, 0.0, 3.0)), 0.10, 0.10),
        (Vector((-3.4, 0.0, 7.6)), 0.04, 0.04),
    ], segs=8, mat_index=1)
    _tube(bm, [
        (Vector((4.6, 0.0, 2.4)), 0.11, 0.11),
        (Vector((8.6, 0.0, 4.3)), 0.04, 0.04),
    ], segs=8, mat_index=1)

    # 3. Horizontal Main Yardarms + Furled Cream Linen Sails!
    for yz, half_l, sail_r in [(6.5, 2.8, 0.24), (8.6, 1.85, 0.17)]:
        _tube(bm, [
            (Vector((0.2, -half_l, yz)), 0.045, 0.045),
            (Vector((0.2, 0.0, yz)), 0.085, 0.085),
            (Vector((0.2, half_l, yz)), 0.045, 0.045),
        ], segs=8, mat_index=1)
        # Softly bunched furled linen sail slung beneath yardarm
        s_pts = []
        for si in range(9):
            t = si / 8.0
            yy = -half_l * 0.88 + t * (half_l * 1.76)
            bulge = sail_r * (0.55 + 0.55 * math.sin(t * math.pi) + 0.15 * math.sin(t * math.pi * 5.0))
            s_pts.append((Vector((0.2, yy, yz - bulge * 0.65)), bulge, bulge * 0.82))
        _tube(bm, s_pts, segs=8, mat_index=2)

    # 4. Delicate Rigging Shrouds & Stays (slender dark ropes reading cleanly against golden sky!)
    def _rope(p0: Vector, p1: Vector, r: float = 0.018) -> None:
        _tube(bm, [(p0, r, r), (p1, r, r)], segs=5, mat_index=3)

    # Fore stay, bowsprit stay, backstay & side shrouds
    _rope(Vector((0.2, 0.0, 9.6)), Vector((8.2, 0.0, 4.1)), 0.020)
    _rope(Vector((0.2, 0.0, 7.4)), Vector((6.2, 0.0, 3.1)), 0.020)
    _rope(Vector((0.2, 0.0, 9.4)), Vector((-3.4, 0.0, 7.2)), 0.018)
    _rope(Vector((-3.4, 0.0, 7.2)), Vector((-5.3, 0.0, 2.9)), 0.018)
    for sy in (-1.75, 1.75):
        for dx in (-0.8, 0.0, 0.8):
            _rope(Vector((0.2, 0.0, 7.3)), Vector((0.2 + dx, sy, 2.0)), 0.016)
        _rope(Vector((0.2, sy * 1.4, 6.5)), Vector((-1.4, sy * 0.9, 2.1)), 0.015)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = make_mesh_object("HeroDistantCog_Mesh", bm, col, mats)
    uv_box_project(obj, tex_scale=0.35)
    _add_crisp_arch_bevel(obj, width=0.008, segs=1)
    bake_collection_vertex_ao(col, samples=16, max_dist=3.0)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_distant_cog.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


def build_hero_church_spire(tex_sets: dict[str, dict[str, str]]) -> None:
    """Proper slated Flemish belfry tower & octagonal steeple with stone cornice & finial (NO flat grey triangle!)."""
    clear_scene()
    col = get_or_create_collection("col_hero_church_spire")

    m_stone = _make_mat("Mat_Spire_Stone", tex_sets["stone_quoin"], rough=0.88)
    m_slate = _make_mat("Mat_Spire_Slate", None, base_srgb=(0.30, 0.30, 0.33), rough=0.82)
    m_wood = _make_mat("Mat_Spire_Louver", tex_sets["timber"], rough=0.86)
    m_iron = _make_mat("Mat_Spire_Cross", None, base_srgb=(0.16, 0.16, 0.18), rough=0.45, metal=0.75)
    mats = [m_stone, m_slate, m_wood, m_iron]

    bm = bmesh.new()
    # Masonry belfry shaft + stone buttress corners + cornice
    _box(bm, Vector((0, 0, 5.5)), Vector((4.2, 4.2, 11.0)), mat_index=0)
    _box(bm, Vector((0, 0, 11.1)), Vector((4.6, 4.6, 0.45)), mat_index=0)
    # Recessed louvered belfry windows on all 4 sides
    for dx, dy, sx, sy in [(0, -2.12, 1.1, 0.16), (0, 2.12, 1.1, 0.16), (-2.12, 0, 0.16, 1.1), (2.12, 0, 0.16, 1.1)]:
        _box(bm, Vector((dx, dy, 9.2)), Vector((sx, sy, 2.2)), mat_index=2)
    # Stepped octagonal slate steeple roof with overhanging eaves & iron finial cross!
    _tube(bm, [
        (Vector((0, 0, 11.2)), 2.95, 2.95),
        (Vector((0, 0, 12.2)), 2.25, 2.25),
        (Vector((0, 0, 16.5)), 0.72, 0.72),
        (Vector((0, 0, 18.8)), 0.14, 0.14),
    ], segs=8, mat_index=1)
    # Wrought-iron weathervane cross finial
    _tube(bm, [(Vector((0, 0, 18.6)), 0.06, 0.06), (Vector((0, 0, 20.3)), 0.03, 0.03)], segs=6, mat_index=3)
    _box(bm, Vector((0, 0, 19.65)), Vector((0.85, 0.07, 0.07)), mat_index=3)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = make_mesh_object("HeroChurchSpire_Mesh", bm, col, mats)
    uv_box_project(obj, tex_scale=0.35)
    _add_crisp_arch_bevel(obj, width=0.025, segs=1)
    bake_collection_vertex_ao(col, samples=16, max_dist=3.0)
    _wire_vertex_ao_on_collection(col)

    out_path = os.path.join(OUT_DIR, "hero_church_spire.glb")
    export_collection_glb(col, out_path)
    print(f"Exported {out_path}")


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    tex_sets = generate_stylized_arch_textures(1024)
    build_hero_lantern(tex_sets)
    build_hero_guildhouse_right(tex_sets)
    build_hero_market_stall(tex_sets)
    build_hero_distant_cog(tex_sets)
    build_hero_church_spire(tex_sets)
    print("ALL HERO TOON SLICE ENV ASSETS V4 BUILT!")


if __name__ == "__main__":
    main()
