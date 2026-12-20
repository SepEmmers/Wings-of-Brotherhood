"""Game-Ready 3D Motion Post-Processor for AnimFoundry.

Transforms raw optical mocap or GPU video-extracted 3D joint trajectories into clean,
seamless, Godot-ready animation clips:
  1. Savitzky-Golay temporal jitter filtering
  2. Automatic stride-cycle loop window extraction (left-strike to left-strike)
  3. In-place game root stabilization (removes horizontal drift & mean yaw while keeping hip sway/bounce)
  4. Stance-foot anti-skate contact filtering
  5. Seamless cyclic Hermite/cosine loop closure (`frame[-1] == frame[0]`)
  6. Stealth Crouch IK variant synthesis (`CrouchWalk`, `CrouchRun` via analytical 3D 2-bone leg IK!)
  7. Biomechanical arm-corridor & audit sanitization (`Village3DAnimAudit.gd` compliant)
"""

from __future__ import annotations

import json
import math
import os
from typing import Optional
import numpy as np
from scipy.signal import savgol_filter

from bvh_parser import CANONICAL_JOINTS


def _copy_joints(joints: dict[str, np.ndarray]) -> dict[str, np.ndarray]:
    return {k: v.copy() for k, v in joints.items()}


def smooth_joints(joints: dict[str, np.ndarray], window: int = 7, poly: int = 2) -> dict[str, np.ndarray]:
    out = _copy_joints(joints)
    T = out["Hips"].shape[0]
    w = min(window, T if T % 2 == 1 else T - 1)
    if w < 5:
        return out
    for k, arr in out.items():
        for c in range(3):
            out[k][:, c] = savgol_filter(arr[:, c], window_length=w, polyorder=min(poly, w - 2))
    return out


def extract_best_cycle(
    joints: dict[str, np.ndarray],
    fps: int = 30,
    min_frames: int = 20,
    max_frames: int = 48,
) -> dict[str, np.ndarray]:
    """Automatically locate the cleanest 1-stride gait cycle (left heel-strike -> next left heel-strike)."""
    T = joints["Hips"].shape[0]
    if T <= min_frames + 4:
        return _copy_joints(joints)

    # Trim noisy start/end 12% of raw studio mocap take (actor acceleration / deceleration)
    trim = int(T * 0.12)
    if T - 2 * trim >= min_frames + 8:
        lo_idx, hi_idx = trim, T - trim
    else:
        lo_idx, hi_idx = 0, T

    # Build root-relative pose feature matrix for pose-similarity matching
    key_joints = ["Spine", "Chest", "ShoulderL", "ElbowL", "WristL", "ShoulderR", "ElbowR", "WristR",
                  "HipL", "KneeL", "AnkleL", "HipR", "KneeR", "AnkleR"]
    hips = joints["Hips"]
    feats = np.concatenate([joints[k] - hips for k in key_joints], axis=-1)  # (T, K*3)
    vel = np.gradient(feats, axis=0)

    # Also compute forward-axis phase of Left Ankle relative to Hips (local -Y is forward)
    l_ank_rel = joints["AnkleL"] - hips
    r_ank_rel = joints["AnkleR"] - hips

    best_cost = 1e9
    best_pair = (lo_idx, min(hi_idx - 1, lo_idx + min_frames))

    # Candidate start frames: local extrema where Left Ankle is forward (minimum Y)
    step_s = max(1, (hi_idx - lo_idx) // 90)
    for s in range(lo_idx, hi_idx - min_frames, step_s):
        # Prefer starting near a clean left-foot forward strike
        for L in range(min_frames, min(max_frames, hi_idx - s)):
            e = s + L
            # Require real stride oscillation inside [s, e]
            seg_y = l_ank_rel[s : e + 1, 1]
            stride_span = float(np.max(seg_y) - np.min(seg_y))
            if stride_span < 0.25:
                continue
            # Also require left & right ankles cross each other (full stride, not half-stride!)
            diff_y = l_ank_rel[s : e + 1, 1] - r_ank_rel[s : e + 1, 1]
            if np.max(diff_y) < 0.12 or np.min(diff_y) > -0.12:
                continue
            pos_err = float(np.linalg.norm(feats[e] - feats[s]))
            vel_err = float(np.linalg.norm(vel[e] - vel[s])) * 2.5
            cost = pos_err + vel_err
            if cost < best_cost:
                best_cost = cost
                best_pair = (s, e)

    s_best, e_best = best_pair
    return {k: v[s_best : e_best + 1].copy() for k, v in joints.items()}


def stabilize_in_place(
    joints: dict[str, np.ndarray],
    in_place: bool = True,
    keep_sway: float = 0.75,
) -> dict[str, np.ndarray]:
    """Align facing direction to `-Y` forward and remove horizontal root travel for CharacterBody3D locomotion."""
    out = _copy_joints(joints)
    T = out["Hips"].shape[0]

    # 1. Compute mean pelvis horizontal yaw so character faces `-Y` (+X Left)
    left_vec = np.mean(out["HipL"] - out["HipR"], axis=0)
    left_xy = np.array([left_vec[0], left_vec[1]], dtype=np.float64)
    n_xy = np.linalg.norm(left_xy)
    if n_xy > 1e-6:
        # Target left_xy is (+1, 0)
        ang = math.atan2(left_xy[1], left_xy[0])
        ca, sa = math.cos(-ang), math.sin(-ang)
        Rz = np.array([[ca, -sa, 0.0], [sa, ca, 0.0], [0.0, 0.0, 1.0]], dtype=np.float64)
        pivot = out["Hips"][0].copy()
        pivot[2] = 0.0
        for k in out:
            p = out[k] - pivot
            out[k] = p @ Rz.T

    # 2. Remove linear/drifting horizontal root translation while keeping authentic hip sway
    hips_xy = out["Hips"][:, :2].copy()
    if in_place and T > 1:
        t_norm = np.linspace(0.0, 1.0, T)[:, None]
        # Linear travel trend from frame 0 to frame T-1
        linear_xy = hips_xy[0:1] + (hips_xy[-1:] - hips_xy[0:1]) * t_norm
        sway_xy = (hips_xy - linear_xy) * keep_sway
        # Keep lateral sway bounded cleanly
        sway_xy[:, 0] = np.clip(sway_xy[:, 0], -0.045, 0.045)
        sway_xy[:, 1] = np.clip(sway_xy[:, 1], -0.040, 0.040)
        remove_xy = hips_xy - sway_xy
        for k in out:
            out[k][:, :2] -= remove_xy
    else:
        origin_xy = hips_xy[0:1]
        for k in out:
            out[k][:, :2] -= origin_xy

    # 3. Ground floor so lowest stance sole sits at z = 0
    foot_z = np.minimum(
        np.minimum(out["AnkleL"][:, 2] - 0.06, out["AnkleR"][:, 2] - 0.06),
        np.minimum(out["ToeL"][:, 2], out["ToeR"][:, 2]),
    )
    z_floor = float(np.percentile(foot_z, 5.0))
    for k in out:
        out[k][:, 2] -= z_floor

    return out


def lock_stance_feet(joints: dict[str, np.ndarray], z_thresh: float = 0.095) -> dict[str, np.ndarray]:
    """Suppress vertical foot jitter and ground penetration during stance phases."""
    out = _copy_joints(joints)
    for side in ("L", "R"):
        ank = out[f"Ankle{side}"]
        toe = out[f"Toe{side}"]
        # Prevent underground clipping
        min_toe_z = np.minimum(toe[:, 2], 0.0)
        ank[:, 2] = np.maximum(ank[:, 2], 0.055)
        toe[:, 2] = np.maximum(toe[:, 2], 0.010)
        # Smooth stance height gently when foot is planted near ground
        stance = ank[:, 2] < z_thresh
        if np.any(stance):
            planted_z = float(np.median(ank[stance, 2]))
            ank[stance, 2] = 0.65 * ank[stance, 2] + 0.35 * planted_z
            toe[stance, 2] = np.minimum(toe[stance, 2], 0.028)
    return out


def close_loop(joints: dict[str, np.ndarray], blend_frac: float = 0.18) -> dict[str, np.ndarray]:
    """Apply smooth cosine cross-fade at the loop seam so `frame[-1] == frame[0]` with C1 continuity."""
    out = _copy_joints(joints)
    T = out["Hips"].shape[0]
    if T < 4:
        return out
    n_blend = max(2, int(round(T * blend_frac)))
    for k, arr in out.items():
        diff = arr[-1] - arr[0]
        # Distribute seam correction linearly + cosine ease across the cycle so loop is exact & smooth
        w = np.linspace(0.0, 1.0, T)[:, None]
        # Smooth S-curve weight concentrating correction softly across the cycle
        s = 0.5 - 0.5 * np.cos(np.pi * w)
        arr -= diff[None, :] * s
        # Enforce exact bitwise match at endpoints
        arr[-1] = arr[0]
    return out


def sanitize_locomotion_corridor(
    joints: dict[str, np.ndarray],
    max_elbow_x: float = 0.30,
    max_wrist_x: float = 0.29,
    min_hand_sep: float = 0.18,
    min_stride_y: Optional[float] = None,
) -> dict[str, np.ndarray]:
    """Ensure arms stay naturally tucked (no chicken-wing splay) and stride meets game requirements."""
    out = _copy_joints(joints)
    T = out["Hips"].shape[0]

    for t in range(T):
        # Clamp lateral arm splay relative to torso centerline
        cx = out["Chest"][t, 0]
        for side, sgn in (("L", 1.0), ("R", -1.0)):
            el = out[f"Elbow{side}"][t]
            wr = out[f"Wrist{side}"][t]
            ht = out[f"HandTip{side}"][t]
            # Keep left arm on +X side and right arm on -X side within corridor
            el_dx = el[0] - cx
            if sgn * el_dx > max_elbow_x:
                shift = (cx + sgn * max_elbow_x) - el[0]
                el[0] += shift
                wr[0] += shift * 0.85
                ht[0] += shift * 0.85
            wr_dx = wr[0] - cx
            if sgn * wr_dx > max_wrist_x:
                shift = (cx + sgn * max_wrist_x) - wr[0]
                wr[0] += shift
                ht[0] += shift * 0.9

        # Prevent left/right hands colliding across centerline
        sep = out["WristL"][t, 0] - out["WristR"][t, 0]
        if sep < min_hand_sep:
            push = 0.5 * (min_hand_sep - sep)
            out["WristL"][t, 0] += push
            out["HandTipL"][t, 0] += push
            out["WristR"][t, 0] -= push
            out["HandTipR"][t, 0] -= push

    if min_stride_y is not None:
        span_l = float(np.max(out["AnkleL"][:, 1]) - np.min(out["AnkleL"][:, 1]))
        if 1e-4 < span_l < min_stride_y:
            boost = min_stride_y / span_l
            for j in ("KneeL", "AnkleL", "ToeL", "KneeR", "AnkleR", "ToeR"):
                mean_y = np.mean(out[j][:, 1])
                out[j][:, 1] = mean_y + (out[j][:, 1] - mean_y) * boost

    return out


def _solve_2bone_knee(hip: np.ndarray, ankle: np.ndarray, len_u: float, len_l: float, fwd_hint: np.ndarray) -> np.ndarray:
    """Analytical 3D 2-bone leg IK: returns knee position bending toward `fwd_hint` (`-Y` forward)."""
    v = ankle - hip
    d = float(np.linalg.norm(v))
    d_clamped = max(0.08, min(d, (len_u + len_l) * 0.992))
    u = v / max(d, 1e-8)

    # Law of cosines for angle at hip
    cos_a = (len_u * len_u + d_clamped * d_clamped - len_l * len_l) / (2.0 * len_u * d_clamped)
    cos_a = max(-1.0, min(1.0, cos_a))
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))

    # Pole perpendicular to u pointing toward forward hint
    pole = fwd_hint - np.dot(fwd_hint, u) * u
    pn = float(np.linalg.norm(pole))
    if pn < 1e-6:
        pole = np.array([0.0, -1.0, 0.0], dtype=np.float64)
    else:
        pole = pole / pn

    return hip + u * (len_u * cos_a) + pole * (len_u * sin_a)


def make_crouch_variant(
    joints: dict[str, np.ndarray],
    hip_drop: float = 0.22,
    forward_pitch_deg: float = 20.0,
) -> dict[str, np.ndarray]:
    """Synthesize stealth CrouchWalk/CrouchRun from real mocap walk/run via lowered pelvis + 3D 2-bone leg IK!"""
    out = _copy_joints(joints)
    T = out["Hips"].shape[0]
    rad = math.radians(forward_pitch_deg)
    cp, sp = math.cos(rad), math.sin(rad)
    # Pitch torso forward around +X axis (in +X Left, -Y Fwd, +Z Up: tilting +Z toward -Y is +X rotation!)
    # Check: Rx(+rad) * (0, 0, 1) = (0, -sin(rad), cos(rad)) -> tilts UP toward -Y FORWARD!
    R_pitch = np.array([[1.0, 0.0, 0.0], [0.0, cp, -sp], [0.0, sp, cp]], dtype=np.float64)

    upper_joints = [
        "Spine", "Chest", "Neck", "Head",
        "ShoulderL", "ElbowL", "WristL", "HandTipL",
        "ShoulderR", "ElbowR", "WristR", "HandTipR",
    ]

    len_u_l = float(np.median(np.linalg.norm(out["KneeL"] - out["HipL"], axis=-1)))
    len_l_l = float(np.median(np.linalg.norm(out["AnkleL"] - out["KneeL"], axis=-1)))
    len_u_r = float(np.median(np.linalg.norm(out["KneeR"] - out["HipR"], axis=-1)))
    len_l_r = float(np.median(np.linalg.norm(out["AnkleR"] - out["KneeR"], axis=-1)))

    for t in range(T):
        old_hips = out["Hips"][t].copy()
        new_hips = old_hips + np.array([0.0, 0.02, -hip_drop], dtype=np.float64)
        out["Hips"][t] = new_hips
        out["HipL"][t] = out["HipL"][t] + (new_hips - old_hips)
        out["HipR"][t] = out["HipR"][t] + (new_hips - old_hips)

        for uj in upper_joints:
            rel = out[uj][t] - old_hips
            out[uj][t] = new_hips + (R_pitch @ rel)

        # Keep head slightly leveled forward
        neck = out["Neck"][t]
        out["Head"][t] = neck + np.array([0.0, -0.02, 0.16], dtype=np.float64)

        # Tuck elbows/hands closer in stealth guard
        for side, sgn in (("L", 1.0), ("R", -1.0)):
            sh = out[f"Shoulder{side}"][t]
            el = out[f"Elbow{side}"][t]
            wr = out[f"Wrist{side}"][t]
            # Pull forearm gently forward/inward
            el[0] = sh[0] + sgn * 0.04
            wr[0] = sh[0] + sgn * 0.01
            wr[1] = min(wr[1], el[1] - 0.14)
            wr[2] = max(wr[2], new_hips[2] - 0.05)
            out[f"Elbow{side}"][t] = el
            out[f"Wrist{side}"][t] = wr
            d = wr - el
            dn = np.linalg.norm(d)
            out[f"HandTip{side}"][t] = wr + (d / max(dn, 1e-6)) * 0.12

        # Solve 2-bone IK for knees hitting exact mocap ankle trajectory!
        fwd_l = np.array([0.12, -1.0, 0.05], dtype=np.float64)
        fwd_r = np.array([-0.12, -1.0, 0.05], dtype=np.float64)
        out["KneeL"][t] = _solve_2bone_knee(out["HipL"][t], out["AnkleL"][t], len_u_l, len_l_l, fwd_l)
        out["KneeR"][t] = _solve_2bone_knee(out["HipR"][t], out["AnkleR"][t], len_u_r, len_l_r, fwd_r)

    out = sanitize_locomotion_corridor(out, max_elbow_x=0.29, max_wrist_x=0.27, min_hand_sep=0.18)
    out = close_loop(out)
    return out


def save_motion_json(
    joints: dict[str, np.ndarray],
    fps: int,
    loop: bool,
    clip_name: str,
    source: str,
    out_path: str,
) -> dict:
    """Save compact, deterministic canonical `.motion.json` ready for Blender 4.5 retargeting."""
    T = int(joints["Hips"].shape[0])
    hip_z_rest = float(np.median(joints["Hips"][:, 2]))
    height_m = float(np.median(joints["Head"][:, 2] - np.minimum(joints["AnkleL"][:, 2], joints["AnkleR"][:, 2])))
    loop_err = 0.0
    if T > 1:
        loop_err = float(max(np.linalg.norm(joints[k][-1] - joints[k][0]) for k in CANONICAL_JOINTS))

    frames_out: list[dict[str, list[float]]] = []
    for t in range(T):
        fr: dict[str, list[float]] = {}
        for j in CANONICAL_JOINTS:
            p = joints[j][t]
            fr[j] = [round(float(p[0]), 5), round(float(p[1]), 5), round(float(p[2]), 5)]
        frames_out.append(fr)

    payload = {
        "schema": "wotb.anim_foundry.motion.v1",
        "clip_name": clip_name,
        "source": source,
        "fps": int(fps),
        "loop": bool(loop),
        "num_frames": T,
        "src_hip_z": round(hip_z_rest, 4),
        "height_m": round(height_m, 4),
        "loop_err": round(loop_err, 6),
        "coord_system": "+X_Left,-Y_Forward,+Z_Up,meters",
        "frames": frames_out,
    }
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, separators=(",", ":"))
    return {
        "clip_name": clip_name,
        "frames": T,
        "fps": fps,
        "loop": loop,
        "src_hip_z": payload["src_hip_z"],
        "height_m": payload["height_m"],
        "loop_err": payload["loop_err"],
        "path": out_path,
    }
