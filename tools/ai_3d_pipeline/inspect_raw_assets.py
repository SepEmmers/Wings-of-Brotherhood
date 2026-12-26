#!/usr/bin/env python3
"""
Fast Headless Blender Multi-Asset Auditor for Wings of the Brotherhood.

Imports each target .glb, prints a compact JSON mesh/material health summary
(verts, tris, non-manifold edges, dimensions, textures), and renders a 2x2
4-angle studio contact sheet (Front, Side, 3/4, Back) via portable Cycles CPU
+ OpenImageDenoise so every asset can be inspected visually in one PNG.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Inspect and render multi-angle contact sheets for GLB assets.")
    p.add_argument("--inputs", nargs="+", required=True, help="List of .glb files to inspect")
    p.add_argument("--out-dir", required=True, help="Output directory for PNG renders and JSON report")
    p.add_argument("--samples", type=int, default=16, help="Cycles samples per view (default: 16)")
    p.add_argument("--size", type=int, default=512, help="Per-view resolution (default: 512)")
    return p.parse_args(argv)


def world_bbox(objs: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    min_v = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    max_v = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return min_v, max_v


def render_asset(glb_path: str, out_dir: str, samples: int, res: int) -> dict[str, object]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        return {"file": glb_path, "error": "no meshes"}

    total_verts = 0
    total_tris = 0
    total_nm = 0
    total_bd = 0
    mat_names = []
    tex_infos = []

    for o in meshes:
        o.data.calc_loop_triangles()
        total_tris += len(o.data.loop_triangles)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        total_verts += len(bm.verts)
        total_nm += sum(1 for e in bm.edges if not e.is_manifold)
        total_bd += sum(1 for e in bm.edges if e.is_boundary)
        bm.free()
        for m in o.data.materials:
            if m and m.name not in mat_names:
                mat_names.append(m.name)
                if m.use_nodes:
                    for n in m.node_tree.nodes:
                        if n.type == "TEX_IMAGE" and n.image:
                            tex_infos.append(f"{n.image.name}:{n.image.size[0]}x{n.image.size[1]}")

    min_v, max_v = world_bbox(meshes)
    dims = max_v - min_v
    center = 0.5 * (min_v + max_v)
    radius = max(0.25, 0.5 * dims.length)

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    if hasattr(scene.cycles, "denoiser"):
        try:
            scene.cycles.denoiser = "OPENIMAGEDENOISE"
        except Exception:
            pass
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("AuditWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.20, 0.21, 0.24, 1.0)
        bg.inputs["Strength"].default_value = 0.9
    scene.world = world

    dist = radius * 3.1
    for lname, loc, energy, col in (
        ("Key", center + Vector((dist * 0.7, -dist * 0.9, dist * 0.85)), 90.0 * radius * radius, (1.0, 0.96, 0.90)),
        ("Fill", center + Vector((-dist * 0.9, -dist * 0.6, dist * 0.35)), 40.0 * radius * radius, (0.86, 0.92, 1.0)),
        ("Rim", center + Vector((0.0, dist * 0.95, dist * 0.75)), 55.0 * radius * radius, (1.0, 0.95, 0.88)),
    ):
        ld = bpy.data.lights.new(lname, type="AREA")
        ld.energy = energy
        ld.color = col
        ld.size = radius * 1.4
        lo = bpy.data.objects.new(lname, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (center - loc).normalized().to_track_quat("-Z", "Y").to_euler()

    stem = os.path.splitext(os.path.basename(glb_path))[0]
    views = [
        ("front", center + Vector((0.0, -dist, radius * 0.12))),
        ("iso", center + Vector((dist * 0.72, -dist * 0.72, radius * 0.35))),
        ("side", center + Vector((-dist, 0.0, radius * 0.12))),
        ("back", center + Vector((0.0, dist, radius * 0.12))),
    ]

    pngs = []
    for vname, cloc in views:
        cd = bpy.data.cameras.new(f"Cam_{vname}")
        cd.lens = 50.0
        cd.clip_start = 0.01
        cd.clip_end = 200.0
        co = bpy.data.objects.new(f"Cam_{vname}", cd)
        bpy.context.collection.objects.link(co)
        co.location = cloc
        co.rotation_euler = (center - cloc).normalized().to_track_quat("-Z", "Y").to_euler()
        scene.camera = co
        out_p = os.path.join(out_dir, f"{stem}_{vname}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        pngs.append(out_p)
        bpy.data.objects.remove(co, do_unlink=True)

    # Stitch 2x2 contact sheet using Blender Image pixels (zero external deps!)
    sheet_path = os.path.join(out_dir, f"{stem}_sheet.png")
    imgs = [bpy.data.images.load(p) for p in pngs]
    w, h = imgs[0].size[0], imgs[0].size[1]
    sheet = bpy.data.images.new(f"{stem}_sheet", width=w * 2, height=h * 2, alpha=False)
    sw = w * 2
    buf = [0.0] * (sw * (h * 2) * 4)
    # Placements in Blender bottom-up image coords:
    # Top-left: front, Top-right: iso, Bottom-left: side, Bottom-right: back
    offsets = [(0, h), (w, h), (0, 0), (w, 0)]
    for img, (ox, oy) in zip(imgs, offsets):
        px = list(img.pixels[:])
        for row in range(h):
            src_start = row * w * 4
            dst_start = ((oy + row) * sw + ox) * 4
            buf[dst_start : dst_start + w * 4] = px[src_start : src_start + w * 4]
    sheet.pixels[:] = buf
    sheet.filepath_raw = sheet_path
    sheet.file_format = "PNG"
    sheet.save()
    for p in pngs:
        try:
            os.remove(p)
        except OSError:
            pass

    return {
        "name": stem,
        "file": glb_path,
        "mb": round(os.path.getsize(glb_path) / (1024 * 1024), 2),
        "meshes": len(meshes),
        "verts": total_verts,
        "tris": total_tris,
        "non_manifold_edges": total_nm,
        "boundary_edges": total_bd,
        "dims": [round(dims.x, 3), round(dims.y, 3), round(dims.z, 3)],
        "materials": mat_names,
        "textures": tex_infos,
        "sheet": sheet_path,
    }


def main() -> None:
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)
    results = []
    for inp in args.inputs:
        inp_abs = os.path.abspath(inp)
        if not os.path.isfile(inp_abs):
            results.append({"file": inp, "error": "missing"})
            continue
        res = render_asset(inp_abs, out_dir, args.samples, args.size)
        results.append(res)
        print("ASSET_AUDIT:", json.dumps(res))
    rep_path = os.path.join(out_dir, "audit_report.json")
    with open(rep_path, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print(f"AUDIT_COMPLETE: {len(results)} assets -> {rep_path}")


if __name__ == "__main__":
    main()
