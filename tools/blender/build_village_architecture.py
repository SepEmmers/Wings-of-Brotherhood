"""Blender 4.5 high-craft procedural bmesh builder for the Medieval Flemish Village PoC architecture & hero props.

Faithfully translates our canonical Wings of the Brotherhood references (`references/ref_tavern_hero.jpg`,
`references/ref_village_square.jpg`, `assets/sprites/bldg_ghent_tavern.png`, `bldg_covert_cottage.png`):
  1. village_tavern.glb       — Canonical Ghent Tavern (brick base, stone plinth & quoins, arched oak door,
                                forest-green shutters, jettied plaster 2nd floor on carved corbels, diagonal
                                knee-braces, terracotta roof with blue-slate patch & central dormer, ivy)
  2. flemish_cottage_a.glb    — Stepped-gable ('trapgevel') half-timbered Flemish cottage + flowerboxes + ivy
  3. flemish_cottage_b.glb    — Tall brick & plaster Flemish townhouse with stone quoins, iron muurankers & dormer
  4. smithy_workshop.glb      — Open-beam medieval forge with stone masonry, knee-braces, rafters, anvil & hearth
  5. stone_canal_bridge.glb   — Dressed stone-masonry arched canal bridge with curved stone voussoir arch ring
  6. village_stone_well.glb   — Mossy stone well with flagstone apron, diagonal-braced slate canopy & rope bucket
  7. market_stall.glb         — Timber market stall with striped awning & overflowing bread/apple/cabbage baskets
  8. wooden_horse_cart.glb    — Authentic 8-spoked wheeled oak cart loaded with oak barrels & burlap sacks
  9. lantern_post.glb         — Forged wrought-iron Flemish street lantern on bevelled stone plinth
 10. timber_fence_section.glb — Weathered mortised oak rail fence

All assets receive angle-limited bevels, weighted normals, triangulated tangents, BVH raycast Vertex Color AO,
`-colonly` static collision proxies, and clean Godot 4 glTF 2.0 `.glb` export.
"""

from __future__ import annotations

import argparse
import math
import os
import random
import sys
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import generate_all_textures, make_pbr_material
from blender_kit_utils import (
    apply_bevel_and_normals,
    bake_all_modifiers,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_leaf_card,
    bm_add_sphere,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    make_mesh_object,
    paint_foliage_vertex_gradient,
    set_radial_normals,
    setup_temp_studio_and_render,
    uv_box_project,
)


def _create_material_palette(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "plaster": make_pbr_material("Mat_Flemish_Plaster", tex_paths["plaster_warm"], normal_strength=0.80),
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], normal_strength=1.05),
        "brick": make_pbr_material("Mat_Flemish_Brick", tex_paths["brick_flemish"], normal_strength=1.15),
        "stone": make_pbr_material("Mat_Stone_Masonry", tex_paths["stone_masonry"], normal_strength=1.20),
        "slate": make_pbr_material("Mat_Slate_Roof", tex_paths["slate_roof"], normal_strength=1.05),
        "terra": make_pbr_material("Mat_Terracotta_Roof", tex_paths["terracotta_roof"], normal_strength=1.10),
        "cobble": make_pbr_material("Mat_Cobble_Stone", tex_paths["cobble_stone"], normal_strength=1.15),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex_paths["iron_dark"], metallic=0.82, roughness=0.40, normal_strength=0.90),
        "shutter": make_pbr_material("Mat_Shutter_Green", tex_paths["shutter_green"], roughness=0.76, normal_strength=0.95),
        "awning": make_pbr_material("Mat_Market_Awning", tex_paths["awning_striped"], roughness=0.88, normal_strength=0.65),
        "window_warm": make_pbr_material(
            "Mat_Window_LeadedWarm",
            tex_paths["window_leaded"],
            roughness=0.22,
            normal_strength=0.95,
            emission_color=(0.76, 0.28, 0.03, 1.0),
            emission_strength=0.55,
        ),
        "lantern_glass": make_pbr_material(
            "Mat_Lantern_AmberGlass",
            tex_paths["window_leaded"],
            roughness=0.20,
            emission_color=(0.95, 0.42, 0.06, 1.0),
            emission_strength=1.55,
        ),
        "ember_glow": make_pbr_material(
            "Mat_Forge_Embers",
            None,
            base_color=(0.85, 0.24, 0.04, 1.0),
            roughness=0.52,
            emission_color=(1.0, 0.36, 0.06, 1.0),
            emission_strength=2.6,
        ),
        "brass": make_pbr_material("Mat_Sign_Brass", None, base_color=(0.76, 0.56, 0.20, 1.0), metallic=0.72, roughness=0.34),
        "rope": make_pbr_material("Mat_Hemp_Rope", None, base_color=(0.54, 0.44, 0.28, 1.0), roughness=0.88),
        "ivy": make_pbr_material(
            "Mat_Foliage_IvyWall",
            tex_paths["leaf_cluster_ivy"],
            roughness=0.74,
            normal_strength=0.65,
            alpha_clip=True,
            alpha_threshold=0.45,
            double_sided=True,
            use_vertex_ao=True,
        ),
        # Market produce & flowerbox accent materials
        "bread": make_pbr_material("Mat_Produce_Bread", None, base_color=(0.66, 0.44, 0.19, 1.0), roughness=0.82),
        "apple": make_pbr_material("Mat_Produce_Apple", None, base_color=(0.62, 0.14, 0.10, 1.0), roughness=0.46),
        "cabbage": make_pbr_material("Mat_Produce_Cabbage", None, base_color=(0.24, 0.42, 0.16, 1.0), roughness=0.74),
        "pumpkin": make_pbr_material("Mat_Produce_Pumpkin", None, base_color=(0.72, 0.36, 0.10, 1.0), roughness=0.68),
        "burlap": make_pbr_material("Mat_Burlap_Sack", None, base_color=(0.56, 0.47, 0.33, 1.0), roughness=0.92),
        "flower_red": make_pbr_material("Mat_Flower_Red", None, base_color=(0.68, 0.16, 0.15, 1.0), roughness=0.75),
        "flower_gold": make_pbr_material("Mat_Flower_Gold", None, base_color=(0.84, 0.64, 0.18, 1.0), roughness=0.75),
    }


# ---------------------------------------------------------------------------
# Architectural Craft Helpers (Quoins, Corbels, Rafters, Recessed Windows, Arched Doors, Ivy)
# ---------------------------------------------------------------------------

def _add_corner_quoins(bm: bmesh.types.BMesh, w: float, d: float, z0: float, z1: float, mat_stone: int, cx: float = 0.0, cy: float = 0.0) -> None:
    """Add alternating chamfered medieval stone corner quoins up all 4 ground-floor corners."""
    hw, hd = w * 0.5, d * 0.5
    h = z1 - z0
    rows = max(4, int(round(h / 0.36)))
    rh = h / float(rows)
    for r in range(rows):
        zc = z0 + (r + 0.5) * rh
        long_x = (r % 2 == 0)
        qx = 0.42 if long_x else 0.24
        qy = 0.24 if long_x else 0.42
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                bm_add_box(
                    bm,
                    (qx, qy, rh - 0.03),
                    center=(cx + sx * (hw - qx * 0.42), cy + sy * (hd - qy * 0.42), zc),
                    mat_idx=mat_stone,
                )


def _add_corbel_bracket(bm: bmesh.types.BMesh, pos: tuple[float, float, float], rot_z: float, mat_timber: int) -> None:
    """Stepped carved oak corbel bracket supporting a jettied upper floor."""
    cx, cy, cz = pos
    rot = Euler((0.0, 0.0, rot_z), "XYZ").to_matrix()

    def _p(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = rot @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Upper block + curved stepped lower notch
    bm_add_box(bm, (0.18, 0.38, 0.16), center=_p(0.0, -0.14, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.16, 0.25, 0.16), center=_p(0.0, -0.08, -0.14), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.14, 0.14, 0.16), center=_p(0.0, -0.02, -0.26), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)


def _add_half_timber_grid(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z0: float,
    z1: float,
    mat_timber: int,
    cx: float = 0.0,
    cy: float = 0.0,
    beam: float = 0.15,
    bays_x: int = 3,
    with_braces: bool = True,
) -> None:
    """Half-timbered Flemish oak frame with sill/plate beams, vertical posts, and diagonal corner knee-braces!"""
    h = z1 - z0
    zc = (z0 + z1) * 0.5
    hw, hd = w * 0.5, d * 0.5

    # Horizontal sill (breastsummer) & top wall plates (clearly separated from plaster bottom/top by >=25mm!)
    for zp, bh in ((z0 + beam * 0.55 + 0.036, beam * 1.18), (z1 - beam * 0.5 - 0.038, beam * 0.94)):
        bm_add_box(bm, (w + 0.12, beam * 1.10, bh), center=(cx, cy - hd, zp), mat_idx=mat_timber)
        bm_add_box(bm, (w + 0.12, beam * 1.10, bh), center=(cx, cy + hd, zp), mat_idx=mat_timber)
        bm_add_box(bm, (beam * 1.10, d + 0.12, bh), center=(cx - hw, cy, zp), mat_idx=mat_timber)
        bm_add_box(bm, (beam * 1.10, d + 0.12, bh), center=(cx + hw, cy, zp), mat_idx=mat_timber)

    # Corner posts (proud in thickness & height so zero coplanar faces with sill/plate!)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bm_add_box(bm, (beam * 1.28, beam * 1.28, h - 0.03), center=(cx + sx * hw, cy + sy * hd, zc - 0.008), mat_idx=mat_timber)

    # Intermediate vertical posts along front/back & sides (slightly thinner than horizontal beams)
    for i in range(1, bays_x):
        px = -hw + (w * i) / float(bays_x)
        bm_add_box(bm, (beam * 0.84, beam * 0.84, h - 0.04), center=(cx + px, cy - hd, zc), mat_idx=mat_timber)
        bm_add_box(bm, (beam * 0.84, beam * 0.84, h - 0.04), center=(cx + px, cy + hd, zc), mat_idx=mat_timber)
    for sy in (-1.0, 1.0):
        bm_add_box(bm, (beam * 0.84, beam * 0.84, h - 0.04), center=(cx - hw, cy + sy * (hd * 0.0), zc), mat_idx=mat_timber)
        bm_add_box(bm, (beam * 0.84, beam * 0.84, h - 0.04), center=(cx + hw, cy + sy * (hd * 0.0), zc), mat_idx=mat_timber)

    # Authentic medieval diagonal timber knee-braces inside end bays!
    if with_braces:
        bay_w = w / float(bays_x)
        brace_dx = min(bay_w * 0.42, 0.72)
        brace_dz = min(h * 0.42, 0.78)
        brace_len = math.hypot(brace_dx, brace_dz)
        ang = math.atan2(brace_dx, brace_dz)
        for y_face in (cy - hd - 0.01, cy + hd + 0.01):
            # Left end bay upper & lower corner braces
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(cx - hw + brace_dx * 0.5, y_face, z1 - brace_dz * 0.5), rot_euler=(0.0, ang, 0.0), mat_idx=mat_timber)
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(cx - hw + brace_dx * 0.5, y_face, z0 + brace_dz * 0.5), rot_euler=(0.0, -ang, 0.0), mat_idx=mat_timber)
            # Right end bay upper & lower corner braces
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(cx + hw - brace_dx * 0.5, y_face, z1 - brace_dz * 0.5), rot_euler=(0.0, -ang, 0.0), mat_idx=mat_timber)
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(cx + hw - brace_dx * 0.5, y_face, z0 + brace_dz * 0.5), rot_euler=(0.0, ang, 0.0), mat_idx=mat_timber)
        # Side diagonal braces
        for x_face in (cx - hw - 0.01, cx + hw + 0.01):
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(x_face, cy - hd + brace_dx * 0.5, z1 - brace_dz * 0.5), rot_euler=(-ang, 0.0, 0.0), mat_idx=mat_timber)
            bm_add_box(bm, (beam * 0.65, beam * 0.65, brace_len), center=(x_face, cy + hd - brace_dx * 0.5, z1 - brace_dz * 0.5), rot_euler=(ang, 0.0, 0.0), mat_idx=mat_timber)


def _add_gable_prism(
    bm: bmesh.types.BMesh,
    width: float,
    depth: float,
    eave_z: float,
    peak_z: float,
    mat_idx_wall: int = 0,
    mat_idx_roof: int = 1,
    mat_idx_timber: int = 1,
    overhang_x: float = 0.42,
    overhang_y: float = 0.38,
    roof_thick: float = 0.20,
    center_xy: tuple[float, float] = (0.0, 0.0),
    ridge_axis: str = "Y",
    with_rafters: bool = True,
) -> None:
    """Create a solid gable wall prism + overhanging pitched roof slopes + exposed wooden rafter tails + ridge cap."""
    cx, cy = center_xy
    hw, hd = width * 0.5, depth * 0.5
    rise = peak_z - eave_z

    if ridge_axis == "Y":
        v0 = bm.verts.new((cx - hw, cy - hd, eave_z))
        v1 = bm.verts.new((cx + hw, cy - hd, eave_z))
        v2 = bm.verts.new((cx, cy - hd, peak_z))
        v3 = bm.verts.new((cx - hw, cy + hd, eave_z))
        v4 = bm.verts.new((cx + hw, cy + hd, eave_z))
        v5 = bm.verts.new((cx, cy + hd, peak_z))
        for f in (
            bm.faces.new((v0, v2, v1)),
            bm.faces.new((v3, v4, v5)),
            bm.faces.new((v0, v1, v4, v3)),
            bm.faces.new((v0, v3, v5, v2)),
            bm.faces.new((v1, v2, v5, v4)),
        ):
            f.material_index = mat_idx_wall

        slope_angle = math.atan2(rise, hw)
        slope_len = math.hypot(hw + overhang_x, rise * ((hw + overhang_x) / max(hw, 0.01)))
        mid_z = (eave_z + peak_z) * 0.5 + 0.04
        off_x = (hw + overhang_x) * 0.5 - overhang_x * 0.18
        bm_add_box(bm, (slope_len, depth + overhang_y * 2.0, roof_thick), center=(cx - off_x, cy, mid_z), rot_euler=(0.0, -slope_angle, 0.0), mat_idx=mat_idx_roof)
        bm_add_box(bm, (slope_len, depth + overhang_y * 2.0, roof_thick), center=(cx + off_x, cy, mid_z), rot_euler=(0.0, slope_angle, 0.0), mat_idx=mat_idx_roof)
        # Chunky ridge cap tiles
        bm_add_box(bm, (0.26, depth + overhang_y * 2.08, 0.24), center=(cx, cy, peak_z + 0.11), mat_idx=mat_idx_roof)
        # Exposed wooden rafter tails peeking under both eaves!
        if with_rafters:
            n_raf = max(4, int(round(depth / 0.72)))
            for i in range(n_raf):
                ry = cy - hd + (depth * (i + 0.5)) / float(n_raf)
                bm_add_box(bm, (0.48, 0.09, 0.11), center=(cx - hw - overhang_x * 0.45, ry, eave_z - 0.10), rot_euler=(0.0, -slope_angle, 0.0), mat_idx=mat_idx_timber)
                bm_add_box(bm, (0.48, 0.09, 0.11), center=(cx + hw + overhang_x * 0.45, ry, eave_z - 0.10), rot_euler=(0.0, slope_angle, 0.0), mat_idx=mat_idx_timber)
    else:
        # Ridge runs along X (like our canonical Ghent Tavern!)
        v0 = bm.verts.new((cx - hw, cy - hd, eave_z))
        v1 = bm.verts.new((cx - hw, cy + hd, eave_z))
        v2 = bm.verts.new((cx - hw, cy, peak_z))
        v3 = bm.verts.new((cx + hw, cy - hd, eave_z))
        v4 = bm.verts.new((cx + hw, cy + hd, eave_z))
        v5 = bm.verts.new((cx + hw, cy, peak_z))
        for f in (
            bm.faces.new((v0, v1, v2)),
            bm.faces.new((v3, v5, v4)),
            bm.faces.new((v0, v3, v4, v1)),
            bm.faces.new((v0, v2, v5, v3)),
            bm.faces.new((v1, v4, v5, v2)),
        ):
            f.material_index = mat_idx_wall

        slope_angle = math.atan2(rise, hd)
        slope_len = math.hypot(hd + overhang_y, rise * ((hd + overhang_y) / max(hd, 0.01)))
        mid_z = (eave_z + peak_z) * 0.5 + 0.05
        off_y = (hd + overhang_y) * 0.5 - overhang_y * 0.16
        bm_add_box(bm, (width + overhang_x * 2.0, slope_len, roof_thick), center=(cx, cy - off_y, mid_z), rot_euler=(slope_angle, 0.0, 0.0), mat_idx=mat_idx_roof)
        bm_add_box(bm, (width + overhang_x * 2.0, slope_len, roof_thick), center=(cx, cy + off_y, mid_z), rot_euler=(-slope_angle, 0.0, 0.0), mat_idx=mat_idx_roof)
        # Bargeboards (timber trim framing both gable ends, proud by 0.03m so zero coplanar faces with roof end!)
        for sx in (-1.0, 1.0):
            gx = cx + sx * (hw + overhang_x * 0.96 + 0.025)
            bm_add_box(bm, (0.13, slope_len + 0.08, 0.25), center=(gx, cy - off_y, mid_z - 0.055), rot_euler=(slope_angle, 0.0, 0.0), mat_idx=mat_idx_timber)
            bm_add_box(bm, (0.13, slope_len + 0.08, 0.25), center=(gx, cy + off_y, mid_z - 0.055), rot_euler=(-slope_angle, 0.0, 0.0), mat_idx=mat_idx_timber)
        # Ridge cap tiles
        bm_add_box(bm, (width + overhang_x * 2.12, 0.28, 0.26), center=(cx, cy, peak_z + 0.14), mat_idx=mat_idx_roof)
        # Exposed wooden rafter tails along front & back eaves!
        if with_rafters:
            n_raf = max(6, int(round(width / 0.68)))
            for i in range(n_raf):
                rx = cx - hw + (width * (i + 0.5)) / float(n_raf)
                bm_add_box(bm, (0.09, 0.50, 0.11), center=(rx, cy - hd - overhang_y * 0.42, eave_z - 0.13), rot_euler=(slope_angle, 0.0, 0.0), mat_idx=mat_idx_timber)
                bm_add_box(bm, (0.09, 0.50, 0.11), center=(rx, cy + hd + overhang_y * 0.42, eave_z - 0.13), rot_euler=(-slope_angle, 0.0, 0.0), mat_idx=mat_idx_timber)


def _add_stepped_gable(
    bm: bmesh.types.BMesh,
    cx: float,
    y_pos: float,
    width: float,
    eave_z: float,
    peak_z: float,
    steps: int = 5,
    thick: float = 0.32,
    mat_brick: int = 0,
    mat_stone: int = 4,
) -> None:
    """Authentic Flemish stepped-brick gable ('trapgevel') with stone coping cap slabs on every step!"""
    h = peak_z - eave_z
    step_h = h / float(steps)
    for i in range(steps):
        frac = 1.0 - (i / float(steps))
        w = max(0.62, width * frac)
        z = eave_z + step_h * (i + 0.5)
        # Exact vertical stacking (no +0.08 overlap!) so adjacent brick steps never Z-fight on front/back faces
        bm_add_box(bm, (w, thick, step_h), center=(cx, y_pos, z), mat_idx=mat_brick)
        # Chamfered stone coping slab capping each step shoulder!
        if i < steps - 1:
            next_w = max(0.62, width * (1.0 - ((i + 1) / float(steps))))
            sh_w = (w - next_w) * 0.5 + 0.08
            for sx in (-1.0, 1.0):
                bm_add_box(bm, (sh_w, thick + 0.09, 0.09), center=(cx + sx * (next_w * 0.5 + sh_w * 0.45), y_pos, eave_z + step_h * (i + 1) + 0.025), mat_idx=mat_stone)
    bm_add_box(bm, (0.76, thick + 0.10, 0.12), center=(cx, y_pos, peak_z + 0.06), mat_idx=mat_stone)


def _add_window_unit(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    rot_z: float,
    w: float,
    h: float,
    mat_timber: int,
    mat_glass: int,
    mat_stone: int,
    mat_shutter: int | None = None,
    with_flowerbox: bool = False,
    mat_flower: int | None = None,
) -> None:
    """Deeply recessed 4-pane Flemish window with stone sill, timber casing, mullions, optional forest-green shutters & flowerbox."""
    cx, cy, cz = center
    rot = Euler((0.0, 0.0, rot_z), "XYZ").to_matrix()

    def _p(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = rot @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Protruding carved stone sill + thick deep timber casing creating real shadow recess!
    bm_add_box(bm, (w + 0.24, 0.22, 0.11), center=_p(0.0, -0.06, -h * 0.5 - 0.055), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_stone)
    bm_add_box(bm, (w + 0.18, 0.16, 0.10), center=_p(0.0, -0.03, h * 0.5 + 0.04), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.10, 0.16, h + 0.06), center=_p(-w * 0.5 - 0.04, -0.03, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.10, 0.16, h + 0.06), center=_p(w * 0.5 + 0.04, -0.03, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    # Crisp 3D 4-pane timber cross-mullions cleanly IN FRONT of the warm amber glass pane!
    # Horizontal mullion is slightly thinner in Y (0.048 vs 0.065) so crossing faces never Z-fight!
    bm_add_box(bm, (0.062, 0.065, h - 0.02), center=_p(0.0, -0.050, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (w - 0.02, 0.048, 0.062), center=_p(0.0, -0.050, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    # Recessed warm amber leaded glass set cleanly behind the mullions & inside the outer casing!
    bm_add_box(bm, (w - 0.02, 0.028, h - 0.02), center=_p(0.0, -0.022, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_glass)

    if mat_shutter is not None:
        sw = w * 0.44
        # Hinged forest-green plank shutters slightly angled open (alive, never flat-glued!)
        for sx in (-1.0, 1.0):
            s_off_x = sx * (w * 0.5 + sw * 0.5 + 0.08)
            bm_add_box(bm, (sw, 0.055, h + 0.02), center=_p(s_off_x, -0.05, 0.0), rot_euler=(0.0, 0.0, rot_z + sx * 0.09), mat_idx=mat_shutter)
            # Cross battens on each shutter
            for bz in (-h * 0.30, h * 0.30):
                bm_add_box(bm, (sw * 0.88, 0.03, 0.06), center=_p(s_off_x, -0.08, bz), rot_euler=(0.0, 0.0, rot_z + sx * 0.09), mat_idx=mat_timber)

    if with_flowerbox:
        bm_add_box(bm, (w + 0.06, 0.20, 0.16), center=_p(0.0, -0.15, -h * 0.5 - 0.14), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
        if mat_flower is not None:
            for fx in (-w * 0.30, -w * 0.10, w * 0.12, w * 0.32):
                bm_add_sphere(bm, 0.065, center=_p(fx, -0.16, -h * 0.5 - 0.03), scale=(1.1, 1.0, 0.75), subdivisions=1, mat_idx=mat_flower)


def _add_arched_door_unit(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    rot_z: float,
    w: float,
    h: float,
    mat_timber: int,
    mat_iron: int,
    mat_stone: int,
    mat_brass: int | None = None,
) -> None:
    """Recessed medieval arched oak double door with stone voussoir arch surround, oak lintel, strap hinges & rings."""
    cx, cy, cz = center
    rot = Euler((0.0, 0.0, rot_z), "XYZ").to_matrix()

    def _p(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = rot @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Dark oak plank double door set cleanly proud of the brick wall (zero vertical Z-fighting!)
    # while remaining recessed nicely behind the projecting stone jamb pilasters.
    bm_add_box(bm, (w, 0.07, h), center=_p(0.0, -0.025, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    # Center vertical seam strip
    bm_add_box(bm, (0.04, 0.022, h), center=_p(0.0, -0.068, 0.0), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_iron)
    # Stone jamb pilasters
    for sx in (-1.0, 1.0):
        bm_add_box(bm, (0.18, 0.22, h * 0.80), center=_p(sx * (w * 0.5 + 0.08), -0.02, -h * 0.10), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_stone)
    # Curved stone arch voussoirs around top!
    arch_r = w * 0.5 + 0.08
    arch_z = h * 0.30
    for i in range(7):
        ang = math.radians(15.0 + i * 25.0)
        vx = math.cos(ang) * arch_r
        vz = arch_z + math.sin(ang) * (arch_r * 0.52)
        bm_add_box(bm, (0.20, 0.23, 0.16), center=_p(vx, -0.03, vz), rot_euler=(0.0, -(ang - math.pi * 0.5), rot_z), mat_idx=mat_stone)
    # Heavy weathered oak lintel beam above the arch (iconic detail from ref_tavern_hero.jpg!)
    bm_add_box(bm, (w + 0.72, 0.22, 0.20), center=_p(0.0, -0.06, h * 0.5 + 0.22), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_timber)
    # Wrought-iron strap hinges & twin brass door pull rings
    for sz in (-h * 0.22, h * 0.18):
        bm_add_box(bm, (w * 0.36, 0.022, 0.055), center=_p(-w * 0.30, -0.072, sz), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_iron)
        bm_add_box(bm, (w * 0.36, 0.022, 0.055), center=_p(w * 0.30, -0.072, sz), rot_euler=(0.0, 0.0, rot_z), mat_idx=mat_iron)
    ring_mat = mat_brass if mat_brass is not None else mat_iron
    for sx in (-0.12, 0.12):
        bm_add_sphere(bm, 0.042, center=_p(sx, -0.095, -0.08), subdivisions=1, mat_idx=ring_mat)


def _add_stone_staircase(
    bm: bmesh.types.BMesh,
    cx: float,
    wall_y: float,
    top_z: float,
    width: float,
    steps: int = 3,
    tread_depth: float = 0.34,
    mat_stone: int = 4,
) -> None:
    """Build a proper stepped dressed-stone exterior entrance staircase reaching flush up to the door threshold."""
    landing_depth = 0.44
    for i in range(steps):
        # i = 0 is top landing touching wall_y (height = top_z), stepping outward in -Y down to the cobbles
        frac = float(steps - i) / float(steps)
        step_h = top_z * frac
        y_back = wall_y if i == 0 else (wall_y - landing_depth - (i - 1) * tread_depth)
        seg_d = landing_depth if i == 0 else tread_depth
        y_center = y_back - seg_d * 0.5
        step_w = width + i * 0.08
        # Solid masonry riser block stopping cleanly below tread cap (zero overlapping horizontal faces!)
        riser_h = max(0.08, step_h - 0.065)
        bm_add_box(bm, (step_w, seg_d, riser_h), center=(cx, y_center, riser_h * 0.5), mat_idx=mat_stone)
        # Protruding bullnose stone tread slab capping each step
        bm_add_box(bm, (step_w + 0.08, seg_d + 0.07, 0.07), center=(cx, y_center - 0.025, step_h - 0.035), mat_idx=mat_stone)
    # Low dressed-stone side cheek curbs flanking the upper stairs for authentic medieval stoop framing
    for sx in (-1.0, 1.0):
        cheek_x = cx + sx * (width * 0.5 + 0.18)
        bm_add_box(bm, (0.16, landing_depth + tread_depth * 0.75, top_z + 0.10), center=(cheek_x, wall_y - (landing_depth + tread_depth * 0.75) * 0.5 - 0.02, (top_z + 0.10) * 0.5), mat_idx=mat_stone)
        bm_add_box(bm, (0.22, landing_depth + tread_depth * 0.82, 0.07), center=(cheek_x, wall_y - (landing_depth + tread_depth * 0.75) * 0.5 - 0.02, top_z + 0.135), mat_idx=mat_stone)


def _add_hollow_stone_ring(
    bm: bmesh.types.BMesh,
    r_outer_bot: float,
    r_outer_top: float,
    r_inner_bot: float,
    r_inner_top: float,
    z_bot: float,
    z_top: float,
    segments: int = 16,
    mat_outer: int = 0,
    mat_inner: int | None = None,
    mat_top: int | None = None,
) -> None:
    """Create a watertight hollow annular masonry cylinder (true open interior shaft, never capped solid!)."""
    m_in = mat_outer if mat_inner is None else mat_inner
    m_top = mat_outer if mat_top is None else mat_top
    ob, ot, ib, it = [], [], [], []
    for i in range(segments):
        ang = (i / float(segments)) * math.tau
        ca, sa = math.cos(ang), math.sin(ang)
        ob.append(bm.verts.new((ca * r_outer_bot, sa * r_outer_bot, z_bot)))
        ot.append(bm.verts.new((ca * r_outer_top, sa * r_outer_top, z_top)))
        ib.append(bm.verts.new((ca * r_inner_bot, sa * r_inner_bot, z_bot)))
        it.append(bm.verts.new((ca * r_inner_top, sa * r_inner_top, z_top)))
    for i in range(segments):
        j = (i + 1) % segments
        # Outer wall (outward normal)
        f_out = bm.faces.new((ob[i], ob[j], ot[j], ot[i]))
        f_out.material_index = mat_outer
        # Inner shaft wall (inward normal toward hole center!)
        f_in = bm.faces.new((ib[j], ib[i], it[i], it[j]))
        f_in.material_index = m_in
        # Top annular coping rim (+Z normal)
        f_top = bm.faces.new((ot[i], ot[j], it[j], it[i]))
        f_top.material_index = m_top
        # Bottom annular ring (-Z normal)
        f_bot = bm.faces.new((ob[j], ob[i], ib[i], ib[j]))
        f_bot.material_index = mat_outer


def _add_chimney_with_pots(bm: bmesh.types.BMesh, center_xy: tuple[float, float], z0: float, z1: float, mat_brick: int, mat_stone: int, mat_terra: int, w: float = 0.84) -> None:
    cx, cy = center_xy
    bm_add_box(bm, (w, w, z1 - z0), center=(cx, cy, (z0 + z1) * 0.5), mat_idx=mat_brick)
    bm_add_box(bm, (w + 0.16, w + 0.16, 0.14), center=(cx, cy, z1 + 0.06), mat_idx=mat_stone)
    bm_add_box(bm, (w + 0.08, w + 0.08, 0.10), center=(cx, cy, z1 - 0.06), mat_idx=mat_stone)
    # Twin clay chimney pots
    for px in (-0.18, 0.18):
        bm_add_cylinder(bm, 0.11, 0.09, 0.34, segments=8, center=(cx + px, cy, z1 + 0.28), mat_idx=mat_terra)


def _add_wall_ivy_object(col: bpy.types.Collection, name: str, ivy_mat: bpy.types.Material, spots: list[tuple[tuple[float, float, float], tuple[float, float, float], float]]) -> bpy.types.Object:
    """Create climbing alpha-cutout ivy foliage cards clinging naturally to stonework."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    centers = []
    for pos, rot, sz in spots:
        bm_add_leaf_card(bm, pos, rot, size=sz, bend=0.08, mat_idx=0, uv_layer=uv_layer)
        centers.append(pos)
    obj = make_mesh_object(name, bm, col, ivy_mat, recalc_normals=False)
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    set_radial_normals(obj, centers, blend=0.65)
    paint_foliage_vertex_gradient(obj, canopy_center=centers[0], canopy_radius=2.2, inner_rgb=(0.68, 0.78, 0.62), outer_rgb=(0.98, 1.0, 0.90))
    return obj


# ---------------------------------------------------------------------------
# 1. Canonical Ghent Tavern ("De Gouden Gans" — Faithful to ref_tavern_hero.jpg & bldg_ghent_tavern.png!)
# ---------------------------------------------------------------------------

def build_village_tavern(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_village_tavern")
    bm = bmesh.new()
    # 0 plaster, 1 timber, 2 brick, 3 slate, 4 stone, 5 iron, 6 window_warm, 7 terra, 8 shutter, 9 brass
    mat_list = [
        mats["plaster"], mats["timber"], mats["brick"], mats["slate"],
        mats["stone"], mats["iron"], mats["window_warm"], mats["terra"],
        mats["shutter"], mats["brass"],
    ]

    # Footprint: 9.2m wide (X) x 5.8m deep (Y), front faces -Y (exports to Godot +Z!)
    w1, d1 = 9.0, 5.5
    # Heavy stone ashlar foundation plinth (0..0.68) + proper 3-step entrance staircase reaching flush to the door!
    bm_add_box(bm, (w1 + 0.24, d1 + 0.24, 0.68), center=(0.0, 0.0, 0.34), mat_idx=4)
    _add_stone_staircase(bm, cx=0.0, wall_y=-d1 * 0.5 - 0.06, top_z=0.66, width=2.05, steps=3, tread_depth=0.34, mat_stone=4)
    # Warm Flemish brick ground floor (0.68..3.35)
    bm_add_box(bm, (w1, d1, 2.67), center=(0.0, 0.0, 2.015), mat_idx=2)
    _add_corner_quoins(bm, w1 + 0.06, d1 + 0.06, 0.68, 3.32, mat_stone=4)

    # True overhanging JETTIED 2nd floor (3.35..5.65, overhangs 0.32m on front & sides!)
    w2, d2 = 9.56, 6.14
    bm_add_box(bm, (w2, d2, 2.30), center=(0.0, 0.0, 4.50), mat_idx=0)
    _add_half_timber_grid(bm, w2 + 0.04, d2 + 0.04, 3.35, 5.65, mat_timber=1, beam=0.16, bays_x=4, with_braces=True)

    # 5 carved oak corbel brackets supporting the front & rear jetties!
    for kx in (-4.2, -2.1, 0.0, 2.1, 4.2):
        _add_corbel_bracket(bm, (kx, -d1 * 0.5 - 0.02, 3.24), 0.0, mat_timber=1)
        _add_corbel_bracket(bm, (kx, d1 * 0.5 + 0.02, 3.24), math.pi, mat_timber=1)

    # Steep terracotta roof (ridge along X!) with exposed rafter tails & bargeboards
    _add_gable_prism(
        bm, w2, d2, 5.65, 8.65,
        mat_idx_wall=0, mat_idx_roof=7, mat_idx_timber=1,
        overhang_x=0.42, overhang_y=0.45, roof_thick=0.22,
        ridge_axis="X", with_rafters=True,
    )
    # Half-timber framing on both triangular gable ends (X = +-w2/2)
    for sx in (-1.0, 1.0):
        gx = sx * (w2 * 0.5 + 0.03)
        bm_add_box(bm, (0.12, 0.14, 2.85), center=(gx, 0.0, 7.05), mat_idx=1)
        bm_add_box(bm, (0.12, 2.45, 0.14), center=(gx, 0.0, 6.85), mat_idx=1)
        bm_add_box(bm, (0.12, 0.12, 1.45), center=(gx, -0.78, 6.42), rot_euler=(0.55, 0.0, 0.0), mat_idx=1)
        bm_add_box(bm, (0.12, 0.12, 1.45), center=(gx, 0.78, 6.42), rot_euler=(-0.55, 0.0, 0.0), mat_idx=1)

    # ICONIC CANONICAL DETAIL: Blue-slate repaired roof patch sitting proud on the left front terracotta slope!
    slope_ang = math.atan2(8.65 - 5.65, d2 * 0.5)
    bm_add_box(bm, (2.15, 2.05, 0.14), center=(-2.45, -1.78, 7.36), rot_euler=(slope_ang, 0.0, 0.0), mat_idx=3)

    # ICONIC CANONICAL DETAIL: Central pitched cream-plaster roof dormer with 4-pane window!
    bm_add_box(bm, (1.85, 1.90, 1.38), center=(0.45, -2.05, 6.95), mat_idx=0)
    _add_gable_prism(
        bm, 1.92, 2.05, 7.62, 8.55,
        mat_idx_wall=0, mat_idx_roof=7, mat_idx_timber=1,
        overhang_x=0.22, overhang_y=0.25, roof_thick=0.14,
        center_xy=(0.45, -2.08), ridge_axis="Y", with_rafters=False,
    )
    _add_window_unit(bm, (0.45, -3.02, 7.02), 0.0, 0.78, 0.82, mat_timber=1, mat_glass=6, mat_stone=4)

    # Brick & stone chimney with twin clay pots on right rear slope
    _add_chimney_with_pots(bm, (2.65, 0.75), 6.50, 9.25, mat_brick=2, mat_stone=4, mat_terra=7, w=0.92)

    # Ground floor Arched Oak Double Door + Hanging Golden Spur/Goose Tavern Sign!
    _add_arched_door_unit(bm, (0.0, -d1 * 0.5 - 0.02, 1.72), 0.0, 1.48, 2.18, mat_timber=1, mat_iron=5, mat_stone=4, mat_brass=9)
    # Scrolled wrought-iron tavern sign bracket right of doorway
    bm_add_box(bm, (0.95, 0.07, 0.07), center=(1.42, -d1 * 0.5 - 0.25, 2.68), mat_idx=5)
    bm_add_box(bm, (0.07, 0.07, 0.42), center=(1.02, -d1 * 0.5 - 0.25, 2.48), mat_idx=5)
    bm_add_box(bm, (0.42, 0.06, 0.06), center=(1.18, -d1 * 0.5 - 0.25, 2.52), rot_euler=(0.0, -0.78, 0.0), mat_idx=5)
    bm_add_box(bm, (0.58, 0.08, 0.68), center=(1.55, -d1 * 0.5 - 0.25, 2.24), mat_idx=1)  # Timber sign board
    bm_add_box(bm, (0.46, 0.10, 0.54), center=(1.55, -d1 * 0.5 - 0.25, 2.24), mat_idx=9)  # Burnished gold emblem plaque

    # Ground floor recessed windows with canonical FOREST-GREEN shutters!
    _add_window_unit(bm, (-2.65, -d1 * 0.5 - 0.01, 1.98), 0.0, 1.18, 1.05, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=8)
    _add_window_unit(bm, (2.65, -d1 * 0.5 - 0.01, 1.98), 0.0, 1.18, 1.05, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=8)
    # 2nd floor 4 rhythmic warm paned windows across the jettied plaster facade!
    for wx in (-3.30, -1.10, 1.10, 3.30):
        _add_window_unit(bm, (wx, -d2 * 0.5 - 0.01, 4.52), 0.0, 0.96, 1.04, mat_timber=1, mat_glass=6, mat_stone=4)
    # Side & back windows
    _add_window_unit(bm, (-w2 * 0.5 - 0.01, 0.0, 4.52), -math.pi * 0.5, 0.92, 0.98, mat_timber=1, mat_glass=6, mat_stone=4)
    _add_window_unit(bm, (w2 * 0.5 + 0.01, 0.0, 4.52), math.pi * 0.5, 0.92, 0.98, mat_timber=1, mat_glass=6, mat_stone=4)
    _add_window_unit(bm, (-2.2, d2 * 0.5 + 0.01, 4.52), math.pi, 0.96, 1.00, mat_timber=1, mat_glass=6, mat_stone=4)
    _add_window_unit(bm, (2.2, d2 * 0.5 + 0.01, 4.52), math.pi, 0.96, 1.00, mat_timber=1, mat_glass=6, mat_stone=4)

    obj = make_mesh_object("village_tavern_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.44)
    apply_bevel_and_normals(obj, width=0.016, segments=2)

    # Climbing lush alpha-cutout ivy along the left brick corner!
    ivy_spots = [
        ((-4.58, -2.10, 1.15), (0.0, math.pi * 0.5, 0.15), 1.15),
        ((-4.58, -1.35, 2.05), (0.0, math.pi * 0.5, -0.35), 1.25),
        ((-4.58, -2.55, 2.65), (0.0, math.pi * 0.5, 0.65), 1.05),
        ((-4.20, -2.82, 1.25), (math.pi * 0.5, 0.0, 0.25), 1.05),
        ((-4.35, -2.82, 2.35), (math.pi * 0.5, 0.0, -0.45), 1.10),
    ]
    _add_wall_ivy_object(col, "tavern_wall_ivy", mats["ivy"], ivy_spots)

    # Static -colonly proxy
    bm_col = bmesh.new()
    bm_add_box(bm_col, (9.5, 6.0, 5.8), center=(0.0, 0.0, 2.9))
    make_mesh_object("village_tavern_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 2. Flemish Stepped-Gable Cottage A (Brick & Jettied Plaster + Green Shutters + Flowerboxes)
# ---------------------------------------------------------------------------

def build_flemish_cottage_a(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_flemish_cottage_a")
    bm = bmesh.new()
    # 0 plaster, 1 timber, 2 brick, 3 terra, 4 stone, 5 iron, 6 window_warm, 7 shutter, 8 flower_red
    mat_list = [
        mats["plaster"], mats["timber"], mats["brick"], mats["terra"],
        mats["stone"], mats["iron"], mats["window_warm"], mats["shutter"], mats["flower_red"],
    ]

    bm_add_box(bm, (6.2, 5.2, 0.60), center=(0.0, 0.0, 0.30), mat_idx=4)
    _add_stone_staircase(bm, cx=0.0, wall_y=-2.50, top_z=0.60, width=1.48, steps=3, tread_depth=0.32, mat_stone=4)
    # Brick ground floor + stone corner quoins
    bm_add_box(bm, (5.9, 4.9, 2.50), center=(0.0, 0.0, 1.85), mat_idx=2)
    _add_corner_quoins(bm, 5.96, 4.96, 0.60, 3.06, mat_stone=4)
    # Jettied weathered cream plaster upper floor with diagonal braces
    bm_add_box(bm, (6.36, 5.36, 2.15), center=(0.0, 0.0, 4.175), mat_idx=0)
    _add_half_timber_grid(bm, 6.40, 5.40, 3.10, 5.25, mat_timber=1, beam=0.15, bays_x=3, with_braces=True)

    for kx in (-2.4, -0.8, 0.8, 2.4):
        _add_corbel_bracket(bm, (kx, -2.48, 3.00), 0.0, mat_timber=1)
        _add_corbel_bracket(bm, (kx, 2.48, 3.00), math.pi, mat_timber=1)

    _add_gable_prism(bm, 6.36, 5.36, 5.25, 7.90, mat_idx_wall=2, mat_idx_roof=3, mat_idx_timber=1, overhang_x=0.38, overhang_y=0.06, ridge_axis="Y")
    _add_stepped_gable(bm, 0.0, -2.80, 6.52, 5.25, 8.05, steps=5, thick=0.34, mat_brick=2, mat_stone=4)
    _add_stepped_gable(bm, 0.0, 2.80, 6.52, 5.25, 8.05, steps=5, thick=0.34, mat_brick=2, mat_stone=4)
    # Little attic gable window + iron wall-anchors
    _add_window_unit(bm, (0.0, -2.98, 6.45), 0.0, 0.62, 0.72, mat_timber=1, mat_glass=6, mat_stone=4)
    for ax in (-2.0, 0.0, 2.0):
        bm_add_box(bm, (0.09, 0.07, 0.52), center=(ax, -2.97, 5.45), mat_idx=5)
        bm_add_box(bm, (0.34, 0.044, 0.08), center=(ax, -2.97, 5.45), mat_idx=5)

    _add_chimney_with_pots(bm, (1.85, 1.15), 6.20, 8.65, mat_brick=2, mat_stone=4, mat_terra=3, w=0.78)
    _add_arched_door_unit(bm, (0.0, -2.47, 1.65), 0.0, 1.08, 2.05, mat_timber=1, mat_iron=5, mat_stone=4)
    _add_window_unit(bm, (-1.85, -2.47, 1.90), 0.0, 0.88, 0.96, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7, with_flowerbox=True, mat_flower=8)
    _add_window_unit(bm, (1.85, -2.47, 1.90), 0.0, 0.88, 0.96, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7, with_flowerbox=True, mat_flower=8)
    _add_window_unit(bm, (-1.50, -2.70, 4.18), 0.0, 0.86, 0.96, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7)
    _add_window_unit(bm, (1.50, -2.70, 4.18), 0.0, 0.86, 0.96, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7)
    _add_window_unit(bm, (0.0, 2.70, 4.18), math.pi, 0.86, 0.96, mat_timber=1, mat_glass=6, mat_stone=4)
    _add_window_unit(bm, (-3.20, 0.0, 4.18), -math.pi * 0.5, 0.85, 0.92, mat_timber=1, mat_glass=6, mat_stone=4)

    obj = make_mesh_object("cottage_a_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.46)
    apply_bevel_and_normals(obj, width=0.016, segments=2)

    ivy_spots = [
        ((3.02, -1.85, 1.15), (0.0, -math.pi * 0.5, 0.25), 1.05),
        ((3.02, -2.25, 2.15), (0.0, -math.pi * 0.5, -0.35), 1.00),
        ((2.65, -2.54, 1.25), (math.pi * 0.5, 0.0, 0.40), 0.95),
    ]
    _add_wall_ivy_object(col, "cottage_a_ivy", mats["ivy"], ivy_spots)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (6.4, 5.4, 5.4), center=(0.0, 0.0, 2.7))
    make_mesh_object("cottage_a_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 3. Flemish Townhouse Cottage B (Tall Brick + Slate Roof + Dormer + Green Shutters)
# ---------------------------------------------------------------------------

def build_flemish_cottage_b(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_flemish_cottage_b")
    bm = bmesh.new()
    # 0 brick, 1 timber, 2 slate, 3 plaster, 4 stone, 5 iron, 6 window_warm, 7 shutter, 8 terra, 9 flower_gold
    mat_list = [
        mats["brick"], mats["timber"], mats["slate"], mats["plaster"],
        mats["stone"], mats["iron"], mats["window_warm"], mats["shutter"], mats["terra"], mats["flower_gold"],
    ]

    bm_add_box(bm, (6.8, 5.4, 0.60), center=(0.0, 0.0, 0.30), mat_idx=4)
    _add_stone_staircase(bm, cx=-1.1, wall_y=-2.60, top_z=0.60, width=1.55, steps=3, tread_depth=0.32, mat_stone=4)
    bm_add_box(bm, (6.5, 5.1, 2.80), center=(0.0, 0.0, 2.00), mat_idx=0)
    _add_corner_quoins(bm, 6.56, 5.16, 0.60, 3.36, mat_stone=4)
    bm_add_box(bm, (6.72, 5.34, 2.25), center=(0.0, 0.0, 4.525), mat_idx=3)
    _add_half_timber_grid(bm, 6.76, 5.38, 3.40, 5.65, mat_timber=1, beam=0.15, bays_x=3, with_braces=True)

    for kx in (-2.6, -0.9, 0.9, 2.6):
        _add_corbel_bracket(bm, (kx, -2.58, 3.30), 0.0, mat_timber=1)

    _add_gable_prism(bm, 6.72, 5.34, 5.65, 8.45, mat_idx_wall=0, mat_idx_roof=2, mat_idx_timber=1, overhang_x=0.40, overhang_y=0.06, ridge_axis="Y")
    _add_stepped_gable(bm, 0.0, -2.78, 6.86, 5.65, 8.60, steps=5, thick=0.34, mat_brick=0, mat_stone=4)
    _add_stepped_gable(bm, 0.0, 2.78, 6.86, 5.65, 8.60, steps=5, thick=0.34, mat_brick=0, mat_stone=4)

    # Attic window + iron muurankers
    _add_window_unit(bm, (0.0, -2.96, 6.95), 0.0, 0.66, 0.76, mat_timber=1, mat_glass=6, mat_stone=4)
    for ax in (-2.2, 0.0, 2.2):
        bm_add_box(bm, (0.10, 0.07, 0.56), center=(ax, -2.95, 5.85), mat_idx=5)
        bm_add_box(bm, (0.36, 0.044, 0.08), center=(ax, -2.95, 5.85), mat_idx=5)

    # Side pitched roof dormer
    bm_add_box(bm, (1.55, 1.45, 1.18), center=(-1.85, -0.25, 6.85), mat_idx=3)
    _add_gable_prism(bm, 1.65, 1.55, 7.42, 8.10, mat_idx_wall=3, mat_idx_roof=2, mat_idx_timber=1, overhang_x=0.16, overhang_y=0.18, center_xy=(-1.85, -0.25), ridge_axis="X", with_rafters=False)

    _add_chimney_with_pots(bm, (-2.05, 1.25), 6.55, 9.10, mat_brick=0, mat_stone=4, mat_terra=8, w=0.82)
    _add_arched_door_unit(bm, (-1.1, -2.57, 1.68), 0.0, 1.12, 2.10, mat_timber=1, mat_iron=5, mat_stone=4)
    _add_window_unit(bm, (1.45, -2.57, 1.95), 0.0, 1.05, 1.05, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7, with_flowerbox=True, mat_flower=9)
    _add_window_unit(bm, (-1.50, -2.69, 4.55), 0.0, 0.95, 1.00, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7)
    _add_window_unit(bm, (1.50, -2.69, 4.55), 0.0, 0.95, 1.00, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7)
    _add_window_unit(bm, (3.27, 0.0, 1.95), math.pi * 0.5, 0.95, 1.00, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=7)

    obj = make_mesh_object("cottage_b_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.46)
    apply_bevel_and_normals(obj, width=0.016, segments=2)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (6.7, 5.4, 5.7), center=(0.0, 0.0, 2.85))
    make_mesh_object("cottage_b_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 4. Medieval Smithy Workshop (Stone Masonry, Braced Timber Trusses, Exposed Rafters, Forge & Anvil)
# ---------------------------------------------------------------------------

def build_smithy_workshop(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_smithy_workshop")
    bm = bmesh.new()
    # 0 stone, 1 timber, 2 brick, 3 slate, 4 iron, 5 embers, 6 terra
    mat_list = [mats["stone"], mats["timber"], mats["brick"], mats["slate"], mats["iron"], mats["ember_glow"], mats["terra"]]

    # Paved stone pad + masonry back & left walls + corner quoins
    bm_add_box(bm, (6.9, 5.3, 0.26), center=(0.0, 0.0, 0.13), mat_idx=0)
    bm_add_box(bm, (6.5, 0.58, 2.95), center=(0.0, 2.15, 1.72), mat_idx=0)
    bm_add_box(bm, (0.58, 4.65, 2.92), center=(-2.95, 0.0, 1.66), mat_idx=2)
    # 4 heavy oak posts + diagonal knee-braces + eaves lintel beam
    for px, py in ((2.95, -2.1), (-2.95, -2.1), (2.95, 2.1), (-2.95, 2.1)):
        bm_add_box(bm, (0.28, 0.28, 2.92), center=(px, py, 1.66), mat_idx=1)
    # Front knee braces
    bm_add_box(bm, (0.14, 0.14, 0.85), center=(-2.55, -2.1, 2.80), rot_euler=(0.0, 0.78, 0.0), mat_idx=1)
    bm_add_box(bm, (0.14, 0.14, 0.85), center=(2.55, -2.1, 2.80), rot_euler=(0.0, -0.78, 0.0), mat_idx=1)
    bm_add_box(bm, (0.14, 0.14, 0.85), center=(2.95, -1.70, 2.80), rot_euler=(-0.78, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (6.6, 0.26, 0.26), center=(0.0, -2.1, 3.16), mat_idx=1)
    # Exposed roof rafters + single-pitch mossy slate roof
    for rx in (-2.8, -1.85, -0.9, 0.05, 1.0, 1.95, 2.85):
        bm_add_box(bm, (0.12, 5.75, 0.16), center=(rx, 0.0, 3.55), rot_euler=(0.24, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (7.3, 5.75, 0.24), center=(0.0, 0.0, 3.74), rot_euler=(0.24, 0.0, 0.0), mat_idx=3)

    # Stone forge hearth + glowing coal bed + brick hood & chimney with stone cap
    bm_add_box(bm, (2.15, 1.75, 1.18), center=(-1.5, 1.1, 0.82), mat_idx=0)
    bm_add_box(bm, (2.25, 1.85, 0.12), center=(-1.5, 1.1, 1.42), mat_idx=0)
    bm_add_box(bm, (1.28, 1.08, 0.18), center=(-1.5, 1.0, 1.44), mat_idx=5)
    bm_add_box(bm, (1.55, 1.35, 1.65), center=(-1.5, 1.3, 2.50), mat_idx=2)
    _add_chimney_with_pots(bm, (-1.5, 1.3), 3.30, 5.55, mat_brick=2, mat_stone=0, mat_terra=6, w=1.08)

    # Banded Oak Stump + Detailed Horned Iron Anvil + Quench Tub
    bm_add_cylinder(bm, 0.36, 0.32, 0.72, segments=12, center=(0.9, -0.3, 0.60), mat_idx=1)
    bm_add_cylinder(bm, 0.35, 0.35, 0.06, segments=12, center=(0.9, -0.3, 0.84), mat_idx=4)
    bm_add_box(bm, (0.48, 0.28, 0.22), center=(0.9, -0.3, 1.06), mat_idx=4)
    bm_add_box(bm, (0.72, 0.24, 0.16), center=(0.9, -0.3, 1.24), mat_idx=4)
    bm_add_cylinder(bm, 0.095, 0.02, 0.32, segments=10, center=(1.36, -0.3, 1.24), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=4)
    # Quench water barrel beside anvil
    bm_add_cylinder(bm, 0.30, 0.34, 0.72, segments=12, center=(-0.25, -0.55, 0.60), mat_idx=1)
    bm_add_cylinder(bm, 0.345, 0.345, 0.05, segments=12, center=(-0.25, -0.55, 0.82), mat_idx=4)
    bm_add_cylinder(bm, 0.32, 0.32, 0.05, segments=12, center=(-0.25, -0.55, 0.44), mat_idx=4)

    # Oak Workbench + resting blacksmith hammer
    bm_add_box(bm, (2.25, 0.85, 0.14), center=(1.55, 1.38, 1.08), mat_idx=1)
    for lx in (0.65, 2.45):
        bm_add_box(bm, (0.14, 0.72, 0.88), center=(lx, 1.38, 0.64), mat_idx=1)
    bm_add_box(bm, (0.06, 0.42, 0.05), center=(1.35, 1.28, 1.18), rot_euler=(0.0, 0.0, 0.35), mat_idx=1)
    bm_add_box(bm, (0.18, 0.09, 0.09), center=(1.42, 1.46, 1.20), rot_euler=(0.0, 0.0, 0.35), mat_idx=4)

    obj = make_mesh_object("smithy_workshop_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.48)
    apply_bevel_and_normals(obj, width=0.015, segments=2)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (6.5, 0.65, 3.1), center=(0.0, 2.15, 1.65))
    bm_add_box(bm_col, (0.65, 4.7, 3.1), center=(-2.95, 0.0, 1.65))
    bm_add_box(bm_col, (2.2, 1.8, 2.5), center=(-1.5, 1.1, 1.25))
    bm_add_box(bm_col, (0.9, 0.9, 1.4), center=(0.9, -0.3, 0.7))
    bm_add_box(bm_col, (2.2, 0.9, 1.1), center=(1.55, 1.38, 0.55))
    make_mesh_object("smithy_workshop_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 5. Dressed Stone-Masonry Arched Canal Bridge (Curved Voussoir Arch Ring!)
# ---------------------------------------------------------------------------

def build_stone_canal_bridge(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_stone_canal_bridge")
    bm = bmesh.new()
    # 0 stone masonry, 1 cobble deck, 2 timber
    mat_list = [mats["stone"], mats["cobble"], mats["timber"]]

    segs = 14
    span = 7.4
    deck_w = 4.25
    for i in range(segs):
        t0 = (i / float(segs)) * 2.0 - 1.0
        t1 = ((i + 1) / float(segs)) * 2.0 - 1.0
        tm = 0.5 * (t0 + t1)
        x0, x1 = t0 * span * 0.5, t1 * span * 0.5
        xm = 0.5 * (x0 + x1)
        seg_len = (x1 - x0) + 0.06
        z_arch = 1.04 * (1.0 - tm * tm)
        slope = math.atan2(-2.08 * tm / (span * 0.5), 1.0)

        # Cobble roadway deck (slightly narrower than parapet inner faces so zero vertical Z-fighting!)
        bm_add_box(bm, (seg_len, deck_w - 0.68, 0.34), center=(xm, 0.0, z_arch - 0.14), rot_euler=(0.0, -slope, 0.0), mat_idx=1)
        # Dressed stone spandrel side faces & curved arch voussoir trim blocks!
        for py in (-deck_w * 0.5 + 0.22, deck_w * 0.5 - 0.22):
            off_y = 0.015 if (i % 2 == 0) else 0.0
            bm_add_box(bm, (seg_len, 0.44 + off_y, 0.92), center=(xm, py, z_arch + 0.36), rot_euler=(0.0, -slope, 0.0), mat_idx=0)
            # Chamfered stone coping cap on top of parapet
            bm_add_box(bm, (seg_len + 0.03, 0.54 + off_y, 0.14), center=(xm, py, z_arch + 0.86), rot_euler=(0.0, -slope, 0.0), mat_idx=0)
            # Protruding curved stone arch voussoir ring underneath the parapet edge!
            bm_add_box(bm, (seg_len * 0.92, 0.52 + off_y, 0.24), center=(xm, py, z_arch - 0.24), rot_euler=(0.0, -slope, 0.0), mat_idx=0)

    # Heavy stone abutments descending into the canal water
    for sx in (-1.0, 1.0):
        bm_add_box(bm, (1.55, deck_w + 0.24, 2.0), center=(sx * (span * 0.5 - 0.52), 0.0, -0.82), mat_idx=0)
        for sy in (-1.0, 1.0):
            # Corner dressed stone pier bollards with capstones
            bm_add_box(bm, (0.58, 0.58, 1.18), center=(sx * (span * 0.5 - 0.12), sy * (deck_w * 0.5 - 0.22), 0.54), mat_idx=0)
            bm_add_box(bm, (0.68, 0.68, 0.14), center=(sx * (span * 0.5 - 0.12), sy * (deck_w * 0.5 - 0.22), 1.16), mat_idx=0)

    obj = make_mesh_object("stone_canal_bridge_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.46)
    apply_bevel_and_normals(obj, width=0.018, segments=2)

    bm_col = bmesh.new()
    # Arched deck & parapet colliders following z_arch so the central 5.3m canal archway is 100% open to swim under!
    for i in range(6):
        t0 = (i / 6.0) * 2.0 - 1.0
        t1 = ((i + 1) / 6.0) * 2.0 - 1.0
        tm = 0.5 * (t0 + t1)
        xm = tm * span * 0.5
        seg_len = (span / 6.0) + 0.10
        z_arch = 1.04 * (1.0 - tm * tm)
        slope = math.atan2(-2.08 * tm / (span * 0.5), 1.0)
        bm_add_box(bm_col, (seg_len, deck_w, 0.34), center=(xm, 0.0, z_arch - 0.14), rot_euler=(0.0, -slope, 0.0))
        for py in (-deck_w * 0.5 + 0.22, deck_w * 0.5 - 0.22):
            bm_add_box(bm_col, (seg_len, 0.46, 0.92), center=(xm, py, z_arch + 0.46), rot_euler=(0.0, -slope, 0.0))
    # Bank abutments ONLY on far West/East ends (|x| > 2.65m)
    for sx in (-1.0, 1.0):
        bm_add_box(bm_col, (1.15, deck_w + 0.20, 2.0), center=(sx * 3.22, 0.0, -0.82))
    make_mesh_object("stone_canal_bridge_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 6. Village Stone Well (Mossy Stone Masonry, Knee-Braced Slate Canopy, Windlass & Banded Bucket)
# ---------------------------------------------------------------------------

def build_village_stone_well(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_village_stone_well")
    bm = bmesh.new()
    # 0 stone, 1 timber, 2 slate, 3 iron, 4 rope, 5 cobble, 6 well_shaft_dark, 7 well_water
    mat_shaft_dark = make_pbr_material("MatWellShaftDark", None, base_color=(0.012, 0.015, 0.018, 1.0), roughness=0.94)
    mat_well_water = make_pbr_material("MatWellWater", None, base_color=(0.010, 0.035, 0.042, 1.0), metallic=0.15, roughness=0.08)
    mat_list = [mats["stone"], mats["timber"], mats["slate"], mats["iron"], mats["rope"], mats["cobble"], mat_shaft_dark, mat_well_water]

    # Circular blue-slate flagstone base apron (solid under ring, open well shaft descends inside!)
    bm_add_cylinder(bm, 1.54, 1.46, 0.14, segments=18, center=(0, 0, 0.07), mat_idx=5)
    # TRUE HOLLOW annular dressed-stone well drum (outer 0.94..0.91, open interior hole radius 0.64!)
    _add_hollow_stone_ring(bm, 0.94, 0.91, 0.64, 0.64, z_bot=0.12, z_top=1.00, segments=16, mat_outer=0, mat_inner=6, mat_top=0)
    # TRUE HOLLOW overhanging dressed-stone coping rim framing the open dark well hole!
    _add_hollow_stone_ring(bm, 1.04, 1.02, 0.62, 0.60, z_bot=0.98, z_top=1.14, segments=16, mat_outer=0, mat_inner=6, mat_top=0)
    # Deep interior dark masonry shadow lining + glossy dark reflective water disk recessed deep at z = 0.28!
    _add_hollow_stone_ring(bm, 0.65, 0.65, 0.62, 0.62, z_bot=0.14, z_top=0.99, segments=16, mat_outer=6, mat_inner=6, mat_top=6)
    bm_add_cylinder(bm, 0.63, 0.63, 0.04, segments=16, center=(0, 0, 0.28), mat_idx=7)

    # Oak canopy posts resting cleanly on the hollow stone coping ring + diagonal knee-braces + iron-banded windlass
    for sx in (-0.82, 0.82):
        bm_add_box(bm, (0.17, 0.17, 1.66), center=(sx, 0.0, 1.94), mat_idx=1)
        bm_add_box(bm, (0.11, 0.11, 0.52), center=(sx - math.copysign(0.20, sx), 0.0, 2.40), rot_euler=(0.0, math.copysign(0.75, sx), 0.0), mat_idx=1)
    bm_add_cylinder(bm, 0.095, 0.095, 1.78, segments=10, center=(0, 0, 1.84), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=1)
    # Coiled rope around windlass
    bm_add_cylinder(bm, 0.125, 0.125, 0.42, segments=10, center=(0, 0, 1.84), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=4)
    # Iron crank handle
    bm_add_box(bm, (0.06, 0.06, 0.24), center=(0.96, 0.0, 1.94), mat_idx=3)
    bm_add_cylinder(bm, 0.028, 0.028, 0.22, segments=8, center=(1.06, 0.0, 2.04), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=1)

    # Hanging hemp rope descending INTO the open dark well hole + banded oak bucket hanging inside the opening!
    bm_add_cylinder(bm, 0.022, 0.022, 0.92, segments=6, center=(0, 0, 1.36), mat_idx=4)
    # Hollow-rimmed bucket (staves + iron hoops + interior dark water sheen!)
    _add_hollow_stone_ring(bm, 0.15, 0.19, 0.12, 0.16, z_bot=0.78, z_top=1.08, segments=12, mat_outer=1, mat_inner=1, mat_top=1)
    bm_add_cylinder(bm, 0.145, 0.145, 0.04, segments=12, center=(0, 0, 0.80), mat_idx=1)
    bm_add_cylinder(bm, 0.15, 0.15, 0.02, segments=12, center=(0, 0, 0.97), mat_idx=7)
    bm_add_cylinder(bm, 0.190, 0.190, 0.028, segments=12, center=(0, 0, 1.02), mat_idx=3)
    bm_add_cylinder(bm, 0.165, 0.165, 0.028, segments=12, center=(0, 0, 0.85), mat_idx=3)
    # Iron bail handle on bucket
    bm_add_box(bm, (0.34, 0.022, 0.022), center=(0, 0, 1.15), mat_idx=3)
    for sx in (-0.16, 0.16):
        bm_add_box(bm, (0.022, 0.022, 0.12), center=(sx, 0, 1.10), mat_idx=3)

    # Pitched slate roof canopy with exposed rafters & ridge cap
    _add_gable_prism(bm, 2.30, 1.85, 2.62, 3.44, mat_idx_wall=1, mat_idx_roof=2, mat_idx_timber=1, overhang_x=0.28, overhang_y=0.26, ridge_axis="X", with_rafters=True)

    obj = make_mesh_object("village_stone_well_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.56)
    apply_bevel_and_normals(obj, width=0.010, segments=2)

    bm_col = bmesh.new()
    bm_add_cylinder(bm_col, 1.04, 1.04, 2.8, segments=8, center=(0, 0, 1.4))
    make_mesh_object("village_stone_well_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 7. Market Stall Overflowing with Bread, Apples, Cabbages & Wicker Baskets!
# ---------------------------------------------------------------------------

def build_market_stall(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_market_stall")
    bm = bmesh.new()
    # 0 timber, 1 awning, 2 iron, 3 bread, 4 apple, 5 cabbage, 6 pumpkin, 7 burlap
    mat_list = [mats["timber"], mats["awning"], mats["iron"], mats["bread"], mats["apple"], mats["cabbage"], mats["pumpkin"], mats["burlap"]]

    # Framed counter with planked lower shelf & counter overhang
    bm_add_box(bm, (3.08, 1.02, 0.86), center=(0.0, 0.0, 0.47), mat_idx=0)
    bm_add_box(bm, (3.26, 1.22, 0.10), center=(0.0, 0.0, 0.94), mat_idx=0)
    for sx in (-1.48, 1.48):
        bm_add_box(bm, (0.14, 0.14, 2.28), center=(sx, -0.52, 1.14), mat_idx=0)
        bm_add_box(bm, (0.14, 0.14, 2.78), center=(sx, 0.52, 1.39), mat_idx=0)
        bm_add_box(bm, (0.09, 0.09, 0.52), center=(sx - math.copysign(0.18, sx), -0.52, 2.02), rot_euler=(0.0, math.copysign(0.75, sx), 0.0), mat_idx=0)
    # Top awning beams + sloped weathered striped canvas (sloping DOWN toward customer at -Y!) + front valance skirt
    bm_add_box(bm, (3.20, 0.10, 0.10), center=(0.0, -0.52, 2.26), mat_idx=0)
    bm_add_box(bm, (3.20, 0.10, 0.10), center=(0.0, 0.52, 2.74), mat_idx=0)
    bm_add_box(bm, (3.52, 2.12, 0.08), center=(0.0, -0.04, 2.52), rot_euler=(0.26, 0.0, 0.0), mat_idx=1)
    bm_add_box(bm, (3.52, 0.06, 0.24), center=(0.0, -1.04, 2.16), mat_idx=1)

    # 3 overflowing tilted wooden display trays filled with bread loaves, red apples & green cabbages!
    for tx in (-0.98, 0.0, 0.98):
        bm_add_box(bm, (0.82, 0.64, 0.14), center=(tx, -0.06, 1.06), rot_euler=(-0.12, 0.0, 0.0), mat_idx=0)
    # Left tray: golden Flemish bread loaves
    for lx, ly in ((-1.18, -0.14), (-0.96, -0.10), (-0.74, -0.14), (-1.06, 0.08), (-0.82, 0.08)):
        bm_add_sphere(bm, 0.12, center=(lx, ly, 1.15), scale=(1.25, 0.85, 0.62), subdivisions=1, mat_idx=3)
    # Center tray: crisp red apples mound
    for ax in (-0.24, -0.10, 0.04, 0.18, 0.26):
        for ay in (-0.18, -0.04, 0.10):
            bm_add_sphere(bm, 0.065, center=(ax, ay, 1.14 + (0.04 if abs(ax) < 0.12 and abs(ay) < 0.08 else 0.0)), subdivisions=1, mat_idx=4)
    # Right tray: leafy green cabbages & autumn pumpkins
    for cx, cy, cm in ((0.76, -0.14, 5), (0.98, -0.12, 5), (1.18, -0.10, 5), (0.86, 0.08, 6), (1.12, 0.08, 6)):
        bm_add_sphere(bm, 0.115, center=(cx, cy, 1.16), scale=(1.05, 1.05, 0.82), subdivisions=1, mat_idx=cm)
    # Wicker/burlap produce basket tucked beside the counter
    bm_add_cylinder(bm, 0.22, 0.28, 0.36, segments=10, center=(-1.12, -0.78, 0.18), mat_idx=7)
    for px, py in ((-1.18, -0.78), (-1.06, -0.74), (-1.12, -0.84)):
        bm_add_sphere(bm, 0.08, center=(px, py, 0.38), subdivisions=1, mat_idx=4)

    obj = make_mesh_object("market_stall_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.56)
    apply_bevel_and_normals(obj, width=0.010, segments=2)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (3.25, 1.35, 2.6), center=(0.0, 0.0, 1.3))
    make_mesh_object("market_stall_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 8. Authentic 8-Spoked Medieval Wooden Cart with Oak Barrels & Burlap Sacks
# ---------------------------------------------------------------------------

def build_wooden_horse_cart(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_wooden_horse_cart")
    bm = bmesh.new()
    # 0 timber, 1 iron, 2 burlap
    mat_list = [mats["timber"], mats["iron"], mats["burlap"]]

    # Axle + TWO GENUINE 8-SPOKED MEDIEVAL WHEELS (iron rim + wooden felloe + 8 spokes + hub!)
    bm_add_cylinder(bm, 0.075, 0.075, 1.88, segments=8, center=(0, 0.1, 0.56), rot_euler=(0, math.pi * 0.5, 0), mat_idx=0)
    for wx in (-0.86, 0.86):
        # Hub
        bm_add_cylinder(bm, 0.13, 0.13, 0.20, segments=10, center=(wx, 0.1, 0.56), rot_euler=(0, math.pi * 0.5, 0), mat_idx=1)
        # 12-segment ring rim (wooden felloe + iron tire)
        r_wheel = 0.54
        rim_segs = 12
        for s in range(rim_segs):
            a0 = (s / float(rim_segs)) * math.tau
            am = ((s + 0.5) / float(rim_segs)) * math.tau
            seg_c = (wx, 0.1 + math.cos(am) * r_wheel, 0.56 + math.sin(am) * r_wheel)
            bm_add_box(bm, (0.09, 0.30, 0.075), center=seg_c, rot_euler=(am + math.pi * 0.5, 0.0, 0.0), mat_idx=0)
            tire_c = (wx, 0.1 + math.cos(am) * (r_wheel + 0.032), 0.56 + math.sin(am) * (r_wheel + 0.032))
            bm_add_box(bm, (0.095, 0.31, 0.025), center=tire_c, rot_euler=(am + math.pi * 0.5, 0.0, 0.0), mat_idx=1)
        # 8 wooden spokes radiating from hub to rim!
        for sp in range(8):
            ang = (sp / 8.0) * math.tau
            bm_add_box(bm, (0.045, 0.05, r_wheel * 0.90), center=(wx, 0.1 + math.cos(ang) * r_wheel * 0.48, 0.56 + math.sin(ang) * r_wheel * 0.48), rot_euler=(ang - math.pi * 0.5, 0.0, 0.0), mat_idx=0)

    # Slatted oak cart bed + staked side rails + rear tailgate
    bm_add_box(bm, (1.38, 2.28, 0.12), center=(0, 0.14, 0.68), mat_idx=0)
    for sx in (-0.66, 0.66):
        for py in (-0.85, -0.20, 0.45, 1.12):
            bm_add_box(bm, (0.08, 0.08, 0.62), center=(sx, py, 1.02), mat_idx=0)
        for rz in (0.92, 1.22):
            bm_add_box(bm, (0.07, 2.24, 0.11), center=(sx, 0.14, rz), mat_idx=0)
    bm_add_box(bm, (1.36, 0.09, 0.58), center=(0.0, 1.24, 1.02), mat_idx=0)
    # Front resting oak shafts
    for sx in (-0.42, 0.42):
        bm_add_box(bm, (0.09, 1.42, 0.09), center=(sx, -1.52, 0.36), rot_euler=(0.35, 0.0, 0.0), mat_idx=0)

    # Cargo inside cart: two strapped oak barrels + plump burlap grain sacks!
    for bx, by in ((-0.26, 0.52), (0.28, 0.45)):
        bm_add_cylinder(bm, 0.25, 0.25, 0.68, segments=12, center=(bx, by, 1.08), mat_idx=0)
        bm_add_cylinder(bm, 0.26, 0.26, 0.04, segments=12, center=(bx, by, 1.26), mat_idx=1)
        bm_add_cylinder(bm, 0.26, 0.26, 0.04, segments=12, center=(bx, by, 0.90), mat_idx=1)
    bm_add_sphere(bm, 0.30, center=(-0.18, -0.35, 0.96), scale=(1.15, 1.45, 0.72), subdivisions=2, mat_idx=2)
    bm_add_sphere(bm, 0.27, center=(0.24, -0.42, 0.94), scale=(1.05, 1.35, 0.70), subdivisions=2, mat_idx=2)

    obj = make_mesh_object("wooden_horse_cart_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.65)
    apply_bevel_and_normals(obj, width=0.008, segments=2)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (1.85, 3.1, 1.6), center=(0, -0.1, 0.80))
    make_mesh_object("wooden_horse_cart_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 9. Forged Wrought-Iron Flemish Street Lantern Post (matching ref_village_square.jpg!)
# ---------------------------------------------------------------------------

def build_lantern_post(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_lantern_post")
    bm = bmesh.new()
    # 0 stone, 1 iron, 2 lantern_glass
    mat_list = [mats["stone"], mats["iron"], mats["lantern_glass"]]

    # Chamfered stone plinth base + forged tapered wrought-iron column
    bm_add_cylinder(bm, 0.30, 0.24, 0.44, segments=8, center=(0, 0, 0.22), mat_idx=0)
    bm_add_cylinder(bm, 0.12, 0.08, 0.45, segments=8, center=(0, 0, 0.65), mat_idx=1)
    bm_add_cylinder(bm, 0.075, 0.052, 2.38, segments=8, center=(0, 0, 2.04), mat_idx=1)
    # Decorative iron collar rings
    for rz in (0.90, 2.75, 3.22):
        bm_add_cylinder(bm, 0.095, 0.095, 0.06, segments=8, center=(0, 0, rz), mat_idx=1)
    # Scrolled iron hanger bracket arm pointing toward -Y
    bm_add_box(bm, (0.06, 0.74, 0.06), center=(0, -0.34, 3.22), mat_idx=1)
    bm_add_box(bm, (0.05, 0.46, 0.05), center=(0, -0.20, 2.98), rot_euler=(0.76, 0.0, 0.0), mat_idx=1)
    # Hexagonal wrought-iron lantern cage + warm amber glass core + spire finial
    bm_add_cylinder(bm, 0.14, 0.17, 0.30, segments=6, center=(0, -0.66, 2.95), mat_idx=2)
    bm_add_cylinder(bm, 0.22, 0.04, 0.18, segments=6, center=(0, -0.66, 3.19), mat_idx=1)
    bm_add_cylinder(bm, 0.17, 0.11, 0.08, segments=6, center=(0, -0.66, 2.77), mat_idx=1)
    # 6 thin vertical iron ribs framing the glass
    for i in range(6):
        ang = (i / 6.0) * math.tau
        bm_add_box(bm, (0.022, 0.022, 0.32), center=(math.cos(ang) * 0.16, -0.66 + math.sin(ang) * 0.16, 2.95), mat_idx=1)

    obj = make_mesh_object("lantern_post_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.9)
    apply_bevel_and_normals(obj, width=0.006, segments=1)

    bm_col = bmesh.new()
    bm_add_cylinder(bm_col, 0.24, 0.24, 3.3, segments=8, center=(0, 0, 1.65))
    make_mesh_object("lantern_post_proxy-colonly", bm_col, col)
    return col


# ---------------------------------------------------------------------------
# 10. Timber Fence Section
# ---------------------------------------------------------------------------

def build_timber_fence_section(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_timber_fence_section")
    bm = bmesh.new()
    mat_list = [mats["timber"]]

    for px in (-1.40, 0.0, 1.40):
        bm_add_box(bm, (0.15, 0.15, 1.18), center=(px, 0.0, 0.59), mat_idx=0)
        bm_add_cylinder(bm, 0.11, 0.02, 0.12, segments=4, center=(px, 0.0, 1.24), rot_euler=(0, 0, math.pi * 0.25), mat_idx=0)
    bm_add_box(bm, (3.0, 0.08, 0.12), center=(0.0, 0.0, 0.42), mat_idx=0)
    bm_add_box(bm, (3.0, 0.08, 0.12), center=(0.0, 0.0, 0.88), mat_idx=0)

    obj = make_mesh_object("timber_fence_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.7)
    apply_bevel_and_normals(obj, width=0.008, segments=2)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (3.0, 0.26, 1.20), center=(0.0, 0.0, 0.60))
    make_mesh_object("timber_fence_proxy-colonly", bm_col, col)
    return col


BUILDERS = {
    "village_tavern": build_village_tavern,
    "flemish_cottage_a": build_flemish_cottage_a,
    "flemish_cottage_b": build_flemish_cottage_b,
    "smithy_workshop": build_smithy_workshop,
    "stone_canal_bridge": build_stone_canal_bridge,
    "village_stone_well": build_village_stone_well,
    "market_stall": build_market_stall,
    "wooden_horse_cart": build_wooden_horse_cart,
    "lantern_post": build_lantern_post,
    "timber_fence_section": build_timber_fence_section,
}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--render-dir", default=".tmp/renders/arch_v3")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    parser.add_argument("--only", default="", help="Comma-separated builder names to run")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    clear_scene()
    # Reuse our freshly generated 1024px canonical textures if already on disk
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)

    qa_renders = {"village_tavern", "flemish_cottage_a", "village_stone_well"}
    only_set = {s.strip() for s in args.only.split(",") if s.strip()}

    for name, fn in BUILDERS.items():
        if only_set and name not in only_set:
            continue
        clear_scene()
        mats = _create_material_palette(tex_paths)
        col = fn(mats)
        ivy_names = {o.name for o in col.objects if "ivy" in o.name.lower()}
        bake_collection_vertex_ao(
            col,
            samples=18,
            max_dist=2.2,
            min_ao=0.38,
            ground_contact_height=0.55,
            ground_contact_strength=0.28,
            apply_mods=True,
            exclude_names=ivy_names,
        )
        if name in qa_renders:
            setup_temp_studio_and_render(col, render_dir, f"{name}_qa", views=["front", "iso_34"])
        metrics = export_collection_glb(col, os.path.join(out_dir, f"{name}.glb"))
        print(f"[EXPORTED] {metrics}")


if __name__ == "__main__":
    main()
