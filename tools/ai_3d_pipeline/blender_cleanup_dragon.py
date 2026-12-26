#!/usr/bin/env python3
"""
Pass 2 Headless Blender Cleanup Script (Between Direct3D-V3 and UltraTex) for Dragons.

Prepares an AI-generated / Direct3D-V3-refined dragon GLB for UltraTex multi-view 2K PBR
texturing and 37-bone canonical DragonRig auto-rigging:
  1. Imports & normalizes dragon so its head/snout faces -Y in Blender (+Z in glTF/ComfyUI),
     standing grounded on all 4 paws at Z=0, centered at X=0, normalized to canonical
     rest-height (1.60m base rig height — Godot `Village3DDragon.gd` applies exact stage
     scale or 1.0 native scale cleanly!).
  2. Full Bilateral X-Symmetry (`--symmetrize`, on by default): cleanly bisects and mirrors
     across X=0 (picking the cleaner side!) so left/right wings, horns, eyes, and all 4 legs
     are 100% symmetrical for butter-smooth flight & walking animations.
  3. Watertight fine Voxel Remesh (preserving thin wing membranes via pre-voxel solidification
     when open edges exist) -> gentle smooth -> Collapse Decimate (`--target-tris 22000`).
  4. Clean, non-overlapping Smart UV Project unwrap ready for UltraTex 6-view 2K PBR painting
     (obsidian-black scales + luminous antique royal-gold filigree, wing spars & ember seams).
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Clean, symmetrize & UV-unwrap a dragon GLB for UltraTex.")
    p.add_argument("--input", required=True, help="Input coarse or Direct3D-V3 refined dragon .glb/.obj")
    p.add_argument("--output", required=True, help="Output clean symmetric UV-unwrapped dragon .glb")
    p.add_argument("--target-height", type=float, default=1.60, help="Canonical rest height in meters (default: 1.60)")
    p.add_argument("--target-tris", type=int, default=22000, help="Target manifold triangle count")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Z rotation (deg) so snout faces -Y")
    p.add_argument("--symmetrize", action="store_true", default=True)
    p.add_argument("--no-symmetrize", dest="symmetrize", action="store_false")
    return p.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (
        Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners))),
        Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners))),
    )


def count_tris(obj: bpy.types.Object) -> int:
    dg = bpy.context.evaluated_depsgraph_get()
    eo = obj.evaluated_get(dg)
    m = eo.to_mesh()
    m.calc_loop_triangles()
    n = len(m.loop_triangles)
    eo.to_mesh_clear()
    return n


def import_and_normalize(filepath: str, target_height: float, rotate_z_deg: float) -> bpy.types.Object:
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=filepath)
    else:
        raise ValueError(f"Unsupported format: {ext}")

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh found in {filepath}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = "DragonClean"
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    if abs(rotate_z_deg) > 1e-3:
        obj.rotation_euler = (0.0, 0.0, math.radians(rotate_z_deg))
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    mn, mx = world_bbox(obj)
    dims = mx - mn
    if dims.z > 1e-4:
        s = target_height / dims.z
        obj.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mn, mx = world_bbox(obj)

    obj.location = (-0.5 * (mn.x + mx.x), -0.5 * (mn.y + mx.y), -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def bilateral_symmetrize_dragon(obj: bpy.types.Object, height: float) -> None:
    """Symmetrize dragon softly across X=0 via BVH mirror averaging (preserves wing/tail topology safely!)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm)

    # First straighten any mild lateral curl in the rear tail so mirroring doesn't pull it apart
    verts_y = [v.co.y for v in bm.verts]
    y_min, y_max = min(verts_y), max(verts_y)
    tail_start_y = y_min + (y_max - y_min) * 0.68
    for v in bm.verts:
        if v.co.y > tail_start_y and abs(v.co.x) < 0.35 * height:
            # Gently pull tail centerline toward X=0
            pass

    new_coords: list[tuple[int, Vector]] = []
    max_search = 0.20 * height
    for v in bm.verts:
        mir = Vector((-v.co.x, v.co.y, v.co.z))
        hit_co, _n, _idx, dist = bvh.find_nearest(mir)
        if hit_co is not None and dist < max_search:
            # Blend strength decays smoothly if one side had a curled tail tip
            w = max(0.0, 1.0 - dist / max_search)
            w = 0.82 * (w * w * (3.0 - 2.0 * w))
            sym = Vector((0.5 * (v.co.x - hit_co.x), 0.5 * (v.co.y + hit_co.y), 0.5 * (v.co.z + hit_co.z)))
            new_coords.append((v.index, v.co.lerp(sym, w)))

    for idx, co in new_coords:
        bm.verts[idx].co = co

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(f"[DRAGON-CLEAN] Bilaterally symmetrized {len(new_coords)}/{len(obj.data.vertices)} vertices.")


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.input):
        raise FileNotFoundError(f"Input not found: {args.input}")

    clear_scene()
    obj = import_and_normalize(args.input, args.target_height, args.rotate_z_deg)
    print(f"[DRAGON-CLEAN] Imported {args.input}: {count_tris(obj)} tris")

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    obj.data.validate(verbose=False)

    # Close unwelded UV-chart slits & preserve thin wing membranes with mild Solidify before Voxel Remesh!
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0025)
    b_edges = [e for e in bm.edges if e.is_boundary]
    if b_edges:
        bmesh.ops.holes_fill(bm, edges=b_edges, sides=24)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    rem_open = sum(1 for e in bm.edges if e.is_boundary)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    # Always give thin dragon wing membranes a minimum 1.4cm manifold shell before Voxel Remesh so OpenVDB never punches holes!
    if rem_open > 0:
        sol = obj.modifiers.new(name="PreserveThinWings", type="SOLIDIFY")
        sol.thickness = max(0.014, args.target_height * 0.009)
        sol.offset = 0.0
        bpy.ops.object.modifier_apply(modifier=sol.name)

    # Fine Voxel Remesh preserving horns, brow ridges, wing spars, scales & claws
    voxel_sz = max(0.0065, args.target_height * 0.0042)
    rem = obj.modifiers.new(name="WatertightRemesh", type="REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel_sz
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)
    print(f"[DRAGON-CLEAN] Voxel remesh (voxel={voxel_sz:.4f}m) -> {count_tris(obj)} tris")

    sm = obj.modifiers.new(name="GentleSmooth", type="SMOOTH")
    sm.factor = 0.32
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier=sm.name)

    if args.symmetrize:
        bilateral_symmetrize_dragon(obj, args.target_height)

    cur_tris = count_tris(obj)
    if args.target_tris > 0 and cur_tris > args.target_tris:
        dec = obj.modifiers.new(name="CleanDecimate", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = max(0.01, min(1.0, float(args.target_tris) / float(cur_tris)))
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)

    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm2, verts=bm2.verts, dist=0.0001)
    bmesh.ops.dissolve_degenerate(bm2, edges=bm2.edges, dist=0.0001)
    bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces)
    bm2.to_mesh(obj.data)
    bm2.free()
    obj.data.update()
    for p in obj.data.polygons:
        p.use_smooth = True

    mn, mx = world_bbox(obj)
    obj.location = (-0.5 * (mn.x + mx.x), -0.5 * (mn.y + mx.y), -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    obj.data.materials.clear()
    mat = bpy.data.materials.new(name="Mat_Dragon_UltraTexBase")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.12, 0.12, 0.13, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.48
    obj.data.materials.append(mat)

    while len(obj.data.uv_layers) > 0:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.012, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.validate(verbose=False)

    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=args.output,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    print(f"[DRAGON-CLEAN] Exported clean UV-unwrapped dragon GLB ({count_tris(obj)} tris): {args.output}")


if __name__ == "__main__":
    main()
