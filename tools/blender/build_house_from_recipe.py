"""Declarative JSON-driven Real-Construction Flemish building generator (Blender 4.5).

Built strictly on top of our modular Lego kit (`kit_architecture_parts.py`) locked to
the 1.84m protagonist scale. Every house has real 0.32m wall thickness with analytical
punched openings, non-overlapping corners, foundation plinth skirts extending below Z=0,
stone entrance stairs flush to thresholds, and hollow interior-ready `-colonly` colliders.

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
    clear_scene,
    export_collection_glb,
    get_or_create_collection,
    make_mesh_object,
    setup_temp_studio_and_render,
    uv_box_project,
)
from kit_architecture_parts import (
    DOOR_SINGLE,
    MAT_IDX,
    PLINTH_EMBED_FLAT,
    WALL_THICK,
    WIN_SILL_Z,
    add_player_scale_dummy,
    build_building_colliders,
    create_arch_materials,
    get_mat_list,
    part_beam,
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


def build_recipe(recipe: dict, mats: dict) -> tuple[object, set[str], tuple[float, float]]:
    rid = recipe["id"]
    col = get_or_create_collection(f"col_{rid}")
    bm = bmesh.new()

    base_w, base_d = float(recipe["footprint"][0]), float(recipe["footprint"][1])
    z_fl = float(recipe.get("plinth_h", 0.50))
    embed = float(recipe.get("plinth_embed", PLINTH_EMBED_FLAT))
    roof_cfg = recipe["roof"]
    roof_style = str(roof_cfg.get("style", "stepped_gable" if roof_cfg.get("stepped_gable", False) else "gable"))
    is_leanto = (roof_style == "lean_to")

    part_foundation_plinth(bm, base_w, base_d, z_fl, embed_depth=embed)

    if is_leanto:
        # Open-front timber log-drying lean-to shelter
        h = float(recipe["floors"][0]["height"]) if recipe.get("floors") else 2.65
        ridge_h = float(roof_cfg.get("ridge_h", 1.15))
        m_roof = MAT_IDX.get(str(roof_cfg.get("mat", "thatch")), MAT_IDX["thatch"])
        # Rear timber plank wall + two partial side walls
        part_wall_panel(bm, (base_w * 0.5, base_d * 0.5 - 0.14), (-base_w * 0.5, base_d * 0.5 - 0.14), z_fl, z_fl + h + ridge_h, 0.24, MAT_IDX["wood_planks"], MAT_IDX["wood_planks"])
        part_wall_panel(bm, (-base_w * 0.5 + 0.14, base_d * 0.5 - 0.28), (-base_w * 0.5 + 0.14, -base_d * 0.5 + 0.30), z_fl, z_fl + h + ridge_h * 0.18, 0.22, MAT_IDX["wood_planks"], MAT_IDX["wood_planks"])
        part_wall_panel(bm, (base_w * 0.5 - 0.14, -base_d * 0.5 + 0.30), (base_w * 0.5 - 0.14, base_d * 0.5 - 0.28), z_fl, z_fl + h + ridge_h * 0.18, 0.22, MAT_IDX["wood_planks"], MAT_IDX["wood_planks"])
        # Front supporting oak posts & diagonal braces
        for px in (-base_w * 0.5 + 0.20, 0.0, base_w * 0.5 - 0.20):
            part_beam(bm, (px, -base_d * 0.5 + 0.20, z_fl), (px, -base_d * 0.5 + 0.20, z_fl + h), 0.18, 0.18, MAT_IDX["timber_dark"])
        part_beam(bm, (-base_w * 0.5 + 0.10, -base_d * 0.5 + 0.20, z_fl + h), (base_w * 0.5 - 0.10, -base_d * 0.5 + 0.20, z_fl + h), 0.20, 0.20, MAT_IDX["timber_dark"])
        part_pitched_roof(bm, base_w, base_d, z_fl + h, ridge_h, "X", m_roof, MAT_IDX["wood_planks"], MAT_IDX["timber_dark"], style="lean_to", overhang_eave=0.45, overhang_gable=0.35)
        obj = make_mesh_object(f"{rid}_body", bm, col, mat=get_mat_list(mats))
        uv_box_project(obj, 0.44)
        apply_bevel_and_normals(obj, width=0.015, segments=2)
        build_building_colliders(col, rid, base_w, base_d, z_fl, z_fl + h, ridge_h, 0.24, interior_ready=False, embed_depth=embed)
        return col, set(), (0.0, -base_d * 0.5 - 1.8)

    door_cfg = recipe.get("door", {})
    dx = float(door_cfg.get("x", 0.0))
    dw = float(door_cfg.get("w", DOOR_SINGLE[0]))
    dh = float(door_cfg.get("h", DOOR_SINGLE[1]))
    dstyle = str(door_cfg.get("style", "single"))
    dsteps = int(door_cfg.get("steps", 3))
    win_cfg = recipe.get("windows", {})
    shutter_idx = MAT_IDX["shutter"] if win_cfg.get("shutters", False) else None
    flower_on = bool(win_cfg.get("flowerboxes", False))
    win_w = float(win_cfg.get("w", 0.94))
    win_h = float(win_cfg.get("h", 1.12))

    cur_z = z_fl
    prev_w, prev_d = base_w, base_d
    ground_w, ground_d = base_w, base_d
    upper_w, upper_d = base_w, base_d
    ground_z = z_fl
    upper_z = z_fl + 3.0
    floor_infos: list[tuple[float, float, float, float, int]] = []

    for fi, fl in enumerate(recipe["floors"]):
        fh = float(fl["height"])
        jetty = float(fl.get("jettied", 0.0))
        fw = prev_w + jetty * 2.0
        fd = prev_d + jetty * 2.0
        w_key = str(fl.get("wall_mat", "brick"))
        m_wall = MAT_IDX.get(w_key, MAT_IDX["brick"])
        m_int = MAT_IDX["wood_planks"] if w_key in ("wood_planks", "timber") else MAT_IDX["plaster"]

        ops: dict[str, list[dict]] = {"front": [], "back": [], "left": [], "right": []}
        if fi == 0:
            if dstyle != "none":
                ops["front"].append({"u": dx, "w": dw, "z_bot": cur_z, "z_top": cur_z + min(dh, fh - 0.16)})
            wz0 = cur_z + WIN_SILL_Z
            wz1 = min(cur_z + fh - 0.25, wz0 + win_h)
            for wx in win_cfg.get("front_ground", []):
                ops["front"].append({"u": float(wx), "w": win_w, "z_bot": wz0, "z_top": wz1})
            for wx in win_cfg.get("back_ground", []):
                ops["back"].append({"u": float(wx), "w": win_w, "z_bot": wz0, "z_top": wz1})
            ops["left"].append({"u": 0.0, "w": win_w * 0.92, "z_bot": wz0, "z_top": wz1})
            ops["right"].append({"u": 0.0, "w": win_w * 0.92, "z_bot": wz0, "z_top": wz1})
            ground_w, ground_d, ground_z = fw, fd, cur_z
        else:
            wz0 = cur_z + 0.85
            wz1 = min(cur_z + fh - 0.22, wz0 + win_h * 0.96)
            for wx in win_cfg.get("front_upper", []):
                ops["front"].append({"u": float(wx), "w": win_w * 0.94, "z_bot": wz0, "z_top": wz1})
            ops["back"].append({"u": 0.0, "w": win_w * 0.94, "z_bot": wz0, "z_top": wz1})
            ops["left"].append({"u": 0.0, "w": win_w * 0.90, "z_bot": wz0, "z_top": wz1})
            ops["right"].append({"u": 0.0, "w": win_w * 0.90, "z_bot": wz0, "z_top": wz1})
            upper_w, upper_d, upper_z = fw, fd, cur_z

        part_story_shell(bm, fw, fd, cur_z, fh, WALL_THICK, m_wall, m_int, ops, with_floor_slab=(fi > 0))
        if fl.get("quoins", False):
            part_corner_quoins(bm, fw + 0.06, fd + 0.06, cur_z, cur_z + fh - 0.04)
        if fl.get("muurankers", False) or (w_key == "brick" and not fl.get("half_timber", False)):
            part_muurankers(bm, [-fw * 0.38, -fw * 0.16, fw * 0.16, fw * 0.38], -fd * 0.5, cur_z + fh - 0.38, -1.0)
        if fl.get("corbels", 0) > 0 and jetty > 0.01:
            part_corbel_row(bm, prev_w, -prev_d * 0.5 - 0.02, cur_z - 0.02, count=int(fl["corbels"]), outward_sign=-1.0)
            part_corbel_row(bm, prev_w, prev_d * 0.5 + 0.02, cur_z - 0.02, count=int(fl["corbels"]), outward_sign=1.0)
        if fl.get("half_timber", False):
            part_timber_frame_story(bm, fw, fd, cur_z, cur_z + fh, bays_x=int(fl.get("bays_x", 3)), bays_y=2, beam=0.16, mat_timber=MAT_IDX["timber_dark"], with_braces=True)

        floor_infos.append((fw, fd, cur_z, fh, m_wall))
        cur_z += fh
        prev_w, prev_d = fw, fd

    eave_z = cur_z
    ridge_h = float(roof_cfg.get("ridge_h", 3.1))
    m_roof = MAT_IDX.get(str(roof_cfg.get("mat", "terra")), MAT_IDX["terra"])
    ridge_axis = str(roof_cfg.get("ridge_axis", "X"))
    top_wall_mat = floor_infos[-1][4]
    part_pitched_roof(
        bm, prev_w, prev_d, eave_z, ridge_h, ridge_axis,
        mat_roof=m_roof, mat_gable=top_wall_mat, mat_timber=MAT_IDX["timber_dark"],
        style=roof_style, steps=int(roof_cfg.get("steps", 5)),
        roof_thick=0.28 if roof_cfg.get("mat") == "thatch" else 0.20,
    )

    if roof_cfg.get("dormer", False):
        part_dormer(bm, 0.0, -prev_d * 0.30, eave_z + 0.72, w=1.62, d=1.52, h=1.28, mat_wall=top_wall_mat, mat_roof=m_roof)

    extras = set(recipe.get("extras", []))
    if dstyle != "none":
        part_door_assembly(bm, (dx, -ground_d * 0.5), 0.0, ground_z, dw, min(dh, floor_infos[0][3] - 0.16), style=dstyle)
        if "porch" in extras:
            part_porch(bm, (dx, -ground_d * 0.5), 0.0, ground_z, w=dw + 1.15, depth=1.35, h=min(dh + 0.25, floor_infos[0][3] - 0.30), mat_roof=m_roof)
        if dsteps > 0:
            part_entrance_stairs(bm, (dx, -ground_d * 0.5 - 0.04), 0.0, ground_z, width=dw + 0.56, steps=dsteps, embed_depth=max(0.65, embed * 0.5))

    wz0 = ground_z + WIN_SILL_Z
    wh0 = min(win_h, floor_infos[0][3] - WIN_SILL_Z - 0.25)
    for wx in win_cfg.get("front_ground", []):
        part_window_assembly(bm, (float(wx), -ground_d * 0.5), 0.0, wz0, win_w, wh0, mat_shutter=shutter_idx, with_flowerbox=flower_on)
    for wx in win_cfg.get("back_ground", []):
        part_window_assembly(bm, (float(wx), ground_d * 0.5), math.pi, wz0, win_w, wh0)
    part_window_assembly(bm, (-ground_w * 0.5, 0.0), -math.pi * 0.5, wz0, win_w * 0.92, wh0)
    part_window_assembly(bm, (ground_w * 0.5, 0.0), math.pi * 0.5, wz0, win_w * 0.92, wh0)

    if len(recipe["floors"]) > 1:
        uwz0 = upper_z + 0.85
        uwh0 = min(win_h * 0.96, floor_infos[1][3] - 1.07)
        for wx in win_cfg.get("front_upper", []):
            part_window_assembly(bm, (float(wx), -upper_d * 0.5), 0.0, uwz0, win_w * 0.94, uwh0, mat_shutter=shutter_idx)
        part_window_assembly(bm, (0.0, upper_d * 0.5), math.pi, uwz0, win_w * 0.94, uwh0)
        part_window_assembly(bm, (-upper_w * 0.5, 0.0), -math.pi * 0.5, uwz0, win_w * 0.90, uwh0)
        part_window_assembly(bm, (upper_w * 0.5, 0.0), math.pi * 0.5, uwz0, win_w * 0.90, uwh0)

    if "chimney" in extras:
        part_chimney(bm, (prev_w * 0.28, prev_d * 0.18), eave_z + 0.85, eave_z + ridge_h + 0.88, w=0.84)
    if "cupola" in extras:
        part_cupola(bm, eave_z + ridge_h)

    obj = make_mesh_object(f"{rid}_body", bm, col, mat=get_mat_list(mats))
    uv_box_project(obj, 0.44)
    apply_bevel_and_normals(obj, width=0.015, segments=2)

    ivy_names: set[str] = set()
    if "ivy" in extras:
        hx = ground_w * 0.5 + 0.05
        ivy_spots = [
            ((hx, -ground_d * 0.34, z_fl + 0.65), (0.0, -math.pi * 0.5, 0.25), 1.05),
            ((hx, -ground_d * 0.40, z_fl + 1.65), (0.0, -math.pi * 0.5, -0.35), 0.98),
            ((hx - 0.38, -ground_d * 0.5 - 0.07, z_fl + 0.72), (math.pi * 0.5, 0.0, 0.40), 0.95),
        ]
        part_ivy_cards(col, f"{rid}_ivy", mats["ivy"], ivy_spots)
        ivy_names.add(f"{rid}_ivy")

    build_building_colliders(col, rid, base_w, base_d, z_fl, eave_z, ridge_h, WALL_THICK, interior_ready=bool(recipe.get("interior_ready", False)), embed_depth=embed)
    return col, ivy_names, (dx, -ground_d * 0.5 - 2.35)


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
        mats = create_arch_materials(tex_paths)
        col, ivy_names, dummy_xy = build_recipe(rec, mats)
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
            add_player_scale_dummy(col, dummy_xy, z_ground=0.0)
            setup_temp_studio_and_render(col, render_dir, f"{rid}_qa", views=["front", "iso_34"])
            remove_player_scale_dummy(col)
        metrics = export_collection_glb(col, os.path.join(out_dir, f"{rid}.glb"))
        print(f"[RECIPE_EXPORTED] {metrics}")
        built += 1

    print(f"[RECIPE_DONE] built={built}")


if __name__ == "__main__":
    main()
