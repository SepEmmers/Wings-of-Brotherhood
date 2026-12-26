#!/usr/bin/env python3
"""
End-to-End 4-Pass Stylized 3D Character & 4-Stage Dragon Upgrade Pipeline:
  Pass 1: Direct3D-V3 (512 -> 1024 -> 1536 INT8) geometry refinement on gpu-desktop
  Pass 2: Headless Blender cleanup (Head X-Symmetrize, clean 5-finger hand swap / Dragon
          bilateral X-symmetry, watertight retopo, clean non-overlapping UV unwrap)
  Pass 3: UltraTex (6-view FLUX.2 Klein 9B INT8) 2K Albedo + Roughness/Metallic re-texturing
  Pass 4: Headless Blender Auto-Rigging (20-bone humanoid + 25 clips / 37-bone dragon + 7 clips)
          and export of BOTH clean static & rigged Godot 4.3 .glb assets.

Usage:
  python tools/ai_3d_pipeline/run_full_upgrade_batch.py --phase refine_and_clean
  python tools/ai_3d_pipeline/run_full_upgrade_batch.py --phase ultratex_and_rig
  python tools/ai_3d_pipeline/run_full_upgrade_batch.py --phase all
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys

ART_DIR = r"C:\Users\seppi\.gemini\antigravity\brain\f14e04f5-d75c-4fae-8f59-8c6e03c39f02"
BLENDER_EXE = r"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe"

HUMANOIDS = [
    {
        "slug": "boy_protagonist",
        "role": "boy",
        "height": 1.50,
        "ref": os.path.join(ART_DIR, "boy_apose_ref_1798214089212.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/boy_protagonist_raw.glb",
        "out": "assets/3d/characters/boy_protagonist.glb",
        "swap_hands": True,
    },
    {
        "slug": "villager_mentor",
        "role": "villager_mentor",
        "height": 1.84,
        "ref": os.path.join(ART_DIR, "villager_mentor_apose_ref_1798214191453.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/villager_mentor_raw.glb",
        "out": "assets/3d/characters/villager_mentor.glb",
        "swap_hands": True,
    },
    {
        "slug": "town_woman",
        "role": "town_woman",
        "height": 1.66,
        "ref": os.path.join(ART_DIR, "town_woman_apose_ref_1798233173831.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/town_woman_raw.glb",
        "out": "assets/3d/characters/town_woman.glb",
        "swap_hands": True,
    },
    {
        "slug": "town_guard",
        "role": "town_guard",
        "height": 1.82,
        "ref": os.path.join(ART_DIR, "town_guard_apose_ref_jpg_1798233179896.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/town_guard_raw.glb",
        "out": "assets/3d/characters/town_guard.glb",
        "swap_hands": True,
    },
]

DRAGONS = [
    {
        "slug": "dragon_stage1_hatchling",
        "stage": 1,
        "ref": os.path.join(ART_DIR, "dragon_stage1_hatchling_ref_1798233222814.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/dragon_stage1_hatchling_raw.glb",
        "out": "assets/3d/dragons/dragon_stage1_hatchling.glb",
    },
    {
        "slug": "dragon_stage2_fledgling",
        "stage": 2,
        "ref": os.path.join(ART_DIR, "dragon_stage2_fledgling_ref_1798233210181.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/dragon_stage2_fledgling_raw.glb",
        "out": "assets/3d/dragons/dragon_stage2_fledgling.glb",
    },
    {
        "slug": "dragon_stage3_adolescent",
        "stage": 3,
        "ref": os.path.join(ART_DIR, "dragon_stage3_adolescent_ref_3d_1798233250759.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/dragon_stage3_adolescent_raw.glb",
        "out": "assets/3d/dragons/dragon_stage3_adolescent.glb",
    },
    {
        "slug": "dragon_stage4_sovereign",
        "stage": 4,
        "ref": os.path.join(ART_DIR, "dragon_stage4_sovereign_ref_1798233216929.jpg"),
        "raw": "tools/ai_3d_pipeline/raw/dragon_stage4_sovereign_raw.glb",
        "out": "assets/3d/dragons/dragon_stage4_sovereign.glb",
    },
]


def run_cmd(cmd: list[str], label: str) -> bool:
    print(f"\n>>> [{label}] {' '.join(cmd)}", flush=True)
    res = subprocess.run(cmd)
    if res.returncode != 0:
        print(f"!!! [{label}] FAILED with exit code {res.returncode}", flush=True)
        return False
    return True


def is_valid_glb(path: str, min_bytes: int = 100_000) -> bool:
    return os.path.isfile(path) and os.path.getsize(path) >= min_bytes


def phase_refine_and_clean(only: set[str] | None, skip_d3d: bool, max_stage: int) -> None:
    os.makedirs("tools/ai_3d_pipeline/refined", exist_ok=True)
    os.makedirs("tools/ai_3d_pipeline/cleaned", exist_ok=True)

    for h in HUMANOIDS:
        slug = h["slug"]
        if only and slug not in only:
            continue
        if not is_valid_glb(h["raw"]):
            print(f"[SKIP] Missing raw GLB: {h['raw']}", flush=True)
            continue

        d3d_out = f"tools/ai_3d_pipeline/refined/{slug}_d3d.glb"
        if not skip_d3d and not is_valid_glb(d3d_out):
            ok = run_cmd([
                sys.executable, "tools/ai_3d_pipeline/run_desktop_direct3d_v3.py",
                "--mesh", h["raw"],
                "--image", h["ref"],
                "--output", d3d_out,
                "--max-stage", str(max_stage),
            ], f"D3DV3 {slug}")
            if not ok:
                print(f"[WARN] Direct3D-V3 failed for {slug}; falling back to raw TRELLIS.2 geometry.", flush=True)

        geom_in = d3d_out if is_valid_glb(d3d_out) else h["raw"]
        uv_out = f"tools/ai_3d_pipeline/cleaned/{slug}_uv.glb"
        cmd = [
            BLENDER_EXE, "--background", "--python", "tools/ai_3d_pipeline/blender_cleanup_for_ultratex.py", "--",
            "--input", geom_in,
            "--output", uv_out,
            "--height", str(h["height"]),
            "--target-tris", "18000",
        ]
        if h.get("swap_hands"):
            cmd.append("--swap-hands")
        run_cmd(cmd, f"CLEAN {slug}")

    for d in DRAGONS:
        slug = d["slug"]
        if only and slug not in only:
            continue
        if not is_valid_glb(d["raw"]):
            print(f"[SKIP] Missing raw GLB: {d['raw']}", flush=True)
            continue

        d3d_out = f"tools/ai_3d_pipeline/refined/{slug}_d3d.glb"
        if not skip_d3d and not is_valid_glb(d3d_out):
            ok = run_cmd([
                sys.executable, "tools/ai_3d_pipeline/run_desktop_direct3d_v3.py",
                "--mesh", d["raw"],
                "--image", d["ref"],
                "--output", d3d_out,
                "--max-stage", str(max_stage),
            ], f"D3DV3 {slug}")
            if not ok:
                print(f"[WARN] Direct3D-V3 failed for {slug}; falling back to raw TRELLIS.2 geometry.", flush=True)

        geom_in = d3d_out if is_valid_glb(d3d_out) else d["raw"]
        uv_out = f"tools/ai_3d_pipeline/cleaned/{slug}_uv.glb"
        run_cmd([
            BLENDER_EXE, "--background", "--python", "tools/ai_3d_pipeline/blender_cleanup_dragon.py", "--",
            "--input", geom_in,
            "--output", uv_out,
            "--target-height", "1.60",
            "--target-tris", "22000",
        ], f"CLEAN {slug}")


def phase_ultratex_and_rig(only: set[str] | None, view_res: int, tex_res: int) -> None:
    os.makedirs("tools/ai_3d_pipeline/textured", exist_ok=True)
    os.makedirs("assets/3d/characters", exist_ok=True)
    os.makedirs("assets/3d/dragons", exist_ok=True)

    for h in HUMANOIDS:
        slug = h["slug"]
        if only and slug not in only:
            continue
        uv_in = f"tools/ai_3d_pipeline/cleaned/{slug}_uv.glb"
        if not is_valid_glb(uv_in):
            print(f"[SKIP] Missing clean UV mesh: {uv_in}", flush=True)
            continue

        utx_out = f"tools/ai_3d_pipeline/textured/{slug}_utx.glb"
        if not is_valid_glb(utx_out):
            ok = run_cmd([
                sys.executable, "tools/ai_3d_pipeline/run_desktop_ultratex.py",
                "--mesh", uv_in,
                "--image", h["ref"],
                "--output", utx_out,
                "--view-res", str(view_res),
                "--tex-res", str(tex_res),
            ], f"UTX {slug}")
            if not ok:
                print(f"[WARN] UltraTex failed for {slug}; using Cycles-baked fallback from raw.", flush=True)

        clean_static = f"tools/ai_3d_pipeline/cleaned/{slug}_clean.glb"
        if is_valid_glb(utx_out):
            run_cmd([
                BLENDER_EXE, "--background", "--python", "tools/ai_3d_pipeline/blender_rig_ai_character.py", "--",
                "--input", utx_out,
                "--output", h["out"],
                "--clean-static-output", clean_static,
                "--role", h["role"],
                "--height", str(h["height"]),
                "--skip-retopo",
            ], f"RIG {slug}")
        else:
            run_cmd([
                BLENDER_EXE, "--background", "--python", "tools/ai_3d_pipeline/blender_rig_ai_character.py", "--",
                "--input", h["raw"],
                "--output", h["out"],
                "--clean-static-output", clean_static,
                "--role", h["role"],
                "--height", str(h["height"]),
                "--target-tris", "16000",
                "--tex-size", "2048",
            ], f"RIG-FALLBACK {slug}")

    for d in DRAGONS:
        slug = d["slug"]
        if only and slug not in only:
            continue
        uv_in = f"tools/ai_3d_pipeline/cleaned/{slug}_uv.glb"
        if not is_valid_glb(uv_in):
            print(f"[SKIP] Missing clean UV dragon mesh: {uv_in}", flush=True)
            continue

        utx_out = f"tools/ai_3d_pipeline/textured/{slug}_utx.glb"
        if not is_valid_glb(utx_out):
            ok = run_cmd([
                sys.executable, "tools/ai_3d_pipeline/run_desktop_ultratex.py",
                "--mesh", uv_in,
                "--image", d["ref"],
                "--output", utx_out,
                "--view-res", str(view_res),
                "--tex-res", str(tex_res),
            ], f"UTX {slug}")
            if not ok:
                print(f"[WARN] UltraTex failed for {slug}; falling back to raw textured dragon.", flush=True)

        rig_in = utx_out if is_valid_glb(utx_out) else d["raw"]
        clean_static = f"tools/ai_3d_pipeline/cleaned/{slug}_clean.glb"
        run_cmd([
            BLENDER_EXE, "--background", "--python", "tools/ai_3d_pipeline/blender_rig_ai_dragon.py", "--",
            "--input", rig_in,
            "--output", d["out"],
            "--clean-static-output", clean_static,
            "--stage", str(d["stage"]),
            "--target-height", "1.60",
        ], f"RIG {slug}")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--phase", choices=["refine_and_clean", "ultratex_and_rig", "all"], default="all")
    p.add_argument("--only", default="", help="Comma-separated slugs to process (empty = all 8)")
    p.add_argument("--skip-d3d", action="store_true", default=False)
    p.add_argument("--max-stage", type=int, choices=[512, 1024, 1536], default=1536)
    p.add_argument("--view-res", type=int, default=1024)
    p.add_argument("--tex-res", type=int, default=2048)
    args = p.parse_args()

    only = {s.strip() for s in args.only.split(",") if s.strip()} or None
    if args.phase in ("refine_and_clean", "all"):
        phase_refine_and_clean(only, args.skip_d3d, args.max_stage)
    if args.phase in ("ultratex_and_rig", "all"):
        phase_ultratex_and_rig(only, args.view_res, args.tex_res)
    print("\n=== BATCH PIPELINE COMPLETE ===", flush=True)


if __name__ == "__main__":
    main()
