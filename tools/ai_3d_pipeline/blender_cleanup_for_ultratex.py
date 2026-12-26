#!/usr/bin/env python3
"""
Pass 2 Headless Blender Cleanup Script (Between Direct3D-V3 and UltraTex) for Humanoids.

Performs clean, surgical mesh prep on a coarse or Direct3D-V3-refined humanoid GLB
before feeding it to UltraTex multi-view 2K PBR re-texturing:
  1. Imports & normalizes character to exact height, centered at X=0, Y=0, grounded at Z=0,
     facing -Y in Blender (which exports to +Z forward, +Y up in glTF/ComfyUI).
  2. Optional clean stylized hand swap (`--swap-hands`): cleanly trims fused AI mittens
     just past the wrists and grafts symmetrical 5-finger stylized palms/fingers before
     watertight welding.
  3. Closes open slits -> fine Voxel Remesh -> gentle 2-iter smooth (preserving Direct3D-V3
     sharpened collars, buckles, beards & folds) -> clean Collapse Decimate (`--target-tris`).
  4. Bilateral Head X-Symmetry (`--symmetrize-head`, on by default): uses nearest-surface
     BVH mirroring above the neck (`z > 0.78*H`) with a smooth collar blend to fix melted
     nose/mouth/eye asymmetry while keeping the mesh 100% manifold.
  5. Generates a clean, non-overlapping, un-mirrored UV map (`Smart UV Project` with safe
     island padding) so UltraTex projects crisp 2K Albedo + Roughness/Metallic textures
     with zero seam bleed or stretching.
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Clean & UV-unwrap a humanoid GLB for UltraTex.")
    p.add_argument("--input", required=True, help="Input coarse or Direct3D-V3 refined .glb/.obj")
    p.add_argument("--output", required=True, help="Output clean UV-unwrapped .glb for UltraTex")
    p.add_argument("--height", type=float, default=1.75, help="Target character height in meters")
    p.add_argument("--target-tris", type=int, default=18000, help="Target manifold triangle budget")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Z rotation (deg) so front faces -Y")
    p.add_argument("--symmetrize-head", action="store_true", default=True)
    p.add_argument("--no-symmetrize-head", dest="symmetrize_head", action="store_false")
    p.add_argument("--swap-hands", action="store_true", default=False, help="Replace fused hands past wrists with clean stylized 5-finger hands")
    p.add_argument("--keep-existing-materials", action="store_true", default=False)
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


def import_and_normalize(filepath: str, height: float, rotate_z_deg: float) -> bpy.types.Object:
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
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
    obj.name = "HumanoidClean"
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    if abs(rotate_z_deg) > 1e-3:
        obj.rotation_euler = (0.0, 0.0, math.radians(rotate_z_deg))
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    mn, mx = world_bbox(obj)
    dims = mx - mn
    if dims.z > 1e-4:
        s = height / dims.z
        obj.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mn, mx = world_bbox(obj)

    obj.location = (-0.5 * (mn.x + mx.x), -0.5 * (mn.y + mx.y), -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def _add_capsule_segment(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float, segs: int = 8) -> None:
    d = p1 - p0
    length = d.length
    if length < 1e-5:
        return
    t = d.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.85 else Vector((0.0, 1.0, 0.0))
    u = (ref - t * ref.dot(t)).normalized()
    v = t.cross(u).normalized()

    rings = []
    for k, (pt, rad) in enumerate(((p0, r0), (p0.lerp(p1, 0.5), 0.5 * (r0 + r1)), (p1, r1))):
        ring = []
        for s in range(segs):
            a = (s / float(segs)) * math.tau
            ring.append(bm.verts.new(pt + u * (math.cos(a) * rad) + v * (math.sin(a) * rad)))
        rings.append(ring)

    for r in range(len(rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[r][s], rings[r][sn], rings[r + 1][sn], rings[r + 1][s]))
    # Cap both ends
    c0 = bm.verts.new(p0 - t * (r0 * 0.45))
    c1 = bm.verts.new(p1 + t * (r1 * 0.55))
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((rings[0][sn], rings[0][s], c0))
        bm.faces.new((rings[-1][s], rings[-1][sn], c1))


def swap_stylized_hands(obj: bpy.types.Object, height: float) -> None:
    """Trim fused AI hand blobs past the wrists and graft clean symmetrical 5-finger stylized hands."""
    H = height
    verts = [v.co.copy() for v in obj.data.vertices]
    # Locate arm tips on +X (left) and -X (right)
    arm_l = [v for v in verts if v.x > 0.22 * H and 0.38 * H < v.z < 0.84 * H]
    arm_r = [v for v in verts if v.x < -0.22 * H and 0.38 * H < v.z < 0.84 * H]
    if not arm_l or not arm_r:
        print("[CLEANUP] Could not locate A-pose arms for hand swap; skipping.")
        return

    tip_l = max(arm_l, key=lambda v: v.x)
    tip_r = min(arm_r, key=lambda v: v.x)
    sh_z = 0.785 * H
    sh_x = 0.115 * H

    # Symmetrical wrist positions (~82% from shoulder to fingertip)
    avg_tip_x = 0.5 * (abs(tip_l.x) + abs(tip_r.x))
    avg_tip_y = 0.5 * (tip_l.y + tip_r.y)
    avg_tip_z = 0.5 * (tip_l.z + tip_r.z)

    # Hand scale relative to height (~10.5% of height from wrist to middle fingertip)
    hs = H / 1.75
    cut_frac = 0.805
    wr_x = sh_x + (avg_tip_x - sh_x) * cut_frac
    wr_y = avg_tip_y
    wr_z = sh_z + (avg_tip_z - sh_z) * cut_frac

    # Arm direction (pointing outward & down along A-pose)
    dir_l = (Vector((avg_tip_x, avg_tip_y, avg_tip_z)) - Vector((sh_x, 0.0, sh_z))).normalized()

    bm = bmesh.new()
    bm.from_mesh(obj.data)

    # Delete vertices past wrist plane along arm direction on both sides
    to_del = []
    for v in bm.verts:
        if abs(v.co.x) > wr_x * 0.92 and 0.32 * H < v.co.z < 0.75 * H:
            sx = 1.0 if v.co.x > 0 else -1.0
            wr_pt = Vector((sx * wr_x, wr_y, wr_z))
            d_arm = Vector((sx * dir_l.x, dir_l.y, dir_l.z)).normalized()
            if (v.co - wr_pt).dot(d_arm) > 0.008 * hs:
                to_del.append(v)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="VERTS")

    # Fill open wrist holes cleanly
    b_edges = [e for e in bm.edges if e.is_boundary]
    if b_edges:
        bmesh.ops.holes_fill(bm, edges=b_edges, sides=32)

    # Build crisp stylized 5-finger hands (palm + separated slightly curled thumb & 4 fingers)
    for sx in (1.0, -1.0):
        wr_pt = Vector((sx * wr_x, wr_y, wr_z))
        # Local hand frame: fwd = along arm out/down, thumb_dir = -Y (character front), palm_in = toward body/down
        fwd = Vector((sx * dir_l.x, dir_l.y, dir_l.z)).normalized()
        front = Vector((0.0, -1.0, 0.0))
        front = (front - fwd * front.dot(fwd)).normalized()
        palm_norm = fwd.cross(front).normalized() * (-sx)  # points inward toward hip/thigh

        # Wrist overlap plug + sculpted palm wedge (4 overlapping capsules for solid palm shape)
        palm_len = 0.072 * hs
        for lat_off, rad_p in ((-0.024, 0.017), (-0.008, 0.020), (0.008, 0.020), (0.024, 0.017)):
            p_start = wr_pt - fwd * (0.014 * hs) + front * (lat_off * 0.55 * hs)
            p_end = wr_pt + fwd * palm_len + front * (lat_off * hs) + palm_norm * (0.004 * hs)
            _add_capsule_segment(bm, p_start, p_end, rad_p * hs, (rad_p * 0.92) * hs, segs=8)

        # 4 separated stylized fingers (index, middle, ring, pinky) gently curved inward
        finger_specs = [
            (0.027, 0.066, 0.0088),  # Index (front)
            (0.009, 0.074, 0.0092),  # Middle
            (-0.009, 0.068, 0.0086), # Ring
            (-0.026, 0.054, 0.0076), # Pinky (back)
        ]
        for lat, flen, frad in finger_specs:
            base = wr_pt + fwd * (palm_len * 0.96) + front * (lat * hs) + palm_norm * (0.004 * hs)
            mid = base + fwd * (flen * 0.54 * hs) + palm_norm * (0.010 * hs) + front * (lat * 0.08 * hs)
            tip = mid + fwd * (flen * 0.46 * hs) + palm_norm * (0.020 * hs)
            _add_capsule_segment(bm, base, mid, frad * hs, (frad * 0.86) * hs, segs=8)
            _add_capsule_segment(bm, mid, tip, (frad * 0.86) * hs, (frad * 0.65) * hs, segs=8)

        # Thumb branching cleanly forward & inward from wrist base
        th_base = wr_pt + fwd * (0.020 * hs) + front * (0.026 * hs) + palm_norm * (0.006 * hs)
        th_mid = th_base + fwd * (0.032 * hs) + front * (0.026 * hs) + palm_norm * (0.012 * hs)
        th_tip = th_mid + fwd * (0.024 * hs) + front * (0.010 * hs) + palm_norm * (0.014 * hs)
        _add_capsule_segment(bm, th_base, th_mid, 0.0112 * hs, 0.0094 * hs, segs=8)
        _add_capsule_segment(bm, th_mid, th_tip, 0.0094 * hs, 0.0072 * hs, segs=8)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(f"[CLEANUP] Grafted clean 5-finger stylized hands at wrist_x=+-{wr_x:.3f}m, z={wr_z:.3f}m")


def symmetrize_head_region(obj: bpy.types.Object, height: float) -> None:
    """Smoothly symmetrize the head/face across X=0 using surface BVH projection (zero seam creases!)."""
    H = height
    z_blend_lo = 0.78 * H
    z_blend_hi = 0.835 * H

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm)

    new_coords: list[tuple[int, Vector]] = []
    for v in bm.verts:
        if v.co.z <= z_blend_lo:
            continue
        t = min(1.0, max(0.0, (v.co.z - z_blend_lo) / max(1e-4, z_blend_hi - z_blend_lo)))
        # Smoothstep blend across neck so collar transitions seamlessly
        w = t * t * (3.0 - 2.0 * t)
        mir = Vector((-v.co.x, v.co.y, v.co.z))
        hit_co, _n, _idx, dist = bvh.find_nearest(mir)
        if hit_co is not None and dist < 0.045 * H:
            sym_target = Vector((0.5 * (v.co.x - hit_co.x), 0.5 * (v.co.y + hit_co.y), 0.5 * (v.co.z + hit_co.z)))
            new_coords.append((v.index, v.co.lerp(sym_target, 0.85 * w)))

    for idx, co in new_coords:
        bm.verts[idx].co = co

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(f"[CLEANUP] Symmetrized {len(new_coords)} head vertices above z={z_blend_lo:.3f}m")


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.input):
        raise FileNotFoundError(f"Input not found: {args.input}")

    clear_scene()
    obj = import_and_normalize(args.input, args.height, args.rotate_z_deg)
    print(f"[CLEANUP] Imported {args.input}: {count_tris(obj)} tris, H={args.height:.2f}m")

    if args.swap_hands:
        swap_stylized_hands(obj, args.height)

    # Close unwelded UV-chart slits before Voxel Remesh
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    obj.data.validate(verbose=False)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0020)
    b_edges = [e for e in bm.edges if e.is_boundary]
    if b_edges:
        bmesh.ops.holes_fill(bm, edges=b_edges, sides=24)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    rem_open = sum(1 for e in bm.edges if e.is_boundary)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    if rem_open > 0:
        sol = obj.modifiers.new(name="CloseShell", type="SOLIDIFY")
        sol.thickness = max(0.007, args.height * 0.0045)
        sol.offset = -1.0
        bpy.ops.object.modifier_apply(modifier=sol.name)

    # High-detail Voxel Remesh preserving Direct3D-V3 sculpted planes & clean 5-finger hands!
    voxel_sz = max(0.0036, args.height * 0.0024)
    rem = obj.modifiers.new(name="WatertightRemesh", type="REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel_sz
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)
    print(f"[CLEANUP] Voxel remesh (voxel={voxel_sz:.4f}m) -> {count_tris(obj)} tris")

    # Gentle smooth (only 2 iterations so sharp collars, noses, eyes & buckles stay crisp!)
    sm = obj.modifiers.new(name="GentleSmooth", type="SMOOTH")
    sm.factor = 0.35
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier=sm.name)

    if args.symmetrize_head:
        symmetrize_head_region(obj, args.height)

    # Collapse decimation to clean game-ready manifold budget
    cur_tris = count_tris(obj)
    if args.target_tris > 0 and cur_tris > args.target_tris:
        dec = obj.modifiers.new(name="CleanDecimate", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = max(0.01, min(1.0, float(args.target_tris) / float(cur_tris)))
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)

    # Post-decimate manifold weld & smooth shading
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

    # Re-ground accurately at Z=0
    mn, mx = world_bbox(obj)
    obj.location = (-0.5 * (mn.x + mx.x), -0.5 * (mn.y + mx.y), -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Strip old blurry AI materials unless explicitly kept; assign clean neutral matte material for UltraTex
    if not args.keep_existing_materials:
        obj.data.materials.clear()
        mat = bpy.data.materials.new(name="Mat_UltraTex_Base")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.75, 0.75, 0.75, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.80
        obj.data.materials.append(mat)

    # Clean, non-overlapping, un-mirrored Smart UV Project for UltraTex 2K multi-view bake!
    while len(obj.data.uv_layers) > 0:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.014, correct_aspect=True)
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
    print(f"[CLEANUP] Exported clean UV-unwrapped humanoid GLB ({count_tris(obj)} tris): {args.output}")


if __name__ == "__main__":
    main()
