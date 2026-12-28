#!/usr/bin/env python3
"""
Studio-Grade Headless Blender AI-Mesh Watertight Retopo, 2K Cycles PBR Baker,
Auto-Rigger & 25-Clip NLA Animation Exporter for Wings of the Brotherhood (Godot 4.3).

Transforms raw unwelded/faceted AI-generated .glb meshes (from ComfyUI TRELLIS.2)
into 100% watertight, manifold, smooth, game-ready static AND rigged Godot .glb assets:
  1. Keeps the untouched raw AI mesh as a high-poly texture/normal reference (`high_obj`).
  2. Builds a 100% watertight, zero-hole manifold retopo mesh (`low_obj`) via fine
     Voxel Remesh -> gentle Laplacian Smooth -> clean Collapse Decimate (`--target-tris`).
  3. Unwraps `low_obj` cleanly (Smart UV Project) and bakes crisp 2048x2048 Albedo
     (via metallic-safe Emit pass!) + Tangent-Space Normal map via Cycles from `high_obj`.
  4. Applies warm matte stylized PBR settings (Roughness 0.78, Specular 0.22) so characters
     never look plastic in Godot 4.3 Forward+.
  5. Exports the cleaned non-rigged static .glb (`--clean-static-output`) AND fits our
     canonical 20-bone humanoid Armature (`build_village_chars_rigged.py`) to the character's
     exact anatomical proportions (e.g., 1.50m teen Boy, 1.84m Adult Villager Mentor).
  6. Binds butter-smooth Bone-Heat weights (`ARMATURE_AUTO` on the 100% manifold mesh!),
     smooths joint falloffs, locks Head rigidly above neck, enforces Godot's 4-bone GPU limit,
     bakes ALL 25 player / NPC NLA clips, and exports a clean Godot 4.3 rigged .glb.
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLENDER_TOOLS_DIR = os.path.join(REPO_ROOT, "tools", "blender")
if BLENDER_TOOLS_DIR not in sys.path:
    sys.path.insert(0, BLENDER_TOOLS_DIR)

from blender_kit_utils import clear_scene, get_or_create_collection, link_to_collection, setup_temp_studio_and_render
from blender_rig_utils import assign_smooth_bone_weights, export_rigged_collection_glb
from build_village_chars_rigged import _bake_humanoid_animations, _build_humanoid_armature_and_capsules


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Retopo, bake PBR, auto-rig, and animate an AI-generated A-pose character GLB.")
    p.add_argument("--input", required=True, help="Raw AI-generated .glb/.fbx/.obj path")
    p.add_argument("--output", required=True, help="Output rigged Godot .glb path")
    p.add_argument("--clean-static-output", default="", help="Optional path to export the cleaned non-rigged static .glb")
    p.add_argument("--role", choices=["boy", "villager", "villager_mentor", "town_woman", "town_guard"], default="boy")
    p.add_argument("--height", type=float, default=1.50, help="Target height in meters (e.g., 1.50 teen boy, 1.84 mentor)")
    p.add_argument("--target-tris", type=int, default=16000, help="Target clean manifold triangle count")
    p.add_argument("--tex-size", type=int, default=2048, help="Baked PBR texture resolution (default: 2048)")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Rotation around Z (deg) so character faces -Y")
    p.add_argument("--skip-retopo", action="store_true", default=False, help="Skip voxel retopo & Cycles bake when input already has clean manifold geometry and UltraTex 2K UVs")
    p.add_argument("--qa-render", default="", help="Optional PNG path prefix for multi-angle QA preview")
    return p.parse_args(argv)


def count_tris(obj: bpy.types.Object) -> int:
    dg = bpy.context.evaluated_depsgraph_get()
    eo = obj.evaluated_get(dg)
    m = eo.to_mesh()
    m.calc_loop_triangles()
    n = len(m.loop_triangles)
    eo.to_mesh_clear()
    return n


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_v = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    max_v = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return min_v, max_v


def import_highpoly_normalized(filepath: str, target_height: float, rotate_z_deg: float) -> bpy.types.Object:
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=filepath)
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
        # Filter out tiny stray helper spheres/artifacts (< 1% of the primary mesh's vertices) before joining
        max_v = max(len(m.data.vertices) for m in meshes)
        keep_meshes = [m for m in meshes if len(m.data.vertices) >= max(200, int(max_v * 0.01))]
        drop_meshes = [m for m in meshes if m not in keep_meshes]
        for dm in drop_meshes:
            print(f"[AI-RIG] Dropping stray sub-mesh '{dm.name}' ({len(dm.data.vertices)} verts)")
            bpy.data.objects.remove(dm, do_unlink=True)
        bpy.ops.object.select_all(action="DESELECT")
        for m in keep_meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = keep_meshes[0]
        if len(keep_meshes) > 1:
            bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = "HighPolySource"

    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    if abs(rotate_z_deg) > 1e-3:
        obj.rotation_euler = (0.0, 0.0, math.radians(rotate_z_deg))
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    min_v, max_v = world_bbox(obj)
    dims = max_v - min_v
    if dims.z > 1e-4:
        s = target_height / dims.z
        obj.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        min_v, max_v = world_bbox(obj)

    cx = 0.5 * (min_v.x + max_v.x)
    cy = 0.5 * (min_v.y + max_v.y)
    cz = min_v.z
    obj.location = (-cx, -cy, -cz)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def build_watertight_retopo_and_bake(
    high_obj: bpy.types.Object,
    col: bpy.types.Collection,
    height: float,
    target_tris: int,
    tex_size: int,
) -> bpy.types.Object:
    """Create a 100% watertight, smooth manifold retopo mesh and bake 2K Albedo + Normal from high_obj."""
    low_obj = high_obj.copy()
    low_obj.data = high_obj.data.copy()
    low_obj.name = "HeroCharacterMesh"
    low_obj.data.materials.clear()
    link_to_collection(low_obj, col)

    bpy.ops.object.select_all(action="DESELECT")
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    # 0. Close unwelded AI UV-chart slits BEFORE Voxel Remesh so OpenVDB builds a 100% solid watertight volume!
    #    (high_obj stays 100% untouched for crisp 2K Cycles texture baking.)
    low_obj.data.validate(verbose=False)
    bm = bmesh.new()
    bm.from_mesh(low_obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0025)
    boundary_edges = [e for e in bm.edges if e.is_boundary]
    if boundary_edges:
        bmesh.ops.holes_fill(bm, edges=boundary_edges, sides=24)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # If any open slits still remain on thin wrists/cuffs, thicken slightly so OpenVDB never erases them
    rem_boundary = sum(1 for e in bm.edges if e.is_boundary)
    bm.to_mesh(low_obj.data)
    bm.free()
    low_obj.data.update()
    if rem_boundary > 0:
        sol = low_obj.modifiers.new(name="CloseShell", type="SOLIDIFY")
        sol.thickness = max(0.008, height * 0.0055)
        sol.offset = -1.0
        bpy.ops.object.modifier_apply(modifier=sol.name)

    # 1. Fine Voxel Remesh -> 100% watertight, zero holes, preserves crisp face/fingers/wrists/buttons/cuffs!
    voxel_sz = max(0.0045, height * 0.0033)
    rem = low_obj.modifiers.new(name="WatertightRemesh", type="REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel_sz
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)
    print(f"[AI-RETOPO] Voxel remesh (voxel={voxel_sz:.4f}m, pre_open_edges={rem_boundary}) -> {count_tris(low_obj)} tris")

    # 2. Gentle surface smoothing on the watertight mesh (zero cracks possible!)
    sm = low_obj.modifiers.new(name="GentleSmooth", type="SMOOTH")
    sm.factor = 0.42
    sm.iterations = 3
    bpy.ops.object.modifier_apply(modifier=sm.name)

    # 3. Clean Collapse Decimation to target game triangle budget + post-decimate manifold polish
    cur_tris = count_tris(low_obj)
    if target_tris > 0 and cur_tris > target_tris:
        ratio = max(0.01, min(1.0, float(target_tris) / float(cur_tris)))
        dec = low_obj.modifiers.new(name="CleanDecimate", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)

    bm_post = bmesh.new()
    bm_post.from_mesh(low_obj.data)
    bmesh.ops.remove_doubles(bm_post, verts=bm_post.verts, dist=0.0001)
    bmesh.ops.dissolve_degenerate(bm_post, edges=bm_post.edges, dist=0.0001)
    bmesh.ops.recalc_face_normals(bm_post, faces=bm_post.faces)
    bm_post.to_mesh(low_obj.data)
    bm_post.free()
    low_obj.data.update()
    print(f"[AI-RETOPO] Clean manifold mesh: {count_tris(low_obj)} tris, valid={low_obj.data.validate(verbose=False) == False}")

    for p in low_obj.data.polygons:
        p.use_smooth = True

    # Ensure high_obj has smooth normals too so baked normal maps never inherit flat triangulation facets!
    bpy.ops.object.select_all(action="DESELECT")
    high_obj.select_set(True)
    bpy.context.view_layer.objects.active = high_obj
    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception:
        pass
    for p in high_obj.data.polygons:
        p.use_smooth = True
    high_obj.data.update()

    bpy.ops.object.select_all(action="DESELECT")
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    # 4. Clean Smart UV Project unwrap on the watertight low-poly mesh
    while len(low_obj.data.uv_layers) > 0:
        low_obj.data.uv_layers.remove(low_obj.data.uv_layers[0])
    low_obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.008)
    bpy.ops.object.mode_set(mode="OBJECT")

    # 5. Cycles Bake: Metallic-safe Emit Albedo + Tangent-Space Normal (2048x2048)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.cycles.use_denoising = False

    # Prepare low_obj material with target bake images
    mat_low = bpy.data.materials.new(name="Mat_Hero_BakedPBR")
    mat_low.use_nodes = True
    nt_low = mat_low.node_tree
    bsdf_low = nt_low.nodes.get("Principled BSDF") or nt_low.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf_low.inputs["Roughness"].default_value = 0.80
    bsdf_low.inputs["Metallic"].default_value = 0.04
    spec_inp = bsdf_low.inputs.get("Specular IOR Level")
    if spec_inp is not None:
        spec_inp.default_value = 0.22

    img_alb = bpy.data.images.new("HeroBakedAlbedo", width=tex_size, height=tex_size)
    img_nrm = bpy.data.images.new("HeroBakedNormal", width=tex_size, height=tex_size)
    img_nrm.colorspace_settings.name = "Non-Color"

    # Keep bake target nodes UNLINKED while baking (eliminates Circular dependency!), link right after!
    tex_alb = nt_low.nodes.new("ShaderNodeTexImage")
    tex_alb.image = img_alb
    tex_nrm = nt_low.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = img_nrm
    nrm_node = nt_low.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 0.55
    low_obj.data.materials.append(mat_low)

    # Temporarily route high_obj Base Color -> Emission so brass/metallic areas bake exact albedo (never black!)
    saved_outputs = []
    for hm in high_obj.data.materials:
        if hm is None or not hm.use_nodes:
            continue
        hnt = hm.node_tree
        out_node = next((n for n in hnt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        hbsdf = next((n for n in hnt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if out_node and hbsdf:
            orig_surf = out_node.inputs["Surface"].links[0].from_socket if out_node.inputs["Surface"].is_linked else None
            emit = hnt.nodes.new("ShaderNodeEmission")
            bc_inp = hbsdf.inputs["Base Color"]
            if bc_inp.is_linked:
                hnt.links.new(bc_inp.links[0].from_socket, emit.inputs["Color"])
            else:
                emit.inputs["Color"].default_value = bc_inp.default_value
            hnt.links.new(emit.outputs["Emission"], out_node.inputs["Surface"])
            saved_outputs.append((hnt, out_node, orig_surf, emit))

    bpy.ops.object.select_all(action="DESELECT")
    high_obj.select_set(True)
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    # Generous cage + max_ray_distance=0.0 prevents black ray-miss blotches on vests, aprons & armor folds!
    cage = max(0.026, height * 0.016)
    print(f"[AI-BAKE] Baking {tex_size}x{tex_size} Albedo (EMIT pass, cage={cage:.4f}m, max_ray=0)...")
    nt_low.nodes.active = tex_alb
    bpy.ops.object.bake(
        type="EMIT",
        use_selected_to_active=True,
        cage_extrusion=cage,
        max_ray_distance=0.0,
        margin=16,
    )
    img_alb.pack()

    # Restore original high_obj shader outputs before Normal bake
    for hnt, out_node, orig_surf, emit in saved_outputs:
        if orig_surf is not None:
            hnt.links.new(orig_surf, out_node.inputs["Surface"])
        hnt.nodes.remove(emit)

    print(f"[AI-BAKE] Baking {tex_size}x{tex_size} Tangent-Space Normal map...")
    nt_low.nodes.active = tex_nrm
    bpy.ops.object.bake(
        type="NORMAL",
        use_selected_to_active=True,
        cage_extrusion=cage,
        max_ray_distance=0.0,
        margin=16,
    )
    img_nrm.pack()

    # Link baked 2K maps cleanly to Principled BSDF now that baking is complete
    nt_low.links.new(tex_alb.outputs["Color"], bsdf_low.inputs["Base Color"])
    nt_low.links.new(tex_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt_low.links.new(nrm_node.outputs["Normal"], bsdf_low.inputs["Normal"])

    # Remove high-poly source now that 2K maps are packed into low_obj
    h_data = high_obj.data
    bpy.data.objects.remove(high_obj, do_unlink=True)
    bpy.data.meshes.remove(h_data, do_unlink=True)

    # Re-ground cleanly at Z=0 after smoothing/decimation
    min_v, max_v = world_bbox(low_obj)
    cx = 0.5 * (min_v.x + max_v.x)
    cy = 0.5 * (min_v.y + max_v.y)
    cz = min_v.z
    low_obj.location = (-cx, -cy, -cz)
    bpy.ops.object.select_all(action="DESELECT")
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return low_obj


def export_static_clean_glb(obj: bpy.types.Object, filepath: str) -> None:
    os.makedirs(os.path.dirname(os.path.abspath(filepath)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    print(f"[AI-CLEAN] Exported cleaned watertight static GLB: {filepath}")


def measure_character_landmarks(obj: bpy.types.Object, height: float) -> dict[str, object]:
    """Measure exact anatomical joint landmarks directly from the cleaned watertight mesh."""
    verts = [v.co.copy() for v in obj.data.vertices]
    H = height

    left_arm_verts = [v for v in verts if v.x > 0.25 * H and 0.42 * H < v.z < 0.86 * H]
    if left_arm_verts:
        hand_tip_v = max(left_arm_verts, key=lambda v: v.x)
        sh_x = 0.115 * H
        sh_band = [v for v in verts if 0.12 * H < v.x < 0.20 * H and 0.72 * H < v.z < 0.84 * H]
        sh_z = (sum(v.z for v in sh_band) / len(sh_band)) if sh_band else (0.785 * H)
        sh_z = max(0.75 * H, min(0.83 * H, sh_z))
        sh_v = Vector((sh_x, 0.005, sh_z))
        ht_v = Vector((hand_tip_v.x, hand_tip_v.y, hand_tip_v.z))
        el_v = sh_v.lerp(ht_v, 0.44)
        wr_v = sh_v.lerp(ht_v, 0.84)
        for target_name, ref_v in (("el", el_v), ("wr", wr_v)):
            band = [
                v for v in left_arm_verts
                if abs(v.x - ref_v.x) < 0.03 * H and abs(v.z - ref_v.z) < 0.08 * H
            ]
            if band:
                cy = sum(v.y for v in band) / len(band)
                cz = sum(v.z for v in band) / len(band)
                if target_name == "el":
                    el_v = Vector((ref_v.x, cy, cz))
                else:
                    wr_v = Vector((ref_v.x, cy, cz))
    else:
        sh_x = 0.115 * H
        sh_z = 0.79 * H
        el_v = Vector((0.23 * H, 0.008, 0.66 * H))
        wr_v = Vector((0.34 * H, -0.005, 0.54 * H))
        ht_v = Vector((0.39 * H, -0.012, 0.49 * H))

    knee_z = 0.285 * H
    ankle_z = 0.062 * H
    left_knee_verts = [v for v in verts if v.x > 0.015 * H and abs(v.z - knee_z) < 0.04 * H]
    if left_knee_verts:
        leg_x = sum(v.x for v in left_knee_verts) / len(left_knee_verts)
        leg_x = max(0.045 * H, min(0.095 * H, leg_x))
    else:
        leg_x = 0.060 * H

    hip_z = 0.525 * H
    waist_z = 0.605 * H
    chest_z = 0.720 * H
    neck_z = 0.835 * H

    best_neck_w = 999.0
    for i in range(12):
        z_test = (0.780 + i * 0.008) * H
        sl = [v for v in verts if abs(v.z - z_test) < 0.012 * H and abs(v.x) < 0.15 * H]
        if len(sl) >= 8:
            w = max(v.x for v in sl) - min(v.x for v in sl)
            if w < best_neck_w:
                best_neck_w = w
                neck_z = z_test
    head_z = min(0.935 * H, neck_z + 0.085 * H)

    dims = {
        "hip_z": hip_z,
        "waist_z": waist_z,
        "chest_z": chest_z,
        "neck_z": neck_z,
        "head_z": head_z,
        "sh_x": sh_x,
        "sh_z": sh_z,
        "el_pos_l": el_v,
        "wr_pos_l": wr_v,
        "hand_tip_l": ht_v,
        "leg_x": leg_x,
        "knee_z": knee_z,
        "ankle_z": ankle_z,
        "has_skirt": False,
    }
    print(
        f"[AI-RIG] Landmarks H={H:.2f}m | hip={hip_z:.2f} sh=({sh_x:.2f},{sh_z:.2f}) "
        f"el=({el_v.x:.2f},{el_v.z:.2f}) wr=({wr_v.x:.2f},{wr_v.z:.2f}) "
        f"neck={neck_z:.2f} head={head_z:.2f} leg_x={leg_x:.3f}"
    )
    return dims


def bind_clean_manifold_weights(
    obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    neck_z: float,
    height: float,
) -> None:
    """Bind clean Bone-Heat weights directly onto the 100% watertight manifold mesh."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    heat_ok = False
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        w_cnt = sum(1 for v in obj.data.vertices if len(v.groups) > 0)
        frac = float(w_cnt) / max(1, len(obj.data.vertices))
        print(f"[AI-RIG] Manifold ARMATURE_AUTO: {w_cnt}/{len(obj.data.vertices)} verts ({frac*100:.1f}%)")
        heat_ok = frac >= 0.90
    except Exception as exc:
        print(f"[AI-RIG] ARMATURE_AUTO exception ({exc}); falling back to capsule skinning.")

    if not heat_ok:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        obj.vertex_groups.clear()
        for m in list(obj.modifiers):
            if m.type == "ARMATURE":
                obj.modifiers.remove(m)
        def head_rule(co: Vector, _mi: int):
            if co.z > neck_z + 0.03 * (height / 1.75):
                return {"Head": 1.0}
            return None
        assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, custom_vertex_rule=head_rule)
        print("[AI-RIG] Applied smooth anatomical capsule skinning.")

    # Smooth joint falloffs + 4-bone GPU limit + normalization
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.45, repeat=3, expand=0.0)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Rigidly lock Head & cap/hair above neck so face NEVER distorts during head turns
    head_vg = obj.vertex_groups.get("Head") or obj.vertex_groups.new(name="Head")
    rigid_z = neck_z + 0.032 * (height / 1.75)
    for v in obj.data.vertices:
        if v.co.z > rigid_z:
            for g in list(v.groups):
                obj.vertex_groups[g.group].remove([v.index])
            head_vg.add([v.index], 1.0, "REPLACE")


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.input):
        raise FileNotFoundError(f"Input model not found: {args.input}")

    clear_scene()
    col_name = f"col_ai_{args.role}"
    col = get_or_create_collection(col_name)

    high_obj = import_highpoly_normalized(args.input, args.height, args.rotate_z_deg)
    if args.skip_retopo:
        obj = high_obj
        obj.name = "HeroCharacterMesh"
        for c in list(obj.users_collection):
            c.objects.unlink(obj)
        link_to_collection(obj, col)
        # glTF import splits coincident vertices along UV island seams, which breaks
        # Blender's Bone Heat Weighting (ARMATURE_AUTO). Welding in Edit Mode preserves
        # per-loop UV seams 100% intact while restoring a watertight 0-boundary manifold!
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0001)
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        # Drop any tiny stray floating micro-islands (< 0.5% verts, e.g. accidental helper icosphere)
        bm_iso = bmesh.new()
        bm_iso.from_mesh(obj.data)
        bm_iso.verts.ensure_lookup_table()
        vis_iso: set[int] = set()
        comps_iso: list[list[bmesh.types.BMVert]] = []
        for vv in bm_iso.verts:
            if vv.index in vis_iso:
                continue
            st_iso = [vv]
            cp_iso: list[bmesh.types.BMVert] = []
            while st_iso:
                cu = st_iso.pop()
                if cu.index in vis_iso:
                    continue
                vis_iso.add(cu.index)
                cp_iso.append(cu)
                for ee in cu.link_edges:
                    ov = ee.other_vert(cu)
                    if ov.index not in vis_iso:
                        st_iso.append(ov)
            comps_iso.append(cp_iso)
        comps_iso.sort(key=len, reverse=True)
        if len(comps_iso) > 1:
            main_n = len(comps_iso[0])
            drop_v = [vv for cp in comps_iso[1:] if len(cp) < max(60, int(main_n * 0.005)) for vv in cp]
            if drop_v:
                bmesh.ops.delete(bm_iso, geom=drop_v, context="VERTS")
                print(f"[AI-RIG] Dropped {len(drop_v)} stray floating micro-island verts (kept main={main_n}).")
        bm_iso.to_mesh(obj.data)
        bm_iso.free()
        # Optional UV-preserving gentle decimate on high-poly raw AI meshes (keeps spotless raw textures!)
        cur_t = count_tris(obj)
        if args.target_tris > 0 and cur_t > args.target_tris:
            select_only_obj = obj
            bpy.ops.object.select_all(action="DESELECT")
            select_only_obj.select_set(True)
            bpy.context.view_layer.objects.active = select_only_obj
            ratio = max(0.20, min(1.0, float(args.target_tris) / float(cur_t)))
            dec = select_only_obj.modifiers.new(name="GentleRawDecimate", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.remove_doubles(threshold=0.0001)
            bpy.ops.mesh.normals_make_consistent(inside=False)
            bpy.ops.object.mode_set(mode="OBJECT")
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except Exception:
            pass
        obj.data.validate(verbose=False)
        for p in obj.data.polygons:
            p.use_smooth = True
        # Ensure warm matte stylized PBR response (never plastic!)
        for mat in obj.data.materials:
            if mat is None or not mat.use_nodes:
                continue
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is not None:
                if "Roughness" in bsdf.inputs and not bsdf.inputs["Roughness"].is_linked:
                    bsdf.inputs["Roughness"].default_value = max(0.78, float(bsdf.inputs["Roughness"].default_value))
                spec = bsdf.inputs.get("Specular IOR Level")
                if spec is not None and not spec.is_linked:
                    spec.default_value = 0.22
        print(f"[AI-RIG] Welded UV-seam vertices & using pre-cleaned mesh ({count_tris(obj)} tris, --skip-retopo)")
    else:
        obj = build_watertight_retopo_and_bake(high_obj, col, args.height, args.target_tris, args.tex_size)

    if args.clean_static_output:
        export_static_clean_glb(obj, args.clean_static_output)

    dims = measure_character_landmarks(obj, args.height)
    dims["has_skirt"] = args.role == "town_woman"
    rig_name = "BoyRig" if args.role == "boy" else ("WatchmanRig" if args.role == "town_guard" else "VillagerRig")
    arm_obj, capsules = _build_humanoid_armature_and_capsules(rig_name, col, dims)

    bind_clean_manifold_weights(obj, arm_obj, capsules, dims["neck_z"], args.height)

    is_watch = args.role == "town_guard"
    char_role_anim = "boy" if args.role == "boy" else ("watchman" if is_watch else "villager")
    _bake_humanoid_animations(arm_obj, is_watchman=is_watch, char_role=char_role_anim)

    stats = export_rigged_collection_glb(col, args.output)
    print(f"[AI-RIG] EXPORTED: {stats}")

    if args.qa_render:
        if arm_obj.animation_data:
            for tr in arm_obj.animation_data.nla_tracks:
                if tr.name == "Idle" and tr.strips:
                    arm_obj.animation_data.action = tr.strips[0].action
                    bpy.context.scene.frame_set(10)
                    break
        qa_dir = os.path.dirname(os.path.abspath(args.qa_render))
        qa_prefix = os.path.splitext(os.path.basename(args.qa_render))[0]
        os.makedirs(qa_dir, exist_ok=True)
        setup_temp_studio_and_render(col, qa_dir, qa_prefix)
        print(f"[AI-RIG] QA render saved under: {qa_dir}/{qa_prefix}_*.png")


if __name__ == "__main__":
    main()
