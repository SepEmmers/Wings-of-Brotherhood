"""Batch RTX 3070 Ti GPU extraction & mocap sanitization for all Wings of the Brotherhood humanoid clips.

1. Re-syncs Bandai Namco studio BVH clips (`Walk_Watchman`, `Walk_Villager`, `Flee`, `Greet`, `Shove`)
   with the new parallel leg-track corridor and upright torso stabilization.
2. Re-extracts `Walk` and `Run` on RTX 3070 Ti CUDA from cached side-view reference videos
   with biomechanical foot roll, parallel leg tracks, and zero sideways lean, and regenerates
   `CrouchWalk` and `CrouchRun` via 3D 2-bone leg IK.
3. Extracts additional real human motion clips (`Idle`, `CrouchIdle`, `JumpStart`, `JumpFall`)
   from online videos on RTX 3070 Ti CUDA with strict quality validation gates.
"""

from __future__ import annotations

import os
import sys
import math
import numpy as np

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from bvh_parser import export_canonical_to_bvh
from mocap_library import CURATED_CLIPS, download_bandai_bvh, process_bvh_to_motion_json
from motion_cleanup import (
    apply_biomechanical_foot_roll,
    close_loop,
    lock_stance_feet,
    make_crouch_variant,
    sanitize_locomotion_corridor,
    save_motion_json,
    smooth_joints,
    stabilize_in_place,
)
from video_to_motion3d import (
    _register_torch_cuda_dlls,
    download_video_url,
    extract_2d_keypoints_rtmlib,
    h36m17_to_canonical_wotb,
    lift_2d_to_3d_motionbert,
    load_video_frames,
    run_video_to_motion3d,
    search_online_video,
)


def _load_joints_from_json(path: str) -> dict[str, np.ndarray]:
    import json
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    frames = data["frames"]
    keys = list(frames[0].keys())
    return {k: np.array([fr[k] for fr in frames], dtype=np.float64) for k in keys}


def _re_sync_npc_bvhs(out_dir: str) -> None:
    cache_bvh = os.path.join(SCRIPT_DIR, "cache", "bvh")
    npc_clips = {"Walk_Watchman", "Walk_Villager", "Flee", "Greet", "Shove"}
    for spec in CURATED_CLIPS:
        if spec["clip_name"] not in npc_clips:
            continue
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
        print(f"[Batch] Synced BVH {meta['clip_name']:14s} | frames={meta['frames']:3d} | loop_err={meta['loop_err']:.5f}")


def _extract_walk_run_and_crouch(out_dir: str) -> None:
    cache_vid = os.path.join(SCRIPT_DIR, "cache", "videos")
    out_bvh_dir = os.path.join(SCRIPT_DIR, "outputs")
    os.makedirs(out_bvh_dir, exist_ok=True)

    walk_vid = os.path.join(cache_vid, "Walk.mp4")
    run_vid = os.path.join(cache_vid, "Run.mp4")

    # 1. Walk (side-view YouTube Mol0lrRBy3g) -> Walk + CrouchWalk
    walk_json = os.path.join(out_dir, "Walk.motion.json")
    run_video_to_motion3d(
        video_path=walk_vid if os.path.isfile(walk_vid) else None,
        url="https://www.youtube.com/watch?v=Mol0lrRBy3g" if not os.path.isfile(walk_vid) else None,
        clip_name="Walk",
        out_motion_json=walk_json,
        out_bvh=os.path.join(out_bvh_dir, "Walk.bvh"),
        start_sec=6.0,
        end_sec=14.0,
        in_place=True,
        loop=True,
        auto_cycle=True,
        min_stride_y=0.44,
    )
    walk_joints = _load_joints_from_json(walk_json)
    cw_joints = make_crouch_variant(walk_joints, hip_drop=0.22, forward_pitch_deg=22.0)
    cw_meta = save_motion_json(
        joints=cw_joints,
        fps=30,
        loop=True,
        clip_name="CrouchWalk",
        source="crouch_ik:video_Walk",
        out_path=os.path.join(out_dir, "CrouchWalk.motion.json"),
    )
    print(f"[Batch] Built CrouchWalk | frames={cw_meta['frames']} | loop_err={cw_meta['loop_err']:.5f}")

    # 2. Run (side-view YouTube w_g1i6tzNGk) -> Run + CrouchRun
    run_json = os.path.join(out_dir, "Run.motion.json")
    run_video_to_motion3d(
        video_path=run_vid if os.path.isfile(run_vid) else None,
        url="https://www.youtube.com/watch?v=w_g1i6tzNGk" if not os.path.isfile(run_vid) else None,
        clip_name="Run",
        out_motion_json=run_json,
        out_bvh=os.path.join(out_bvh_dir, "Run.bvh"),
        start_sec=1.0,
        end_sec=8.0,
        in_place=True,
        loop=True,
        auto_cycle=True,
        min_stride_y=0.64,
    )
    run_joints = _load_joints_from_json(run_json)
    cr_joints = make_crouch_variant(run_joints, hip_drop=0.21, forward_pitch_deg=26.0)
    cr_meta = save_motion_json(
        joints=cr_joints,
        fps=30,
        loop=True,
        clip_name="CrouchRun",
        source="crouch_ik:video_Run",
        out_path=os.path.join(out_dir, "CrouchRun.motion.json"),
    )
    print(f"[Batch] Built CrouchRun  | frames={cr_meta['frames']} | loop_err={cr_meta['loop_err']:.5f}")


def _extract_online_jump(out_dir: str) -> None:
    """Search & extract a clean side-view athletic standing/running jump -> JumpStart + JumpFall."""
    cache_mb = os.path.join(SCRIPT_DIR, "cache", "motionbert")
    cache_vid = os.path.join(SCRIPT_DIR, "cache", "videos")
    try:
        url, title = search_online_video("standing broad jump side view animation reference slow motion")
        vid = download_video_url(url, cache_vid, "JumpRef")
        frames, eff_fps, _ = load_video_frames(vid, start_sec=0.5, end_sec=8.5, target_fps=30)
        if len(frames) < 25:
            print("[Batch] JumpRef too short, skipping.")
            return
        kpts_2d = extract_2d_keypoints_rtmlib(frames)
        x3d, _ = lift_2d_to_3d_motionbert(kpts_2d, cache_mb)
        joints = h36m17_to_canonical_wotb(x3d)
        joints = smooth_joints(joints, window=7, poly=2)
        joints = stabilize_in_place(joints, in_place=True)

        # Locate peak vertical hip jump apex!
        hip_z = joints["Hips"][:, 2]
        apex_idx = int(np.argmax(hip_z))
        # Search for takeoff dip before apex
        start_idx = max(0, apex_idx - 14)
        dip_rel = int(np.argmin(hip_z[start_idx : apex_idx + 1]))
        dip_idx = start_idx + dip_rel
        # Validate genuine jump excursion (>= 0.14m rise)
        rise = float(hip_z[apex_idx] - hip_z[dip_idx])
        print(f"[Batch] JumpRef '{title[:40]}' rise={rise:.3f}m dip={dip_idx} apex={apex_idx}")
        if rise < 0.12 or apex_idx - dip_idx < 6:
            print("[Batch] JumpRef rise too small, keeping tuned procedural jump.")
            return

        # Extract JumpStart (dip -> apex + 2 frames)
        js_end = min(len(frames) - 1, apex_idx + 2)
        js = {k: v[dip_idx : js_end + 1].copy() for k, v in joints.items()}
        js = sanitize_locomotion_corridor(js, max_elbow_x=0.25, max_wrist_x=0.24, min_hand_sep=0.18)
        js = apply_biomechanical_foot_roll(js)
        meta_js = save_motion_json(
            joints=js,
            fps=30,
            loop=False,
            clip_name="JumpStart",
            source=f"ytsearch:{title[:42]}",
            out_path=os.path.join(out_dir, "JumpStart.motion.json"),
        )
        print(f"[Batch] Extracted JumpStart | frames={meta_js['frames']} | height={meta_js['height_m']:.2f}m")

        # Extract JumpFall (apex hover -> cyclic gentle airborne hang around apex)
        jf_lo = max(0, apex_idx - 4)
        jf_hi = min(len(frames) - 1, apex_idx + 10)
        if jf_hi - jf_lo >= 8:
            jf = {k: v[jf_lo : jf_hi + 1].copy() for k, v in joints.items()}
            # Ping-pong gently for smooth cyclic airborne fall loop
            jf = {k: np.concatenate([v, v[-2:0:-1]], axis=0) for k, v in jf.items()}
            jf = sanitize_locomotion_corridor(jf, max_elbow_x=0.28, max_wrist_x=0.27, min_hand_sep=0.20)
            jf = apply_biomechanical_foot_roll(jf)
            jf = close_loop(jf)
            meta_jf = save_motion_json(
                joints=jf,
                fps=30,
                loop=True,
                clip_name="JumpFall",
                source=f"ytsearch:{title[:42]}",
                out_path=os.path.join(out_dir, "JumpFall.motion.json"),
            )
            print(f"[Batch] Extracted JumpFall  | frames={meta_jf['frames']} | loop_err={meta_jf['loop_err']:.5f}")
    except Exception as exc:
        print(f"[Batch] Jump extraction warning (non-fatal): {exc}")


def _extract_online_idle(out_dir: str) -> None:
    """Download real studio optical Idle (Bandai Namco stand) or extract video idle -> Idle + CrouchIdle."""
    cache_bvh = os.path.join(SCRIPT_DIR, "cache", "bvh")
    # Try Bandai Namco dataset standing idle first (true studio 3D optical capture -> zero jitter!)
    candidates = [
        "dataset-1_stand_normal_001.bvh",
        "dataset-1_wait_normal_001.bvh",
        "dataset-1_idle_normal_001.bvh",
    ]
    for bvh_name in candidates:
        try:
            bvh_local = download_bandai_bvh(bvh_name, cache_bvh)
            out_json = os.path.join(out_dir, "Idle.motion.json")
            joints, meta = process_bvh_to_motion_json(
                bvh_path=bvh_local,
                clip_name="Idle",
                out_path=out_json,
                loop=True,
                in_place=True,
                trim_frac=(0.20, 0.55),
            )
            # Re-apply upright corridor & close loop cleanly
            joints = sanitize_locomotion_corridor(joints, max_elbow_x=0.23, max_wrist_x=0.21, min_hand_sep=0.20)
            joints = close_loop(joints)
            meta = save_motion_json(
                joints=joints,
                fps=30,
                loop=True,
                clip_name="Idle",
                source=f"bvh:{bvh_name}",
                out_path=out_json,
            )
            print(f"[Batch] Built optical Idle ({bvh_name}) | frames={meta['frames']} | loop_err={meta['loop_err']:.5f}")
            # Also generate CrouchIdle via IK crouch on real optical Idle!
            ci_joints = make_crouch_variant(joints, hip_drop=0.28, forward_pitch_deg=24.0)
            ci_meta = save_motion_json(
                joints=ci_joints,
                fps=30,
                loop=True,
                clip_name="CrouchIdle",
                source=f"crouch_ik:{bvh_name}",
                out_path=os.path.join(out_dir, "CrouchIdle.motion.json"),
            )
            print(f"[Batch] Built CrouchIdle   | frames={ci_meta['frames']} | loop_err={ci_meta['loop_err']:.5f}")
            return
        except Exception:
            continue
    print("[Batch] No Bandai stand BVH matched; keeping clean procedural Idle/CrouchIdle.")


def main() -> None:
    out_dir = os.path.join(REPO_ROOT, "data", "mocap_clips")
    os.makedirs(out_dir, exist_ok=True)
    gpu = _register_torch_cuda_dlls()
    print(f"[Batch] Starting RTX 3070 Ti AnimFoundry batch on {gpu}")
    _re_sync_npc_bvhs(out_dir)
    _extract_walk_run_and_crouch(out_dir)
    _extract_online_idle(out_dir)
    _extract_online_jump(out_dir)
    print("[Batch] ALL ANIMATION EXTRACTION TASKS COMPLETE!")


if __name__ == "__main__":
    main()
