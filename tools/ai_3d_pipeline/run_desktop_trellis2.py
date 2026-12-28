#!/usr/bin/env python3
"""
Automated Remote ComfyUI TRELLIS.2 Image-to-3D Runner (via docs/GPU_DESKTOP.md SSH tunnel).

Prepares a clean alpha-matted RGBA PNG from a white-background studio A-pose render
(using border flood-fill so internal white shirts/cravats are 100% preserved!),
uploads it to ComfyUI on gpu-desktop (default http://127.0.0.1:8188 via SSH tunnel),
queues the native ComfyUI v0.50+ TRELLIS.2 INT8 workflow, waits for completion,
and downloads the generated textured .glb locally.

Usage:
  python tools/ai_3d_pipeline/run_desktop_trellis2.py ^
      --image boy_apose_ref.jpg ^
      --output tools/ai_3d_pipeline/raw/boy_protagonist_raw.glb ^
      --seed 42
"""

from __future__ import annotations

import argparse
import io
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import deque

from PIL import Image


def flood_fill_white_bg_to_rgba(src_path: str, dst_png_path: str, threshold: int = 240, feather: int = 16) -> str:
    """Remove pure-white studio background using 4-connected border flood fill.
    Preserves internal white clothing (cream cravat, white linen shirt) 100%!
    """
    img = Image.open(src_path).convert("RGBA")
    w, h = img.size
    px = img.load()

    def is_bg(r: int, g: int, b: int) -> bool:
        return r >= threshold and g >= threshold and b >= threshold

    visited = bytearray(w * h)
    bg_mask = bytearray(w * h)
    q: deque[tuple[int, int]] = deque()

    # Seed from all 4 borders
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    bg_mask[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    bg_mask[idx] = 1
                    q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    r, g, b, _ = px[nx, ny]
                    if is_bg(r, g, b):
                        visited[idx] = 1
                        bg_mask[idx] = 1
                        q.append((nx, ny))

    # Apply alpha & 1px anti-fringe softening on foreground pixels bordering background
    soft_thresh = max(180, threshold - feather)
    for y in range(h):
        row_off = y * w
        for x in range(w):
            idx = row_off + x
            if bg_mask[idx]:
                px[x, y] = (0, 0, 0, 0)
            else:
                r, g, b, a = px[x, y]
                if r >= soft_thresh and g >= soft_thresh and b >= soft_thresh:
                    # Check if touching bg_mask
                    touches_bg = False
                    for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                        if 0 <= nx < w and 0 <= ny < h and bg_mask[ny * w + nx]:
                            touches_bg = True
                            break
                    if touches_bg:
                        lum = (r + g + b) // 3
                        new_a = max(0, min(255, int(255 * (threshold - lum) / max(1, threshold - soft_thresh))))
                        px[x, y] = (r, g, b, new_a)

    # Crop tightly with 5% padding onto pure black (#000000) 1024x1024 square (exact TRELLIS.2 DINOv3 input format!)
    bbox = img.getbbox()
    if bbox:
        cropped = img.crop(bbox)
        cw, ch = cropped.size
        side = int(max(cw, ch) * 1.06)
        canvas = Image.new("RGB", (side, side), (0, 0, 0))
        canvas.paste(cropped, ((side - cw) // 2, (side - ch) // 2), cropped)
        img = canvas.resize((1024, 1024), Image.LANCZOS)

    os.makedirs(os.path.dirname(os.path.abspath(dst_png_path)), exist_ok=True)
    img.save(dst_png_path, "PNG")
    return dst_png_path


def http_json(url: str, data: dict | None = None, timeout: int = 30) -> dict:
    req = urllib.request.Request(url)
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        req.add_header("Content-Type", "application/json")
        with urllib.request.urlopen(req, data=body, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8"))
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def upload_image(base_url: str, png_path: str) -> str:
    boundary = "----AntigravityComfyBoundary7MA4YWxkTrZu0gW"
    filename = os.path.basename(png_path)
    with open(png_path, "rb") as f:
        img_bytes = f.read()

    parts = [
        f"--{boundary}\r\n".encode(),
        f'Content-Disposition: form-data; name="image"; filename="{filename}"\r\n'.encode(),
        b"Content-Type: image/png\r\n\r\n",
        img_bytes,
        b"\r\n",
        f"--{boundary}\r\n".encode(),
        b'Content-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n',
        f"--{boundary}--\r\n".encode(),
    ]
    body = b"".join(parts)
    req = urllib.request.Request(f"{base_url}/upload/image", data=body, method="POST")
    req.add_header("Content-Type", f"multipart/form-data; boundary={boundary}")
    with urllib.request.urlopen(req, timeout=60) as resp:
        res = json.loads(resp.read().decode("utf-8"))
        return res["name"]


def build_trellis2_prompt(
    uploaded_filename: str,
    prefix: str,
    seed: int = 42,
    shape_res: int = 1024,
    tex_size: int = 1024,
    decimate_tris: int = 150000,
    clip_vision_name: str = "dino_v3_vit_l.safetensors",
) -> dict:
    """Build native ComfyUI v0.50+ TRELLIS.2 INT8 API workflow (8 GB VRAM tuned).
    Uses ComfyUI's native BiRefNet v2 + ImageCropToMask(pad_factor=1.0, grow_mask=2)
    and higher decimate budget so dark armor/scales never suffer Swiss-cheese cutouts.
    """
    return {
        "10": {
            "class_type": "LoadImage",
            "inputs": {"image": uploaded_filename, "upload": "image"},
        },
        "11": {
            "class_type": "LoadBackgroundRemovalModel",
            "inputs": {"bg_removal_name": "birefnet_v2_dis5k_bf16.safetensors"},
        },
        "12_bg": {
            "class_type": "RemoveBackground",
            "inputs": {
                "bg_removal_model": ["11", 0],
                "image": ["10", 0],
                "resolution": 1024,
            },
        },
        "13_crop": {
            "class_type": "ImageCropToMask",
            "inputs": {
                "images": ["10", 0],
                "masks": ["12_bg", 0],
                "width": 1024,
                "height": 1024,
                "pad_factor": 1.0,
                "grow_mask": 2,
                "background": "#000000",
            },
        },
        "15": {
            "class_type": "CLIPVisionLoader",
            "inputs": {"clip_name": clip_vision_name},
        },
        "40": {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "trellis_2_int8_convrot.safetensors",
                "weight_dtype": "default",
            },
        },
        "117": {
            "class_type": "VAELoader",
            "inputs": {"vae_name": "trellis_2_shape_vae_bf16.safetensors"},
        },
        "118": {
            "class_type": "VAELoader",
            "inputs": {"vae_name": "trellis_2_texture_vae_bf16.safetensors"},
        },
        "299": {
            "class_type": "Trellis2Conditioning",
            "inputs": {
                "clip_vision_model": ["15", 0],
                "image": ["13_crop", 0],
            },
        },
        # Stage 1: Coarse 32^3 Structure
        "199": {
            "class_type": "CFGOverride",
            "inputs": {"model": ["40", 0], "cfg": 1.0, "start_percent": 0.667, "end_percent": 1.0},
        },
        "125": {
            "class_type": "RescaleCFG",
            "inputs": {"model": ["199", 0], "multiplier": 0.7},
        },
        "108": {
            "class_type": "ModelSamplingSD3",
            "inputs": {"model": ["125", 0], "shift": 5.0},
        },
        "87": {
            "class_type": "EmptyTrellis2LatentStructure",
            "inputs": {"batch_size": 1},
        },
        "3": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["108", 0],
                "positive": ["299", 0],
                "negative": ["299", 1],
                "latent_image": ["87", 0],
                "seed": seed,
                "steps": 12,
                "cfg": 7.5,
                "sampler_name": "euler",
                "scheduler": "normal",
                "denoise": 1.0,
            },
        },
        "119": {
            "class_type": "VaeDecodeStructureTrellis2",
            "inputs": {"samples": ["3", 0], "vae": ["117", 0], "resolution": "32"},
        },
        # Stage 2: High-res Shape Latent
        "279": {
            "class_type": "CFGOverride",
            "inputs": {"model": ["40", 0], "cfg": 1.0, "start_percent": 0.769, "end_percent": 1.0},
        },
        "126": {
            "class_type": "RescaleCFG",
            "inputs": {"model": ["279", 0], "multiplier": 0.5},
        },
        "91": {
            "class_type": "Trellis2ShapeStage",
            "inputs": {
                "positive": ["299", 0],
                "negative": ["299", 1],
                "voxel": ["119", 0],
            },
        },
        "18": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["126", 0],
                "positive": ["91", 0],
                "negative": ["91", 1],
                "latent_image": ["91", 2],
                "seed": seed + 1,
                "steps": 16,
                "cfg": 7.5,
                "sampler_name": "euler",
                "scheduler": "normal",
                "denoise": 1.0,
            },
        },
        "94": {
            "class_type": "Trellis2UpsampleStage",
            "inputs": {
                "positive": ["91", 0],
                "negative": ["91", 1],
                "shape_latent": ["18", 0],
                "vae": ["117", 0],
                "target_resolution": shape_res,
            },
        },
        "23": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["126", 0],
                "positive": ["94", 0],
                "negative": ["94", 1],
                "latent_image": ["94", 2],
                "seed": seed + 2,
                "steps": 12,
                "cfg": 7.5,
                "sampler_name": "euler",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
        "92": {
            "class_type": "VaeDecodeShapeTrellis",
            "inputs": {"samples": ["23", 0], "vae": ["117", 0]},
        },
        # Stage 3: PBR Texture Latent
        "98": {
            "class_type": "Trellis2TextureStage",
            "inputs": {
                "positive": ["94", 0],
                "negative": ["94", 1],
                "shape_latent": ["23", 0],
            },
        },
        "12": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["126", 0],
                "positive": ["98", 0],
                "negative": ["98", 1],
                "latent_image": ["98", 2],
                "seed": seed + 3,
                "steps": 12,
                "cfg": 1.0,
                "sampler_name": "euler",
                "scheduler": "normal",
                "denoise": 1.0,
            },
        },
        "93": {
            "class_type": "VaeDecodeTextureTrellis",
            "inputs": {
                "samples": ["12", 0],
                "vae": ["118", 0],
                "shape_subdivides": ["92", 1],
            },
        },
        # Stage 4: Decimate, UV unwrap, Bake PBR textures & Save GLB
        "186": {
            "class_type": "DecimateMesh",
            "inputs": {
                "mesh": ["92", 0],
                "target_face_count": decimate_tris,
                "placement_mode": "midpoint",
            },
        },
        "238": {
            "class_type": "MeshSmoothNormals",
            "inputs": {"mesh": ["186", 0], "crease_angle": 180.0},
        },
        "196": {
            "class_type": "UnwrapMesh",
            "inputs": {
                "mesh": ["238", 0],
                "segmenter": "pec",
                "resolution": tex_size,
                "padding": 1,
                "weld_distance": 0.0002,
            },
        },
        "147": {
            "class_type": "BakeTextureFromVoxel",
            "inputs": {
                "mesh": ["196", 0],
                "voxel_colors": ["93", 0],
                "reference_mesh": ["92", 0],
                "texture_size": tex_size,
            },
        },
        "210": {
            "class_type": "ApplyTextureToMesh",
            "inputs": {
                "mesh": ["196", 0],
                "base_color": ["147", 0],
                "metallic": ["147", 1],
                "roughness": ["147", 2],
            },
        },
        "322": {
            "class_type": "SaveGLB",
            "inputs": {
                "mesh": ["210", 0],
                "filename_prefix": f"3d/{prefix}",
            },
        },
    }


def main() -> None:
    p = argparse.ArgumentParser(description="Run ComfyUI TRELLIS.2 on gpu-desktop via SSH tunnel.")
    p.add_argument("--image", required=True, help="Input studio A-pose image (.jpg/.png)")
    p.add_argument("--output", required=True, help="Local destination .glb path")
    p.add_argument("--server", default="http://127.0.0.1:8188", help="ComfyUI server URL")
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--shape-res", type=int, default=1024, help="TRELLIS.2 shape resolution (1024 or 1536)")
    p.add_argument("--tex-size", type=int, default=1024, help="PBR texture resolution")
    p.add_argument("--decimate-tris", type=int, default=150000, help="DecimateMesh target face count (default: 150000)")
    p.add_argument("--inspect-nodes", action="store_true", help="Print /object_info for TRELLIS.2 nodes and exit")
    args = p.parse_args()

    if args.inspect_nodes:
        for node_name in (
            "Trellis2Conditioning", "Trellis2UpsampleStage", "DecimateMesh",
            "UnwrapMesh", "BakeTextureFromVoxel", "ApplyTextureToMesh",
            "MeshToFile3D", "Save3DAdvanced", "ImageCropToMask",
        ):
            try:
                info = http_json(f"{args.server}/object_info/{node_name}")
                inp = info.get(node_name, {}).get("input", {})
                print(f"=== {node_name} ===")
                print("  required:", list(inp.get("required", {}).keys()))
                print("  optional:", list(inp.get("optional", {}).keys()))
            except Exception as e:
                print(f"=== {node_name} === ERROR: {e}")
        return

    slug = os.path.splitext(os.path.basename(args.output))[0]
    tmp_src_png = os.path.join(os.path.dirname(os.path.abspath(args.output)), f"{slug}_src.png")
    os.makedirs(os.path.dirname(os.path.abspath(tmp_src_png)), exist_ok=True)
    Image.open(args.image).convert("RGB").save(tmp_src_png, "PNG")
    print(f"[TRELLIS2] Uploading crisp RGB source {tmp_src_png} to {args.server} ...")
    uploaded = upload_image(args.server, tmp_src_png)
    print(f"[TRELLIS2] Uploaded as: {uploaded}")

    prompt = build_trellis2_prompt(
        uploaded_filename=uploaded,
        prefix=slug,
        seed=args.seed,
        shape_res=args.shape_res,
        tex_size=args.tex_size,
        decimate_tris=args.decimate_tris,
    )
    print(f"[TRELLIS2] Queueing prompt (shape_res={args.shape_res}, tex={args.tex_size}, seed={args.seed})...")
    try:
        resp = http_json(f"{args.server}/prompt", {"prompt": prompt})
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="replace")
        print(f"[TRELLIS2] HTTP {e.code} validation error:\n{err_body}", file=sys.stderr)
        sys.exit(1)

    pid = resp["prompt_id"]
    print(f"[TRELLIS2] Queued prompt_id={pid}. Waiting for RTX 3070 Ti inference...")

    t0 = time.time()
    out_info = None
    while True:
        time.sleep(3.0)
        hist = http_json(f"{args.server}/history/{pid}")
        if pid in hist:
            entry = hist[pid]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                print(f"[TRELLIS2] Execution ERROR: {json.dumps(status, indent=2)}", file=sys.stderr)
                sys.exit(1)
            outputs = entry.get("outputs", {})
            for nid, odict in outputs.items():
                for k, v in odict.items():
                    if isinstance(v, list) and v and isinstance(v[0], dict) and "filename" in v[0]:
                        if str(v[0]["filename"]).lower().endswith((".glb", ".gltf", ".obj")):
                            out_info = v[0]
                            break
            if out_info:
                break
        elapsed = int(time.time() - t0)
        if elapsed % 15 == 0:
            print(f"[TRELLIS2] Still running ({elapsed}s)...")
        if elapsed > 900:
            print("[TRELLIS2] Timeout after 900s!", file=sys.stderr)
            sys.exit(1)

    print(f"[TRELLIS2] Finished in {int(time.time() - t0)}s! Downloading {out_info}...")
    qs = urllib.parse.urlencode({
        "filename": out_info["filename"],
        "subfolder": out_info.get("subfolder", ""),
        "type": out_info.get("type", "output"),
    })
    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    urllib.request.urlretrieve(f"{args.server}/view?{qs}", args.output)
    sz = os.path.getsize(args.output)
    print(f"[TRELLIS2] Saved {args.output} ({sz/1024:.1f} KB)")


if __name__ == "__main__":
    main()
