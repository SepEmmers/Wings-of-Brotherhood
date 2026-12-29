#!/usr/bin/env python3
"""
Repeatable Boy-Quality Hero Human 3D Asset Pipeline (Wings of the Brotherhood — Godot 4.3).

Codifies the EXACT 6-stage workflow that produced the 88/100 live in-Godot Boy Protagonist
and applies it identically to any human character in `data/ai_3d_humans.json`:

  Stage 1 (GPU): TRELLIS.2 coarse base (`run_desktop_trellis2.py`, BiRefNet v2 + CropToMask)
  Stage 2 (GPU): Direct3D-V3 3-stage voxel sculpt (`run_desktop_direct3d_v3.py`, 512->1024->1536)
  Stage 3 (CPU): 2.2mm detail-preserving watertight UV prep (`blender_prep_d3d_for_ultratex.py`, NO hand-swap!)
  Stage 4 (GPU): 4-View Multi-View UltraTex 2K PBR (`run_desktop_ultratex.py`, Front + Left + Right + Back)
  Stage 5 (CPU): World-harmonized Cycles-AO + ORM PBR polish (`polish_character_pbr.py --profile <role> --bake-ao`)
  Stage 6 (CPU): UV-welded 100% Bone-Heat 20-bone rig + relaxed asymmetric Idle + 25 NLA clips
                 (`blender_rig_ai_character.py --skip-retopo`)

Usage:
  # Check which stages are cached vs. ready for GPU on all 4 humans:
  python tools/ai_3d_pipeline/build_hero_human.py --status

  # Run full 6-stage upgrade on all NPCs once gpu-desktop ComfyUI tunnel (127.0.0.1:8188) is up:
  python tools/ai_3d_pipeline/build_hero_human.py --slug villager_mentor town_woman town_guard

  # Re-run local lookdev + rigging only (Stages 5-6, zero GPU required):
  python tools/ai_3d_pipeline/build_hero_human.py --slug boy_protagonist --local-only --force-local
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.request

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST_PATH = os.path.join(REPO_ROOT, "data", "ai_3d_humans.json")


def is_valid_glb(path: str, min_bytes: int = 80_000) -> bool:
    return os.path.isfile(path) and os.path.getsize(path) >= min_bytes


def resolve_ref(art_dir: str, rel_or_abs: str) -> str:
    if not rel_or_abs:
        return ""
    if os.path.isabs(rel_or_abs):
        return rel_or_abs if os.path.isfile(rel_or_abs) else ""
    p = os.path.join(art_dir, rel_or_abs)
    return p if os.path.isfile(p) else ""


def check_comfyui(url: str) -> bool:
    try:
        with urllib.request.urlopen(url.rstrip("/") + "/system_stats", timeout=3) as resp:
            return resp.status == 200
    except Exception:
        return False


def run_step(cmd: list[str], label: str) -> bool:
    print(f"\n=== [{label}] ===", flush=True)
    print("CMD:", " ".join(cmd), flush=True)
    res = subprocess.run(cmd, cwd=REPO_ROOT)
    if res.returncode != 0:
        print(f"[ERROR] {label} failed with exit code {res.returncode}", flush=True)
        return False
    return True


def print_status(manifest: dict, comfy_url: str) -> None:
    art_dir = manifest["artifact_dir"]
    gpu_up = check_comfyui(comfy_url)
    print(f"ComfyUI ({comfy_url}): {'ONLINE' if gpu_up else 'OFFLINE'}")
    print(f"Manifest: {MANIFEST_PATH}\n")
    for slug, cfg in manifest["characters"].items():
        refs = cfg["refs"]
        ref_flags = [k for k in ("front", "left", "right", "back") if resolve_ref(art_dir, refs.get(k, ""))]
        outs = cfg["outputs"]
        stages = []
        for st_name in ("raw", "d3d", "uv", "utx", "lookdev", "rigged"):
            p = os.path.join(REPO_ROOT, outs[st_name])
            mark = "OK" if is_valid_glb(p) else "--"
            stages.append(f"{st_name}:{mark}")
        print(f"  {slug:<18} H={cfg['height']:.2f}m | refs=[{','.join(ref_flags)}] | {' '.join(stages)}")


def build_character(
    slug: str,
    cfg: dict,
    art_dir: str,
    blender_exe: str,
    comfy_url: str,
    local_only: bool,
    force_local: bool,
    force_gpu: bool,
    max_d3d_stage: int,
    qa_samples: int,
) -> bool:
    outs = {k: os.path.join(REPO_ROOT, v) for k, v in cfg["outputs"].items()}
    for p in outs.values():
        os.makedirs(os.path.dirname(p), exist_ok=True)

    front_ref = resolve_ref(art_dir, cfg["refs"].get("front", ""))
    left_ref = resolve_ref(art_dir, cfg["refs"].get("left", ""))
    right_ref = resolve_ref(art_dir, cfg["refs"].get("right", ""))
    back_ref = resolve_ref(art_dir, cfg["refs"].get("back", ""))
    if not front_ref and not local_only:
        print(f"[ERROR] Missing front reference for {slug}", flush=True)
        return False

    # Stages 1, 2, 4 require remote ComfyUI on gpu-desktop
    if not local_only:
        if not check_comfyui(comfy_url):
            print(
                f"[BLOCKED] ComfyUI not reachable at {comfy_url}. Start ComfyUI on gpu-desktop "
                f"and open SSH tunnel (`ssh -N -L 8188:127.0.0.1:8188 gpu-desktop`), or pass `--local-only`.",
                flush=True,
            )
            return False

        # Stage 1: TRELLIS.2 Coarse Base (BiRefNet v2 + CropToMask)
        if force_gpu or not is_valid_glb(outs["raw"]):
            if not run_step([
                sys.executable, "tools/ai_3d_pipeline/run_desktop_trellis2.py",
                "--image", front_ref,
                "--output", outs["raw"],
                "--server", comfy_url,
            ], f"Stage 1 TRELLIS.2 ({slug})"):
                return False

        # Stage 2: Direct3D-V3 3-Stage Pixar Sculpt Refinement
        if force_gpu or not is_valid_glb(outs["d3d"]):
            cmd = [
                sys.executable, "tools/ai_3d_pipeline/run_desktop_direct3d_v3.py",
                "--mesh", outs["raw"],
                "--image", front_ref,
                "--output", outs["d3d"],
                "--max-stage", str(max_d3d_stage),
                "--url", comfy_url,
            ]
            if not run_step(cmd, f"Stage 2 Direct3D-V3 ({slug})"):
                return False

        # Stage 3: Fine 2.2mm Watertight Manifold Prep & Clean Smart UV (NO hand-swap!)
        if force_gpu or force_local or not is_valid_glb(outs["uv"]):
            if not run_step([
                blender_exe, "--background", "--python", "tools/ai_3d_pipeline/blender_prep_d3d_for_ultratex.py", "--",
                "--input", outs["d3d"],
                "--output", outs["uv"],
                "--height", str(cfg["height"]),
                "--fine-voxel", str(cfg.get("fine_voxel", 0.0022)),
                "--target-tris", str(cfg.get("target_tris", 32000)),
            ], f"Stage 3 Watertight 2.2mm UV Prep ({slug})"):
                return False

        # Stage 4: 4-View Multi-View UltraTex 2K Re-Texturing
        if force_gpu or not is_valid_glb(outs["utx"]):
            cmd = [
                sys.executable, "tools/ai_3d_pipeline/run_desktop_ultratex.py",
                "--mesh", outs["uv"],
                "--image", front_ref,
                "--output", outs["utx"],
                "--url", comfy_url,
            ]
            if left_ref:
                cmd.extend(["--left-image", left_ref])
            if right_ref:
                cmd.extend(["--right-image", right_ref])
            if back_ref:
                cmd.extend(["--back-image", back_ref])
            if not run_step(cmd, f"Stage 4 Multi-View UltraTex 2K ({slug})"):
                return False

    # Stage 5: World-Harmonized Cycles-AO + Calibrated ORM Lookdev
    if not is_valid_glb(outs["utx"]):
        print(f"[SKIP] {slug} has no UltraTex 2K mesh yet ({outs['utx']}); run with GPU online first.", flush=True)
        return False

    qa_pbr_dir = os.path.join(REPO_ROOT, "tools", "ai_3d_pipeline", "qa", f"{slug}_hero_pbr")
    if force_local or force_gpu or not is_valid_glb(outs["lookdev"]):
        if not run_step([
            blender_exe, "--background", "--python", "tools/ai_3d_pipeline/polish_character_pbr.py", "--",
            "--input", outs["utx"],
            "--output", outs["lookdev"],
            "--height", str(cfg["height"]),
            "--profile", cfg.get("profile", "generic"),
            "--bake-ao",
            "--debug-dir", qa_pbr_dir,
            "--samples", str(qa_samples),
        ], f"Stage 5 Cycles-AO World-Harmonized PBR ({slug})"):
            return False

    # Stage 6: UV-Welded 100% Bone-Heat 20-Bone Rig + Relaxed Asymmetric Idle + 25 NLA Clips
    qa_rig_prefix = os.path.join(REPO_ROOT, "tools", "ai_3d_pipeline", "qa", f"{slug}_hero_rig", slug)
    if not run_step([
        blender_exe, "--background", "--python", "tools/ai_3d_pipeline/blender_rig_ai_character.py", "--",
        "--input", outs["lookdev"],
        "--output", outs["rigged"],
        "--role", cfg["role"],
        "--height", str(cfg["height"]),
        "--skip-retopo",
        "--target-tris", "0",
        "--qa-render", qa_rig_prefix,
    ], f"Stage 6 100% Bone-Heat Auto-Rig ({slug})"):
        return False

    print(f"\n[DONE] Hero human ready for Godot: {outs['rigged']}", flush=True)
    return True


def main() -> None:
    p = argparse.ArgumentParser(description="Repeatable Boy-quality 6-stage Hero Human 3D pipeline.")
    p.add_argument("--slug", nargs="*", default=[], help="Character slug(s) from data/ai_3d_humans.json")
    p.add_argument("--all", action="store_true", help="Process all characters in manifest")
    p.add_argument("--status", action="store_true", help="Show stage status & ComfyUI health and exit")
    p.add_argument("--local-only", action="store_true", help="Run only CPU stages (5-6: Cycles-AO PBR + Rig) on existing UltraTex GLBs")
    p.add_argument("--force-local", action="store_true", help="Re-run local Blender stages even if cached outputs exist")
    p.add_argument("--force-gpu", action="store_true", help="Re-run GPU stages even if cached outputs exist")
    p.add_argument("--server", default="http://127.0.0.1:8188", help="ComfyUI server URL")
    p.add_argument("--max-d3d-stage", type=int, default=1536, choices=[512, 1024, 1536], help="Direct3D-V3 cascade resolution")
    p.add_argument("--qa-samples", type=int, default=20, help="Cycles QA render samples")
    args = p.parse_args()

    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    if args.status or (not args.all and not args.slug):
        print_status(manifest, args.server)
        return

    slugs = list(manifest["characters"].keys()) if args.all else args.slug
    blender_exe = manifest["blender_exe"]
    art_dir = manifest["artifact_dir"]

    ok_all = True
    for slug in slugs:
        if slug not in manifest["characters"]:
            print(f"[ERROR] Unknown character slug: {slug} (available: {list(manifest['characters'].keys())})")
            ok_all = False
            continue
        ok = build_character(
            slug=slug,
            cfg=manifest["characters"][slug],
            art_dir=art_dir,
            blender_exe=blender_exe,
            comfy_url=args.server,
            local_only=args.local_only,
            force_local=args.force_local,
            force_gpu=args.force_gpu,
            max_d3d_stage=args.max_d3d_stage,
            qa_samples=args.qa_samples,
        )
        ok_all = ok_all and ok

    sys.exit(0 if ok_all else 1)


if __name__ == "__main__":
    main()
