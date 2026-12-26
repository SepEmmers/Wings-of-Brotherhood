#!/usr/bin/env python3
"""
Studio-Grade Headless Blender 37-Bone Dragon Auto-Rigger & 7-Clip NLA Animation Exporter
for Wings of the Brotherhood (Godot 4.3).

Takes a sculpted, cleaned, UltraTex-textured (or raw AI) dragon .glb (standing on all 4 paws
at Z=0, facing -Y in Blender / +Z in glTF, wings spread wide symmetrically), dynamically fits
the canonical 37-bone `DragonRig` to the stage's exact proportions (Hatchling, Fledgling,
Young Drake, or Sovereign), binds clean Bone-Heat weights, bakes ALL 7 canonical NLA clips
(`FlyHover`, `FlyFast`, `FlameBreath`, `GroundIdle`, `GroundWalk`, `GroundRun`, `FlyGlide`),
and exports a game-ready rigged Godot 4.3 .glb.
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLENDER_TOOLS_DIR = os.path.join(REPO_ROOT, "tools", "blender")
if BLENDER_TOOLS_DIR not in sys.path:
    sys.path.insert(0, BLENDER_TOOLS_DIR)

from blender_kit_utils import clear_scene, get_or_create_collection, link_to_collection, setup_temp_studio_and_render
from blender_rig_utils import (
    assign_smooth_bone_weights,
    bake_nla_action,
    create_armature_object,
    export_rigged_collection_glb,
    set_bone_char_loc,
    set_bone_char_rot,
)


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Auto-rig & animate an AI sculpted dragon GLB with canonical 37-bone DragonRig.")
    p.add_argument("--input", required=True, help="Input textured dragon .glb path")
    p.add_argument("--output", required=True, help="Output rigged Godot .glb path")
    p.add_argument("--clean-static-output", default="", help="Optional clean static .glb export path")
    p.add_argument("--stage", type=int, choices=[1, 2, 3, 4], default=2)
    p.add_argument("--target-height", type=float, default=1.60, help="Canonical rest height in meters (Godot applies STAGE_SCALES)")
    p.add_argument("--target-tris", type=int, default=22000, help="Optional clean Collapse Decimate triangle budget (0 = keep original)")
    p.add_argument("--rotate-z-deg", type=float, default=0.0, help="Z rotation (deg) so snout faces -Y")
    p.add_argument("--qa-render", default="", help="Optional QA preview path prefix")
    return p.parse_args(argv)


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (
        Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners))),
        Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners))),
    )


def import_dragon_mesh(
    filepath: str,
    target_height: float,
    rotate_z_deg: float,
    col: bpy.types.Collection,
    target_tris: int = 22000,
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

    # Link into our target collection cleanly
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

    # Weld glTF UV-seam split vertices in Edit Mode (preserves UVs!) so Bone Heat Weighting succeeds cleanly
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    obj.data.calc_loop_triangles()
    cur_tris = len(obj.data.loop_triangles)
    if target_tris > 0 and cur_tris > target_tris:
        ratio = max(0.05, min(1.0, float(target_tris) / float(cur_tris)))
        dec = obj.modifiers.new(name="DragonDecimate", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)
        print(f"[DRAGON-RIG] Clean UV-preserving decimate: {cur_tris} -> {len(obj.data.polygons)} tris")

    obj.data.validate(verbose=False)
    for p in obj.data.polygons:
        p.use_smooth = True

    # Polish material parameters for warm stylized Forward+ response (never wet plastic!)
    for mat in obj.data.materials:
        if mat is None or not mat.use_nodes:
            continue
        mat.use_backface_culling = False
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is not None:
            spec = bsdf.inputs.get("Specular IOR Level")
            if spec is not None and not spec.is_linked:
                spec.default_value = 0.35
            if not bsdf.inputs["Roughness"].is_linked:
                bsdf.inputs["Roughness"].default_value = max(0.38, bsdf.inputs["Roughness"].default_value)
    return obj


def _avg_pt(pts: list[Vector], fallback: Vector) -> Vector:
    if not pts:
        return fallback
    s = Vector((0.0, 0.0, 0.0))
    for p in pts:
        s += p
    return s / float(len(pts))


def measure_dragon_anatomy_and_build_rig(
    obj: bpy.types.Object,
    col: bpy.types.Collection,
    stage: int,
) -> tuple[bpy.types.Object, list[dict], dict[str, float]]:
    """Measure the sculpted dragon's exact head, spine, tail, wing & leg landmarks and build the 37-bone DragonRig."""
    verts = [v.co.copy() for v in obj.data.vertices]
    mn, mx = world_bbox(obj)
    H = max(0.5, mx.z - mn.z)
    y_min, y_max = mn.y, mx.y
    L = max(0.6, y_max - y_min)
    x_wing = max(abs(mn.x), abs(mx.x))

    # Core torso vertices (within central body corridor |x| < 0.24 * x_wing)
    body_w_lim = max(0.18, min(0.32, x_wing * 0.16))
    core = [v for v in verts if abs(v.x) <= body_w_lim]
    if not core:
        core = verts

    # Snout (frontmost core vertices near y_min) & Head center
    front_core = [v for v in core if v.y < y_min + L * 0.28 and v.z > H * 0.32]
    snout_v = min(front_core, key=lambda v: v.y) if front_core else Vector((0.0, y_min, H * 0.68))
    head_band = [v for v in front_core if v.y < snout_v.y + L * 0.18]
    head_c = _avg_pt(head_band, Vector((0.0, snout_v.y + L * 0.10, snout_v.z)))
    head_base = Vector((0.0, head_c.y + L * 0.06, max(H * 0.45, head_c.z)))
    head_tip = Vector((0.0, snout_v.y, max(H * 0.40, snout_v.z)))

    # Torso chest/spine/pelvis along central body
    mid_core = [v for v in core if y_min + L * 0.22 <= v.y <= y_min + L * 0.72 and v.z > H * 0.22]
    torso_z = (_avg_pt(mid_core, Vector((0.0, 0.0, H * 0.45))).z)
    torso_z = max(H * 0.34, min(H * 0.56, torso_z))

    chest_y = y_min + L * 0.30
    spine_y = y_min + L * 0.44
    pelvis_y = y_min + L * 0.58

    root_p = Vector((0.0, spine_y, torso_z))
    chest_p = Vector((0.0, chest_y, torso_z + H * 0.03))
    pelvis_p = Vector((0.0, pelvis_y, torso_z - H * 0.02))
    neck_start = Vector((0.0, chest_y - L * 0.06, torso_z + H * 0.06))
    neck1_t = neck_start.lerp(head_base, 0.35)
    neck2_t = neck_start.lerp(head_base, 0.70)

    # Tail chain extending back toward y_max (sample actual tail height at each station!)
    tail_pts = []
    for k, frac in enumerate((0.66, 0.76, 0.88, 1.00)):
        ty = y_min + L * frac
        band = [v for v in verts if abs(v.y - ty) < L * 0.08 and abs(v.x) < x_wing * 0.35]
        tz = _avg_pt(band, Vector((0.0, ty, torso_z))).z
        tail_pts.append(Vector((0.0, ty, max(H * 0.12, tz))))

    # Measure left wing (+X) envelope for exact shoulder -> elbow/inner -> wrist/outer -> wingtip + 2 fingers!
    wing_l = [v for v in verts if v.x > body_w_lim * 0.85 and v.z > H * 0.22]
    if wing_l:
        wtip_v = max(wing_l, key=lambda v: v.x)
        wx_max = wtip_v.x
        w_sh = Vector((body_w_lim * 0.65, chest_y + L * 0.04, torso_z + H * 0.09))
        # Wrist / knuckle is typically around 42-50% of wingspan, highest leading edge
        wrist_band = [v for v in wing_l if 0.36 * wx_max <= v.x <= 0.54 * wx_max]
        w_wrist = max(wrist_band, key=lambda v: v.z) if wrist_band else Vector((wx_max * 0.45, chest_y, H * 0.78))
        # Inner elbow around 22% wingspan
        in_band = [v for v in wing_l if 0.18 * wx_max <= v.x <= 0.30 * wx_max]
        w_inner = _avg_pt(in_band, w_sh.lerp(w_wrist, 0.45))
        # Outer leading spar around 74% wingspan
        out_band = [v for v in wing_l if 0.68 * wx_max <= v.x <= 0.80 * wx_max]
        w_outer = max(out_band, key=lambda v: v.z) if out_band else w_wrist.lerp(wtip_v, 0.58)
        # WingFinger2 & WingFinger3 trailing lower edge tips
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

    # Measure front & rear leg X offsets from ground-contact paw vertices (z < 0.16 * H)
    paws_l = [v for v in verts if v.x > 0.02 and v.z < H * 0.16]
    paws_fl = [v for v in paws_l if v.y <= spine_y]
    paws_bl = [v for v in paws_l if v.y > spine_y]
    paw_f = _avg_pt(paws_fl, Vector((body_w_lim * 0.72, chest_y - L * 0.04, 0.03)))
    paw_b = _avg_pt(paws_bl, Vector((body_w_lim * 0.78, pelvis_y + L * 0.04, 0.03)))
    leg_fx = max(0.08, min(body_w_lim * 1.15, paw_f.x))
    leg_bx = max(0.08, min(body_w_lim * 1.25, paw_b.x))

    # Build exact 37 canonical DragonRig bones!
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

    # Safety: ensure zero degenerate zero-length bones
    for b in bones:
        hv = Vector(b["head"])
        tv = Vector(b["tail"])
        if (tv - hv).length < 0.02:
            b["tail"] = tuple(hv + Vector((0.0, -0.05, 0.03)))

    arm_obj = create_armature_object("DragonRig", bones, col)

    # Fallback capsules built directly from bone segments
    capsules: list[dict] = []
    for b in bones:
        if b["name"] == "Root":
            continue
        side = "L" if b["name"].endswith("L") else ("R" if b["name"].endswith("R") else None)
        rad = 0.24 if "Wing" in b["name"] else (0.16 if b["name"] in ("Chest", "Spine", "Pelvis", "Head") else 0.11)
        cap = {
            "bone": b["name"],
            "a": b["head"],
            "b": b["tail"],
            "radius": rad,
            "falloff": rad * 0.85,
            "weight_mul": 1.35 if "Wing" in b["name"] else 1.20,
        }
        if side:
            cap["side"] = side
        capsules.append(cap)

    info = {
        "H": H,
        "L": L,
        "wx_max": wx_max,
        "head_base_z": head_base.z,
        "head_base_y": head_base.y,
        "body_w_lim": body_w_lim,
    }
    print(f"[DRAGON-RIG] Stage {stage} fit: H={H:.2f}m, L={L:.2f}m, wingspan={wx_max*2:.2f}m, torso_z={torso_z:.2f}m")
    return arm_obj, capsules, info


def bind_dragon_weights(
    obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    info: dict[str, float],
) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    heat_ok = False
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        w_cnt = sum(1 for v in obj.data.vertices if len(v.groups) > 0)
        frac = float(w_cnt) / max(1, len(obj.data.vertices))
        print(f"[DRAGON-RIG] Manifold ARMATURE_AUTO: {w_cnt}/{len(obj.data.vertices)} ({frac*100:.1f}%)")
        heat_ok = frac >= 0.88
    except Exception as exc:
        print(f"[DRAGON-RIG] ARMATURE_AUTO fallback ({exc})")

    if not heat_ok:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        obj.vertex_groups.clear()
        for m in list(obj.modifiers):
            if m.type == "ARMATURE":
                obj.modifiers.remove(m)
        assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4)
        print("[DRAGON-RIG] Applied smooth capsule skinning.")

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.42, repeat=3, expand=0.0)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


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
        set_bone_char_rot(arm, "Tail1", rx_deg=9.0 + 7.0 * math.sin(a - 0.4), rz_deg=6.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=6.0 + 9.0 * math.sin(a - 1.0), rz_deg=9.0 * math.sin(a - 0.7))
        set_bone_char_rot(arm, "Tail3", rx_deg=4.0 + 10.0 * math.sin(a - 1.6), rz_deg=11.0 * math.sin(a - 1.4))
        set_bone_char_rot(arm, "Tail4", rx_deg=3.0 + 11.0 * math.sin(a - 2.2), rz_deg=14.0 * math.sin(a - 2.1))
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
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0 + 5.0 * math.sin(a - 0.4), rz_deg=7.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=-3.0 + 7.0 * math.sin(a - 1.0), rz_deg=10.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 9.0 * math.sin(a - 1.6), rz_deg=12.0 * math.sin(a - 1.5))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 10.0 * math.sin(a - 2.2), rz_deg=15.0 * math.sin(a - 2.1))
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
        set_bone_char_rot(arm, "Tail1", rx_deg=10.0 * fire)
        set_bone_char_rot(arm, "Tail2", rx_deg=8.0 * fire)

    bake_nla_action(arm_obj, "FlameBreath", 18, pose_flame_breath, fps=30, loop=False, step=1)

    # 4) GroundIdle (regal proud breathing stance with subtly mantled wings!)
    def pose_ground_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        br = math.sin(a * 2.0)
        look = math.sin(a)
        set_bone_char_loc(arm, "Root", dz=0.012 * br)
        set_bone_char_rot(arm, "Spine", rx_deg=-1.5 * br)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.0 * br)
        set_bone_char_rot(arm, "Neck1", rx_deg=2.0 * br, rz_deg=5.0 * look)
        set_bone_char_rot(arm, "Neck2", rx_deg=-1.5 * br, rz_deg=4.5 * look)
        set_bone_char_rot(arm, "Neck3", rx_deg=-1.0 * br, rz_deg=4.5 * look)
        set_bone_char_rot(arm, "Head", rx_deg=2.0 * br, ry_deg=4.0 * look, rz_deg=8.0 * look)
        set_bone_char_rot(arm, "Jaw", rx_deg=1.5 + 1.5 * max(0.0, br))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-10.0 + 1.2 * br, sh_rz=10.0,
            in_rx=2.0, in_ry=-6.0 + 1.5 * br, in_rz=14.0,
            out_rx=0.0, out_ry=24.0 + 2.0 * br, out_rz=10.0,
            tip_ry=10.0,
            f2_rz=-4.0, f3_rz=-4.0,
        )
        set_bone_char_rot(arm, "Tail1", rz_deg=8.0 * look)
        set_bone_char_rot(arm, "Tail2", rz_deg=11.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=13.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=16.0 * math.sin(a - 1.8))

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
            set_bone_char_rot(arm, leg_name, rx_deg=-22.0 * sp)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 36.0 + 5.0)
            set_bone_char_rot(arm, paw_name, rx_deg=15.0 * max(0.0, cp) - 7.0 * max(0.0, sp))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-9.0 + 2.0 * math.sin(a * 2.0 - 0.3), sh_rz=9.0,
            in_rx=2.0, in_ry=-5.0 + 3.5 * math.sin(a * 2.0 - 0.6), in_rz=12.0,
            out_rx=0.0, out_ry=22.0 + 4.0 * math.sin(a * 2.0 - 1.0), out_rz=9.0,
            tip_ry=9.0,
            f2_rz=-3.0, f3_rz=-3.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5, rz_deg=9.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=12.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=14.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=17.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundWalk", 26, pose_ground_walk, fps=30, loop=True, step=2)

    # 6) GroundRun
    def pose_ground_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.070 * s + 0.030)
        set_bone_char_rot(arm, "Root", rx_deg=5.5 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=-3.0 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-4.0 * s)
        set_bone_char_rot(arm, "Pelvis", rx_deg=6.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=9.0 - 4.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-5.0 + 2.5 * c)
        set_bone_char_rot(arm, "Head", rx_deg=-4.5)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegFR", "LegFLowR", "LegFPawR", a + 0.25),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi),
            ("LegBR", "LegBLowR", "LegBPawR", a + math.pi + 0.25),
        ):
            sp, cp = math.sin(ph), math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-36.0 * sp - 5.0)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 50.0 + 8.0)
            set_bone_char_rot(arm, paw_name, rx_deg=20.0 * max(0.0, cp) - 8.0 * max(0.0, sp))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-11.0 + 3.0 * s, sh_rz=8.0,
            in_rx=2.0, in_ry=-5.0 + 5.0 * s, in_rz=10.0,
            out_rx=0.0, out_ry=20.0 + 6.0 * c, out_rz=8.0,
            tip_ry=8.0,
            f2_rz=-4.0, f3_rz=-4.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0 + 6.0 * s, rz_deg=6.0 * c)
        set_bone_char_rot(arm, "Tail2", rx_deg=-2.5 + 8.0 * math.sin(a - 0.6), rz_deg=9.0 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 9.0 * math.sin(a - 1.2), rz_deg=11.0 * math.sin(a - 1.0))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 10.0 * math.sin(a - 1.8), rz_deg=14.0 * math.sin(a - 1.6))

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
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5, rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=7.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=9.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=11.0 * math.sin(a - 1.8))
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
    obj = import_dragon_mesh(args.input, args.target_height, args.rotate_z_deg, col, target_tris=args.target_tris)

    if args.clean_static_output:
        os.makedirs(os.path.dirname(os.path.abspath(args.clean_static_output)), exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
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

    arm_obj, capsules, info = measure_dragon_anatomy_and_build_rig(obj, col, args.stage)
    bind_dragon_weights(obj, arm_obj, capsules, info)
    bake_all_7_dragon_animations(arm_obj)

    stats = export_rigged_collection_glb(col, args.output)
    print(f"[DRAGON-RIG] EXPORTED: {stats}")

    if args.qa_render:
        qa_dir = os.path.dirname(os.path.abspath(args.qa_render))
        qa_prefix = os.path.splitext(os.path.basename(args.qa_render))[0]
        os.makedirs(qa_dir, exist_ok=True)
        setup_temp_studio_and_render(col, qa_dir, qa_prefix, views=["front", "iso_34"])


if __name__ == "__main__":
    main()
