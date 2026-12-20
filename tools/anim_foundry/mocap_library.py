"""Curated Open Studio Optical Motion Capture Library Fetcher & Builder for AnimFoundry.

Downloads real optical `.bvh` studio captures from `BandaiNamcoResearchInc/Bandai-Namco-Research-Motiondataset`
(cached locally in `tools/anim_foundry/cache/bvh/`), extracts clean gait/action windows, stabilizes in-place
root trajectories, locks planted feet, closes loops, synthesizes stealth Crouch IK variants, and saves compact
canonical `.motion.json` files into `data/mocap_clips/`.
"""

from __future__ import annotations

import os
import urllib.request
from typing import Optional

from bvh_parser import bvh_to_canonical
from motion_cleanup import (
    close_loop,
    extract_best_cycle,
    lock_stance_feet,
    make_crouch_variant,
    sanitize_locomotion_corridor,
    save_motion_json,
    smooth_joints,
    stabilize_in_place,
)

BANDAI_BASE_URL = (
    "https://raw.githubusercontent.com/BandaiNamcoResearchInc/"
    "Bandai-Namco-Research-Motiondataset/master/dataset/"
    "Bandai-Namco-Research-Motiondataset-1/data/"
)

# Curated medieval character mocap recipes
CURATED_CLIPS: list[dict] = [
    {
        "clip_name": "Walk",
        "bvh": "dataset-1_walk_normal_001.bvh",
        "loop": True,
        "in_place": True,
        "cycle": (24, 44),
        "min_stride_y": 0.42,
        "crouch_out": ("CrouchWalk", 0.22, 22.0),
    },
    {
        "clip_name": "Walk_Watchman",
        "bvh": "dataset-1_walk_proud_001.bvh",
        "loop": True,
        "in_place": True,
        "cycle": (26, 46),
        "min_stride_y": 0.38,
    },
    {
        "clip_name": "Walk_Villager",
        "bvh": "dataset-1_walk_feminine_001.bvh",
        "loop": True,
        "in_place": True,
        "cycle": (24, 44),
        "min_stride_y": 0.34,
    },
    {
        "clip_name": "Run",
        "bvh": "dataset-1_run_normal_001.bvh",
        "loop": True,
        "in_place": True,
        "cycle": (18, 34),
        "min_stride_y": 0.62,
        "crouch_out": ("CrouchRun", 0.21, 26.0),
    },
    {
        "clip_name": "Flee",
        "bvh": "dataset-1_dash_normal_001.bvh",
        "loop": True,
        "in_place": True,
        "cycle": (16, 30),
        "min_stride_y": 0.68,
    },
    {
        "clip_name": "Greet",
        "bvh": "dataset-1_bye_normal_001.bvh",
        "loop": False,
        "in_place": True,
        "trim_frac": (0.18, 0.72),
    },
    {
        "clip_name": "Shove",
        "bvh": "dataset-1_punch_normal_001.bvh",
        "loop": False,
        "in_place": True,
        "trim_frac": (0.20, 0.72),
    },
]


def download_bandai_bvh(filename: str, cache_dir: str) -> str:
    os.makedirs(cache_dir, exist_ok=True)
    local_path = os.path.join(cache_dir, filename)
    if os.path.isfile(local_path) and os.path.getsize(local_path) > 1024:
        return local_path
    url = BANDAI_BASE_URL + filename
    print(f"[MocapLibrary] Downloading {filename} ...")
    urllib.request.urlretrieve(url, local_path)
    return local_path


def process_bvh_to_motion_json(
    bvh_path: str,
    clip_name: str,
    out_path: str,
    loop: bool = True,
    in_place: bool = True,
    cycle_bounds: Optional[tuple[int, int]] = None,
    trim_frac: Optional[tuple[float, float]] = None,
    min_stride_y: Optional[float] = None,
    target_fps: int = 30,
) -> tuple[dict, dict]:
    parsed = bvh_to_canonical(bvh_path, target_fps=target_fps)
    joints = smooth_joints(parsed["joints"], window=5, poly=2)
    T = joints["Hips"].shape[0]

    if cycle_bounds is not None:
        lo, hi = cycle_bounds
        joints = extract_best_cycle(joints, fps=target_fps, min_frames=lo, max_frames=hi)
    elif trim_frac is not None and T > 12:
        a = int(round(T * trim_frac[0]))
        b = max(a + 10, int(round(T * trim_frac[1])))
        joints = {k: v[a:b].copy() for k, v in joints.items()}

    joints = stabilize_in_place(joints, in_place=in_place)
    joints = lock_stance_feet(joints)

    if loop:
        joints = sanitize_locomotion_corridor(
            joints,
            max_elbow_x=0.23,
            max_wrist_x=0.21,
            min_hand_sep=0.20,
            min_stride_y=min_stride_y,
        )
        joints = close_loop(joints)

    meta = save_motion_json(
        joints=joints,
        fps=target_fps,
        loop=loop,
        clip_name=clip_name,
        source=f"bvh:{os.path.basename(bvh_path)}",
        out_path=out_path,
    )
    return joints, meta


def sync_curated_library(repo_root: str) -> list[dict]:
    cache_bvh = os.path.join(repo_root, "tools", "anim_foundry", "cache", "bvh")
    out_dir = os.path.join(repo_root, "data", "mocap_clips")
    os.makedirs(out_dir, exist_ok=True)

    results: list[dict] = []
    for spec in CURATED_CLIPS:
        bvh_local = download_bandai_bvh(spec["bvh"], cache_bvh)
        out_json = os.path.join(out_dir, f"{spec['clip_name']}.motion.json")
        joints, meta = process_bvh_to_motion_json(
            bvh_path=bvh_local,
            clip_name=spec["clip_name"],
            out_path=out_json,
            loop=bool(spec["loop"]),
            in_place=bool(spec["in_place"]),
            cycle_bounds=spec.get("cycle"),
            trim_frac=spec.get("trim_frac"),
            min_stride_y=spec.get("min_stride_y"),
        )
        results.append(meta)
        print(
            f"[MocapLibrary] Built {meta['clip_name']:14s} | frames={meta['frames']:3d} "
            f"| height={meta['height_m']:.2f}m | loop_err={meta['loop_err']:.5f}"
        )

        # Optional stealth Crouch IK derivative
        if "crouch_out" in spec:
            c_name, h_drop, pitch_deg = spec["crouch_out"]
            c_joints = make_crouch_variant(joints, hip_drop=h_drop, forward_pitch_deg=pitch_deg)
            c_out = os.path.join(out_dir, f"{c_name}.motion.json")
            c_meta = save_motion_json(
                joints=c_joints,
                fps=30,
                loop=True,
                clip_name=c_name,
                source=f"crouch_ik:{spec['clip_name']}",
                out_path=c_out,
            )
            results.append(c_meta)
            print(
                f"[MocapLibrary] Built {c_meta['clip_name']:14s} | frames={c_meta['frames']:3d} "
                f"| height={c_meta['height_m']:.2f}m | loop_err={c_meta['loop_err']:.5f}"
            )

    return results
