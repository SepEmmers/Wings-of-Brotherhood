#!/usr/bin/env python3
"""
Headless Blender 4.x AI 3D Asset Optimizer for Wings of the Brotherhood (Godot 4.3).

Cleans raw high-poly AI-generated .glb meshes (e.g. from ComfyUI TRELLIS.2 / Hunyuan3D)
into clean, grounded, game-ready Godot .glb (or Mixamo/Rigify-ready .fbx/.glb) assets.

Usage (Prop mode):
  blender --background --python tools/ai_3d_pipeline/blender_optimize_glb.py -- ^
      --input raw_ai.glb ^
      --output assets/3d/props/harbor_barrel.glb ^
      --mode prop ^
      --target-tris 2000

Usage (Character mode for Mixamo / Rigify):
  blender --background --python tools/ai_3d_pipeline/blender_optimize_glb.py -- ^
      --input raw_boy_apose.glb ^
      --output assets/3d/characters/boy_protagonist_mesh.fbx ^
      --mode character ^
      --height 1.45 ^
      --target-tris 8000
"""

import argparse
import os
import sys

import bpy
from mathutils import Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Optimize raw AI-generated 3D .glb meshes for Godot 4.3."
    )
    parser.add_argument("--input", required=True, help="Path to raw input .glb / .gltf / .fbx / .obj")
    parser.add_argument("--output", required=True, help="Path to output .glb or .fbx")
    parser.add_argument(
        "--mode",
        choices=["prop", "character"],
        default="prop",
        help="Optimization profile: 'prop' (default 2000 tris) or 'character' (default 8000 tris + height scale)",
    )
    parser.add_argument(
        "--target-tris",
        type=int,
        default=None,
        help="Target triangle budget (defaults: 2000 for prop, 8000 for character)",
    )
    parser.add_argument(
        "--height",
        type=float,
        default=None,
        help="Optional target height in meters (character default: 1.75m; e.g. 1.45 boy, 1.82 adult villager)",
    )
    parser.add_argument(
        "--voxel-remesh",
        action="store_true",
        help="Use Voxel Remesh before decimation in character mode (rebuilds clean watertight mesh; disables original UVs unless --bake-textures is passed)",
    )
    parser.add_argument(
        "--voxel-size",
        type=float,
        default=0.015,
        help="Voxel size in meters when --voxel-remesh is enabled (default: 0.015)",
    )
    parser.add_argument(
        "--bake-textures",
        action="store_true",
        help="Bake Base Color & Normal maps from the high-poly source onto the optimized mesh via Cycles (useful with --voxel-remesh)",
    )
    parser.add_argument(
        "--tex-size",
        type=int,
        default=1024,
        help="Baked texture resolution when --bake-textures is used (default: 1024)",
    )
    return parser.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_model(filepath: str) -> None:
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=filepath)
    else:
        raise ValueError(f"Unsupported input format: {ext}")


def get_mesh_objects():
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def count_triangles(obj) -> int:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    mesh = eval_obj.to_mesh()
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    eval_obj.to_mesh_clear()
    return tris


def join_and_clean_meshes() -> bpy.types.Object:
    meshes = get_mesh_objects()
    if not meshes:
        raise RuntimeError("No mesh objects found in imported file.")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]

    # Bake parent transforms and join into one clean mesh object
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = "OptimizedAsset"

    # Remove non-mesh empties/lights/cameras left over from import
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    return obj


def world_bbox(obj):
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_v = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    max_v = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return min_v, max_v


def center_bottom_and_scale(obj: bpy.types.Object, target_height: float | None) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    min_v, max_v = world_bbox(obj)
    dims = max_v - min_v
    if target_height is not None and dims.z > 1e-5:
        scale_factor = target_height / dims.z
        obj.scale = (scale_factor, scale_factor, scale_factor)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        min_v, max_v = world_bbox(obj)

    # Shift geometry so bottom-center of bounding box sits exactly at world (0, 0, 0)
    cx = (min_v.x + max_v.x) * 0.5
    cy = (min_v.y + max_v.y) * 0.5
    cz = min_v.z
    obj.location = (-cx, -cy, -cz)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def set_smooth_shading(obj: bpy.types.Object) -> None:
    mesh = obj.data
    if hasattr(mesh, "polygons"):
        for poly in mesh.polygons:
            poly.use_smooth = True


def apply_decimate(obj: bpy.types.Object, target_tris: int) -> None:
    current_tris = count_triangles(obj)
    print(f"[INFO] Current triangle count: {current_tris} (target: {target_tris})")
    if current_tris <= target_tris:
        print("[INFO] Mesh already within target triangle budget; skipping decimation.")
        return

    ratio = max(0.005, min(1.0, float(target_tris) / float(current_tris)))
    mod = obj.modifiers.new(name="CollapseDecimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = False

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)

    final_tris = count_triangles(obj)
    print(f"[INFO] Post-decimate triangle count: {final_tris} (ratio={ratio:.4f})")


def apply_voxel_remesh(obj: bpy.types.Object, voxel_size: float) -> None:
    print(f"[INFO] Applying Voxel Remesh (voxel_size={voxel_size}m)...")
    mod = obj.modifiers.new(name="VoxelRemesh", type="REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel_size
    mod.use_smooth_shade = True

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def smart_uv_unwrap(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_pbr_from_highpoly(high_obj: bpy.types.Object, low_obj: bpy.types.Object, tex_size: int) -> None:
    print(f"[INFO] Baking Base Color & Normal ({tex_size}x{tex_size}) from high-poly to low-poly via Cycles...")
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8

    # Ensure low-poly has a fresh UV map and clean Principled material
    if not low_obj.data.uv_layers:
        smart_uv_unwrap(low_obj)

    low_obj.data.materials.clear()
    mat = bpy.data.materials.new(name="BakedPBR")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    img_alb = bpy.data.images.new("BakedAlbedo", width=tex_size, height=tex_size)
    img_nrm = bpy.data.images.new("BakedNormal", width=tex_size, height=tex_size)
    img_nrm.colorspace_settings.name = "Non-Color"

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = img_alb
    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = img_nrm
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")

    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex_nrm.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
    low_obj.data.materials.append(mat)

    bpy.ops.object.select_all(action="DESELECT")
    high_obj.select_set(True)
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    # Bake Diffuse Color
    nt.nodes.active = tex_alb
    bpy.ops.object.bake(
        type="DIFFUSE",
        pass_filter={"COLOR"},
        use_selected_to_active=True,
        cage_extrusion=0.04,
        margin=8,
    )
    img_alb.pack()

    # Bake Tangent-Space Normal
    nt.nodes.active = tex_nrm
    bpy.ops.object.bake(
        type="NORMAL",
        use_selected_to_active=True,
        cage_extrusion=0.04,
        margin=8,
    )
    img_nrm.pack()


def export_model(obj: bpy.types.Object, filepath: str) -> None:
    out_dir = os.path.dirname(os.path.abspath(filepath))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.export_scene.gltf(
            filepath=filepath,
            export_format="GLB" if ext == ".glb" else "GLTF_SEPARATE",
            use_selection=True,
            export_apply=True,
            export_texcoords=True,
            export_normals=True,
            export_tangents=True,
            export_materials="EXPORT",
            export_yup=True,
        )
    elif ext == ".fbx":
        bpy.ops.export_scene.fbx(
            filepath=filepath,
            use_selection=True,
            apply_scale_options="FBX_SCALE_ALL",
            path_mode="COPY",
            embed_textures=True,
        )
    else:
        raise ValueError(f"Unsupported output format: {ext} (use .glb or .fbx)")


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.input):
        raise FileNotFoundError(f"Input file not found: {args.input}")

    target_tris = args.target_tris
    if target_tris is None:
        target_tris = 2000 if args.mode == "prop" else 8000

    target_height = args.height
    if target_height is None and args.mode == "character":
        target_height = 1.75

    print(f"[AI-3D-OPT] Mode={args.mode} | Input={args.input} | Output={args.output}")
    clear_scene()
    import_model(args.input)

    high_obj = join_and_clean_meshes()
    center_bottom_and_scale(high_obj, target_height)

    # Duplicate mesh so high-poly reference stays intact for optional texture baking
    low_obj = high_obj.copy()
    low_obj.data = high_obj.data.copy()
    low_obj.name = os.path.splitext(os.path.basename(args.output))[0]
    bpy.context.collection.objects.link(low_obj)

    if args.mode == "character" and args.voxel_remesh:
        apply_voxel_remesh(low_obj, args.voxel_size)

    apply_decimate(low_obj, target_tris)
    set_smooth_shading(low_obj)

    if args.bake_textures or (args.mode == "character" and args.voxel_remesh):
        smart_uv_unwrap(low_obj)
        bake_pbr_from_highpoly(high_obj, low_obj, args.tex_size)

    # Remove high-poly source before export
    bpy.data.objects.remove(high_obj, do_unlink=True)

    # Final ground check (ensure Z=0 after decimation/remesh)
    center_bottom_and_scale(low_obj, target_height if args.mode == "character" else None)

    min_v, max_v = world_bbox(low_obj)
    dims = max_v - min_v
    final_tris = count_triangles(low_obj)
    print(
        f"[AI-3D-OPT] Final mesh '{low_obj.name}': {final_tris} tris | "
        f"size=({dims.x:.2f}m x {dims.y:.2f}m x {dims.z:.2f}m) | base_z={min_v.z:.4f}m"
    )

    export_model(low_obj, args.output)
    print(f"[AI-3D-OPT] Exported cleanly to: {args.output}")


if __name__ == "__main__":
    main()
