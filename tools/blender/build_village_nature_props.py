"""Builds stylized semi-realistic medieval nature, canal, and horizon assets for the Full-3D Village PoC.

Assets exported to `assets/models/village_poc/`:
  1. stylized_oak_tree.glb   — Gnarled lofted multi-branch oak + ~136 curved alpha leaf-cluster cards + radial normals!
  2. stylized_bush.glb       — Airy flowering woodland hedgerow shrub with alpha leaf cards + radial normals
  3. wooden_rowboat.glb      — Clinker-planked Flemish canal skiff with curved ribs, thwarts, oars & stub mast
  4. tavern_table_bench.glb  — Rustic oak tavern table + benches + pewter/oak tankards with BVH vertex AO
  5. bunting_garland.glb     — Catenary medieval cloth bunting rope strung between village facades
  6. distant_church_spire.glb — Iconic medieval Flanders stone village church nave & Gothic slate spire for horizon

Run via:
  blender --background --python tools/blender/build_village_nature_props.py
"""

from __future__ import annotations

import math
import os
import random
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import bmesh
import bpy
from mathutils import Vector

from pbr_textures import generate_all_textures, make_pbr_material
from blender_kit_utils import (
    apply_bevel_and_normals,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_leaf_card,
    bm_add_loft_tube,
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

TEX_DIR = os.path.join(PROJECT_ROOT, ".tmp", "textures")
GODOT_TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "village_poc", "textures")
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "village_poc")
RENDER_DIR = os.path.join(PROJECT_ROOT, ".tmp", "renders", "nature_v2")


def _get_mats(tex: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "bark": make_pbr_material("Mat_Oak_Bark", tex["oak_bark"], roughness=0.88, normal_strength=1.15),
        "oak": make_pbr_material("Mat_Oak_Timber", tex["oak_timber"], roughness=0.76, normal_strength=0.95),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex["iron_dark"], metallic=0.78, roughness=0.40, normal_strength=0.85),
        "stone": make_pbr_material("Mat_Stone_Masonry", tex["stone_masonry"], roughness=0.86, normal_strength=1.0),
        "slate": make_pbr_material("Mat_Slate_Roof", tex["slate_roof"], roughness=0.68, normal_strength=0.95),
        "brick": make_pbr_material("Mat_Flemish_Brick", tex["brick_flemish"], roughness=0.84, normal_strength=1.0),
        "leaf_oak": make_pbr_material(
            "Mat_Foliage_OakCards",
            tex["leaf_cluster_oak"],
            roughness=0.74,
            normal_strength=0.65,
            alpha_clip=True,
            alpha_threshold=0.45,
            double_sided=True,
            use_vertex_ao=True,
        ),
        "leaf_ivy": make_pbr_material(
            "Mat_Foliage_IvyCards",
            tex["leaf_cluster_ivy"],
            roughness=0.72,
            normal_strength=0.65,
            alpha_clip=True,
            alpha_threshold=0.45,
            double_sided=True,
            use_vertex_ao=True,
        ),
        "cloth_red": make_pbr_material("Mat_Bunting_Crimson", None, base_color=(0.56, 0.14, 0.13, 1.0), roughness=0.86, double_sided=True),
        "cloth_gold": make_pbr_material("Mat_Bunting_Ochre", None, base_color=(0.74, 0.56, 0.22, 1.0), roughness=0.86, double_sided=True),
        "cloth_cream": make_pbr_material("Mat_Bunting_Linen", None, base_color=(0.78, 0.72, 0.58, 1.0), roughness=0.88, double_sided=True),
        "cloth_green": make_pbr_material("Mat_Bunting_Forest", None, base_color=(0.16, 0.34, 0.20, 1.0), roughness=0.86, double_sided=True),
        "rope": make_pbr_material("Mat_Hemp_Rope", None, base_color=(0.48, 0.39, 0.25, 1.0), roughness=0.92),
        "flower_gold": make_pbr_material("Mat_Wildflower_Gold", None, base_color=(0.88, 0.72, 0.24, 1.0), roughness=0.75),
    }


def _finalize_and_export(
    col: bpy.types.Collection,
    asset_name: str,
    render_qa: bool = False,
    ao_exclude: set[str] | None = None,
    do_ao: bool = True,
) -> dict[str, object]:
    if do_ao:
        bake_collection_vertex_ao(col, samples=18, max_dist=1.8, min_ao=0.38, exclude_names=ao_exclude)
    if render_qa:
        setup_temp_studio_and_render(col, RENDER_DIR, f"{asset_name}_qa", views=["front", "iso_34"])
    out_path = os.path.join(OUT_DIR, f"{asset_name}.glb")
    return export_collection_glb(col, out_path)


# ---------------------------------------------------------------------------
# 1. Stylized Oak Tree (Gnarled Lofted Trunk + 5 Boughs + ~136 Alpha Leaf Cards + Radial Normals!)
# ---------------------------------------------------------------------------

def build_stylized_oak_tree(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_stylized_oak_tree")
    rng = random.Random(4207)

    # Trunk & gnarled multi-branch wood skeleton
    bm_wood = bmesh.new()

    # Main organic curving trunk
    trunk_pts = [
        (0.0, 0.0, -0.06),
        (0.03, -0.02, 0.55),
        (-0.04, 0.04, 1.35),
        (0.05, 0.06, 2.25),
        (0.02, -0.02, 3.15),
        (-0.04, 0.03, 4.10),
    ]
    trunk_rads = [0.54, 0.40, 0.32, 0.28, 0.23, 0.14]
    bm_add_loft_tube(bm_wood, trunk_pts, trunk_rads, segments=10, mat_idx=0, twist_per_step=0.14)

    # 5 gnarled root flares gripping the ground
    for i in range(5):
        ang = (i / 5.0) * math.tau + 0.35
        dx, dy = math.cos(ang), math.sin(ang)
        r_pts = [
            (dx * 0.18, dy * 0.18, 0.65),
            (dx * 0.46, dy * 0.46, 0.28),
            (dx * 0.82, dy * 0.82, 0.04),
            (dx * 1.05, dy * 1.05, -0.05),
        ]
        bm_add_loft_tube(bm_wood, r_pts, [0.19, 0.14, 0.09, 0.05], segments=7, mat_idx=0)

    # 6 sweeping primary boughs + sub-branches
    bough_specs = [
        ((0.02, 0.02, 2.55), (0.95, -0.65, 3.45), (1.75, -1.15, 4.15)),
        ((0.03, 0.04, 2.75), (-1.05, -0.45, 3.65), (-1.85, -0.82, 4.35)),
        ((0.01, 0.02, 2.95), (0.82, 0.92, 3.85), (1.55, 1.55, 4.55)),
        ((-0.02, 0.01, 3.10), (-0.75, 1.02, 4.05), (-1.45, 1.65, 4.75)),
        ((0.00, -0.02, 3.45), (0.25, -1.05, 4.45), (0.45, -1.65, 5.15)),
        ((-0.02, 0.03, 3.70), (-0.12, 0.15, 4.75), (0.05, 0.08, 5.55)),
    ]
    canopy_pads: list[tuple[Vector, float]] = []
    for p0, p1, p2 in bough_specs:
        v0, v1, v2 = Vector(p0), Vector(p1), Vector(p2)
        mid1 = v0.lerp(v1, 0.55) + Vector((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), 0.06))
        bm_add_loft_tube(bm_wood, [tuple(v0), tuple(mid1), tuple(v1), tuple(v2)], [0.17, 0.13, 0.095, 0.055], segments=7, mat_idx=0)
        canopy_pads.append((v2 + Vector((0.0, 0.0, 0.25)), 1.48))
        # Secondary fork off each main bough
        side_dir = (v2 - v1).cross(Vector((0.0, 0.0, 1.0)))
        if side_dir.length < 0.05:
            side_dir = Vector((1.0, 0.0, 0.0))
        side_dir.normalize()
        twig_end = v1 + (v2 - v1) * 0.55 + side_dir * rng.choice([-0.82, 0.82]) + Vector((0.0, 0.0, 0.45))
        bm_add_loft_tube(bm_wood, [tuple(v1), tuple((v1 + twig_end) * 0.5 + Vector((0, 0, 0.1))), tuple(twig_end)], [0.09, 0.065, 0.035], segments=6, mat_idx=0)
        canopy_pads.append((twig_end + Vector((0.0, 0.0, 0.18)), 1.25))

    # Tall, stately billowing oak crown pads (matching ref_village_square.jpg)
    canopy_pads.append((Vector((0.0, 0.0, 5.85)), 1.95))
    canopy_pads.append((Vector((0.45, 0.35, 6.45)), 1.45))

    wood_obj = make_mesh_object("oak_trunk", bm_wood, col, m["bark"])
    uv_box_project(wood_obj, 0.65)
    apply_bevel_and_normals(wood_obj, 0.0, 1)

    # Airy multi-layered alpha leaf-cluster canopy cards!
    bm_leaves = bmesh.new()
    uv_layer = bm_leaves.loops.layers.uv.new("UVMap")
    pad_centers: list[tuple[float, float, float]] = []

    for pad_center, pad_rad in canopy_pads:
        pad_centers.append((pad_center.x, pad_center.y, pad_center.z))
        # Place 14-18 curved intersecting leaf-cluster cards per canopy pad
        card_count = 17 if pad_rad > 1.55 else 13
        for ci in range(card_count):
            t = (ci + 0.5) / float(card_count)
            phi = math.acos(1.0 - 1.80 * t)
            theta = ci * 2.39996 + rng.uniform(-0.3, 0.3)
            r = pad_rad * rng.uniform(0.28, 0.86)
            ox = r * math.sin(phi) * math.cos(theta)
            oy = r * math.sin(phi) * math.sin(theta)
            oz = r * math.cos(phi) * 0.78
            pos = pad_center + Vector((ox, oy, oz))
            out_dir = Vector((ox, oy, oz * 1.1 + 0.25))
            if out_dir.length < 0.05:
                out_dir = Vector((0.0, 0.0, 1.0))
            rot_q = out_dir.normalized().to_track_quat("Z", "Y")
            eul = rot_q.to_euler("XYZ")
            rx = eul.x + rng.uniform(-0.55, 0.55)
            ry = eul.y + rng.uniform(-0.55, 0.55)
            rz = eul.z + rng.uniform(0.0, math.tau)
            card_sz = rng.uniform(1.25, 1.75) * (pad_rad / 1.45)
            bm_add_leaf_card(bm_leaves, tuple(pos), (rx, ry, rz), size=card_sz, bend=0.16, mat_idx=0, uv_layer=uv_layer)

    leaves_obj = make_mesh_object("oak_canopy_cards", bm_leaves, col, m["leaf_oak"], recalc_normals=False)
    # Triangulate cards cleanly then apply outward radial normals + warm sunlit crown vertex gradient!
    tri = leaves_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    from blender_kit_utils import bake_all_modifiers
    bake_all_modifiers(leaves_obj)
    set_radial_normals(leaves_obj, pad_centers, blend=0.92)
    paint_foliage_vertex_gradient(
        leaves_obj,
        canopy_center=(0.0, 0.0, 4.55),
        canopy_radius=2.85,
        inner_rgb=(0.48, 0.55, 0.42),
        outer_rgb=(1.0, 0.99, 0.88),
    )

    # Trunk-only invisible collision cylinder
    bm_col = bmesh.new()
    bm_add_cylinder(bm_col, 0.42, 0.34, 3.0, 8, (0.0, 0.0, 1.5))
    make_mesh_object("oak_trunk-colonly", bm_col, col)

    # Bake BVH AO onto wood trunk only (keep radial normals & crown gradient untouched on leaf cards!)
    return _finalize_and_export(col, "stylized_oak_tree", render_qa=True, ao_exclude={"oak_canopy_cards"}, do_ao=True)


# ---------------------------------------------------------------------------
# 2. Stylized Woodland Bush / Flowering Hedgerow
# ---------------------------------------------------------------------------

def build_stylized_bush(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_stylized_bush")
    rng = random.Random(7703)

    bm_leaves = bmesh.new()
    uv_layer = bm_leaves.loops.layers.uv.new("UVMap")
    pad_centers = [(0.0, 0.0, 0.42), (-0.42, 0.16, 0.34), (0.44, -0.14, 0.36)]

    for pc in pad_centers:
        pv = Vector(pc)
        for ci in range(11):
            ang = (ci / 11.0) * math.tau + rng.uniform(-0.25, 0.25)
            r = rng.uniform(0.10, 0.46)
            z_off = rng.uniform(-0.18, 0.30)
            pos = pv + Vector((math.cos(ang) * r, math.sin(ang) * r, z_off))
            rot = (rng.uniform(-0.85, 0.85), rng.uniform(-0.85, 0.85), rng.uniform(0.0, math.tau))
            bm_add_leaf_card(bm_leaves, tuple(pos), rot, size=rng.uniform(0.62, 0.88), bend=0.18, mat_idx=0, uv_layer=uv_layer)

    bush_obj = make_mesh_object("bush_cards", bm_leaves, col, m["leaf_ivy"], recalc_normals=False)
    tri = bush_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    from blender_kit_utils import bake_all_modifiers
    bake_all_modifiers(bush_obj)
    set_radial_normals(bush_obj, pad_centers, blend=0.90)
    paint_foliage_vertex_gradient(
        bush_obj,
        canopy_center=(0.0, 0.0, 0.36),
        canopy_radius=0.85,
        inner_rgb=(0.45, 0.52, 0.38),
        outer_rgb=(1.0, 0.98, 0.86),
    )

    # Subtle tiny meadow flower specks tucked on top
    bm_fl = bmesh.new()
    for _ in range(9):
        fx = rng.uniform(-0.55, 0.55)
        fy = rng.uniform(-0.42, 0.42)
        fz = rng.uniform(0.42, 0.72)
        bm_add_sphere(bm_fl, rng.uniform(0.025, 0.038), (fx, fy, fz), (1.0, 1.0, 0.65), subdivisions=1, mat_idx=0)
    fl_obj = make_mesh_object("bush_flowers", bm_fl, col, m["flower_gold"])
    uv_box_project(fl_obj, 1.0)
    apply_bevel_and_normals(fl_obj, 0.0, 1)

    return _finalize_and_export(col, "stylized_bush", render_qa=True, ao_exclude={"bush_cards"}, do_ao=True)


# ---------------------------------------------------------------------------
# 3. Moored Wooden Flemish Canal Rowboat / Skiff
# ---------------------------------------------------------------------------

def build_wooden_rowboat(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_wooden_rowboat")

    # Lofted clinker-planked open wooden skiff (length 3.8m along Y, width 1.38m along X)
    bm = bmesh.new()
    stations = [
        (-1.90, 0.08, 0.54, 0.16),
        (-1.45, 0.42, 0.48, 0.05),
        (-0.75, 0.64, 0.44, 0.00),
        (0.00, 0.69, 0.42, 0.00),
        (0.75, 0.64, 0.44, 0.00),
        (1.45, 0.44, 0.48, 0.05),
        (1.88, 0.14, 0.54, 0.14),
    ]
    # Build U-shaped cross-section rings for open hull shell (outer + inner via solidify)
    profile_t = [-1.0, -0.82, -0.45, 0.0, 0.45, 0.82, 1.0]
    rings = []
    for y, half_w, top_z, keel_z in stations:
        ring = []
        for t in profile_t:
            x = t * half_w
            # U-hull curvature
            u_curve = (abs(t) ** 1.85)
            z = keel_z + (top_z - keel_z) * u_curve
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(len(r0) - 1):
            f = bm.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j]))
            f.material_index = 0

    hull_obj = make_mesh_object("rowboat_hull", bm, col, [m["oak"], m["iron"], m["rope"]])
    sol = hull_obj.modifiers.new(name="Solidify", type="SOLIDIFY")
    sol.thickness = 0.065
    sol.offset = -1.0
    uv_box_project(hull_obj, 0.7)
    apply_bevel_and_normals(hull_obj, 0.010, 1)

    # Interior ribs (strictly inside hull!), 3 bench thwarts, bottom floorboards, stem/stern posts & resting oars
    bm_det = bmesh.new()
    # Keel timber, stempost & sternpost sealing both bow & stern cleanly (clear of inner hull floor!)
    bm_add_box(bm_det, (0.10, 3.60, 0.05), (0.0, 0.0, 0.008), mat_idx=0)
    bm_add_box(bm_det, (0.11, 0.14, 0.46), (0.0, -1.86, 0.36), (-0.18, 0.0, 0.0), mat_idx=0)
    bm_add_box(bm_det, (0.16, 0.14, 0.46), (0.0, 1.85, 0.36), (0.14, 0.0, 0.0), mat_idx=0)
    for fx in (-0.24, -0.12, 0.0, 0.12, 0.24):
        bm_add_box(bm_det, (0.10, 2.40, 0.035), (fx, 0.0, 0.105), mat_idx=0)
    # 3 Thwarts (benches tucked neatly inside gunwales)
    for by, bw in ((-0.98, 0.92), (0.0, 1.24), (0.98, 0.92)):
        bm_add_box(bm_det, (bw, 0.28, 0.055), (0.0, by, 0.33), mat_idx=0)
    # Internal structural curved ribs strictly inside hull inner profile (zero bottom poke-through!)
    for ry, hw in ((-1.05, 0.34), (-0.52, 0.44), (0.0, 0.48), (0.52, 0.44), (1.05, 0.34)):
        bm_add_box(bm_det, (hw * 1.25, 0.045, 0.04), (0.0, ry, 0.14), mat_idx=0)
        for sx in (-1.0, 1.0):
            bm_add_box(bm_det, (0.045, 0.045, 0.22), (sx * (hw - 0.03), ry, 0.27), (0.0, -sx * 0.26, 0.0), mat_idx=0)
    # Two resting wooden oars diagonally inside the boat
    for ox, oy, oz, yaw in ((-0.20, -0.05, 0.38, 0.10), (0.18, 0.12, 0.38, -0.12)):
        bm_add_cylinder(bm_det, 0.022, 0.020, 2.25, 8, (ox, oy, oz), (math.radians(90), 0.0, yaw), mat_idx=0)
        bm_add_box(bm_det, (0.11, 0.48, 0.020), (ox + math.sin(yaw) * 1.08, oy - math.cos(yaw) * 1.08, oz), (0.0, 0.0, yaw), mat_idx=0)
    # Bow iron mooring ring + coiled hemp rope ring
    bm_add_cylinder(bm_det, 0.045, 0.045, 0.04, 10, (0.0, -1.92, 0.54), (math.radians(90), 0.0, 0.0), mat_idx=1)
    rope_ring = [(math.cos(a * math.tau / 14.0) * 0.13, -1.38 + math.sin(a * math.tau / 14.0) * 0.13, 0.26) for a in range(15)]
    bm_add_loft_tube(bm_det, rope_ring, [0.028] * len(rope_ring), segments=6, mat_idx=2, cap_start=False, cap_end=False)

    det_obj = make_mesh_object("rowboat_details", bm_det, col, [m["oak"], m["iron"], m["rope"]])
    uv_box_project(det_obj, 0.85)
    apply_bevel_and_normals(det_obj, 0.008, 1)

    return _finalize_and_export(col, "wooden_rowboat", render_qa=True)


# ---------------------------------------------------------------------------
# 4. Rustic Medieval Tavern Trestle Table & Benches
# ---------------------------------------------------------------------------

def build_tavern_table_bench(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_tavern_table_bench")

    bm = bmesh.new()
    # Table top (3 chunky oak planks)
    for py in (-0.28, 0.0, 0.28):
        bm_add_box(bm, (2.05, 0.26, 0.07), (0.0, py, 0.76), mat_idx=0)
    # Trestle A-frame legs & stretcher beam
    for lx in (-0.72, 0.72):
        bm_add_box(bm, (0.10, 0.74, 0.09), (lx, 0.0, 0.045), mat_idx=0)
        bm_add_box(bm, (0.10, 0.11, 0.72), (lx, -0.22, 0.38), (0.18, 0.0, 0.0), mat_idx=0)
        bm_add_box(bm, (0.10, 0.11, 0.72), (lx, 0.22, 0.38), (-0.18, 0.0, 0.0), mat_idx=0)
        bm_add_box(bm, (0.11, 0.74, 0.08), (lx, 0.0, 0.69), mat_idx=0)
    bm_add_box(bm, (1.68, 0.09, 0.10), (0.0, 0.0, 0.26), mat_idx=0)

    # Two flanking benches
    for by in (-0.76, 0.76):
        bm_add_box(bm, (1.92, 0.32, 0.06), (0.0, by, 0.45), mat_idx=0)
        for lx in (-0.68, 0.68):
            bm_add_box(bm, (0.09, 0.30, 0.44), (lx, by, 0.22), mat_idx=0)
        bm_add_box(bm, (1.50, 0.07, 0.08), (0.0, by, 0.16), mat_idx=0)

    # Two medieval wooden/iron ale tankards on the table!
    for tx, ty in ((-0.42, -0.10), (0.28, 0.14)):
        bm_add_cylinder(bm, 0.062, 0.052, 0.16, 10, (tx, ty, 0.875), mat_idx=0)
        bm_add_cylinder(bm, 0.064, 0.064, 0.018, 10, (tx, ty, 0.82), mat_idx=1)
        bm_add_cylinder(bm, 0.056, 0.056, 0.018, 10, (tx, ty, 0.92), mat_idx=1)

    obj = make_mesh_object("tavern_table_bench_mesh", bm, col, [m["oak"], m["iron"]])
    uv_box_project(obj, 0.9)
    apply_bevel_and_normals(obj, 0.010, 1)

    bm_col = bmesh.new()
    bm_add_box(bm_col, (2.10, 1.85, 0.82), (0.0, 0.0, 0.41))
    make_mesh_object("tavern_table_bench-colonly", bm_col, col)

    return _finalize_and_export(col, "tavern_table_bench", render_qa=False)


# ---------------------------------------------------------------------------
# 5. Hanging Festival Cloth Bunting Garland
# ---------------------------------------------------------------------------

def build_bunting_garland(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_bunting_garland")

    bm = bmesh.new()
    span = 8.4
    sag = 0.85
    steps = 16
    rope_pts = []
    for i in range(steps + 1):
        t = (i / float(steps)) * 2.0 - 1.0  # -1..1
        x = t * (span * 0.5)
        z = -sag * (1.0 - t * t)
        rope_pts.append((x, 0.0, z))
    bm_add_loft_tube(bm, rope_pts, [0.018] * len(rope_pts), segments=6, mat_idx=0)

    # Triangular cloth pennants hanging along the catenary rope
    pennant_mats = [1, 2, 3, 4]
    for i in range(1, steps):
        p_prev = Vector(rope_pts[i - 1])
        p_curr = Vector(rope_pts[i])
        p_next = Vector(rope_pts[i + 1])
        left = p_curr.lerp(p_prev, 0.42)
        right = p_curr.lerp(p_next, 0.42)
        tip = p_curr + Vector((0.0, 0.04 * math.sin(i * 1.4), -0.44))
        v0 = bm.verts.new(left)
        v1 = bm.verts.new(right)
        v2 = bm.verts.new(tip)
        f = bm.faces.new((v0, v1, v2))
        f.material_index = pennant_mats[(i - 1) % len(pennant_mats)]

    obj = make_mesh_object("bunting_garland_mesh", bm, col, [m["rope"], m["cloth_red"], m["cloth_gold"], m["cloth_cream"], m["cloth_green"]], recalc_normals=False)
    uv_box_project(obj, 0.8)
    apply_bevel_and_normals(obj, 0.0, 1)
    return _finalize_and_export(col, "bunting_garland", render_qa=False, do_ao=False)


# ---------------------------------------------------------------------------
# 6. Distant Medieval Flanders Village Church Spire (Horizon Landmark!)
# ---------------------------------------------------------------------------

def build_distant_church_spire(tex: dict[str, tuple[str, str, str]]) -> dict[str, object]:
    clear_scene()
    m = _get_mats(tex)
    col = get_or_create_collection("col_distant_church_spire")

    bm = bmesh.new()
    # Stone church nave
    bm_add_box(bm, (11.0, 6.2, 6.4), (0.0, 0.0, 3.2), mat_idx=0)
    # Pitched nave slate roof
    r_verts = [
        (-5.7, -3.4, 6.3), (5.7, -3.4, 6.3), (5.7, 0.0, 9.8), (-5.7, 0.0, 9.8),
        (-5.7, 3.4, 6.3), (5.7, 3.4, 6.3),
    ]
    rv = [bm.verts.new(p) for p in r_verts]
    for f_idx in ((0, 1, 2, 3), (5, 4, 3, 2), (4, 0, 3), (1, 5, 2)):
        f = bm.faces.new([rv[k] for k in f_idx])
        f.material_index = 1

    # Square Flemish stone bell tower on west end
    bm_add_box(bm, (4.8, 4.8, 15.5), (-5.8, 0.0, 7.75), mat_idx=0)
    # Stone belfry cornice + corner buttresses
    bm_add_box(bm, (5.2, 5.2, 0.55), (-5.8, 0.0, 15.4), mat_idx=0)
    for bx in (-8.2, -3.4):
        for by in (-2.4, 2.4):
            bm_add_box(bm, (0.75, 0.75, 11.5), (bx, by, 5.75), mat_idx=0)

    # Steep octagonal Gothic slate spire rising to Z=27m!
    bm_add_cylinder(bm, 2.45, 0.08, 11.8, 8, (-5.8, 0.0, 21.5), mat_idx=1)
    # Iron weathervane cross atop spire
    bm_add_box(bm, (0.12, 0.12, 1.8), (-5.8, 0.0, 28.1), mat_idx=2)
    bm_add_box(bm, (0.95, 0.12, 0.14), (-5.8, 0.0, 28.4), mat_idx=2)

    obj = make_mesh_object("church_spire_mesh", bm, col, [m["stone"], m["slate"], m["iron"]])
    uv_box_project(obj, 0.22)
    apply_bevel_and_normals(obj, 0.04, 1)
    return _finalize_and_export(col, "distant_church_spire", render_qa=False)


def main() -> None:
    print("Generating 1024x1024 canonical medieval Flemish PBR textures...")
    tex = generate_all_textures(TEX_DIR, GODOT_TEX_DIR, size=1024, force=True)

    builders = [
        ("stylized_oak_tree", build_stylized_oak_tree),
        ("stylized_bush", build_stylized_bush),
        ("wooden_rowboat", build_wooden_rowboat),
        ("tavern_table_bench", build_tavern_table_bench),
        ("bunting_garland", build_bunting_garland),
        ("distant_church_spire", build_distant_church_spire),
    ]
    for name, fn in builders:
        stats = fn(tex)
        print(f"EXPORTED {stats['file']} | tris={stats['tris']} | mats={stats['materials']} | dims={stats['dims']}")


if __name__ == "__main__":
    main()
