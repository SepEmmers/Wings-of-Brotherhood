"""AnimFoundry — Local RTX 3070 Ti Video-to-3D & Studio Mocap CLI for Wings of the Brotherhood.

Commands:
  sync-library  Download & process curated studio optical BVH clips into `data/mocap_clips/`.
  from-video    Extract 3D skeletal motion from a local `.mp4` or YouTube/web URL on RTX 3070 Ti.
  from-bvh      Convert any external `.bvh` (Mixamo, CMU, Bandai Namco, Rokoko) to WotB `.motion.json`.
  list-clips    List installed `.motion.json` clips in `data/mocap_clips/`.
  build-godot   Bake all character `.glb`s in headless Blender 4.5, re-import in Godot 4.3, and audit.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

FOUNDRY_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(FOUNDRY_DIR, "..", ".."))
if FOUNDRY_DIR not in sys.path:
    sys.path.insert(0, FOUNDRY_DIR)


def _rebuild_godot_chars(verify: bool = True) -> int:
    ps_script = os.path.join(REPO_ROOT, "tools", "blender_build_and_sync.ps1")
    cmd = [
        "powershell", "-ExecutionPolicy", "Bypass", "-File", ps_script,
        "-Script", "build_village_chars_rigged.py",
    ]
    if verify:
        cmd.append("-Verify")
    print(f"[AnimFoundry] Rebuilding rigged characters via Blender 4.5 -> Godot 4.3...")
    res = subprocess.run(cmd, cwd=REPO_ROOT, check=False)
    return res.returncode


def _cmd_sync_library(args: argparse.Namespace) -> int:
    from mocap_library import sync_curated_library

    results = sync_curated_library(REPO_ROOT)
    print(f"[AnimFoundry] Synced {len(results)} studio mocap clips into data/mocap_clips/.")
    if args.rebuild_glb:
        return _rebuild_godot_chars(verify=True)
    return 0


def _cmd_from_video(args: argparse.Namespace) -> int:
    from video_to_motion3d import run_video_to_motion3d

    out_dir = os.path.join(FOUNDRY_DIR, "outputs")
    os.makedirs(out_dir, exist_ok=True)

    if args.install:
        if args.override_core:
            out_json = os.path.join(REPO_ROOT, "data", "mocap_clips", f"{args.clip_name}.motion.json")
        else:
            out_json = os.path.join(REPO_ROOT, "data", "mocap_clips", "extra", f"{args.clip_name}.motion.json")
    else:
        out_json = os.path.join(out_dir, f"{args.clip_name}.motion.json")

    out_bvh = os.path.join(out_dir, f"{args.clip_name}.bvh")
    run_video_to_motion3d(
        video_path=args.video,
        url=args.url,
        search_query=args.search,
        crop_half=args.crop_half,
        clip_name=args.clip_name,
        out_motion_json=out_json,
        out_bvh=out_bvh,
        start_sec=args.start,
        end_sec=args.end,
        in_place=args.in_place,
        loop=args.loop,
        auto_cycle=args.auto_cycle,
        min_stride_y=args.min_stride,
        target_fps=args.fps,
    )
    if args.rebuild_glb:
        return _rebuild_godot_chars(verify=True)
    return 0


def _cmd_from_bvh(args: argparse.Namespace) -> int:
    from mocap_library import process_bvh_to_motion_json

    out_dir = os.path.join(FOUNDRY_DIR, "outputs")
    if args.install:
        if args.override_core:
            out_json = os.path.join(REPO_ROOT, "data", "mocap_clips", f"{args.clip_name}.motion.json")
        else:
            out_json = os.path.join(REPO_ROOT, "data", "mocap_clips", "extra", f"{args.clip_name}.motion.json")
    else:
        out_json = os.path.join(out_dir, f"{args.clip_name}.motion.json")

    cycle = (20, 46) if args.auto_cycle else None
    _, meta = process_bvh_to_motion_json(
        bvh_path=args.bvh,
        clip_name=args.clip_name,
        out_path=out_json,
        loop=args.loop,
        in_place=args.in_place,
        cycle_bounds=cycle,
        target_fps=args.fps,
    )
    print(f"[AnimFoundry] Converted BVH -> {meta}")
    if args.rebuild_glb:
        return _rebuild_godot_chars(verify=True)
    return 0


def _cmd_list_clips(_args: argparse.Namespace) -> int:
    clips_root = os.path.join(REPO_ROOT, "data", "mocap_clips")
    if not os.path.isdir(clips_root):
        print("No data/mocap_clips/ directory yet. Run `sync-library` first.")
        return 0
    found = []
    for root, _, files in os.walk(clips_root):
        for fn in sorted(files):
            if fn.endswith(".motion.json"):
                fp = os.path.join(root, fn)
                with open(fp, "r", encoding="utf-8") as f:
                    d = json.load(f)
                rel = os.path.relpath(fp, clips_root)
                found.append((rel, d.get("frames_count", d.get("num_frames")), d.get("fps"), d.get("loop"), d.get("source")))
    print(f"Installed AnimFoundry clips ({len(found)}):")
    for rel, nf, fps, lp, src in found:
        print(f"  - {rel:34s} | {nf:3d}f @ {fps}fps | loop={str(lp):5s} | {src}")
    return 0


def _cmd_build_godot(args: argparse.Namespace) -> int:
    return _rebuild_godot_chars(verify=not args.no_verify)


def main() -> int:
    parser = argparse.ArgumentParser(prog="anim_foundry", description="WotB RTX 3070 Ti AI Animation Foundry")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_sync = sub.add_parser("sync-library", help="Download & build curated studio BVH mocap pack")
    p_sync.add_argument("--rebuild-glb", action="store_true", help="Rebuild Blender GLBs & re-import into Godot")
    p_sync.set_defaults(func=_cmd_sync_library)

    p_vid = sub.add_parser("from-video", help="Extract 3D animation from local video, URL, or online search via RTX 3070 Ti")
    p_vid.add_argument("--video", type=str, default=None, help="Path to local .mp4/.mov/.webm video")
    p_vid.add_argument("--url", type=str, default=None, help="Public video URL (YouTube, etc.) via yt-dlp")
    p_vid.add_argument("--search", type=str, default=None, help="Auto-search YouTube for a reference video (e.g. 'male run cycle reference')")
    p_vid.add_argument("--crop-half", type=str, choices=["left", "right"], default=None, help="Crop split-screen reference videos to left or right view")
    p_vid.add_argument("--start", type=float, default=None, help="Start timestamp in seconds")
    p_vid.add_argument("--end", type=float, default=None, help="End timestamp in seconds")
    p_vid.add_argument("--clip-name", type=str, required=True, help="Target Godot AnimationPlayer clip name")
    p_vid.add_argument("--fps", type=int, default=30, help="Target sample FPS (default 30)")
    p_vid.add_argument("--in-place", action="store_true", default=True, help="Stabilize root in place")
    p_vid.add_argument("--loop", action="store_true", help="Close loop seamlessly (frame[-1] == frame[0])")
    p_vid.add_argument("--auto-cycle", action="store_true", help="Auto-detect 1 stride gait cycle")
    p_vid.add_argument("--min-stride", type=float, default=None, help="Optional minimum ankle stride span (meters)")
    p_vid.add_argument("--install", action="store_true", help="Install into data/mocap_clips/extra/ for auto GLB baking")
    p_vid.add_argument("--override-core", action="store_true", help="Install into data/mocap_clips/ to override a core clip")
    p_vid.add_argument("--rebuild-glb", action="store_true", help="Rebuild Blender GLBs & verify in Godot")
    p_vid.set_defaults(func=_cmd_from_video)

    p_bvh = sub.add_parser("from-bvh", help="Convert external .bvh mocap file to WotB .motion.json")
    p_bvh.add_argument("--bvh", type=str, required=True, help="Path to input .bvh file")
    p_bvh.add_argument("--clip-name", type=str, required=True, help="Target clip name")
    p_bvh.add_argument("--fps", type=int, default=30)
    p_bvh.add_argument("--in-place", action="store_true", default=True)
    p_bvh.add_argument("--loop", action="store_true")
    p_bvh.add_argument("--auto-cycle", action="store_true")
    p_bvh.add_argument("--install", action="store_true")
    p_bvh.add_argument("--override-core", action="store_true")
    p_bvh.add_argument("--rebuild-glb", action="store_true")
    p_bvh.set_defaults(func=_cmd_from_bvh)

    p_ls = sub.add_parser("list-clips", help="List installed canonical mocap clips")
    p_ls.set_defaults(func=_cmd_list_clips)

    p_bg = sub.add_parser("build-godot", help="Bake rigged character GLBs & sync into Godot 4.3")
    p_bg.add_argument("--no-verify", action="store_true")
    p_bg.set_defaults(func=_cmd_build_godot)

    args = parser.parse_args()
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
