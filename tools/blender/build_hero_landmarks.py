"""Hand-crafted hero interior-ready Medieval Flanders landmarks (Blender 4.5).

Built strictly on top of our real-construction Lego kit (`kit_architecture_parts.py`)
locked to the 1.84m protagonist scale (`char_boy_3d.glb`). Every building features real
0.32m wall thickness with analytical punched openings, deep hill foundation plinths,
stone stairs flush to door thresholds, and hollow interior-ready `-colonly` colliders.

Batch 1:
  - player_house_hero.glb    (cozy timber-and-brick home with porch & firewood alcove)
  - village_tavern.glb       (upgraded "De Gouden Gans" tavern with jettied 2nd floor & sign)
  - guildhall_bailiff.glb    (civic Flemish Schepenhuis with belfry cupola turret)
  - quay_warehouse_crane.glb (canal brick storehouse with hoist dormer & jib crane)
  - smithy_workshop.glb      (open-beam forge aligned to Godot forge light & smoke)

Usage:
  blender --background --python tools/blender/build_hero_landmarks.py -- \
    [--only player_house_hero,village_tavern] [--out-dir assets/models/village_poc] [--qa-render]
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import bmesh
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import generate_all_textures
from blender_kit_utils import (
    apply_bevel_and_normals,
    bake_collection_vertex_ao,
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
from kit_architecture_parts import (
    DOOR_BARN,
    DOOR_CHURCH,
    DOOR_DOUBLE,
    DOOR_SINGLE,
    MAT_IDX,
    PLINTH_ABOVE,
    PLINTH_EMBED_FLAT,
    PLINTH_EMBED_HILL,
    STORY_H_GROUND,
    STORY_H_UPPER,
    WALL_THICK,
    WIN_SILL_Z,
    add_player_scale_dummy,
    build_building_colliders,
    create_arch_materials,
    get_mat_list,
    part_beam,
    part_buttress,
    part_chimney,
    part_corbel_row,
    part_corner_quoins,
    part_cupola,
    part_door_assembly,
    part_dormer,
    part_entrance_stairs,
    part_foundation_plinth,
    part_ivy_cards,
    part_muurankers,
    part_pitched_roof,
    part_porch,
    part_story_shell,
    part_timber_frame_story,
    part_wall_panel,
    part_window_assembly,
    remove_player_scale_dummy,
)


def _finalize_body(col: bpy.types.Collection, rid: str, bm: bmesh.types.BMesh, mats: dict, bevel_w: float = 0.015) -> bpy.types.Object:
    obj = make_mesh_object(f"{rid}_body", bm, col, mat=get_mat_list(mats))
    uv_box_project(obj, 0.44)
    apply_bevel_and_normals(obj, width=bevel_w, segments=2)
    return obj


# ---------------------------------------------------------------------------
# 1. Hero Player House (interior-ready Flemish brick & half-timber home)
# ---------------------------------------------------------------------------

def build_player_house_hero(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "player_house_hero"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w1, d1 = 8.0, 5.6
    z_fl = 0.56
    h1 = 3.00
    jetty = 0.28
    w2, d2 = w1 + jetty * 2.0, d1 + jetty * 2.0
    h2 = 2.65
    eave_z = z_fl + h1 + h2
    ridge_h = 3.45

    part_foundation_plinth(bm, w1, d1, z_fl, embed_depth=1.55)

    # Ground story (brick + quoins + punched door & 2 front windows + rear/side windows)
    dw, dh = DOOR_SINGLE
    win_z0 = z_fl + WIN_SILL_Z
    win_z1 = win_z0 + 1.18
    ops1 = {
        "front": [
            {"u": -2.45, "w": 0.98, "z_bot": win_z0, "z_top": win_z1},
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 2.45, "w": 0.98, "z_bot": win_z0, "z_top": win_z1},
        ],
        "back": [
            {"u": -1.8, "w": 0.96, "z_bot": win_z0, "z_top": win_z1},
            {"u": 1.8, "w": 0.96, "z_bot": win_z0, "z_top": win_z1},
        ],
        "right": [
            {"u": 0.0, "w": 0.96, "z_bot": win_z0, "z_top": win_z1},
        ],
        "left": [
            {"u": 0.0, "w": 0.96, "z_bot": win_z0, "z_top": win_z1},
        ],
    }
    part_story_shell(bm, w1, d1, z_fl, h1, WALL_THICK, MAT_IDX["brick"], MAT_IDX["plaster"], ops1)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z_fl, z_fl + h1 - 0.05)
    part_muurankers(bm, [-3.35, -1.25, 1.25, 3.35], -d1 * 0.5, z_fl + h1 - 0.36, -1.0)

    # Jettied upper story (warm limewash plaster + exposed dark-oak half-timber frame)
    z2 = z_fl + h1
    uw_z0 = z2 + 0.88
    uw_z1 = uw_z0 + 1.12
    ops2 = {
        "front": [
            {"u": -2.55, "w": 0.92, "z_bot": uw_z0, "z_top": uw_z1},
            {"u": 0.0, "w": 0.92, "z_bot": uw_z0, "z_top": uw_z1},
            {"u": 2.55, "w": 0.92, "z_bot": uw_z0, "z_top": uw_z1},
        ],
        "back": [
            {"u": -2.1, "w": 0.92, "z_bot": uw_z0, "z_top": uw_z1},
            {"u": 2.1, "w": 0.92, "z_bot": uw_z0, "z_top": uw_z1},
        ],
        "left": [{"u": 0.0, "w": 0.88, "z_bot": uw_z0, "z_top": uw_z1}],
        "right": [{"u": 0.0, "w": 0.88, "z_bot": uw_z0, "z_top": uw_z1}],
    }
    part_story_shell(bm, w2, d2, z2, h2, WALL_THICK, MAT_IDX["plaster"], MAT_IDX["plaster"], ops2, with_floor_slab=True)
    part_timber_frame_story(bm, w2, d2, z2, eave_z, bays_x=4, bays_y=2, beam=0.16, mat_timber=MAT_IDX["timber_dark"], with_braces=True)
    part_corbel_row(bm, w1, -d1 * 0.5 - 0.02, z2 - 0.02, count=5, outward_sign=-1.0)
    part_corbel_row(bm, w1, d1 * 0.5 + 0.02, z2 - 0.02, count=5, outward_sign=1.0)

    # Steep terracotta roof + central glazed dormer + brick hearth chimney
    part_pitched_roof(bm, w2, d2, eave_z, ridge_h, "X", MAT_IDX["terra"], MAT_IDX["plaster"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.50, overhang_gable=0.40)
    part_dormer(bm, 0.0, -d2 * 0.30, eave_z + 0.82, w=1.68, d=1.60, h=1.32, mat_wall=MAT_IDX["plaster"], mat_roof=MAT_IDX["slate"])
    part_chimney(bm, (w2 * 0.30, d2 * 0.16), eave_z + 1.0, eave_z + ridge_h + 0.95, w=0.88)

    # Covered welcoming oak entrance porch + stone stairs flush to door threshold (open frame for live PushDoor3D)
    part_door_assembly(bm, (0.0, -d1 * 0.5), 0.0, z_fl, dw, dh, style="dutch", include_leaf=False)
    part_porch(bm, (0.0, -d1 * 0.5), 0.0, z_fl, w=2.55, depth=1.50, h=2.52, mat_roof=MAT_IDX["terra"])
    part_entrance_stairs(bm, (0.0, -d1 * 0.5 - 0.04), 0.0, z_fl, width=1.88, steps=3, embed_depth=1.05)

    # --- Furnished Ground-Floor Interior (1.84m Player Scale) ---
    iw = w1 - WALL_THICK * 2.0 - 0.04
    id_ = d1 - WALL_THICK * 2.0 - 0.04
    # Warm oak floorboards (proud 3cm above plinth top to avoid any coplanar fight)
    bm_add_box(bm, (iw, id_, 0.06), center=(0.0, 0.0, z_fl + 0.03), mat_idx=MAT_IDX["timber"])
    # Exposed dark-oak ceiling joists across room
    for bx in (-2.4, -0.8, 0.8, 2.4):
        bm_add_box(bm, (0.20, id_, 0.22), center=(bx, 0.0, z_fl + h1 - 0.14), mat_idx=MAT_IDX["timber_dark"])
    # Stone hearth fireplace & mantel on back wall (+Y)
    bm_add_box(bm, (1.85, 0.62, 1.35), center=(1.9, id_ * 0.5 - 0.34, z_fl + 0.70), mat_idx=MAT_IDX["limestone"])
    bm_add_box(bm, (1.98, 0.74, 0.14), center=(1.9, id_ * 0.5 - 0.36, z_fl + 1.44), mat_idx=MAT_IDX["timber_dark"])
    bm_add_box(bm, (1.05, 0.58, 1.50), center=(1.9, id_ * 0.5 - 0.30, z_fl + 2.22), mat_idx=MAT_IDX["limestone"])
    # Oak trestle table & twin benches (center-right)
    bm_add_box(bm, (1.85, 0.86, 0.08), center=(1.55, -0.55, z_fl + 0.78), mat_idx=MAT_IDX["timber"])
    for lx in (-0.72, 0.72):
        bm_add_box(bm, (0.10, 0.74, 0.74), center=(1.55 + lx, -0.55, z_fl + 0.39), mat_idx=MAT_IDX["timber_dark"])
    for by in (-0.68, 0.68):
        bm_add_box(bm, (1.55, 0.32, 0.07), center=(1.55, -0.55 + by, z_fl + 0.46), mat_idx=MAT_IDX["timber_dark"])
    # Boy's wooden bed cot & straw mattress (back-left corner)
    bm_add_box(bm, (1.05, 2.02, 0.34), center=(-2.82, id_ * 0.5 - 1.15, z_fl + 0.22), mat_idx=MAT_IDX["timber_dark"])
    bm_add_box(bm, (0.95, 1.90, 0.16), center=(-2.82, id_ * 0.5 - 1.15, z_fl + 0.47), mat_idx=MAT_IDX["thatch"])
    bm_add_box(bm, (0.72, 0.34, 0.12), center=(-2.82, id_ * 0.5 - 0.45, z_fl + 0.60), mat_idx=MAT_IDX["plaster"])
    # Wooden storage chest beside door
    bm_add_box(bm, (0.95, 0.52, 0.54), center=(-2.75, -id_ * 0.5 + 0.42, z_fl + 0.32), mat_idx=MAT_IDX["timber"])
    bm_add_box(bm, (0.99, 0.56, 0.06), center=(-2.75, -id_ * 0.5 + 0.42, z_fl + 0.58), mat_idx=MAT_IDX["iron"])
    # Loft ladder leaning on side wall
    for lx in (-0.20, 0.20):
        part_beam(bm, (-iw * 0.5 + 0.42, -0.45 + lx, z_fl + 0.04), (-iw * 0.5 + 0.14, -0.45 + lx, z_fl + h1 - 0.08), 0.05, 0.05, MAT_IDX["timber_dark"])
    for ri in range(6):
        rz = z_fl + 0.38 + ri * 0.42
        rx_ = -iw * 0.5 + 0.40 - ri * 0.044
        bm_add_box(bm, (0.04, 0.44, 0.04), center=(rx_, -0.45, rz), mat_idx=MAT_IDX["timber"])

    # Windows with forest-green shutters & front flowerboxes
    for wx in (-2.45, 2.45):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, win_z0, 0.98, 1.18, mat_shutter=MAT_IDX["shutter"], with_flowerbox=True)
    for wx in (-2.55, 0.0, 2.55):
        part_window_assembly(bm, (wx, -d2 * 0.5), 0.0, uw_z0, 0.92, 1.12, mat_shutter=MAT_IDX["shutter"])
    for wx in (-1.8, 1.8):
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, win_z0, 0.96, 1.18)
    for wx in (-2.1, 2.1):
        part_window_assembly(bm, (wx, d2 * 0.5), math.pi, uw_z0, 0.92, 1.12)
    part_window_assembly(bm, (w1 * 0.5, 0.0), math.pi * 0.5, win_z0, 0.96, 1.18)
    part_window_assembly(bm, (-w1 * 0.5, 0.0), -math.pi * 0.5, win_z0, 0.96, 1.18)
    part_window_assembly(bm, (w2 * 0.5, 0.0), math.pi * 0.5, uw_z0, 0.88, 1.12)
    part_window_assembly(bm, (-w2 * 0.5, 0.0), -math.pi * 0.5, uw_z0, 0.88, 1.12)

    # Firewood log-rack alcove tucked under the east (-X/+X) eave
    rx = -w1 * 0.5 - 0.58
    part_beam(bm, (rx - 0.35, -1.35, 0.0), (rx - 0.35, -1.35, 1.62), 0.11, 0.11, MAT_IDX["timber_dark"])
    part_beam(bm, (rx - 0.35, 1.35, 0.0), (rx - 0.35, 1.35, 1.62), 0.11, 0.11, MAT_IDX["timber_dark"])
    bm_add_box(bm, (1.10, 3.05, 0.12), center=(rx + 0.10, 0.0, 1.72), rot_euler=(0.0, -0.34, 0.0), mat_idx=MAT_IDX["slate"])
    for row in range(3):
        for li in range(6):
            ly = -1.05 + li * 0.42
            lz = 0.18 + row * 0.24
            bm_add_cylinder(bm, 0.11, 0.12, 0.62, segments=7, center=(rx + 0.08, ly, lz), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_idx=MAT_IDX["timber"])

    _finalize_body(col, rid, bm, mats)

    # Climbing wall ivy
    ivy_spots = [
        ((w1 * 0.5 + 0.06, -d1 * 0.32, z_fl + 0.72), (0.0, -math.pi * 0.5, 0.20), 1.10),
        ((w1 * 0.5 + 0.06, -d1 * 0.38, z_fl + 1.85), (0.0, -math.pi * 0.5, -0.30), 1.02),
        ((w1 * 0.5 - 0.45, -d1 * 0.5 - 0.08, z_fl + 0.68), (math.pi * 0.5, 0.0, 0.35), 0.95),
    ]
    part_ivy_cards(col, f"{rid}_ivy", mats["ivy"], ivy_spots)
    build_building_colliders(
        col, rid, w1, d1, z_fl, eave_z, ridge_h, WALL_THICK,
        interior_ready=True, embed_depth=1.55,
        door_openings=[{"side": "front", "u": 0.0, "w": dw, "h": dh}],
    )
    return col, {f"{rid}_ivy"}, (0.0, -d1 * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 2. Upgraded Hero Tavern ("De Gouden Gans" — interior-ready 1.84m scale)
# ---------------------------------------------------------------------------

def build_village_tavern(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "village_tavern"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w1, d1 = 9.4, 6.0
    z_fl = 0.62
    h1 = 3.05
    jetty = 0.30
    w2, d2 = w1 + jetty * 2.0, d1 + jetty * 2.0
    h2 = 2.70
    eave_z = z_fl + h1 + h2
    ridge_h = 3.65

    part_foundation_plinth(bm, w1, d1, z_fl, embed_depth=PLINTH_EMBED_FLAT)

    dw, dh = DOOR_DOUBLE
    wz0, wz1 = z_fl + WIN_SILL_Z, z_fl + WIN_SILL_Z + 1.24
    ops1 = {
        "front": [
            {"u": -3.1, "w": 1.06, "z_bot": wz0, "z_top": wz1},
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 3.1, "w": 1.06, "z_bot": wz0, "z_top": wz1},
        ],
        "back": [
            {"u": -2.4, "w": 1.02, "z_bot": wz0, "z_top": wz1},
            {"u": 2.4, "w": 1.02, "z_bot": wz0, "z_top": wz1},
        ],
        "left": [{"u": 0.0, "w": 1.02, "z_bot": wz0, "z_top": wz1}],
        "right": [{"u": 0.0, "w": 1.02, "z_bot": wz0, "z_top": wz1}],
    }
    part_story_shell(bm, w1, d1, z_fl, h1, WALL_THICK, MAT_IDX["brick"], MAT_IDX["plaster"], ops1)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z_fl, z_fl + h1 - 0.04)
    part_muurankers(bm, [-4.05, -1.75, 1.75, 4.05], -d1 * 0.5, z_fl + h1 - 0.40, -1.0)

    z2 = z_fl + h1
    uw0, uw1 = z2 + 0.90, z2 + 2.08
    ops2 = {
        "front": [
            {"u": -3.3, "w": 0.96, "z_bot": uw0, "z_top": uw1},
            {"u": -1.1, "w": 0.96, "z_bot": uw0, "z_top": uw1},
            {"u": 1.1, "w": 0.96, "z_bot": uw0, "z_top": uw1},
            {"u": 3.3, "w": 0.96, "z_bot": uw0, "z_top": uw1},
        ],
        "back": [
            {"u": -2.4, "w": 0.96, "z_bot": uw0, "z_top": uw1},
            {"u": 2.4, "w": 0.96, "z_bot": uw0, "z_top": uw1},
        ],
        "left": [{"u": 0.0, "w": 0.94, "z_bot": uw0, "z_top": uw1}],
        "right": [{"u": 0.0, "w": 0.94, "z_bot": uw0, "z_top": uw1}],
    }
    part_story_shell(bm, w2, d2, z2, h2, WALL_THICK, MAT_IDX["plaster"], MAT_IDX["plaster"], ops2, with_floor_slab=True)
    part_timber_frame_story(bm, w2, d2, z2, eave_z, bays_x=4, bays_y=2, beam=0.17, mat_timber=MAT_IDX["timber_dark"], with_braces=True)
    part_corbel_row(bm, w1, -d1 * 0.5 - 0.02, z2 - 0.02, count=5, outward_sign=-1.0)
    part_corbel_row(bm, w1, d1 * 0.5 + 0.02, z2 - 0.02, count=5, outward_sign=1.0)

    # Terracotta main roof + central slate dormer + sturdy brick tavern chimney
    part_pitched_roof(bm, w2, d2, eave_z, ridge_h, "X", MAT_IDX["terra"], MAT_IDX["plaster"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.52, overhang_gable=0.40)
    part_dormer(bm, 0.0, -d2 * 0.30, eave_z + 0.88, w=1.80, d=1.68, h=1.40, mat_wall=MAT_IDX["plaster"], mat_roof=MAT_IDX["slate"])
    part_chimney(bm, (2.8, 0.5), eave_z + 1.0, eave_z + ridge_h + 1.05, w=0.96)

    # Grand arched double tavern entrance + 3 stone steps (open frame for live PushDoor3D)
    part_door_assembly(bm, (0.0, -d1 * 0.5), 0.0, z_fl, dw, dh, style="arched", include_leaf=False)
    part_entrance_stairs(bm, (0.0, -d1 * 0.5 - 0.04), 0.0, z_fl, width=2.30, steps=3, embed_depth=0.65)

    # --- Furnished Golden Goose Tavern Interior (1.84m Player Scale) ---
    tiw = w1 - WALL_THICK * 2.0 - 0.04
    tid = d1 - WALL_THICK * 2.0 - 0.04
    # Oak tavern floorboards
    bm_add_box(bm, (tiw, tid, 0.06), center=(0.0, 0.0, z_fl + 0.03), mat_idx=MAT_IDX["timber"])
    # Heavy dark-oak ceiling beams
    for bx in (-3.0, -1.0, 1.0, 3.0):
        bm_add_box(bm, (0.22, tid, 0.24), center=(bx, 0.0, z_fl + h1 - 0.14), mat_idx=MAT_IDX["timber_dark"])
    # Long oak tavern bar counter along back wall (+Y) + tap barrels
    bm_add_box(bm, (4.4, 0.68, 1.04), center=(-1.55, tid * 0.5 - 1.15, z_fl + 0.55), mat_idx=MAT_IDX["timber_dark"])
    bm_add_box(bm, (4.56, 0.80, 0.08), center=(-1.55, tid * 0.5 - 1.15, z_fl + 1.10), mat_idx=MAT_IDX["timber"])
    for bi, bx in enumerate((-3.1, -2.2, -1.3)):
        bm_add_cylinder(bm, 0.28, 0.28, 0.76, segments=10, center=(bx, tid * 0.5 - 0.38, z_fl + 0.42), mat_idx=MAT_IDX["timber"])
    # Wide stone tavern hearth fireplace (back-right)
    bm_add_box(bm, (2.25, 0.70, 1.48), center=(2.75, tid * 0.5 - 0.38, z_fl + 0.76), mat_idx=MAT_IDX["limestone"])
    bm_add_box(bm, (2.40, 0.82, 0.16), center=(2.75, tid * 0.5 - 0.40, z_fl + 1.56), mat_idx=MAT_IDX["timber_dark"])
    bm_add_box(bm, (1.28, 0.64, 1.45), center=(2.75, tid * 0.5 - 0.32, z_fl + 2.34), mat_idx=MAT_IDX["limestone"])
    # 3 oak drinking tables + benches
    for tx, ty in ((-2.45, -0.75), (2.35, -0.65)):
        bm_add_box(bm, (1.75, 0.88, 0.08), center=(tx, ty, z_fl + 0.78), mat_idx=MAT_IDX["timber"])
        for lx in (-0.68, 0.68):
            bm_add_box(bm, (0.10, 0.76, 0.74), center=(tx + lx, ty, z_fl + 0.39), mat_idx=MAT_IDX["timber_dark"])
        for by in (-0.68, 0.68):
            bm_add_box(bm, (1.50, 0.30, 0.07), center=(tx, ty + by, z_fl + 0.46), mat_idx=MAT_IDX["timber_dark"])
    # Hanging wrought-iron chandelier ring in ceiling center
    bm_add_cylinder(bm, 0.04, 0.04, 0.62, segments=8, center=(0.0, 0.0, z_fl + h1 - 0.38), mat_idx=MAT_IDX["iron"])
    bm_add_cylinder(bm, 0.68, 0.68, 0.06, segments=12, center=(0.0, 0.0, z_fl + h1 - 0.70), mat_idx=MAT_IDX["iron"])

    # Windows with green shutters & flowerboxes
    for wx in (-3.1, 3.1):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, wz0, 1.06, 1.24, mat_shutter=MAT_IDX["shutter"], with_flowerbox=True)
    for wx in (-3.3, -1.1, 1.1, 3.3):
        part_window_assembly(bm, (wx, -d2 * 0.5), 0.0, uw0, 0.96, 1.18, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.4, 2.4):
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, wz0, 1.02, 1.24)
        part_window_assembly(bm, (wx, d2 * 0.5), math.pi, uw0, 0.96, 1.18)
    for side_x, syaw in ((-w1 * 0.5, -math.pi * 0.5), (w1 * 0.5, math.pi * 0.5)):
        part_window_assembly(bm, (side_x, 0.0), syaw, wz0, 1.02, 1.24)
    for side_x, syaw in ((-w2 * 0.5, -math.pi * 0.5), (w2 * 0.5, math.pi * 0.5)):
        part_window_assembly(bm, (side_x, 0.0), syaw, uw0, 0.94, 1.18)

    # Iconic wrought-iron hanging tavern sign ("De Gouden Gans") right of front door
    sy = -d1 * 0.5 - 0.65
    part_beam(bm, (1.55, -d1 * 0.5 - 0.02, z_fl + 2.65), (1.55, sy - 0.35, z_fl + 2.65), 0.06, 0.06, MAT_IDX["iron"])
    part_beam(bm, (1.55, -d1 * 0.5 - 0.02, z_fl + 2.22), (1.55, sy + 0.02, z_fl + 2.65), 0.045, 0.045, MAT_IDX["iron"])
    bm_add_box(bm, (0.05, 0.72, 0.52), center=(1.55, sy + 0.06, z_fl + 2.24), mat_idx=MAT_IDX["timber_dark"])
    bm_add_box(bm, (0.075, 0.56, 0.36), center=(1.55, sy + 0.06, z_fl + 2.24), mat_idx=MAT_IDX["brass"])

    _finalize_body(col, rid, bm, mats)

    ivy_spots = [
        ((-w1 * 0.5 - 0.06, -d1 * 0.34, z_fl + 0.78), (0.0, math.pi * 0.5, 0.25), 1.15),
        ((-w1 * 0.5 - 0.06, -d1 * 0.40, z_fl + 1.95), (0.0, math.pi * 0.5, -0.25), 1.05),
        ((-w1 * 0.5 + 0.55, -d1 * 0.5 - 0.08, z_fl + 0.72), (math.pi * 0.5, 0.0, -0.35), 1.00),
    ]
    part_ivy_cards(col, f"{rid}_ivy", mats["ivy"], ivy_spots)
    build_building_colliders(
        col, rid, w1, d1, z_fl, eave_z, ridge_h, WALL_THICK,
        interior_ready=True, embed_depth=PLINTH_EMBED_FLAT,
        door_openings=[{"side": "front", "u": 0.0, "w": dw, "h": dh}],
    )
    return col, {f"{rid}_ivy"}, (0.0, -d1 * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 3. Civic Flemish Guildhall / Bailiff's House ("Schepenhuis")
# ---------------------------------------------------------------------------

def build_guildhall_bailiff(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "guildhall_bailiff"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w1, d1 = 9.8, 6.4
    z_fl = 0.72
    h1 = 3.20
    jetty = 0.16
    w2, d2 = w1 + jetty * 2.0, d1 + jetty * 2.0
    h2 = 2.95
    eave_z = z_fl + h1 + h2
    ridge_h = 4.05

    part_foundation_plinth(bm, w1, d1, z_fl, embed_depth=1.40, mat_stone=MAT_IDX["stone"], mat_trim=MAT_IDX["limestone"])

    # Dressed limestone ground hall
    dw, dh = 1.72, 2.52
    wz0, wz1 = z_fl + WIN_SILL_Z, z_fl + WIN_SILL_Z + 1.38
    ops1 = {
        "front": [
            {"u": -3.15, "w": 1.06, "z_bot": wz0, "z_top": wz1},
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 3.15, "w": 1.06, "z_bot": wz0, "z_top": wz1},
        ],
        "back": [
            {"u": -2.8, "w": 1.06, "z_bot": wz0, "z_top": wz1},
            {"u": 2.8, "w": 1.06, "z_bot": wz0, "z_top": wz1},
        ],
        "left": [{"u": 0.0, "w": 1.02, "z_bot": wz0, "z_top": wz1}],
        "right": [{"u": 0.0, "w": 1.02, "z_bot": wz0, "z_top": wz1}],
    }
    part_story_shell(bm, w1, d1, z_fl, h1, WALL_THICK, MAT_IDX["limestone"], MAT_IDX["plaster"], ops1)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z_fl, z_fl + h1 - 0.04, mat_stone=MAT_IDX["stone"])
    # Limestone cornice belt course
    bm_add_box(bm, (w1 + 0.36, d1 + 0.36, 0.18), center=(0.0, 0.0, z_fl + h1 - 0.04), mat_idx=MAT_IDX["limestone"])

    # Flemish brick upper council hall with muurankers
    z2 = z_fl + h1
    uw0, uw1 = z2 + 0.85, z2 + 2.25
    ops2 = {
        "front": [
            {"u": -3.45, "w": 1.02, "z_bot": uw0, "z_top": uw1},
            {"u": -1.15, "w": 1.02, "z_bot": uw0, "z_top": uw1},
            {"u": 1.15, "w": 1.02, "z_bot": uw0, "z_top": uw1},
            {"u": 3.45, "w": 1.02, "z_bot": uw0, "z_top": uw1},
        ],
        "back": [
            {"u": -2.8, "w": 1.00, "z_bot": uw0, "z_top": uw1},
            {"u": 2.8, "w": 1.00, "z_bot": uw0, "z_top": uw1},
        ],
        "left": [{"u": 0.0, "w": 0.98, "z_bot": uw0, "z_top": uw1}],
        "right": [{"u": 0.0, "w": 0.98, "z_bot": uw0, "z_top": uw1}],
    }
    part_story_shell(bm, w2, d2, z2, h2, WALL_THICK, MAT_IDX["brick"], MAT_IDX["plaster"], ops2, with_floor_slab=True)
    part_corner_quoins(bm, w2 + 0.06, d2 + 0.06, z2, eave_z - 0.04, mat_stone=MAT_IDX["limestone"])
    part_muurankers(bm, [-4.3, -2.3, 0.0, 2.3, 4.3], -d2 * 0.5, eave_z - 0.42, -1.0)

    # Steep blue-slate roof with 5-step Flemish trapgevels + dormer + civic belfry cupola turret
    part_pitched_roof(bm, w2, d2, eave_z, ridge_h, "X", MAT_IDX["slate"], MAT_IDX["brick"], MAT_IDX["timber_dark"], style="stepped_gable", steps=5, overhang_eave=0.48)
    part_dormer(bm, 0.0, -d2 * 0.30, eave_z + 0.95, w=1.78, d=1.65, h=1.45, mat_wall=MAT_IDX["brick"], mat_roof=MAT_IDX["slate"])
    part_cupola(bm, eave_z + ridge_h)

    part_door_assembly(bm, (0.0, -d1 * 0.5), 0.0, z_fl, dw, dh, style="arched", mat_stone=MAT_IDX["limestone"])
    part_entrance_stairs(bm, (0.0, -d1 * 0.5 - 0.04), 0.0, z_fl, width=2.45, steps=3, embed_depth=0.90)

    for wx in (-3.15, 3.15):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, wz0, 1.06, 1.38, mat_stone=MAT_IDX["limestone"])
    for wx in (-3.45, -1.15, 1.15, 3.45):
        part_window_assembly(bm, (wx, -d2 * 0.5), 0.0, uw0, 1.02, 1.40, mat_stone=MAT_IDX["limestone"])
    for wx in (-2.8, 2.8):
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, wz0, 1.06, 1.38)
        part_window_assembly(bm, (wx, d2 * 0.5), math.pi, uw0, 1.00, 1.40)
    for sx, syaw in ((-w1 * 0.5, -math.pi * 0.5), (w1 * 0.5, math.pi * 0.5)):
        part_window_assembly(bm, (sx, 0.0), syaw, wz0, 1.02, 1.38)
    for sx, syaw in ((-w2 * 0.5, -math.pi * 0.5), (w2 * 0.5, math.pi * 0.5)):
        part_window_assembly(bm, (sx, 0.0), syaw, uw0, 0.98, 1.40)

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w1, d1, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=True, embed_depth=1.40)
    return col, set(), (0.0, -d1 * 0.5 - 2.40)


# ---------------------------------------------------------------------------
# 4. Quay Warehouse & Hoist Jib Crane
# ---------------------------------------------------------------------------

def build_quay_warehouse_crane(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "quay_warehouse_crane"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w1, d1 = 9.6, 6.2
    z_fl = 0.60
    h1 = 3.15
    h2 = 2.95
    eave_z = z_fl + h1 + h2
    ridge_h = 3.80

    part_foundation_plinth(bm, w1, d1, z_fl, embed_depth=1.40)

    dw, dh = 1.90, 2.45
    wz0, wz1 = z_fl + 1.05, z_fl + 2.25
    ops1 = {
        "front": [
            {"u": -2.8, "w": 1.02, "z_bot": wz0, "z_top": wz1},
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 2.8, "w": 1.02, "z_bot": wz0, "z_top": wz1},
        ],
        "back": [
            {"u": -2.4, "w": 1.02, "z_bot": wz0, "z_top": wz1},
            {"u": 2.4, "w": 1.02, "z_bot": wz0, "z_top": wz1},
        ],
    }
    part_story_shell(bm, w1, d1, z_fl, h1, WALL_THICK, MAT_IDX["brick"], MAT_IDX["wood_planks"], ops1)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z_fl, z_fl + h1 - 0.04)

    z2 = z_fl + h1
    uw0, uw1 = z2 + 0.85, z2 + 2.05
    ops2 = {
        "front": [
            {"u": -2.9, "w": 0.98, "z_bot": uw0, "z_top": uw1},
            {"u": 0.0, "w": 1.48, "z_bot": z2 + 0.12, "z_top": z2 + 2.28},
            {"u": 2.9, "w": 0.98, "z_bot": uw0, "z_top": uw1},
        ],
        "back": [
            {"u": -2.6, "w": 0.98, "z_bot": uw0, "z_top": uw1},
            {"u": 2.6, "w": 0.98, "z_bot": uw0, "z_top": uw1},
        ],
    }
    part_story_shell(bm, w1, d1, z2, h2, WALL_THICK, MAT_IDX["brick"], MAT_IDX["wood_planks"], ops2, with_floor_slab=True)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z2, eave_z - 0.04)
    part_muurankers(bm, [-4.1, -1.65, 1.65, 4.1], -d1 * 0.5, eave_z - 0.36, -1.0)

    part_pitched_roof(bm, w1, d1, eave_z, ridge_h, "X", MAT_IDX["slate"], MAT_IDX["brick"], MAT_IDX["timber_dark"], style="stepped_gable", steps=5)
    # Loading hoist dormer + sturdy oak jib beam & hanging rope/hook
    part_dormer(bm, 0.0, -d1 * 0.32, eave_z + 0.55, w=2.05, d=1.80, h=1.65, mat_wall=MAT_IDX["brick"], mat_roof=MAT_IDX["slate"], with_hoist=True)
    jib_y_end = -d1 * 0.5 - 2.15
    jib_z = eave_z + 2.60
    part_beam(bm, (0.0, -d1 * 0.30, jib_z), (0.0, jib_y_end, jib_z), 0.24, 0.26, MAT_IDX["timber_dark"])
    part_beam(bm, (0.0, -d1 * 0.5 - 0.05, jib_z - 0.95), (0.0, -d1 * 0.5 - 1.05, jib_z - 0.08), 0.16, 0.16, MAT_IDX["timber_dark"])
    bm_add_cylinder(bm, 0.036, 0.036, 4.80, segments=8, center=(0.0, jib_y_end + 0.12, jib_z - 2.45), mat_idx=MAT_IDX["rope"])
    bm_add_box(bm, (0.20, 0.20, 0.26), center=(0.0, jib_y_end + 0.12, jib_z - 4.92), mat_idx=MAT_IDX["iron"])

    part_door_assembly(bm, (0.0, -d1 * 0.5), 0.0, z_fl, dw, dh, style="barn")
    part_entrance_stairs(bm, (0.0, -d1 * 0.5 - 0.04), 0.0, z_fl, width=2.40, steps=2, embed_depth=0.90)
    part_door_assembly(bm, (0.0, -d1 * 0.5), 0.0, z2 + 0.10, 1.48, 2.16, style="double")

    for wx in (-2.8, 2.8):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, wz0, 1.02, 1.20, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.9, 2.9):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, uw0, 0.98, 1.20, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.4, 2.4):
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, wz0, 1.02, 1.20)
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, uw0, 0.98, 1.20)

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w1, d1, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=True, embed_depth=1.40)
    return col, set(), (0.0, -d1 * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 5. Upgraded Open-Beam Smithy Workshop
# ---------------------------------------------------------------------------

def build_smithy_workshop(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "smithy_workshop"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w, d = 6.8, 5.2
    z_fl = 0.28
    h = 3.10
    eave_z = z_fl + h
    ridge_h = 2.65

    part_foundation_plinth(bm, w, d, z_fl, embed_depth=PLINTH_EMBED_FLAT)

    # Back stone forge room enclosing rear half (depth 3.1m), open timber porch facing -Y (Godot +Z)
    rear_d = 3.15
    rear_cy = d * 0.5 - rear_d * 0.5
    ops_r = {
        "front": [{"u": 0.95, "w": 1.24, "z_bot": z_fl, "z_top": z_fl + 2.25}],
        "back": [{"u": 0.0, "w": 1.02, "z_bot": z_fl + 1.05, "z_top": z_fl + 2.15}],
    }
    part_story_shell(bm, w, rear_d, z_fl, h, WALL_THICK, MAT_IDX["stone"], MAT_IDX["stone"], ops_r, cx=0.0, cy=rear_cy)
    part_door_assembly(bm, (0.95, rear_cy - rear_d * 0.5), 0.0, z_fl, 1.24, 2.25, style="single")
    part_window_assembly(bm, (0.0, rear_cy + rear_d * 0.5), math.pi, z_fl + 1.05, 1.02, 1.10)

    # Open front forge canopy posts + heavy crossbeam + diagonal knee-braces
    front_y = -d * 0.5 + 0.16
    for px in (-w * 0.5 + 0.18, 0.0, w * 0.5 - 0.18):
        bm_add_box(bm, (0.36, 0.36, 0.42), center=(px, front_y, z_fl + 0.14), mat_idx=MAT_IDX["limestone"])
        part_beam(bm, (px, front_y, z_fl + 0.34), (px, front_y, eave_z), 0.20, 0.20, MAT_IDX["timber_dark"])
    part_beam(bm, (-w * 0.5, front_y, eave_z - 0.08), (w * 0.5, front_y, eave_z - 0.08), 0.22, 0.22, MAT_IDX["timber_dark"])
    for sx in (-1.0, 1.0):
        part_beam(bm, (sx * (w * 0.5 - 0.18), front_y, eave_z - 0.72), (sx * (w * 0.5 - 0.90), front_y, eave_z - 0.08), 0.13, 0.13, MAT_IDX["timber_dark"])
        part_beam(bm, (sx * (w * 0.5 - 0.18), front_y, eave_z - 0.72), (sx * (w * 0.5 - 0.18), front_y + 0.78, eave_z - 0.08), 0.13, 0.13, MAT_IDX["timber_dark"])

    # Unified slate gable roof covering enclosed room + open forge bay
    part_pitched_roof(bm, w, d, eave_z, ridge_h, "X", MAT_IDX["slate"], MAT_IDX["stone"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.46, overhang_gable=0.38)

    # Stone hearth & chimney aligned to Godot forge light (-1.5, 1.65, 0.9) & smoke (-1.5, 4.4, -0.8)
    hx, hy = -1.5, -0.75
    bm_add_box(bm, (1.65, 1.15, 1.02), center=(hx, hy, z_fl + 0.51), mat_idx=MAT_IDX["stone"])
    bm_add_box(bm, (1.10, 0.65, 0.14), center=(hx, hy - 0.08, z_fl + 1.08), mat_idx=MAT_IDX["iron"])
    part_chimney(bm, (hx, hy + 1.25), z_fl + 1.1, eave_z + ridge_h + 0.95, w=1.08)

    # Stone anvil stump & forged iron anvil + oak quenching barrel
    bm_add_cylinder(bm, 0.30, 0.34, 0.56, segments=10, center=(1.45, -1.35, z_fl + 0.28), mat_idx=MAT_IDX["timber"])
    bm_add_box(bm, (0.42, 0.22, 0.24), center=(1.45, -1.35, z_fl + 0.68), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (0.72, 0.18, 0.14), center=(1.48, -1.35, z_fl + 0.84), mat_idx=MAT_IDX["iron"])
    bm_add_cylinder(bm, 0.31, 0.29, 0.78, segments=10, center=(-2.65, -1.45, z_fl + 0.39), mat_idx=MAT_IDX["timber"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w, rear_d, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=True, embed_depth=PLINTH_EMBED_FLAT, extra_boxes=[
        ((w, d, 0.30), (0.0, 0.0, eave_z + ridge_h * 0.42)),
    ])
    return col, set(), (0.0, -d * 0.5 - 1.90)


# ---------------------------------------------------------------------------
# 6. St. Martin's Hilltop Parish Church (Gothic limestone nave, tower & spire)
# ---------------------------------------------------------------------------

def build_parish_church(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "parish_church"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    z_fl = 0.65
    embed = PLINTH_EMBED_HILL

    # Fitted stone foundation plinths matching Tower, Nave & Apse footprints cleanly (no protruding wooden planks!)
    part_foundation_plinth(bm, 14.8, 9.6, z_fl, embed_depth=embed, mat_stone=MAT_IDX["stone"], mat_floor=MAT_IDX["stone"], mat_trim=MAT_IDX["limestone"], cx=1.0, cy=0.0)
    part_foundation_plinth(bm, 5.6, 5.6, z_fl, embed_depth=embed, mat_stone=MAT_IDX["stone"], mat_floor=MAT_IDX["stone"], mat_trim=MAT_IDX["limestone"], cx=-6.2, cy=0.0)
    part_foundation_plinth(bm, 4.8, 6.8, z_fl, embed_depth=embed, mat_stone=MAT_IDX["stone"], mat_floor=MAT_IDX["stone"], mat_trim=MAT_IDX["limestone"], cx=10.6, cy=0.0)

    # Nave centered at x=+1.0 (14.8m x 9.6m, tall 7.6m walls, steep slate roof)
    nave_cx, nave_w, nave_d, nave_h = 1.0, 14.8, 9.6, 7.6
    win_z0, win_z1 = z_fl + 2.05, z_fl + 5.85
    nave_ops = {
        "front": [
            {"u": -3.8, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
            {"u": 0.0, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
            {"u": 3.8, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
        ],
        "back": [
            {"u": -3.8, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
            {"u": 0.0, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
            {"u": 3.8, "w": 1.24, "z_bot": win_z0, "z_top": win_z1},
        ],
    }
    part_story_shell(bm, nave_w, nave_d, z_fl, nave_h, 0.48, MAT_IDX["limestone"], MAT_IDX["plaster"], nave_ops, cx=nave_cx, cy=0.0)
    part_pitched_roof(bm, nave_w, nave_d, z_fl + nave_h, 5.4, "X", MAT_IDX["slate"], MAT_IDX["limestone"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.58, overhang_gable=0.40, cx=nave_cx, cy=0.0)

    # Nave stepped Gothic buttresses & stained-glass lancets on south (-Y) & north (+Y)
    for bx in (-1.9, 1.9, 5.7):
        part_buttress(bm, (nave_cx + bx, -nave_d * 0.5), (0.0, -1.0), z_fl, z_fl + 6.4, width=0.72, depth=1.08)
        part_buttress(bm, (nave_cx + bx, nave_d * 0.5), (0.0, 1.0), z_fl, z_fl + 6.4, width=0.72, depth=1.08)
    for wx in (-3.8, 0.0, 3.8):
        part_window_assembly(bm, (nave_cx + wx, -nave_d * 0.5), 0.0, win_z0, 1.24, 3.80, style="lancet", mat_glass=MAT_IDX["stained_glass"], mat_stone=MAT_IDX["limestone"], recess=0.16)
        part_window_assembly(bm, (nave_cx + wx, nave_d * 0.5), math.pi, win_z0, 1.24, 3.80, style="lancet", mat_glass=MAT_IDX["stained_glass"], mat_stone=MAT_IDX["limestone"], recess=0.16)

    # East Chancel Apse at x=+10.6 (4.8m x 6.8m)
    ap_cx, ap_w, ap_d, ap_h = 10.6, 4.8, 6.8, 5.8
    part_story_shell(bm, ap_w, ap_d, z_fl, ap_h, 0.44, MAT_IDX["limestone"], MAT_IDX["plaster"], {
        "right": [{"u": 0.0, "w": 1.40, "z_bot": z_fl + 1.8, "z_top": z_fl + 4.9}],
        "front": [{"u": 0.0, "w": 1.05, "z_bot": z_fl + 1.8, "z_top": z_fl + 4.7}],
        "back": [{"u": 0.0, "w": 1.05, "z_bot": z_fl + 1.8, "z_top": z_fl + 4.7}],
    }, cx=ap_cx, cy=0.0)
    part_pitched_roof(bm, ap_w, ap_d, z_fl + ap_h, 3.0, "X", MAT_IDX["slate"], MAT_IDX["limestone"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.42, overhang_gable=0.32, cx=ap_cx, cy=0.0)
    part_window_assembly(bm, (ap_cx + ap_w * 0.5, 0.0), math.pi * 0.5, z_fl + 1.8, 1.40, 3.10, style="lancet", mat_glass=MAT_IDX["stained_glass"], recess=0.16)
    part_window_assembly(bm, (ap_cx, -ap_d * 0.5), 0.0, z_fl + 1.8, 1.05, 2.90, style="lancet", mat_glass=MAT_IDX["stained_glass"], recess=0.16)
    part_window_assembly(bm, (ap_cx, ap_d * 0.5), math.pi, z_fl + 1.8, 1.05, 2.90, style="lancet", mat_glass=MAT_IDX["stained_glass"], recess=0.16)

    # Massive 3-stage West Belfry Tower at x=-6.2 (5.6m x 5.6m) + 29m peak spire!
    tw_cx, tw_w, tw_h1 = -6.2, 5.6, 15.2
    dw, dh = DOOR_CHURCH
    tw_ops = {
        "front": [
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 0.0, "w": 1.35, "z_bot": z_fl + 6.5, "z_top": z_fl + 10.1},
        ],
    }
    part_story_shell(bm, tw_w, tw_w, z_fl, tw_h1, 0.52, MAT_IDX["limestone"], MAT_IDX["plaster"], tw_ops, cx=tw_cx, cy=0.0)
    # Corner tower buttresses
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            part_buttress(bm, (tw_cx + sx * (tw_w * 0.5 - 0.15), sy * (tw_w * 0.5)), (0.0, sy), z_fl, z_fl + 12.6, width=0.80, depth=0.92)
    # String courses / belt molding
    for zb in (z_fl + 5.6, z_fl + 11.4, z_fl + tw_h1):
        bm_add_box(bm, (tw_w + 0.48, tw_w + 0.48, 0.34), center=(tw_cx, 0.0, zb), mat_idx=MAT_IDX["stone"])
    # Belfry upper stage (4.9m x 4.9m x 4.0m) with dark timber louvered vents
    bf_z0, bf_h = z_fl + tw_h1, 4.0
    bm_add_box(bm, (4.9, 4.9, bf_h), center=(tw_cx, 0.0, bf_z0 + bf_h * 0.5), mat_idx=MAT_IDX["limestone"])
    bm_add_box(bm, (5.38, 5.38, 0.36), center=(tw_cx, 0.0, bf_z0 + bf_h + 0.14), mat_idx=MAT_IDX["stone"])
    for lyaw, lpos in ((0.0, (tw_cx, -2.50)), (math.pi, (tw_cx, 2.50)), (math.pi * 0.5, (tw_cx + 2.50, 0.0)), (-math.pi * 0.5, (tw_cx - 2.50, 0.0))):
        org = (lpos[0], lpos[1], bf_z0 + 2.0)
        if abs(lyaw) < 0.1 or abs(lyaw - math.pi) < 0.1:
            bm_add_box(bm, (1.55, 0.14, 2.25), center=org, mat_idx=MAT_IDX["timber_dark"])
        else:
            bm_add_box(bm, (0.14, 1.55, 2.25), center=org, mat_idx=MAT_IDX["timber_dark"])
    # Tall octagonal slate spire + wrought-iron cross finial (~29m peak)
    spire_base = bf_z0 + bf_h + 0.30
    bm_add_cylinder(bm, 3.25, 0.12, 11.4, segments=8, center=(tw_cx, 0.0, spire_base + 5.7), mat_idx=MAT_IDX["slate"])
    bm_add_cylinder(bm, 0.08, 0.08, 2.15, segments=6, center=(tw_cx, 0.0, spire_base + 12.2), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (1.15, 0.12, 0.14), center=(tw_cx, 0.0, spire_base + 12.65), mat_idx=MAT_IDX["iron"])

    # Grand Gothic West Portal facing South (-Y -> Godot +Z down Church Hill!) + stone steps
    part_door_assembly(bm, (tw_cx, -tw_w * 0.5), 0.0, z_fl, dw, dh, style="church", mat_stone=MAT_IDX["limestone"], recess=0.18)
    part_entrance_stairs(bm, (tw_cx, -tw_w * 0.5 - 0.04), 0.0, z_fl, width=2.85, steps=3, embed_depth=1.40)
    part_window_assembly(bm, (tw_cx, -tw_w * 0.5), 0.0, z_fl + 6.5, 1.35, 3.60, style="lancet", mat_glass=MAT_IDX["stained_glass"], recess=0.18)

    _finalize_body(col, rid, bm, mats, bevel_w=0.018)
    # Solid exterior collider aligned exactly to Nave (cx=1.0) + Tower (cx=-6.2) + Apse (cx=10.6) so player can NEVER clip inside!
    build_building_colliders(col, rid, nave_w, nave_d, z_fl, z_fl + nave_h, 5.4, 0.48, interior_ready=False, embed_depth=embed, cx=nave_cx, cy=0.0, extra_boxes=[
        ((tw_w + 0.4, tw_w + 0.4, tw_h1 + bf_h + embed), (tw_cx, 0.0, -embed + (tw_h1 + bf_h + embed) * 0.5)),
        ((ap_w + 0.2, ap_d + 0.2, ap_h + embed), (ap_cx, 0.0, -embed + (ap_h + embed) * 0.5)),
    ])
    return col, set(), (tw_cx, -tw_w * 0.5 - 2.65)


# ---------------------------------------------------------------------------
# 7. Hilltop Flemish Post-Windmill (Standaardmolen)
#    Windshaft hub aligns strictly with Godot WindmillSailsPivot (0, 9.4, 3.45)
# ---------------------------------------------------------------------------

def build_post_windmill(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "post_windmill"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    embed = PLINTH_EMBED_HILL
    # 4 heavy stone corner foundation piers on mound
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bm_add_box(bm, (1.45, 1.45, embed + 1.25), center=(sx * 2.55, sy * 2.55, -embed + (embed + 1.25) * 0.5), mat_idx=MAT_IDX["stone"])
    # Central masonry drum pad
    bm_add_box(bm, (6.2, 6.2, embed + 0.45), center=(0.0, 0.0, -embed + (embed + 0.45) * 0.5), mat_idx=MAT_IDX["stone"])

    # Heavy crossed oak sole-beams (kruisplaten)
    part_beam(bm, (-2.8, 0.0, 0.95), (2.8, 0.0, 0.95), 0.52, 0.52, MAT_IDX["timber_dark"])
    part_beam(bm, (0.0, -2.8, 1.05), (0.0, 2.8, 1.05), 0.52, 0.52, MAT_IDX["timber_dark"])

    # Central octagonal oak main post (standaard)
    bm_add_cylinder(bm, 0.68, 0.52, 5.2, segments=8, center=(0.0, 0.0, 2.95), mat_idx=MAT_IDX["timber_dark"])
    # 4 diagonal oak quarter-bars (schoren) bracing main post from piers
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            part_beam(bm, (sx * 2.45, sy * 2.45, 1.12), (sx * 0.25, sy * 0.25, 3.85), 0.34, 0.34, MAT_IDX["timber"])

    # Elevated planked oak 2-story mill-house (z=3.60..10.80, front face at y=-2.90)
    mw, md, mz0, mh = 4.8, 5.8, 3.60, 7.20
    ops_m = {
        "back": [{"u": 0.0, "w": 1.18, "z_bot": mz0 + 0.20, "z_top": mz0 + 2.35}],
        "left": [{"u": -1.1, "w": 0.72, "z_bot": mz0 + 3.8, "z_top": mz0 + 4.7}],
        "right": [{"u": 1.1, "w": 0.72, "z_bot": mz0 + 3.8, "z_top": mz0 + 4.7}],
    }
    part_story_shell(bm, mw, md, mz0, mh, 0.26, MAT_IDX["wood_planks"], MAT_IDX["wood_planks"], ops_m, with_floor_slab=True)
    # Corner oak framing beams & horizontal belly belt
    part_timber_frame_story(bm, mw, md, mz0, mz0 + mh, bays_x=2, bays_y=2, beam=0.20, mat_timber=MAT_IDX["timber_dark"], with_braces=False)
    # Slate pitched mill cap roof
    part_pitched_roof(bm, mw, md, mz0 + mh, 2.35, "Y", MAT_IDX["slate"], MAT_IDX["wood_planks"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.40, overhang_gable=0.32)

    # Rear (+Y -> Godot -Z) covered miller's door + steep timber access stairs + handrails + turning tail-pole!
    part_door_assembly(bm, (0.0, md * 0.5), math.pi, mz0 + 0.12, 1.18, 2.15, style="single", recess=0.06)
    bm_add_box(bm, (2.25, 1.25, 0.22), center=(0.0, md * 0.5 + 0.62, mz0 + 0.06), mat_idx=MAT_IDX["timber_dark"])
    # Twin stair stringers from gallery down to ground at y=+7.6
    for sx in (-0.58, 0.58):
        part_beam(bm, (sx, md * 0.5 + 1.18, mz0), (sx, md * 0.5 + 4.45, 0.0), 0.16, 0.24, MAT_IDX["timber_dark"])
        part_beam(bm, (sx, md * 0.5 + 1.18, mz0 + 0.92), (sx, md * 0.5 + 4.45, 0.95), 0.09, 0.09, MAT_IDX["timber"])
    for si in range(11):
        t = (si + 0.5) / 11.0
        sy = md * 0.5 + 1.18 + t * 3.27
        sz = mz0 * (1.0 - t)
        bm_add_box(bm, (1.10, 0.30, 0.08), center=(0.0, sy, sz), mat_idx=MAT_IDX["wood_planks"])
    # Heavy diagonal tail-pole (kruipaal) reaching down behind the mill
    part_beam(bm, (0.0, md * 0.5 - 0.1, mz0 + 1.85), (0.0, md * 0.5 + 6.45, 1.10), 0.28, 0.28, MAT_IDX["timber_dark"])

    # Shuttered side windows
    part_window_assembly(bm, (-mw * 0.5, -1.1), -math.pi * 0.5, mz0 + 3.8, 0.72, 0.90)
    part_window_assembly(bm, (mw * 0.5, 1.1), math.pi * 0.5, mz0 + 3.8, 0.72, 0.90)

    # Front (-Y -> Godot +Z) iron windshaft bearing collar aligned EXACTLY to Godot WindmillSailsPivot (0, 9.4, 3.45)!
    bm_add_cylinder(bm, 0.48, 0.44, 0.85, segments=12, center=(0.0, -md * 0.5 - 0.28, 9.40), rot_euler=(math.pi * 0.5, 0.0, 0.0), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (1.15, 0.22, 1.15), center=(0.0, -md * 0.5 - 0.05, 9.40), mat_idx=MAT_IDX["timber_dark"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, mw, md, mz0, mz0 + mh, 2.35, 0.26, interior_ready=True, embed_depth=0.0, extra_boxes=[
        ((6.4, 6.4, embed + 0.55), (0.0, 0.0, -embed + (embed + 0.55) * 0.5)),
        ((1.3, 1.3, 3.8), (0.0, 0.0, 1.9)),
    ])
    return col, set(), (0.0, -md * 0.5 - 2.0)


# ---------------------------------------------------------------------------
# 8. Canal Bank Brick Watermill
#    Wheel bearing aligns strictly with Godot WatermillWheelPivot (0, 0.65, 3.45)
# ---------------------------------------------------------------------------

def build_canal_watermill(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "canal_watermill"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w1, d1 = 8.6, 5.8
    z_fl = 0.52
    h1 = 2.95
    jetty = 0.22
    w2, d2 = w1 + jetty * 2.0, d1 + jetty * 2.0
    h2 = 2.55
    eave_z = z_fl + h1 + h2
    ridge_h = 3.55
    embed = 2.0

    part_foundation_plinth(bm, w1, d1, z_fl, embed_depth=embed, mat_stone=MAT_IDX["stone"], mat_trim=MAT_IDX["limestone"])

    wz0, wz1 = z_fl + WIN_SILL_Z, z_fl + WIN_SILL_Z + 1.16
    ops1 = {
        "front": [
            {"u": -2.7, "w": 0.96, "z_bot": wz0, "z_top": wz1},
            {"u": 2.7, "w": 0.96, "z_bot": wz0, "z_top": wz1},
        ],
        "back": [
            {"u": -2.5, "w": 0.96, "z_bot": wz0, "z_top": wz1},
            {"u": 0.0, "w": DOOR_SINGLE[0], "z_bot": z_fl, "z_top": z_fl + DOOR_SINGLE[1]},
            {"u": 2.5, "w": 0.96, "z_bot": wz0, "z_top": wz1},
        ],
    }
    part_story_shell(bm, w1, d1, z_fl, h1, WALL_THICK, MAT_IDX["brick"], MAT_IDX["plaster"], ops1)
    part_corner_quoins(bm, w1 + 0.06, d1 + 0.06, z_fl, z_fl + h1 - 0.04)

    # Jettied timber-framed upper milling loft
    z2 = z_fl + h1
    uw0, uw1 = z2 + 0.85, z2 + 1.98
    ops2 = {
        "front": [
            {"u": -2.8, "w": 0.92, "z_bot": uw0, "z_top": uw1},
            {"u": 0.0, "w": 0.92, "z_bot": uw0, "z_top": uw1},
            {"u": 2.8, "w": 0.92, "z_bot": uw0, "z_top": uw1},
        ],
        "back": [
            {"u": -2.4, "w": 0.92, "z_bot": uw0, "z_top": uw1},
            {"u": 2.4, "w": 0.92, "z_bot": uw0, "z_top": uw1},
        ],
    }
    part_story_shell(bm, w2, d2, z2, h2, WALL_THICK, MAT_IDX["plaster"], MAT_IDX["wood_planks"], ops2, with_floor_slab=True)
    part_timber_frame_story(bm, w2, d2, z2, eave_z, bays_x=4, bays_y=2, beam=0.16, mat_timber=MAT_IDX["timber_dark"], with_braces=True)
    part_corbel_row(bm, w1, -d1 * 0.5 - 0.02, z2 - 0.02, count=5, outward_sign=-1.0)
    part_corbel_row(bm, w1, d1 * 0.5 + 0.02, z2 - 0.02, count=5, outward_sign=1.0)

    part_pitched_roof(bm, w2, d2, eave_z, ridge_h, "X", MAT_IDX["slate"], MAT_IDX["plaster"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.48)
    part_dormer(bm, 0.0, d2 * 0.30, eave_z + 0.72, w=1.65, d=1.55, h=1.35, mat_wall=MAT_IDX["plaster"], mat_roof=MAT_IDX["slate"])
    part_chimney(bm, (w2 * 0.32, -0.35), eave_z + 0.9, eave_z + ridge_h + 0.95, w=0.84)

    # Canal-facing (-Y -> Godot +Z) stone wheel-race arch & iron axle bearing housing at (0, -2.95, 0.65)!
    bm_add_box(bm, (2.35, 0.42, 2.35), center=(0.0, -d1 * 0.5 - 0.08, 1.05), mat_idx=MAT_IDX["limestone"])
    bm_add_box(bm, (1.65, 0.24, 1.75), center=(0.0, -d1 * 0.5 - 0.16, 0.85), mat_idx=MAT_IDX["timber_dark"])
    bm_add_cylinder(bm, 0.36, 0.36, 0.62, segments=12, center=(0.0, -d1 * 0.5 - 0.28, 0.65), rot_euler=(math.pi * 0.5, 0.0, 0.0), mat_idx=MAT_IDX["iron"])

    # Land-facing (+Y -> Godot -Z) arched miller's oak door + stone stoop steps!
    part_door_assembly(bm, (0.0, d1 * 0.5), math.pi, z_fl, DOOR_SINGLE[0], DOOR_SINGLE[1], style="arched")
    part_entrance_stairs(bm, (0.0, d1 * 0.5 + 0.04), math.pi, z_fl, width=1.80, steps=3, embed_depth=1.10)

    for wx in (-2.7, 2.7):
        part_window_assembly(bm, (wx, -d1 * 0.5), 0.0, wz0, 0.96, 1.16, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.8, 0.0, 2.8):
        part_window_assembly(bm, (wx, -d2 * 0.5), 0.0, uw0, 0.92, 1.13, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.5, 2.5):
        part_window_assembly(bm, (wx, d1 * 0.5), math.pi, wz0, 0.96, 1.16, mat_shutter=MAT_IDX["shutter"])
    for wx in (-2.4, 2.4):
        part_window_assembly(bm, (wx, d2 * 0.5), math.pi, uw0, 0.92, 1.13, mat_shutter=MAT_IDX["shutter"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w1, d1, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=True, embed_depth=embed)
    return col, set(), (0.0, -d1 * 0.5 - 2.2)


# ---------------------------------------------------------------------------
# 9. West Valley Flemish Longhouse (Langgevelboerderij — living wing + barn)
# ---------------------------------------------------------------------------

def build_farm_longhouse(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "farm_longhouse"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w, d = 16.8, 7.0
    z_fl = 0.50
    h = 3.85
    eave_z = z_fl + h
    ridge_h = 4.45
    embed = 2.20

    part_foundation_plinth(bm, w, d, z_fl, embed_depth=embed)

    # Left half: brick living quarters (x in [-8.4..+0.4]), Right half: timber-framed barn wing (x in [+0.4..+8.4])
    dw, dh = DOOR_SINGLE
    bw, bh = DOOR_BARN
    wz0, wz1 = z_fl + WIN_SILL_Z, z_fl + WIN_SILL_Z + 1.16
    ops = {
        "front": [
            {"u": -6.2, "w": 0.98, "z_bot": wz0, "z_top": wz1},
            {"u": -4.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": -1.8, "w": 0.98, "z_bot": wz0, "z_top": wz1},
            {"u": 3.4, "w": bw, "z_bot": z_fl, "z_top": z_fl + bh},
            {"u": 6.8, "w": 0.92, "z_bot": z_fl + 1.25, "z_top": z_fl + 2.25},
        ],
        # Note: back (+Y) wall runs +X -> -X, so u = -x!
        "back": [
            {"u": 5.6, "w": 0.98, "z_bot": wz0, "z_top": wz1},
            {"u": 2.4, "w": 0.98, "z_bot": wz0, "z_top": wz1},
            {"u": -3.6, "w": bw, "z_bot": z_fl, "z_top": z_fl + bh},
        ],
        "left": [{"u": 0.0, "w": 0.96, "z_bot": wz0, "z_top": wz1}],
    }
    part_story_shell(bm, w, d, z_fl, h, WALL_THICK, MAT_IDX["brick"], MAT_IDX["plaster"], ops)
    part_corner_quoins(bm, w + 0.06, d + 0.06, z_fl, eave_z - 0.06)
    # Timber framing posts accenting the right barn wing
    part_timber_frame_story(bm, 8.0, d + 0.04, z_fl, eave_z, bays_x=3, bays_y=2, beam=0.18, mat_timber=MAT_IDX["timber_dark"], with_braces=True, cx=4.4, cy=0.0)
    part_muurankers(bm, [-7.2, -5.0, -2.9, -0.6], -d * 0.5, eave_z - 0.45, -1.0)

    # Unified sweeping golden-thatch gable roof + brick hearth chimney + hayloft dormer
    part_pitched_roof(bm, w, d, eave_z, ridge_h, "X", MAT_IDX["thatch"], MAT_IDX["brick"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.62, overhang_gable=0.44, roof_thick=0.30)
    part_chimney(bm, (-5.2, 0.4), eave_z + 1.2, eave_z + ridge_h + 1.15, w=1.02)
    part_dormer(bm, 3.4, -d * 0.30, eave_z + 0.85, w=1.95, d=1.65, h=1.40, mat_wall=MAT_IDX["wood_planks"], mat_roof=MAT_IDX["thatch"], with_hoist=True)

    # Living wing Dutch door + steps + green shuttered windows with flowerboxes
    part_door_assembly(bm, (-4.0, -d * 0.5), 0.0, z_fl, dw, dh, style="dutch")
    part_entrance_stairs(bm, (-4.0, -d * 0.5 - 0.04), 0.0, z_fl, width=1.82, steps=3, embed_depth=1.10)
    for wx in (-6.2, -1.8):
        part_window_assembly(bm, (wx, -d * 0.5), 0.0, wz0, 0.98, 1.16, mat_shutter=MAT_IDX["shutter"], with_flowerbox=True)
    for wx in (-5.6, -2.4):
        part_window_assembly(bm, (wx, d * 0.5), math.pi, wz0, 0.98, 1.16, mat_shutter=MAT_IDX["shutter"])
    part_window_assembly(bm, (-w * 0.5, 0.0), -math.pi * 0.5, wz0, 0.96, 1.16, mat_shutter=MAT_IDX["shutter"])
    part_window_assembly(bm, (6.8, -d * 0.5), 0.0, z_fl + 1.25, 0.92, 1.00)

    # Barn wing wide double cart doors front & back
    part_door_assembly(bm, (3.4, -d * 0.5), 0.0, z_fl, bw, bh, style="barn")
    part_entrance_stairs(bm, (3.4, -d * 0.5 - 0.04), 0.0, z_fl, width=3.10, steps=2, embed_depth=1.10)
    part_door_assembly(bm, (3.6, d * 0.5), math.pi, z_fl, bw, bh, style="barn")

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w, d, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=False, embed_depth=embed)
    return col, set(), (-4.0, -d * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 10. West Valley Livestock Timber Barn
# ---------------------------------------------------------------------------

def build_farm_timber_barn(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "farm_timber_barn"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w, d = 11.2, 6.0
    z_fl = 0.44
    h = 3.65
    eave_z = z_fl + h
    ridge_h = 3.65
    embed = 2.20

    part_foundation_plinth(bm, w, d, z_fl, embed_depth=embed)
    bw, bh = DOOR_BARN
    ops = {
        "front": [
            {"u": -3.6, "w": 0.92, "z_bot": z_fl + 1.2, "z_top": z_fl + 2.15},
            {"u": 0.0, "w": bw, "z_bot": z_fl, "z_top": z_fl + bh},
            {"u": 3.6, "w": 0.92, "z_bot": z_fl + 1.2, "z_top": z_fl + 2.15},
        ],
        "back": [{"u": 0.0, "w": bw, "z_bot": z_fl, "z_top": z_fl + bh}],
    }
    part_story_shell(bm, w, d, z_fl, h, WALL_THICK, MAT_IDX["wood_planks"], MAT_IDX["wood_planks"], ops)
    part_timber_frame_story(bm, w, d, z_fl, eave_z, bays_x=4, bays_y=2, beam=0.19, mat_timber=MAT_IDX["timber_dark"], with_braces=True, with_mid_rail=True)
    part_pitched_roof(bm, w, d, eave_z, ridge_h, "X", MAT_IDX["thatch"], MAT_IDX["wood_planks"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.58, overhang_gable=0.40, roof_thick=0.28)
    part_dormer(bm, 0.0, -d * 0.30, eave_z + 0.65, w=1.95, d=1.60, h=1.35, mat_wall=MAT_IDX["wood_planks"], mat_roof=MAT_IDX["thatch"], with_hoist=True)

    part_door_assembly(bm, (0.0, -d * 0.5), 0.0, z_fl, bw, bh, style="barn")
    part_entrance_stairs(bm, (0.0, -d * 0.5 - 0.04), 0.0, z_fl, width=3.05, steps=2, embed_depth=1.10)
    part_door_assembly(bm, (0.0, d * 0.5), math.pi, z_fl, bw, bh, style="barn")
    for wx in (-3.6, 3.6):
        part_window_assembly(bm, (wx, -d * 0.5), 0.0, z_fl + 1.2, 0.92, 0.95)

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w, d, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=False, embed_depth=embed)
    return col, set(), (0.0, -d * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 11. West Valley Farm Granary
# ---------------------------------------------------------------------------

def build_farm_granary(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "farm_granary"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    w, d = 7.2, 4.8
    z_fl = 0.72
    h = 3.25
    eave_z = z_fl + h
    ridge_h = 2.95
    embed = 2.00

    part_foundation_plinth(bm, w, d, z_fl, embed_depth=embed)
    dw, dh = DOOR_SINGLE
    ops = {
        "front": [
            {"u": -2.15, "w": 0.88, "z_bot": z_fl + 1.05, "z_top": z_fl + 2.05},
            {"u": 0.0, "w": dw, "z_bot": z_fl, "z_top": z_fl + dh},
            {"u": 2.15, "w": 0.88, "z_bot": z_fl + 1.05, "z_top": z_fl + 2.05},
        ],
    }
    part_story_shell(bm, w, d, z_fl, h, WALL_THICK, MAT_IDX["plaster"], MAT_IDX["wood_planks"], ops)
    part_timber_frame_story(bm, w, d, z_fl, eave_z, bays_x=3, bays_y=2, beam=0.16, mat_timber=MAT_IDX["timber_dark"], with_braces=True)
    part_pitched_roof(bm, w, d, eave_z, ridge_h, "X", MAT_IDX["terra"], MAT_IDX["plaster"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.46)
    part_door_assembly(bm, (0.0, -d * 0.5), 0.0, z_fl, dw, dh, style="single")
    part_entrance_stairs(bm, (0.0, -d * 0.5 - 0.04), 0.0, z_fl, width=1.80, steps=3, embed_depth=1.10)
    for wx in (-2.15, 2.15):
        part_window_assembly(bm, (wx, -d * 0.5), 0.0, z_fl + 1.05, 0.88, 1.00, mat_shutter=MAT_IDX["shutter"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, w, d, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=False, embed_depth=embed)
    return col, set(), (0.0, -d * 0.5 - 2.35)


# ---------------------------------------------------------------------------
# 12. NW Timber Toll-Gate Archway (Steenweg approach)
# ---------------------------------------------------------------------------

def build_nw_toll_gate(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "nw_toll_gate"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    embed = 1.60
    span_x = 5.4
    eave_z = 4.35
    for sx in (-1.0, 1.0):
        px = sx * (span_x * 0.5)
        bm_add_box(bm, (0.86, 0.86, embed + 1.15), center=(px, 0.0, -embed + (embed + 1.15) * 0.5), mat_idx=MAT_IDX["stone"])
        bm_add_box(bm, (0.96, 0.96, 0.14), center=(px, 0.0, 1.18), mat_idx=MAT_IDX["limestone"])
        part_beam(bm, (px, 0.0, 1.22), (px, 0.0, eave_z), 0.36, 0.36, MAT_IDX["timber_dark"])
        part_beam(bm, (px, 0.0, eave_z - 1.05), (px - sx * 1.15, 0.0, eave_z - 0.12), 0.22, 0.22, MAT_IDX["timber"])
    part_beam(bm, (-span_x * 0.5 - 0.45, 0.0, eave_z - 0.12), (span_x * 0.5 + 0.45, 0.0, eave_z - 0.12), 0.40, 0.42, MAT_IDX["timber_dark"])
    part_pitched_roof(bm, span_x + 1.2, 1.45, eave_z, 1.15, "X", MAT_IDX["slate"], MAT_IDX["timber_dark"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.35, overhang_gable=0.32)
    # Hanging wrought-iron toll lantern at center
    bm_add_cylinder(bm, 0.025, 0.025, 0.55, segments=6, center=(0.0, 0.0, eave_z - 0.55), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (0.24, 0.24, 0.32), center=(0.0, 0.0, eave_z - 0.92), mat_idx=MAT_IDX["window_warm"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, 0.86, 0.86, 0.0, 0.0, 0.0, WALL_THICK, interior_ready=False, embed_depth=0.0, extra_boxes=[
        ((0.88, 0.88, eave_z + embed), (-span_x * 0.5, 0.0, -embed + (eave_z + embed) * 0.5)),
        ((0.88, 0.88, eave_z + embed), (span_x * 0.5, 0.0, -embed + (eave_z + embed) * 0.5)),
        ((span_x + 1.4, 1.6, 0.65), (0.0, 0.0, eave_z + 0.2)),
    ])
    return col, set(), (0.0, -1.6)


# ---------------------------------------------------------------------------
# 13. Churchyard Lychgate
# ---------------------------------------------------------------------------

def build_church_lychgate(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "church_lychgate"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    embed = 1.60
    eave_z = 3.25
    for sx in (-1.0, 1.0):
        px = sx * 2.15
        bm_add_box(bm, (0.68, 1.45, embed + 0.95), center=(px, 0.0, -embed + (embed + 0.95) * 0.5), mat_idx=MAT_IDX["stone"])
        bm_add_box(bm, (0.76, 1.54, 0.12), center=(px, 0.0, 0.98), mat_idx=MAT_IDX["limestone"])
        for sy in (-0.52, 0.52):
            part_beam(bm, (px, sy, 1.00), (px, sy, eave_z), 0.24, 0.24, MAT_IDX["timber_dark"])
        part_beam(bm, (px, 0.0, eave_z - 0.82), (px - sx * 0.82, 0.0, eave_z - 0.10), 0.16, 0.16, MAT_IDX["timber"])
    for sy in (-0.52, 0.52):
        part_beam(bm, (-2.45, sy, eave_z - 0.10), (2.45, sy, eave_z - 0.10), 0.26, 0.28, MAT_IDX["timber_dark"])
    part_pitched_roof(bm, 5.2, 2.35, eave_z, 1.42, "X", MAT_IDX["slate"], MAT_IDX["timber_dark"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.36, overhang_gable=0.30)

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, 0.72, 1.50, 0.0, 0.0, 0.0, WALL_THICK, interior_ready=False, embed_depth=0.0, extra_boxes=[
        ((0.72, 1.50, eave_z + embed), (-2.15, 0.0, -embed + (eave_z + embed) * 0.5)),
        ((0.72, 1.50, eave_z + embed), (2.15, 0.0, -embed + (eave_z + embed) * 0.5)),
        ((5.3, 2.4, 0.55), (0.0, 0.0, eave_z + 0.18)),
    ])
    return col, set(), (0.0, -1.8)


# ---------------------------------------------------------------------------
# 14. Stone Wayside Shrine (Kapelletje)
# ---------------------------------------------------------------------------

def build_wayside_shrine(mats: dict) -> tuple[bpy.types.Collection, set[str], tuple[float, float]]:
    rid = "wayside_shrine"
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    embed = 1.20
    bm_add_box(bm, (1.18, 1.18, embed + 1.05), center=(0.0, 0.0, -embed + (embed + 1.05) * 0.5), mat_idx=MAT_IDX["stone"])
    bm_add_box(bm, (1.30, 1.30, 0.14), center=(0.0, 0.0, 1.10), mat_idx=MAT_IDX["limestone"])
    # Upper niche housing
    bm_add_box(bm, (0.86, 0.86, 1.32), center=(0.0, 0.0, 1.82), mat_idx=MAT_IDX["limestone"])
    # Recessed candlelit niche facing -Y with iron cross bars
    bm_add_box(bm, (0.42, 0.10, 0.66), center=(0.0, -0.42, 1.80), mat_idx=MAT_IDX["window_warm"])
    bm_add_box(bm, (0.46, 0.04, 0.04), center=(0.0, -0.46, 1.82), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (0.04, 0.04, 0.66), center=(0.0, -0.46, 1.80), mat_idx=MAT_IDX["iron"])
    part_pitched_roof(bm, 0.96, 0.96, 2.48, 0.62, "Y", MAT_IDX["slate"], MAT_IDX["limestone"], MAT_IDX["timber_dark"], style="gable", overhang_eave=0.22, overhang_gable=0.20, with_rafters=False)
    bm_add_cylinder(bm, 0.025, 0.025, 0.72, segments=6, center=(0.0, 0.0, 3.55), mat_idx=MAT_IDX["iron"])
    bm_add_box(bm, (0.28, 0.04, 0.04), center=(0.0, 0.0, 3.68), mat_idx=MAT_IDX["iron"])

    _finalize_body(col, rid, bm, mats)
    build_building_colliders(col, rid, 1.18, 1.18, 0.0, 2.55, 0.62, WALL_THICK, interior_ready=False, embed_depth=embed)
    return col, set(), (0.0, -1.6)


BUILDERS = {
    "player_house_hero": build_player_house_hero,
    "village_tavern": build_village_tavern,
    "guildhall_bailiff": build_guildhall_bailiff,
    "quay_warehouse_crane": build_quay_warehouse_crane,
    "smithy_workshop": build_smithy_workshop,
    "parish_church": build_parish_church,
    "post_windmill": build_post_windmill,
    "canal_watermill": build_canal_watermill,
    "farm_longhouse": build_farm_longhouse,
    "farm_timber_barn": build_farm_timber_barn,
    "farm_granary": build_farm_granary,
    "nw_toll_gate": build_nw_toll_gate,
    "church_lychgate": build_church_lychgate,
    "wayside_shrine": build_wayside_shrine,
}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="", help="Comma-separated hero building IDs")
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    parser.add_argument("--render-dir", default=".tmp/renders/heroes")
    parser.add_argument("--qa-render", action="store_true")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    only_set = {s.strip() for s in args.only.split(",") if s.strip()}
    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)

    built = 0
    for rid, fn in BUILDERS.items():
        if only_set and rid not in only_set:
            continue
        clear_scene()
        mats = create_arch_materials(tex_paths)
        col, ivy_names, dummy_xy = fn(mats)
        bake_collection_vertex_ao(
            col,
            samples=16,
            max_dist=2.6,
            min_ao=0.38,
            ground_contact_height=0.60,
            ground_contact_strength=0.28,
            apply_mods=True,
            exclude_names=ivy_names,
        )
        if args.qa_render:
            add_player_scale_dummy(col, dummy_xy, z_ground=0.0)
            setup_temp_studio_and_render(col, render_dir, f"{rid}_qa", views=["front", "iso_34", "back_top"])
            remove_player_scale_dummy(col)
        metrics = export_collection_glb(col, os.path.join(out_dir, f"{rid}.glb"))
        print(f"[HERO_EXPORTED] {metrics}")
        built += 1

    print(f"[HERO_DONE] built={built}")


if __name__ == "__main__":
    main()
