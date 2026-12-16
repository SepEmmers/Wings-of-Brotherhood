"""Blender 4.5 procedural bmesh builder for dynamic physics props and articulated 3D characters/dragon.

Builds:
 12. physics_crate.glb
 13. physics_barrel.glb
 14. powder_keg.glb
 15. char_boy_3d.glb         (pivots: Torso, Head, Cloak, ArmL, ArmR, LegL, LegR)
 16. char_villager_3d.glb    (pivots: Torso, Head, ArmL, ArmR, LegL, LegR)
 17. char_watchman_3d.glb    (pivots: Torso, Head, ArmL, ArmR, LegL, LegR)
 18. dragon_golden_3d.glb    (canonical obsidian-black + luminous royal-gold filigree;
                              pivots: Body, NeckHead, WingL, WingR, Tail1, Tail2, LegFL, LegFR, LegBL, LegBR)
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import bmesh
import bpy
from mathutils import Euler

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
    link_to_collection,
    make_mesh_object,
    setup_temp_studio_and_render,
    uv_box_project,
)


def _create_prop_char_materials(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], normal_strength=0.95),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex_paths["iron_dark"], metallic=0.84, roughness=0.38, normal_strength=0.8),
        "keg_red": make_pbr_material("Mat_PowderKeg_Red", None, base_color=(0.56, 0.11, 0.10, 1.0), roughness=0.65),
        "fuse": make_pbr_material("Mat_Hemp_Fuse", None, base_color=(0.74, 0.62, 0.42, 1.0), roughness=0.92),
        # Character palette
        "skin": make_pbr_material("Mat_Char_Skin", None, base_color=(0.86, 0.68, 0.56, 1.0), roughness=0.72),
        "hair_brown": make_pbr_material("Mat_Char_Hair", None, base_color=(0.24, 0.15, 0.09, 1.0), roughness=0.78),
        "tunic_indigo": make_pbr_material("Mat_Boy_Tunic", None, base_color=(0.15, 0.22, 0.38, 1.0), roughness=0.82),
        "cloak_slate": make_pbr_material("Mat_Boy_Cloak", None, base_color=(0.16, 0.17, 0.20, 1.0), roughness=0.88),
        "leather": make_pbr_material("Mat_Char_Leather", None, base_color=(0.27, 0.16, 0.10, 1.0), roughness=0.68),
        "villager_tunic": make_pbr_material("Mat_Villager_Tunic", None, base_color=(0.44, 0.36, 0.26, 1.0), roughness=0.85),
        "apron_linen": make_pbr_material("Mat_Villager_Apron", None, base_color=(0.78, 0.73, 0.62, 1.0), roughness=0.90),
        "watch_tabard": make_pbr_material("Mat_Watch_Tabard", None, base_color=(0.52, 0.13, 0.13, 1.0), roughness=0.78),
        "steel": make_pbr_material("Mat_Steel_Armor", None, base_color=(0.64, 0.67, 0.72, 1.0), metallic=0.88, roughness=0.30),
        # Canonical Golden Dragon: Obsidian-black scale coat + luminous royal-gold filigree & ember throat
        "dragon_obsidian": make_pbr_material("Mat_Dragon_Obsidian", tex_paths["dragon_obsidian"], metallic=0.18, roughness=0.40, normal_strength=1.0),
        "dragon_gold": make_pbr_material(
            "Mat_Dragon_RoyalGold",
            None,
            base_color=(0.95, 0.73, 0.20, 1.0),
            metallic=0.78,
            roughness=0.28,
            emission_color=(1.0, 0.68, 0.15, 1.0),
            emission_strength=1.35,
        ),
        "dragon_ember": make_pbr_material(
            "Mat_Dragon_EmberEye",
            None,
            base_color=(1.0, 0.62, 0.12, 1.0),
            roughness=0.20,
            emission_color=(1.0, 0.56, 0.10, 1.0),
            emission_strength=3.5,
        ),
        "dragon_wing_mem": make_pbr_material("Mat_Dragon_WingMembrane", None, base_color=(0.06, 0.05, 0.08, 1.0), metallic=0.10, roughness=0.52),
    }


def _assign_mats(obj: bpy.types.Object, mat_list: list[bpy.types.Material]) -> None:
    obj.data.materials.clear()
    for m in mat_list:
        obj.data.materials.append(m)


def _new_part_obj(
    name: str,
    bm: bmesh.types.BMesh,
    col: bpy.types.Collection,
    mat_list: list[bpy.types.Material],
    location: tuple[float, float, float] = (0.0, 0.0, 0.0),
    parent: bpy.types.Object | None = None,
    bevel_w: float = 0.006,
    phase: str = "final",
) -> bpy.types.Object:
    obj = make_mesh_object(name, bm, col, mat=mat_list)
    obj.location = location
    if parent is not None:
        obj.parent = parent
    uv_box_project(obj, 1.1)
    if phase == "final":
        apply_bevel_and_normals(obj, width=bevel_w, segments=2)
    return obj


# ---------------------------------------------------------------------------
# Dynamic Physics Props (12-14)
# ---------------------------------------------------------------------------

def build_physics_crate(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_physics_crate")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"]]

    s = 0.74
    hs = s * 0.5
    bm_add_box(bm, (s - 0.06, s - 0.06, s - 0.06), center=(0, 0, hs), mat_idx=0)
    # Edge frame rails
    for z in (0.06, s - 0.06):
        bm_add_box(bm, (s, 0.08, 0.08), center=(0, -hs + 0.04, z), mat_idx=0)
        bm_add_box(bm, (s, 0.08, 0.08), center=(0, hs - 0.04, z), mat_idx=0)
        bm_add_box(bm, (0.08, s, 0.08), center=(-hs + 0.04, 0, z), mat_idx=0)
        bm_add_box(bm, (0.08, s, 0.08), center=(hs - 0.04, 0, z), mat_idx=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm_add_box(bm, (0.09, 0.09, s), center=(sx * (hs - 0.045), sy * (hs - 0.045), hs), mat_idx=0)
            # Corner iron straps
            bm_add_box(bm, (0.11, 0.11, 0.09), center=(sx * (hs - 0.045), sy * (hs - 0.045), 0.045), mat_idx=1)
            bm_add_box(bm, (0.11, 0.11, 0.09), center=(sx * (hs - 0.045), sy * (hs - 0.045), s - 0.045), mat_idx=1)
    # Diagonal braces
    bm_add_box(bm, (0.64, 0.05, 0.08), center=(0, -hs + 0.02, hs), rot_euler=(0, 0.76, 0), mat_idx=0)
    bm_add_box(bm, (0.64, 0.05, 0.08), center=(0, hs - 0.02, hs), rot_euler=(0, -0.76, 0), mat_idx=0)

    obj = _new_part_obj("physics_crate_body", bm, col, mat_list, bevel_w=0.005, phase=phase)
    if phase == "blockout":
        apply_clay_override(col)
    return col


def build_physics_barrel(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_physics_barrel")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"]]

    # Bulging staved oak barrel in 4 stacked rings + 4 iron hoops
    rings = [(0.26, 0.30, 0.21, 0.105), (0.30, 0.32, 0.23, 0.325), (0.32, 0.30, 0.23, 0.555), (0.30, 0.26, 0.21, 0.775)]
    for r1, r2, h, zc in rings:
        bm_add_cylinder(bm, r1, r2, h, segments=14, center=(0, 0, zc), mat_idx=0)
    for hz, hr in ((0.09, 0.285), (0.29, 0.320), (0.59, 0.320), (0.79, 0.285)):
        bm_add_cylinder(bm, hr, hr, 0.045, segments=14, center=(0, 0, hz), mat_idx=1)

    obj = _new_part_obj("physics_barrel_body", bm, col, mat_list, bevel_w=0.004, phase=phase)
    if phase == "blockout":
        apply_clay_override(col)
    return col


def build_powder_keg(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    col = get_or_create_collection("col_powder_keg")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"], mats["keg_red"], mats["fuse"]]

    rings = [(0.22, 0.26, 0.18, 0.09), (0.26, 0.28, 0.20, 0.28), (0.28, 0.26, 0.20, 0.48), (0.26, 0.22, 0.18, 0.67)]
    for r1, r2, h, zc in rings:
        bm_add_cylinder(bm, r1, r2, h, segments=14, center=(0, 0, zc), mat_idx=2)
    for hz, hr in ((0.08, 0.245), (0.26, 0.280), (0.50, 0.280), (0.68, 0.245)):
        bm_add_cylinder(bm, hr, hr, 0.042, segments=14, center=(0, 0, hz), mat_idx=1)
    # Top oak bung + hemp fuse
    bm_add_cylinder(bm, 0.20, 0.20, 0.04, segments=14, center=(0, 0, 0.76), mat_idx=0)
    bm_add_cylinder(bm, 0.018, 0.014, 0.16, segments=6, center=(0.03, -0.02, 0.84), rot_euler=(0.3, 0.2, 0), mat_idx=3)

    obj = _new_part_obj("powder_keg_body", bm, col, mat_list, bevel_w=0.004, phase=phase)
    if phase == "blockout":
        apply_clay_override(col)
    return col


# ---------------------------------------------------------------------------
# Articulated Stylized Characters (15-17)
# ---------------------------------------------------------------------------

def _build_humanoid_rig(
    col_name: str,
    mats: dict[str, bpy.types.Material],
    role: str,
    phase: str,
) -> bpy.types.Collection:
    """Create a stylized articulated humanoid with named pivot nodes (Root -> Torso -> Head/Arms/Cloak, LegL/LegR)."""
    col = get_or_create_collection(col_name)
    root = bpy.data.objects.new(f"{role}_RigRoot", None)
    link_to_collection(root, col)

    tunic_mat = mats["tunic_indigo"] if role == "boy" else (mats["watch_tabard"] if role == "watchman" else mats["villager_tunic"])
    # 0 tunic, 1 leather, 2 skin, 3 hair, 4 steel, 5 cloak/apron
    extra_mat = mats["cloak_slate"] if role == "boy" else (mats["steel"] if role == "watchman" else mats["apron_linen"])
    mat_list = [tunic_mat, mats["leather"], mats["skin"], mats["hair_brown"], mats["steel"], extra_mat]

    # Torso pivot at hip height z = 0.86
    bm_t = bmesh.new()
    bm_add_box(bm_t, (0.42, 0.26, 0.56), center=(0, 0, 0.28), mat_idx=0)
    bm_add_box(bm_t, (0.44, 0.28, 0.12), center=(0, 0, 0.08), mat_idx=1)  # Belt
    if role == "boy":
        bm_add_box(bm_t, (0.44, 0.28, 0.34), center=(0, 0, 0.36), mat_idx=1)  # Jerkin
        bm_add_box(bm_t, (0.16, 0.18, 0.22), center=(0.24, 0.04, 0.12), mat_idx=1)  # Satchel
    elif role == "villager":
        bm_add_box(bm_t, (0.36, 0.06, 0.44), center=(0, -0.14, 0.14), mat_idx=5)  # Apron
    elif role == "watchman":
        bm_add_box(bm_t, (0.48, 0.30, 0.38), center=(0, 0, 0.35), mat_idx=4)  # Breastplate
        bm_add_box(bm_t, (0.18, 0.22, 0.14), center=(-0.26, 0, 0.50), mat_idx=4)  # Pauldrons
        bm_add_box(bm_t, (0.18, 0.22, 0.14), center=(0.26, 0, 0.50), mat_idx=4)
    torso = _new_part_obj("Torso", bm_t, col, mat_list, location=(0, 0, 0.86), parent=root, bevel_w=0.012, phase=phase)

    # Head pivot at neck z = 0.60 above torso
    bm_h = bmesh.new()
    bm_add_sphere(bm_h, 0.165, center=(0, 0, 0.16), scale=(0.95, 1.0, 1.12), subdivisions=2, mat_idx=2)
    bm_add_sphere(bm_h, 0.175, center=(0, 0.03, 0.20), scale=(1.0, 1.04, 0.92), subdivisions=2, mat_idx=3)
    if role == "watchman":
        # Kettle helm
        bm_add_cylinder(bm_h, 0.26, 0.17, 0.16, segments=12, center=(0, 0, 0.24), mat_idx=4)
        bm_add_sphere(bm_h, 0.18, center=(0, 0, 0.29), scale=(1.0, 1.0, 0.72), subdivisions=2, mat_idx=4)
    elif role == "boy":
        # Hood collar
        bm_add_cylinder(bm_h, 0.21, 0.19, 0.10, segments=10, center=(0, 0.02, 0.04), mat_idx=5)
    _new_part_obj("Head", bm_h, col, mat_list, location=(0, 0, 0.60), parent=torso, bevel_w=0.005, phase=phase)

    # Cloak for boy
    if role == "boy":
        bm_c = bmesh.new()
        bm_add_box(bm_c, (0.44, 0.06, 0.78), center=(0, 0.16, -0.35), rot_euler=(0.12, 0, 0), mat_idx=5)
        _new_part_obj("Cloak", bm_c, col, mat_list, location=(0, 0.06, 0.52), parent=torso, bevel_w=0.008, phase=phase)

    # Arms (pivoted at shoulders)
    for side_name, sx in (("ArmL", -0.28), ("ArmR", 0.28)):
        bm_a = bmesh.new()
        bm_add_cylinder(bm_a, 0.075, 0.062, 0.46, segments=8, center=(0, 0, -0.23), mat_idx=0)
        bm_add_sphere(bm_a, 0.068, center=(0, 0, -0.49), subdivisions=1, mat_idx=2)
        if role == "watchman" and side_name == "ArmR":
            # Halberd held upright in right hand
            bm_add_cylinder(bm_a, 0.025, 0.025, 2.05, segments=8, center=(0.04, -0.14, 0.22), mat_idx=1)
            bm_add_box(bm_a, (0.04, 0.24, 0.34), center=(0.04, -0.22, 1.10), mat_idx=4)
            bm_add_cylinder(bm_a, 0.04, 0.005, 0.24, segments=6, center=(0.04, -0.14, 1.34), mat_idx=4)
        _new_part_obj(side_name, bm_a, col, mat_list, location=(sx, 0, 0.52), parent=torso, bevel_w=0.005, phase=phase)

    # Legs (pivoted at hips z = 0.86)
    for side_name, sx in (("LegL", -0.11), ("LegR", 0.11)):
        bm_l = bmesh.new()
        bm_add_cylinder(bm_l, 0.088, 0.072, 0.52, segments=8, center=(0, 0, -0.26), mat_idx=1)
        bm_add_box(bm_l, (0.14, 0.24, 0.34), center=(0, -0.03, -0.69), mat_idx=1)  # Boot
        _new_part_obj(side_name, bm_l, col, mat_list, location=(sx, 0, 0.86), parent=root, bevel_w=0.006, phase=phase)

    if phase == "blockout":
        apply_clay_override(col)
    return col


# ---------------------------------------------------------------------------
# Golden Dragon (Obsidian-Black + Luminous Royal-Gold Filigree) (18)
# ---------------------------------------------------------------------------

def build_dragon_golden_3d(mats: dict[str, bpy.types.Material], phase: str) -> bpy.types.Collection:
    """Build articulated Golden Dragon preserving canonical obsidian-black + royal-gold filigree."""
    col = get_or_create_collection("col_dragon_golden_3d")
    root = bpy.data.objects.new("Dragon_RigRoot", None)
    link_to_collection(root, col)

    # 0 obsidian, 1 royal gold filigree, 2 ember eye, 3 wing membrane
    mat_list = [mats["dragon_obsidian"], mats["dragon_gold"], mats["dragon_ember"], mats["dragon_wing_mem"]]

    # Body torso (front faces -Y)
    bm_b = bmesh.new()
    bm_add_sphere(bm_b, 0.36, center=(0, 0, 0), scale=(0.82, 1.65, 0.78), subdivisions=2, mat_idx=0)
    # Royal gold chest keel & dorsal filigree ridges
    bm_add_sphere(bm_b, 0.24, center=(0, -0.10, -0.12), scale=(0.68, 1.55, 0.45), subdivisions=2, mat_idx=1)
    for ry in (-0.30, -0.10, 0.10, 0.30):
        bm_add_box(bm_b, (0.06, 0.14, 0.14), center=(0, ry, 0.29), rot_euler=(0.35, 0, 0), mat_idx=1)
    body = _new_part_obj("Body", bm_b, col, mat_list, location=(0, 0, 0.56), parent=root, bevel_w=0.005, phase=phase)

    # Neck & Head (tapered medieval drake skull, brow ridges & swept horns)
    bm_nh = bmesh.new()
    bm_add_cylinder(bm_nh, 0.16, 0.115, 0.54, segments=10, center=(0, -0.18, 0.22), rot_euler=(0.70, 0, 0), mat_idx=0)
    # Cranium + tapered snout wedge
    bm_add_box(bm_nh, (0.25, 0.26, 0.21), center=(0, -0.34, 0.44), mat_idx=0)
    bm_add_cylinder(bm_nh, 0.145, 0.085, 0.34, segments=8, center=(0, -0.52, 0.42), rot_euler=(math.pi * 0.52, 0, 0), mat_idx=0)
    bm_add_cylinder(bm_nh, 0.11, 0.065, 0.28, segments=8, center=(0, -0.50, 0.33), rot_euler=(math.pi * 0.5, 0, 0), mat_idx=1)  # Gold lower jaw
    # Nostril crest & brow ridges
    bm_add_box(bm_nh, (0.12, 0.10, 0.07), center=(0, -0.62, 0.47), mat_idx=1)
    for sx in (-1, 1):
        bm_add_box(bm_nh, (0.06, 0.18, 0.05), center=(sx * 0.11, -0.38, 0.54), rot_euler=(-0.18, sx * -0.15, 0), mat_idx=1)
        bm_add_cylinder(bm_nh, 0.045, 0.008, 0.42, segments=8, center=(sx * 0.11, -0.14, 0.60), rot_euler=(-0.85, sx * 0.22, 0), mat_idx=1)
        bm_add_sphere(bm_nh, 0.036, center=(sx * 0.11, -0.42, 0.48), subdivisions=1, mat_idx=2)
    _new_part_obj("NeckHead", bm_nh, col, mat_list, location=(0, -0.45, 0.10), parent=body, bevel_w=0.004, phase=phase)

    # Articulated Wings (WingL = -X, WingR = +X) with scalloped swept bat-wing membrane
    for wname, sx in (("WingL", -1.0), ("WingR", 1.0)):
        bm_w = bmesh.new()
        # Royal-gold wing spar & radiating finger ribs
        bm_add_cylinder(bm_w, 0.044, 0.026, 0.72, segments=8, center=(sx * 0.34, -0.04, 0.10), rot_euler=(0.08, sx * -1.35, 0), mat_idx=1)
        bm_add_cylinder(bm_w, 0.028, 0.010, 0.98, segments=7, center=(sx * 1.12, 0.12, 0.22), rot_euler=(0.24, sx * -1.42, 0), mat_idx=1)
        bm_add_cylinder(bm_w, 0.020, 0.008, 0.78, segments=6, center=(sx * 0.86, 0.34, 0.10), rot_euler=(0.56, sx * -1.18, 0), mat_idx=1)
        bm_add_cylinder(bm_w, 0.018, 0.007, 0.62, segments=6, center=(sx * 0.56, 0.38, 0.04), rot_euler=(0.82, sx * -0.92, 0), mat_idx=1)
        # Tapered double-bay wing membrane (extruded thin solid plate from polygon profile)
        pts = [
            (0.0, -0.02, 0.04),
            (sx * 0.68, -0.10, 0.16),
            (sx * 1.58, 0.18, 0.25),
            (sx * 1.28, 0.58, 0.10),
            (sx * 0.88, 0.48, 0.06),
            (sx * 0.52, 0.64, 0.02),
            (0.08 * sx, 0.44, 0.0),
        ]
        top_v = [bm_w.verts.new((p[0], p[1], p[2] + 0.012)) for p in pts]
        bot_v = [bm_w.verts.new((p[0], p[1], p[2] - 0.012)) for p in pts]
        f_top = bm_w.faces.new(top_v)
        f_bot = bm_w.faces.new(list(reversed(bot_v)))
        f_top.material_index = 3
        f_bot.material_index = 3
        for i in range(len(pts)):
            ni = (i + 1) % len(pts)
            fs = bm_w.faces.new((top_v[i], top_v[ni], bot_v[ni], bot_v[i]))
            fs.material_index = 1 if i < 2 else 3
        _new_part_obj(wname, bm_w, col, mat_list, location=(sx * 0.22, -0.05, 0.18), parent=body, bevel_w=0.002, phase=phase)

    # Tail segments
    bm_t1 = bmesh.new()
    bm_add_cylinder(bm_t1, 0.15, 0.09, 0.65, segments=8, center=(0, 0.32, -0.02), rot_euler=(math.pi * 0.5, 0, 0), mat_idx=0)
    bm_add_box(bm_t1, (0.04, 0.50, 0.10), center=(0, 0.30, 0.12), mat_idx=1)
    t1 = _new_part_obj("Tail1", bm_t1, col, mat_list, location=(0, 0.50, 0.0), parent=body, bevel_w=0.004, phase=phase)

    bm_t2 = bmesh.new()
    bm_add_cylinder(bm_t2, 0.085, 0.025, 0.65, segments=8, center=(0, 0.32, 0.0), rot_euler=(math.pi * 0.5, 0, 0), mat_idx=0)
    bm_add_box(bm_t2, (0.16, 0.22, 0.04), center=(0, 0.64, 0.0), mat_idx=1)  # Gold spade tip
    _new_part_obj("Tail2", bm_t2, col, mat_list, location=(0, 0.62, 0.0), parent=t1, bevel_w=0.003, phase=phase)

    # 4 legs
    for lname, lx, ly in (("LegFL", -0.22, -0.28), ("LegFR", 0.22, -0.28), ("LegBL", -0.22, 0.30), ("LegBR", 0.22, 0.30)):
        bm_leg = bmesh.new()
        bm_add_cylinder(bm_leg, 0.08, 0.055, 0.42, segments=8, center=(0, 0, -0.21), mat_idx=0)
        bm_add_box(bm_leg, (0.12, 0.18, 0.06), center=(0, -0.05, -0.42), mat_idx=1)
        _new_part_obj(lname, bm_leg, col, mat_list, location=(lx, ly, -0.08), parent=body, bevel_w=0.003, phase=phase)

    if phase == "blockout":
        apply_clay_override(col)
    return col


BUILDERS = {
    "physics_crate": build_physics_crate,
    "physics_barrel": build_physics_barrel,
    "powder_keg": build_powder_keg,
    "char_boy_3d": lambda m, p: _build_humanoid_rig("col_char_boy_3d", m, "boy", p),
    "char_villager_3d": lambda m, p: _build_humanoid_rig("col_char_villager_3d", m, "villager", p),
    "char_watchman_3d": lambda m, p: _build_humanoid_rig("col_char_watchman_3d", m, "watchman", p),
    "dragon_golden_3d": build_dragon_golden_3d,
}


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

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=os.path.join(out_dir, "textures"))

    targets = ["dragon_golden_3d"] if args.phase == "blockout" else list(BUILDERS.keys())
    qa_renders = {"physics_crate", "physics_barrel", "powder_keg", "char_boy_3d", "char_watchman_3d", "dragon_golden_3d"}

    for name in targets:
        clear_scene()
        mats = _create_prop_char_materials(tex_paths)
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
