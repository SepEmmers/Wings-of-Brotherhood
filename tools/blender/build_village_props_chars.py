"""Blender 4.5 high-craft organic builder for dynamic physics props, canonical sculpted stylized
characters, and the canonical Obsidian-and-Gold Prophecy Dragon.

Applies learned 3D craft rules:
  - Accurate sRGB -> Linear color conversion (`_srgb`) so Blender Principled BSDF materials match canonical
    hues cleanly instead of washing out pastel!
  - Continuous multi-station lofted limbs/bodies with rounded shoulder/hip caps (zero pinched sausage gaps!).
  - Separate crisp beveled hard-surface layer (belts, brass buckles, cuirass, halberd, lantern, dragon gold
    filigree) vs smooth organic Subsurf layer (faces, coats, dresses, dragon musculature) so sharp gear never
    blurs into soft blobs!
  - Exact animation pivots preserved (`Torso`, `Head`, `Cloak`, `ArmL`, `ArmR`, `LegL`, `LegR`;
    Dragon: `Body`, `NeckHead`, `WingL`, `WingR`, `Tail1`, `Tail2`, `LegFL`, `LegFR`, `LegBL`, `LegBR`).
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import bmesh
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import generate_all_textures, make_pbr_material
from blender_kit_utils import (
    apply_bevel_and_normals,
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
    setup_temp_studio_and_render,
    uv_box_project,
)


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    """Convert intuitive sRGB palette colors [0..1] into Blender linear RGB for Principled BSDF."""
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (_lin(r), _lin(g), _lin(b), a)


def _create_prop_char_materials(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], roughness=0.78, normal_strength=1.0),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex_paths["iron_dark"], metallic=0.82, roughness=0.38, normal_strength=0.85),
        "keg_red": make_pbr_material("Mat_PowderKeg_Red", None, base_color=_srgb(0.54, 0.16, 0.14), roughness=0.68),
        "fuse": make_pbr_material("Mat_Hemp_Fuse", None, base_color=_srgb(0.72, 0.60, 0.40), roughness=0.92),
        # Canonical character materials in accurate linear space (matching boy17_idle, npc_villager_cook, npc_watchman & ref_characters_dragon.jpg!)
        "skin": make_pbr_material("Mat_Char_Skin", None, base_color=_srgb(0.84, 0.64, 0.51), roughness=0.66),
        "skin_lip": make_pbr_material("Mat_Char_Lip", None, base_color=_srgb(0.68, 0.42, 0.35), roughness=0.58),
        "eye_dark": make_pbr_material("Mat_Char_Eye", None, base_color=_srgb(0.10, 0.07, 0.05), roughness=0.14),
        "eye_white": make_pbr_material("Mat_Char_Sclera", None, base_color=_srgb(0.92, 0.90, 0.86), roughness=0.22),
        "hair_chestnut": make_pbr_material("Mat_Char_HairChestnut", None, base_color=_srgb(0.32, 0.19, 0.11), roughness=0.74),
        "hair_dark": make_pbr_material("Mat_Char_HairDark", None, base_color=_srgb(0.18, 0.13, 0.10), roughness=0.76),
        "boy_coat_green": make_pbr_material("Mat_Boy_EmeraldCoat", None, base_color=_srgb(0.15, 0.37, 0.25), roughness=0.82),
        "cravat_linen": make_pbr_material("Mat_Char_CreamLinen", None, base_color=_srgb(0.80, 0.75, 0.65), roughness=0.88),
        "trouser_dark": make_pbr_material("Mat_Char_SlateTrousers", None, base_color=_srgb(0.22, 0.23, 0.25), roughness=0.84),
        "leather_brown": make_pbr_material("Mat_Char_WornLeather", None, base_color=_srgb(0.34, 0.20, 0.12), roughness=0.60),
        "leather_boot": make_pbr_material("Mat_Char_BootLeather", None, base_color=_srgb(0.22, 0.15, 0.11), roughness=0.58),
        "brass": make_pbr_material("Mat_Char_Brass", None, base_color=_srgb(0.84, 0.65, 0.24), metallic=0.82, roughness=0.28),
        "villager_plum": make_pbr_material("Mat_Villager_BurgundyDress", None, base_color=_srgb(0.45, 0.18, 0.23), roughness=0.85),
        "watch_crimson": make_pbr_material("Mat_Watch_CrimsonCoat", None, base_color=_srgb(0.56, 0.16, 0.16), roughness=0.82),
        "watch_cuirass": make_pbr_material("Mat_Watch_LeatherCuirass", None, base_color=_srgb(0.39, 0.23, 0.13), roughness=0.54),
        "steel_brushed": make_pbr_material("Mat_Steel_Brushed", None, base_color=_srgb(0.58, 0.61, 0.66), metallic=0.84, roughness=0.30),
        "helm_iron": make_pbr_material("Mat_Helm_Iron", None, base_color=_srgb(0.34, 0.37, 0.41), metallic=0.82, roughness=0.34),
        "lantern_warm": make_pbr_material(
            "Mat_Watch_LanternGlass",
            None,
            base_color=_srgb(1.0, 0.82, 0.42),
            roughness=0.20,
            emission_color=_srgb(1.0, 0.72, 0.26),
            emission_strength=1.45,
        ),
        # Canonical Golden Prophecy Dragon (ref_characters_dragon.jpg & dragon_gold_s2):
        # Midnight sapphire-obsidian armor scales + burnished metallic royal-gold spars/crest/spade + subtle ember chest seams!
        "dragon_obsidian": make_pbr_material(
            "Mat_Dragon_Obsidian",
            tex_paths["dragon_obsidian"],
            metallic=0.18,
            roughness=0.36,
            normal_strength=1.20,
        ),
        "dragon_gold_metal": make_pbr_material(
            "Mat_Dragon_RoyalGoldMetal",
            None,
            base_color=_srgb(0.88, 0.68, 0.22),
            metallic=0.86,
            roughness=0.26,
            emission_color=_srgb(0.92, 0.66, 0.18),
            emission_strength=0.16,
        ),
        "dragon_ember": make_pbr_material(
            "Mat_Dragon_EmberCore",
            None,
            base_color=_srgb(1.0, 0.62, 0.14),
            roughness=0.20,
            emission_color=_srgb(1.0, 0.56, 0.10),
            emission_strength=1.35,
        ),
        "dragon_horn_claw": make_pbr_material(
            "Mat_Dragon_HornClaw",
            None,
            base_color=_srgb(0.30, 0.32, 0.36),
            metallic=0.30,
            roughness=0.38,
        ),
        "dragon_wing_mem": make_pbr_material(
            "Mat_Dragon_WingMembrane",
            None,
            base_color=_srgb(0.17, 0.17, 0.22),
            metallic=0.06,
            roughness=0.58,
            double_sided=True,
        ),
    }


def _finalize_part(
    name: str,
    bm: bmesh.types.BMesh,
    col: bpy.types.Collection,
    mat_list: list[bpy.types.Material],
    location: tuple[float, float, float] = (0.0, 0.0, 0.0),
    parent: bpy.types.Object | None = None,
    subsurf_levels: int = 1,
    bevel_w: float = 0.0,
    uv_scale: float = 1.6,
    recalc_normals: bool = True,
) -> bpy.types.Object:
    obj = make_mesh_object(name, bm, col, mat=mat_list, recalc_normals=recalc_normals)
    obj.location = location
    if parent is not None:
        obj.parent = parent
    for poly in obj.data.polygons:
        poly.use_smooth = True
    uv_box_project(obj, uv_scale)
    if subsurf_levels > 0:
        ss = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        ss.levels = subsurf_levels
        ss.render_levels = subsurf_levels
    if bevel_w > 0.0:
        apply_bevel_and_normals(obj, width=bevel_w, segments=2)
    else:
        tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
        tri.quad_method = "BEAUTY"
        tri.ngon_method = "BEAUTY"
    return obj


# ---------------------------------------------------------------------------
# Dynamic Physics Props (1-3)
# ---------------------------------------------------------------------------

def build_physics_crate(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_physics_crate")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"]]

    s = 0.74
    hs = s * 0.5
    bm_add_box(bm, (s - 0.07, s - 0.07, s - 0.07), center=(0, 0, hs), mat_idx=0)
    for z in (0.06, s - 0.06):
        bm_add_box(bm, (s, 0.08, 0.08), center=(0, -hs + 0.04, z), mat_idx=0)
        bm_add_box(bm, (s, 0.08, 0.08), center=(0, hs - 0.04, z), mat_idx=0)
        bm_add_box(bm, (0.08, s, 0.08), center=(-hs + 0.04, 0, z), mat_idx=0)
        bm_add_box(bm, (0.08, s, 0.08), center=(hs - 0.04, 0, z), mat_idx=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm_add_box(bm, (0.09, 0.09, s), center=(sx * (hs - 0.045), sy * (hs - 0.045), hs), mat_idx=0)
            bm_add_box(bm, (0.11, 0.11, 0.09), center=(sx * (hs - 0.045), sy * (hs - 0.045), 0.045), mat_idx=1)
            bm_add_box(bm, (0.11, 0.11, 0.09), center=(sx * (hs - 0.045), sy * (hs - 0.045), s - 0.045), mat_idx=1)
    bm_add_box(bm, (0.64, 0.05, 0.08), center=(0, -hs + 0.02, hs), rot_euler=(0, 0.76, 0), mat_idx=0)
    bm_add_box(bm, (0.64, 0.05, 0.08), center=(0, hs - 0.02, hs), rot_euler=(0, -0.76, 0), mat_idx=0)

    _finalize_part("physics_crate_body", bm, col, mat_list, subsurf_levels=0, bevel_w=0.006, uv_scale=1.1)
    return col


def build_physics_barrel(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_physics_barrel")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"]]

    pts = [(0, 0, 0.0), (0, 0, 0.12), (0, 0, 0.30), (0, 0, 0.44), (0, 0, 0.58), (0, 0, 0.76), (0, 0, 0.88)]
    rads = [0.245, 0.285, 0.315, 0.322, 0.315, 0.285, 0.245]
    bm_add_loft_tube(bm, pts, rads, segments=16, mat_idx=0)
    for hz, hr in ((0.09, 0.278), (0.29, 0.320), (0.59, 0.320), (0.79, 0.278)):
        bm_add_cylinder(bm, hr, hr, 0.042, segments=16, center=(0, 0, hz), mat_idx=1)

    _finalize_part("physics_barrel_body", bm, col, mat_list, subsurf_levels=0, bevel_w=0.004, uv_scale=1.1)
    return col


def build_powder_keg(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_powder_keg")
    bm = bmesh.new()
    mat_list = [mats["timber"], mats["iron"], mats["keg_red"], mats["fuse"]]

    pts = [(0, 0, 0.0), (0, 0, 0.12), (0, 0, 0.38), (0, 0, 0.64), (0, 0, 0.76)]
    rads = [0.215, 0.255, 0.280, 0.255, 0.215]
    bm_add_loft_tube(bm, pts, rads, segments=16, mat_idx=2)
    for hz, hr in ((0.08, 0.245), (0.26, 0.280), (0.50, 0.280), (0.68, 0.245)):
        bm_add_cylinder(bm, hr, hr, 0.040, segments=16, center=(0, 0, hz), mat_idx=1)
    bm_add_cylinder(bm, 0.195, 0.195, 0.035, segments=14, center=(0, 0, 0.76), mat_idx=0)
    fuse_pts = [(0.02, -0.02, 0.77), (0.04, -0.05, 0.84), (0.08, -0.07, 0.89), (0.11, -0.05, 0.87)]
    bm_add_loft_tube(bm, fuse_pts, [0.016, 0.014, 0.012, 0.010], segments=6, mat_idx=3)

    _finalize_part("powder_keg_body", bm, col, mat_list, subsurf_levels=0, bevel_w=0.004, uv_scale=1.1)
    return col


# ---------------------------------------------------------------------------
# Sculpted Expressive Humanoid Builders (Canonical Boy, Villager, Watchman!)
# ---------------------------------------------------------------------------

def _add_sculpted_head_features(
    bm: bmesh.types.BMesh,
    mat_skin: int,
    mat_hair: int,
    mat_eye_white: int,
    mat_eye_dark: int,
    mat_lip: int,
    scale_x: float = 1.0,
    jaw_w: float = 0.088,
    brow_heavy: float = 0.0,
) -> None:
    """Organic stylized head with clean neck join, jawline, nose, eyes, brows, ears & lips."""
    head_pts = [
        (0.0, 0.01, -0.04),   # Deep neck root overlapping collar cleanly
        (0.0, 0.005, 0.05),   # Neck
        (0.0, -0.018, 0.095), # Chin/jaw
        (0.0, -0.010, 0.155), # Cheeks
        (0.0, 0.005, 0.220),  # Forehead/brow
        (0.0, 0.018, 0.280),  # Upper cranium
        (0.0, 0.022, 0.312),  # Crown
    ]
    head_rads = [
        (0.062 * scale_x, 0.064),
        (0.056 * scale_x, 0.058),
        (jaw_w * scale_x, 0.094),
        (0.116 * scale_x, 0.122),
        (0.118 * scale_x, 0.125),
        (0.105 * scale_x, 0.112),
        (0.056 * scale_x, 0.062),
    ]
    bm_add_loft_tube(bm, head_pts, head_rads, segments=16, mat_idx=mat_skin)

    # Sculpted nose bridge & tip (-Y front)
    nose_pts = [(0.0, -0.114, 0.194), (0.0, -0.134, 0.158), (0.0, -0.125, 0.144)]
    bm_add_loft_tube(bm, nose_pts, [(0.016, 0.014), (0.019, 0.016), (0.014, 0.012)], segments=8, mat_idx=mat_skin)

    for sx in (-1.0, 1.0):
        bm_add_sphere(bm, 0.028, center=(sx * 0.116 * scale_x, 0.008, 0.172), scale=(0.45, 0.78, 1.15), subdivisions=2, mat_idx=mat_skin)
        bm_add_sphere(bm, 0.020, center=(sx * 0.044 * scale_x, -0.109, 0.184), scale=(1.15, 0.65, 0.86), subdivisions=2, mat_idx=mat_eye_white)
        bm_add_sphere(bm, 0.013, center=(sx * 0.044 * scale_x, -0.119, 0.184), scale=(1.0, 0.65, 1.0), subdivisions=2, mat_idx=mat_eye_dark)
        brow_pts = [
            (sx * 0.018 * scale_x, -0.118, 0.208 + brow_heavy * 0.003),
            (sx * 0.048 * scale_x, -0.117, 0.215 + brow_heavy * 0.003),
            (sx * 0.075 * scale_x, -0.105, 0.206),
        ]
        bm_add_loft_tube(bm, brow_pts, [0.009 + brow_heavy * 0.002, 0.010 + brow_heavy * 0.002, 0.007], segments=6, mat_idx=mat_hair)

    lip_pts = [(-0.028 * scale_x, -0.106, 0.124), (0.0, -0.114, 0.125), (0.028 * scale_x, -0.106, 0.124)]
    bm_add_loft_tube(bm, lip_pts, [0.006, 0.0085, 0.006], segments=6, mat_idx=mat_lip)


def _add_continuous_leg_and_boot(
    bm: bmesh.types.BMesh,
    mat_trouser: int,
    mat_boot: int,
    mat_cuff: int,
    hip_r: float = 0.088,
    boot_top_z: float = -0.44,
    foot_z: float = -0.84,
    shoe_only: bool = False,
) -> None:
    """Continuous anatomical leg (zero pinched sausage gaps!) + overlapping cuffed leather boot."""
    # Hip ball cap inside pelvis + continuous thigh -> knee -> calf -> ankle!
    bm_add_sphere(bm, hip_r * 1.05, center=(0.0, 0.0, 0.01), subdivisions=2, mat_idx=mat_trouser)
    if shoe_only:
        leg_pts = [(0.0, 0.0, 0.04), (0.0, 0.0, -0.22), (0.0, -0.005, -0.45), (0.0, 0.005, -0.68), (0.0, 0.0, foot_z + 0.03)]
        leg_rads = [(hip_r, hip_r), (hip_r * 0.90, hip_r * 0.92), (hip_r * 0.78, hip_r * 0.80), (0.052, 0.056), (0.048, 0.052)]
        bm_add_loft_tube(bm, leg_pts, leg_rads, segments=12, mat_idx=mat_trouser)
        foot_pts = [(0.0, 0.050, foot_z + 0.038), (0.0, -0.035, foot_z + 0.042), (0.0, -0.125, foot_z + 0.030)]
        bm_add_loft_tube(bm, foot_pts, [(0.054, 0.042), (0.060, 0.045), (0.044, 0.028)], segments=12, mat_idx=mat_boot)
    else:
        # Upper trouser thigh overlapping cleanly INSIDE the boot cuff (by 6cm!)
        leg_pts = [(0.0, 0.0, 0.04), (0.0, 0.0, -0.18), (0.0, -0.008, -0.35), (0.0, 0.0, boot_top_z - 0.06)]
        leg_rads = [(hip_r, hip_r * 1.04), (hip_r * 0.90, hip_r * 0.94), (hip_r * 0.78, hip_r * 0.82), (hip_r * 0.74, hip_r * 0.78)]
        bm_add_loft_tube(bm, leg_pts, leg_rads, segments=12, mat_idx=mat_trouser)
        # Continuous cuffed medieval leather boot shaft (flared cuff -> calf -> ankle -> foot!)
        boot_pts = [
            (0.0, 0.002, boot_top_z + 0.035),
            (0.0, 0.002, boot_top_z - 0.045),
            (0.0, 0.004, boot_top_z - 0.075),
            (0.0, 0.006, -0.64),
            (0.0, 0.000, foot_z + 0.045),
        ]
        boot_rads = [
            (hip_r * 0.92, hip_r * 0.98),
            (hip_r * 0.90, hip_r * 0.96),
            (hip_r * 0.78, hip_r * 0.84),
            (0.062, 0.068),
            (0.060, 0.066),
        ]
        bm_add_loft_tube(bm, boot_pts, boot_rads, segments=12, mat_idx=mat_boot)
        # Subtle contrasting leather fold ring at top cuff
        bm_add_loft_tube(
            bm,
            [(0.0, 0.002, boot_top_z + 0.042), (0.0, 0.002, boot_top_z - 0.038)],
            [(hip_r * 0.96, hip_r * 1.02), (hip_r * 0.93, hip_r * 0.99)],
            segments=12,
            mat_idx=mat_cuff,
        )
        # Grounded rounded leather boot foot pointing forward (-Y)
        foot_pts = [(0.0, 0.060, foot_z + 0.044), (0.0, -0.040, foot_z + 0.048), (0.0, -0.148, foot_z + 0.034)]
        bm_add_loft_tube(bm, foot_pts, [(0.060, 0.044), (0.066, 0.048), (0.046, 0.030)], segments=12, mat_idx=mat_boot)


def build_char_boy_3d(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Canonical 17yo Flemish Boy matching boy17_idle.png & ref_characters_dragon.jpg!"""
    col = get_or_create_collection("col_char_boy_3d")
    root = bpy.data.objects.new("boy_RigRoot", None)
    link_to_collection(root, col)

    # 0 emerald coat, 1 cravat linen, 2 leather brown, 3 brass, 4 trousers, 5 boot leather, 6 skin, 7 hair, 8 eye_w, 9 eye_d, 10 lip
    mat_list = [
        mats["boy_coat_green"], mats["cravat_linen"], mats["leather_brown"], mats["brass"],
        mats["trouser_dark"], mats["leather_boot"], mats["skin"], mats["hair_chestnut"],
        mats["eye_white"], mats["eye_dark"], mats["skin_lip"],
    ]

    # Torso organic body/coat (rich emerald-green long Flemish travel coat!)
    bm_t = bmesh.new()
    coat_pts = [
        (0.0, 0.0, -0.28),
        (0.0, 0.0, -0.14),
        (0.0, 0.0, -0.02),
        (0.0, 0.0, 0.10),
        (0.0, -0.008, 0.30),
        (0.0, 0.0, 0.46),
        (0.0, 0.005, 0.54),
        (0.0, 0.005, 0.58),
    ]
    coat_rads = [
        (0.245, 0.175),
        (0.225, 0.160),
        (0.195, 0.142),
        (0.170, 0.128),
        (0.215, 0.148),
        (0.232, 0.136),
        (0.130, 0.110),
        (0.095, 0.092),
    ]
    bm_add_loft_tube(bm_t, coat_pts, coat_rads, segments=16, mat_idx=0)
    # Smooth tailored shoulders blending cleanly into sleeves (no puffed pads!)
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_t, 0.068, center=(sx * 0.195, 0.0, 0.465), scale=(0.95, 0.92, 0.85), subdivisions=2, mat_idx=0)
    # Crisp folded cream-white linen collar & knotted cravat
    bm_add_loft_tube(bm_t, [(0.0, 0.005, 0.50), (0.0, 0.005, 0.595)], [(0.108, 0.105), (0.088, 0.086)], segments=14, mat_idx=1)
    bm_add_sphere(bm_t, 0.052, center=(0.0, -0.118, 0.49), scale=(1.15, 0.60, 1.35), subdivisions=2, mat_idx=1)
    bm_add_sphere(bm_t, 0.042, center=(-0.024, -0.124, 0.42), scale=(0.82, 0.52, 1.25), subdivisions=2, mat_idx=1)
    bm_add_sphere(bm_t, 0.042, center=(0.024, -0.124, 0.42), scale=(0.82, 0.52, 1.25), subdivisions=2, mat_idx=1)
    torso = _finalize_part("Torso", bm_t, col, mat_list, location=(0, 0, 0.84), parent=root, subsurf_levels=1)

    # Crisp beveled leather gear child of Torso (waist belt, diagonal baldric, brass buckles & pouch — ZERO Subsurf blur!)
    bm_gear = bmesh.new()
    bm_add_loft_tube(bm_gear, [(0.0, 0.0, 0.055), (0.0, 0.0, 0.125)], [(0.184, 0.142), (0.184, 0.142)], segments=18, mat_idx=2)
    bm_add_box(bm_gear, (0.088, 0.036, 0.080), center=(0.0, -0.144, 0.090), mat_idx=3)
    bm_add_box(bm_gear, (0.046, 0.040, 0.042), center=(0.0, -0.146, 0.090), mat_idx=2)  # Inner belt cutout look
    baldric_pts = [
        (-0.152, -0.110, 0.49),
        (-0.048, -0.150, 0.36),
        (0.068, -0.146, 0.22),
        (0.168, -0.106, 0.09),
        (0.188, 0.02, 0.09),
        (0.148, 0.122, 0.24),
        (0.02, 0.142, 0.40),
        (-0.128, 0.112, 0.50),
    ]
    bm_add_loft_tube(bm_gear, baldric_pts, [(0.026, 0.012)] * len(baldric_pts), segments=8, mat_idx=2, cap_start=False, cap_end=False)
    bm_add_box(bm_gear, (0.056, 0.028, 0.052), center=(-0.038, -0.160, 0.35), rot_euler=(0.0, 0.65, 0.0), mat_idx=3)
    bm_add_box(bm_gear, (0.095, 0.115, 0.140), center=(0.205, -0.02, -0.01), mat_idx=2)
    _finalize_part("TorsoGear", bm_gear, col, mat_list, location=(0, 0, 0), parent=torso, subsurf_levels=0, bevel_w=0.005)

    # Head with full lush tousled chestnut hair dome + sculpted overlapping locks (ZERO bald spot!)
    bm_h = bmesh.new()
    _add_sculpted_head_features(bm_h, mat_skin=6, mat_hair=7, mat_eye_white=8, mat_eye_dark=9, mat_lip=10, scale_x=0.96, jaw_w=0.082)
    # Full seamless sculpted hair helmet covering entire crown, back & temples
    bm_add_sphere(bm_h, 0.136, center=(0.0, 0.018, 0.240), scale=(1.04, 1.08, 0.96), subdivisions=3, mat_idx=7)
    bm_add_sphere(bm_h, 0.124, center=(0.0, 0.048, 0.205), scale=(1.02, 0.96, 1.02), subdivisions=2, mat_idx=7)
    # Sculpted overlapping tousled fringe & side locks hugging the forehead naturally
    locks = [
        ((-0.095, -0.055, 0.255), (-0.110, -0.068, 0.215), (-0.106, -0.052, 0.175)),
        ((-0.052, -0.092, 0.278), (-0.068, -0.116, 0.242), (-0.058, -0.118, 0.214)),
        ((0.000, -0.098, 0.285), (-0.014, -0.122, 0.250), (0.010, -0.122, 0.220)),
        ((0.052, -0.090, 0.278), (0.068, -0.114, 0.244), (0.060, -0.116, 0.216)),
        ((0.095, -0.055, 0.255), (0.110, -0.068, 0.215), (0.106, -0.052, 0.175)),
        ((-0.035, 0.010, 0.305), (-0.085, 0.018, 0.285), (-0.120, 0.015, 0.235)),
        ((0.035, 0.010, 0.305), (0.085, 0.018, 0.285), (0.120, 0.015, 0.235)),
    ]
    for p0, p1, p2 in locks:
        bm_add_loft_tube(bm_h, [p0, p1, p2], [0.036, 0.026, 0.010], segments=8, mat_idx=7)
    _finalize_part("Head", bm_h, col, mat_list, location=(0, 0, 0.56), parent=torso, subsurf_levels=1)

    # Rear coat tail vent accent for Cloak pivot
    bm_c = bmesh.new()
    bm_add_loft_tube(bm_c, [(0.0, 0.06, 0.0), (0.0, 0.08, -0.26), (0.0, 0.10, -0.52)], [(0.16, 0.028), (0.19, 0.030), (0.21, 0.026)], segments=10, mat_idx=0)
    _finalize_part("Cloak", bm_c, col, mat_list, location=(0, 0.08, 0.44), parent=torso, subsurf_levels=1)

    # Continuous sculpted sleeves + flared coat cuffs + sculpted hands (tailored natural shoulder line!)
    for side_name, sx in (("ArmL", -0.206), ("ArmR", 0.206)):
        bm_a = bmesh.new()
        bm_add_sphere(bm_a, 0.064, center=(0.0, 0.0, 0.0), subdivisions=2, mat_idx=0)
        arm_pts = [(0.0, 0.0, 0.01), (sx * 0.10, 0.0, -0.15), (sx * 0.14, -0.018, -0.32), (sx * 0.14, -0.028, -0.43), (sx * 0.14, -0.032, -0.47)]
        arm_rads = [(0.062, 0.064), (0.056, 0.058), (0.052, 0.055), (0.064, 0.066), (0.055, 0.058)]
        bm_add_loft_tube(bm_a, arm_pts, arm_rads, segments=12, mat_idx=0)
        bm_add_loft_tube(bm_a, [(sx * 0.14, -0.030, -0.44), (sx * 0.14, -0.034, -0.495)], [(0.048, 0.048), (0.044, 0.044)], segments=10, mat_idx=1)
        bm_add_loft_tube(bm_a, [(sx * 0.14, -0.034, -0.48), (sx * 0.14, -0.038, -0.545), (sx * 0.14, -0.042, -0.595)], [(0.040, 0.034), (0.046, 0.036), (0.034, 0.025)], segments=10, mat_idx=6)
        _finalize_part(side_name, bm_a, col, mat_list, location=(sx, 0, 0.468), parent=torso, subsurf_levels=1)

    for side_name, sx in (("LegL", -0.094), ("LegR", 0.094)):
        bm_l = bmesh.new()
        _add_continuous_leg_and_boot(bm_l, mat_trouser=4, mat_boot=5, mat_cuff=2, hip_r=0.084, boot_top_z=-0.42, foot_z=-0.84)
        _finalize_part(side_name, bm_l, col, mat_list, location=(sx, 0, 0.84), parent=root, subsurf_levels=1)

    return col


def build_char_villager_3d(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Canonical Flemish Villager Townswoman matching npc_villager_cook.png & ref_characters_dragon.jpg!"""
    col = get_or_create_collection("col_char_villager_3d")
    root = bpy.data.objects.new("villager_RigRoot", None)
    link_to_collection(root, col)

    mat_list = [
        mats["villager_plum"], mats["cravat_linen"], mats["leather_brown"], mats["leather_boot"],
        mats["skin"], mats["hair_chestnut"], mats["eye_white"], mats["eye_dark"], mats["skin_lip"], mats["timber"],
    ]

    bm_t = bmesh.new()
    # Sculpted burgundy wool bodice & full gathered ankle-length skirt
    dress_pts = [
        (0.0, 0.0, -0.68),
        (0.0, 0.0, -0.38),
        (0.0, 0.0, -0.06),
        (0.0, 0.0, 0.12),
        (0.0, -0.01, 0.32),
        (0.0, 0.0, 0.47),
        (0.0, 0.0, 0.54),
    ]
    dress_rads = [
        (0.32, 0.25),
        (0.26, 0.21),
        (0.20, 0.16),
        (0.165, 0.134),
        (0.202, 0.154),
        (0.208, 0.130),
        (0.096, 0.092),
    ]
    bm_add_loft_tube(bm_t, dress_pts, dress_rads, segments=16, mat_idx=0)
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_t, 0.060, center=(sx * 0.175, 0.0, 0.455), subdivisions=2, mat_idx=0)

    # Curved front cream-linen apron hugging the dress contour cleanly + waist sash & bib straps!
    apron_stations = [
        (0.42, 0.156, 0.105),
        (0.26, 0.158, 0.120),
        (0.12, 0.144, 0.150),
        (-0.08, 0.174, 0.185),
        (-0.38, 0.222, 0.215),
        (-0.64, 0.262, 0.235),
    ]
    apron_rings = []
    for az, ry_front, half_arc_x in apron_stations:
        ring = []
        for s in range(7):
            u = (s / 6.0) * 2.0 - 1.0  # -1..1 across front curve
            ax = u * half_arc_x
            ay = -ry_front * math.cos(u * 0.72) - 0.014
            ring.append(bm_t.verts.new((ax, ay, az)))
        apron_rings.append(ring)
    for i in range(len(apron_rings) - 1):
        r0, r1 = apron_rings[i], apron_rings[i + 1]
        for j in range(len(r0) - 1):
            f = bm_t.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j]))
            f.material_index = 1
    # Waist apron tie sash
    bm_add_loft_tube(bm_t, [(0.0, 0.0, 0.10), (0.0, 0.0, 0.15)], [(0.178, 0.148), (0.178, 0.148)], segments=16, mat_idx=1)

    torso = _finalize_part("Torso", bm_t, col, mat_list, location=(0, 0, 0.82), parent=root, subsurf_levels=1, recalc_normals=False)
    sol = torso.modifiers.new(name="ApronThick", type="SOLIDIFY")
    sol.thickness = 0.008

    # Sculpted warm face + chestnut parted hair + pleated Flemish white linen cap!
    bm_h = bmesh.new()
    _add_sculpted_head_features(bm_h, mat_skin=4, mat_hair=5, mat_eye_white=6, mat_eye_dark=7, mat_lip=8, scale_x=0.95, jaw_w=0.080)
    bm_add_sphere(bm_h, 0.125, center=(0.0, 0.010, 0.235), scale=(1.03, 1.03, 0.88), subdivisions=2, mat_idx=5)
    # Puffed linen mob-cap sitting naturally back behind the parted forehead hair!
    bm_add_sphere(bm_h, 0.150, center=(0.0, 0.048, 0.254), scale=(1.10, 1.08, 0.96), subdivisions=3, mat_idx=1)
    bm_add_loft_tube(
        bm_h,
        [(-0.120, -0.010, 0.145), (-0.125, -0.012, 0.255), (0.0, -0.018, 0.328), (0.125, -0.012, 0.255), (0.120, -0.010, 0.145)],
        [0.028, 0.034, 0.036, 0.034, 0.028],
        segments=8,
        mat_idx=1,
    )
    _finalize_part("Head", bm_h, col, mat_list, location=(0, 0, 0.54), parent=torso, subsurf_levels=1)

    # Continuous seamless sleeves -> forearms -> sculpted hands (natural tailored shoulders!)
    for side_name, sx in (("ArmL", -0.188), ("ArmR", 0.188)):
        bm_a = bmesh.new()
        bm_add_sphere(bm_a, 0.058, center=(0.0, 0.0, 0.0), subdivisions=2, mat_idx=0)
        bm_add_loft_tube(
            bm_a,
            [(0.0, 0.0, 0.01), (sx * 0.10, 0.0, -0.15), (sx * 0.14, -0.015, -0.32)],
            [(0.058, 0.058), (0.052, 0.054), (0.048, 0.050)],
            segments=12,
            mat_idx=0,
        )
        bm_add_loft_tube(
            bm_a,
            [(sx * 0.14, -0.015, -0.28), (sx * 0.145, -0.024, -0.42), (sx * 0.145, -0.030, -0.50), (sx * 0.145, -0.034, -0.55)],
            [(0.045, 0.045), (0.040, 0.040), (0.044, 0.035), (0.032, 0.024)],
            segments=10,
            mat_idx=4,
        )
        _finalize_part(side_name, bm_a, col, mat_list, location=(sx, 0, 0.458), parent=torso, subsurf_levels=1)

    for side_name, sx in (("LegL", -0.088), ("LegR", 0.088)):
        bm_l = bmesh.new()
        _add_continuous_leg_and_boot(bm_l, mat_trouser=0, mat_boot=3, mat_cuff=2, hip_r=0.074, boot_top_z=-0.56, foot_z=-0.82, shoe_only=True)
        _finalize_part(side_name, bm_l, col, mat_list, location=(sx, 0, 0.82), parent=root, subsurf_levels=1)

    return col


def build_char_watchman_3d(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Canonical Flemish City Watchman matching npc_watchman.png & ref_characters_dragon.jpg!"""
    col = get_or_create_collection("col_char_watchman_3d")
    root = bpy.data.objects.new("watchman_RigRoot", None)
    link_to_collection(root, col)

    # 0 crimson coat, 1 leather cuirass, 2 brass, 3 steel, 4 trousers, 5 boot, 6 skin, 7 dark hair, 8 eye_w, 9 eye_d, 10 lip, 11 linen, 12 wood, 13 lantern_warm, 14 helm_iron
    mat_list = [
        mats["watch_crimson"], mats["watch_cuirass"], mats["brass"], mats["steel_brushed"],
        mats["trouser_dark"], mats["leather_boot"], mats["skin"], mats["hair_dark"],
        mats["eye_white"], mats["eye_dark"], mats["skin_lip"], mats["cravat_linen"],
        mats["timber"], mats["lantern_warm"], mats["helm_iron"],
    ]

    bm_t = bmesh.new()
    coat_pts = [
        (0.0, 0.0, -0.28),
        (0.0, 0.0, -0.08),
        (0.0, 0.0, 0.10),
        (0.0, -0.01, 0.34),
        (0.0, 0.0, 0.51),
        (0.0, 0.0, 0.58),
    ]
    coat_rads = [
        (0.265, 0.195),
        (0.225, 0.168),
        (0.196, 0.152),
        (0.245, 0.172),
        (0.265, 0.155),
        (0.118, 0.112),
    ]
    bm_add_loft_tube(bm_t, coat_pts, coat_rads, segments=16, mat_idx=0)
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_t, 0.078, center=(sx * 0.222, 0.0, 0.488), subdivisions=2, mat_idx=0)
    # White collar
    bm_add_loft_tube(bm_t, [(0.0, 0.0, 0.52), (0.0, 0.0, 0.61)], [(0.120, 0.115), (0.100, 0.096)], segments=14, mat_idx=11)
    torso = _finalize_part("Torso", bm_t, col, mat_list, location=(0, 0, 0.86), parent=root, subsurf_levels=1)

    # Crisp beveled leather chest cuirass, straps, brass rivets & waist belt (ZERO Subsurf oval-shrinking!)
    bm_gear = bmesh.new()
    bm_add_box(bm_gear, (0.31, 0.085, 0.27), center=(0.0, -0.158, 0.34), mat_idx=1)
    bm_add_box(bm_gear, (0.28, 0.070, 0.26), center=(0.0, 0.154, 0.34), mat_idx=1)
    for sx in (-0.085, 0.085):
        bm_add_sphere(bm_gear, 0.022, center=(sx, -0.204, 0.35), subdivisions=2, mat_idx=2)
        bm_add_loft_tube(
            bm_gear,
            [(sx * 1.45, -0.158, 0.45), (sx * 1.90, -0.04, 0.56), (sx * 1.60, 0.13, 0.47)],
            [(0.028, 0.014), (0.028, 0.014), (0.028, 0.014)],
            segments=8,
            mat_idx=1,
        )
    bm_add_loft_tube(bm_gear, [(0.0, 0.0, 0.068), (0.0, 0.0, 0.148)], [(0.214, 0.168), (0.214, 0.168)], segments=18, mat_idx=1)
    bm_add_box(bm_gear, (0.098, 0.042, 0.090), center=(0.0, -0.172, 0.108), mat_idx=2)
    bm_add_box(bm_gear, (0.095, 0.120, 0.145), center=(-0.228, -0.02, 0.02), mat_idx=1)
    _finalize_part("WatchGear", bm_gear, col, mat_list, location=(0, 0, 0), parent=torso, subsurf_levels=0, bevel_w=0.005)

    # Stern weathered watchman head + flared wide-brimmed dark-iron kettle helmet!
    bm_h = bmesh.new()
    _add_sculpted_head_features(bm_h, mat_skin=6, mat_hair=7, mat_eye_white=8, mat_eye_dark=9, mat_lip=10, scale_x=1.06, jaw_w=0.100, brow_heavy=1.2)
    _finalize_part("Head", bm_h, col, mat_list, location=(0, 0, 0.59), parent=torso, subsurf_levels=1)

    bm_helm = bmesh.new()
    helm_pts = [(0.0, 0.01, 0.205), (0.0, 0.01, 0.232), (0.0, 0.01, 0.285), (0.0, 0.01, 0.342), (0.0, 0.01, 0.382)]
    helm_rads = [(0.245, 0.255), (0.166, 0.176), (0.150, 0.160), (0.122, 0.132), (0.040, 0.044)]
    bm_add_loft_tube(bm_helm, helm_pts, helm_rads, segments=18, mat_idx=14)
    bm_add_box(bm_helm, (0.026, 0.29, 0.044), center=(0.0, 0.01, 0.355), mat_idx=14)
    _finalize_part("KettleHelm", bm_helm, col, mat_list, location=(0, 0, 0.59), parent=torso, subsurf_levels=0, bevel_w=0.004)

    # Arms + crisp non-Subsurf Halberd (Right) & Brass Watch Lantern (Left)!
    for side_name, sx in (("ArmL", -0.238), ("ArmR", 0.238)):
        bm_a = bmesh.new()
        bm_add_sphere(bm_a, 0.072, center=(0.0, 0.0, 0.0), subdivisions=2, mat_idx=0)
        bm_add_loft_tube(
            bm_a,
            [(0.0, 0.0, 0.01), (sx * 0.09, -0.01, -0.18), (sx * 0.12, -0.03, -0.37), (sx * 0.11, -0.05, -0.49)],
            [(0.070, 0.070), (0.062, 0.064), (0.058, 0.060), (0.066, 0.068)],
            segments=12,
            mat_idx=0,
        )
        bm_add_loft_tube(bm_a, [(sx * 0.11, -0.05, -0.46), (sx * 0.11, -0.06, -0.54), (sx * 0.11, -0.065, -0.60)], [(0.048, 0.042), (0.052, 0.044), (0.038, 0.028)], segments=10, mat_idx=1)
        arm_obj = _finalize_part(side_name, bm_a, col, mat_list, location=(sx, 0, 0.490), parent=torso, subsurf_levels=1)

        # Crisp beveled weapon/lantern child attached to arm (ZERO Subsurf distortion or floating spikes!)
        bm_prop = bmesh.new()
        if side_name == "ArmR":
            px, py = 0.04, -0.13
            # Continuous oak halberd shaft from ground (-0.98) up into steel socket (+1.18)
            bm_add_cylinder(bm_prop, 0.022, 0.022, 2.18, segments=10, center=(px, py, 0.10), mat_idx=12)
            # Riveted brushed-steel halberd socket, curved axe blade, top pike & rear fluke — ALL CONNECTED!
            bm_add_cylinder(bm_prop, 0.032, 0.026, 0.36, segments=10, center=(px, py, 1.06), mat_idx=3)
            # Swept medieval crescent halberd axe blade (custom crisp quad profile!)
            blade_pts = [
                (px, py - 0.02, 0.90),
                (px, py - 0.24, 0.84),
                (px, py - 0.30, 1.06),
                (px, py - 0.23, 1.24),
                (px, py - 0.02, 1.18),
            ]
            l_v = [bm_prop.verts.new((p[0] - 0.011, p[1], p[2])) for p in blade_pts]
            r_v = [bm_prop.verts.new((p[0] + 0.011, p[1], p[2])) for p in blade_pts]
            bm_prop.faces.new(l_v).material_index = 3
            bm_prop.faces.new(list(reversed(r_v))).material_index = 3
            for i in range(len(blade_pts)):
                ni = (i + 1) % len(blade_pts)
                bm_prop.faces.new((l_v[i], l_v[ni], r_v[ni], r_v[i])).material_index = 3
            # Directly attached steel spear tip & rear beak fluke
            bm_add_cylinder(bm_prop, 0.028, 0.004, 0.38, segments=6, center=(px, py, 1.40), mat_idx=3)
            bm_add_cylinder(bm_prop, 0.026, 0.004, 0.18, segments=6, center=(px, py + 0.08, 1.09), rot_euler=(-1.35, 0.0, 0.0), mat_idx=3)
            _finalize_part("WatchHalberd", bm_prop, col, mat_list, location=(0, 0, 0), parent=arm_obj, subsurf_levels=0, bevel_w=0.003)
        else:
            lx, ly, lz = -0.05, -0.09, -0.78
            bm_add_cylinder(bm_prop, 0.075, 0.086, 0.18, segments=6, center=(lx, ly, lz), mat_idx=13)
            bm_add_cylinder(bm_prop, 0.108, 0.025, 0.10, segments=6, center=(lx, ly, lz + 0.13), mat_idx=2)
            bm_add_cylinder(bm_prop, 0.094, 0.082, 0.045, segments=6, center=(lx, ly, lz - 0.105), mat_idx=2)
            bm_add_box(bm_prop, (0.022, 0.022, 0.12), center=(lx, ly, lz + 0.21), mat_idx=2)
            for i in range(6):
                ang = (i / 6.0) * math.tau
                bm_add_box(bm_prop, (0.014, 0.014, 0.19), center=(lx + math.cos(ang) * 0.084, ly + math.sin(ang) * 0.084, lz), mat_idx=2)
            _finalize_part("WatchLantern", bm_prop, col, mat_list, location=(0, 0, 0), parent=arm_obj, subsurf_levels=0, bevel_w=0.002)

    for side_name, sx in (("LegL", -0.108), ("LegR", 0.108)):
        bm_l = bmesh.new()
        _add_continuous_leg_and_boot(bm_l, mat_trouser=4, mat_boot=5, mat_cuff=1, hip_r=0.096, boot_top_z=-0.43, foot_z=-0.86)
        _finalize_part(side_name, bm_l, col, mat_list, location=(sx, 0, 0.86), parent=root, subsurf_levels=1)

    return col


# ---------------------------------------------------------------------------
# Canonical Sculpted Golden Prophecy Dragon (Obsidian-Black + Burnished Royal-Gold Filigree!)
# ---------------------------------------------------------------------------

def build_dragon_golden_3d(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Organic sculpted quadruped Golden Dragon faithful to dragon_gold_s2 & ref_characters_dragon.jpg!"""
    col = get_or_create_collection("col_dragon_golden_3d")
    root = bpy.data.objects.new("Dragon_RigRoot", None)
    link_to_collection(root, col)

    mat_list = [
        mats["dragon_obsidian"],
        mats["dragon_gold_metal"],
        mats["dragon_ember"],
        mats["dragon_horn_claw"],
        mats["dragon_wing_mem"],
    ]

    # 1. Sculpted Muscular Drake Torso (`Body` pivot at z = 0.62, front faces -Y!)
    bm_b = bmesh.new()
    body_pts = [
        (0.0, -0.58, 0.09),   # Muscular chest front overlapping neck root cleanly
        (0.0, -0.32, 0.02),   # Broad ribcage/chest
        (0.0, -0.04, 0.04),   # Mid torso
        (0.0, 0.22, 0.06),    # Athletic waist
        (0.0, 0.44, 0.04),    # Muscular pelvis/haunches
        (0.0, 0.66, 0.00),    # Tail root
    ]
    body_rads = [
        (0.24, 0.25),
        (0.34, 0.31),
        (0.29, 0.27),
        (0.22, 0.21),
        (0.27, 0.25),
        (0.18, 0.17),
    ]
    bm_add_loft_tube(bm_b, body_pts, body_rads, segments=16, mat_idx=0)

    # Muscular wing-shoulder bosses on upper back so WingL/WingR connect with ZERO gap!
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_b, 0.145, center=(sx * 0.20, -0.14, 0.21), scale=(1.15, 1.30, 0.95), subdivisions=2, mat_idx=0)
        bm_add_sphere(bm_b, 0.135, center=(sx * 0.22, -0.32, -0.04), scale=(1.0, 1.15, 1.15), subdivisions=2, mat_idx=0)
        bm_add_sphere(bm_b, 0.150, center=(sx * 0.22, 0.34, -0.02), scale=(1.0, 1.25, 1.20), subdivisions=2, mat_idx=0)

    # Segmented armored chest plates + subtle glowing golden-amber ember seams peeking cleanly between plates!
    for py, pz, pw in ((-0.46, -0.14, 0.20), (-0.31, -0.23, 0.25), (-0.14, -0.23, 0.23), (0.03, -0.20, 0.19)):
        bm_add_sphere(bm_b, pw, center=(0.0, py, pz), scale=(0.98, 0.42, 0.28), subdivisions=2, mat_idx=0)
        bm_add_loft_tube(
            bm_b,
            [(-pw * 0.78, py - 0.04, pz + 0.035), (0.0, py - 0.085, pz - 0.015), (pw * 0.78, py - 0.04, pz + 0.035)],
            [0.010, 0.018, 0.010],
            segments=6,
            mat_idx=2,
        )

    # Swept-back obsidian dorsal crest spines
    for sy, sz, sh in ((-0.34, 0.30, 0.13), (-0.15, 0.31, 0.15), (0.05, 0.29, 0.14), (0.25, 0.27, 0.12), (0.44, 0.25, 0.11)):
        bm_add_loft_tube(bm_b, [(0.0, sy, sz - 0.06), (0.0, sy + 0.07, sz + sh * 0.55), (0.0, sy + 0.14, sz + sh)], [0.034, 0.022, 0.006], segments=6, mat_idx=0)

    body = _finalize_part("Body", bm_b, col, mat_list, location=(0, 0, 0.62), parent=root, subsurf_levels=1, uv_scale=2.2)

    # 2. Graceful S-Curved Neck & Fierce Sculpted Drake Skull (`NeckHead` pivot overlapping chest smoothly!)
    bm_nh = bmesh.new()
    neck_pts = [
        (0.0, 0.12, -0.06),   # Deep overlap inside chest front
        (0.0, -0.06, 0.12),
        (0.0, -0.14, 0.34),
        (0.0, -0.19, 0.53),
        (0.0, -0.29, 0.64),
    ]
    neck_rads = [(0.22, 0.23), (0.175, 0.185), (0.145, 0.155), (0.132, 0.142), (0.142, 0.136)]
    bm_add_loft_tube(bm_nh, neck_pts, neck_rads, segments=14, mat_idx=0)
    # Subtle warm amber ember seams along throat plates
    for ny, nz in ((-0.20, 0.14), (-0.25, 0.30), (-0.28, 0.46)):
        bm_add_loft_tube(bm_nh, [(-0.088, ny, nz), (0.0, ny - 0.042, nz - 0.018), (0.088, ny, nz)], [0.008, 0.013, 0.008], segments=5, mat_idx=2)

    # Angular horned drake skull + tapered snout + lower jaw
    skull_pts = [
        (0.0, -0.21, 0.65),
        (0.0, -0.35, 0.67),
        (0.0, -0.51, 0.64),
        (0.0, -0.66, 0.62),
        (0.0, -0.74, 0.61),
    ]
    skull_rads = [(0.152, 0.136), (0.160, 0.138), (0.106, 0.095), (0.075, 0.070), (0.042, 0.040)]
    bm_add_loft_tube(bm_nh, skull_pts, skull_rads, segments=12, mat_idx=0)
    jaw_pts = [(0.0, -0.30, 0.56), (0.0, -0.49, 0.55), (0.0, -0.68, 0.56)]
    bm_add_loft_tube(bm_nh, jaw_pts, [(0.110, 0.058), (0.080, 0.046), (0.044, 0.032)], segments=10, mat_idx=0)

    # Fierce glowing amber eyes + heavy brow ridges + curved horns + cheek frills
    for sx in (-1.0, 1.0):
        bm_add_sphere(bm_nh, 0.035, center=(sx * 0.118, -0.425, 0.682), scale=(0.68, 1.24, 0.72), subdivisions=2, mat_idx=2)
        bm_add_loft_tube(
            bm_nh,
            [(sx * 0.078, -0.49, 0.715), (sx * 0.132, -0.42, 0.735), (sx * 0.142, -0.30, 0.730)],
            [0.024, 0.030, 0.024],
            segments=6,
            mat_idx=0,
        )
        horn_pts = [
            (sx * 0.098, -0.28, 0.73),
            (sx * 0.152, -0.15, 0.84),
            (sx * 0.195, -0.01, 0.96),
            (sx * 0.210, 0.08, 1.08),
        ]
        bm_add_loft_tube(bm_nh, horn_pts, [0.046, 0.035, 0.022, 0.007], segments=8, mat_idx=3)
        frill_pts = [(sx * 0.130, -0.28, 0.63), (sx * 0.205, -0.17, 0.66), (sx * 0.260, -0.09, 0.69)]
        bm_add_loft_tube(bm_nh, frill_pts, [0.030, 0.020, 0.006], segments=6, mat_idx=3)

    nh_obj = _finalize_part("NeckHead", bm_nh, col, mat_list, location=(0, -0.46, 0.08), parent=body, subsurf_levels=1, uv_scale=2.4)

    # Crisp beveled ROYAL-GOLD FOREHEAD DIAMOND CREST sitting proudly on the drake's brow!
    bm_crest = bmesh.new()
    diamond_v = [
        bm_crest.verts.new((0.0, -0.52, 0.755)),   # Front tip
        bm_crest.verts.new((-0.052, -0.40, 0.768)),# Left corner
        bm_crest.verts.new((0.0, -0.27, 0.785)),   # Back tip
        bm_crest.verts.new((0.052, -0.40, 0.768)), # Right corner
        bm_crest.verts.new((0.0, -0.40, 0.818)),   # Raised ridge apex
        bm_crest.verts.new((0.0, -0.40, 0.725)),   # Embedded base
    ]
    for f_ids in ((0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)):
        bm_crest.faces.new([diamond_v[k] for k in f_ids]).material_index = 1
    _finalize_part("ForeheadDiamond", bm_crest, col, mat_list, location=(0, 0, 0), parent=nh_obj, subsurf_levels=0, bevel_w=0.003)

    # 3. Seamless Swept Scalloped Bat-Wings with BURNISHED ROYAL-GOLD LEADING SPARS (`WingL`, `WingR`!)
    # Pivot tucked directly inside the shoulder boss (sx * 0.16) so ZERO gap from front or side!
    for wname, sx in (("WingL", -1.0), ("WingR", 1.0)):
        bm_w = bmesh.new()
        shoulder = Vector((-sx * 0.04, 0.0, 0.0))   # Embedded 4cm inside back shoulder boss!
        elbow = Vector((sx * 0.44, 0.08, 0.22))
        wrist = Vector((sx * 0.94, -0.10, 0.50))
        tip1 = Vector((sx * 1.84, 0.12, 0.60))
        tip2 = Vector((sx * 1.64, 0.62, 0.30))
        tip3 = Vector((sx * 1.18, 0.76, 0.15))
        tip4 = Vector((sx * 0.66, 0.72, 0.05))
        body_root = Vector((sx * 0.02, 0.56, -0.06))

        # Obsidian wing arm
        bm_add_loft_tube(bm_w, [tuple(shoulder), tuple(elbow), tuple(wrist)], [0.068, 0.052, 0.044], segments=10, mat_idx=0)
        # Prominent burnished ROYAL-GOLD leading edge spar & outer wing blade!
        bm_add_loft_tube(
            bm_w,
            [
                tuple(shoulder + Vector((0, -0.02, 0.032))),
                tuple(elbow + Vector((0, -0.02, 0.034))),
                tuple(wrist + Vector((0, -0.02, 0.028))),
                tuple(wrist.lerp(tip1, 0.55) + Vector((0, -0.01, 0.02))),
                tuple(tip1),
            ],
            [0.038, 0.035, 0.034, 0.024, 0.010],
            segments=8,
            mat_idx=1,
        )
        # Gold thumb claw spur at wrist joint
        bm_add_loft_tube(bm_w, [tuple(wrist), tuple(wrist + Vector((sx * 0.06, -0.15, 0.12)))], [0.024, 0.005], segments=6, mat_idx=1)

        # Slender royal-gold radiating finger ribs
        for tip_v in (tip2, tip3, tip4):
            mid_f = wrist.lerp(tip_v, 0.52) + Vector((0.0, 0.0, 0.06))
            bm_add_loft_tube(bm_w, [tuple(wrist), tuple(mid_f), tuple(tip_v)], [0.024, 0.016, 0.008], segments=6, mat_idx=1)

        # Crisp arched scalloped bat-wing membrane quads (non-Subsurf so trailing scallops stay razor-crisp!)
        def _add_wing_bay(p_root: Vector, p_a: Vector, p_b: Vector) -> None:
            mid_a = p_root.lerp(p_a, 0.52) + Vector((0, 0, 0.055))
            mid_b = p_root.lerp(p_b, 0.52) + Vector((0, 0, 0.055))
            # Smooth 3-point scalloped curve along trailing edge
            sc_l = p_a.lerp(p_b, 0.25) * 0.90 + p_root * 0.10 + Vector((0, 0, 0.03))
            sc_m = p_a.lerp(p_b, 0.50) * 0.84 + p_root * 0.16 + Vector((0, 0, 0.02))
            sc_r = p_a.lerp(p_b, 0.75) * 0.90 + p_root * 0.10 + Vector((0, 0, 0.03))
            vr = bm_w.verts.new(p_root)
            vma = bm_w.verts.new(mid_a)
            vmb = bm_w.verts.new(mid_b)
            va = bm_w.verts.new(p_a)
            vb = bm_w.verts.new(p_b)
            vsl = bm_w.verts.new(sc_l)
            vsm = bm_w.verts.new(sc_m)
            vsr = bm_w.verts.new(sc_r)
            tris = [
                (vr, vma, vmb),
                (vma, va, vsl), (vma, vsl, vsm), (vma, vsm, vmb),
                (vmb, vsm, vsr), (vmb, vsr, vb),
            ]
            for tv in tris:
                try:
                    bm_w.faces.new(tv if sx > 0 else tuple(reversed(tv))).material_index = 4
                except ValueError:
                    pass

        _add_wing_bay(wrist, tip1, tip2)
        _add_wing_bay(wrist, tip2, tip3)
        _add_wing_bay(wrist, tip3, tip4)
        _add_wing_bay(elbow, tip4, body_root)
        try:
            vs, ve, vw, vb = bm_w.verts.new(shoulder), bm_w.verts.new(elbow), bm_w.verts.new(wrist), bm_w.verts.new(body_root)
            bm_w.faces.new((vs, ve, vb) if sx > 0 else (vb, ve, vs)).material_index = 4
            bm_w.faces.new((ve, vw, bm_w.verts.new(tip4)) if sx > 0 else (bm_w.verts.new(tip4), vw, ve)).material_index = 4
        except ValueError:
            pass

        _finalize_part(wname, bm_w, col, mat_list, location=(sx * 0.16, -0.14, 0.20), parent=body, subsurf_levels=0, bevel_w=0.0, uv_scale=1.8, recalc_normals=False)

    # 4. Sinuous Tapering Tail (`Tail1` -> `Tail2` + Sculpted Royal-Gold Tail Spade!)
    bm_t1 = bmesh.new()
    bm_add_loft_tube(
        bm_t1,
        [(0, -0.06, 0.0), (0, 0.22, -0.02), (0, 0.48, -0.05), (0, 0.74, -0.04)],
        [(0.17, 0.16), (0.135, 0.125), (0.105, 0.098), (0.085, 0.080)],
        segments=12,
        mat_idx=0,
    )
    for ty in (0.14, 0.34, 0.54):
        bm_add_loft_tube(bm_t1, [(0, ty, 0.08), (0, ty + 0.08, 0.15)], [0.022, 0.005], segments=5, mat_idx=0)
    t1 = _finalize_part("Tail1", bm_t1, col, mat_list, location=(0, 0.54, 0.02), parent=body, subsurf_levels=1, uv_scale=2.2)

    bm_t2 = bmesh.new()
    bm_add_loft_tube(
        bm_t2,
        [(0, -0.04, 0.0), (0, 0.26, 0.01), (0, 0.54, 0.04), (0, 0.80, 0.06)],
        [(0.085, 0.080), (0.064, 0.060), (0.044, 0.040), (0.022, 0.020)],
        segments=12,
        mat_idx=0,
    )
    bm_add_loft_tube(
        bm_t2,
        [(0, 0.70, 0.055), (0, 0.84, 0.065), (0, 1.00, 0.072), (0, 1.14, 0.076)],
        [(0.034, 0.018), (0.150, 0.028), (0.095, 0.022), (0.012, 0.010)],
        segments=8,
        mat_idx=1,
    )
    _finalize_part("Tail2", bm_t2, col, mat_list, location=(0, 0.68, -0.04), parent=t1, subsurf_levels=1, uv_scale=2.2)

    # 5. Four Sculpted Digitigrade Dragon Limbs with Curved Dark-Steel Talons
    leg_specs = [
        ("LegFL", -0.24, -0.32, True),
        ("LegFR", 0.24, -0.32, True),
        ("LegBL", -0.24, 0.34, False),
        ("LegBR", 0.24, 0.34, False),
    ]
    for lname, lx, ly, is_front in leg_specs:
        bm_leg = bmesh.new()
        sx = -1.0 if lx < 0 else 1.0
        if is_front:
            l_pts = [(0.0, 0.0, 0.08), (sx * 0.05, 0.06, -0.18), (sx * 0.04, -0.02, -0.36), (sx * 0.03, -0.06, -0.50)]
            l_rads = [(0.120, 0.130), (0.084, 0.090), (0.064, 0.068), (0.068, 0.078)]
        else:
            l_pts = [(0.0, 0.0, 0.10), (sx * 0.06, -0.06, -0.16), (sx * 0.05, 0.10, -0.34), (sx * 0.04, -0.02, -0.50)]
            l_rads = [(0.140, 0.150), (0.098, 0.108), (0.066, 0.072), (0.068, 0.078)]
        bm_add_loft_tube(bm_leg, l_pts, l_rads, segments=12, mat_idx=0)
        fx, fy, fz = l_pts[-1]
        for tx_off, ty_off in ((-0.058, -0.095), (0.0, -0.125), (0.058, -0.095)):
            toe_pts = [(fx + tx_off * 0.4, fy, fz), (fx + tx_off, fy + ty_off, fz - 0.02), (fx + tx_off * 1.25, fy + ty_off * 1.45, fz - 0.045)]
            bm_add_loft_tube(bm_leg, toe_pts, [0.028, 0.022, 0.005], segments=6, mat_idx=3)
        _finalize_part(lname, bm_leg, col, mat_list, location=(lx, ly, -0.05), parent=body, subsurf_levels=1, uv_scale=2.4)

    return col


BUILDERS = {
    "physics_crate": build_physics_crate,
    "physics_barrel": build_physics_barrel,
    "powder_keg": build_powder_keg,
    "char_boy_3d": build_char_boy_3d,
    "char_villager_3d": build_char_villager_3d,
    "char_watchman_3d": build_char_watchman_3d,
    "dragon_golden_3d": build_dragon_golden_3d,
}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--render-dir", default=".tmp/renders/chars_v3")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=os.path.join(out_dir, "textures"), size=1024, force=False)

    qa_renders = {"char_boy_3d", "char_villager_3d", "char_watchman_3d", "dragon_golden_3d"}

    for name, fn in BUILDERS.items():
        clear_scene()
        mats = _create_prop_char_materials(tex_paths)
        col = fn(mats)
        bake_collection_vertex_ao(
            col,
            samples=18,
            max_dist=0.95,
            min_ao=0.50,
            ground_contact_height=0.20,
            ground_contact_strength=0.18,
            apply_mods=True,
        )
        if name in qa_renders:
            setup_temp_studio_and_render(col, render_dir, f"{name}_qa", views=["front", "iso_34"])
        metrics = export_collection_glb(col, os.path.join(out_dir, f"{name}.glb"))
        print(f"[EXPORTED] {metrics}")


if __name__ == "__main__":
    main()
