#!/usr/bin/env python3
"""
Automated Remote ComfyUI UltraTex Multi-View 2K PBR Re-Texturing Runner (FLUX.2 Klein 9B INT8).

Takes a clean, watertight, UV-unwrapped untextured .glb mesh + its crisp high-res front
reference image, renders 6 canonical world-normal views (4 side + top + bottom) via
ComfyUI v0.50 native UltraTex nodes on gpu-desktop (RTX 3070 Ti + DynamicVRAM), generates
multi-view consistent Albedo and Metallic/Roughness PBR maps, bakes them cleanly onto the
mesh's EXISTING UVs, and downloads the textured .glb locally.

Note: FLUX.2 Klein 9B weights carry a non-commercial license from Black Forest Labs; verify
licensing before commercial distribution.

Usage:
  python tools/ai_3d_pipeline/run_desktop_ultratex.py \
      --mesh tools/ai_3d_pipeline/cleaned/boy_protagonist_clean_uv.glb \
      --image boy_apose_ref.jpg \
      --output tools/ai_3d_pipeline/textured/boy_protagonist_utx.glb
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image


def http_json(url: str, data: dict | None = None, timeout: int = 30) -> dict:
    req = urllib.request.Request(url)
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, data=body, timeout=timeout) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"HTTP {e.code} on {url}: {err_body}") from e
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def upload_image(base_url: str, img_path: str, upload_name: str) -> str:
    tmp_png = img_path
    cleanup = False
    if not img_path.lower().endswith(".png"):
        tmp_png = os.path.join(os.path.dirname(os.path.abspath(img_path)), f"_tmp_{upload_name}")
        Image.open(img_path).convert("RGB").save(tmp_png, "PNG")
        cleanup = True
    try:
        boundary = "----AntigravityUltraTexBoundary88"
        with open(tmp_png, "rb") as f:
            img_bytes = f.read()
        parts = [
            f"--{boundary}\r\n".encode(),
            f'Content-Disposition: form-data; name="image"; filename="{upload_name}"\r\n'.encode(),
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
    finally:
        if cleanup and os.path.exists(tmp_png):
            os.remove(tmp_png)


def scp_mesh_to_desktop(local_mesh: str, remote_name: str, ssh_host: str = "gpu-desktop") -> str:
    remote_path = f"D:/AI/ComfyUI_windows_portable/ComfyUI/input/3d/{remote_name}"
    py_cmd = (
        f"import os, sys; os.makedirs(os.path.dirname('{remote_path}'), exist_ok=True); "
        f"open('{remote_path}', 'wb').write(sys.stdin.buffer.read())"
    )
    with open(local_mesh, "rb") as f:
        data = f.read()
    subprocess.run(
        ["ssh", "-o", "BatchMode=yes", ssh_host, f'D:\\AI\\ComfyUI_windows_portable\\python_embeded\\python.exe -c "{py_cmd}"'],
        input=data,
        check=True,
    )
    return f"3d/{remote_name}"


def build_ultratex_prompt(
    mesh_rel_path: str,
    image_name: str,
    prefix: str,
    view_res: int = 1024,
    tex_res: int = 2048,
    albedo_steps: int = 4,
    mr_steps: int = 8,
    seed: int = 1,
    left_image_name: str = "",
    right_image_name: str = "",
    back_image_name: str = "",
) -> dict:
    """Build native ComfyUI v0.50 UltraTex 6-view PBR texturing workflow (supports multi-view references!)."""
    prompt: dict = {
        "1": {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "flux-2-klein-base-9b_int8_convrot.safetensors",
                "weight_dtype": "default",
            },
        },
        "3": {
            "class_type": "BlockSparseAttention",
            "inputs": {
                "model": ["1", 0],
                "selection": "sla",
                "selection.keep_percent": 20.0,
                "start_percent": 0.0,
                "end_percent": 1.0,
                "dense_blocks": "",
                "min_tokens": 12288,
                "extra_tokens": 256,
                "sink_conditioning": "exact_kv_and_rows",
                "verbose": False,
            },
        },
        "105": {
            "class_type": "LoraLoaderModelOnly",
            "inputs": {
                "model": ["3", 0],
                "lora_name": "flux-2-klein-9b_distill_lora_avg_rank_345_bf16.safetensors",
                "strength_model": 0.5,
            },
        },
        "4": {
            "class_type": "LoraLoaderModelOnly",
            "inputs": {
                "model": ["105", 0],
                "lora_name": "ultratex_flux2_klein_9b_albedo_lora_bf16.safetensors",
                "strength_model": 1.0,
            },
        },
        "5": {
            "class_type": "LoraLoaderModelOnly",
            "inputs": {
                "model": ["3", 0],
                "lora_name": "ultratex_flux2_klein_9b_metallic_roughness_lora_bf16.safetensors",
                "strength_model": 1.0,
            },
        },
        "7": {
            "class_type": "ConditioningLoader",
            "inputs": {"conditioning_name": "flux-2-klein-9b_empty_prompt.safetensors"},
        },
        "8": {
            "class_type": "VAELoader",
            "inputs": {"vae_name": "ultratex_flux2_vae_fp32.safetensors"},
        },
        "234": {
            "class_type": "Load3DAdvanced",
            "inputs": {
                "model_file": mesh_rel_path,
                "viewport_state": "",
                "width": view_res,
                "height": view_res,
            },
        },
        "11": {
            "class_type": "Get3DComponents",
            "inputs": {"model_3d": ["234", 0]},
        },
        # Connect mesh directly into CreateCameraOrbit -> auto-frames +Z front + 4 sides + top & bottom (6 views)!
        "18": {
            "class_type": "CreateCameraOrbit",
            "inputs": {
                "camera_info": ["11", 0],
                "count": 4,
                "yaw": 360.0,
                "pitch": 0.0,
                "poles": "top and bottom",
            },
        },
        "13": {
            "class_type": "RenderMesh",
            "inputs": {
                "mesh": ["11", 0],
                "camera_info": ["18", 0],
                "mode": "world normal",
                "width": view_res,
                "height": view_res,
                "background": "#ffffff",
            },
        },
        "14": {
            "class_type": "LoadImage",
            "inputs": {"image": image_name},
        },
        "242": {
            "class_type": "ResizeAndPadImage",
            "inputs": {
                "image": ["14", 0],
                "target_width": view_res,
                "target_height": view_res,
                "padding_color": "white",
                "interpolation": "area",
            },
        },
        "201": {
            "class_type": "LoadBackgroundRemovalModel",
            "inputs": {"bg_removal_name": "birefnet.safetensors"},
        },
        "200": {
            "class_type": "RemoveBackground",
            "inputs": {
                "bg_removal_model": ["201", 0],
                "image": ["242", 0],
            },
        },
        "16": {
            "class_type": "UltraTexConditioning",
            "inputs": {
                "conditioning": ["7", 0],
                "vae": ["8", 0],
                "normals": ["13", 0],
                "masks": ["13", 1],
                "reference": ["242", 0],
                "reference_mask": ["200", 0],
                "extra_views": "off",
            },
        },
        "17": {
            "class_type": "EmptyFlux2LatentImage",
            "inputs": {
                "width": view_res,
                "height": view_res,
                "batch_size": 6,
            },
        },
        # Pass A: 6-view Albedo generation + UV Bake
        "20": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["4", 0],
                "positive": ["16", 0],
                "negative": ["16", 0],
                "latent_image": ["17", 0],
                "seed": seed,
                "steps": albedo_steps,
                "cfg": 1.0,
                "sampler_name": "euler",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
        "21": {
            "class_type": "VAEDecode",
            "inputs": {"samples": ["20", 0], "vae": ["8", 0]},
        },
        "22": {
            "class_type": "BakeTextureFromViews",
            "inputs": {
                "mesh": ["11", 0],
                "images": ["21", 0],
                "camera_info": ["18", 0],
                "resolution": tex_res,
                "blend_exponent": 4.0,
                "fill_unseen": True,
            },
        },
        # Pass B: 6-view Metallic/Roughness generation + UV Bake
        "60": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["5", 0],
                "positive": ["16", 0],
                "negative": ["16", 0],
                "latent_image": ["17", 0],
                "seed": seed + 3,
                "steps": mr_steps,
                "cfg": 1.0,
                "sampler_name": "euler",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
        "61": {
            "class_type": "VAEDecode",
            "inputs": {"samples": ["60", 0], "vae": ["8", 0]},
        },
        "62": {
            "class_type": "BakeTextureFromViews",
            "inputs": {
                "mesh": ["11", 0],
                "images": ["61", 0],
                "camera_info": ["18", 0],
                "resolution": tex_res,
                "blend_exponent": 4.0,
                "fill_unseen": True,
            },
        },
        "223": {
            "class_type": "SplitImageChannels",
            "inputs": {"image": ["62", 0]},
        },
        "80": {
            "class_type": "ApplyTextureToMesh",
            "inputs": {
                "mesh": ["11", 0],
                "base_color": ["22", 0],
                "metallic": ["223", 2],
                "roughness": ["223", 1],
            },
        },
        "81": {
            "class_type": "SaveGLB",
            "inputs": {
                "mesh": ["80", 0],
                "filename_prefix": prefix,
            },
        },
    }

    # Wire optional multi-view extra reference images (left / right / back) into UltraTexConditioning!
    extra_map = [
        ("right", right_image_name, "301", "302"),
        ("back", back_image_name, "303", "304"),
        ("left", left_image_name, "305", "306"),
    ]
    any_extra = any(bool(name) for _, name, _, _ in extra_map)
    if any_extra:
        prompt["16"]["inputs"]["extra_views"] = "on"
        for view_key, img_fname, load_id, pad_id in extra_map:
            if not img_fname:
                continue
            prompt[load_id] = {
                "class_type": "LoadImage",
                "inputs": {"image": img_fname},
            }
            prompt[pad_id] = {
                "class_type": "ResizeAndPadImage",
                "inputs": {
                    "image": [load_id, 0],
                    "target_width": view_res,
                    "target_height": view_res,
                    "padding_color": "white",
                    "interpolation": "area",
                },
            }
            prompt["16"]["inputs"][f"extra_views.{view_key}"] = [pad_id, 0]

    return prompt


def _reconcile_inputs_from_object_info(base_url: str, prompt: dict) -> dict:
    """Auto-align exact node input names/defaults against live ComfyUI /object_info."""
    for nid, node in prompt.items():
        ctype = node["class_type"]
        try:
            info = http_json(f"{base_url}/object_info/{urllib.parse.quote(ctype)}", timeout=15)
        except Exception:
            continue
        spec = info.get(ctype, {}).get("input", {})
        req = spec.get("required", {})
        opt = spec.get("optional", {})
        all_keys = {**req, **opt}
        cur = node["inputs"]

        # Map single-input loaders whose parameter name may differ across ComfyUI versions
        for old_k in list(cur.keys()):
            if old_k not in all_keys:
                val = cur.pop(old_k)
                # Try heuristic match in required/optional keys
                matched = None
                for k in all_keys:
                    if k not in cur and (old_k.split("_")[0] in k or k.split("_")[0] in old_k):
                        matched = k
                        break
                if matched is None and len(req) == 1:
                    only_k = next(iter(req.keys()))
                    if only_k not in cur:
                        matched = only_k
                if matched is not None:
                    cur[matched] = val

        # Populate missing required defaults
        for k, meta in req.items():
            if k not in cur:
                if isinstance(meta, list) and len(meta) >= 2 and isinstance(meta[1], dict) and "default" in meta[1]:
                    cur[k] = meta[1]["default"]
                elif isinstance(meta, list) and isinstance(meta[0], list) and meta[0]:
                    cur[k] = meta[0][0]
    return prompt


def wait_and_download_glb(base_url: str, prompt_id: str, output_glb: str, timeout_s: int = 1800) -> str:
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        hist = http_json(f"{base_url}/history/{prompt_id}", timeout=30)
        if prompt_id in hist:
            entry = hist[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(f"ComfyUI UltraTex error: {json.dumps(status, indent=2)}")
            outputs = entry.get("outputs", {})
            for _nid, out in outputs.items():
                for _k, items in out.items():
                    if isinstance(items, list):
                        for item in items:
                            if isinstance(item, dict) and str(item.get("filename", "")).lower().endswith(".glb"):
                                q = urllib.parse.urlencode({
                                    "filename": item["filename"],
                                    "subfolder": item.get("subfolder", ""),
                                    "type": item.get("type", "output"),
                                })
                                os.makedirs(os.path.dirname(os.path.abspath(output_glb)), exist_ok=True)
                                urllib.request.urlretrieve(f"{base_url}/view?{q}", output_glb)
                                return output_glb
            raise RuntimeError(f"UltraTex finished with no GLB output: {json.dumps(outputs, indent=2)}")
        time.sleep(3.0)
    raise TimeoutError(f"UltraTex timed out after {timeout_s}s")


def main() -> None:
    p = argparse.ArgumentParser(description="Run UltraTex 6-view 2K PBR re-texturing on gpu-desktop ComfyUI.")
    p.add_argument("--mesh", required=True, help="Clean UV-unwrapped .glb path")
    p.add_argument("--image", required=True, help="Crisp front reference image (.jpg/.png)")
    p.add_argument("--left-image", default="", help="Optional left-side 90 deg studio reference")
    p.add_argument("--right-image", default="", help="Optional right-side 90 deg studio reference")
    p.add_argument("--back-image", default="", help="Optional back 180 deg studio reference")
    p.add_argument("--output", required=True, help="Output textured .glb path")
    p.add_argument("--url", default="http://127.0.0.1:8188")
    p.add_argument("--view-res", type=int, default=1024, help="Multi-view render & latent size (1024 recommended for 8GB VRAM)")
    p.add_argument("--tex-res", type=int, default=2048, help="Final baked UV texture size (default: 2048)")
    p.add_argument("--albedo-steps", type=int, default=4)
    p.add_argument("--mr-steps", type=int, default=8)
    p.add_argument("--seed", type=int, default=1)
    args = p.parse_args()

    slug = os.path.splitext(os.path.basename(args.output))[0]
    print(f"[UTX] Uploading UV-unwrapped mesh {args.mesh} to gpu-desktop input/3d/...", flush=True)
    mesh_rel = scp_mesh_to_desktop(args.mesh, f"{slug}_uv.glb")

    print(f"[UTX] Uploading front reference image {args.image}...", flush=True)
    img_name = upload_image(args.url, args.image, f"{slug}_ref.png")
    left_name = upload_image(args.url, args.left_image, f"{slug}_left.png") if args.left_image else ""
    right_name = upload_image(args.url, args.right_image, f"{slug}_right.png") if args.right_image else ""
    back_name = upload_image(args.url, args.back_image, f"{slug}_back.png") if args.back_image else ""
    if any((left_name, right_name, back_name)):
        print(f"[UTX] Multi-view extra references enabled: left={bool(left_name)}, right={bool(right_name)}, back={bool(back_name)}", flush=True)

    prompt = build_ultratex_prompt(
        mesh_rel_path=mesh_rel,
        image_name=img_name,
        prefix=f"3d/{slug}",
        view_res=args.view_res,
        tex_res=args.tex_res,
        albedo_steps=args.albedo_steps,
        mr_steps=args.mr_steps,
        seed=args.seed,
        left_image_name=left_name,
        right_image_name=right_name,
        back_image_name=back_name,
    )

    t0 = time.time()
    print(f"[UTX] Queueing UltraTex ({args.view_res}px x 6 views -> {args.tex_res}px PBR bake)...", flush=True)
    res = http_json(f"{args.url}/prompt", {"prompt": prompt, "client_id": f"utx_{slug}"}, timeout=30)
    pid = res["prompt_id"]
    print(f"[UTX] Prompt queued: {pid}", flush=True)

    out_path = wait_and_download_glb(args.url, pid, args.output)
    sz_mb = os.path.getsize(out_path) / (1024 * 1024)
    print(f"[UTX] SUCCESS in {time.time() - t0:.1f}s -> {out_path} ({sz_mb:.2f} MB)", flush=True)


if __name__ == "__main__":
    main()
