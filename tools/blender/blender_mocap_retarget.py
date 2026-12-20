"""Twist-Safe Swing-Twist 3D Motion Retargeter for Wings-of-Brotherhood Blender 4.5 Characters.

Retargets canonical `.motion.json` trajectories (produced by AnimFoundry from either studio optical
BVH mocap or RTX 3070 Ti MotionBERT video extraction) onto WotB's 20-bone A-pose humanoid Armature
(`char_boy_3d`, `char_villager_3d`, `char_watchman_3d`) with:
  - Closed-form top-down matrix algebra (zero per-bone `view_layer.update()` overhead!)
  - Minimal-arc Swing + Anatomically Clamped Axial Twist (zero 180-deg candy-wrapper mesh collapse!)
  - Continuous Euler angle unwrapping (`to_euler("XYZ", prev_euler)`) for jitter-free Bezier curves
  - Automatic secondary `CoatTail` pendulum drag from pelvis/thigh momentum
  - Character-specific upper-body masks (Watchman halberd/lantern carry, CarryWalk crate carry, Villager skirt stride scale)
"""

from __future__ import annotations

import json
import math
import os
from typing import Callable, Optional
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector


# Top-down hierarchy order matching `_build_humanoid_armature_and_capsules`
BONE_ORDER: list[str] = [
    "Hips", "Spine", "Chest", "Neck", "Head",
    "ShoulderL", "UpperArmL", "ForearmL", "HandL",
    "ShoulderR", "UpperArmR", "ForearmR", "HandR",
    "ThighL", "ShinL", "FootL",
    "ThighR", "ShinR", "FootR",
    "CoatTail",
]

# Maps each WotB bone to its canonical (head_joint, tail_joint) in `.motion.json`
BONE_JOINT_PAIRS: dict[str, tuple[str, str]] = {
    "Hips": ("Hips", "Spine"),
    "Spine": ("Spine", "Chest"),
    "Chest": ("Chest", "Neck"),
    "Neck": ("Neck", "Head"),
    "Head": ("Neck", "Head"),
    "ShoulderL": ("Chest", "ShoulderL"),
    "UpperArmL": ("ShoulderL", "ElbowL"),
    "ForearmL": ("ElbowL", "WristL"),
    "HandL": ("WristL", "HandTipL"),
    "ShoulderR": ("Chest", "ShoulderR"),
    "UpperArmR": ("ShoulderR", "ElbowR"),
    "ForearmR": ("ElbowR", "WristR"),
    "HandR": ("WristR", "HandTipR"),
    "ThighL": ("HipL", "KneeL"),
    "ShinL": ("KneeL", "AnkleL"),
    "FootL": ("AnkleL", "ToeL"),
    "ThighR": ("HipR", "KneeR"),
    "ShinR": ("KneeR", "AnkleR"),
    "FootR": ("AnkleR", "ToeR"),
}


def _safe_norm(v: Vector, fallback: Vector) -> Vector:
    if v.length_squared < 1e-10:
        return fallback.copy()
    return v.normalized()


def _signed_angle_around_axis(v_from: Vector, v_to: Vector, axis: Vector) -> float:
    """Signed angle (radians) rotating `v_from` toward `v_to` around unit `axis`."""
    a = _safe_norm(v_from - axis * v_from.dot(axis), Vector((1.0, 0.0, 0.0)))
    b = _safe_norm(v_to - axis * v_to.dot(axis), a)
    dot = max(-1.0, min(1.0, a.dot(b)))
    cross = a.cross(b)
    return math.atan2(cross.dot(axis), dot)


def _compute_target_bone_matrix(
    bname: str,
    m_rest: Matrix,
    d_rest: Vector,
    pts: dict[str, Vector],
    stride_scale: float = 1.0,
) -> Matrix:
    """Compute desired armature-space 3x3 basis `M_arm` for bone `bname` via Swing + Clamped Twist."""
    j_a, j_b = BONE_JOINT_PAIRS[bname]
    pa = pts[j_a]
    pb = pts[j_b]
    diff = pb - pa

    # Optional stride dampening on legs (keeps villager boots cleanly tucked under long skirt)
    if stride_scale != 1.0 and bname in ("ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR"):
        diff = Vector((diff.x, diff.y * stride_scale, diff.z))

    d_tgt = _safe_norm(diff, d_rest)

    # Blend Shoulder clavicle subtly (35%) so shoulder pads/sleeves don't pinch on big swings
    if bname in ("ShoulderL", "ShoulderR"):
        d_tgt = _safe_norm(d_rest.lerp(d_tgt, 0.35), d_rest)
    elif bname == "Neck":
        # Dampen Neck tilt (35%) & keep upright so Neck+Head never double-pitch into the chest!
        d_tgt = _safe_norm(d_rest.lerp(d_tgt, 0.35), d_rest)
    elif bname == "Head":
        # Keep Head level and upright (blend 25% of mocap tilt) so hair/skull stays natural and crisp
        d_tgt = _safe_norm(d_rest.lerp(d_tgt, 0.25), d_rest)
    elif bname in ("FootL", "FootR"):
        # Enforce strict physiological human ankle ROM relative to the Shin (prevents broken/weird ankles on ANY clip!)
        side = "L" if bname.endswith("L") else "R"
        shin_d = _safe_norm(pts[f"Ankle{side}"] - pts[f"Knee{side}"], Vector((0.0, 0.0, -1.0)))
        # Neutral 90-deg foot forward axis perpendicular to shin in sagittal plane (+X Left)
        foot_neutral = _safe_norm(shin_d.cross(Vector((1.0, 0.0, 0.0))), Vector((0.0, -1.0, 0.0)))
        # Measure sagittal pitch angle of d_tgt relative to foot_neutral around +X
        # (positive = plantarflexion toes-down, negative = dorsiflexion toes-up)
        pitch = _signed_angle_around_axis(foot_neutral, d_tgt, Vector((1.0, 0.0, 0.0)))
        pitch_clamped = max(math.radians(-20.0), min(math.radians(46.0), pitch))
        d_tgt = (Quaternion(Vector((1.0, 0.0, 0.0)), pitch_clamped) @ foot_neutral).normalized()

    # Minimal-arc swing from rest bone direction onto target bone direction (NEVER flips 180 deg!)
    q_swing = d_rest.rotation_difference(d_tgt)
    m_swing = q_swing.to_matrix() @ m_rest

    # Compute gentle anatomical axial twist around `d_tgt`
    twist_rad = 0.0
    if bname in ("Hips", "Spine"):
        lat_tgt = _safe_norm(pts["HipL"] - pts["HipR"], Vector((1.0, 0.0, 0.0)))
        lat_cur = m_swing @ (m_rest.inverted() @ Vector((1.0, 0.0, 0.0)))
        twist_rad = max(-0.65, min(0.65, _signed_angle_around_axis(lat_cur, lat_tgt, d_tgt)))
    elif bname in ("Chest", "Neck", "Head"):
        lat_tgt = _safe_norm(pts["ShoulderL"] - pts["ShoulderR"], Vector((1.0, 0.0, 0.0)))
        lat_cur = m_swing @ (m_rest.inverted() @ Vector((1.0, 0.0, 0.0)))
        weight = 1.0 if bname == "Chest" else 0.55
        twist_rad = max(-0.65, min(0.65, _signed_angle_around_axis(lat_cur, lat_tgt, d_tgt) * weight))
    elif bname in ("ThighL", "ThighR"):
        # Align knee bend plane gently with hip lateral axis (clamped to +-22 deg)
        lat_tgt = _safe_norm(pts["HipL"] - pts["HipR"], Vector((1.0, 0.0, 0.0)))
        lat_cur = m_swing @ (m_rest.inverted() @ Vector((1.0, 0.0, 0.0)))
        twist_rad = max(-0.38, min(0.38, _signed_angle_around_axis(lat_cur, lat_tgt, d_tgt) * 0.65))
    elif bname in ("UpperArmL", "UpperArmR"):
        # Subtle axial twist from elbow hinge plane (clamped to +-28 deg to guarantee zero shoulder candy-wrapper!)
        side = "L" if bname.endswith("L") else "R"
        ua = pts[f"Elbow{side}"] - pts[f"Shoulder{side}"]
        fa = pts[f"Wrist{side}"] - pts[f"Elbow{side}"]
        if ua.length > 1e-4 and fa.length > 1e-4:
            hinge = ua.cross(fa)
            if hinge.length > 0.015:
                # For L arm bending forward: ua=(0,0,-1), fa=(0,-1,0) -> ua x fa = (-1,0,0) = -X; for R: also -X!
                hinge_ref = Vector((-1.0, 0.0, 0.0))
                cur_ref = m_swing @ (m_rest.inverted() @ hinge_ref)
                twist_rad = max(-0.48, min(0.48, _signed_angle_around_axis(cur_ref, hinge.normalized(), d_tgt) * 0.45))

    if abs(twist_rad) > 1e-5:
        q_twist = Quaternion(d_tgt, twist_rad)
        return q_twist.to_matrix() @ m_swing
    return m_swing


def load_motion_clip(filepath: str) -> Optional[dict]:
    if not os.path.isfile(filepath):
        return None
    with open(filepath, "r", encoding="utf-8") as f:
        return json.load(f)


def bake_mocap_nla_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    motion_data: dict,
    loop: Optional[bool] = None,
    stride_scale: float = 1.0,
    hip_z_scale: float = 1.0,
    hip_z_offset: float = 0.0,
    mask_bones: Optional[set[str]] = None,
    overlay_callback: Optional[Callable[[bpy.types.Object, float], None]] = None,
) -> bpy.types.Action:
    """Retarget canonical `.motion.json` onto `arm_obj` and push as a named NLA strip for Godot GLB export."""
    fps = int(motion_data.get("fps", 30))
    frames_raw: list[dict[str, list[float]]] = motion_data["frames"]
    num_frames = len(frames_raw)
    if num_frames < 2:
        raise ValueError(f"Motion clip {action_name} has < 2 frames.")

    is_loop = bool(motion_data.get("loop", True)) if loop is None else bool(loop)
    frame_end = num_frames - 1
    masked = mask_bones or set()

    scene = bpy.context.scene
    scene.render.fps = fps
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    action = bpy.data.actions.new(name=action_name)
    action.use_fake_user = True
    arm_obj.animation_data.action = action

    # Precompute rest matrices, rest directions, and parent lookup
    m_rest_map: dict[str, Matrix] = {}
    d_rest_map: dict[str, Vector] = {}
    parent_map: dict[str, Optional[str]] = {}
    for pb in arm_obj.pose.bones:
        b = pb.bone
        m_rest_map[pb.name] = b.matrix_local.to_3x3().copy()
        d_rest_map[pb.name] = _safe_norm(b.tail_local - b.head_local, Vector((0.0, 1.0, 0.0)))
        parent_map[pb.name] = b.parent.name if b.parent else None
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    # Proportional root translation scale (target character hip height / source mocap hip height)
    char_hip_z = float(arm_obj.data.bones["Hips"].head_local.z)
    src_hip_z = float(motion_data.get("src_hip_z", 0.92))
    # For standing locomotion, compute standing baseline from source frames
    pos_scale = char_hip_z / max(src_hip_z, 0.35)
    # Detect whether source is a crouch clip (src_hip_z < 0.78m) vs upright standing (~0.90m)
    # For upright clips, anchor median hip Z to char_hip_z; for crouch clips, preserve the crouch drop!
    standing_ref_z = 0.92
    mean_src_hip_z = sum(fr["Hips"][2] for fr in frames_raw) / float(num_frames)
    crouch_drop = min(0.0, (mean_src_hip_z - standing_ref_z) * (char_hip_z / standing_ref_z))

    prev_eulers: dict[str, Euler] = {}

    for fr_idx in range(num_frames):
        src_idx = 0 if (is_loop and fr_idx == frame_end) else fr_idx
        phase = float(fr_idx) / float(max(1, frame_end))
        if is_loop and fr_idx == frame_end:
            phase = 0.0

        pts = {k: Vector(v) for k, v in frames_raw[src_idx].items()}

        # Reset pose
        for pb in arm_obj.pose.bones:
            pb.location = Vector((0.0, 0.0, 0.0))
            pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
            pb.scale = Vector((1.0, 1.0, 1.0))

        posed_arm: dict[str, Matrix] = {}

        # Root Hips translation in character space -> Hips bone local space
        hips_p = pts["Hips"]
        dx = hips_p.x * pos_scale * stride_scale
        dy = hips_p.y * pos_scale * stride_scale
        dz = ((hips_p.z - mean_src_hip_z) * pos_scale * hip_z_scale) + crouch_drop + hip_z_offset
        dz = max(-0.38, min(0.22, dz))
        pb_hips = arm_obj.pose.bones["Hips"]
        pb_hips.location = m_rest_map["Hips"].inverted() @ Vector((dx, dy, dz))

        # Top-down Swing-Twist retargeting across all non-masked bones
        for bname in BONE_ORDER:
            pb = arm_obj.pose.bones.get(bname)
            if pb is None:
                continue
            m_rest = m_rest_map[bname]
            p_name = parent_map[bname]

            if bname == "CoatTail":
                # Secondary pendulum drag driven by stride forward/back swing
                thigh_span = (pts["AnkleL"].y - pts["AnkleR"].y)
                kick = abs(pts["AnkleL"].y) + abs(pts["AnkleR"].y)
                rx = math.radians(min(36.0, 6.0 + kick * 28.0))
                rz = math.radians(max(-12.0, min(12.0, thigh_span * 14.0)))
                r_char = Euler((rx, 0.0, rz), "XYZ").to_matrix()
                m_arm = r_char @ m_rest
                if p_name and p_name in posed_arm:
                    r_basis = m_rest.inverted() @ m_rest_map[p_name] @ posed_arm[p_name].inverted() @ m_arm
                else:
                    r_basis = m_rest.inverted() @ m_arm
                eul = r_basis.to_euler("XYZ", prev_eulers[bname]) if bname in prev_eulers else r_basis.to_euler("XYZ")
                pb.rotation_euler = eul
                prev_eulers[bname] = eul.copy()
                posed_arm[bname] = m_arm
                continue

            if bname in masked or bname not in BONE_JOINT_PAIRS:
                # Keep rest orientation relative to parent (overlay_callback will pose masked bones)
                if p_name and p_name in posed_arm:
                    posed_arm[bname] = posed_arm[p_name] @ m_rest_map[p_name].inverted() @ m_rest
                else:
                    posed_arm[bname] = m_rest.copy()
                continue

            m_arm = _compute_target_bone_matrix(
                bname=bname,
                m_rest=m_rest,
                d_rest=d_rest_map[bname],
                pts=pts,
                stride_scale=stride_scale,
            )

            if p_name is None or p_name not in posed_arm:
                r_basis = m_rest.inverted() @ m_arm
            else:
                r_basis = m_rest.inverted() @ m_rest_map[p_name] @ posed_arm[p_name].inverted() @ m_arm

            if bname in prev_eulers and not (is_loop and fr_idx == frame_end):
                eul = r_basis.to_euler("XYZ", prev_eulers[bname])
            else:
                eul = r_basis.to_euler("XYZ")
            pb.rotation_euler = eul
            prev_eulers[bname] = eul.copy()
            posed_arm[bname] = m_arm

        # Apply optional character/item upper-body overlay (e.g. Watchman halberd & lantern, CarryWalk crate)
        if overlay_callback is not None:
            overlay_callback(arm_obj, phase)

        # Insert keyframes for all pose bones
        for pb in arm_obj.pose.bones:
            pb.keyframe_insert(data_path="rotation_euler", frame=fr_idx)
            if pb.location.length_squared > 1e-8 or pb.parent is None:
                pb.keyframe_insert(data_path="location", frame=fr_idx)

    # Smooth bezier interpolation
    if hasattr(action, "fcurves"):
        for fc in action.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"

    # Push onto named NLA track
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, 0, action)
    strip.action_frame_start = 0
    strip.action_frame_end = frame_end
    strip.frame_start = 0
    strip.frame_end = frame_end

    # Detach active action & reset to clean rest pose
    arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    return action
