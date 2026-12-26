#!/usr/bin/env python3
"""
Automated Remote ComfyUI Direct3D-V3 3-Stage Geometry Refinement Runner (512 -> 1024 -> 1536 INT8).

Takes an existing coarse 3D mesh (.glb/.obj) + its crisp high-res front studio reference image,
uploads both to ComfyUI v0.50+ on gpu-desktop (via SSH tunnel 127.0.0.1:8188), runs the native
Direct3D-V3 3-stage voxel diffusion cascade (512 -> 1024 -> 1536 using 1.35 GB INT8 checkpoints),
and downloads the sharpened high-detail untextured .glb locally.

Usage:
  python tools/ai_3d_pipeline/run_desktop_direct3d_v3.py \
      --mesh tools/ai_3d_pipeline/raw/boy_protagonist_raw.glb \
      --image boy_apose_ref.jpg \
      --output tools/ai_3d_pipeline/refined/boy_protagonist_d3d.glb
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
    # Ensure crisp PNG upload
    tmp_png = img_path
    cleanup = False
    if not img_path.lower().endswith(".png"):
        tmp_png = os.path.join(os.path.dirname(os.path.abspath(img_path)), f"_tmp_{upload_name}")
        Image.open(img_path).convert("RGB").save(tmp_png, "PNG")
        cleanup = True
    try:
        boundary = "----AntigravityD3DV3Boundary99"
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
    """Stream local .glb/.obj directly into ComfyUI/input/3d/ on gpu-desktop via SSH stdin (Windows-safe)."""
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


def build_direct3d_v3_prompt(
    mesh_rel_path: str,
    image_name: str,
    prefix: str,
    seed: int = 2026,
    steps: int = 12,
    max_stage: int = 1536,
    target_tris: int = 180000,
) -> dict:
    """Build native ComfyUI v0.50 Direct3D-V3 refinement workflow (512 -> 1024 -> 1536 INT8)."""
    prompt: dict = {
        "1": {
            "class_type": "LoadImage",
            "inputs": {"image": image_name},
        },
        "2": {
            "class_type": "LoadBackgroundRemovalModel",
            "inputs": {"bg_removal_name": "birefnet_v2_dis5k_bf16.safetensors"},
        },
        "28": {
            "class_type": "RemoveBackground",
            "inputs": {
                "bg_removal_model": ["2", 0],
                "image": ["1", 0],
                "resolution": 1024,
            },
        },
        "4": {
            "class_type": "Load3DAdvanced",
            "inputs": {
                "model_file": mesh_rel_path,
                "viewport_state": "",
                "width": 1024,
                "height": 1024,
            },
        },
        "5": {
            "class_type": "Get3DComponents",
            "inputs": {"model_3d": ["4", 0]},
        },
        "6": {
            "class_type": "CLIPVisionLoader",
            "inputs": {"clip_name": "dino_v3_vit_h_bf16.safetensors"},
        },
        "10": {
            "class_type": "Direct3DV3Conditioning",
            "inputs": {
                "clip_vision": ["6", 0],
                "resolution": "512",
                "mesh": ["5", 0],
                "front_image": ["1", 0],
                "front_mask": ["28", 0],
            },
        },
        # Stage 1: 512^3
        "7": {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "direct3d_v3_512_int8_convrot.safetensors",
                "weight_dtype": "default",
            },
        },
        "11": {
            "class_type": "CFGOverride",
            "inputs": {
                "model": ["7", 0],
                "cfg": 4.0,
                "start_percent": 0.1,
                "end_percent": 0.9,
            },
        },
        "12": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["11", 0],
                "positive": ["10", 0],
                "negative": ["10", 1],
                "latent_image": ["10", 2],
                "seed": seed,
                "steps": steps,
                "cfg": 1.0,
                "sampler_name": "lcm",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
    }

    last_latent = ["12", 0]

    if max_stage >= 1024:
        prompt["8"] = {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "direct3d_v3_1024_int8_convrot.safetensors",
                "weight_dtype": "default",
            },
        }
        prompt["14"] = {
            "class_type": "CFGOverride",
            "inputs": {
                "model": ["8", 0],
                "cfg": 4.0,
                "start_percent": 0.1,
                "end_percent": 0.9,
            },
        }
        prompt["13"] = {
            "class_type": "Direct3DV3UpsampleStage",
            "inputs": {
                "positive": ["10", 0],
                "samples": ["12", 0],
                "resolution": "1024",
            },
        }
        prompt["15"] = {
            "class_type": "KSampler",
            "inputs": {
                "model": ["14", 0],
                "positive": ["13", 0],
                "negative": ["13", 1],
                "latent_image": ["13", 2],
                "seed": seed,
                "steps": steps,
                "cfg": 1.0,
                "sampler_name": "lcm",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        }
        last_latent = ["15", 0]

    if max_stage >= 1536:
        prompt["9"] = {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "direct3d_v3_1536_int8_convrot.safetensors",
                "weight_dtype": "default",
            },
        }
        prompt["25"] = {
            "class_type": "ModelAttentionBackend",
            "inputs": {
                "model": ["9", 0],
                "attention": "pytorch attention",
            },
        }
        prompt["17"] = {
            "class_type": "CFGOverride",
            "inputs": {
                "model": ["25", 0],
                "cfg": 4.0,
                "start_percent": 0.1,
                "end_percent": 0.9,
            },
        }
        prompt["16"] = {
            "class_type": "Direct3DV3UpsampleStage",
            "inputs": {
                "positive": ["13", 0],
                "samples": ["15", 0],
                "resolution": "1536",
            },
        }
        prompt["18"] = {
            "class_type": "KSampler",
            "inputs": {
                "model": ["17", 0],
                "positive": ["16", 0],
                "negative": ["16", 1],
                "latent_image": ["16", 2],
                "seed": seed,
                "steps": steps,
                "cfg": 1.0,
                "sampler_name": "lcm",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        }
        last_latent = ["18", 0]

    prompt["19"] = {
        "class_type": "Direct3DV3Decode",
        "inputs": {"samples": last_latent},
    }
    prompt["21"] = {
        "class_type": "DecimateMesh",
        "inputs": {
            "mesh": ["19", 0],
            "target_face_count": target_tris,
            "placement_mode": "midpoint",
        },
    }
    prompt["22"] = {
        "class_type": "SaveGLB",
        "inputs": {
            "mesh": ["21", 0],
            "filename_prefix": prefix,
        },
    }
    return prompt


def _reconcile_inputs_from_object_info(base_url: str, prompt: dict) -> dict:
    """Auto-adjust exact parameter names/defaults from live ComfyUI /object_info so API calls never mismatch."""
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
        # Map known aliases if ComfyUI schema uses slightly different key names
        cur = node["inputs"]
        if ctype == "LoadBackgroundRemovalModel" and "model_name" not in all_keys:
            for k in req:
                cur[k] = cur.pop("model_name")
                break
        if ctype == "Load3D" and "model_file" not in all_keys:
            for k in req:
                cur[k] = cur.pop("model_file")
                break
        if ctype == "ModelAttentionBackend" and "backend" not in all_keys:
            for k in req:
                if k != "model":
                    cur[k] = cur.pop("backend")
                    break
        if ctype == "DecimateMesh":
            if "target_face_count" not in all_keys:
                for k in all_keys:
                    if "face" in k or "count" in k or "target" in k:
                        cur[k] = cur.pop("target_face_count")
                        break
            if "method" not in all_keys:
                cur.pop("method", None)
        # Drop unknown keys not present in schema
        for k in list(cur.keys()):
            if k not in all_keys:
                cur.pop(k)
        # Fill any missing required scalar defaults
        for k, meta in req.items():
            if k not in cur and isinstance(meta, list) and len(meta) >= 2 and isinstance(meta[1], dict) and "default" in meta[1]:
                cur[k] = meta[1]["default"]
            elif k not in cur and isinstance(meta, list) and isinstance(meta[0], list) and meta[0]:
                cur[k] = meta[0][0]
    return prompt


def wait_and_download_glb(base_url: str, prompt_id: str, output_glb: str, timeout_s: int = 1200) -> str:
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        hist = http_json(f"{base_url}/history/{prompt_id}", timeout=30)
        if prompt_id in hist:
            entry = hist[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(f"ComfyUI Direct3D-V3 error: {json.dumps(status, indent=2)}")
            outputs = entry.get("outputs", {})
            for _nid, out in outputs.items():
                for key in ("3d", "meshes", "result", "files", "glbs"):
                    items = out.get(key)
                    if isinstance(items, list) and items:
                        item = items[0]
                        fname = item.get("filename") if isinstance(item, dict) else str(item)
                        sub = item.get("subfolder", "") if isinstance(item, dict) else ""
                        ftype = item.get("type", "output") if isinstance(item, dict) else "output"
                        q = urllib.parse.urlencode({"filename": fname, "subfolder": sub, "type": ftype})
                        dl_url = f"{base_url}/view?{q}"
                        os.makedirs(os.path.dirname(os.path.abspath(output_glb)), exist_ok=True)
                        urllib.request.urlretrieve(dl_url, output_glb)
                        return output_glb
                # Check any list value containing a .glb dict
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
            raise RuntimeError(f"Direct3D-V3 finished with no GLB output: {json.dumps(outputs, indent=2)}")
        time.sleep(3.0)
    raise TimeoutError(f"Direct3D-V3 timed out after {timeout_s}s")


def main() -> None:
    p = argparse.ArgumentParser(description="Run Direct3D-V3 geometry refinement on gpu-desktop ComfyUI.")
    p.add_argument("--mesh", required=True, help="Local coarse .glb/.obj path")
    p.add_argument("--image", required=True, help="Local crisp front reference image (.jpg/.png)")
    p.add_argument("--output", required=True, help="Local destination refined .glb path")
    p.add_argument("--url", default="http://127.0.0.1:8188", help="ComfyUI API base URL")
    p.add_argument("--seed", type=int, default=2026)
    p.add_argument("--steps", type=int, default=12)
    p.add_argument("--max-stage", type=int, choices=[512, 1024, 1536], default=1536)
    p.add_argument("--target-tris", type=int, default=160000)
    args = p.parse_args()

    slug = os.path.splitext(os.path.basename(args.output))[0]
    print(f"[D3DV3] Uploading mesh {args.mesh} to gpu-desktop input/3d/...", flush=True)
    mesh_rel = scp_mesh_to_desktop(args.mesh, f"{slug}_coarse.glb")

    print(f"[D3DV3] Uploading front reference {args.image}...", flush=True)
    img_name = upload_image(args.url, args.image, f"{slug}_front.png")

    prompt = build_direct3d_v3_prompt(
        mesh_rel_path=mesh_rel,
        image_name=img_name,
        prefix=f"3d/{slug}",
        seed=args.seed,
        steps=args.steps,
        max_stage=args.max_stage,
        target_tris=args.target_tris,
    )

    t0 = time.time()
    print(f"[D3DV3] Queueing Direct3D-V3 cascade (up to {args.max_stage}^3, steps={args.steps})...", flush=True)
    res = http_json(f"{args.url}/prompt", {"prompt": prompt, "client_id": f"d3dv3_{slug}"}, timeout=30)
    pid = res["prompt_id"]
    print(f"[D3DV3] Prompt queued: {pid}", flush=True)

    out_path = wait_and_download_glb(args.url, pid, args.output)
    sz_mb = os.path.getsize(out_path) / (1024 * 1024)
    print(f"[D3DV3] SUCCESS in {time.time() - t0:.1f}s -> {out_path} ({sz_mb:.2f} MB)", flush=True)


if __name__ == "__main__":
    main()
