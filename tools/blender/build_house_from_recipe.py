"""Declarative JSON-driven Medieval Flanders building generator for Blender 4.5.

Reuses all craft helpers from `build_village_architecture.py` (quoins, corbels,
half-timber frames, gable prisms, stepped gables, recessed windows, arched doors,
stone staircases, chimneys, ivy) and automatically runs bevels, UV projection,
BVH Vertex Color AO, `-colonly` physics proxy generation, and export-time
Z-fighting auto-resolution via `export_collection_glb()`.

Usage:
  blender --background --python tools/blender/build_house_from_recipe.py -- \
    [--recipes data/buildings/flemish_recipes.json] [--only rowhouse_step_a] \
    [--out-dir assets/models/village_poc] [--qa-render]
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
import bmesh

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import generate_all_textures
from blender_kit_utils import (
    apply_bevel_and_normals,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    make_mesh_object,
    setup_temp_studio_and_render,
    uv_box_project,
)
from build_village_architecture import (
    _add_arched_door_unit,
    _add_chimney_with_pots,
    _add_corbel_bracket,
    _add_corner_quoins,
    _add_gable_prism,
    _add_half_timber_grid,
    _add_stepped_gable,
    _add_stone_staircase,
    _add_wall_ivy_object,
    _add_window_unit,
    _create_material_palette,
)


def _add_cupola_turret(bm: bmesh.types.BMesh, peak_z: float, mat_timber: int, mat_slate: int) -> None:
    """Small civic Flemish belfry cupola turret sitting on the roof ridge."""
    bm_add_box(bm, (1.65, 1.65, 1.95), center=(0.0, 0.0, peak_z + 0.55), mat_idx=mat_timber)
    bm_add_box(bm, (1.88, 1.88, 0.22), center=(0.0, 0.0, peak_z + 1.56), mat_idx=mat_timber)
    bm_add_cylinder(bm, 1.24, 0.08, 2.65, segments=8, center=(0.0, 0.0, peak_z + 2.98), mat_idx=mat_slate)


def _add_hoist_crane(bm: bmesh.types.BMesh, front_y: float, eave_z: float, mat_timber: int, mat_rope: int, mat_iron: int) -> None:
    """Overhanging medieval canal warehouse timber hoist jib beam & hanging rope."""
    bm_add_box(bm, (0.28, 2.55, 0.28), center=(0.0, front_y - 1.15, eave_z + 0.85), mat_idx=mat_timber)
    bm_add_box(bm, (0.18, 0.18, 1.25), center=(0.0, front_y - 0.55, eave_z + 0.35), rot_euler=(-0.72, 0.0, 0.0), mat_idx=mat_timber)
    bm_add_cylinder(bm, 0.035, 0.035, 4.10, segments=6, center=(0.0, front_y - 2.15, eave_z - 1.25), mat_idx=mat_rope)
    bm_add_box(bm, (0.18, 0.18, 0.24), center=(0.0, front_y - 2.15, eave_z - 3.35), mat_idx=mat_iron)


def build_recipe(recipe: dict, mats: dict) -> tuple[object, set[str]]:
    rid = recipe["id"]
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    # Fixed palette slot map so recipes stay dead simple and consistent
    mat_list = [
        mats["plaster"],      # 0
        mats["timber"],       # 1
        mats["brick"],        # 2
        mats["terra"],        # 3
        mats["stone"],        # 4
        mats["iron"],         # 5
        mats["window_warm"],  # 6
        mats["slate"],        # 7
        mats["shutter"],      # 8
        mats["flower_red"],   # 9
        mats["brass"],        # 10
        mats["rope"],         # 11
    ]
    mat_idx_map = {
        "plaster": 0, "timber": 1, "brick": 2, "terra": 3,
        "stone": 4, "iron": 5, "window_warm": 6, "slate": 7,
        "shutter": 8, "flower_red": 9, "brass": 10, "rope": 11,
    }

    base_w, base_d = float(recipe["footprint"][0]), float(recipe["footprint"][1])
    plinth_h = float(recipe.get("plinth_h", 0.62))

    # Foundation plinth
    bm_add_box(bm, (base_w + 0.24, base_d + 0.24, plinth_h), center=(0.0, 0.0, plinth_h * 0.5), mat_idx=4)

    cur_z = plinth_h
    prev_w, prev_d = base_w, base_d
    ground_w, ground_d = base_w, base_d
    upper_w, upper_d = base_w, base_d
    ground_mid_z = plinth_h + 1.3
    upper_mid_z = plinth_h + 3.8

    for fi, fl in enumerate(recipe["floors"]):
        fh = float(fl["height"])
        jetty = float(fl.get("jettied", 0.0))
        fw = prev_w + jetty * 2.0
        fd = prev_d + jetty * 2.0
        m_wall = mat_idx_map.get(fl.get("wall_mat", "brick"), 2)

        bm_add_box(bm, (fw, fd, fh), center=(0.0, 0.0, cur_z + fh * 0.5), mat_idx=m_wall)
        if fl.get("quoins", False):
            _add_corner_quoins(bm, fw + 0.06, fd + 0.06, cur_z, cur_z + fh - 0.04, mat_stone=4)
        if fl.get("corbels", 0) > 0 and jetty > 0.01:
            nc = int(fl["corbels"])
            for ci in range(nc):
                t = -1.0 + 2.0 * (ci / max(1, nc - 1)) if nc > 1 else 0.0
                kx = t * (prev_w * 0.44)
                _add_corbel_bracket(bm, (kx, -prev_d * 0.5 - 0.02, cur_z - 0.10), 0.0, mat_timber=1)
                _add_corbel_bracket(bm, (kx, prev_d * 0.5 + 0.02, cur_z - 0.10), math.pi, mat_timber=1)
        if fl.get("half_timber", False):
            _add_half_timber_grid(
                bm, fw + 0.04, fd + 0.04, cur_z, cur_z + fh,
                mat_timber=1, beam=0.15, bays_x=int(fl.get("bays_x", 3)), with_braces=True,
            )

        if fi == 0:
            ground_w, ground_d = fw, fd
            ground_mid_z = cur_z + fh * 0.50
        else:
            upper_w, upper_d = fw, fd
            upper_mid_z = cur_z + fh * 0.50
        cur_z += fh
        prev_w, prev_d = fw, fd

    eave_z = cur_z
    roof_cfg = recipe["roof"]
    ridge_h = float(roof_cfg.get("ridge_h", 3.2))
    peak_z = eave_z + ridge_h
    m_roof = mat_idx_map.get(roof_cfg.get("mat", "terra"), 3)
    ridge_axis = str(roof_cfg.get("ridge_axis", "Y"))
    top_wall_mat = mat_idx_map.get(recipe["floors"][-1].get("wall_mat", "brick"), 2)

    _add_gable_prism(
        bm, prev_w, prev_d, eave_z, peak_z,
        mat_idx_wall=top_wall_mat, mat_idx_roof=m_roof, mat_idx_timber=1,
        overhang_x=0.38 if ridge_axis == "X" else 0.34,
        overhang_y=0.36 if ridge_axis == "X" else 0.08,
        ridge_axis=ridge_axis, with_rafters=True,
    )

    if roof_cfg.get("stepped_gable", False):
        steps = int(roof_cfg.get("steps", 5))
        if ridge_axis == "Y":
            _add_stepped_gable(bm, 0.0, -prev_d * 0.5 - 0.12, prev_w + 0.18, eave_z, peak_z + 0.12, steps=steps, thick=0.32, mat_brick=top_wall_mat, mat_stone=4)
            _add_stepped_gable(bm, 0.0, prev_d * 0.5 + 0.12, prev_w + 0.18, eave_z, peak_z + 0.12, steps=steps, thick=0.32, mat_brick=top_wall_mat, mat_stone=4)
        else:
            # Stepped gable shoulders on front center if X-ridge
            _add_stepped_gable(bm, 0.0, -prev_d * 0.5 - 0.12, prev_w * 0.42, eave_z, peak_z + 0.08, steps=4, thick=0.30, mat_brick=top_wall_mat, mat_stone=4)

    if roof_cfg.get("dormer", False):
        bm_add_box(bm, (1.65, 1.55, 1.25), center=(0.0, -prev_d * 0.30, eave_z + 1.15), mat_idx=0)
        _add_gable_prism(
            bm, 1.72, 1.65, eave_z + 1.76, eave_z + 2.55,
            mat_idx_wall=0, mat_idx_roof=m_roof, mat_idx_timber=1,
            overhang_x=0.16, overhang_y=0.20, center_xy=(0.0, -prev_d * 0.30),
            ridge_axis="Y", with_rafters=False,
        )
        _add_window_unit(bm, (0.0, -prev_d * 0.30 - 0.85, eave_z + 1.15), 0.0, 0.72, 0.78, mat_timber=1, mat_glass=6, mat_stone=4)

    # Door + stepped stone entrance staircase
    door_cfg = recipe.get("door", {})
    dx = float(door_cfg.get("x", 0.0))
    dw = float(door_cfg.get("w", 1.15))
    dh = float(door_cfg.get("h", 2.10))
    dsteps = int(door_cfg.get("steps", 3))
    _add_arched_door_unit(bm, (dx, -ground_d * 0.5 - 0.02, plinth_h + dh * 0.5 + 0.02), 0.0, dw, dh, mat_timber=1, mat_iron=5, mat_stone=4, mat_brass=10)
    if dsteps > 0:
        _add_stone_staircase(bm, cx=dx, wall_y=-ground_d * 0.5 - 0.06, top_z=plinth_h, width=dw + 0.42, steps=dsteps, tread_depth=0.32, mat_stone=4)

    # Front & upper windows
    win_cfg = recipe.get("windows", {})
    shutter_idx = 8 if win_cfg.get("shutters", False) else None
    flower_on = bool(win_cfg.get("flowerboxes", False))
    for wx in win_cfg.get("front_ground", []):
        _add_window_unit(bm, (float(wx), -ground_d * 0.5 - 0.01, ground_mid_z), 0.0, 0.92, 0.98, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=shutter_idx, with_flowerbox=flower_on, mat_flower=9)
    if len(recipe["floors"]) > 1:
        for wx in win_cfg.get("front_upper", []):
            _add_window_unit(bm, (float(wx), -upper_d * 0.5 - 0.01, upper_mid_z), 0.0, 0.88, 0.96, mat_timber=1, mat_glass=6, mat_stone=4, mat_shutter=shutter_idx)
        # Rear & side accents
        _add_window_unit(bm, (0.0, upper_d * 0.5 + 0.01, upper_mid_z), math.pi, 0.88, 0.96, mat_timber=1, mat_glass=6, mat_stone=4)
        _add_window_unit(bm, (-upper_w * 0.5 - 0.01, 0.0, upper_mid_z), -math.pi * 0.5, 0.85, 0.94, mat_timber=1, mat_glass=6, mat_stone=4)

    extras = set(recipe.get("extras", []))
    if "chimney" in extras:
        _add_chimney_with_pots(bm, (prev_w * 0.28, prev_d * 0.20), eave_z + 0.85, peak_z + 0.72, mat_brick=2, mat_stone=4, mat_terra=3, w=0.80)
    if "cupola" in extras:
        _add_cupola_turret(bm, peak_z, mat_timber=1, mat_slate=7)
    if "hoist_crane" in extras:
        _add_hoist_crane(bm, -prev_d * 0.5, eave_z, mat_timber=1, mat_rope=11, mat_iron=5)

    obj = make_mesh_object(f"{rid}_body", bm, col, mat=mat_list)
    uv_box_project(obj, 0.46)
    apply_bevel_and_normals(obj, width=0.016, segments=2)

    ivy_names: set[str] = set()
    if "ivy" in extras:
        hx = ground_w * 0.5 + 0.04
        ivy_spots = [
            ((hx, -ground_d * 0.34, plinth_h + 0.55), (0.0, -math.pi * 0.5, 0.25), 1.05),
            ((hx, -ground_d * 0.40, plinth_h + 1.55), (0.0, -math.pi * 0.5, -0.35), 0.98),
            ((hx - 0.35, -ground_d * 0.5 - 0.06, plinth_h + 0.70), (math.pi * 0.5, 0.0, 0.40), 0.95),
        ]
        _add_wall_ivy_object(col, f"{rid}_ivy", mats["ivy"], ivy_spots)
        ivy_names.add(f"{rid}_ivy")

    # Automatic physics collision proxy
    bm_col = bmesh.new()
    bm_add_box(bm_col, (prev_w + 0.1, prev_d + 0.1, eave_z), center=(0.0, 0.0, eave_z * 0.5))
    make_mesh_object(f"{rid}_proxy-colonly", bm_col, col)
    return col, ivy_names


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--recipes", default="data/buildings/flemish_recipes.json")
    parser.add_argument("--only", default="", help="Comma-separated recipe IDs to build")
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    parser.add_argument("--render-dir", default=".tmp/renders/recipes")
    parser.add_argument("--qa-render", action="store_true")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    recipes_path = os.path.join(repo_root, args.recipes) if not os.path.isabs(args.recipes) else args.recipes
    out_dir = os.path.join(repo_root, args.out_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    with open(recipes_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    only_set = {s.strip() for s in args.only.split(",") if s.strip()}
    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)

    built = 0
    for rec in data.get("recipes", []):
        rid = rec["id"]
        if only_set and rid not in only_set:
            continue
        clear_scene()
        mats = _create_material_palette(tex_paths)
        col, ivy_names = build_recipe(rec, mats)
        bake_collection_vertex_ao(
            col,
            samples=16,
            max_dist=2.2,
            min_ao=0.38,
            ground_contact_height=0.55,
            ground_contact_strength=0.28,
            apply_mods=True,
            exclude_names=ivy_names,
        )
        if args.qa_render:
            setup_temp_studio_and_render(col, render_dir, f"{rid}_qa", views=["front", "iso_34"])
        metrics = export_collection_glb(col, os.path.join(out_dir, f"{rid}.glb"))
        print(f"[RECIPE_EXPORTED] {metrics}")
        built += 1

    print(f"[RECIPE_DONE] built={built}")


if __name__ == "__main__":
    main()
