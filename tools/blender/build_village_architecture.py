"""Blender 4.5 procedural bmesh builder for the Medieval Flemish Village PoC architecture & large static structures.

Builds:
  1. flemish_cottage_a.glb
  2. flemish_cottage_b.glb
  3. village_tavern.glb ("De Gouden Gans")
  4. smithy_workshop.glb
  5. stone_canal_bridge.glb
  6. village_stone_well.glb
  7. market_stall.glb
  8. wooden_horse_cart.glb
  9. lantern_post.glb
 10. timber_fence_section.glb
 11. stylized_oak_tree.glb

Supports:
  --phase blockout   -> Phase 2 clay blockout renders for hero assets
  --phase final      -> Phase 3-6 full detail, bevel/weighted normals, PBR UVs, QA renders, -colonly & GLB export
"""

from __future__ import annotations

import argparse
import math
import os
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
    apply_clay_override,
    bm_add_box,
    bm_add_cylinder,
    bm_add_sphere,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    make_mesh_object,
    setup_temp_studio_and_render,
    uv_box_project,
)


def _create_material_palette(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "plaster": make_pbr_material("Mat_Flemish_Plaster", tex_paths["plaster_warm"], normal_strength=0.65),
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], normal_strength=0.95),
        "brick": make_pbr_material("Mat_Flemish_Brick", tex_paths["brick_flemish"], normal_strength=1.05),
        "slate": make_pbr_material("Mat_Slate_Roof", tex_paths["slate_roof"], normal_strength=0.95),
        "terra": make_pbr_material("Mat_Terracotta_Roof", tex_paths["terracotta_roof"], normal_strength=0.95),
        "cobble": make_pbr_material("Mat_Cobble_Stone", tex_paths["cobble_stone"], normal_strength=1.1),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex_paths["iron_dark"], metallic=0.82, roughness=0.42, normal_strength=0.8),
        "awning": make_pbr_material("Mat_Market_Awning", tex_paths["awning_striped"], normal_strength=0.55),
        "foliage": make_pbr_material("Mat_Oak_Foliage", tex_paths["foliage_oak"], normal_strength=0.75),
        "glass_glow": make_pbr_material(
            "Mat_Warm_Lantern_Glass",
            None,
            base_color=(1.0, 0.78, 0.38, 1.0),
            roughness=0.22,
            emission_color=(1.0, 0.70, 0.25, 1.0),
            emission_strength=3.2,
        ),
        "ember_glow": make_pbr_material(
            "Mat_Forge_Embers",
            None,
            base_color=(0.95, 0.30, 0.05, 1.0),
            roughness=0.45,
            emission_color=(1.0, 0.36, 0.06, 1.0),
            emission_strength=4.5,
        ),
        "water_bucket": make_pbr_material("Mat_Bucket_Rope", None, base_color=(0.56, 0.45, 0.28, 1.0), roughness=0.85),
    }


def _assign_mats(obj: bpy.types.Object, mat_list: list[bpy.types.Material]) -> None:
    # Deprecated no-op when materials are passed directly to make_mesh_object; preserve material_index!
    if len(obj.data.materials) == 0:
        for m in mat_list:
            obj.data.materials.append(m)


def _add_gable_prism(
    bm: bmesh.types.BMesh,
    width: float,
    depth: float,
    eave_z: float,
    peak_z: float,
    mat_idx_wall: int = 0,
    mat_idx_roof: int = 1,
    overhang_x: float = 0.28,
    overhang_y: float = 0.35,
    roof_thick: float = 0.18,
    center_xy: tuple[float, float] = (0.0, 0.0),
) -> None:
    """Create a solid triangular gable wall prism plus two overhanging pitched roof slabs."""
    cx, cy = center_xy
    hw = width * 0.5
    hd = depth * 0.5
    # Triangular gable prism
    v0 = bm.verts.new((cx - hw, cy - hd, eave_z))
    v1 = bm.verts.new((cx + hw, cy - hd, eave_z))
    v2 = bm.verts.new((cx, cy - hd, peak_z))
    v3 = bm.verts.new((cx - hw, cy + hd, eave_z))
    v4 = bm.verts.new((cx + hw, cy + hd, eave_z))
    v5 = bm.verts.new((cx, cy + hd, peak_z))
    faces = [
        bm.faces.new((v0, v2, v1)),
        bm.faces.new((v3, v4, v5)),
        bm.faces.new((v0, v1, v4, v3)),
        bm.faces.new((v0, v3, v5, v2)),
        bm.faces.new((v1, v2, v5, v4)),
    ]
    for f in faces:
        f.material_index = mat_idx_wall

    # Pitched roof slopes
    rise = peak_z - eave_z
    run = hw
    slope_len = math.hypot(run + overhang_x, rise * ((run + overhang_x) / max(run, 0.01)))
    slope_angle = math.atan2(rise, run)
    mid_z = (eave_z + peak_z) * 0.5 + 0.04
    offset_x = (hw + overhang_x) * 0.5 - overhang_x * 0.25
    # Left slope
    bm_add_box(
        bm,
        (slope_len, depth + overhang_y * 2.0, roof_thick),
        center=(cx - offset_x, cy, mid_z),
        rot_euler=(0.0, -slope_angle, 0.0),
        mat_idx=mat_idx_roof,
    )
    # Right slope
    bm_add_box(
        bm,
        (slope_len, depth + overhang_y * 2.0, roof_thick),
        center=(cx + offset_x, cy, mid_z),
        rot_euler=(0.0, slope_angle, 0.0),
        mat_idx=mat_idx_roof,
    )
    # Ridge beam
    bm_add_box(bm, (0.20, depth + overhang_y * 2.05, 0.22), center=(cx, cy, peak_z + 0.09), mat_idx=mat_idx_roof)


def _add_stepped_gable(
    bm: bmesh.types.BMesh,
    cx: float,
    y_pos: float,
    width: float,
    eave_z: float,
    peak_z: float,
    steps: int = 4,
    thick: float = 0.26,
    mat_idx: int = 0,
) -> None:
    """Add authentic Flemish stepped-brick gable parapet ('trapgevel') on front/back."""
    h = peak_z - eave_z
    step_h = h / steps
    for i in range(steps):
        frac = 1.0 - (i / float(steps))
        w = max(0.55, width * frac)
        z = eave_z + step_h * (i + 0.5)
        bm_add_box(bm, (w, thick, step_h + 0.10), center=(cx, y_pos, z), mat_idx=mat_idx)
    # Coping cap on top
    bm_add_box(bm, (0.68, thick + 0.08, 0.14), center=(cx, y_pos, peak_z + 0.06), mat_idx=mat_idx)


def _add_window_unit(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    rot_z: float,
    w: float,
    h: float,
    mat_timber: int,
    mat_glass: int,
    with_shutters: bool = True,
) -> None:
    """Create a framed multi-pane glowing cottage window with optional open timber shutters."""
    cx, cy, cz = center
    rot = Euler((0.0, 0.0, rot_z), "XYZ").to_matrix()

    def _p(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = rot @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Outer timber frame + sill
    bm_add_box(bm, (w + 0.14, 0.10, 0.09), center=_p(0, 0, -h * 0.5 - 0.03), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (w + 0.10, 0.08, 0.08), center=_p(0, 0, h * 0.5 + 0.02), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.08, 0.08, h + 0.04), center=_p(-w * 0.5 - 0.02, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.08, 0.08, h + 0.04), center=_p(w * 0.5 + 0.02, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    # Mullions
    bm_add_box(bm, (0.05, 0.06, h), center=_p(0, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (w, 0.06, 0.05), center=_p(0, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    # Emissive glass pane
    bm_add_box(bm, (w - 0.02, 0.03, h - 0.02), center=_p(0, 0.01, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_glass)
    if with_shutters:
        sw = w * 0.44
        bm_add_box(bm, (sw, 0.05, h), center=_p(-w * 0.5 - sw * 0.5 - 0.07, -0.02, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
        bm_add_box(bm, (sw, 0.05, h), center=_p(w * 0.5 + sw * 0.5 + 0.07, -0.02, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)


def _add_door_unit(bm: bmesh.types.BMesh, center: tuple[float, float, float], rot_z: float, w: float, h: float, mat_timber: int, mat_iron: int) -> None:
    cx, cy, cz = center
    rot = Euler((0.0, 0.0, rot_z), "XYZ").to_matrix()

    def _p(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = rot @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Heavy oak frame
    bm_add_box(bm, (0.14, 0.14, h + 0.06), center=_p(-w * 0.5 - 0.05, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (0.14, 0.14, h + 0.06), center=_p(w * 0.5 + 0.05, 0, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    bm_add_box(bm, (w + 0.24, 0.16, 0.14), center=_p(0, 0, h * 0.5 + 0.05), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    # Oak door slab
    bm_add_box(bm, (w, 0.07, h), center=_p(0, 0.03, 0), rot_euler=(0, 0, rot_z), mat_idx=mat_timber)
    # Iron hinges & ring handle
    bm_add_box(bm, (w * 0.45, 0.03, 0.06), center=_p(-w * 0.22, -0.015, h * 0.25), rot_euler=(0, 0, rot_z), mat_idx=mat_iron)
    bm_add_box(bm, (w * 0.45, 0.03, 0.06), center=_p(-w * 0.22, -0.015, -h * 0.25), rot_euler=(0, 0, rot_z), mat_idx=mat_iron)
    bm_add_box(bm, (0.08, 0.06, 0.10), center=_p(w * 0.30, -0.03, -0.08), rot_euler=(0, 0, rot_z), mat_idx=mat_iron)


def _add_half_timber_grid(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z0: float,
    z1: float,
    mat_timber: int,
    cx: float = 0.0,
    cy: float = 0.0,
    beam: float = 0.14,
) -> None:
    """Wrap a rectangular story with corner posts, sill/plate beams, and mid-studs."""
    h = z1 - z0
    zc = (z0 + z1) * 0.5
    hw, hd = w * 0.5, d * 0.5
    # Horizontal sill & top plates
    for zp in (z0 + beam * 0.5, z1 - beam * 0.5):
        bm_add_box(bm, (w + 0.06, beam, beam), center=(cx, cy - hd, zp), mat_idx=mat_timber)
        bm_add_box(bm, (w + 0.06, beam, beam), center=(cx, cy + hd, zp), mat_idx=mat_timber)
        bm_add_box(bm, (beam, d + 0.06, beam), center=(cx - hw, cy, zp), mat_idx=mat_timber)
        bm_add_box(bm, (beam, d + 0.06, beam), center=(cx + hw, cy, zp), mat_idx=mat_timber)
    # Corner posts
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm_add_box(bm, (beam * 1.15, beam * 1.15, h), center=(cx + sx * hw, cy + sy * hd, zc), mat_idx=mat_timber)
    # Intermediate vertical posts
    for px in (-w * 0.25, w * 0.25):
        bm_add_box(bm, (beam * 0.85, beam * 0.85, h), center=(cx + px, cy - hd, zc), mat_idx=mat_timber)
        bm_add_box(bm, (beam * 0.85, beam * 0.85, h), center=(cx + px, cy + hd, zc), mat_idx=mat_timber)
    bm_add_box(bm, (beam * 0.85, beam * 0.85, h), center=(cx - hw, cy, zc), mat_idx=mat_timber)
    bm_add_box(bm, (beam * 0.85, beam * 0.85, h), center=(cx + hw, cy, zc), mat_idx=mat_timber)


# ---------------------------------------------------------------------------
# 11 Asset Builders
# ---------------------------------------------------------------------------

def build_flemish_cottage_a(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_flemish_cottage_a")
    bm = bmesh.new()
    # Slot order: 0 plaster, 1 timber, 2 brick, 3 terra, 4 cobble, 5 iron, 6 glass
    mat_list = [mats["plaster"], mats["timber"], mats["brick"], mats["terra"], mats["cobble"], mats["iron"], mats["glass_glow"]]

    # Stone foundation plinth (0..0.55)
    bm_add_box(bm, (6.2, 5.2, 0.55), center=(0.0, 0.0, 0.275), mat_idx=4)
    # Stone doorstep
    bm_add_box(bm, (1.5, 0.65, 0.22), center=(0.0, -2.85, 0.11), mat_idx=4)
    # Ground floor plaster walls (0.55..3.05)
    bm_add_box(bm, (5.9, 4.9, 2.50), center=(0.0, 0.0, 1.80), mat_idx=0)
    # Jetty overhang upper story (3.05..5.10)
    bm_add_box(bm, (6.3, 5.3, 2.05), center=(0.0, 0.0, 4.075), mat_idx=0)

    if phase == "final":
        _add_half_timber_grid(bm, 5.95, 4.95, 0.55, 3.05, mat_timber=1)
        _add_half_timber_grid(bm, 6.35, 5.35, 3.05, 5.10, mat_timber=1)
        # Jetty oak corbels
        for kx in (-2.4, -0.8, 0.8, 2.4):
            bm_add_box(bm, (0.16, 0.34, 0.24), center=(kx, -2.62, 2.95), mat_idx=1)
            bm_add_box(bm, (0.16, 0.34, 0.24), center=(kx, 2.62, 2.95), mat_idx=1)
        # Gable + terracotta roof + stepped brick gable (flush outside roof ends)
        _add_gable_prism(bm, 6.3, 5.3, 5.10, 7.65, mat_idx_wall=2, mat_idx_roof=3, overhang_x=0.35, overhang_y=0.06)
        _add_stepped_gable(bm, 0.0, -2.76, 6.45, 5.10, 7.80, steps=4, thick=0.32, mat_idx=2)
        _add_stepped_gable(bm, 0.0, 2.76, 6.45, 5.10, 7.80, steps=4, thick=0.32, mat_idx=2)
        # Brick chimney
        bm_add_box(bm, (0.72, 0.72, 2.2), center=(1.8, 1.1, 7.2), mat_idx=2)
        bm_add_box(bm, (0.86, 0.86, 0.14), center=(1.8, 1.1, 8.32), mat_idx=4)
        # Door + Windows
        _add_door_unit(bm, (0.0, -2.48, 1.62), 0.0, 1.05, 2.05, mat_timber=1, mat_iron=5)
        _add_window_unit(bm, (-1.85, -2.48, 1.85), 0.0, 0.88, 0.95, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (1.85, -2.48, 1.85), 0.0, 0.88, 0.95, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (-1.45, -2.68, 4.10), 0.0, 0.85, 0.95, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (1.45, -2.68, 4.10), 0.0, 0.85, 0.95, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (0.0, 2.68, 4.10), math.pi, 0.85, 0.95, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (-3.18, 0.0, 4.10), math.pi * 0.5, 0.85, 0.90, mat_timber=1, mat_glass=6, with_shutters=False)
    else:
        _add_gable_prism(bm, 6.3, 5.3, 5.10, 7.65, mat_idx_wall=2, mat_idx_roof=3)

    obj = make_mesh_object("cottage_a_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.45)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.018, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (6.4, 5.4, 5.4), center=(0.0, 0.0, 2.7))
        make_mesh_object("cottage_a_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_flemish_cottage_b(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_flemish_cottage_b")
    bm = bmesh.new()
    # 0 brick, 1 timber, 2 slate, 3 plaster, 4 cobble, 5 iron, 6 glass
    mat_list = [mats["brick"], mats["timber"], mats["slate"], mats["plaster"], mats["cobble"], mats["iron"], mats["glass_glow"]]

    bm_add_box(bm, (6.8, 5.4, 0.55), center=(0.0, 0.0, 0.275), mat_idx=4)
    bm_add_box(bm, (1.6, 0.70, 0.22), center=(-1.1, -2.95, 0.11), mat_idx=4)
    bm_add_box(bm, (6.5, 5.1, 2.85), center=(0.0, 0.0, 1.975), mat_idx=0)
    bm_add_box(bm, (6.5, 5.1, 2.25), center=(0.0, 0.0, 4.525), mat_idx=3)

    if phase == "final":
        _add_half_timber_grid(bm, 6.55, 5.15, 3.40, 5.65, mat_timber=1)
        _add_gable_prism(bm, 6.55, 5.15, 5.65, 8.35, mat_idx_wall=0, mat_idx_roof=2, overhang_x=0.38, overhang_y=0.06)
        _add_stepped_gable(bm, 0.0, -2.68, 6.70, 5.65, 8.50, steps=5, thick=0.32, mat_idx=0)
        _add_stepped_gable(bm, 0.0, 2.68, 6.70, 5.65, 8.50, steps=5, thick=0.32, mat_idx=0)
        # Dormer on side
        bm_add_box(bm, (1.4, 1.3, 1.15), center=(-1.55, -1.65, 6.75), mat_idx=1)
        _add_gable_prism(bm, 1.5, 1.4, 7.30, 7.95, mat_idx_wall=0, mat_idx_roof=2, overhang_x=0.14, overhang_y=0.18, center_xy=(-1.55, -1.65))
        # Iron muurankers (Flemish wall anchors)
        for ax in (-2.2, 0.0, 2.2):
            bm_add_box(bm, (0.10, 0.06, 0.55), center=(ax, -2.58, 3.40), mat_idx=5)
            bm_add_box(bm, (0.36, 0.06, 0.08), center=(ax, -2.58, 3.40), mat_idx=5)
        # Chimney
        bm_add_box(bm, (0.78, 0.78, 2.3), center=(-2.0, 1.2, 7.75), mat_idx=0)
        bm_add_box(bm, (0.92, 0.92, 0.14), center=(-2.0, 1.2, 8.90), mat_idx=4)
        # Door + Windows
        _add_door_unit(bm, (-1.1, -2.58, 1.65), 0.0, 1.1, 2.1, mat_timber=1, mat_iron=5)
        _add_window_unit(bm, (1.45, -2.58, 1.90), 0.0, 1.05, 1.05, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (-1.45, -2.58, 4.55), 0.0, 0.95, 1.00, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (1.45, -2.58, 4.55), 0.0, 0.95, 1.00, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (3.28, 0.0, 1.90), -math.pi * 0.5, 0.95, 1.00, mat_timber=1, mat_glass=6)
    else:
        _add_gable_prism(bm, 6.55, 5.15, 5.65, 8.35, mat_idx_wall=0, mat_idx_roof=2)

    obj = make_mesh_object("cottage_b_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.45)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.018, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (6.6, 5.2, 5.7), center=(0.0, 0.0, 2.85))
        make_mesh_object("cottage_b_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_village_tavern(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    """Hero L-shaped 'De Gouden Gans' Tavern with covered porch, hanging sign, and twin chimneys."""
    col = get_or_create_collection("col_village_tavern")
    bm = bmesh.new()
    # 0 plaster, 1 timber, 2 brick, 3 slate, 4 cobble, 5 iron, 6 glass, 7 terra
    mat_list = [mats["plaster"], mats["timber"], mats["brick"], mats["slate"], mats["cobble"], mats["iron"], mats["glass_glow"], mats["terra"]]

    # Main hall wing (9.4 x 5.8)
    bm_add_box(bm, (9.6, 6.0, 0.60), center=(0.0, 0.4, 0.30), mat_idx=4)
    bm_add_box(bm, (9.2, 5.6, 2.80), center=(0.0, 0.4, 2.00), mat_idx=0)
    bm_add_box(bm, (9.6, 6.0, 2.35), center=(0.0, 0.4, 4.575), mat_idx=0)
    # Side tavern wing projecting forward (-Y) on left
    bm_add_box(bm, (4.0, 2.4, 0.60), center=(-2.6, -3.4, 0.30), mat_idx=4)
    bm_add_box(bm, (3.8, 2.2, 2.80), center=(-2.6, -3.4, 2.00), mat_idx=2)
    bm_add_box(bm, (4.1, 2.4, 2.35), center=(-2.6, -3.4, 4.575), mat_idx=0)
    # Covered porch deck on front-right
    bm_add_box(bm, (5.2, 2.2, 0.36), center=(2.0, -3.3, 0.18), mat_idx=4)

    if phase == "final":
        _add_half_timber_grid(bm, 9.25, 5.65, 0.60, 3.40, mat_timber=1, cy=0.4)
        _add_half_timber_grid(bm, 9.65, 6.05, 3.40, 5.75, mat_timber=1, cy=0.4)
        _add_half_timber_grid(bm, 4.12, 2.45, 3.40, 5.75, mat_timber=1, cx=-2.6, cy=-3.4)
        # Main roof (ridge along X -> rotate or swap dims via custom prism; here ridge along Y on wing, X on main)
        # Main roof along Y? Let's keep ridge along X by building roof along X:
        # Gable ends at X=-4.8 / +4.8, roof pitch along Y:
        hw, hd = 4.8, 3.0
        eave_z, peak_z = 5.75, 8.75
        cy_m = 0.4
        # Brick gable ends
        for sx in (-1, 1):
            vx = sx * hw
            v0 = bm.verts.new((vx, cy_m - hd, eave_z))
            v1 = bm.verts.new((vx, cy_m + hd, eave_z))
            v2 = bm.verts.new((vx, cy_m, peak_z))
            v3 = bm.verts.new((vx - sx * 0.25, cy_m - hd, eave_z))
            v4 = bm.verts.new((vx - sx * 0.25, cy_m + hd, eave_z))
            v5 = bm.verts.new((vx - sx * 0.25, cy_m, peak_z))
            for f in (bm.faces.new((v0, v2, v1)), bm.faces.new((v3, v4, v5)), bm.faces.new((v0, v1, v4, v3)), bm.faces.new((v0, v3, v5, v2)), bm.faces.new((v1, v2, v5, v4))):
                f.material_index = 2
        slope_ang = math.atan2(peak_z - eave_z, hd)
        slope_len = math.hypot(hd + 0.42, peak_z - eave_z) + 0.35
        bm_add_box(bm, (10.3, slope_len, 0.20), center=(0.0, cy_m - 1.65, 7.28), rot_euler=(slope_ang, 0.0, 0.0), mat_idx=3)
        bm_add_box(bm, (10.3, slope_len, 0.20), center=(0.0, cy_m + 1.65, 7.28), rot_euler=(-slope_ang, 0.0, 0.0), mat_idx=3)
        bm_add_box(bm, (10.35, 0.22, 0.24), center=(0.0, cy_m, peak_z + 0.10), mat_idx=3)

        # Front projecting wing gable (ridge along Y)
        _add_gable_prism(bm, 4.1, 3.4, 5.75, 8.20, mat_idx_wall=2, mat_idx_roof=7, overhang_x=0.35, overhang_y=0.06, center_xy=(-2.6, -2.9))
        _add_stepped_gable(bm, -2.6, -4.68, 4.25, 5.75, 8.32, steps=4, thick=0.30, mat_idx=2)

        # Porch posts & lean-to roof
        for px in (0.1, 2.0, 4.2):
            bm_add_box(bm, (0.20, 0.20, 2.75), center=(px, -4.25, 1.72), mat_idx=1)
        bm_add_box(bm, (5.3, 2.5, 0.16), center=(2.0, -3.35, 3.20), rot_euler=(0.24, 0.0, 0.0), mat_idx=7)

        # Twin chimneys
        bm_add_box(bm, (0.85, 0.85, 2.4), center=(3.1, 1.4, 8.2), mat_idx=2)
        bm_add_box(bm, (0.85, 0.85, 2.2), center=(-3.2, 1.5, 8.1), mat_idx=2)

        # Hanging Tavern Sign ("De Gouden Gans") on wrought iron bracket
        bm_add_box(bm, (0.10, 1.35, 0.10), center=(-0.2, -5.1, 3.35), mat_idx=5)
        bm_add_box(bm, (0.08, 0.95, 0.65), center=(-0.2, -5.45, 2.85), mat_idx=1)
        bm_add_box(bm, (0.12, 0.65, 0.40), center=(-0.2, -5.45, 2.85), mat_idx=6)

        # Doors & Warm Windows
        _add_door_unit(bm, (1.7, -2.42, 1.65), 0.0, 1.25, 2.20, mat_timber=1, mat_iron=5)
        _add_window_unit(bm, (-2.6, -4.52, 1.95), 0.0, 1.25, 1.10, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (-2.6, -4.62, 4.55), 0.0, 1.05, 1.05, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (3.3, -2.42, 1.95), 0.0, 1.15, 1.05, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (1.4, -2.62, 4.55), 0.0, 1.05, 1.05, mat_timber=1, mat_glass=6)
        _add_window_unit(bm, (3.4, -2.62, 4.55), 0.0, 1.05, 1.05, mat_timber=1, mat_glass=6)
    else:
        _add_gable_prism(bm, 4.1, 3.4, 5.75, 8.20, mat_idx_wall=2, mat_idx_roof=7, center_xy=(-2.6, -2.9))
        bm_add_box(bm, (9.8, 6.2, 2.6), center=(0.0, 0.4, 6.9), mat_idx=3)

    obj = make_mesh_object("village_tavern_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.42)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.018, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (9.6, 6.0, 5.8), center=(0.0, 0.4, 2.9))
        bm_add_box(bm_col, (4.1, 2.5, 5.8), center=(-2.6, -3.4, 2.9))
        make_mesh_object("village_tavern_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_smithy_workshop(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_smithy_workshop")
    bm = bmesh.new()
    # 0 cobble/stone, 1 timber, 2 brick, 3 slate, 4 iron, 5 embers
    mat_list = [mats["cobble"], mats["timber"], mats["brick"], mats["slate"], mats["iron"], mats["ember_glow"]]

    # Paved stone pad
    bm_add_box(bm, (6.8, 5.2, 0.24), center=(0.0, 0.0, 0.12), mat_idx=0)
    # Back & left masonry walls (open front & right for playable smithy feel)
    bm_add_box(bm, (6.4, 0.55, 2.90), center=(0.0, 2.15, 1.65), mat_idx=0)
    bm_add_box(bm, (0.55, 4.6, 2.90), center=(-2.95, 0.0, 1.65), mat_idx=2)
    # 4 heavy oak posts
    for px, py in ((2.95, -2.1), (-2.95, -2.1), (2.95, 2.1), (-2.95, 2.1)):
        bm_add_box(bm, (0.28, 0.28, 2.95), center=(px, py, 1.68), mat_idx=1)
    # Roof beams + single-pitch slate roof
    bm_add_box(bm, (6.5, 0.24, 0.24), center=(0.0, -2.1, 3.12), mat_idx=1)
    bm_add_box(bm, (7.0, 5.4, 0.22), center=(0.0, 0.0, 3.65), rot_euler=(0.24, 0.0, 0.0), mat_idx=3)
    # Stone forge hearth + chimney
    bm_add_box(bm, (2.1, 1.7, 1.15), center=(-1.5, 1.1, 0.78), mat_idx=0)
    bm_add_box(bm, (1.3, 1.1, 0.18), center=(-1.5, 1.0, 1.38), mat_idx=5)  # Glowing embers
    bm_add_box(bm, (1.5, 1.3, 1.6), center=(-1.5, 1.3, 2.4), mat_idx=2)
    bm_add_box(bm, (1.1, 1.1, 2.4), center=(-1.5, 1.3, 4.4), mat_idx=2)
    # Oak stump + Iron Anvil
    bm_add_cylinder(bm, 0.34, 0.30, 0.72, segments=10, center=(0.9, -0.3, 0.56), mat_idx=1)
    bm_add_box(bm, (0.46, 0.26, 0.22), center=(0.9, -0.3, 1.03), mat_idx=4)
    bm_add_box(bm, (0.68, 0.22, 0.16), center=(0.9, -0.3, 1.20), mat_idx=4)
    bm_add_cylinder(bm, 0.09, 0.02, 0.28, segments=8, center=(1.34, -0.3, 1.20), rot_euler=(0, math.pi * 0.5, 0), mat_idx=4)
    # Workbench
    bm_add_box(bm, (2.2, 0.8, 0.14), center=(1.5, 1.4, 1.05), mat_idx=1)
    for lx in (0.6, 2.4):
        bm_add_box(bm, (0.12, 0.68, 0.85), center=(lx, 1.4, 0.62), mat_idx=1)

    obj = make_mesh_object("smithy_workshop_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.45)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.015, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (6.5, 0.65, 3.1), center=(0.0, 2.15, 1.65))
        bm_add_box(bm_col, (0.65, 4.7, 3.1), center=(-2.95, 0.0, 1.65))
        bm_add_box(bm_col, (2.2, 1.8, 2.5), center=(-1.5, 1.1, 1.25))
        bm_add_box(bm_col, (0.8, 0.8, 1.4), center=(0.9, -0.3, 0.7))
        bm_add_box(bm_col, (2.2, 0.9, 1.1), center=(1.5, 1.4, 0.55))
        make_mesh_object("smithy_workshop_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_stone_canal_bridge(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    """Walkable arched Flemish stone bridge spanning X (-3.6..+3.6), width Y (-2.1..+2.1)."""
    col = get_or_create_collection("col_stone_canal_bridge")
    bm = bmesh.new()
    # 0 cobble/stone, 1 brick, 2 timber
    mat_list = [mats["cobble"], mats["brick"], mats["timber"]]

    segs = 10
    span = 7.2
    deck_w = 4.2
    # Build arched deck from 10 smooth segments with buttresses extending below ground (-1.4m)
    for i in range(segs):
        t0 = (i / float(segs)) * 2.0 - 1.0
        t1 = ((i + 1) / float(segs)) * 2.0 - 1.0
        tm = 0.5 * (t0 + t1)
        x0, x1 = t0 * span * 0.5, t1 * span * 0.5
        xm = 0.5 * (x0 + x1)
        seg_len = (x1 - x0) + 0.04
        z_arch = 0.78 * (1.0 - tm * tm)
        slope = math.atan2(-1.56 * tm / (span * 0.5), 1.0)
        bm_add_box(bm, (seg_len, deck_w, 0.42), center=(xm, 0.0, z_arch - 0.16), rot_euler=(0.0, -slope, 0.0), mat_idx=0)
        # Parapet walls
        for py in (-deck_w * 0.5 + 0.20, deck_w * 0.5 - 0.20):
            bm_add_box(bm, (seg_len, 0.36, 0.88), center=(xm, py, z_arch + 0.42), rot_euler=(0.0, -slope, 0.0), mat_idx=1)
            bm_add_box(bm, (seg_len + 0.03, 0.44, 0.12), center=(xm, py, z_arch + 0.88), rot_euler=(0.0, -slope, 0.0), mat_idx=0)
    # Stone abutments dipping into canal bed
    bm_add_box(bm, (1.4, deck_w + 0.2, 1.8), center=(-span * 0.5 + 0.5, 0.0, -0.75), mat_idx=0)
    bm_add_box(bm, (1.4, deck_w + 0.2, 1.8), center=(span * 0.5 - 0.5, 0.0, -0.75), mat_idx=0)
    # Corner stone bollards
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm_add_box(bm, (0.50, 0.50, 1.25), center=(sx * (span * 0.5 - 0.15), sy * (deck_w * 0.5 - 0.20), 0.62), mat_idx=0)

    obj = make_mesh_object("stone_canal_bridge_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.5)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.016, segments=2)
        # Walkable ramp + parapet -colonly proxy
        bm_col = bmesh.new()
        for i in range(6):
            t0 = (i / 6.0) * 2.0 - 1.0
            t1 = ((i + 1) / 6.0) * 2.0 - 1.0
            tm = 0.5 * (t0 + t1)
            xm = tm * span * 0.5
            seg_len = (span / 6.0) + 0.08
            z_arch = 0.78 * (1.0 - tm * tm)
            slope = math.atan2(-1.56 * tm / (span * 0.5), 1.0)
            bm_add_box(bm_col, (seg_len, deck_w, 0.45), center=(xm, 0.0, z_arch - 0.18), rot_euler=(0.0, -slope, 0.0))
        for py in (-deck_w * 0.5 + 0.20, deck_w * 0.5 - 0.20):
            bm_add_box(bm_col, (span, 0.40, 1.2), center=(0.0, py, 0.85))
        make_mesh_object("stone_canal_bridge_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_village_stone_well(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_village_stone_well")
    bm = bmesh.new()
    # 0 cobble, 1 timber, 2 slate, 3 iron, 4 rope/bucket
    mat_list = [mats["cobble"], mats["timber"], mats["slate"], mats["iron"], mats["water_bucket"]]

    # Stepped circular flagstone apron + octagonal stone rim
    bm_add_cylinder(bm, 1.45, 1.38, 0.16, segments=12, center=(0, 0, 0.08), mat_idx=0)
    bm_add_cylinder(bm, 0.92, 0.88, 0.86, segments=8, center=(0, 0, 0.56), mat_idx=0)
    bm_add_cylinder(bm, 0.98, 0.98, 0.14, segments=8, center=(0, 0, 1.04), mat_idx=0)
    # Dark interior water disk
    bm_add_cylinder(bm, 0.68, 0.68, 0.05, segments=8, center=(0, 0, 0.72), mat_idx=2)
    # Two oak canopy posts + crossbeam + windlass
    for sx in (-0.82, 0.82):
        bm_add_box(bm, (0.16, 0.16, 1.75), center=(sx, 0.0, 1.85), mat_idx=1)
    bm_add_cylinder(bm, 0.09, 0.09, 1.75, segments=10, center=(0, 0, 1.78), rot_euler=(0, math.pi * 0.5, 0), mat_idx=1)
    bm_add_box(bm, (0.08, 0.28, 0.08), center=(1.02, 0.0, 1.88), mat_idx=3)
    # Hanging rope + wooden bucket
    bm_add_cylinder(bm, 0.022, 0.022, 0.65, segments=6, center=(0, 0, 1.42), mat_idx=4)
    bm_add_cylinder(bm, 0.15, 0.19, 0.30, segments=10, center=(0, 0, 1.15), mat_idx=1)
    # Pitched slate roof canopy
    _add_gable_prism(bm, 2.25, 1.85, 2.55, 3.30, mat_idx_wall=1, mat_idx_roof=2, overhang_x=0.22, overhang_y=0.22)

    obj = make_mesh_object("village_stone_well_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.6)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.012, segments=2)
        bm_col = bmesh.new()
        bm_add_cylinder(bm_col, 1.02, 1.02, 2.8, segments=8, center=(0, 0, 1.4))
        make_mesh_object("village_stone_well_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_market_stall(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_market_stall")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["awning"], mats["iron"]]

    # Counter + apron
    bm_add_box(bm, (3.1, 1.05, 0.92), center=(0.0, 0.0, 0.46), mat_idx=0)
    bm_add_box(bm, (3.25, 1.20, 0.10), center=(0.0, 0.0, 0.95), mat_idx=0)
    # 4 corner posts (taller at back +Y)
    for sx in (-1.48, 1.48):
        bm_add_box(bm, (0.13, 0.13, 2.25), center=(sx, -0.52, 1.125), mat_idx=0)
        bm_add_box(bm, (0.13, 0.13, 2.75), center=(sx, 0.52, 1.375), mat_idx=0)
    # Striped canvas canopy sloped forward
    bm_add_box(bm, (3.45, 1.95, 0.08), center=(0.0, -0.05, 2.50), rot_euler=(-0.26, 0.0, 0.0), mat_idx=1)
    # Display goods trays
    bm_add_box(bm, (0.75, 0.55, 0.22), center=(-0.85, -0.08, 1.10), mat_idx=0)
    bm_add_box(bm, (0.75, 0.55, 0.22), center=(0.85, -0.08, 1.10), mat_idx=0)

    obj = make_mesh_object("market_stall_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.55)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.010, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (3.25, 1.25, 2.6), center=(0.0, 0.0, 1.3))
        make_mesh_object("market_stall_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_wooden_horse_cart(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_wooden_horse_cart")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"], mats["awning"]]

    # Axle + two spoked wheels
    bm_add_cylinder(bm, 0.07, 0.07, 1.85, segments=8, center=(0, 0.1, 0.55), rot_euler=(0, math.pi * 0.5, 0), mat_idx=0)
    for wx in (-0.86, 0.86):
        bm_add_cylinder(bm, 0.55, 0.55, 0.11, segments=16, center=(wx, 0.1, 0.55), rot_euler=(0, math.pi * 0.5, 0), mat_idx=1)
        bm_add_cylinder(bm, 0.48, 0.48, 0.12, segments=16, center=(wx, 0.1, 0.55), rot_euler=(0, math.pi * 0.5, 0), mat_idx=0)
        bm_add_cylinder(bm, 0.13, 0.13, 0.18, segments=10, center=(wx, 0.1, 0.55), rot_euler=(0, math.pi * 0.5, 0), mat_idx=1)
    # Slatted cart bed + side rails
    bm_add_box(bm, (1.38, 2.30, 0.14), center=(0, 0.15, 0.68), mat_idx=0)
    bm_add_box(bm, (0.10, 2.30, 0.58), center=(-0.66, 0.15, 1.02), mat_idx=0)
    bm_add_box(bm, (0.10, 2.30, 0.58), center=(0.66, 0.15, 1.02), mat_idx=0)
    bm_add_box(bm, (1.38, 0.10, 0.58), center=(0.0, 1.25, 1.02), mat_idx=0)
    # Canvas cover hoops
    bm_add_cylinder(bm, 0.68, 0.68, 1.9, segments=10, center=(0, 0.25, 1.38), rot_euler=(math.pi * 0.5, 0, 0), mat_idx=2)
    # Front shafts resting on ground
    for sx in (-0.42, 0.42):
        bm_add_box(bm, (0.09, 1.35, 0.09), center=(sx, -1.48, 0.34), rot_euler=(0.35, 0, 0), mat_idx=0)

    obj = make_mesh_object("wooden_horse_cart_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.6)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.010, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (1.85, 3.1, 1.7), center=(0, -0.1, 0.85))
        make_mesh_object("wooden_horse_cart_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_lantern_post(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_lantern_post")
    bm = bmesh.new()
    mat_list = [mats["cobble"], mats["timber"], mats["iron"], mats["glass_glow"]]

    bm_add_box(bm, (0.48, 0.48, 0.40), center=(0, 0, 0.20), mat_idx=0)
    bm_add_box(bm, (0.18, 0.18, 3.05), center=(0, 0, 1.90), mat_idx=1)
    # Iron bracket arm pointing toward -Y
    bm_add_box(bm, (0.08, 0.78, 0.08), center=(0, -0.36, 3.22), mat_idx=2)
    bm_add_box(bm, (0.07, 0.42, 0.07), center=(0, -0.20, 2.98), rot_euler=(0.75, 0, 0), mat_idx=2)
    # Lantern housing
    bm_add_cylinder(bm, 0.16, 0.12, 0.28, segments=6, center=(0, -0.66, 2.95), mat_idx=3)
    bm_add_cylinder(bm, 0.22, 0.05, 0.14, segments=6, center=(0, -0.66, 3.16), mat_idx=2)
    bm_add_cylinder(bm, 0.18, 0.18, 0.06, segments=6, center=(0, -0.66, 2.78), mat_idx=2)

    obj = make_mesh_object("lantern_post_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.8)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.008, segments=2)
        bm_col = bmesh.new()
        bm_add_cylinder(bm_col, 0.26, 0.26, 3.3, segments=8, center=(0, 0, 1.65))
        make_mesh_object("lantern_post_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_timber_fence_section(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_timber_fence_section")
    bm = bmesh.new()
    mat_list = [mats["timber"]]

    for px in (-1.40, 0.0, 1.40):
        bm_add_box(bm, (0.14, 0.14, 1.15), center=(px, 0.0, 0.575), mat_idx=0)
    bm_add_box(bm, (3.0, 0.07, 0.11), center=(0.0, 0.0, 0.42), mat_idx=0)
    bm_add_box(bm, (3.0, 0.07, 0.11), center=(0.0, 0.0, 0.88), mat_idx=0)

    obj = make_mesh_object("timber_fence_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.7)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.008, segments=2)
        bm_col = bmesh.new()
        bm_add_box(bm_col, (3.0, 0.26, 1.20), center=(0.0, 0.0, 0.60))
        make_mesh_object("timber_fence_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


def build_stylized_oak_tree(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_stylized_oak_tree")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["foliage"]]

    # Flared trunk + primary limbs
    bm_add_cylinder(bm, 0.62, 0.34, 2.2, segments=10, center=(0, 0, 1.10), mat_idx=0)
    bm_add_cylinder(bm, 0.34, 0.22, 1.8, segments=8, center=(0.08, -0.05, 2.85), rot_euler=(0.12, 0.15, 0), mat_idx=0)
    bm_add_cylinder(bm, 0.20, 0.10, 1.6, segments=7, center=(-0.75, 0.35, 3.65), rot_euler=(-0.35, -0.58, 0), mat_idx=0)
    bm_add_cylinder(bm, 0.20, 0.10, 1.6, segments=7, center=(0.82, -0.35, 3.70), rot_euler=(0.35, 0.55, 0), mat_idx=0)
    # Multi-cluster stylized canopy
    clusters = [
        ((0.0, 0.0, 5.15), 1.85, (1.15, 1.10, 0.85)),
        ((-1.25, 0.45, 4.45), 1.35, (1.10, 1.05, 0.85)),
        ((1.35, -0.45, 4.50), 1.30, (1.10, 1.05, 0.85)),
        ((0.25, 1.15, 4.65), 1.25, (1.05, 1.10, 0.85)),
        ((-0.35, -1.10, 4.55), 1.25, (1.05, 1.10, 0.85)),
        ((0.0, 0.0, 6.35), 1.25, (1.05, 1.05, 0.85)),
    ]
    for pos, rad, sc in clusters:
        bm_add_sphere(bm, rad, center=pos, scale=sc, subdivisions=2, mat_idx=1)

    obj = make_mesh_object("stylized_oak_tree_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.45)
    if phase == "final":
        apply_bevel_and_normals(obj, width=0.0, segments=1)
        bm_col = bmesh.new()
        bm_add_cylinder(bm_col, 0.55, 0.40, 3.2, segments=8, center=(0, 0, 1.6))
        make_mesh_object("stylized_oak_tree_proxy-colonly", bm_col, col)
    else:
        apply_clay_override(col)
    return col


BUILDERS = {
    "flemish_cottage_a": build_flemish_cottage_a,
    "flemish_cottage_b": build_flemish_cottage_b,
    "village_tavern": build_village_tavern,
    "smithy_workshop": build_smithy_workshop,
    "stone_canal_bridge": build_stone_canal_bridge,
    "village_stone_well": build_village_stone_well,
    "market_stall": build_market_stall,
    "wooden_horse_cart": build_wooden_horse_cart,
    "lantern_post": build_lantern_post,
    "timber_fence_section": build_timber_fence_section,
    "stylized_oak_tree": build_stylized_oak_tree,
}

BLOCKOUT_HEROES = ["village_tavern", "flemish_cottage_a", "stone_canal_bridge", "village_stone_well"]


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=["blockout", "final"], default="final")
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--render-dir", default=".tmp/renders")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir)

    targets = BLOCKOUT_HEROES if args.phase == "blockout" else list(BUILDERS.keys())
    qa_renders = {"village_tavern", "flemish_cottage_a", "flemish_cottage_b", "smithy_workshop", "stone_canal_bridge", "village_stone_well", "stylized_oak_tree"}

    for name in targets:
        clear_scene()
        mats = _create_material_palette(tex_paths)
        col = BUILDERS[name](mats, args.phase)
        if args.phase == "blockout":
            setup_temp_studio_and_render(col, render_dir, f"{name}_blockout", views=["front", "iso_34"])
            print(f"[BLOCKOUT] Rendered {name}")
        else:
            if name in qa_renders:
                setup_temp_studio_and_render(col, render_dir, f"{name}_qa", views=["front", "iso_34", "back_top"])
            metrics = export_collection_glb(col, os.path.join(out_dir, f"{name}.glb"))
            print(f"[EXPORTED] {metrics}")


if __name__ == "__main__":
    main()
