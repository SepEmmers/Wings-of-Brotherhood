#!/usr/bin/env python3
"""
Headless Blender Python (bpy) Character Mesh Repair Pipeline.

Usage:
    blender --background --python tools/ai_3d_pipeline/fix_character.py -- \
        --input model.glb --output fixed.glb [options]

Repairs AI-generated stylized humanoid characters in 7 deterministic steps:
  1. Import, normalize (centered X/Y, grounded Z=0, facing -Y, target height), backup Source_High.
  2. Automated bmesh hygiene (merge by distance, purge loose/zero-area geo, recalc normals, fill holes, optional solid wrist cores).
  3. Watertight modifier stack (inward Solidify -> Voxel Remesh -> Corrective Smooth -> optional Decimate).
  4. Clean Smart UV Project unwrap.
  5. Metallic-safe Cycles 2K Color-only Diffuse texture transfer BEFORE deformations.
  6. Post-bake procedural anatomical fixes (smooth shoulder-pivot forward arm rotation + symmetric mid-face/nose depth push).
  7. GLB export with packed textures, JSON mesh health report, and 4+ diagnostic PNG renders.

Compatible with both Blender 4.x and Blender 5.x (uses portable Cycles CPU/GPU baking & studio renders).
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    p = argparse.ArgumentParser(
        description="Headless Blender 4.x/5.x character mesh repair, texture transfer, and anatomical polish pipeline."
    )
    p.add_argument("--input", required=True, help="Input mesh (.glb/.gltf/.fbx/.obj)")
    p.add_argument("--output", required=True, help="Output repaired .glb path")
    p.add_argument("--height", type=float, default=1.70, help="Normalized working height in meters (default: 1.70)")
    p.add_argument(
        "--preserve-height",
        action="store_true",
        default=False,
        help="Restore the original input height before exporting",
    )
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Optional Z rotation (deg) so character faces -Y")
    p.add_argument("--solidify-thickness", type=float, default=0.004, help="Inward Solidify thickness in meters (default: 0.004)")
    p.add_argument("--voxel-size", type=float, default=0.0035, help="Voxel Remesh voxel size in meters (default: 0.0035)")
    p.add_argument("--smooth-factor", type=float, default=0.5, help="Corrective Smooth factor (default: 0.5)")
    p.add_argument("--smooth-iterations", type=int, default=5, help="Corrective Smooth iterations (default: 5)")
    p.add_argument("--target-faces", type=int, default=0, help="Optional Decimate target face count (0 = keep remesh)")
    p.add_argument("--tex-size", type=int, default=2048, help="Baked diffuse texture resolution (default: 2048)")
    p.add_argument("--bake-samples", type=int, default=16, help="Cycles bake samples (default: 16)")
    p.add_argument("--cage-extrusion", type=float, default=0.015, help="Bake cage extrusion in meters (default: 0.015)")
    p.add_argument("--max-ray-distance", type=float, default=0.05, help="Bake max ray distance in meters (default: 0.05)")
    p.add_argument("--arm-forward-deg", type=float, default=12.0, help="Rotate arms forward around shoulder pivot in degrees (default: 12.0)")
    p.add_argument("--face-depth", type=float, default=0.015, help="Mid-face/nose forward depth restoration in meters (default: 0.015)")
    p.add_argument("--roughness", type=float, default=0.80, help="Stylized matte Principled BSDF roughness (default: 0.80)")
    p.add_argument("--no-seal-wrist-cuffs", action="store_true", default=False, help="Disable internal solid wrist core plugs before Voxel Remesh")
    p.add_argument("--debug-dir", default="", help="Optional output directory for 4+ diagnostic PNG renders")
    return p.parse_args(argv)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_v = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    max_v = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return min_v, max_v


def select_only(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def set_smooth_shading(obj: bpy.types.Object) -> None:
    mesh = obj.data
    if hasattr(mesh, "polygons") and len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def configure_cycles(scene: bpy.types.Scene, samples: int, use_denoising: bool = False) -> None:
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = use_denoising
    if use_denoising and hasattr(scene.cycles, "denoiser"):
        try:
            scene.cycles.denoiser = "OPENIMAGEDENOISE"
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Step 1: Import, Normalize & Backup
# ---------------------------------------------------------------------------
def step1_import_normalize_and_backup(
    filepath: str,
    target_height: float,
    rotate_z_deg: float,
) -> tuple[bpy.types.Object, bpy.types.Object, float]:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
    elif ext == ".obj":
        if hasattr(bpy.ops.wm, "obj_import"):
            bpy.ops.wm.obj_import(filepath=filepath)
        else:
            bpy.ops.import_scene.obj(filepath=filepath)
    else:
        raise ValueError(f"Unsupported input format: {ext}")

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh objects found in {filepath}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    working = bpy.context.view_layer.objects.active
    working.name = "Character_Repaired"

    for other in list(bpy.context.scene.objects):
        if other != working:
            bpy.data.objects.remove(other, do_unlink=True)

    if abs(rotate_z_deg) > 1e-4:
        working.rotation_euler = (0.0, 0.0, math.radians(rotate_z_deg))
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    min_v, max_v = world_bbox(working)
    orig_height = max(1e-4, max_v.z - min_v.z)
    scale_to_target = target_height / orig_height
    working.scale = (scale_to_target, scale_to_target, scale_to_target)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    min_v, max_v = world_bbox(working)
    cx = 0.5 * (min_v.x + max_v.x)
    cy = 0.5 * (min_v.y + max_v.y)
    cz = min_v.z
    working.location = (-cx, -cy, -cz)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Duplicate pristine high-res source with original textures intact
    source_high = working.copy()
    source_high.data = working.data.copy()
    source_high.name = "Source_High"
    bpy.context.collection.objects.link(source_high)
    set_smooth_shading(source_high)
    source_high.hide_viewport = True
    source_high.hide_render = True

    orig_restore_scale = orig_height / target_height
    print(
        f"[STEP 1] Imported & normalized: orig_H={orig_height:.3f}m -> working_H={target_height:.3f}m, "
        f"verts={len(working.data.vertices)}, faces={len(working.data.polygons)}"
    )
    return working, source_high, orig_restore_scale


# ---------------------------------------------------------------------------
# Step 2: Automated Mesh Hygiene (bmesh) + Optional Solid Wrist Cores
# ---------------------------------------------------------------------------
def _insert_solid_wrist_cores(bm: bmesh.types.BMesh, height: float) -> int:
    """
    Insert small conservative solid bmesh capsules inside each wrist/cuff junction
    BEFORE Voxel Remesh so hollow paper-thin wrist shells inside sleeve cuffs fuse
    into 100% solid watertight anatomy while preserving cuff lip overhang and fingers.
    """
    H = height
    verts = [v.co.copy() for v in bm.verts]
    inserted = 0

    for side in (-1.0, 1.0):
        # Gather arm vertices well outside the torso
        arm_vs = [
            v for v in verts
            if (v.x * side) > 0.16 * H and 0.35 * H < v.z < 0.85 * H
        ]
        if len(arm_vs) < 40:
            continue

        max_x_abs = max(abs(v.x) for v in arm_vs)
        if max_x_abs < 0.24 * H:
            continue

        # Measure cross-section span along the outer arm to find the wrist-to-forearm corridor.
        # On an A-pose character, palm center sits ~86-90% of max reach, wrist ~79-85%, lower forearm ~66-78%.
        samples = []
        for frac in (0.70, 0.75, 0.80, 0.85, 0.89):
            x_target = side * (frac * max_x_abs)
            band = [v for v in arm_vs if abs(v.x - x_target) < 0.018 * H]
            if len(band) >= 6:
                cy = sum(v.y for v in band) / len(band)
                cz = sum(v.z for v in band) / len(band)
                # Conservative local radius from interquartile / median radial distance
                dists = sorted(math.hypot(v.y - cy, v.z - cz) for v in band)
                med_r = dists[len(dists) // 2]
                samples.append((frac, Vector((x_target, cy, cz)), med_r))

        if len(samples) < 3:
            continue

        # Build a tapered solid plug from lower forearm (~70%) through wrist (~82%) to palm base (~89%)
        # Wide enough (~74% of local wrist radius) to completely fill the hollow wrist cave inside the cuff
        # while staying safely inside the outer green cuff wall.
        p_forearm = samples[0][1]
        p_wrist = samples[len(samples) // 2][1]
        p_palm = samples[-1][1]
        min_med_r = min(s[2] for s in samples[1:])
        core_r = max(0.014 * (H / 1.70), min(0.026 * (H / 1.70), min_med_r * 0.74))

        for seg_a, seg_b, rad_scale in ((p_forearm, p_wrist, 1.12), (p_wrist, p_palm, 0.92)):
            axis = seg_b - seg_a
            seg_len = axis.length
            if seg_len < 0.005:
                continue
            mid = 0.5 * (seg_a + seg_b)
            rot_q = Vector((0.0, 0.0, 1.0)).rotation_difference(axis.normalized())
            mat = Matrix.Translation(mid) @ rot_q.to_matrix().to_4x4()
            r = core_r * rad_scale
            bmesh.ops.create_cone(
                bm,
                cap_ends=True,
                cap_tris=False,
                segments=16,
                radius1=r,
                radius2=r * 0.88,
                depth=seg_len + r * 0.8,
                matrix=mat,
            )
            inserted += 1

    return inserted


def step2_bmesh_hygiene(obj: bpy.types.Object, height: float, seal_wrist_cuffs: bool) -> None:
    obj.data.materials.clear()
    obj.data.validate(verbose=False)

    bm = bmesh.new()
    bm.from_mesh(obj.data)

    # 1. Merge vertices by distance (0.0005 m)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)

    # 2. Delete zero-area faces, loose edges, loose vertices
    zero_faces = [f for f in bm.faces if f.calc_area() < 1e-8]
    if zero_faces:
        bmesh.ops.delete(bm, geom=zero_faces, context="FACES")

    loose_edges = [e for e in bm.edges if len(e.link_faces) == 0]
    if loose_edges:
        bmesh.ops.delete(bm, geom=loose_edges, context="EDGES")

    loose_verts = [v for v in bm.verts if len(v.link_edges) == 0]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context="VERTS")

    # 3. Recalculate face normals consistently outside
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # 4. Fill small open boundary holes
    boundary_edges = [e for e in bm.edges if e.is_boundary]
    filled_before = len(boundary_edges)
    if boundary_edges:
        bmesh.ops.holes_fill(bm, edges=boundary_edges, sides=24)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # 5. Seal hollow wrist caves inside cuffs with conservative internal wrist cores before Voxel Remesh
    plug_cnt = 0
    if seal_wrist_cuffs:
        plug_cnt = _insert_solid_wrist_cores(bm, height)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    rem_boundary = sum(1 for e in bm.edges if e.is_boundary)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(
        f"[STEP 2] bmesh hygiene done: pre_boundary={filled_before}, post_boundary={rem_boundary}, "
        f"wrist_cores={plug_cnt}, verts={len(obj.data.vertices)}, faces={len(obj.data.polygons)}"
    )


# ---------------------------------------------------------------------------
# Step 3: Watertight Remesh & Sleeve Smoothing (Exact Modifier Stack)
# ---------------------------------------------------------------------------
def step3_watertight_remesh_stack(
    obj: bpy.types.Object,
    solidify_thickness: float,
    voxel_size: float,
    smooth_factor: float,
    smooth_iterations: int,
    target_faces: int,
) -> None:
    select_only(obj)
    orig_min, orig_max = world_bbox(obj)

    # 1. SOLIDIFY (inward offset=-1.0 to seal hollow hands/cuffs without bloating silhouette)
    #    IMPORTANT: Leave use_even_offset=False and clamp miter thickness so acute non-manifold
    #    creases NEVER shoot long miter spikes outside the mesh!
    if solidify_thickness > 0.0:
        mod_sol = obj.modifiers.new(name="Fix_Solidify", type="SOLIDIFY")
        mod_sol.thickness = solidify_thickness
        mod_sol.offset = -1.0
        if hasattr(mod_sol, "use_even_offset"):
            mod_sol.use_even_offset = False
        if hasattr(mod_sol, "thickness_clamp"):
            mod_sol.thickness_clamp = 0.5
        bpy.ops.object.modifier_apply(modifier=mod_sol.name)

        # Safety guard: clamp/remove any vertex pushed outside the source bbox + 15mm margin
        pad = Vector((0.015, 0.015, 0.015))
        lo = orig_min - pad
        hi = orig_max + pad
        bm_guard = bmesh.new()
        bm_guard.from_mesh(obj.data)
        bad_verts = [
            v for v in bm_guard.verts
            if (v.co.x < lo.x or v.co.x > hi.x or v.co.y < lo.y or v.co.y > hi.y or v.co.z < lo.z or v.co.z > hi.z)
        ]
        if bad_verts:
            bmesh.ops.delete(bm_guard, geom=bad_verts, context="VERTS")
            bm_guard.to_mesh(obj.data)
            obj.data.update()
            print(f"[STEP 3] Purged {len(bad_verts)} post-Solidify outlier spike verts.")
        bm_guard.free()

    # 2. REMESH (VOXEL)
    mod_rem = obj.modifiers.new(name="Fix_VoxelRemesh", type="REMESH")
    mod_rem.mode = "VOXEL"
    mod_rem.voxel_size = voxel_size
    mod_rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=mod_rem.name)
    remesh_faces = len(obj.data.polygons)

    # 3. CORRECTIVE_SMOOTH (flattens jagged arm shards while preserving volume)
    mod_cs = obj.modifiers.new(name="Fix_CorrectiveSmooth", type="CORRECTIVE_SMOOTH")
    mod_cs.factor = smooth_factor
    mod_cs.iterations = smooth_iterations
    mod_cs.use_only_smooth = True
    bpy.ops.object.modifier_apply(modifier=mod_cs.name)

    # 4. Optional DECIMATE (calibrated against triangle count so --target-faces hits exact budget)
    obj.data.calc_loop_triangles()
    cur_tris = len(obj.data.loop_triangles)
    if target_faces > 0 and cur_tris > target_faces:
        ratio = max(0.01, min(1.0, float(target_faces) / float(cur_tris)))
        mod_dec = obj.modifiers.new(name="Fix_Decimate", type="DECIMATE")
        mod_dec.decimate_type = "COLLAPSE"
        mod_dec.ratio = ratio
        mod_dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod_dec.name)

    # Final manifold polish: remove degenerates, purge any non-manifold slivers, fill holes, recalc normals
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0001)
    zero_faces = [f for f in bm.faces if f.calc_area() < 1e-8]
    if zero_faces:
        bmesh.ops.delete(bm, geom=zero_faces, context="FACES")
    # Remove any non-manifold fin faces (edges with >2 adjacent faces) and seal resulting boundaries
    for _ in range(3):
        nm_faces = set()
        for e in bm.edges:
            if len(e.link_faces) > 2:
                smallest = min(e.link_faces, key=lambda f: f.calc_area())
                nm_faces.add(smallest)
        if not nm_faces:
            break
        bmesh.ops.delete(bm, geom=list(nm_faces), context="FACES")
        bd = [e for e in bm.edges if e.is_boundary]
        if bd:
            bmesh.ops.holes_fill(bm, edges=bd, sides=16)
    # Remove disconnected tiny floating islands (keep main character body component)
    bm.verts.ensure_lookup_table()
    visited = set()
    components = []
    for v in bm.verts:
        if v in visited:
            continue
        comp = []
        stack = [v]
        visited.add(v)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                nb = e.other_vert(cur)
                if nb not in visited:
                    visited.add(nb)
                    stack.append(nb)
        components.append(comp)
    if len(components) > 1:
        components.sort(key=len, reverse=True)
        drop_verts = [v for comp in components[1:] for v in comp]
        bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
        print(f"[STEP 3] Removed {len(components)-1} tiny floating island(s) ({len(drop_verts)} verts).")

    bd_final = [e for e in bm.edges if e.is_boundary]
    if bd_final:
        bmesh.ops.holes_fill(bm, edges=bd_final, sides=16)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    set_smooth_shading(obj)

    print(
        f"[STEP 3] Modifier stack applied (solidify={solidify_thickness}m, voxel={voxel_size}m -> "
        f"{remesh_faces} faces, corrective_smooth={smooth_factor}x{smooth_iterations}, "
        f"final_faces={len(obj.data.polygons)})"
    )


# ---------------------------------------------------------------------------
# Step 4: Auto-UV Unwrap
# ---------------------------------------------------------------------------
def step4_auto_uv_unwrap(obj: bpy.types.Object) -> None:
    select_only(obj)
    while len(obj.data.uv_layers) > 0:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[STEP 4] Auto-UV Smart Project complete (angle=66 deg, margin=0.003)")


# ---------------------------------------------------------------------------
# Step 5: Cycles Texture Transfer (MUST Happen Before Deformations)
# ---------------------------------------------------------------------------
def step5_cycles_texture_transfer(
    working: bpy.types.Object,
    source_high: bpy.types.Object,
    tex_size: int,
    bake_samples: int,
    cage_extrusion: float,
    max_ray_distance: float,
    roughness: float,
) -> bpy.types.Image:
    scene = bpy.context.scene
    configure_cycles(scene, samples=bake_samples, use_denoising=False)

    # Create target material with Principled BSDF + UNCONNECTED active Image Texture node
    mat = bpy.data.materials.new(name="Mat_Character_Repaired")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.02
    spec_inp = bsdf.inputs.get("Specular IOR Level")
    if spec_inp is not None:
        spec_inp.default_value = 0.22

    img = bpy.data.images.new(name="Character_Baked_Albedo", width=tex_size, height=tex_size)
    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.image = img
    tex_node.location = (-360, 260)
    nt.nodes.active = tex_node
    working.data.materials.clear()
    working.data.materials.append(mat)

    # Ensure Source_High transfers full albedo even on metallic brass buckles/buttons
    # (Cycles DIFFUSE COLOR multiplies by (1 - Metallic), so temporarily zero Metallic during bake!)
    saved_metallic = []
    for smat in source_high.data.materials:
        if smat is None or not smat.use_nodes:
            continue
        snt = smat.node_tree
        sbsdf = next((n for n in snt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if sbsdf is not None and "Metallic" in sbsdf.inputs:
            m_inp = sbsdf.inputs["Metallic"]
            orig_links = [lk.from_socket for lk in m_inp.links]
            orig_val = float(m_inp.default_value)
            for lk in list(m_inp.links):
                snt.links.remove(lk)
            m_inp.default_value = 0.0
            saved_metallic.append((snt, m_inp, orig_links, orig_val))

    # Unhide Source_High, select Source_High first, make working active
    source_high.hide_viewport = False
    source_high.hide_render = False
    bpy.ops.object.select_all(action="DESELECT")
    source_high.select_set(True)
    working.select_set(True)
    bpy.context.view_layer.objects.active = working

    # Configure Cycles DIFFUSE COLOR-only bake settings
    bake = scene.render.bake
    bake.use_pass_direct = False
    bake.use_pass_indirect = False
    bake.use_pass_color = True
    bake.use_selected_to_active = True
    bake.cage_extrusion = cage_extrusion
    bake.max_ray_distance = max_ray_distance
    bake.margin = 8

    print(
        f"[STEP 5] Baking {tex_size}x{tex_size} DIFFUSE (COLOR only, samples={bake_samples}, "
        f"cage={cage_extrusion}m, max_ray={max_ray_distance}m)..."
    )
    bpy.ops.object.bake(type="DIFFUSE")

    # Restore Source_High metallic links (good hygiene before deletion)
    for snt, m_inp, orig_links, orig_val in saved_metallic:
        m_inp.default_value = orig_val
        for sock in orig_links:
            snt.links.new(sock, m_inp)

    # Pack baked image & connect to Principled BSDF Base Color
    img.pack()
    nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])

    # Delete Source_High
    src_mesh = source_high.data
    bpy.data.objects.remove(source_high, do_unlink=True)
    if src_mesh and src_mesh.users == 0:
        bpy.data.meshes.remove(src_mesh, do_unlink=True)

    print("[STEP 5] Texture transfer complete, packed, connected to Base Color, Source_High deleted.")
    return img


# ---------------------------------------------------------------------------
# Step 6: Post-Bake Procedural Anatomical Fixes
# ---------------------------------------------------------------------------
def step6_anatomical_fixes(
    obj: bpy.types.Object,
    height: float,
    arm_forward_deg: float,
    face_depth: float,
) -> dict[str, object]:
    H = height
    mesh = obj.data
    verts = mesh.vertices
    coords = [v.co.copy() for v in verts]
    info: dict[str, object] = {}

    # -----------------------------------------------------------------------
    # 6A. Rotate Arms Forward Around Shoulder Pivots (Hermite smoothstep falloff)
    # -----------------------------------------------------------------------
    if abs(arm_forward_deg) > 1e-3:
        # Measure actual arm vertical span from vertices clearly outside the torso
        outer_arm_vs = [c for c in coords if abs(c.x) > 0.22 * H and 0.25 * H < c.z < 0.88 * H]
        if outer_arm_vs:
            arm_z_min = min(c.z for c in outer_arm_vs) - 0.025 * H
            arm_z_max = max(c.z for c in outer_arm_vs) + 0.035 * H
        else:
            arm_z_min = 0.42 * H
            arm_z_max = 0.84 * H

        # Estimate shoulder pivot X/Y/Z cleanly from upper-arm cross-sections on both sides
        shoulder_x_threshold = 0.112 * H
        # Compute torso-arm separator X dynamically below the armpit so coat skirt/pockets are untouched
        armpit_z = 0.72 * H
        pivots = {}
        for side in (-1.0, 1.0):
            band = [
                c for c in coords
                if (0.12 * H < c.x * side < 0.21 * H) and (0.73 * H < c.z < 0.83 * H)
            ]
            if band:
                py = sum(c.y for c in band) / len(band)
                pz = sum(c.z for c in band) / len(band)
            else:
                py = 0.0
                pz = 0.785 * H
            pivots[side] = Vector((side * (shoulder_x_threshold + 0.012 * H), py, pz))

        # Rotating a hanging arm (dz < 0) forward toward -Y around +X uses NEGATIVE angle!
        rot_rad = -math.radians(arm_forward_deg)
        moved_arm_verts = 0

        for i, c in enumerate(coords):
            if c.z < arm_z_min or c.z > arm_z_max:
                continue
            side = 1.0 if c.x >= 0.0 else -1.0
            ax = abs(c.x)

            # Diagonal torso-vs-arm seam threshold:
            # At top of shoulder (z >= 0.76*H): seam starts at ~0.105*H
            # Below armpit (z <= 0.68*H): seam shifts outward to ~0.155*H to clear ribcage & coat hem
            below_armpit_t = smoothstep(0.76 * H, 0.64 * H, c.z)
            x_seam = (0.105 + 0.052 * below_armpit_t) * H
            x_full = x_seam + 0.068 * H

            if ax <= x_seam:
                continue

            wx = smoothstep(x_seam, x_full, ax)
            wz_lo = smoothstep(arm_z_min, arm_z_min + 0.03 * H, c.z)
            wz_hi = 1.0 - smoothstep(arm_z_max - 0.03 * H, arm_z_max, c.z)
            w = wx * wz_lo * wz_hi
            if w <= 1e-4:
                continue

            pivot = pivots[side]
            rel = c - pivot
            ang = rot_rad * w
            ca = math.cos(ang)
            sa = math.sin(ang)
            # Rotate around local X-axis at shoulder pivot
            ny = rel.y * ca - rel.z * sa
            nz = rel.y * sa + rel.z * ca
            coords[i] = Vector((pivot.x + rel.x, pivot.y + ny, pivot.z + nz))
            moved_arm_verts += 1

        info["arm_forward_deg"] = arm_forward_deg
        info["arm_verts_deformed"] = moved_arm_verts
        info["shoulder_pivot_l"] = [round(v, 4) for v in pivots[1.0]]
        print(
            f"[STEP 6A] Rotated arms forward {arm_forward_deg:.1f} deg "
            f"(deformed {moved_arm_verts} verts, pivot_L={info['shoulder_pivot_l']})"
        )

    # -----------------------------------------------------------------------
    # 6B. Restore Face Profile Depth (Exact Symmetric 2D Gaussian Push along -Y)
    # -----------------------------------------------------------------------
    if abs(face_depth) > 1e-5:
        head_z_min = 0.835 * H
        head_z_max = 0.965 * H
        face_z_center = 0.895 * H

        # Measure front-facing head bounding extents to ensure nose/mid-face is targeted accurately
        head_front_vs = [
            c for c in coords
            if head_z_min <= c.z <= head_z_max and abs(c.x) <= 0.075 * H and c.y < 0.0
        ]
        if head_front_vs:
            # Find actual head center Y at mid-face height so ears/back-of-head are cleanly excluded
            head_all_vs = [c for c in coords if head_z_min <= c.z <= head_z_max]
            head_cy = 0.5 * (min(c.y for c in head_all_vs) + max(c.y for c in head_all_vs))
            head_front_y = min(c.y for c in head_front_vs)
        else:
            head_cy = 0.0
            head_front_y = -0.07 * H

        # Two-lobe symmetric Gaussian:
        #   - Broad mid-face / cheek-bridge lift (55%) so nose base & upper lip advance organically
        #   - Focused nose bridge & tip refinement (45%) for crisp stylized side silhouette
        sig_x_broad = 0.028 * H
        sig_z_broad = 0.024 * H
        sig_x_nose = 0.010 * H
        sig_z_nose = 0.012 * H
        nose_z_center = 0.896 * H

        max_face_x = 0.068 * H
        moved_face_verts = 0

        for i, c in enumerate(coords):
            if c.z < head_z_min or c.z > head_z_max:
                continue
            ax = abs(c.x)
            if ax > max_face_x or c.y >= head_cy:
                continue

            # Front-depth mask: 1.0 at front of face, tapering smoothly to 0.0 toward ears/temples (head_cy)
            wy = smoothstep(head_cy, head_cy + 0.55 * (head_front_y - head_cy), c.y)
            if wy <= 1e-4:
                continue

            # Smooth vertical bounds at jawline & hairline
            wz_bounds = smoothstep(head_z_min, head_z_min + 0.018 * H, c.z) * (
                1.0 - smoothstep(head_z_max - 0.020 * H, head_z_max, c.z)
            )
            wx_bounds = 1.0 - smoothstep(max_face_x * 0.72, max_face_x, ax)

            g_broad = math.exp(
                -0.5 * ((ax / sig_x_broad) ** 2 + ((c.z - face_z_center) / sig_z_broad) ** 2)
            )
            g_nose = math.exp(
                -0.5 * ((ax / sig_x_nose) ** 2 + ((c.z - nose_z_center) / sig_z_nose) ** 2)
            )
            push = face_depth * (0.55 * g_broad + 0.45 * g_nose) * wy * wz_bounds * wx_bounds
            if push > 1e-5:
                coords[i] = Vector((c.x, c.y - push, c.z))
                moved_face_verts += 1

        info["face_depth_m"] = face_depth
        info["face_verts_deformed"] = moved_face_verts
        print(
            f"[STEP 6B] Restored symmetric face profile depth (+{face_depth*1000:.1f}mm along -Y, "
            f"deformed {moved_face_verts} verts)"
        )

    # Write deformed coordinates back directly into mesh data
    for v, new_co in zip(verts, coords):
        v.co = new_co
    mesh.update()
    set_smooth_shading(obj)
    return info


# ---------------------------------------------------------------------------
# Step 7: Health Report, Export & 4+ Diagnostic Renders (Blender 4.x & 5.x)
# ---------------------------------------------------------------------------
def compute_mesh_health(obj: bpy.types.Object) -> dict[str, object]:
    obj.data.validate(verbose=False)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    nm_edges = sum(1 for e in bm.edges if not e.is_manifold)
    bd_edges = sum(1 for e in bm.edges if e.is_boundary)
    zero_faces = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
    v_cnt = len(bm.verts)
    f_cnt = len(bm.faces)
    bm.free()

    obj.data.calc_loop_triangles()
    tri_cnt = len(obj.data.loop_triangles)
    min_v, max_v = world_bbox(obj)
    dims = max_v - min_v
    return {
        "vertices": v_cnt,
        "faces": f_cnt,
        "triangles": tri_cnt,
        "non_manifold_edges": nm_edges,
        "boundary_edges": bd_edges,
        "zero_area_faces": zero_faces,
        "bbox_min": [round(min_v.x, 4), round(min_v.y, 4), round(min_v.z, 4)],
        "bbox_max": [round(max_v.x, 4), round(max_v.y, 4), round(max_v.z, 4)],
        "dimensions": [round(dims.x, 4), round(dims.y, 4), round(dims.z, 4)],
    }


def _add_camera(name: str, loc: Vector, target: Vector, lens: float = 55.0) -> bpy.types.Object:
    cam_data = bpy.data.cameras.new(name)
    cam_data.lens = lens
    cam_data.clip_start = 0.02
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new(name, cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = loc
    direction = (target - loc).normalized()
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    return cam_obj


def _find_wrist_closeup_target(obj: bpy.types.Object, height: float) -> tuple[Vector, Vector]:
    """Locate right/left wrist cuff and position camera angled UP under the cuff opening."""
    H = height
    verts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    # Inspect the +X arm (left side of character, facing -Y)
    arm_vs = [v for v in verts if v.x > 0.20 * H and 0.35 * H < v.z < 0.85 * H]
    if arm_vs:
        max_x = max(v.x for v in arm_vs)
        wrist_x = 0.83 * max_x
        band = [v for v in arm_vs if abs(v.x - wrist_x) < 0.025 * H]
        if band:
            wy = sum(v.y for v in band) / len(band)
            wz = sum(v.z for v in band) / len(band)
            target = Vector((wrist_x, wy, wz))
            # Camera below, slightly outward and front-angled looking UP into the wrist/hand cuff
            cam_loc = target + Vector((0.14 * H, -0.15 * H, -0.15 * H))
            return cam_loc, target
    target = Vector((0.30 * H, -0.02 * H, 0.56 * H))
    cam_loc = target + Vector((0.14 * H, -0.15 * H, -0.15 * H))
    return cam_loc, target


def render_diagnostic_views(obj: bpy.types.Object, debug_dir: str) -> list[str]:
    debug_dir = os.path.abspath(debug_dir)
    os.makedirs(debug_dir, exist_ok=True)
    scene = bpy.context.scene
    # Use portable Cycles CPU + OpenImageDenoise (works identically across Blender 4.x and 5.x!)
    configure_cycles(scene, samples=24, use_denoising=True)
    scene.render.resolution_x = 768
    scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    # Neutral bright studio world
    world = bpy.data.worlds.new("DiagWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs["Color"].default_value = (0.22, 0.23, 0.26, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    scene.world = world

    # 3-point neutral studio lighting (key, fill, rim + under-bounce for wrist cuff check)
    min_v, max_v = world_bbox(obj)
    H = max(0.2, max_v.z - min_v.z)
    center = 0.5 * (min_v + max_v)

    lights_cfg = [
        ("KeyLight", "AREA", (1.6 * H, -2.2 * H, 1.9 * H), 160.0 * (H / 1.7) ** 2, (1.0, 0.96, 0.90), 1.6),
        ("FillLight", "AREA", (-1.8 * H, -1.6 * H, 1.1 * H), 70.0 * (H / 1.7) ** 2, (0.86, 0.92, 1.0), 2.0),
        ("RimLight", "AREA", (0.2 * H, 2.2 * H, 1.8 * H), 95.0 * (H / 1.7) ** 2, (1.0, 0.95, 0.88), 1.8),
        ("UnderBounce", "AREA", (0.8 * H, -0.9 * H, 0.12 * H), 28.0 * (H / 1.7) ** 2, (0.95, 0.95, 1.0), 1.4),
    ]
    for lname, ltype, loc, energy, color, sz in lights_cfg:
        ldata = bpy.data.lights.new(lname, type=ltype)
        ldata.energy = energy
        ldata.color = color
        if hasattr(ldata, "size"):
            ldata.size = sz
        lobj = bpy.data.objects.new(lname, ldata)
        bpy.context.collection.objects.link(lobj)
        lobj.location = Vector(loc)
        lobj.rotation_euler = (center - Vector(loc)).normalized().to_track_quat("-Z", "Y").to_euler()

    wrist_cam_loc, wrist_target = _find_wrist_closeup_target(obj, H)
    head_target = Vector((0.0, -0.02 * H, 0.895 * H))
    head_cam_loc = Vector((-0.34 * H, -0.06 * H, 0.905 * H))

    shots = [
        ("front.png", Vector((0.0, -1.85 * H, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("left_side.png", Vector((-1.85 * H, 0.0, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("back.png", Vector((0.0, 1.85 * H, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("wrist_cuff_closeup.png", wrist_cam_loc, wrist_target, 68.0),
        ("head_side_closeup.png", head_cam_loc, head_target, 72.0),
    ]

    rendered_paths = []
    for fname, cam_loc, cam_tgt, lens in shots:
        cam = _add_camera(f"Cam_{fname}", cam_loc, cam_tgt, lens=lens)
        scene.camera = cam
        out_png = os.path.join(debug_dir, fname)
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        rendered_paths.append(out_png)
        bpy.data.objects.remove(cam, do_unlink=True)

    return rendered_paths


def step7_export_and_verify(
    obj: bpy.types.Object,
    output_path: str,
    preserve_height: bool,
    orig_restore_scale: float,
    debug_dir: str,
    deform_info: dict[str, object],
) -> None:
    select_only(obj)

    if preserve_height and abs(orig_restore_scale - 1.0) > 1e-4:
        obj.scale = (orig_restore_scale, orig_restore_scale, orig_restore_scale)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Re-ground cleanly at Z=0
    min_v, max_v = world_bbox(obj)
    obj.location = (-0.5 * (min_v.x + max_v.x), -0.5 * (min_v.y + max_v.y), -min_v.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    health = compute_mesh_health(obj)
    health["deformations"] = deform_info

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    select_only(obj)
    bpy.ops.export_scene.gltf(
        filepath=output_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    health["output_glb"] = os.path.abspath(output_path)

    if debug_dir:
        health["debug_renders"] = render_diagnostic_views(obj, debug_dir)

    print("FIX_CHARACTER_REPORT: " + json.dumps(health, indent=2))


def main() -> None:
    args = parse_args()
    input_path = os.path.abspath(args.input)
    output_path = os.path.abspath(args.output)
    debug_dir = os.path.abspath(args.debug_dir) if args.debug_dir else ""
    if not os.path.isfile(input_path):
        raise FileNotFoundError(f"Input file not found: {input_path}")

    working, source_high, orig_restore_scale = step1_import_normalize_and_backup(
        input_path, args.height, args.rotate_z_deg
    )
    step2_bmesh_hygiene(working, args.height, seal_wrist_cuffs=not args.no_seal_wrist_cuffs)
    step3_watertight_remesh_stack(
        working,
        solidify_thickness=args.solidify_thickness,
        voxel_size=args.voxel_size,
        smooth_factor=args.smooth_factor,
        smooth_iterations=args.smooth_iterations,
        target_faces=args.target_faces,
    )
    step4_auto_uv_unwrap(working)
    step5_cycles_texture_transfer(
        working,
        source_high,
        tex_size=args.tex_size,
        bake_samples=args.bake_samples,
        cage_extrusion=args.cage_extrusion,
        max_ray_distance=args.max_ray_distance,
        roughness=args.roughness,
    )
    deform_info = step6_anatomical_fixes(
        working,
        height=args.height,
        arm_forward_deg=args.arm_forward_deg,
        face_depth=args.face_depth,
    )
    step7_export_and_verify(
        working,
        output_path=output_path,
        preserve_height=args.preserve_height,
        orig_restore_scale=orig_restore_scale,
        debug_dir=debug_dir,
        deform_info=deform_info,
    )


if __name__ == "__main__":
    main()
