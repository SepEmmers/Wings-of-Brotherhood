"""Blender 4.5 Armature, Smooth Capsule Skinning, Keyframed NLA Animation & Godot 4 Skinned GLB Export Utilities.

Provides deterministic, zero-bpy.ops-fragility helpers for building true skinned `Skeleton3D` + `AnimationPlayer`
characters and creatures that import cleanly into Godot 4.3 with smooth GPU linear-blend skinning and fluid
multi-clip NLA animations.
"""

from __future__ import annotations

import math
import os
from typing import Callable
import bpy
from mathutils import Euler, Matrix, Vector

from blender_kit_utils import compute_collection_bounds, link_to_collection


def create_armature_object(
    name: str,
    bone_specs: list[dict],
    col: bpy.types.Collection,
) -> bpy.types.Object:
    """Create a Blender Armature from a list of bone dicts:
    `{"name": str, "head": (x,y,z), "tail": (x,y,z), "parent": str|None, "roll": float (opt), "connected": bool (opt)}`.
    """
    arm_data = bpy.data.armatures.new(name + "_Data")
    arm_obj = bpy.data.objects.new(name, arm_data)
    link_to_collection(arm_obj, col)

    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    edit_bones = arm_data.edit_bones
    created: dict[str, bpy.types.EditBone] = {}
    for spec in bone_specs:
        eb = edit_bones.new(spec["name"])
        eb.head = Vector(spec["head"])
        eb.tail = Vector(spec["tail"])
        if (eb.tail - eb.head).length < 1e-4:
            eb.tail = eb.head + Vector((0.0, 0.0, 0.05))
        eb.roll = spec.get("roll", 0.0)
        created[spec["name"]] = eb

    for spec in bone_specs:
        parent_name = spec.get("parent")
        if parent_name and parent_name in created:
            eb = created[spec["name"]]
            eb.parent = created[parent_name]
            eb.use_connect = bool(spec.get("connected", False))

    bpy.ops.object.mode_set(mode="OBJECT")

    # Set clean XYZ Euler rotation mode on all pose bones for predictable animation curves
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


def set_bone_char_rot(
    arm_obj: bpy.types.Object,
    bone_name: str,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    rz_deg: float = 0.0,
) -> None:
    """Apply an intuitive character-space rotation (deg) to a pose bone (Armature space: +X Left, -Y Forward, +Z Up)."""
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    r_rest = pb.bone.matrix_local.to_3x3()
    r_char = Euler((math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ").to_matrix()
    r_local = r_rest.inverted() @ r_char @ r_rest
    pb.rotation_mode = "XYZ"
    pb.rotation_euler = r_local.to_euler("XYZ")


def set_bone_char_loc(
    arm_obj: bpy.types.Object,
    bone_name: str,
    dx: float = 0.0,
    dy: float = 0.0,
    dz: float = 0.0,
) -> None:
    """Apply an intuitive character-space translation (m) to a root pose bone (Armature space: +X Left, -Y Forward, +Z Up)."""
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    r_rest = pb.bone.matrix_local.to_3x3()
    pb.location = r_rest.inverted() @ Vector((dx, dy, dz))


def set_arm_pose_anatomical(
    arm_obj: bpy.types.Object,
    tag: str,
    pitch_deg: float = 0.0,
    abduct_deg: float = 7.0,
    twist_deg: float = 0.0,
    elbow_bend_deg: float = 14.0,
    forearm_roll_deg: float = 0.0,
    forearm_in_deg: float = 4.0,
    hand_pitch_deg: float = 0.0,
) -> None:
    """Pose Left/Right arm in true anatomical order so sagittal swing never splays or twists backward!

    Measures the exact rest A-pose angle of `UpperArm{tag}`, adducts down to `abduct_deg` FIRST,
    applies subtle humeral internal twist (`+twist_deg` turns elbow back / forearm inward toward chest),
    and THEN applies sagittal pitch (`-pitch_deg` swings FORWARD, `+pitch_deg` swings BACKWARD).
    `elbow_bend_deg >= 0` bends the forearm cleanly forward along the true anatomical elbow hinge.
    """
    sx = 1.0 if tag == "L" else -1.0
    pb_up = arm_obj.pose.bones.get(f"UpperArm{tag}")
    pb_fo = arm_obj.pose.bones.get(f"Forearm{tag}")
    pb_ha = arm_obj.pose.bones.get(f"Hand{tag}")
    if pb_up is None:
        return

    # Measure exact A-pose outward splay angle from vertical (-Z) in armature space.
    v_up = pb_up.bone.tail_local - pb_up.bone.head_local
    rest_out_deg = math.degrees(math.atan2(max(0.0, sx * v_up.x), max(1e-4, -v_up.z)))
    adduct_deg = rest_out_deg - abduct_deg

    # Character-space composition: R_y(adduct) FIRST, then R_z(internal twist), then R_x(sagittal swing)!
    r_adduct = Euler((0.0, math.radians(sx * adduct_deg), 0.0), "XYZ").to_matrix()
    r_twist = Euler((0.0, 0.0, math.radians(-sx * twist_deg)), "XYZ").to_matrix()
    r_pitch = Euler((math.radians(pitch_deg), 0.0, 0.0), "XYZ").to_matrix()
    r_upper_char = r_pitch @ r_twist @ r_adduct

    r_rest_up = pb_up.bone.matrix_local.to_3x3()
    pb_up.rotation_mode = "XYZ"
    pb_up.rotation_euler = (r_rest_up.inverted() @ r_upper_char @ r_rest_up).to_euler("XYZ")

    if pb_fo is not None:
        # Conjugate elbow flexion by r_adduct so bend happens in the post-adduction sagittal plane!
        bend = max(0.0, elbow_bend_deg)
        r_fo_post = (
            Euler((0.0, 0.0, math.radians(-sx * forearm_in_deg)), "XYZ").to_matrix()
            @ Euler((math.radians(-bend), 0.0, 0.0), "XYZ").to_matrix()
            @ Euler((0.0, math.radians(sx * forearm_roll_deg), 0.0), "XYZ").to_matrix()
        )
        r_fo_char = r_adduct.inverted() @ r_fo_post @ r_adduct
        r_rest_fo = pb_fo.bone.matrix_local.to_3x3()
        pb_fo.rotation_mode = "XYZ"
        pb_fo.rotation_euler = (r_rest_fo.inverted() @ r_fo_char @ r_rest_fo).to_euler("XYZ")

    if pb_ha is not None and abs(hand_pitch_deg) > 1e-3:
        r_ha_post = Euler((math.radians(hand_pitch_deg), 0.0, 0.0), "XYZ").to_matrix()
        r_ha_char = r_adduct.inverted() @ r_ha_post @ r_adduct
        r_rest_ha = pb_ha.bone.matrix_local.to_3x3()
        pb_ha.rotation_mode = "XYZ"
        pb_ha.rotation_euler = (r_rest_ha.inverted() @ r_ha_char @ r_rest_ha).to_euler("XYZ")


def _point_to_segment_dist_t(p: Vector, a: Vector, b: Vector) -> tuple[float, float]:
    ab = b - a
    len_sq = ab.length_squared
    if len_sq < 1e-8:
        return (p - a).length, 0.0
    t = max(0.0, min(1.0, (p - a).dot(ab) / len_sq))
    proj = a + ab * t
    return (p - proj).length, t


def assign_smooth_bone_weights(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    bone_capsules: list[dict],
    max_influences: int = 4,
    rigid_material_map: dict[int, str] | None = None,
    custom_vertex_rule: Callable[[Vector, int], dict[str, float] | None] | None = None,
) -> None:
    """Assign smooth, overlap-blended skinning weights onto `mesh_obj` and bind to `arm_obj`.

    Each entry in `bone_capsules`:
      `{"bone": str, "a": (x,y,z), "b": (x,y,z), "radius": float, "falloff": float, "weight_mul": float (opt),
        "side": "L"|"R"|None (opt), "z_min": float (opt), "z_max": float (opt)}`
    `rigid_material_map`: optional `{material_index: bone_name}` forcing crisp hard-surface parts (weapons, helmet,
      eyes, gold ornaments) to move 100% rigidly with a single bone with zero rubbery stretching!
    `custom_vertex_rule`: optional `(co: Vector, mat_idx: int) -> {bone: weight} | None` override.
    """
    mesh = mesh_obj.data
    mesh_obj.vertex_groups.clear()

    # Build vertex -> dominant material index lookup so rigid gear never stretches
    vert_mat: dict[int, int] = {}
    for poly in mesh.polygons:
        mi = poly.material_index
        for vi in poly.vertices:
            if vi not in vert_mat:
                vert_mat[vi] = mi

    vgroups: dict[str, bpy.types.VertexGroup] = {}
    for b in arm_obj.data.bones:
        vgroups[b.name] = mesh_obj.vertex_groups.new(name=b.name)

    parsed_caps = []
    for c in bone_capsules:
        parsed_caps.append(
            {
                "bone": c["bone"],
                "a": Vector(c["a"]),
                "b": Vector(c["b"]),
                "radius": float(c.get("radius", 0.14)),
                "falloff": max(0.02, float(c.get("falloff", 0.12))),
                "weight_mul": float(c.get("weight_mul", 1.0)),
                "side": c.get("side", None),
                "z_min": c.get("z_min", -1e9),
                "z_max": c.get("z_max", 1e9),
            }
        )

    for v in mesh.vertices:
        co = v.co
        mi = vert_mat.get(v.index, 0)

        # 1. Custom rule override (e.g. strict left/right leg split or wing finger rigid mapping)
        override = custom_vertex_rule(co, mi) if custom_vertex_rule is not None else None
        if override:
            tot = sum(override.values())
            if tot > 1e-6:
                for bname, w in override.items():
                    if bname in vgroups and w > 1e-4:
                        vgroups[bname].add([v.index], w / tot, "REPLACE")
                continue

        # 2. Rigid material override (e.g. halberd -> HandR, kettle helm -> Head)
        if rigid_material_map and mi in rigid_material_map:
            bname = rigid_material_map[mi]
            if bname in vgroups:
                vgroups[bname].add([v.index], 1.0, "REPLACE")
                continue

        # 3. Smooth Gaussian-like capsule field weights across bones
        scores: dict[str, float] = {}
        nearest_bone = parsed_caps[0]["bone"]
        nearest_d = 1e9

        for cap in parsed_caps:
            # Prevent left limb vertices from bleeding onto right limb bones!
            side = cap["side"]
            if side == "L" and co.x < -0.004:
                continue
            if side == "R" and co.x > 0.004:
                continue
            if co.z < cap["z_min"] or co.z > cap["z_max"]:
                continue

            d, _ = _point_to_segment_dist_t(co, cap["a"], cap["b"])
            if d < nearest_d:
                nearest_d = d
                nearest_bone = cap["bone"]
            excess = max(0.0, d - cap["radius"])
            sig = cap["falloff"]
            w = math.exp(-((excess / sig) ** 2) * 1.8) * cap["weight_mul"]
            if w > 0.005:
                bname = cap["bone"]
                scores[bname] = max(scores.get(bname, 0.0), w)

        if not scores:
            scores[nearest_bone] = 1.0

        # Keep top N influences & normalize to 1.0
        top = sorted(scores.items(), key=lambda kv: kv[1], reverse=True)[:max_influences]
        tot = sum(w for _, w in top)
        if tot <= 1e-6:
            vgroups[nearest_bone].add([v.index], 1.0, "REPLACE")
        else:
            for bname, w in top:
                if bname in vgroups:
                    vgroups[bname].add([v.index], w / tot, "REPLACE")

    # Parent mesh to Armature & attach ARMATURE modifier cleanly
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True


def bake_nla_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_end: int,
    pose_callback: Callable[[bpy.types.Object, float], None],
    fps: int = 30,
    loop: bool = True,
    step: int = 2,
) -> bpy.types.Action:
    """Create a named Blender Action by sampling `pose_callback(arm_obj, phase_0_to_1)` and push it onto an NLA track.

    When exported with `export_animation_mode='NLA_TRACKS'`, every NLA strip becomes a cleanly named
    Godot `AnimationPlayer` clip (e.g. `"Idle"`, `"Walk"`, `"Run"`, `"FlyHover"`, `"FlameBreath"`).
    """
    scene = bpy.context.scene
    scene.render.fps = fps
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    action = bpy.data.actions.new(name=action_name)
    action.use_fake_user = True
    arm_obj.animation_data.action = action

    # Reset all pose bones to rest first
    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    frames = list(range(0, frame_end + 1, max(1, step)))
    if frames[-1] != frame_end:
        frames.append(frame_end)

    for fr in frames:
        phase = float(fr) / float(max(1, frame_end))
        if loop and fr == frame_end:
            phase = 0.0  # Exact frame-0 == frame-end match for seamless looping!
        # Reset pose before callback fills this frame
        for pb in arm_obj.pose.bones:
            pb.location = Vector((0.0, 0.0, 0.0))
            pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
            pb.scale = Vector((1.0, 1.0, 1.0))
        pose_callback(arm_obj, phase)
        for pb in arm_obj.pose.bones:
            pb.keyframe_insert(data_path="rotation_euler", frame=fr)
            if pb.location.length_squared > 1e-8 or pb.parent is None:
                pb.keyframe_insert(data_path="location", frame=fr)

    # Smooth bezier interpolation across all curves
    if hasattr(action, "fcurves"):
        for fc in action.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"

    # Push onto a dedicated NLA track named identically to the action!
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, 0, action)
    strip.action_frame_start = 0
    strip.action_frame_end = frame_end
    strip.frame_start = 0
    strip.frame_end = frame_end

    # Detach active action & reset to clean rest pose before next action or render
    arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    return action


def export_rigged_collection_glb(col: bpy.types.Collection, filepath: str) -> dict[str, object]:
    """Export a skinned Armature + Mesh collection with all NLA animation clips cleanly to Godot 4 GLB.

    CRITICAL: `export_apply=False` is mandatory so the ARMATURE modifier and Skeleton3D skinning remain intact!
    """
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")

    tri_count = 0
    mats: set[str] = set()
    anim_names: list[str] = []
    bone_count = 0

    for obj in col.objects:
        obj.select_set(True)
        if obj.type == "ARMATURE":
            bone_count = len(obj.data.bones)
            if obj.animation_data:
                anim_names = [t.name for t in obj.animation_data.nla_tracks]
        elif obj.type == "MESH" and not obj.name.endswith("-colonly"):
            tri_count += sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
            for m in obj.data.materials:
                if m:
                    mats.add(m.name)

    mins, maxs = compute_collection_bounds(col)
    dims = maxs - mins

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_vertex_color="MATERIAL",
        export_all_vertex_colors=True,
        export_skins=True,
        export_all_influences=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_frame_range=False,
        export_frame_step=1,
        export_cameras=False,
        export_lights=False,
        export_draco_mesh_compression_enable=False,
    )

    return {
        "file": os.path.basename(filepath),
        "tris": tri_count,
        "materials": len(mats),
        "bones": bone_count,
        "anims": anim_names,
        "dims": (round(dims.x, 2), round(dims.y, 2), round(dims.z, 2)),
    }
