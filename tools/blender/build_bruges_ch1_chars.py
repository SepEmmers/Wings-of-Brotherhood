"""Blender 4.5 Distinct Rigged Character Builder for Chapter 1: Port of Bruges.

Reuses the exact sculpted anatomy, 20-bone humanoid armature, smooth capsule weights, and
10 baked NLA animation clips from `build_village_chars_rigged.py` to build distinct,
unmistakable Chapter 1 characters:
  - `char_willem_3d.glb`           — Uncle Willem (older bearded dockworker, slate wool vest)
  - `char_hendrick_3d.glb`         — Shipmaster Hendrik (navy mariner greatcoat, knit cap, beard)
  - `char_vos_3d.glb`              — Quartermaster Vos (russet tunic, leather tally apron, cap)
  - `char_baker_3d.glb`            — Baker Pieter (warm brown shirt, white baker's cap & apron)
  - `char_dockhand_3d.glb`         — Flemish Dockhands Jan & Piet (sturdy wool tunic & work cap)
  - `char_clara_3d.glb`            — Clara (plum-rose Ropewalk dress, ivory shawl, white coif)
  - `char_inquisitor_3d.glb`       — Church Inquisitor (crimson-black cassock, tall iron cross, hood)
  - `char_anna_3d.glb`             — Captain Anna (forest-emerald Brotherhood flight coat & cape)
  - `char_brotherhood_rider_3d.glb`— Hooded Brotherhood Rider (moss-grey hooded cloak, dark leather)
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

import build_village_chars_rigged as base_chars
from blender_kit_utils import (
    bake_all_modifiers,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_loft_tube,
    bm_add_sphere,
    clear_scene,
    get_or_create_collection,
    make_mesh_object,
    uv_box_project,
)
from blender_rig_utils import assign_smooth_bone_weights, export_rigged_collection_glb
from pbr_textures import generate_all_textures, make_pbr_material


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (_lin(r), _lin(g), _lin(b), a)


def _extra_mats(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    m = base_chars._create_char_materials(tex_paths)
    m.update({
        "navy_wool": make_pbr_material("Mat_CH1_NavyWool", tex_paths["cloth_slate_wool"], base_color=_srgb(0.16, 0.22, 0.34), roughness=0.88),
        "russet_wool": make_pbr_material("Mat_CH1_RussetWool", tex_paths["cloth_burgundy_wool"], base_color=_srgb(0.46, 0.24, 0.16), roughness=0.88),
        "brown_tunic": make_pbr_material("Mat_CH1_BrownTunic", tex_paths["cloth_slate_wool"], base_color=_srgb(0.38, 0.29, 0.22), roughness=0.90),
        "dock_tunic": make_pbr_material("Mat_CH1_DockTunic", tex_paths["cloth_linen_cream"], base_color=_srgb(0.42, 0.48, 0.38), roughness=0.90),
        "plum_dress": make_pbr_material("Mat_CH1_PlumDress", tex_paths["cloth_burgundy_wool"], base_color=_srgb(0.44, 0.22, 0.34), roughness=0.86),
        "emerald_coat": make_pbr_material("Mat_CH1_EmeraldCoat", tex_paths["cloth_sage_wool"], base_color=_srgb(0.14, 0.30, 0.20), roughness=0.82),
        "moss_cloak": make_pbr_material("Mat_CH1_MossCloak", tex_paths["cloth_slate_wool"], base_color=_srgb(0.18, 0.23, 0.20), roughness=0.92),
        "cassock_dark": make_pbr_material("Mat_CH1_CassockDark", tex_paths["cloth_slate_wool"], base_color=_srgb(0.12, 0.08, 0.10), roughness=0.90),
        "crimson_stole": make_pbr_material("Mat_CH1_CrimsonStole", tex_paths["cloth_crimson_wool"], base_color=_srgb(0.56, 0.12, 0.14), roughness=0.84),
        "hair_grey": make_pbr_material("Mat_CH1_HairGrey", tex_paths["hair_dark_strands"], base_color=_srgb(0.56, 0.56, 0.54), roughness=0.78),
        "hair_auburn": make_pbr_material("Mat_CH1_HairAuburn", tex_paths["hair_brown_short"], base_color=_srgb(0.42, 0.20, 0.12), roughness=0.76),
    })
    return m


def _build_male_archetype(
    char_name: str,
    mats: dict[str, bpy.types.Material],
    *,
    coat_mat: bpy.types.Material,
    shirt_mat: bpy.types.Material,
    trouser_mat: bpy.types.Material,
    hair_mat: bpy.types.Material,
    apron_mat: bpy.types.Material | None = None,
    cap_style: str = "none",  # none, sailor, flat, baker, hood
    cap_mat: bpy.types.Material | None = None,
    has_beard: bool = False,
    long_coat: bool = False,
    chest_scale: float = 1.0,
    is_tall: bool = False,
    has_cross: bool = False,
    has_stole: bool = False,
    stole_mat: bpy.types.Material | None = None,
) -> bpy.types.Collection:
    col = get_or_create_collection(f"col_{char_name}")
    mat_list = [
        coat_mat,                    # 0 coat/tunic
        shirt_mat,                   # 1 undertunic / collar / sleeves
        trouser_mat,                 # 2 trousers
        mats["leather_brown"],       # 3 belt / straps
        mats["leather_boot"],        # 4 boots
        mats["brass"],               # 5 buckle / cross
        mats["skin"],                # 6 skin
        mats["skin_shadow"],         # 7 blush
        mats["skin_lip"],            # 8 lip
        mats["eye_white"],           # 9 sclera
        mats["eye_iris"],            # 10 iris
        mats["eye_pupil"],           # 11 pupil
        hair_mat,                    # 12 hair / beard
        apron_mat or shirt_mat,      # 13 apron
        cap_mat or coat_mat,         # 14 cap / hood
        stole_mat or mats["brass"],  # 15 stole / sash
    ]

    bm = bmesh.new()
    cs = chest_scale
    hs = 1.04 if is_tall else 1.0

    # Broad sculpted male torso
    torso_rings = [
        base_chars._ellipse_ring(0.0, 0.006, 0.90 * hs, 0.165 * cs, 0.122 * cs, 16),
        base_chars._ellipse_ring(0.0, 0.004, 1.05 * hs, 0.156 * cs, 0.116 * cs, 16),
        base_chars._ellipse_ring(0.0, -0.005, 1.22 * hs, 0.188 * cs, 0.136 * cs, 16, front_bulge=0.10),
        base_chars._ellipse_ring(0.0, -0.006, 1.37 * hs, 0.214 * cs, 0.136 * cs, 16, front_bulge=0.10),
        base_chars._ellipse_ring(0.0, 0.000, 1.45 * hs, 0.212 * cs, 0.118 * cs, 16, back_flatten=0.06),
        base_chars._ellipse_ring(0.0, 0.004, 1.50 * hs, 0.134 * cs, 0.096 * cs, 16),
        base_chars._ellipse_ring(0.0, 0.004, 1.53 * hs, 0.078, 0.076, 16),
    ]
    base_chars._add_shaped_loft(bm, torso_rings, mat_idx=0, cap_start=True, cap_end=True)

    # Cream shirt collar peeking cleanly above coat
    base_chars.bm_add_loft_tube(
        bm,
        [
            ((0.0, -0.076, 1.50 * hs), 0.048, 0.022),
            ((0.0, -0.122, 1.41 * hs), 0.046, 0.020),
            ((0.0, -0.136, 1.31 * hs), 0.026, 0.014),
        ],
        segments=10,
        mat_idx=1,
    )

    # Optional Inquisition crimson stole + pectoral brass cross
    if has_stole:
        for sx in (-1.0, 1.0):
            bm_add_box(bm, (0.062, 0.026, 0.88 * hs), center=(sx * 0.072, -0.132 * cs, 1.02 * hs), mat_idx=15)
    if has_cross:
        bm_add_box(bm, (0.024, 0.016, 0.14), center=(0.0, -0.152 * cs, 1.31 * hs), mat_idx=5)
        bm_add_box(bm, (0.088, 0.016, 0.022), center=(0.0, -0.152 * cs, 1.34 * hs), mat_idx=5)

    # Skirt / long coat or cassock
    if long_coat:
        coat_rings = [
            base_chars._ellipse_ring(0.0, 0.008, 1.02 * hs, 0.172 * cs, 0.128 * cs, 18),
            base_chars._ellipse_ring(0.0, 0.010, 0.72 * hs, 0.214 * cs, 0.162 * cs, 18),
            base_chars._ellipse_ring(0.0, 0.014, 0.42 * hs, 0.252 * cs, 0.194 * cs, 18),
            base_chars._ellipse_ring(0.0, 0.016, 0.18 * hs, 0.278 * cs, 0.218 * cs, 18),
        ]
        base_chars._add_shaped_loft(bm, coat_rings, mat_idx=0, cap_start=False, cap_end=False)
    else:
        for sx in (-1.0, 1.0):
            bm_add_box(bm, (0.145 * cs, 0.18 * cs, 0.26), center=(sx * 0.102 * cs, 0.02, 0.78 * hs), rot_euler=(0.04, -sx * 0.06, 0.0), mat_idx=0)
        bm_add_box(bm, (0.31 * cs, 0.05, 0.28), center=(0.0, 0.125 * cs, 0.78 * hs), rot_euler=(-0.08, 0.0, 0.0), mat_idx=0)

    # Optional Baker / Quartermaster apron
    if apron_mat is not None:
        apron_rings = [
            base_chars._ellipse_ring(0.0, -0.020, 1.06 * hs, 0.164 * cs, 0.126 * cs, 14),
            base_chars._ellipse_ring(0.0, -0.028, 0.80 * hs, 0.186 * cs, 0.144 * cs, 14),
            base_chars._ellipse_ring(0.0, -0.032, 0.56 * hs, 0.198 * cs, 0.152 * cs, 14),
        ]
        base_chars._add_shaped_loft(bm, apron_rings, mat_idx=13, cap_start=False, cap_end=False)

    # Heavy leather belt + brass buckle
    base_chars._add_shaped_loft(
        bm,
        [
            base_chars._ellipse_ring(0.0, 0.004, 0.99 * hs, 0.172 * cs, 0.132 * cs, 16),
            base_chars._ellipse_ring(0.0, 0.004, 1.06 * hs, 0.170 * cs, 0.130 * cs, 16),
        ],
        mat_idx=3,
        cap_start=False,
        cap_end=False,
    )
    bm_add_box(bm, (0.074, 0.034, 0.068), center=(0.0, -0.134 * cs, 1.025 * hs), mat_idx=5)

    # A-pose arms & hands
    sh_x, sh_z = 0.196 * cs, 1.41 * hs
    el_l = Vector((0.376 * cs, 0.022, 1.21 * hs))
    wr_l = Vector((0.520 * cs, -0.022, 1.02 * hs))
    ht_l = Vector((0.582 * cs, -0.044, 0.94 * hs))
    for sx in (1.0, -1.0):
        base_chars._add_apose_arm_and_hand(
            bm, sx,
            Vector((sx * sh_x, 0.005, sh_z)),
            Vector((sx * el_l.x, el_l.y, el_l.z)),
            Vector((sx * wr_l.x, wr_l.y, wr_l.z)),
            Vector((sx * ht_l.x, ht_l.y, ht_l.z)),
            r_deltoid=0.070, r_elbow=0.055, r_wrist=0.043,
            m_sleeve=0 if apron_mat is None else 1, m_cuff=3, m_skin=6,
        )

    # Legs & cuffed riding/work boots
    leg_x = 0.102
    for sx in (1.0, -1.0):
        base_chars._add_sculpted_leg_and_boot(
            bm, sx * leg_x, hip_z=0.90 * hs, knee_z=0.50 * hs, ankle_z=0.12,
            r_thigh=0.084, r_knee=0.064, r_calf=0.060,
            m_trouser=2, m_boot=4, m_cuff=3,
        )

    # Head & face
    head_z = 1.66 * hs
    base_chars._add_sculpted_head_and_face(
        bm, neck_z=1.52 * hs, head_z=head_z, scale=1.02,
        m_skin=6, m_blush=7, m_lip=8, m_eye_w=9, m_iris=10, m_pupil=11, m_hair=12,
        hair_style="watchman_short",
    )

    if has_beard:
        beard_rings = [
            base_chars._ellipse_ring(0.0, -0.050, head_z - 0.135, 0.064, 0.056, 12),
            base_chars._ellipse_ring(0.0, -0.048, head_z - 0.078, 0.092, 0.078, 12),
            base_chars._ellipse_ring(0.0, -0.022, head_z - 0.028, 0.098, 0.082, 12),
        ]
        base_chars._add_shaped_loft(bm, beard_rings, mat_idx=12, cap_start=True, cap_end=False)

    # Distinct medieval headgear
    if cap_style == "sailor":
        cap_rings = [
            base_chars._ellipse_ring(0.0, 0.008, head_z + 0.042, 0.118, 0.130, 16),
            base_chars._ellipse_ring(0.0, 0.012, head_z + 0.102, 0.126, 0.138, 16),
            base_chars._ellipse_ring(0.0, 0.018, head_z + 0.145, 0.086, 0.098, 16),
        ]
        base_chars._add_shaped_loft(bm, cap_rings, mat_idx=14, cap_start=False, cap_end=True)
    elif cap_style == "flat":
        cap_rings = [
            base_chars._ellipse_ring(0.0, 0.005, head_z + 0.036, 0.126, 0.138, 16),
            base_chars._ellipse_ring(0.0, 0.005, head_z + 0.085, 0.162, 0.172, 16),
            base_chars._ellipse_ring(0.0, 0.008, head_z + 0.138, 0.132, 0.140, 16),
            base_chars._ellipse_ring(0.0, 0.008, head_z + 0.156, 0.068, 0.072, 16),
        ]
        base_chars._add_shaped_loft(bm, cap_rings, mat_idx=14, cap_start=False, cap_end=True)
    elif cap_style == "baker":
        cap_rings = [
            base_chars._ellipse_ring(0.0, 0.004, head_z + 0.048, 0.118, 0.128, 16),
            base_chars._ellipse_ring(0.0, 0.008, head_z + 0.120, 0.158, 0.168, 16),
            base_chars._ellipse_ring(0.0, 0.010, head_z + 0.188, 0.132, 0.140, 16),
        ]
        base_chars._add_shaped_loft(bm, cap_rings, mat_idx=14, cap_start=False, cap_end=True)
    elif cap_style == "hood":
        hood_rings = [
            base_chars._ellipse_ring(0.0, 0.012, head_z - 0.12, 0.155, 0.155, 16),
            base_chars._ellipse_ring(0.0, 0.014, head_z + 0.02, 0.146, 0.162, 16),
            base_chars._ellipse_ring(0.0, 0.036, head_z + 0.13, 0.132, 0.156, 16),
            base_chars._ellipse_ring(0.0, 0.098, head_z + 0.16, 0.064, 0.072, 16),
        ]
        base_chars._add_shaped_loft(bm, hood_rings, mat_idx=14, cap_start=False, cap_end=True)
        # Shoulder capelet mantle
        cape_rings = [
            base_chars._ellipse_ring(0.0, 0.006, 1.50 * hs, 0.152, 0.122, 16),
            base_chars._ellipse_ring(0.0, 0.018, 1.32 * hs, 0.256 * cs, 0.194 * cs, 16),
            base_chars._ellipse_ring(0.0, 0.028, 1.18 * hs, 0.278 * cs, 0.212 * cs, 16),
        ]
        base_chars._add_shaped_loft(bm, cape_rings, mat_idx=14, cap_start=False, cap_end=False)

    obj = make_mesh_object(f"{char_name}_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 1.8)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    bake_collection_vertex_ao(col, samples=12, max_dist=0.55, min_ao=0.56, ground_contact_height=0.14, ground_contact_strength=0.15, apply_mods=False)

    dims = {
        "hip_z": 0.92 * hs, "waist_z": 1.06 * hs, "chest_z": 1.28 * hs, "neck_z": 1.50 * hs, "head_z": head_z,
        "sh_x": sh_x, "sh_z": sh_z, "el_pos_l": el_l, "wr_pos_l": wr_l, "hand_tip_l": ht_l,
        "leg_x": leg_x, "knee_z": 0.50 * hs, "ankle_z": 0.12, "has_skirt": long_coat,
    }
    arm_obj, capsules = base_chars._build_humanoid_armature_and_capsules(f"{char_name}Rig", col, dims)
    rigid_map = {8: "Head", 9: "Head", 10: "Head", 11: "Head", 12: "Head"}
    def head_rule(co: Vector, mi: int) -> dict[str, float] | None:
        if mi == 14 and co.z > 1.55 * hs:
            return {"Head": 1.0}
        return None
    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, rigid_material_map=rigid_map, custom_vertex_rule=head_rule)
    base_chars._bake_humanoid_animations(arm_obj, is_watchman=False, char_role=char_name)
    return col


def _build_clara_or_anna(char_name: str, mats: dict[str, bpy.types.Material], is_anna: bool) -> bpy.types.Collection:
    col = get_or_create_collection(f"col_{char_name}")
    if is_anna:
        # Captain Anna: poised Brotherhood rider in forest-emerald flight coat, leather baldric & shoulder cape
        return _build_male_archetype(
            char_name, mats,
            coat_mat=mats["emerald_coat"],
            shirt_mat=mats["linen_cream"],
            trouser_mat=mats["leather_boot"],
            hair_mat=mats["hair_chestnut"],
            cap_style="none",
            has_beard=False,
            long_coat=True,
            chest_scale=0.90,
            is_tall=False,
            has_stole=False,
        )
    # Clara: refined Ropewalk spinner dress (warm plum bodice, ivory shawl, cream apron, white Flemish coif)
    orig_burg = mats["villager_dress"]
    mats_copy = dict(mats)
    mats_copy["villager_dress"] = mats["plum_dress"]
    built = base_chars.build_char_villager(mats_copy)
    built.name = f"col_{char_name}"
    for o in built.objects:
        if o.type == "MESH" and o.name.startswith("char_villager"):
            o.name = o.name.replace("char_villager", char_name)
    mats["villager_dress"] = orig_burg
    return built


BUILDERS = {
    "char_willem_3d": lambda m: _build_male_archetype(
        "char_willem_3d", m,
        coat_mat=m["trouser_slate"], shirt_mat=m["linen_cream"], trouser_mat=m["brown_tunic"],
        hair_mat=m["hair_grey"], cap_style="flat", cap_mat=m["trouser_slate"], has_beard=True, chest_scale=1.05,
    ),
    "char_hendrick_3d": lambda m: _build_male_archetype(
        "char_hendrick_3d", m,
        coat_mat=m["navy_wool"], shirt_mat=m["crimson_stole"], trouser_mat=m["trouser_slate"],
        hair_mat=m["hair_grey"], cap_style="sailor", cap_mat=m["navy_wool"], has_beard=True, long_coat=True, chest_scale=1.06,
    ),
    "char_vos_3d": lambda m: _build_male_archetype(
        "char_vos_3d", m,
        coat_mat=m["russet_wool"], shirt_mat=m["linen_cream"], trouser_mat=m["trouser_slate"],
        hair_mat=m["hair_auburn"], apron_mat=m["leather_brown"], cap_style="flat", cap_mat=m["brown_tunic"], has_beard=True, chest_scale=1.10,
    ),
    "char_baker_3d": lambda m: _build_male_archetype(
        "char_baker_3d", m,
        coat_mat=m["brown_tunic"], shirt_mat=m["linen_cream"], trouser_mat=m["trouser_slate"],
        hair_mat=m["hair_chestnut"], apron_mat=m["linen_cream"], cap_style="baker", cap_mat=m["linen_cream"], has_beard=False, chest_scale=1.12,
    ),
    "char_dockhand_3d": lambda m: _build_male_archetype(
        "char_dockhand_3d", m,
        coat_mat=m["dock_tunic"], shirt_mat=m["linen_cream"], trouser_mat=m["trouser_slate"],
        hair_mat=m["hair_chestnut"], cap_style="sailor", cap_mat=m["brown_tunic"], has_beard=False, chest_scale=1.02,
    ),
    "char_clara_3d": lambda m: _build_clara_or_anna("char_clara_3d", m, is_anna=False),
    "char_inquisitor_3d": lambda m: _build_male_archetype(
        "char_inquisitor_3d", m,
        coat_mat=m["cassock_dark"], shirt_mat=m["linen_cream"], trouser_mat=m["cassock_dark"],
        hair_mat=m["hair_dark"], cap_style="hood", cap_mat=m["cassock_dark"], has_beard=True,
        long_coat=True, is_tall=True, has_cross=True, has_stole=True, stole_mat=m["crimson_stole"],
    ),
    "char_anna_3d": lambda m: _build_clara_or_anna("char_anna_3d", m, is_anna=True),
    "char_brotherhood_rider_3d": lambda m: _build_male_archetype(
        "char_brotherhood_rider_3d", m,
        coat_mat=m["moss_cloak"], shirt_mat=m["leather_brown"], trouser_mat=m["leather_boot"],
        hair_mat=m["hair_dark"], cap_style="hood", cap_mat=m["moss_cloak"], has_beard=False, long_coat=True, chest_scale=1.02,
    ),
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
        mats = _extra_mats(tex_paths)
        col = fn(mats)
        out_path = os.path.join(out_dir, f"{name}.glb")
        metrics = export_rigged_collection_glb(col, out_path)
        print(f"[EXPORTED_CH1_CHAR] {name}: {metrics}")


if __name__ == "__main__":
    main()
