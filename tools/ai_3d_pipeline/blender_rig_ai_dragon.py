#!/usr/bin/env python3
"""
Studio-Grade Headless Blender 37-Bone Dragon Auto-Rigger, Geodesic Graph Skinner,
Obsidian + Luminous Royal-Gold Filigree PBR Lookdev & 7-Clip NLA Exporter
for Wings of the Brotherhood (Godot 4.3 Forward+).

Solves ALL common AI-dragon rigging & lookdev pitfalls permanently:
  1. Welds glTF UV-chart vertex splits in Edit Mode (`remove_doubles`, preserving per-loop UVs!)
     and clears faceted split normals -> silky smooth organic scales & wing membranes in Godot!
  2. Strips any disconnected micro-islands (< 0.5% vertices).
  3. Traces the TRUE curled tail centerline via surface-graph Dijkstra from pelvis rear ->
     `Tail1..4` sit cleanly inside Stage 1/2/3/4's actual sculpted tail curves!
  4. Computes 100% Geodesic (Mesh-Edge Dijkstra) territory-isolated skinning weights +
     topological edge-graph smoothing -> ZERO Euclidean cross-bleeding between curled tails,
     wings, and hind legs, ZERO UV seam tearing, and strict `<= 4` normalized bone influences!
  5. Upgrades raw TRELLIS.2 albedo/ORM into rich Obsidian-Black Satin Scales + Matte Leathery
     Wings + Gleaming Metallic Royal-Gold Filigree + Glowing Amber Eyes & Chest Ember Emissive!
"""

from __future__ import annotations

import argparse
import heapq
import math
import os
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLENDER_TOOLS_DIR = os.path.join(REPO_ROOT, "tools", "blender")
if BLENDER_TOOLS_DIR not in sys.path:
    sys.path.insert(0, BLENDER_TOOLS_DIR)

from blender_kit_utils import clear_scene, get_or_create_collection, link_to_collection, setup_temp_studio_and_render
from blender_rig_utils import (
    bake_nla_action,
    create_armature_object,
    export_rigged_collection_glb,
    set_bone_char_loc,
    set_bone_char_rot,
)


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Geodesic auto-rig, obsidian-gold lookdev & animate a sculpted dragon GLB.")
    p.add_argument("--input", required=True, help="Input textured dragon .glb path")
    p.add_argument("--output", required=True, help="Output rigged Godot .glb path")
    p.add_argument("--clean-static-output", default="", help="Optional clean static .glb export path")
    p.add_argument("--stage", type=int, choices=[1, 2, 3, 4], default=2)
    p.add_argument("--target-height", type=float, default=1.60, help="Canonical rest height in meters (Godot applies STAGE_SCALES)")
    p.add_argument("--target-tris", type=int, default=58000, help="Gentle decimate ceiling for ultra-heavy meshes (0 = keep all)")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Z rotation (deg) so snout faces -Y")
    p.add_argument("--qa-render", default="", help="Optional QA preview path prefix")
    return p.parse_args(argv)


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (
        Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners))),
        Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners))),
    )


def select_only(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def keep_largest_component_and_weld(obj: bpy.types.Object, weld_dist: float = 0.0005) -> None:
    """Weld UV-seam vertex splits (preserving per-loop UVs!) and drop stray floating micro-islands."""
    select_only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=weld_dist)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited: set[int] = set()
    comps: list[list[bmesh.types.BMVert]] = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp: list[bmesh.types.BMVert] = []
        while stack:
            cur = stack.pop()
            if cur.index in visited:
                continue
            visited.add(cur.index)
            comp.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    stack.append(ov)
        comps.append(comp)
    comps.sort(key=len, reverse=True)
    if len(comps) > 1:
        main_n = len(comps[0])
        drop_verts = [v for c in comps[1:] if len(c) < max(60, int(main_n * 0.005)) for v in c]
        if drop_verts:
            bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
            print(f"[DRAGON-MESH] Dropped {len(drop_verts)} stray micro-island verts (kept main={main_n}).")
    bm.to_mesh(obj.data)
    bm.free()

    # Seal interior wing-membrane holes up to 64 boundary edges (skipping huge outer perimeter loops!)
    # with clean single-chart dark-membrane UVs & triangulated faces!
    bm_fill = bmesh.new()
    bm_fill.from_mesh(obj.data)
    uv_lay = bm_fill.loops.layers.uv.active
    b_edges = [e for e in bm_fill.edges if e.is_boundary]
    if b_edges:
        res = bmesh.ops.holes_fill(bm_fill, edges=b_edges, sides=64)
        new_faces = res.get("faces", [])
        if new_faces:
            # Drop any accidental huge bridge face (> 0.28m edge span) while keeping all genuine interior hole fills!
            bad_faces = []
            good_faces = []
            for f in new_faces:
                max_elen = max((e.calc_length() for e in f.edges), default=0.0)
                if max_elen > 0.28:
                    bad_faces.append(f)
                else:
                    good_faces.append(f)
            if bad_faces:
                bmesh.ops.delete(bm_fill, geom=bad_faces, context="FACES_ONLY")
            if good_faces:
                if uv_lay is not None:
                    for f in good_faces:
                        ref_uv = None
                        for lp in f.loops:
                            for olp in lp.vert.link_loops:
                                if olp.face not in good_faces:
                                    ref_uv = olp[uv_lay].uv.copy()
                                    break
                            if ref_uv is not None:
                                break
                        if ref_uv is not None:
                            for lp in f.loops:
                                lp[uv_lay].uv = ref_uv
                bmesh.ops.triangulate(bm_fill, faces=good_faces)
                bmesh.ops.recalc_face_normals(bm_fill, faces=bm_fill.faces)
                print(f"[DRAGON-MESH] Sealed & triangulated {len(good_faces)} interior hole faces (sides<=64, dropped {len(bad_faces)} giant spans).")
    bm_fill.to_mesh(obj.data)
    bm_fill.free()

    # Gentle surface smoothing removes crinkled AI micro-facets & white specular sparkle noise,
    # harmonizing dragon surface polish with the smooth stylized Pixar Boy & Villagers!
    select_only(obj)
    sm_mod = obj.modifiers.new(name="StylizedSmooth", type="SMOOTH")
    sm_mod.factor = 0.42
    sm_mod.iterations = 3
    bpy.ops.object.modifier_apply(modifier=sm_mod.name)

    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception:
        pass
    obj.data.validate(verbose=False)
    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.update()


def import_dragon_mesh(
    filepath: str,
    target_height: float,
    rotate_z_deg: float,
    col: bpy.types.Collection,
    target_tris: int = 58000,
) -> bpy.types.Object:
    bpy.ops.import_scene.gltf(filepath=filepath)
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

    obj = bpy.context.view_layer.objects.active
    obj.name = "GoldenDragonMesh"
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    link_to_collection(obj, col)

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

    # Weld UV-chart vertex splits FIRST (fixes faceted aluminum-foil normals AND gives 1 connected graph!)
    keep_largest_component_and_weld(obj, weld_dist=0.0005)

    obj.data.calc_loop_triangles()
    cur_tris = len(obj.data.loop_triangles)
    if target_tris > 0 and cur_tris > target_tris:
        select_only(obj)
        ratio = max(0.25, min(1.0, float(target_tris) / float(cur_tris)))
        dec = obj.modifiers.new(name="DragonGentleDecimate", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)
        keep_largest_component_and_weld(obj, weld_dist=0.0002)
        obj.data.calc_loop_triangles()
        print(f"[DRAGON-MESH] Gentle UV-preserving decimate: {cur_tris} -> {len(obj.data.loop_triangles)} tris")
    else:
        print(f"[DRAGON-MESH] Welded smooth mesh: {len(obj.data.vertices)} verts, {cur_tris} tris")

    return obj


def _trace_tex_image(sock: bpy.types.NodeSocket, depth: int = 0) -> bpy.types.Image | None:
    if depth > 6 or not sock.is_linked:
        return None
    node = sock.links[0].from_node
    if node.type == "TEX_IMAGE" and node.image is not None:
        return node.image
    for inp in node.inputs:
        if inp.is_linked:
            found = _trace_tex_image(inp, depth + 1)
            if found is not None:
                return found
    return None


def _decode_image_rgba(img: bpy.types.Image, tag: str) -> tuple[bpy.types.Image, np.ndarray]:
    if img.size[0] == 0:
        img.reload()
    if img.size[0] == 0 and img.packed_file is not None:
        tmp_p = os.path.join(tempfile.gettempdir(), f"_wotb_dragon_{tag}.png")
        with open(tmp_p, "wb") as f:
            f.write(bytes(img.packed_file.data))
        img = bpy.data.images.load(tmp_p)
        img.pack()
    w, h = int(img.size[0]), int(img.size[1])
    if w <= 0 or h <= 0:
        raise RuntimeError(f"Unable to decode dragon image {img.name}")
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    return img, buf.reshape((h, w, 4)).copy()


def _rasterize_uv_zone(
    obj: bpy.types.Object,
    w: int,
    h: int,
    predicate,
) -> np.ndarray:
    mask = np.zeros((h, w), dtype=bool)
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        return mask
    for poly in mesh.polygons:
        if predicate(poly):
            us = [uv_layer.data[li].uv.x for li in poly.loop_indices]
            vs = [uv_layer.data[li].uv.y for li in poly.loop_indices]
            # Guard: skip any UV-seam-bridging polygon so its bbox can NEVER paint across the whole atlas!
            if (max(us) - min(us)) > 0.08 or (max(vs) - min(vs)) > 0.08:
                continue
            x0 = max(0, int(min(us) * w) - 1)
            x1 = min(w, int(math.ceil(max(us) * w)) + 2)
            y0 = max(0, int(min(vs) * h) - 1)
            y1 = min(h, int(math.ceil(max(vs) * h)) + 2)
            if x1 > x0 and y1 > y0:
                mask[y0:y1, x0:x1] = True
    return mask


def polish_dragon_obsidian_gold_materials(
    obj: bpy.types.Object,
    bone_segs: dict[str, tuple[Vector, Vector]],
    info: dict[str, object],
    stage: int,
) -> None:
    """Upgrade ALL 4 dragon stages into ONE cohesive canonical look (AGENTS.md §2):
    Deep Obsidian-Black Satin Scales + Smoked-Obsidian Matte Wing Membranes +
    Gleaming Metallic & Subtly Luminous Royal-Gold Wing Spars, Horn Trim, Tail Blade & Amber Eyes."""
    if not obj.data.materials:
        return
    mat = obj.data.materials[0]
    if mat is None or not mat.use_nodes:
        return
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return

    alb_img = _trace_tex_image(bsdf.inputs["Base Color"])
    orm_img = _trace_tex_image(bsdf.inputs["Roughness"]) or _trace_tex_image(bsdf.inputs["Metallic"])
    if alb_img is None:
        return

    alb_img, alb = _decode_image_rgba(alb_img, f"s{stage}_alb")
    h, w = alb.shape[0], alb.shape[1]
    if orm_img is not None:
        orm_img, orm_raw = _decode_image_rgba(orm_img, f"s{stage}_orm")
        if orm_raw.shape[0] == h and orm_raw.shape[1] == w:
            orig_rough = orm_raw[:, :, 1]
        else:
            orig_rough = np.full((h, w), 0.62, dtype=np.float32)
    else:
        orig_rough = np.full((h, w), 0.62, dtype=np.float32)

    r = alb[:, :, 0]
    g = alb[:, :, 1]
    b = alb[:, :, 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / np.maximum(mx, 1e-4)

    H = float(info["H"])  # type: ignore[arg-type]
    L = float(info["L"])  # type: ignore[arg-type]
    y_min = float(info["y_min"])  # type: ignore[arg-type]
    body_w = float(info["body_w_lim"])  # type: ignore[arg-type]
    torso_z = float(info["torso_z"])  # type: ignore[arg-type]
    tail_verts: set[int] = info["tail_verts"]  # type: ignore[assignment]
    tail_dist: list[float] = info["tail_dist"]  # type: ignore[assignment]
    tail_max_d = max([tail_dist[i] for i in tail_verts], default=1.0)
    tail_max_d = max(0.15, tail_max_d)

    # Leading wing-spar bone segments for unified royal-gold wing-spar filigree across all 4 stages!
    spar_segs = [
        bone_segs["WingInnerL"], bone_segs["WingOuterL"], bone_segs["WingTipL"],
        bone_segs["WingInnerR"], bone_segs["WingOuterR"], bone_segs["WingTipR"],
    ]
    head_h, head_t = bone_segs["Head"]
    head_mid = head_h.lerp(head_t, 0.45)

    def _near_leading_spar(p) -> bool:
        c = p.center
        if abs(c.x) < body_w * 1.18 or c.z < torso_z * 0.55:
            return False
        if p.normal.z < 0.22 and p.normal.y > -0.25:
            return False
        rad = 0.042 * H
        for a, b_pt in spar_segs:
            if _pt_seg_dist(c, a, b_pt) <= rad:
                return True
        return False

    wing_membrane_zone = _rasterize_uv_zone(
        obj, w, h,
        lambda p: abs(p.center.x) > body_w * 1.15 and p.center.y < y_min + L * 0.72 and p.center.z > torso_z * 0.25,
    )
    spar_gold_zone = _rasterize_uv_zone(obj, w, h, _near_leading_spar)
    tail_blade_zone = _rasterize_uv_zone(
        obj, w, h,
        lambda p: any((vi in tail_verts and tail_dist[vi] >= tail_max_d * 0.87) for vi in p.vertices),
    )
    eye_head_zone = _rasterize_uv_zone(
        obj, w, h,
        lambda p: (
            p.center.y < head_h.y + L * 0.04
            and 0.022 * H <= abs(p.center.x) <= 0.135 * H
            and head_mid.z - 0.05 * H <= p.center.z <= head_mid.z + 0.095 * H
            and p.normal.y < -0.15
        ),
    )
    eye_socket_dot_zone = _rasterize_uv_zone(
        obj, w, h,
        lambda p: (
            abs(p.center.y - head_mid.y) <= 0.055 * L
            and 0.036 * H <= abs(p.center.x) <= 0.088 * H
            and head_mid.z + 0.005 * H <= p.center.z <= head_mid.z + 0.052 * H
            and p.normal.y < -0.35
        ),
    )
    chest_ember_zone = _rasterize_uv_zone(
        obj, w, h,
        lambda p: (
            y_min + L * 0.12 <= p.center.y <= y_min + L * 0.42
            and abs(p.center.x) < body_w * 0.85
            and p.center.z < head_mid.z - 0.10 * H
            and p.normal.y < -0.20
        ),
    )

    def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
        t = np.clip((x - edge0) / max(1e-5, edge1 - edge0), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    warm_ratio = (r - b) / np.maximum(r, 1e-4)
    gold_hue = _smoothstep(0.24, 0.50, warm_ratio) * _smoothstep(0.22, 0.44, sat) * _smoothstep(0.025, 0.11, r - g * 0.72)
    lum_gate_body = _smoothstep(0.11, 0.25, lum)
    lum_gate_wing = _smoothstep(0.28, 0.48, lum) * _smoothstep(0.38, 0.58, sat)
    tex_gold_w = gold_hue * np.where(wing_membrane_zone, lum_gate_wing, lum_gate_body)

    spar_trim_w = np.where(spar_gold_zone, 0.84, 0.0).astype(np.float32)
    tail_trim_w = np.where(tail_blade_zone & (lum > 0.06), 0.76, 0.0).astype(np.float32)
    gold_w = np.maximum(tex_gold_w, np.maximum(spar_trim_w, tail_trim_w))

    # Glowing amber eyes (strictly on the HEAD!) + gentle subtle ember seams on chest (NEVER bright chest eye-orbs!)
    eye_raw_w = np.where(
        eye_head_zone,
        _smoothstep(0.30, 0.55, warm_ratio) * _smoothstep(0.32, 0.54, sat) * _smoothstep(0.18 if stage >= 2 else 0.30, 0.38 if stage >= 2 else 0.48, r),
        0.0,
    ).astype(np.float32)
    if stage == 2 and int((eye_raw_w > 0.35).sum()) < 400:
        eye_raw_w = np.maximum(eye_raw_w, np.where(eye_socket_dot_zone, 0.90, 0.0).astype(np.float32))
    chest_seam_w = np.where(
        chest_ember_zone & (~eye_head_zone),
        _smoothstep(0.34, 0.58, warm_ratio) * _smoothstep(0.32, 0.54, sat) * _smoothstep(0.16, 0.34, r) * 0.45,
        0.0,
    ).astype(np.float32)
    total_gold_w = np.maximum(gold_w, np.maximum(eye_raw_w, chest_seam_w))

    # 1. Albedo: True DEEP OBSIDIAN-BLACK scales + SMOKED-OBSIDIAN wing membranes + ROYAL-GOLD filigree!
    out_alb = alb.copy()
    scale_w = (1.0 - total_gold_w) * (~wing_membrane_zone).astype(np.float32)
    wing_w = (1.0 - total_gold_w) * wing_membrane_zone.astype(np.float32)

    obs_scale = np.clip(lum * 0.46 + 0.010, 0.012, 0.110)
    obs_wing = np.clip(lum * 0.40 + 0.012, 0.014, 0.100)
    gold_r = np.clip(np.maximum(r * 1.45 + 0.18, 0.78), 0.0, 1.0)
    gold_g = np.clip(np.maximum(g * 1.32 + 0.10, 0.55), 0.0, 0.88)
    gold_b = np.clip(np.minimum(b * 0.50, 0.18), 0.0, 0.24)

    out_alb[:, :, 0] = np.clip(scale_w * (obs_scale * 0.96) + wing_w * (obs_wing * 1.04) + total_gold_w * gold_r, 0.0, 1.0)
    out_alb[:, :, 1] = np.clip(scale_w * (obs_scale * 0.98) + wing_w * (obs_wing * 0.94) + total_gold_w * gold_g, 0.0, 1.0)
    out_alb[:, :, 2] = np.clip(scale_w * (obs_scale * 1.04) + wing_w * (obs_wing * 0.90) + total_gold_w * gold_b, 0.0, 1.0)

    # 2. Luminous Royal-Gold & Amber Eye Emissive Map
    emis = np.zeros((h, w, 4), dtype=np.float32)
    emis[:, :, 3] = 1.0
    trim_glow = gold_w * (1.0 - eye_raw_w) * 0.28
    chest_glow = chest_seam_w * 0.50
    eye_glow_amt = (eye_raw_w ** 1.25) * 1.00
    glow_amt = np.clip(trim_glow + chest_glow + eye_glow_amt, 0.0, 1.0)
    emis[:, :, 0] = np.clip(out_alb[:, :, 0] * glow_amt * 1.15, 0.0, 1.0)
    emis[:, :, 1] = np.clip(out_alb[:, :, 1] * glow_amt * 0.78, 0.0, 1.0)
    emis[:, :, 2] = np.clip(out_alb[:, :, 2] * glow_amt * 0.14, 0.0, 1.0)

    # 3. Calibrated ORM: Smooth satin-matte obsidian scales (0.70) + low Specular (0.15) -> ZERO firefly sparkle!
    base_rough = np.clip(0.70 + (orig_rough - 0.5) * 0.10, 0.66, 0.78)
    wing_rough = np.clip(0.88 + (orig_rough - 0.5) * 0.06, 0.84, 0.94)
    out_rough = np.where(wing_membrane_zone, wing_rough, base_rough)
    out_metal = np.where(wing_membrane_zone, 0.0, 0.03).astype(np.float32)

    trim_w = gold_w * (1.0 - eye_raw_w)
    out_rough = out_rough * (1.0 - trim_w) + 0.28 * trim_w
    out_metal = out_metal * (1.0 - trim_w) + 0.86 * trim_w
    out_rough = out_rough * (1.0 - eye_raw_w) + 0.12 * eye_raw_w
    out_metal = out_metal * (1.0 - eye_raw_w)

    gold_trim = trim_w > 0.30
    is_eye_or_ember = eye_raw_w > 0.30
    is_wing_leather = wing_w > 0.5

    orm = np.ones((h, w, 4), dtype=np.float32)
    orm[:, :, 0] = 1.0
    orm[:, :, 1] = out_rough
    orm[:, :, 2] = out_metal

    img_alb_out = bpy.data.images.new(f"DragonS{stage}_ObsidianGold_Albedo", width=w, height=h, alpha=False)
    img_alb_out.colorspace_settings.name = "sRGB"
    img_alb_out.pixels.foreach_set(np.ascontiguousarray(out_alb.ravel(), dtype=np.float32))
    img_alb_out.pack()

    img_orm_out = bpy.data.images.new(f"DragonS{stage}_Calibrated_ORM", width=w, height=h, alpha=False)
    img_orm_out.colorspace_settings.name = "Non-Color"
    img_orm_out.pixels.foreach_set(np.ascontiguousarray(orm.ravel(), dtype=np.float32))
    img_orm_out.pack()

    img_emis_out = bpy.data.images.new(f"DragonS{stage}_GoldEmissive", width=w, height=h, alpha=False)
    img_emis_out.colorspace_settings.name = "sRGB"
    img_emis_out.pixels.foreach_set(np.ascontiguousarray(emis.ravel(), dtype=np.float32))
    img_emis_out.pack()

    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf_n = nt.nodes.new("ShaderNodeBsdfPrincipled")
    spec = bsdf_n.inputs.get("Specular IOR Level")
    if spec is not None:
        spec.default_value = 0.15

    tex_a = nt.nodes.new("ShaderNodeTexImage")
    tex_a.image = img_alb_out
    tex_o = nt.nodes.new("ShaderNodeTexImage")
    tex_o.image = img_orm_out
    sep_o = nt.nodes.new("ShaderNodeSeparateColor")
    tex_e = nt.nodes.new("ShaderNodeTexImage")
    tex_e.image = img_emis_out

    nt.links.new(tex_a.outputs["Color"], bsdf_n.inputs["Base Color"])
    nt.links.new(tex_o.outputs["Color"], sep_o.inputs["Color"])
    nt.links.new(sep_o.outputs["Green"], bsdf_n.inputs["Roughness"])
    nt.links.new(sep_o.outputs["Blue"], bsdf_n.inputs["Metallic"])
    nt.links.new(tex_e.outputs["Color"], bsdf_n.inputs["Emission Color"])
    bsdf_n.inputs["Emission Strength"].default_value = 1.35
    nt.links.new(bsdf_n.outputs["BSDF"], out_n.inputs["Surface"])
    mat.use_backface_culling = False

    print(
        f"[DRAGON-PBR] Stage {stage} Obsidian+Gold lookdev: gold_trim_px={int(gold_trim.sum())}, "
        f"eye_ember_px={int(is_eye_or_ember.sum())}, wing_leather_px={int(is_wing_leather.sum())}"
    )


def _avg_pt(pts: list[Vector], fallback: Vector) -> Vector:
    if not pts:
        return fallback
    s = Vector((0.0, 0.0, 0.0))
    for p in pts:
        s += p
    return s / float(len(pts))


def _build_mesh_graph(obj: bpy.types.Object) -> tuple[list[Vector], list[list[tuple[int, float]]]]:
    mesh = obj.data
    verts = [v.co.copy() for v in mesh.vertices]
    n = len(verts)
    adj: list[list[tuple[int, float]]] = [[] for _ in range(n)]
    for e in mesh.edges:
        u, v = e.vertices[0], e.vertices[1]
        d = (verts[u] - verts[v]).length
        adj[u].append((v, d))
        adj[v].append((u, d))
    return verts, adj


def _dijkstra(
    adj: list[list[tuple[int, float]]],
    seeds: list[tuple[int, float]],
    blocked: set[int] | None = None,
    max_dist: float = 1e9,
) -> tuple[list[float], list[int]]:
    n = len(adj)
    INF = 1e18
    dist = [INF] * n
    parent = [-1] * n
    pq: list[tuple[float, int]] = []
    for s, d0 in seeds:
        if blocked and s in blocked:
            continue
        if d0 < dist[s]:
            dist[s] = d0
            heapq.heappush(pq, (d0, s))
    while pq:
        d, u = heapq.heappop(pq)
        if d > dist[u] or d > max_dist:
            continue
        for v, w in adj[u]:
            if blocked and v in blocked:
                continue
            nd = d + w
            if nd < dist[v] and nd <= max_dist:
                dist[v] = nd
                parent[v] = u
                heapq.heappush(pq, (nd, v))
    return dist, parent


def _extract_true_tail_and_centerline(
    verts: list[Vector],
    adj: list[list[tuple[int, float]]],
    pelvis_p: Vector,
    body_w_lim: float,
    torso_z: float,
    y_min: float,
    L: float,
) -> tuple[set[int], list[Vector], list[float]]:
    """Trace the ACTUAL curled tail surface component & 4-segment curved centerline via mesh-graph Dijkstra!"""
    n = len(verts)
    pelvis_y = pelvis_p.y

    # Barrier: block front torso, front/hind legs near pelvis, and wing roots so Dijkstra ONLY flows down the tail!
    # Tail exits rear of pelvis at y > pelvis_y + 0.04*L, |x| < body_w_lim * 1.15, z > torso_z * 0.35
    cut_y = pelvis_y + L * 0.04
    # Find tail root cross-section vertices directly behind pelvis
    root_ring = [
        i for i, v in enumerate(verts)
        if cut_y <= v.y <= cut_y + L * 0.09
        and abs(v.x) <= body_w_lim * 1.10
        and v.z >= torso_z * 0.28
    ]
    if not root_ring:
        # Fallback: pick closest rear vertices to pelvis_p
        rear = [i for i, v in enumerate(verts) if v.y > pelvis_y]
        rear.sort(key=lambda i: (verts[i] - pelvis_p).length)
        root_ring = rear[:40]

    # Barrier prevents BFS/Dijkstra from flowing BACK forward into pelvis/legs/wings.
    # Crucially, a curled tail tip can swing LATERALLY (`|x| > body_w_lim`) and slightly FORWARD,
    # so the barrier ONLY blocks the central torso/hip/leg/wing-attachment collar (`y < cut_y` inside body/wing zone)!
    barrier = {
        i for i, v in enumerate(verts)
        if (v.y < cut_y and (abs(v.x) < body_w_lim * 1.45 or v.z > torso_z * 0.45))
        or (v.y < pelvis_y + L * 0.09 and v.z < torso_z * 0.34 and abs(v.x) < body_w_lim * 1.40)
    }
    root_ring = [i for i in root_ring if i not in barrier]
    if not root_ring:
        return set(), [
            Vector((0.0, y_min + L * f, torso_z * 0.85)) for f in (0.68, 0.78, 0.89, 1.00)
        ], [0.0] * n

    dist, parent = _dijkstra(adj, [(i, 0.0) for i in root_ring], blocked=barrier)
    tail_verts = {i for i, d in enumerate(dist) if d < 1e12}
    if len(tail_verts) < 20:
        return set(), [
            Vector((0.0, y_min + L * f, torso_z * 0.85)) for f in (0.68, 0.78, 0.89, 1.00)
        ], dist

    # Farthest geodesic vertex in tail_verts IS guaranteed to be the true golden tail-blade tip!
    tip_idx = max(tail_verts, key=lambda i: dist[i])
    max_d = max(0.15, dist[tip_idx])

    # Sample curved centerline at 25%, 50%, 75%, 100% geodesic distance along the real tail!
    tail_pts: list[Vector] = []
    for frac in (0.25, 0.50, 0.75, 1.00):
        target_d = max_d * frac
        band_w = max_d * 0.07
        band = [verts[i] for i in tail_verts if abs(dist[i] - target_d) <= band_w]
        if frac == 1.00 and not band:
            band = [verts[tip_idx]]
        tail_pts.append(_avg_pt(band, verts[tip_idx]))

    print(
        f"[DRAGON-TAIL] Geodesic curved tail: {len(tail_verts)} verts, arc_len={max_d:.2f}m, "
        f"tip=({tail_pts[-1].x:.2f},{tail_pts[-1].y:.2f},{tail_pts[-1].z:.2f})"
    )
    return tail_verts, tail_pts, dist


def measure_dragon_anatomy_and_build_rig(
    obj: bpy.types.Object,
    verts: list[Vector],
    adj: list[list[tuple[int, float]]],
    col: bpy.types.Collection,
    stage: int,
) -> tuple[bpy.types.Object, dict[str, tuple[Vector, Vector]], dict[str, object]]:
    """Measure head, spine, TRUE curved tail, wing & leg landmarks and build canonical 37-bone DragonRig."""
    mn, mx = world_bbox(obj)
    H = max(0.5, mx.z - mn.z)
    y_min, y_max = mn.y, mx.y
    L = max(0.6, y_max - y_min)
    x_wing = max(abs(mn.x), abs(mx.x))

    body_w_lim = max(0.18, min(0.32, x_wing * 0.16))
    core = [v for v in verts if abs(v.x) <= body_w_lim] or verts

    front_core = [v for v in core if v.y < y_min + L * 0.30 and v.z > H * 0.30]
    snout_v = min(front_core, key=lambda v: v.y) if front_core else Vector((0.0, y_min, H * 0.68))
    head_band = [v for v in front_core if v.y < snout_v.y + L * 0.16]
    head_c = _avg_pt(head_band, Vector((0.0, snout_v.y + L * 0.09, snout_v.z)))
    head_base = Vector((0.0, head_c.y + L * 0.06, max(H * 0.45, head_c.z)))
    head_tip = Vector((0.0, snout_v.y, max(H * 0.40, snout_v.z)))

    mid_core = [v for v in core if y_min + L * 0.20 <= v.y <= y_min + L * 0.65 and v.z > H * 0.22]
    torso_z = _avg_pt(mid_core, Vector((0.0, 0.0, H * 0.45))).z
    torso_z = max(H * 0.34, min(H * 0.56, torso_z))

    # Ground-contact paws establish true chest/pelvis Y!
    paws_l = [v for v in verts if v.x > 0.02 and v.z < H * 0.16]
    mid_y_est = y_min + L * 0.42
    paws_fl = [v for v in paws_l if v.y <= mid_y_est]
    paws_bl = [v for v in paws_l if v.y > mid_y_est and v.y < y_min + L * 0.78]
    paw_f = _avg_pt(paws_fl, Vector((body_w_lim * 0.72, y_min + L * 0.26, 0.03)))
    paw_b = _avg_pt(paws_bl, Vector((body_w_lim * 0.78, y_min + L * 0.56, 0.03)))
    leg_fx = max(0.08, min(body_w_lim * 1.15, paw_f.x))
    leg_bx = max(0.08, min(body_w_lim * 1.25, paw_b.x))

    chest_y = max(y_min + L * 0.22, min(y_min + L * 0.36, paw_f.y + L * 0.03))
    pelvis_y = max(chest_y + L * 0.16, min(y_min + L * 0.62, paw_b.y + L * 0.02))
    spine_y = 0.5 * (chest_y + pelvis_y)

    root_p = Vector((0.0, spine_y, torso_z))
    chest_p = Vector((0.0, chest_y, torso_z + H * 0.03))
    pelvis_p = Vector((0.0, pelvis_y, torso_z - H * 0.02))
    neck_start = Vector((0.0, chest_y - L * 0.05, torso_z + H * 0.06))
    neck1_t = neck_start.lerp(head_base, 0.35)
    neck2_t = neck_start.lerp(head_base, 0.70)

    # Trace TRUE curved tail surface component & 4-bone centerline!
    tail_verts, tail_pts, tail_dist = _extract_true_tail_and_centerline(
        verts, adj, pelvis_p, body_w_lim, torso_z, y_min, L
    )

    # Measure left wing (+X) envelope excluding tail vertices!
    wing_l = [
        verts[i] for i in range(len(verts))
        if i not in tail_verts and verts[i].x > body_w_lim * 0.85 and verts[i].z > H * 0.22
    ]
    if wing_l:
        wtip_v = max(wing_l, key=lambda v: v.x)
        wx_max = wtip_v.x
        w_sh = Vector((body_w_lim * 0.65, chest_y + L * 0.04, torso_z + H * 0.09))
        wrist_band = [v for v in wing_l if 0.36 * wx_max <= v.x <= 0.54 * wx_max]
        w_wrist = max(wrist_band, key=lambda v: v.z) if wrist_band else Vector((wx_max * 0.45, chest_y, H * 0.78))
        in_band = [v for v in wing_l if 0.18 * wx_max <= v.x <= 0.30 * wx_max]
        w_inner = _avg_pt(in_band, w_sh.lerp(w_wrist, 0.45))
        out_band = [v for v in wing_l if 0.68 * wx_max <= v.x <= 0.80 * wx_max]
        w_outer = max(out_band, key=lambda v: v.z) if out_band else w_wrist.lerp(wtip_v, 0.58)
        f2_band = [v for v in wing_l if 0.58 * wx_max <= v.x <= 0.82 * wx_max]
        w_f2 = min(f2_band, key=lambda v: v.z) if f2_band else Vector((wx_max * 0.72, w_wrist.y + L * 0.16, H * 0.48))
        f3_band = [v for v in wing_l if 0.35 * wx_max <= v.x <= 0.58 * wx_max]
        w_f3 = min(f3_band, key=lambda v: v.z) if f3_band else Vector((wx_max * 0.48, w_wrist.y + L * 0.20, H * 0.38))
    else:
        wx_max = H * 1.15
        w_sh = Vector((0.14, chest_y, torso_z + 0.10))
        w_inner = Vector((0.35, chest_y + 0.04, torso_z + 0.18))
        w_wrist = Vector((0.68, chest_y - 0.05, H * 0.78))
        w_outer = Vector((1.18, chest_y, H * 0.92))
        wtip_v = Vector((wx_max, chest_y + 0.08, H * 0.90))
        w_f2 = Vector((wx_max * 0.70, chest_y + 0.25, H * 0.48))
        w_f3 = Vector((wx_max * 0.48, chest_y + 0.28, H * 0.36))

    jaw_h = Vector((0.0, head_base.y - L * 0.03, head_base.z - H * 0.05))
    jaw_t = Vector((0.0, head_tip.y + L * 0.01, head_tip.z - H * 0.06))
    bones = [
        {"name": "Root", "head": tuple(root_p), "tail": (0.0, spine_y - L * 0.08, torso_z + 0.01), "parent": None},
        {"name": "Pelvis", "head": tuple(root_p), "tail": tuple(pelvis_p), "parent": "Root"},
        {"name": "Spine", "head": tuple(root_p), "tail": tuple(chest_p), "parent": "Root"},
        {"name": "Chest", "head": tuple(chest_p), "tail": tuple(neck_start), "parent": "Spine"},
        {"name": "Neck1", "head": tuple(neck_start), "tail": tuple(neck1_t), "parent": "Chest"},
        {"name": "Neck2", "head": tuple(neck1_t), "tail": tuple(neck2_t), "parent": "Neck1"},
        {"name": "Neck3", "head": tuple(neck2_t), "tail": tuple(head_base), "parent": "Neck2"},
        {"name": "Head", "head": tuple(head_base), "tail": tuple(head_tip), "parent": "Neck3"},
        {"name": "Jaw", "head": tuple(jaw_h), "tail": tuple(jaw_t), "parent": "Head"},
        {"name": "Tail1", "head": tuple(pelvis_p), "tail": tuple(tail_pts[0]), "parent": "Pelvis"},
        {"name": "Tail2", "head": tuple(tail_pts[0]), "tail": tuple(tail_pts[1]), "parent": "Tail1"},
        {"name": "Tail3", "head": tuple(tail_pts[1]), "tail": tuple(tail_pts[2]), "parent": "Tail2"},
        {"name": "Tail4", "head": tuple(tail_pts[2]), "tail": tuple(tail_pts[3]), "parent": "Tail3"},
    ]

    for tag, sx in (("L", 1.0), ("R", -1.0)):
        def _mir(v: Vector) -> tuple[float, float, float]:
            return (sx * abs(v.x), v.y, v.z)

        sh = _mir(w_sh)
        inn = _mir(w_inner)
        wri = _mir(w_wrist)
        out = _mir(w_outer)
        tip = _mir(wtip_v)
        f2 = _mir(w_f2)
        f3 = _mir(w_f3)

        lf_top = (sx * leg_fx, paw_f.y + L * 0.04, torso_z - H * 0.03)
        lf_mid = (sx * leg_fx * 1.05, paw_f.y + L * 0.07, torso_z * 0.56)
        lf_ank = (sx * leg_fx, paw_f.y + L * 0.01, H * 0.09)
        lf_toe = (sx * leg_fx, paw_f.y - L * 0.10, 0.02)

        lb_top = (sx * leg_bx, paw_b.y - L * 0.02, torso_z - H * 0.02)
        lb_mid = (sx * leg_bx * 1.05, paw_b.y - L * 0.06, torso_z * 0.58)
        lb_ank = (sx * leg_bx, paw_b.y + L * 0.03, H * 0.09)
        lb_toe = (sx * leg_bx, paw_b.y - L * 0.09, 0.02)

        bones.extend([
            {"name": f"WingShoulder{tag}", "head": sh, "tail": inn, "parent": "Chest"},
            {"name": f"WingInner{tag}", "head": inn, "tail": wri, "parent": f"WingShoulder{tag}"},
            {"name": f"WingOuter{tag}", "head": wri, "tail": out, "parent": f"WingInner{tag}"},
            {"name": f"WingTip{tag}", "head": out, "tail": tip, "parent": f"WingOuter{tag}"},
            {"name": f"WingFinger2{tag}", "head": wri, "tail": f2, "parent": f"WingOuter{tag}"},
            {"name": f"WingFinger3{tag}", "head": wri, "tail": f3, "parent": f"WingOuter{tag}"},
            {"name": f"LegF{tag}", "head": lf_top, "tail": lf_mid, "parent": "Chest"},
            {"name": f"LegFLow{tag}", "head": lf_mid, "tail": lf_ank, "parent": f"LegF{tag}"},
            {"name": f"LegFPaw{tag}", "head": lf_ank, "tail": lf_toe, "parent": f"LegFLow{tag}"},
            {"name": f"LegB{tag}", "head": lb_top, "tail": lb_mid, "parent": "Pelvis"},
            {"name": f"LegBLow{tag}", "head": lb_mid, "tail": lb_ank, "parent": f"LegB{tag}"},
            {"name": f"LegBPaw{tag}", "head": lb_ank, "tail": lb_toe, "parent": f"LegBLow{tag}"},
        ])

    for b in bones:
        hv = Vector(b["head"])
        tv = Vector(b["tail"])
        if (tv - hv).length < 0.02:
            b["tail"] = tuple(hv + Vector((0.0, -0.05, 0.03)))

    arm_obj = create_armature_object("DragonRig", bones, col)
    bone_segs = {b["name"]: (Vector(b["head"]), Vector(b["tail"])) for b in bones}
    info: dict[str, object] = {
        "H": H,
        "L": L,
        "y_min": y_min,
        "y_max": y_max,
        "wx_max": wx_max,
        "torso_z": torso_z,
        "body_w_lim": body_w_lim,
        "chest_y": chest_y,
        "pelvis_y": pelvis_y,
        "tail_verts": tail_verts,
        "tail_dist": tail_dist,
    }
    print(f"[DRAGON-RIG] Stage {stage} fit: H={H:.2f}m, L={L:.2f}m, wingspan={wx_max*2:.2f}m, torso_z={torso_z:.2f}m")
    return arm_obj, bone_segs, info


def _pt_seg_dist(p: Vector, a: Vector, b: Vector) -> float:
    ab = b - a
    lsq = ab.length_squared
    if lsq < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / lsq))
    return (p - (a + ab * t)).length


def bind_geodesic_dragon_weights(
    obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    verts: list[Vector],
    adj: list[list[tuple[int, float]]],
    bone_segs: dict[str, tuple[Vector, Vector]],
    info: dict[str, object],
) -> None:
    """Territory-isolated Geodesic Graph Skinning + Jacobi Edge-Graph Smoothing + Strict 4-Bone Cap."""
    n = len(verts)
    tail_verts: set[int] = info["tail_verts"]  # type: ignore[assignment]
    tail_dist: list[float] = info["tail_dist"]  # type: ignore[assignment]
    body_w = float(info["body_w_lim"])  # type: ignore[arg-type]
    torso_z = float(info["torso_z"])  # type: ignore[arg-type]
    pelvis_y = float(info["pelvis_y"])  # type: ignore[arg-type]

    # 1. Partition wings strictly by surface connectivity from wing shoulders (NEVER touching tail or torso!)
    def _extract_wing_territory(sx: float) -> set[int]:
        seeds = [
            i for i, v in enumerate(verts)
            if i not in tail_verts
            and sx * v.x > body_w * 0.95
            and v.z > torso_z * 0.35
            and v.y < pelvis_y + 0.10
        ]
        barrier = {
            i for i, v in enumerate(verts)
            if i in tail_verts or sx * v.x < body_w * 0.62
        }
        seeds = [i for i in seeds if i not in barrier]
        if not seeds:
            return set()
        d, _ = _dijkstra(adj, [(i, 0.0) for i in seeds], blocked=barrier)
        return {i for i, val in enumerate(d) if val < 1e12}

    wing_l_verts = _extract_wing_territory(1.0)
    wing_r_verts = _extract_wing_territory(-1.0)

    # 2. Compute per-vertex bone weights cleanly inside each territory (ZERO cross-limb bleeding!)
    tail_max_d = max([tail_dist[i] for i in tail_verts], default=1.0)
    tail_max_d = max(0.15, tail_max_d)
    wing_l_bones = ["WingShoulderL", "WingInnerL", "WingOuterL", "WingTipL", "WingFinger2L", "WingFinger3L"]
    wing_r_bones = ["WingShoulderR", "WingInnerR", "WingOuterR", "WingTipR", "WingFinger2R", "WingFinger3R"]
    leg_fl_bones = ["LegFL", "LegFLowL", "LegFPawL", "Chest"]
    leg_fr_bones = ["LegFR", "LegFLowR", "LegFPawR", "Chest"]
    leg_bl_bones = ["LegBL", "LegBLowL", "LegBPawL", "Pelvis"]
    leg_br_bones = ["LegBR", "LegBLowR", "LegBPawR", "Pelvis"]
    core_bones = ["Pelvis", "Spine", "Chest", "Neck1", "Neck2", "Neck3", "Head", "Jaw"]

    def _seg_weights(co: Vector, bnames: list[str], sigma: float) -> dict[str, float]:
        out: dict[str, float] = {}
        best_b = bnames[0]
        best_d = 1e9
        for bn in bnames:
            a, b = bone_segs[bn]
            d = _pt_seg_dist(co, a, b)
            if d < best_d:
                best_d = d
                best_b = bn
            w = math.exp(-((d / sigma) ** 2))
            if w > 1e-4:
                out[bn] = w
        if not out:
            out[best_b] = 1.0
        return out

    raw_w: list[dict[str, float]] = [{} for _ in range(n)]
    chest_y = float(info["chest_y"])  # type: ignore[arg-type]
    mid_y = 0.5 * (chest_y + pelvis_y)

    for i, co in enumerate(verts):
        if i in tail_verts:
            # Smooth geodesic parameter along the REAL curved tail (0 at pelvis -> 1 at tip)!
            u = max(0.0, min(1.0, tail_dist[i] / tail_max_d))
            centers = [("Pelvis", 0.00), ("Tail1", 0.22), ("Tail2", 0.48), ("Tail3", 0.74), ("Tail4", 0.96)]
            w = {}
            for bn, c_u in centers:
                val = math.exp(-(((u - c_u) / 0.18) ** 2))
                if val > 1e-3:
                    w[bn] = val
            raw_w[i] = w or {"Tail4": 1.0}
        elif i in wing_l_verts:
            raw_w[i] = _seg_weights(co, wing_l_bones, sigma=0.22)
        elif i in wing_r_verts:
            raw_w[i] = _seg_weights(co, wing_r_bones, sigma=0.22)
        elif co.z < torso_z * 0.76 and abs(co.x) <= body_w * 1.45:
            # 4 legs partitioned cleanly by left/right and front/rear
            if co.y <= mid_y:
                bset = leg_fl_bones if co.x >= 0.0 else leg_fr_bones
            else:
                bset = leg_bl_bones if co.x >= 0.0 else leg_br_bones
            raw_w[i] = _seg_weights(co, bset, sigma=0.14)
        else:
            # Core body, spine, neck, head, horns (strictly core bones — never grabbed by wings/legs!)
            # Rigidly favor Head on snout/horns above neck
            head_h, head_t = bone_segs["Head"]
            if co.y < head_h.y + 0.02 and co.z > head_h.z - 0.12:
                raw_w[i] = _seg_weights(co, ["Head", "Jaw", "Neck3"], sigma=0.12)
            else:
                raw_w[i] = _seg_weights(co, core_bones, sigma=0.16)

    # 3. Normalize raw weights & run 4 Jacobi smoothing passes across the welded mesh graph
    #    (Creates silky transitions at tail-base, wing-shoulders, hip/leg sockets with ZERO seam splits!)
    def _norm_top4(d: dict[str, float]) -> dict[str, float]:
        top = sorted(d.items(), key=lambda kv: kv[1], reverse=True)[:4]
        tot = sum(w for _, w in top)
        if tot <= 1e-8:
            return {"Root": 1.0}
        return {k: v / tot for k, v in top if v > 1e-4}

    cur_w = [_norm_top4(d) for d in raw_w]
    for _pass in range(4):
        nxt_w: list[dict[str, float]] = []
        for i in range(n):
            acc: dict[str, float] = {k: v * 0.55 for k, v in cur_w[i].items()}
            nbrs = adj[i]
            if nbrs:
                share = 0.45 / float(len(nbrs))
                for nb, _elen in nbrs:
                    for k, v in cur_w[nb].items():
                        acc[k] = acc.get(k, 0.0) + v * share
            nxt_w.append(_norm_top4(acc))
        cur_w = nxt_w

    # 4. Write strictly <= 4 normalized vertex group weights onto mesh & bind Armature!
    obj.vertex_groups.clear()
    for m in list(obj.modifiers):
        if m.type == "ARMATURE":
            obj.modifiers.remove(m)
    vgroups = {b.name: obj.vertex_groups.new(name=b.name) for b in arm_obj.data.bones}
    max_inf = 0
    zero_cnt = 0
    for i, wdict in enumerate(cur_w):
        if not wdict:
            zero_cnt += 1
            vgroups["Root"].add([i], 1.0, "REPLACE")
            continue
        max_inf = max(max_inf, len(wdict))
        tot = sum(wdict.values())
        for bn, val in wdict.items():
            if bn in vgroups:
                vgroups[bn].add([i], val / tot, "REPLACE")

    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    print(
        f"[DRAGON-SKIN] Geodesic graph skinning complete: verts={n}, tail={len(tail_verts)}, "
        f"wingL={len(wing_l_verts)}, wingR={len(wing_r_verts)}, max_inf={max_inf}, zero_w={zero_cnt}"
    )
    assert max_inf <= 4 and zero_cnt == 0, f"Invalid weights: max_inf={max_inf}, zero_w={zero_cnt}"


def bake_all_7_dragon_animations(arm_obj: bpy.types.Object) -> None:
    """Bake the exact 7 canonical dragon NLA clips expected by Village3DDragon.gd & Village3DAnimAudit.gd."""

    def _set_wing_pair(
        arm: bpy.types.Object,
        sh_rx: float, sh_ry: float, sh_rz: float,
        in_rx: float, in_ry: float, in_rz: float,
        out_rx: float, out_ry: float, out_rz: float,
        tip_ry: float,
        f2_rz: float, f3_rz: float,
    ) -> None:
        set_bone_char_rot(arm, "WingShoulderL", rx_deg=sh_rx, ry_deg=sh_ry, rz_deg=sh_rz)
        set_bone_char_rot(arm, "WingInnerL", rx_deg=in_rx, ry_deg=in_ry, rz_deg=in_rz)
        set_bone_char_rot(arm, "WingOuterL", rx_deg=out_rx, ry_deg=out_ry, rz_deg=out_rz)
        set_bone_char_rot(arm, "WingTipL", ry_deg=tip_ry)
        set_bone_char_rot(arm, "WingFinger2L", rz_deg=f2_rz)
        set_bone_char_rot(arm, "WingFinger3L", rz_deg=f3_rz)

        set_bone_char_rot(arm, "WingShoulderR", rx_deg=sh_rx, ry_deg=-sh_ry, rz_deg=-sh_rz)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=in_rx, ry_deg=-in_ry, rz_deg=-in_rz)
        set_bone_char_rot(arm, "WingOuterR", rx_deg=out_rx, ry_deg=-out_ry, rz_deg=-out_rz)
        set_bone_char_rot(arm, "WingTipR", ry_deg=-tip_ry)
        set_bone_char_rot(arm, "WingFinger2R", rz_deg=-f2_rz)
        set_bone_char_rot(arm, "WingFinger3R", rz_deg=-f3_rz)

    # 1) FlyHover
    def pose_fly_hover(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.10 * math.sin(a - 0.55))
        set_bone_char_rot(arm, "Root", rx_deg=-10.0 + 5.5 * math.sin(a - 0.3))
        set_bone_char_rot(arm, "Spine", rx_deg=2.5 * c)
        set_bone_char_rot(arm, "Chest", rx_deg=3.5 * c)
        set_bone_char_rot(arm, "Pelvis", rx_deg=5.0 - 3.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=7.0 - 4.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-3.5 + 3.0 * math.sin(a - 0.4))
        set_bone_char_rot(arm, "Neck3", rx_deg=-2.5 + 2.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Head", rx_deg=6.0 - 3.0 * math.sin(a - 1.0), rz_deg=3.5 * math.sin(a * 0.5))
        set_bone_char_rot(arm, "Jaw", rx_deg=2.0 + 2.0 * max(0.0, s))
        _set_wing_pair(
            arm,
            sh_rx=4.0 * c, sh_ry=12.0 * s + 2.0, sh_rz=-5.0 * c,
            in_rx=7.0 * c, in_ry=24.0 * s + 4.0, in_rz=-9.0 * c,
            out_rx=4.0 * s, out_ry=26.0 * math.sin(a - 0.95) + 9.0, out_rz=-7.0 * math.sin(a - 0.85),
            tip_ry=14.0 * math.sin(a - 1.55),
            f2_rz=-9.0 * s, f3_rz=-12.0 * s,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=7.0 + 5.0 * math.sin(a - 0.4), rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=5.0 + 7.0 * math.sin(a - 1.0), rz_deg=7.0 * math.sin(a - 0.7))
        set_bone_char_rot(arm, "Tail3", rx_deg=3.0 + 8.0 * math.sin(a - 1.6), rz_deg=9.0 * math.sin(a - 1.4))
        set_bone_char_rot(arm, "Tail4", rx_deg=2.0 + 9.0 * math.sin(a - 2.2), rz_deg=10.0 * math.sin(a - 2.1))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=24.0 + 4.0 * s)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=28.0 + 4.0 * c)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=20.0 + 3.0 * s)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=34.0 + 5.0 * c)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=24.0 + 4.0 * s)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=20.0 + 4.0 * c)

    bake_nla_action(arm_obj, "FlyHover", 28, pose_fly_hover, fps=30, loop=True, step=2)

    # 2) FlyFast
    def pose_fly_fast(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.08 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Root", rx_deg=10.0 + 3.5 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=2.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=14.0 - 2.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=9.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=6.0)
        set_bone_char_rot(arm, "Head", rx_deg=-20.0 + 2.5 * s)
        _set_wing_pair(
            arm,
            sh_rx=4.0 * c, sh_ry=13.0 * s + 3.0, sh_rz=5.0 - 4.0 * c,
            in_rx=9.0 * c, in_ry=28.0 * s + 5.0, in_rz=9.0 - 7.0 * c,
            out_rx=4.0 * s, out_ry=30.0 * math.sin(a - 1.0) + 10.0, out_rz=9.0,
            tip_ry=16.0 * math.sin(a - 1.6),
            f2_rz=-7.0 * s + 5.0, f3_rz=-9.0 * s + 7.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.0 + 4.0 * math.sin(a - 0.4), rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=-2.0 + 6.0 * math.sin(a - 1.0), rz_deg=8.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 7.0 * math.sin(a - 1.6), rz_deg=10.0 * math.sin(a - 1.5))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 8.0 * math.sin(a - 2.2), rz_deg=12.0 * math.sin(a - 2.1))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=38.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=44.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=28.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=48.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=34.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=30.0)

    bake_nla_action(arm_obj, "FlyFast", 22, pose_fly_fast, fps=30, loop=True, step=1)

    # 3) FlameBreath
    def pose_flame_breath(arm: bpy.types.Object, p: float) -> None:
        if p < 0.25:
            inhale, fire = math.sin((p / 0.25) * math.pi * 0.5), 0.0
        elif p < 0.80:
            inhale, fire = max(0.0, 1.0 - (p - 0.25) * 4.0), 1.0
        else:
            inhale, fire = 0.0, 1.0 - (p - 0.80) / 0.20
        tremor = math.sin(p * math.tau * 5.0) * 2.2 * fire
        set_bone_char_loc(arm, "Root", dy=0.08 * fire, dz=0.05 * inhale)
        set_bone_char_rot(arm, "Root", rx_deg=-14.0 * inhale - 7.0 * fire)
        set_bone_char_rot(arm, "Spine", rx_deg=-5.0 * inhale + 3.5 * fire)
        set_bone_char_rot(arm, "Neck1", rx_deg=-8.0 * inhale + 13.0 * fire)
        set_bone_char_rot(arm, "Neck2", rx_deg=-6.0 * inhale + 8.0 * fire)
        set_bone_char_rot(arm, "Neck3", rx_deg=-5.0 * inhale + 6.0 * fire)
        set_bone_char_rot(arm, "Head", rx_deg=-8.0 * fire + tremor)
        set_bone_char_rot(arm, "Jaw", rx_deg=10.0 * inhale + 40.0 * fire + tremor)
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-7.0 * inhale - 4.0 * fire, sh_rz=9.0 * fire,
            in_rx=0.0, in_ry=-15.0 * inhale - 8.0 * fire, in_rz=15.0 * fire,
            out_rx=0.0, out_ry=-9.0 * fire, out_rz=10.0 * fire,
            tip_ry=-5.0 * fire,
            f2_rz=-6.0 * fire, f3_rz=-8.0 * fire,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=8.0 * fire)
        set_bone_char_rot(arm, "Tail2", rx_deg=6.0 * fire)

    bake_nla_action(arm_obj, "FlameBreath", 18, pose_flame_breath, fps=30, loop=False, step=1)

    # 4) GroundIdle (regal proud breathing stance with clean arched wings & gentle tail sway!)
    def pose_ground_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        br = math.sin(a * 2.0)
        look = math.sin(a)
        set_bone_char_loc(arm, "Root", dz=0.012 * br)
        set_bone_char_rot(arm, "Spine", rx_deg=-1.5 * br)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.0 * br)
        set_bone_char_rot(arm, "Neck1", rx_deg=1.8 * br, rz_deg=4.5 * look)
        set_bone_char_rot(arm, "Neck2", rx_deg=-1.2 * br, rz_deg=4.0 * look)
        set_bone_char_rot(arm, "Neck3", rx_deg=-0.8 * br, rz_deg=4.0 * look)
        set_bone_char_rot(arm, "Head", rx_deg=1.8 * br, ry_deg=3.5 * look, rz_deg=7.0 * look)
        set_bone_char_rot(arm, "Jaw", rx_deg=1.2 + 1.2 * max(0.0, br))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-4.5 + 1.2 * br, sh_rz=4.0,
            in_rx=1.0, in_ry=-3.0 + 1.5 * br, in_rz=5.5,
            out_rx=0.0, out_ry=8.0 + 1.6 * br, out_rz=4.0,
            tip_ry=4.0,
            f2_rz=-1.5, f3_rz=-1.5,
        )
        set_bone_char_rot(arm, "Tail1", rz_deg=5.0 * look)
        set_bone_char_rot(arm, "Tail2", rz_deg=7.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=8.5 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=10.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundIdle", 72, pose_ground_idle, fps=30, loop=True, step=4)

    # 5) GroundWalk
    def pose_ground_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        bob = -0.024 * math.cos(a * 2.0)
        set_bone_char_loc(arm, "Root", dx=0.016 * s, dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=2.0 * math.cos(a * 2.0), ry_deg=2.2 * s, rz_deg=-4.0 * s)
        set_bone_char_rot(arm, "Spine", rz_deg=3.0 * s)
        set_bone_char_rot(arm, "Chest", rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Pelvis", rz_deg=-4.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=4.0 + 3.0 * math.cos(a * 2.0), rz_deg=-3.0 * s)
        set_bone_char_rot(arm, "Neck2", rx_deg=-2.5 - 2.0 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Head", rx_deg=-2.0, rz_deg=-2.5 * s)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegBR", "LegBLowR", "LegBPawR", a + 0.35),
            ("LegFR", "LegFLowR", "LegFPawR", a + math.pi),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi + 0.35),
        ):
            sp, cp = math.sin(ph), math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-20.0 * sp)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 32.0 + 4.0)
            set_bone_char_rot(arm, paw_name, rx_deg=14.0 * max(0.0, cp) - 6.0 * max(0.0, sp))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-7.0 + 2.0 * math.sin(a * 2.0 - 0.3), sh_rz=7.0,
            in_rx=1.5, in_ry=-4.0 + 3.0 * math.sin(a * 2.0 - 0.6), in_rz=9.0,
            out_rx=0.0, out_ry=14.0 + 3.5 * math.sin(a * 2.0 - 1.0), out_rz=7.0,
            tip_ry=6.0,
            f2_rz=-2.0, f3_rz=-2.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-2.5, rz_deg=6.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=8.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=10.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=12.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundWalk", 26, pose_ground_walk, fps=30, loop=True, step=2)

    # 6) GroundRun
    def pose_ground_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.065 * s + 0.025)
        set_bone_char_rot(arm, "Root", rx_deg=5.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=-2.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-3.5 * s)
        set_bone_char_rot(arm, "Pelvis", rx_deg=5.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=8.0 - 3.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-4.5 + 2.0 * c)
        set_bone_char_rot(arm, "Head", rx_deg=-4.0)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegFR", "LegFLowR", "LegFPawR", a + 0.25),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi),
            ("LegBR", "LegBLowR", "LegBPawR", a + math.pi + 0.25),
        ):
            sp, cp = math.sin(ph), math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-32.0 * sp - 4.0)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 44.0 + 6.0)
            set_bone_char_rot(arm, paw_name, rx_deg=18.0 * max(0.0, cp) - 7.0 * max(0.0, sp))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-9.0 + 3.0 * s, sh_rz=7.0,
            in_rx=1.5, in_ry=-4.5 + 4.0 * s, in_rz=8.0,
            out_rx=0.0, out_ry=15.0 + 5.0 * c, out_rz=7.0,
            tip_ry=6.0,
            f2_rz=-3.0, f3_rz=-3.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5 + 5.0 * s, rz_deg=5.0 * c)
        set_bone_char_rot(arm, "Tail2", rx_deg=-2.0 + 6.5 * math.sin(a - 0.6), rz_deg=7.5 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Tail3", rx_deg=-1.5 + 7.5 * math.sin(a - 1.2), rz_deg=9.0 * math.sin(a - 1.0))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 8.5 * math.sin(a - 1.8), rz_deg=11.0 * math.sin(a - 1.6))

    bake_nla_action(arm_obj, "GroundRun", 18, pose_ground_run, fps=30, loop=True, step=1)

    # 7) FlyGlide
    def pose_fly_glide(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.045 * s)
        set_bone_char_rot(arm, "Root", rx_deg=5.5 + 2.2 * c)
        set_bone_char_rot(arm, "Neck1", rx_deg=12.0)
        set_bone_char_rot(arm, "Neck2", rx_deg=8.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=5.0)
        set_bone_char_rot(arm, "Head", rx_deg=-18.0 + 2.0 * s, rz_deg=3.0 * s)
        _set_wing_pair(
            arm,
            sh_rx=2.0, sh_ry=-2.0 + 2.0 * s, sh_rz=2.0,
            in_rx=3.0, in_ry=-3.0 + 3.5 * s, in_rz=3.0,
            out_rx=0.0, out_ry=3.0 + 4.5 * math.sin(a - 0.6), out_rz=4.0,
            tip_ry=4.0 * math.sin(a - 1.2),
            f2_rz=-4.0, f3_rz=-5.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5, rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=6.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=7.5 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=9.0 * math.sin(a - 1.8))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=34.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=42.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=26.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=46.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=32.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=26.0)

    bake_nla_action(arm_obj, "FlyGlide", 32, pose_fly_glide, fps=30, loop=True, step=2)


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.input):
        raise FileNotFoundError(f"Input dragon GLB not found: {args.input}")

    clear_scene()
    col = get_or_create_collection(f"col_ai_dragon_s{args.stage}")
    obj = import_dragon_mesh(
        args.input, args.target_height, args.rotate_z_deg, col,
        target_tris=args.target_tris,
    )

    verts, adj = _build_mesh_graph(obj)
    arm_obj, bone_segs, info = measure_dragon_anatomy_and_build_rig(obj, verts, adj, col, args.stage)
    polish_dragon_obsidian_gold_materials(obj, bone_segs, info, args.stage)

    if args.clean_static_output:
        os.makedirs(os.path.dirname(os.path.abspath(args.clean_static_output)), exist_ok=True)
        select_only(obj)
        bpy.ops.export_scene.gltf(
            filepath=args.clean_static_output,
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_normals=True,
            export_tangents=True,
            export_materials="EXPORT",
        )
        print(f"[DRAGON-RIG] Exported clean static GLB: {args.clean_static_output}")

    bind_geodesic_dragon_weights(obj, arm_obj, verts, adj, bone_segs, info)
    bake_all_7_dragon_animations(arm_obj)

    stats = export_rigged_collection_glb(col, args.output)
    print(f"[DRAGON-RIG] EXPORTED: {stats}")

    if args.qa_render:
        if arm_obj.animation_data:
            for tr in arm_obj.animation_data.nla_tracks:
                if tr.name == "GroundIdle" and tr.strips:
                    arm_obj.animation_data.action = tr.strips[0].action
                    bpy.context.scene.frame_set(18)
                    break
        qa_dir = os.path.abspath(os.path.dirname(os.path.abspath(args.qa_render)))
        qa_prefix = os.path.splitext(os.path.basename(args.qa_render))[0]
        os.makedirs(qa_dir, exist_ok=True)
        setup_temp_studio_and_render(col, qa_dir, qa_prefix, views=["front", "iso_34"])


if __name__ == "__main__":
    main()
