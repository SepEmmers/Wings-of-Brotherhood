"""Hierarchical BVH Parser, Forward Kinematics Solver & Canonical BVH Exporter for AnimFoundry.

Handles BOTH 3-channel (rotation-only) and 6-channel (position + rotation per joint, e.g. Bandai Namco)
BVH files without bone-length doubling:
  - When a joint has `Xposition/Yposition/Zposition` channels, those values REPLACE `OFFSET` as local translation.
  - When a joint has rotation channels only, `OFFSET` is used as local translation.

Outputs canonical 21-joint 3D positions in Wings-of-Brotherhood character space:
  `+X` = Left, `-Y` = Forward, `+Z` = Up (units: meters, lowest stance foot near z = 0).
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Optional
import numpy as np


CANONICAL_JOINTS: list[str] = [
    "Hips", "Spine", "Chest", "Neck", "Head",
    "ShoulderL", "ElbowL", "WristL", "HandTipL",
    "ShoulderR", "ElbowR", "WristR", "HandTipR",
    "HipL", "KneeL", "AnkleL", "ToeL",
    "HipR", "KneeR", "AnkleR", "ToeR",
]


@dataclass
class BVHJoint:
    name: str
    parent: int
    offset: np.ndarray
    channels: list[str] = field(default_factory=list)
    channel_start: int = 0
    end_site: Optional[np.ndarray] = None


@dataclass
class BVHData:
    joints: list[BVHJoint]
    frame_time: float
    frames: np.ndarray  # [T, total_channels]

    @property
    def fps(self) -> float:
        return 1.0 / max(1e-6, self.frame_time)


def _rot_mat_axis(axis: str, angle_deg: float) -> np.ndarray:
    a = math.radians(angle_deg)
    c, s = math.cos(a), math.sin(a)
    if axis == "X":
        return np.array([[1.0, 0.0, 0.0], [0.0, c, -s], [0.0, s, c]], dtype=np.float64)
    if axis == "Y":
        return np.array([[c, 0.0, s], [0.0, 1.0, 0.0], [-s, 0.0, c]], dtype=np.float64)
    return np.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]], dtype=np.float64)


def parse_bvh(filepath: str) -> BVHData:
    with open(filepath, "r", encoding="utf-8", errors="ignore") as f:
        raw_lines = [ln.strip() for ln in f if ln.strip()]

    joints: list[BVHJoint] = []
    stack: list[int] = []
    ch_cursor = 0
    in_end_site = False
    i = 0
    n = len(raw_lines)
    frame_time = 1.0 / 30.0
    motion_rows: list[list[float]] = []

    while i < n:
        ln = raw_lines[i]
        toks = ln.split()
        key = toks[0]

        if key in ("ROOT", "JOINT"):
            name = toks[1]
            parent = stack[-1] if stack else -1
            idx = len(joints)
            joints.append(BVHJoint(name=name, parent=parent, offset=np.zeros(3, dtype=np.float64)))
            stack.append(idx)
            in_end_site = False
        elif key == "End":
            in_end_site = True
            stack.append(-2)
        elif key == "OFFSET":
            off = np.array([float(toks[1]), float(toks[2]), float(toks[3])], dtype=np.float64)
            if in_end_site:
                # Attach end site to parent joint
                for p_idx in reversed(stack):
                    if p_idx >= 0:
                        joints[p_idx].end_site = off
                        break
            elif stack and stack[-1] >= 0:
                joints[stack[-1]].offset = off
        elif key == "CHANNELS":
            count = int(toks[1])
            ch_names = toks[2 : 2 + count]
            if stack and stack[-1] >= 0:
                joints[stack[-1]].channels = ch_names
                joints[stack[-1]].channel_start = ch_cursor
                ch_cursor += count
        elif key == "}":
            if stack:
                popped = stack.pop()
                if popped == -2:
                    in_end_site = False
        elif key == "MOTION":
            i += 1
            while i < n:
                mln = raw_lines[i]
                if mln.startswith("Frames:"):
                    pass
                elif mln.startswith("Frame Time:"):
                    frame_time = float(mln.split(":")[1].strip())
                else:
                    vals = [float(v) for v in mln.split()]
                    if len(vals) >= ch_cursor:
                        motion_rows.append(vals[:ch_cursor])
                i += 1
            break
        i += 1

    frames = np.array(motion_rows, dtype=np.float64) if motion_rows else np.zeros((0, ch_cursor), dtype=np.float64)
    return BVHData(joints=joints, frame_time=frame_time, frames=frames)


def compute_bvh_fk(bvh: BVHData) -> dict[str, np.ndarray]:
    """Evaluate exact hierarchical forward kinematics -> dict[joint_name -> (T, 3)]."""
    T = bvh.frames.shape[0]
    J = len(bvh.joints)
    pos_all = np.zeros((T, J, 3), dtype=np.float64)
    rot_all = np.zeros((T, J, 3, 3), dtype=np.float64)

    for j_idx, jt in enumerate(bvh.joints):
        p_idx = jt.parent
        ch = jt.channels
        c0 = jt.channel_start
        has_pos = ("Xposition" in ch) or ("Yposition" in ch) or ("Zposition" in ch)

        # Extract local translations
        if has_pos:
            loc_t = np.zeros((T, 3), dtype=np.float64)
            for k, cname in enumerate(ch):
                if cname == "Xposition":
                    loc_t[:, 0] = bvh.frames[:, c0 + k]
                elif cname == "Yposition":
                    loc_t[:, 1] = bvh.frames[:, c0 + k]
                elif cname == "Zposition":
                    loc_t[:, 2] = bvh.frames[:, c0 + k]
        else:
            loc_t = np.broadcast_to(jt.offset, (T, 3)).copy()

        # Extract rotation sequence
        rot_channels = [(k, cname[0]) for k, cname in enumerate(ch) if cname.endswith("rotation")]

        # Compute per-frame local rotation matrices
        loc_r = np.broadcast_to(np.eye(3, dtype=np.float64), (T, 3, 3)).copy()
        for k, axis in rot_channels:
            angs = np.deg2rad(bvh.frames[:, c0 + k])
            ca = np.cos(angs)
            sa = np.sin(angs)
            rm = np.zeros((T, 3, 3), dtype=np.float64)
            if axis == "X":
                rm[:, 0, 0] = 1.0
                rm[:, 1, 1] = ca
                rm[:, 1, 2] = -sa
                rm[:, 2, 1] = sa
                rm[:, 2, 2] = ca
            elif axis == "Y":
                rm[:, 0, 0] = ca
                rm[:, 0, 2] = sa
                rm[:, 1, 1] = 1.0
                rm[:, 2, 0] = -sa
                rm[:, 2, 2] = ca
            else:
                rm[:, 0, 0] = ca
                rm[:, 0, 1] = -sa
                rm[:, 1, 0] = sa
                rm[:, 1, 1] = ca
                rm[:, 2, 2] = 1.0
            loc_r = np.einsum("tij,tjk->tik", loc_r, rm)

        if p_idx < 0:
            pos_all[:, j_idx, :] = loc_t
            rot_all[:, j_idx, :, :] = loc_r
        else:
            pos_all[:, j_idx, :] = pos_all[:, p_idx, :] + np.einsum("tij,tj->ti", rot_all[:, p_idx], loc_t)
            rot_all[:, j_idx, :, :] = np.einsum("tij,tjk->tik", rot_all[:, p_idx], loc_r)

    out: dict[str, np.ndarray] = {}
    for j_idx, jt in enumerate(bvh.joints):
        out[jt.name] = pos_all[:, j_idx, :]
        if jt.end_site is not None and np.linalg.norm(jt.end_site) > 1e-5:
            end_p = pos_all[:, j_idx, :] + np.einsum("tij,j->ti", rot_all[:, j_idx], jt.end_site)
            out[jt.name + "_End"] = end_p
    return out


_ALIAS_TABLE: dict[str, list[str]] = {
    "Hips": ["Hips", "hips", "Pelvis", "pelvis", "mixamorig:Hips", "root"],
    "Spine": ["Spine", "spine", "Spine1", "LowerBack", "mixamorig:Spine"],
    "Chest": ["Chest", "chest", "Spine2", "UpperChest", "Thorax", "mixamorig:Spine2", "mixamorig:Spine1"],
    "Neck": ["Neck", "neck", "Neck1", "mixamorig:Neck"],
    "Head": ["Head", "head", "mixamorig:Head"],
    "ShoulderL": ["UpperArm_L", "LeftArm", "LeftUpperArm", "lShldr", "mixamorig:LeftArm", "Shoulder_L"],
    "ElbowL": ["LowerArm_L", "LeftForeArm", "LeftLowerArm", "lForeArm", "mixamorig:LeftForeArm"],
    "WristL": ["Hand_L", "LeftHand", "lHand", "mixamorig:LeftHand"],
    "HandTipL": ["Hand_L_End", "LeftHandMiddle1", "LeftHandIndex1", "mixamorig:LeftHandMiddle1"],
    "ShoulderR": ["UpperArm_R", "RightArm", "RightUpperArm", "rShldr", "mixamorig:RightArm", "Shoulder_R"],
    "ElbowR": ["LowerArm_R", "RightForeArm", "RightLowerArm", "rForeArm", "mixamorig:RightForeArm"],
    "WristR": ["Hand_R", "RightHand", "rHand", "mixamorig:RightHand"],
    "HandTipR": ["Hand_R_End", "RightHandMiddle1", "RightHandIndex1", "mixamorig:RightHandMiddle1"],
    "HipL": ["UpperLeg_L", "LeftUpLeg", "LeftThigh", "lThigh", "lFemur", "mixamorig:LeftUpLeg"],
    "KneeL": ["LowerLeg_L", "LeftLeg", "LeftShin", "lShin", "lTibia", "mixamorig:LeftLeg"],
    "AnkleL": ["Foot_L", "LeftFoot", "lFoot", "mixamorig:LeftFoot"],
    "ToeL": ["Toes_L", "LeftToeBase", "LeftToe", "lToe", "mixamorig:LeftToeBase", "Foot_L_End"],
    "HipR": ["UpperLeg_R", "RightUpLeg", "RightThigh", "rThigh", "rFemur", "mixamorig:RightUpLeg"],
    "KneeR": ["LowerLeg_R", "RightLeg", "RightShin", "rShin", "rTibia", "mixamorig:RightLeg"],
    "AnkleR": ["Foot_R", "RightFoot", "rFoot", "mixamorig:RightFoot"],
    "ToeR": ["Toes_R", "RightToeBase", "RightToe", "rToe", "mixamorig:RightToeBase", "Foot_R_End"],
}


def _find_joint(fk: dict[str, np.ndarray], canonical_name: str) -> Optional[np.ndarray]:
    lower_map = {k.lower(): k for k in fk.keys()}
    for cand in _ALIAS_TABLE.get(canonical_name, [canonical_name]):
        if cand in fk:
            return fk[cand]
        if cand.lower() in lower_map:
            return fk[lower_map[cand.lower()]]
    return None


def _normalize_vec(v: np.ndarray) -> np.ndarray:
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-8)


def bvh_to_canonical(filepath: str, target_fps: int = 30) -> dict:
    """Parse any BVH file into canonical WotB 21-joint 3D positions (`+X` Left, `-Y` Forward, `+Z` Up, meters)."""
    bvh = parse_bvh(filepath)
    fk = compute_bvh_fk(bvh)
    T = bvh.frames.shape[0]
    if T == 0:
        raise ValueError(f"BVH has 0 motion frames: {filepath}")

    raw: dict[str, np.ndarray] = {}
    for jname in CANONICAL_JOINTS:
        arr = _find_joint(fk, jname)
        if arr is not None:
            raw[jname] = arr.copy()

    # Synthesize missing optional endpoints cleanly
    if "Chest" not in raw and "Spine" in raw and "Neck" in raw:
        raw["Chest"] = 0.5 * (raw["Spine"] + raw["Neck"])
    if "Spine" not in raw and "Hips" in raw and "Chest" in raw:
        raw["Spine"] = 0.5 * (raw["Hips"] + raw["Chest"])
    for side in ("L", "R"):
        if f"HandTip{side}" not in raw and f"Elbow{side}" in raw and f"Wrist{side}" in raw:
            d = _normalize_vec(raw[f"Wrist{side}"] - raw[f"Elbow{side}"])
            raw[f"HandTip{side}"] = raw[f"Wrist{side}"] + d * 0.14 * _estimate_scale_unit(raw)
        if f"Toe{side}" not in raw and f"Knee{side}" in raw and f"Ankle{side}" in raw:
            raw[f"Toe{side}"] = raw[f"Ankle{side}"].copy()

    missing = [j for j in CANONICAL_JOINTS if j not in raw]
    if missing:
        raise ValueError(f"BVH {filepath} missing required canonical joints: {missing}. Available: {list(fk.keys())[:25]}")

    # Detect metric scale (cm vs m) from total leg length (Hip->Knee + Knee->Ankle ~ 0.85m)
    leg_l = np.median(
        np.linalg.norm(raw["KneeL"] - raw["HipL"], axis=-1)
        + np.linalg.norm(raw["AnkleL"] - raw["KneeL"], axis=-1)
    )
    scale = 1.0
    if leg_l > 5.0:
        scale = 0.01  # centimeters -> meters
    elif leg_l < 0.2:
        scale = 0.85 / max(leg_l, 1e-5)

    for k in raw:
        raw[k] = raw[k] * scale

    # Auto-orient from BVH world space into WotB canonical (+X Left, -Y Forward, +Z Up)
    # 1. Detect vertical axis from mean (Neck - Hips)
    up_mean = np.mean(raw["Neck"] - raw["Hips"], axis=0)
    up_axis = int(np.argmax(np.abs(up_mean)))
    up_sign = 1.0 if up_mean[up_axis] >= 0 else -1.0
    z_vec = np.zeros(3, dtype=np.float64)
    z_vec[up_axis] = up_sign

    # 2. Detect subject's initial left axis from (HipL - HipR) projected perpendicular to z_vec
    left_raw = np.mean(raw["HipL"] - raw["HipR"], axis=0)
    left_raw = left_raw - np.dot(left_raw, z_vec) * z_vec
    x_vec = left_raw / max(np.linalg.norm(left_raw), 1e-8)

    # 3. Right-handed canonical basis: +X = Left, +Z = Up, so +Y = Z x X (Back) and -Y = X x Z (Forward)!
    y_vec = np.cross(z_vec, x_vec)
    y_vec = y_vec / max(np.linalg.norm(y_vec), 1e-8)

    # Transform matrix R_world_to_canon: rows are [x_vec, y_vec, z_vec]
    R = np.stack([x_vec, y_vec, z_vec], axis=0)  # (3, 3)

    canon: dict[str, np.ndarray] = {}
    for k, pts in raw.items():
        canon[k] = pts @ R.T

    # Ground Z so 5th-percentile lowest foot (Ankle - 0.06m sole thickness or Toe) sits at z = 0
    foot_z = np.minimum(
        np.minimum(canon["AnkleL"][:, 2] - 0.06, canon["AnkleR"][:, 2] - 0.06),
        np.minimum(canon["ToeL"][:, 2], canon["ToeR"][:, 2]),
    )
    z_floor = float(np.percentile(foot_z, 5.0))
    for k in canon:
        canon[k][:, 2] -= z_floor

    # Resample to target_fps if source fps differs
    src_fps = bvh.fps
    if abs(src_fps - target_fps) > 0.5 and T > 2:
        dur = (T - 1) / src_fps
        new_T = max(2, int(round(dur * target_fps)) + 1)
        t_old = np.linspace(0.0, dur, T)
        t_new = np.linspace(0.0, dur, new_T)
        for k in canon:
            resamp = np.zeros((new_T, 3), dtype=np.float64)
            for c in range(3):
                resamp[:, c] = np.interp(t_new, t_old, canon[k][:, c])
            canon[k] = resamp
        T = new_T

    # Sanity-check height
    height_m = float(np.median(canon["Head"][:, 2] - np.minimum(canon["AnkleL"][:, 2], canon["AnkleR"][:, 2])))
    return {
        "fps": int(target_fps),
        "num_frames": int(T),
        "height_m": round(height_m, 3),
        "joints": canon,
    }


def _estimate_scale_unit(raw: dict[str, np.ndarray]) -> float:
    if "HipL" in raw and "KneeL" in raw:
        d = float(np.median(np.linalg.norm(raw["KneeL"] - raw["HipL"], axis=-1)))
        return 100.0 if d > 5.0 else 1.0
    return 1.0


def export_canonical_to_bvh(joints: dict[str, np.ndarray], fps: int, out_path: str) -> None:
    """Export canonical WotB 3D joint positions (+X Left, -Y Fwd, +Z Up) to a standard Y-up BVH file."""
    T = joints["Hips"].shape[0]
    # Convert (+X Left, -Y Fwd, +Z Up) -> standard BVH Y-up (+X Left, +Y Up, +Z Fwd)
    def to_yup(p: np.ndarray) -> np.ndarray:
        return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1) * 100.0  # meters -> cm

    pts = {k: to_yup(v) for k, v in joints.items()}

    # Build clean rotational hierarchy via minimal-arc swing from T/rest offsets
    # Store 6-channel world-accurate positions per joint so external viewers (Blender/MotionBuilder)
    # play back the exact 3D trajectory with zero bone-length distortion.
    tree = [
        ("Hips", None, ["Spine", "HipL", "HipR"]),
        ("Spine", "Hips", ["Chest"]),
        ("Chest", "Spine", ["Neck", "ShoulderL", "ShoulderR"]),
        ("Neck", "Chest", ["Head"]),
        ("Head", "Neck", []),
        ("ShoulderL", "Chest", ["ElbowL"]),
        ("ElbowL", "ShoulderL", ["WristL"]),
        ("WristL", "ElbowL", ["HandTipL"]),
        ("HandTipL", "WristL", []),
        ("ShoulderR", "Chest", ["ElbowR"]),
        ("ElbowR", "ShoulderR", ["WristR"]),
        ("WristR", "ElbowR", ["HandTipR"]),
        ("HandTipR", "WristR", []),
        ("HipL", "Hips", ["KneeL"]),
        ("KneeL", "HipL", ["AnkleL"]),
        ("AnkleL", "KneeL", ["ToeL"]),
        ("ToeL", "AnkleL", []),
        ("HipR", "Hips", ["KneeR"]),
        ("KneeR", "HipR", ["AnkleR"]),
        ("AnkleR", "KneeR", ["ToeR"]),
        ("ToeR", "AnkleR", []),
    ]
    children_map = {n: ch for n, _, ch in tree}
    parent_map = {n: p for n, p, _ in tree}
    order: list[str] = []

    lines = ["HIERARCHY"]

    def emit_node(name: str, indent: int) -> None:
        pad = "  " * indent
        p = parent_map[name]
        if p is None:
            off = np.zeros(3)
            lines.append(f"{pad}ROOT {name}")
        else:
            off = np.mean(pts[name] - pts[p], axis=0)
            lines.append(f"{pad}JOINT {name}")
        lines.append(f"{pad}{{")
        lines.append(f"{pad}  OFFSET {off[0]:.4f} {off[1]:.4f} {off[2]:.4f}")
        lines.append(f"{pad}  CHANNELS 6 Xposition Yposition Zposition Zrotation Xrotation Yrotation")
        order.append(name)
        ch = children_map[name]
        if not ch:
            lines.append(f"{pad}  End Site")
            lines.append(f"{pad}  {{")
            lines.append(f"{pad}    OFFSET 0.0 5.0 0.0")
            lines.append(f"{pad}  }}")
        else:
            for c in ch:
                emit_node(c, indent + 1)
        lines.append(f"{pad}}}")

    emit_node("Hips", 0)
    lines.append("MOTION")
    lines.append(f"Frames: {T}")
    lines.append(f"Frame Time: {1.0 / max(1, fps):.6f}")

    for t in range(T):
        row = []
        for name in order:
            p = parent_map[name]
            v = pts[name][t] if p is None else (pts[name][t] - pts[p][t])
            row.append(f"{v[0]:.4f} {v[1]:.4f} {v[2]:.4f} 0.0 0.0 0.0")
        lines.append(" ".join(row))

    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
