"""RTX 3070 Ti GPU Video-to-3D Motion Extractor for AnimFoundry.

Pipeline:
  1. Ingests a local video file (`.mp4`/`.mov`/`.webm`) OR downloads a web/YouTube URL via `yt-dlp`
     (with optional `--start` / `--end` timestamp trim).
  2. Registers PyTorch's bundled CUDA/cuDNN DLLs so `onnxruntime-gpu` + `rtmlib` run cleanly on Windows.
  3. Runs `rtmlib.Wholebody` (133 COCO-WholeBody keypoints) per frame and tracks the primary subject.
  4. Maps 2D keypoints to H36M-17 and runs **MotionBERT `DSTformer`** (`FT_MB_lite_MB_ft_h36m_global_lite`)
     on `cuda:0` (RTX 3070 Ti) with horizontal flip test-time augmentation over 243-frame temporal windows.
  5. Reconstructs canonical WotB 21-joint 3D metric coordinates (`+X Left, -Y Forward, +Z Up`),
     runs `motion_cleanup` (smoothing, in-place stabilization, foot locking, optional loop closure),
     and exports both `.motion.json` and `.bvh`.
"""

from __future__ import annotations

import os
import subprocess
import sys
import time
from typing import Optional
import numpy as np


def _register_torch_cuda_dlls() -> str:
    """Register torch/lib DLLs before importing onnxruntime so CUDAExecutionProvider works without system CUDA."""
    import torch
    torch_lib = os.path.join(os.path.dirname(torch.__file__), "lib")
    if os.path.isdir(torch_lib):
        if hasattr(os, "add_dll_directory"):
            try:
                os.add_dll_directory(torch_lib)
            except OSError:
                pass
        os.environ["PATH"] = torch_lib + os.pathsep + os.environ.get("PATH", "")
    if torch.cuda.is_available():
        return f"cuda:0 ({torch.cuda.get_device_name(0)})"
    return "cpu"


def download_video_url(url: str, cache_dir: str, clip_name: str) -> str:
    os.makedirs(cache_dir, exist_ok=True)
    safe_name = "".join(c if (c.isalnum() or c in "-_") else "_" for c in clip_name)
    out_tmpl = os.path.join(cache_dir, f"{safe_name}.%(ext)s")
    cmd = [
        sys.executable, "-m", "yt_dlp",
        "-f", "bestvideo[height<=720][ext=mp4]+bestaudio[ext=m4a]/best[height<=720][ext=mp4]/best",
        "--merge-output-format", "mp4",
        "--no-playlist",
        "-o", out_tmpl,
        url,
    ]
    print(f"[AnimFoundry] Downloading reference video via yt-dlp: {url}")
    res = subprocess.run(cmd, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"yt-dlp failed with exit code {res.returncode} for URL: {url}")
    expected = os.path.join(cache_dir, f"{safe_name}.mp4")
    if os.path.isfile(expected):
        return expected
    # Fallback to any matching file in cache_dir
    for fn in os.listdir(cache_dir):
        if fn.startswith(safe_name + "."):
            return os.path.join(cache_dir, fn)
    raise FileNotFoundError(f"Downloaded video not found for {safe_name} in {cache_dir}")


def load_video_frames(
    video_path: str,
    start_sec: Optional[float] = None,
    end_sec: Optional[float] = None,
    target_fps: int = 30,
    max_frames: int = 480,
) -> tuple[list[np.ndarray], float, tuple[int, int]]:
    import cv2

    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened():
        raise RuntimeError(f"Could not open video file: {video_path}")
    src_fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    if src_fps < 5.0 or src_fps > 240.0:
        src_fps = 30.0
    w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))

    start_f = int(round((start_sec or 0.0) * src_fps))
    end_f = int(round(end_sec * src_fps)) if end_sec is not None else 10**9
    stride = max(1, int(round(src_fps / float(target_fps))))

    frames: list[np.ndarray] = []
    idx = 0
    while True:
        ret, frame = cap.read()
        if not ret:
            break
        if idx >= start_f and idx <= end_f and ((idx - start_f) % stride == 0):
            frames.append(frame)
            if len(frames) >= max_frames:
                break
        idx += 1
    cap.release()

    if len(frames) < 4:
        raise RuntimeError(f"Video {video_path} yielded too few frames ({len(frames)}).")
    eff_fps = src_fps / float(stride)
    return frames, eff_fps, (w, h)


def _coco_wholebody_to_h36m17(kpts: np.ndarray, scores: np.ndarray) -> np.ndarray:
    """Convert single-frame COCO-17 or COCO-WholeBody-133 `(K, 2)` + `(K,)` -> H36M-17 `(17, 3)` `[x, y, conf]`."""
    def pt(i: int) -> np.ndarray:
        return np.array([kpts[i, 0], kpts[i, 1], scores[i]], dtype=np.float32)

    def mid(a: int, b: int) -> np.ndarray:
        return np.array(
            [0.5 * (kpts[a, 0] + kpts[b, 0]), 0.5 * (kpts[a, 1] + kpts[b, 1]), min(scores[a], scores[b])],
            dtype=np.float32,
        )

    hip = mid(11, 12)
    neck = mid(5, 6)
    spine = 0.5 * (hip + neck)
    nose = pt(0)
    # Estimate top of head cleanly above nose/eyes
    eye_mid = mid(1, 2)
    head_dir = eye_mid[:2] - neck[:2]
    head_top_xy = neck[:2] + head_dir * 1.45
    head_top = np.array([head_top_xy[0], head_top_xy[1], min(scores[0], scores[1], scores[2])], dtype=np.float32)

    y = np.zeros((17, 3), dtype=np.float32)
    y[0] = hip       # Pelvis / Root
    y[1] = pt(12)    # RHip
    y[2] = pt(14)    # RKnee
    y[3] = pt(16)    # RAnkle
    y[4] = pt(11)    # LHip
    y[5] = pt(13)    # LKnee
    y[6] = pt(15)    # LAnkle
    y[7] = spine     # Spine / Belly
    y[8] = neck      # Thorax / Neck
    y[9] = nose      # Nose / NeckUpper
    y[10] = head_top # HeadTop
    y[11] = pt(5)    # LShoulder
    y[12] = pt(7)    # LElbow
    y[13] = pt(9)    # LWrist
    y[14] = pt(6)    # RShoulder
    y[15] = pt(8)    # RElbow
    y[16] = pt(10)   # RWrist
    return y


def _flip_h36m_data(data: np.ndarray) -> np.ndarray:
    """Horizontal flip of normalized H36M-17 `[..., 17, 3]` tensor for MotionBERT flip-test augmentation."""
    left_joints = [4, 5, 6, 11, 12, 13]
    right_joints = [1, 2, 3, 14, 15, 16]
    flipped = data.copy()
    flipped[..., 0] *= -1.0
    flipped[..., left_joints + right_joints, :] = flipped[..., right_joints + left_joints, :]
    return flipped


def _crop_scale_2d(motion: np.ndarray, scale_range: tuple[float, float] = (1.0, 1.0)) -> np.ndarray:
    """Normalize `[T, 17, 3]` 2D keypoints to `[-1, 1]` matching MotionBERT's `crop_scale`."""
    result = motion.copy()
    valid = motion[:, :, 2] > 0.05
    if not np.any(valid):
        return result
    xs = motion[:, :, 0][valid]
    ys = motion[:, :, 1][valid]
    xmin, xmax = float(np.min(xs)), float(np.max(xs))
    ymin, ymax = float(np.min(ys)), float(np.max(ys))
    scale = max(xmax - xmin, ymax - ymin, 1e-4)
    scale_factor = float(scale_range[0])
    offset = np.array([(xmin + xmax) * 0.5, (ymin + ymax) * 0.5], dtype=np.float32)
    result[:, :, :2] = (motion[:, :, :2] - offset) / (scale * 0.5) * scale_factor
    return result


def extract_2d_keypoints_rtmlib(frames: list[np.ndarray]) -> np.ndarray:
    """Run rtmlib Wholebody 2D pose detector across frames and track the primary subject -> `(T, 17, 3)`."""
    from rtmlib import Wholebody

    detector = None
    for dev in ("cuda", "cpu"):
        try:
            detector = Wholebody(mode="balanced", backend="onnxruntime", device=dev)
            print(f"[AnimFoundry] rtmlib Wholebody initialized on device={dev}")
            break
        except Exception as exc:
            print(f"[AnimFoundry] rtmlib device={dev} fallback ({exc})")
    if detector is None:
        raise RuntimeError("Failed to initialize rtmlib Wholebody detector.")

    T = len(frames)
    seq = np.zeros((T, 17, 3), dtype=np.float32)
    prev_center: Optional[np.ndarray] = None
    valid_mask = np.zeros(T, dtype=bool)

    for i, frame in enumerate(frames):
        kpts, scores = detector(frame)
        if kpts is None or len(kpts) == 0:
            continue
        # Select primary person: closest to previous center, else largest high-confidence person
        best_idx = 0
        best_score = -1e9
        h, w = frame.shape[:2]
        img_center = np.array([w * 0.5, h * 0.5], dtype=np.float32)
        for p_idx in range(len(kpts)):
            kp = kpts[p_idx][:17]
            sc = scores[p_idx][:17]
            mean_conf = float(np.mean(sc))
            bbox_h = float(np.max(kp[:, 1]) - np.min(kp[:, 1]))
            center = np.mean(kp[[5, 6, 11, 12]], axis=0)
            if prev_center is not None:
                dist = float(np.linalg.norm(center - prev_center)) / max(w, h)
                s_val = mean_conf * 1.2 + (bbox_h / max(h, 1)) * 0.8 - dist * 2.5
            else:
                dist_c = float(np.linalg.norm(center - img_center)) / max(w, h)
                s_val = mean_conf * 1.2 + (bbox_h / max(h, 1)) * 1.5 - dist_c * 0.5
            if s_val > best_score:
                best_score = s_val
                best_idx = p_idx

        chosen_k = kpts[best_idx]
        chosen_s = scores[best_idx]
        seq[i] = _coco_wholebody_to_h36m17(chosen_k, chosen_s)
        prev_center = np.mean(chosen_k[[5, 6, 11, 12]], axis=0)
        valid_mask[i] = True

    if not np.any(valid_mask):
        raise RuntimeError("No human subject detected in video frames.")

    # Linearly interpolate any dropped frames
    valid_idx = np.where(valid_mask)[0]
    all_idx = np.arange(T)
    for j in range(17):
        for c in range(3):
            seq[:, j, c] = np.interp(all_idx, valid_idx, seq[valid_idx, j, c])
    return seq


def lift_2d_to_3d_motionbert(kpts_2d: np.ndarray, cache_dir: str) -> tuple[np.ndarray, str]:
    """Run MotionBERT DSTformer (`FT_MB_lite_MB_ft_h36m_global_lite`) on RTX 3070 Ti CUDA -> `(T, 17, 3)`."""
    import torch
    import yaml
    from dstformer import DSTformer

    cfg_path = os.path.join(cache_dir, "configs", "pose3d", "MB_ft_h36m_global_lite.yaml")
    ckpt_path = os.path.join(cache_dir, "checkpoint", "pose3d", "FT_MB_lite_MB_ft_h36m_global_lite", "best_epoch.bin")
    if not os.path.isfile(ckpt_path):
        raise FileNotFoundError(
            f"MotionBERT checkpoint missing: {ckpt_path}. Run tools\\anim_foundry\\setup_foundry.ps1 first."
        )

    with open(cfg_path, "r", encoding="utf-8") as f:
        cfg = yaml.safe_load(f)

    device = torch.device("cuda:0" if torch.cuda.is_available() else "cpu")
    dev_label = f"cuda:0 ({torch.cuda.get_device_name(0)})" if device.type == "cuda" else "cpu"

    model = DSTformer(
        dim_in=3,
        dim_out=3,
        dim_feat=int(cfg.get("dim_feat", 256)),
        dim_rep=int(cfg.get("dim_rep", 512)),
        depth=int(cfg.get("depth", 5)),
        num_heads=int(cfg.get("num_heads", 8)),
        mlp_ratio=int(cfg.get("mlp_ratio", 4)),
        num_joints=17,
        maxlen=int(cfg.get("maxlen", 243)),
        att_fuse=bool(cfg.get("att_fuse", True)),
    )

    ckpt = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    state_dict = ckpt["model_pos"]
    clean_sd = {k[7:] if k.startswith("module.") else k: v for k, v in state_dict.items()}
    model.load_state_dict(clean_sd, strict=True)
    model.to(device)
    model.eval()

    T = kpts_2d.shape[0]
    norm_2d = _crop_scale_2d(kpts_2d, scale_range=(1.0, 1.0))
    clip_len = int(cfg.get("maxlen", 243))

    out_chunks: list[np.ndarray] = []
    with torch.no_grad():
        for st in range(0, T, clip_len):
            end = min(st + clip_len, T)
            chunk = norm_2d[st:end]  # (F, 17, 3)
            inp = torch.from_numpy(chunk[None, ...]).float().to(device)
            inp_flip = torch.from_numpy(_flip_h36m_data(chunk)[None, ...]).float().to(device)

            pred_1 = model(inp)
            pred_2_flip = model(inp_flip).cpu().numpy()
            pred_2 = _flip_h36m_data(pred_2_flip)
            pred = 0.5 * (pred_1.cpu().numpy() + pred_2)
            out_chunks.append(pred[0])

    x3d = np.concatenate(out_chunks, axis=0)  # (T, 17, 3)
    return x3d.astype(np.float64), dev_label


def h36m17_to_canonical_wotb(x3d: np.ndarray) -> dict[str, np.ndarray]:
    """Convert MotionBERT camera-space H36M-17 `(T, 17, 3)` into canonical WotB 21-joint metric coords."""
    # MotionBERT camera coords: +X right, +Y down, +Z depth.
    # First map to right-handed Z-up preliminary space: (x, z, -y)
    pts = np.stack([x3d[:, :, 0], x3d[:, :, 2], -x3d[:, :, 1]], axis=-1)

    # Align vertical +Z with mean (Neck[8] - Pelvis[0]) and +X with mean (LHip[4] - RHip[1])
    up_vec = np.mean(pts[:, 8] - pts[:, 0], axis=0)
    up_vec = up_vec / max(np.linalg.norm(up_vec), 1e-8)

    left_raw = np.mean(pts[:, 4] - pts[:, 1], axis=0)
    left_raw = left_raw - np.dot(left_raw, up_vec) * up_vec
    if np.linalg.norm(left_raw) < 1e-5:
        left_raw = np.array([1.0, 0.0, 0.0], dtype=np.float64)
    x_vec = left_raw / max(np.linalg.norm(left_raw), 1e-8)
    y_vec = np.cross(up_vec, x_vec)
    y_vec = y_vec / max(np.linalg.norm(y_vec), 1e-8)

    R = np.stack([x_vec, y_vec, up_vec], axis=0)
    pts = np.einsum("ij,tkj->tki", R, pts)

    # Scale to metric meters using median leg length (~0.86 m)
    leg_l = np.median(
        np.linalg.norm(pts[:, 5] - pts[:, 4], axis=-1)
        + np.linalg.norm(pts[:, 6] - pts[:, 5], axis=-1)
    )
    scale = 0.86 / max(float(leg_l), 1e-4)
    pts *= scale

    def _norm(v: np.ndarray) -> np.ndarray:
        return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-8)

    hips = pts[:, 0]
    spine = pts[:, 7]
    neck = pts[:, 8]
    chest = 0.35 * spine + 0.65 * neck
    head = 0.45 * pts[:, 9] + 0.55 * pts[:, 10]

    l_sh, l_el, l_wr = pts[:, 11], pts[:, 12], pts[:, 13]
    r_sh, r_el, r_wr = pts[:, 14], pts[:, 15], pts[:, 16]
    l_ht = l_wr + _norm(l_wr - l_el) * 0.14
    r_ht = r_wr + _norm(r_wr - r_el) * 0.14

    l_hip, l_kn, l_ank = pts[:, 4], pts[:, 5], pts[:, 6]
    r_hip, r_kn, r_ank = pts[:, 1], pts[:, 2], pts[:, 3]

    # Forward foot direction per frame from pelvis left x world up
    pelvis_left = _norm(l_hip - r_hip)
    world_up = np.broadcast_to(np.array([0.0, 0.0, 1.0]), pelvis_left.shape)
    fwd = _norm(np.cross(pelvis_left, world_up))  # +X x +Z = -Y Forward!
    l_toe = l_ank + fwd * 0.15 + np.array([0.0, 0.0, -0.045])
    r_toe = r_ank + fwd * 0.15 + np.array([0.0, 0.0, -0.045])

    canon = {
        "Hips": hips, "Spine": spine, "Chest": chest, "Neck": neck, "Head": head,
        "ShoulderL": l_sh, "ElbowL": l_el, "WristL": l_wr, "HandTipL": l_ht,
        "ShoulderR": r_sh, "ElbowR": r_el, "WristR": r_wr, "HandTipR": r_ht,
        "HipL": l_hip, "KneeL": l_kn, "AnkleL": l_ank, "ToeL": l_toe,
        "HipR": r_hip, "KneeR": r_kn, "AnkleR": r_ank, "ToeR": r_toe,
    }

    # Ground floor to z = 0
    foot_z = np.minimum(
        np.minimum(canon["AnkleL"][:, 2] - 0.06, canon["AnkleR"][:, 2] - 0.06),
        np.minimum(canon["ToeL"][:, 2], canon["ToeR"][:, 2]),
    )
    z_floor = float(np.percentile(foot_z, 5.0))
    for k in canon:
        canon[k] = canon[k].copy()
        canon[k][:, 2] -= z_floor
    return canon


def run_video_to_motion3d(
    video_path: Optional[str],
    url: Optional[str],
    clip_name: str,
    out_motion_json: str,
    out_bvh: Optional[str] = None,
    start_sec: Optional[float] = None,
    end_sec: Optional[float] = None,
    in_place: bool = True,
    loop: bool = False,
    auto_cycle: bool = False,
    target_fps: int = 30,
) -> dict:
    from bvh_parser import export_canonical_to_bvh
    from motion_cleanup import (
        close_loop,
        extract_best_cycle,
        lock_stance_feet,
        sanitize_locomotion_corridor,
        save_motion_json,
        smooth_joints,
        stabilize_in_place,
    )

    t0 = time.perf_counter()
    foundry_dir = os.path.dirname(os.path.abspath(__file__))
    cache_mb = os.path.join(foundry_dir, "cache", "motionbert")
    cache_vid = os.path.join(foundry_dir, "cache", "videos")

    gpu_info = _register_torch_cuda_dlls()
    print(f"[AnimFoundry] Device: {gpu_info}")

    if url and not video_path:
        video_path = download_video_url(url, cache_vid, clip_name)
    if not video_path or not os.path.isfile(video_path):
        raise FileNotFoundError(f"Input video not found: {video_path}")

    frames, eff_fps, (w, h) = load_video_frames(
        video_path, start_sec=start_sec, end_sec=end_sec, target_fps=target_fps
    )
    print(f"[AnimFoundry] Loaded {len(frames)} frames ({w}x{h} @ {eff_fps:.1f} fps) from {os.path.basename(video_path)}")

    kpts_2d = extract_2d_keypoints_rtmlib(frames)
    x3d, mb_dev = lift_2d_to_3d_motionbert(kpts_2d, cache_mb)
    print(f"[AnimFoundry] MotionBERT 3D lifting complete on {mb_dev}: shape={x3d.shape}")

    joints = h36m17_to_canonical_wotb(x3d)
    joints = smooth_joints(joints, window=7, poly=2)
    if auto_cycle and len(frames) >= 36:
        joints = extract_best_cycle(joints, fps=int(round(eff_fps)))
    joints = stabilize_in_place(joints, in_place=in_place)
    joints = lock_stance_feet(joints)
    joints = sanitize_locomotion_corridor(joints, max_elbow_x=0.31, max_wrist_x=0.30, min_hand_sep=0.18)
    if loop:
        joints = close_loop(joints)

    fps_int = max(15, min(60, int(round(eff_fps))))
    meta = save_motion_json(
        joints=joints,
        fps=fps_int,
        loop=loop,
        clip_name=clip_name,
        source=f"video:{os.path.basename(video_path)}",
        out_path=out_motion_json,
    )
    if out_bvh:
        os.makedirs(os.path.dirname(os.path.abspath(out_bvh)), exist_ok=True)
        export_canonical_to_bvh(joints, fps=fps_int, out_path=out_bvh)
        meta["bvh_path"] = out_bvh

    meta["device"] = mb_dev
    meta["elapsed_sec"] = round(time.perf_counter() - t0, 2)
    print(f"[AnimFoundry] Exported {clip_name}: {meta}")
    return meta
