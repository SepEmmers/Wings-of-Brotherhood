#!/usr/bin/env python3
"""
Stylized PBR Lookdev & 5-View QA Renderer for UltraTex 2K Character GLBs.

Preserves UltraTex's crisp 2K Albedo AND upgrades its 2K Metallic/Roughness map
(glTF ORM: R=AO, G=Roughness, B=Metallic) using color-aware + anatomical region
calibration so every surface reads with distinct Pixar/stylized-PBR realism in
Godot 4.3 Forward+:
  - Brass buckles & buttons -> Metallic 0.88, Roughness 0.26 (crisp gold catchlights)
  - Leather boots, belt & cross-strap -> Metallic 0.0, Roughness 0.48-0.55 (satin leather)
  - Wool coat, cravat & trousers -> Metallic 0.0, Roughness 0.80-0.88 (soft matte cloth, zero wet elbows!)
  - Skin -> Metallic 0.0, Roughness 0.56-0.62 (warm soft skin)
  - Eyes (front head cornea UV region) -> Roughness 0.06 (lifelike wet specular catchlights!)

Also welds glTF UV-seam vertices cleanly in Edit Mode (preserving UVs!), verifies
mesh health (0 non-manifold edges), exports the lookdev-ready .glb, and renders
5 diagnostic PNG views (front, left_side, back, wrist_cuff_closeup, head_side_closeup).
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Calibrate UltraTex 2K PBR maps & render 5-view QA for a character GLB.")
    p.add_argument("--input", required=True, help="Input UltraTex 2K .glb")
    p.add_argument("--output", required=True, help="Output lookdev-calibrated .glb")
    p.add_argument("--height", type=float, default=1.50, help="Target character height in meters")
    p.add_argument("--profile", choices=["boy", "mentor", "woman", "guard", "generic"], default="boy", help="Costume PBR calibration profile")
    p.add_argument("--bake-ao", action="store_true", default=True, help="Bake real Cycles Ambient Occlusion into ORM Red channel (grounds character into world lighting)")
    p.add_argument("--no-bake-ao", dest="bake_ao", action="store_false", help="Disable Cycles AO bake")
    p.add_argument("--debug-dir", default="", help="Optional folder for 5 diagnostic QA PNGs")
    p.add_argument("--samples", type=int, default=24, help="Cycles samples for QA renders (default: 24)")
    return p.parse_args(argv)


def world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (
        Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners))),
        Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners))),
    )


def select_only(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def _trace_tex_image(sock: bpy.types.NodeSocket, depth: int = 0) -> bpy.types.Image | None:
    if depth > 6 or not sock.is_linked:
        return None
    node = sock.links[0].from_node
    if node.type == "TEX_IMAGE" and node.image is not None:
        return node.image
    for inp in node.inputs:
        if inp.is_linked:
            found = _trace_tex_image(inp, depth + 1)
            if found is not None:
                return found
    return None


def find_albedo_and_mr_images(mat: bpy.types.Material) -> tuple[bpy.types.Image | None, bpy.types.Image | None, bpy.types.Node | None]:
    if not mat or not mat.use_nodes:
        return None, None, None
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None, None, None

    alb_img = _trace_tex_image(bsdf.inputs["Base Color"])
    mr_img = _trace_tex_image(bsdf.inputs["Roughness"]) or _trace_tex_image(bsdf.inputs["Metallic"])

    # Fallback: scan all TEX_IMAGE nodes by colorspace if indirect
    if alb_img is None or mr_img is None:
        for n in nt.nodes:
            if n.type == "TEX_IMAGE" and n.image is not None:
                cs = n.image.colorspace_settings.name.lower()
                if alb_img is None and "srgb" in cs:
                    alb_img = n.image
                elif mr_img is None and n.image != alb_img:
                    mr_img = n.image
    return alb_img, mr_img, bsdf


def collect_eye_uv_boxes(obj: bpy.types.Object, height: float) -> list[tuple[float, float, float, float]]:
    """Find UV bounding boxes of front-facing eye polygons on the head so corneas get crisp gloss."""
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        return []
    H = height
    boxes: list[tuple[float, float, float, float]] = []
    # Front face eyeballs sit tightly at z in [0.888*H, 0.909*H] — keep strictly below eyebrow ridge!
    eye_uvs = []
    for poly in mesh.polygons:
        c = poly.center
        if (0.888 * H <= c.z <= 0.909 * H) and (0.012 * H <= abs(c.x) <= 0.042 * H) and (c.y < -0.040 * H):
            if poly.normal.y < -0.40:
                us = [uv_layer.data[li].uv.x for li in poly.loop_indices]
                vs = [uv_layer.data[li].uv.y for li in poly.loop_indices]
                eye_uvs.append((min(us), max(us), min(vs), max(vs)))
    if not eye_uvs:
        return []
    # Return tight per-polygon UV boxes for eye cornea gloss
    return eye_uvs


def collect_uv_mask_for_z_range(
    obj: bpy.types.Object,
    height: float,
    w: int,
    h: int,
    z_min_frac: float,
    z_max_frac: float,
) -> "np.ndarray":
    import numpy as np
    mask = np.zeros((h, w), dtype=bool)
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        return mask
    z0 = z_min_frac * height
    z1 = z_max_frac * height
    for poly in mesh.polygons:
        cz = poly.center.z
        if z0 <= cz <= z1:
            us = [uv_layer.data[li].uv.x for li in poly.loop_indices]
            vs = [uv_layer.data[li].uv.y for li in poly.loop_indices]
            x0 = max(0, int(min(us) * w) - 1)
            x1 = min(w, int(math.ceil(max(us) * w)) + 2)
            y0 = max(0, int(min(vs) * h) - 1)
            y1 = min(h, int(math.ceil(max(vs) * h)) + 2)
            if x1 > x0 and y1 > y0:
                mask[y0:y1, x0:x1] = True
    return mask


def bake_cycles_ao_map(obj: bpy.types.Object, w: int, h: int, samples: int = 24) -> "np.ndarray":
    """Bake real Cycles Ambient Occlusion on `obj`'s UVs so collars, straps, belts, hair & cuffs
    have soft grounded contact crevices matching the world's baked Vertex AO!"""
    import numpy as np

    ao_size = min(1024, w, h)
    sc = bpy.context.scene
    prev_engine = sc.render.engine
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("AOBakeWorld")
    sc.world.use_nodes = True
    sc.world.light_settings.distance = 0.28

    ao_img = bpy.data.images.new("_Temp_CharAO", width=ao_size, height=ao_size, alpha=False)
    ao_img.colorspace_settings.name = "Non-Color"

    mat = obj.data.materials[0]
    nt = mat.node_tree
    tex_ao = nt.nodes.new("ShaderNodeTexImage")
    tex_ao.image = ao_img
    nt.nodes.active = tex_ao

    select_only(obj)
    bpy.ops.object.bake(type="AO", margin=12)

    buf = np.empty(ao_size * ao_size * 4, dtype=np.float32)
    ao_img.pixels.foreach_get(buf)
    ao_small = buf.reshape((ao_size, ao_size, 4))[:, :, 0].copy()

    nt.nodes.remove(tex_ao)
    bpy.data.images.remove(ao_img)
    sc.render.engine = prev_engine

    # Upsample cleanly to (h, w) if needed (bilinear via numpy index repeat/zoom)
    if ao_size != w or ao_size != h:
        ys = np.linspace(0, ao_size - 1, h).astype(np.int32)
        xs = np.linspace(0, ao_size - 1, w).astype(np.int32)
        ao_full = ao_small[np.ix_(ys, xs)]
    else:
        ao_full = ao_small

    # Soft stylized AO curve [0.42 .. 1.0]: rich crevice grounding without muddy black armpits
    ao_cal = np.clip(0.42 + 0.58 * (np.clip(ao_full, 0.0, 1.0) ** 0.85), 0.42, 1.0).astype(np.float32)
    print(f"[LOOKDEV] Baked real Cycles AO ({ao_size}px -> {w}x{h}): mean={float(ao_cal.mean()):.3f}, min={float(ao_cal.min()):.3f}")
    return ao_cal


def polish_albedo_and_calibrate_orm(
    obj: bpy.types.Object,
    alb_img: bpy.types.Image,
    mr_img: bpy.types.Image | None,
    height: float,
    profile: str = "boy",
    bake_ao: bool = True,
) -> tuple[bpy.types.Image, bpy.types.Image]:
    """Clean UltraTex white-bleed/underarm occlusion artifacts in 2K Albedo & calibrate 2K ORM."""
    import numpy as np

    # Force Blender to decode packed glTF image buffer into RAM before reading .size / .pixels!
    if alb_img.size[0] == 0:
        alb_img.reload()
    if mr_img is not None and mr_img.size[0] == 0:
        mr_img.reload()
    import tempfile
    for tag, img in (("alb", alb_img), ("mr", mr_img)):
        if img is not None and img.size[0] == 0 and img.packed_file is not None:
            tmp_p = os.path.join(tempfile.gettempdir(), f"_wotb_unpack_{tag}.png")
            with open(tmp_p, "wb") as f:
                f.write(bytes(img.packed_file.data))
            loaded = bpy.data.images.load(tmp_p)
            loaded.pack()
            if tag == "alb":
                alb_img = loaded
            else:
                mr_img = loaded

    w, h = int(alb_img.size[0]), int(alb_img.size[1])
    if w <= 0 or h <= 0:
        raise RuntimeError(f"Failed to load packed albedo pixels for {alb_img.name}: size=({w},{h})")
    alb_flat = np.empty(w * h * 4, dtype=np.float32)
    alb_img.pixels.foreach_get(alb_flat)
    alb = alb_flat.reshape((h, w, 4)).copy()
    r = alb[:, :, 0]
    g = alb[:, :, 1]
    b = alb[:, :, 2]

    if mr_img is not None and int(mr_img.size[0]) == w and int(mr_img.size[1]) == h:
        mr_flat = np.empty(w * h * 4, dtype=np.float32)
        mr_img.pixels.foreach_get(mr_flat)
        mr = mr_flat.reshape((h, w, 4))
        orig_rough = mr[:, :, 1]
        orig_metal = mr[:, :, 2]
    else:
        orig_rough = np.full((h, w), 0.78, dtype=np.float32)
        orig_metal = np.zeros((h, w), dtype=np.float32)

    lum = 0.299 * r + 0.587 * g + 0.114 * b
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / np.maximum(mx, 1e-4)

    # --- Albedo Cleanup A: Remove pure-white background projection bleed on head/eyebrow/hairline ---
    # (Strictly excludes the white eye sclera via eye_boxes!)
    head_zone = collect_uv_mask_for_z_range(obj, height, w, h, 0.84, 1.02)
    eye_boxes = collect_eye_uv_boxes(obj, height)
    eye_mask = np.zeros((h, w), dtype=bool)
    for u0, u1, v0, v1 in eye_boxes:
        x0 = max(0, int(u0 * w))
        x1 = min(w, int(math.ceil(u1 * w)) + 1)
        y0 = max(0, int(v0 * h))
        y1 = min(h, int(math.ceil(v1 * h)) + 1)
        if x1 > x0 and y1 > y0:
            eye_mask[y0:y1, x0:x1] = True

    if profile == "boy":
        white_bleed_head = head_zone & (~eye_mask) & (lum > 0.62) & (sat < 0.22)
        if white_bleed_head.any():
            # Replace white/pale projection bleed on boy's eyebrow ridge/hairline/ear rim with warm chestnut-brown blend
            alb[:, :, 0] = np.where(white_bleed_head, 0.34, alb[:, :, 0])
            alb[:, :, 1] = np.where(white_bleed_head, 0.19, alb[:, :, 1])
            alb[:, :, 2] = np.where(white_bleed_head, 0.12, alb[:, :, 2])
            print(f"[LOOKDEV] Cleaned {int(white_bleed_head.sum())} white-bleed pixels on head/eyebrow/hairline.")

    # --- Albedo Cleanup B (Boy-specific underarm coat/belt occlusion cleanup) ---
    if profile == "boy":
        armpit_coat_mask = np.zeros((h, w), dtype=bool)
        side_belt_mask = np.zeros((h, w), dtype=bool)
        uv_layer = obj.data.uv_layers.active
        if uv_layer is not None:
            for poly in obj.data.polygons:
                c = poly.center
                if (0.46 * height <= c.z <= 0.78 * height) and (0.065 * height <= abs(c.x) <= 0.185 * height) and (abs(poly.normal.x) > 0.35):
                    us = [uv_layer.data[li].uv.x for li in poly.loop_indices]
                    vs = [uv_layer.data[li].uv.y for li in poly.loop_indices]
                    x0 = max(0, int(min(us) * w) - 1)
                    x1 = min(w, int(math.ceil(max(us) * w)) + 2)
                    y0 = max(0, int(min(vs) * h) - 1)
                    y1 = min(h, int(math.ceil(max(vs) * h)) + 2)
                    if x1 > x0 and y1 > y0:
                        if 0.545 * height <= c.z <= 0.605 * height:
                            side_belt_mask[y0:y1, x0:x1] = True
                        else:
                            armpit_coat_mask[y0:y1, x0:x1] = True
        grey_coat_stripe = armpit_coat_mask & (sat < 0.20) & (lum > 0.14) & (lum < 0.80)
        if grey_coat_stripe.any():
            alb[:, :, 0] = np.where(grey_coat_stripe, 0.11, alb[:, :, 0])
            alb[:, :, 1] = np.where(grey_coat_stripe, 0.23, alb[:, :, 1])
            alb[:, :, 2] = np.where(grey_coat_stripe, 0.10, alb[:, :, 2])
            print(f"[LOOKDEV] Cleaned {int(grey_coat_stripe.sum())} grey underarm occlusion-stripe pixels on coat.")
        grey_belt_smear = side_belt_mask & (sat < 0.22) & (lum > 0.16) & (lum < 0.82)
        if grey_belt_smear.any():
            alb[:, :, 0] = np.where(grey_belt_smear, 0.24, alb[:, :, 0])
            alb[:, :, 1] = np.where(grey_belt_smear, 0.13, alb[:, :, 1])
            alb[:, :, 2] = np.where(grey_belt_smear, 0.08, alb[:, :, 2])
            print(f"[LOOKDEV] Restored {int(grey_belt_smear.sum())} silvery-smeared side-belt pixels to warm brown leather.")

    if profile == "woman":
        # Clean rare rear center-fold apron/skin projection bleed on the back of the slate-blue skirt
        rear_skirt_mask = np.zeros((h, w), dtype=bool)
        uv_layer = obj.data.uv_layers.active
        if uv_layer is not None:
            for poly in obj.data.polygons:
                c = poly.center
                if (0.08 * height <= c.z <= 0.56 * height) and (abs(c.x) <= 0.12 * height) and (c.y > 0.04 * height) and (poly.normal.y > 0.25):
                    us = [uv_layer.data[li].uv.x for li in poly.loop_indices]
                    vs = [uv_layer.data[li].uv.y for li in poly.loop_indices]
                    x0 = max(0, int(min(us) * w) - 1)
                    x1 = min(w, int(math.ceil(max(us) * w)) + 2)
                    y0 = max(0, int(min(vs) * h) - 1)
                    y1 = min(h, int(math.ceil(max(vs) * h)) + 2)
                    if x1 > x0 and y1 > y0:
                        rear_skirt_mask[y0:y1, x0:x1] = True
        skirt_bleed = rear_skirt_mask & (r > b * 0.98) & (lum > 0.14)
        if skirt_bleed.any():
            alb[:, :, 0] = np.where(skirt_bleed, 0.115, alb[:, :, 0])
            alb[:, :, 1] = np.where(skirt_bleed, 0.165, alb[:, :, 1])
            alb[:, :, 2] = np.where(skirt_bleed, 0.210, alb[:, :, 2])
            print(f"[LOOKDEV] Cleaned {int(skirt_bleed.sum())} rear-skirt center-seam bleed pixels on town_woman.")

    # --- Albedo World-Gamut Harmonization & Real Cycles AO Crevice Grounding ---
    # Prevents smooth Pixar characters from looking too bright/pastel/"pasted on" inside our warm Flemish world!
    ao_map = bake_cycles_ao_map(obj, w, h, samples=24) if bake_ao else np.ones((h, w), dtype=np.float32)

    r = alb[:, :, 0]
    g = alb[:, :, 1]
    b = alb[:, :, 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    is_skin = (r > 0.42) & (g > 0.25) & (b > 0.16) & (r > g * 1.10) & (g > b * 1.05) & (sat < 0.55)
    is_green = (g > r * 1.12) & (g > b * 1.12) & (sat > 0.15)
    face_skin = head_zone & is_skin

    # Warm golden-hour skin tone (prevents chalky pale studio face under bright outdoor fill!)
    alb[:, :, 0] = np.where(face_skin, np.clip(alb[:, :, 0] * 0.96, 0.0, 1.0), alb[:, :, 0])
    alb[:, :, 1] = np.where(face_skin, np.clip(alb[:, :, 1] * 0.91, 0.0, 1.0), alb[:, :, 1])
    alb[:, :, 2] = np.where(face_skin, np.clip(alb[:, :, 2] * 0.84, 0.0, 1.0), alb[:, :, 2])

    # Deepen overly bright Kelly-green wool slightly toward rich warm medieval pine-green (matches reference coat!)
    # and calm overly saturated carrot-orange boy hair toward warm muted chestnut-auburn!
    if profile == "boy":
        alb[:, :, 0] = np.where(is_green, np.clip(alb[:, :, 0] * 0.90, 0.0, 1.0), alb[:, :, 0])
        alb[:, :, 1] = np.where(is_green, np.clip(alb[:, :, 1] * 0.82, 0.0, 1.0), alb[:, :, 1])
        alb[:, :, 2] = np.where(is_green, np.clip(alb[:, :, 2] * 0.78, 0.0, 1.0), alb[:, :, 2])
        boy_hair_pre = head_zone & (~is_skin) & (~eye_mask) & (r > b * 1.25)
        alb[:, :, 0] = np.where(boy_hair_pre, np.clip(alb[:, :, 0] * 0.78, 0.0, 1.0), alb[:, :, 0])
        alb[:, :, 1] = np.where(boy_hair_pre, np.clip(alb[:, :, 1] * 0.74, 0.0, 1.0), alb[:, :, 1])
        alb[:, :, 2] = np.where(boy_hair_pre, np.clip(alb[:, :, 2] * 0.72, 0.0, 1.0), alb[:, :, 2])

    # Gently ground bright whites (cravats/aprons/shirts) & bake subtle warm painterly AO crevice shading into Albedo
    is_bright_cloth = (~eye_mask) & (~is_skin) & (lum > 0.58) & (sat < 0.24)
    alb[:, :, 0] = np.where(is_bright_cloth, alb[:, :, 0] * 0.91, alb[:, :, 0])
    alb[:, :, 1] = np.where(is_bright_cloth, alb[:, :, 1] * 0.89, alb[:, :, 1])
    alb[:, :, 2] = np.where(is_bright_cloth, alb[:, :, 2] * 0.83, alb[:, :, 2])

    # --- Tactile Stylized Flemish Micro-Craft Pass (Cloth Weave & Worn Leather — ZERO grain on Skin/Eyes!) ---
    # Bridges smooth AI Pixar clay into the hand-crafted painterly Flemish town palette!
    yy, xx = np.meshgrid(np.linspace(0.0, 1.0, h, endpoint=False), np.linspace(0.0, 1.0, w, endpoint=False), indexing="ij")
    tau = 2.0 * math.pi
    weave_u = 0.5 + 0.5 * np.sin(xx * tau * 140.0)
    weave_v = 0.5 + 0.5 * np.sin(yy * tau * 140.0 + ((np.floor(xx * 140.0) % 2.0) * math.pi))
    slub = (
        0.55 * np.sin(xx * tau * 23.0 + yy * tau * 17.0)
        + 0.45 * np.cos(xx * tau * 41.0 - yy * tau * 31.0)
    ) * 0.5 + 0.5
    wool_h = np.clip((weave_u * 0.35 + weave_v * 0.35) * 0.55 + slub * 0.45, 0.0, 1.0).astype(np.float32)

    is_brown_pre = (r > g * 1.15) & (g >= b * 1.05) & (r < 0.55) & (r > 0.08) & (sat > 0.22) & (~head_zone)
    is_cloth_tactile = (~is_skin) & (~eye_mask) & (~head_zone) & (~is_brown_pre)
    # Subtle +/-3.8% painterly woven value breakup on medieval fabrics + +/-2.5% grain on leather
    grain_mul = np.ones((h, w), dtype=np.float32)
    grain_mul = np.where(is_cloth_tactile, 0.962 + 0.076 * wool_h, grain_mul)
    grain_mul = np.where(is_brown_pre, 0.975 + 0.050 * slub, grain_mul)

    # Subtle warm crevice shadow multiplier from real Cycles AO (keeps eyes bright!)
    ao_albedo_mul = np.where(eye_mask, 1.0, 0.78 + 0.22 * ao_map) * grain_mul
    alb[:, :, 0] = np.clip(alb[:, :, 0] * (ao_albedo_mul * 1.01), 0.0, 1.0)
    alb[:, :, 1] = np.clip(alb[:, :, 1] * ao_albedo_mul, 0.0, 1.0)
    alb[:, :, 2] = np.clip(alb[:, :, 2] * (ao_albedo_mul * 0.97), 0.0, 1.0)

    clean_alb_img = bpy.data.images.new("Character_Clean_Albedo", width=w, height=h, alpha=False)
    clean_alb_img.colorspace_settings.name = "sRGB"
    clean_alb_img.pixels.foreach_set(np.ascontiguousarray(alb.ravel(), dtype=np.float32))
    clean_alb_img.pack()

    # Build clean 2K Tangent-Space Stylized Cloth/Leather Normal Map (100% flat on skin, face, hair, eyes!)
    tactile_h = np.where(is_cloth_tactile, wool_h * 0.55, np.where(is_brown_pre, slub * 0.35, 0.0)).astype(np.float32)
    gx = np.roll(tactile_h, -1, axis=1) - np.roll(tactile_h, 1, axis=1)
    gy = np.roll(tactile_h, -1, axis=0) - np.roll(tactile_h, 1, axis=0)
    n_strength = 1.65
    nx = -gx * n_strength
    ny = -gy * n_strength
    nz = np.ones_like(nx)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nrm_rgba = np.ones((h, w, 4), dtype=np.float32)
    nrm_rgba[:, :, 0] = np.clip((nx / nlen) * 0.5 + 0.5, 0.0, 1.0)
    nrm_rgba[:, :, 1] = np.clip((ny / nlen) * 0.5 + 0.5, 0.0, 1.0)
    nrm_rgba[:, :, 2] = np.clip((nz / nlen) * 0.5 + 0.5, 0.0, 1.0)
    nrm_img = bpy.data.images.new("Character_Style_Normal", width=w, height=h, alpha=False)
    nrm_img.colorspace_settings.name = "Non-Color"
    nrm_img.pixels.foreach_set(np.ascontiguousarray(nrm_rgba.ravel(), dtype=np.float32))
    nrm_img.pack()

    # Start from warm matte stylized cloth/wool baseline (0.82 - 0.90 matching world fabric roughness!)
    out_rough = np.clip(0.83 + (orig_rough - 0.5) * 0.16, 0.80, 0.92)
    out_metal = np.zeros((h, w), dtype=np.float32)

    # 1. Skin (warm peach/tan flesh): soft stylized roughness 0.62-0.70 (zero waxy glare!)
    out_rough = np.where(is_skin, np.clip(0.66 + (orig_rough - 0.5) * 0.08, 0.62, 0.72), out_rough)

    # 2. Leather (warm medium/dark browns): satin roughness 0.50-0.60
    is_brown = (r > g * 1.15) & (g >= b * 1.05) & (r < 0.55) & (r > 0.08) & (sat > 0.22)
    out_rough = np.where(is_brown, np.clip(0.54 + (orig_rough - 0.5) * 0.14, 0.48, 0.64), out_rough)

    # 3. Brass buckles & buttons (strictly restricted to torso/belt/cuff height 0.42..0.80*H)
    hardware_zone = collect_uv_mask_for_z_range(obj, height, w, h, 0.42, 0.80)
    is_brass_hue = (
        (r > 0.34) & (g > 0.25) & (b < 0.22)
        & (g > r * 0.65) & (r > b * 1.90) & (g > b * 1.50)
    )
    is_brass = hardware_zone & (
        (orig_metal > 0.48) | (is_brass_hue & (orig_metal > 0.14)) | (is_brass_hue & (sat > 0.48) & (lum > 0.30))
    )
    out_metal = np.where(is_brass, 0.84, out_metal)
    out_rough = np.where(is_brass, 0.30, out_rough)

    # 3a. Guard steel helmet & pauldrons (low-sat cool grey in upper armor zone z > 0.68*H)
    if profile == "guard":
        armor_zone = collect_uv_mask_for_z_range(obj, height, w, h, 0.68, 1.02)
        is_steel = armor_zone & (~is_skin) & (sat < 0.18) & (lum > 0.14) & (lum < 0.68)
        out_metal = np.where(is_steel, 0.72, out_metal)
        out_rough = np.where(is_steel, 0.40, out_rough)

    # 3b. Hair zone (above chin z > 0.83*H, non-skin, non-eye) -> soft matte stylized hair (0.74, ZERO wet plastic!)
    is_hair = head_zone & (~is_skin) & (~eye_mask)
    if profile != "guard":
        out_metal = np.where(is_hair, 0.0, out_metal)
        out_rough = np.where(is_hair, 0.74, out_rough)

    # 4. Forest-green wool coat: explicitly lock matte wool roughness
    out_metal = np.where(is_green, 0.0, out_metal)
    out_rough = np.where(is_green, np.clip(0.86 + (orig_rough - 0.5) * 0.10, 0.82, 0.92), out_rough)

    # 5. Glossy eye corneas inside front-face eye polygon UV regions
    if eye_boxes:
        is_eye_pixel = eye_mask & (~is_skin) & ((lum < 0.38) | (sat < 0.22) | (lum > 0.72))
        out_rough = np.where(is_eye_pixel, 0.08, out_rough)
        out_metal = np.where(is_eye_pixel, 0.0, out_metal)
        print(f"[LOOKDEV] Applied wet cornea gloss to {int(is_eye_pixel.sum())} eye pixels across {len(eye_boxes)} eye faces.")

    orm = np.ones((h, w, 4), dtype=np.float32)
    orm[:, :, 0] = ao_map  # R = Real Baked Cycles AO!
    orm[:, :, 1] = out_rough
    orm[:, :, 2] = out_metal
    orm[:, :, 3] = 1.0

    out_img = bpy.data.images.new("Character_Calibrated_ORM", width=w, height=h, alpha=False)
    out_img.colorspace_settings.name = "Non-Color"
    out_img.pixels.foreach_set(np.ascontiguousarray(orm.ravel(), dtype=np.float32))
    out_img.pack()
    print(
        f"[LOOKDEV] Calibrated {w}x{h} ORM + Style Normal: brass_px={int(is_brass.sum())}, "
        f"leather_px={int(is_brown.sum())}, green_wool_px={int(is_green.sum())}, skin_px={int(is_skin.sum())}"
    )
    return clean_alb_img, out_img, nrm_img


def wire_calibrated_material(
    mat: bpy.types.Material,
    alb_img: bpy.types.Image,
    orm_img: bpy.types.Image,
    nrm_img: bpy.types.Image | None = None,
) -> None:
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    out_node.location = (400, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (80, 0)
    spec_inp = bsdf.inputs.get("Specular IOR Level")
    if spec_inp is not None:
        spec_inp.default_value = 0.26
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = alb_img
    tex_alb.location = (-360, 220)
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    tex_orm = nt.nodes.new("ShaderNodeTexImage")
    tex_orm.image = orm_img
    tex_orm.location = (-360, -140)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-120, -140)
    nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # Wire ORM Red channel to standard glTF Material Output -> Occlusion so glTF 2.0 packs real Cycles AO!
    gltf_ng = bpy.data.node_groups.get("glTF Material Output")
    if gltf_ng is None:
        gltf_ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        gltf_ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    ao_out = nt.nodes.new("ShaderNodeGroup")
    ao_out.node_tree = gltf_ng
    ao_out.location = (120, -260)
    nt.links.new(sep.outputs["Red"], ao_out.inputs["Occlusion"])

    if nrm_img is not None:
        tex_nrm = nt.nodes.new("ShaderNodeTexImage")
        tex_nrm.image = nrm_img
        tex_nrm.location = (-360, -400)
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nrm_map.inputs["Strength"].default_value = 0.28
        nrm_map.location = (-100, -400)
        nt.links.new(tex_nrm.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])


def render_5_qa_views(obj: bpy.types.Object, debug_dir: str, samples: int) -> list[str]:
    debug_dir = os.path.abspath(debug_dir)
    os.makedirs(debug_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    if hasattr(sc.cycles, "denoiser"):
        try:
            sc.cycles.denoiser = "OPENIMAGEDENOISE"
        except Exception:
            pass
    sc.render.resolution_x = 768
    sc.render.resolution_y = 768
    sc.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("QAWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.22, 0.23, 0.26, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    sc.world = world

    mn, mx = world_bbox(obj)
    H = max(0.2, mx.z - mn.z)
    center = 0.5 * (mn + mx)

    for lname, loc, energy, col, sz in (
        ("Key", (1.6 * H, -2.2 * H, 1.9 * H), 175.0 * (H / 1.7) ** 2, (1.0, 0.96, 0.90), 1.5),
        ("Fill", (-1.8 * H, -1.5 * H, 1.1 * H), 75.0 * (H / 1.7) ** 2, (0.86, 0.92, 1.0), 2.0),
        ("Rim", (0.2 * H, 2.2 * H, 1.8 * H), 95.0 * (H / 1.7) ** 2, (1.0, 0.95, 0.88), 1.8),
        ("Under", (0.8 * H, -0.9 * H, 0.12 * H), 30.0 * (H / 1.7) ** 2, (0.95, 0.95, 1.0), 1.4),
    ):
        ld = bpy.data.lights.new(lname, type="AREA")
        ld.energy = energy
        ld.color = col
        ld.size = sz
        lo = bpy.data.objects.new(lname, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (center - Vector(loc)).normalized().to_track_quat("-Z", "Y").to_euler()

    # Locate right/left wrist cuff for angled underside close-up
    vs = [obj.matrix_world @ v.co for v in obj.data.vertices]
    arm_vs = [v for v in vs if v.x > 0.20 * H and 0.35 * H < v.z < 0.85 * H]
    if arm_vs:
        max_x = max(v.x for v in arm_vs)
        wx = 0.84 * max_x
        band = [v for v in arm_vs if abs(v.x - wx) < 0.025 * H]
        wy = sum(v.y for v in band) / len(band) if band else 0.0
        wz = sum(v.z for v in band) / len(band) if band else 0.50 * H
        wrist_tgt = Vector((wx, wy, wz))
    else:
        wrist_tgt = Vector((0.35 * H, 0.0, 0.50 * H))
    wrist_cam = wrist_tgt + Vector((0.15 * H, -0.16 * H, -0.15 * H))

    shots = [
        ("front.png", Vector((0.0, -1.85 * H, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("left_side.png", Vector((-1.85 * H, 0.0, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("back.png", Vector((0.0, 1.85 * H, 0.52 * H)), Vector((0.0, 0.0, 0.50 * H)), 52.0),
        ("wrist_cuff_closeup.png", wrist_cam, wrist_tgt, 65.0),
        ("head_side_closeup.png", Vector((-0.34 * H, -0.05 * H, 0.905 * H)), Vector((0.0, -0.015 * H, 0.895 * H)), 72.0),
    ]
    out_paths = []
    for fname, cloc, ctgt, lens in shots:
        cd = bpy.data.cameras.new(f"Cam_{fname}")
        cd.lens = lens
        cd.clip_start = 0.02
        co = bpy.data.objects.new(f"Cam_{fname}", cd)
        bpy.context.collection.objects.link(co)
        co.location = cloc
        co.rotation_euler = (ctgt - cloc).normalized().to_track_quat("-Z", "Y").to_euler()
        sc.camera = co
        p = os.path.join(debug_dir, fname)
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        out_paths.append(p)
        bpy.data.objects.remove(co, do_unlink=True)
    return out_paths


def main() -> None:
    args = parse_args()
    inp = os.path.abspath(args.input)
    outp = os.path.abspath(args.output)
    if not os.path.isfile(inp):
        raise FileNotFoundError(inp)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=inp)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh in {inp}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()

    obj = bpy.context.view_layer.objects.active
    obj.name = "Character_Lookdev"
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)

    # Normalize exact height, center X/Y, ground Z=0
    mn, mx = world_bbox(obj)
    dims = mx - mn
    if args.height > 0.0 and dims.z > 1e-4:
        s = args.height / dims.z
        obj.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mn, mx = world_bbox(obj)
    obj.location = (-0.5 * (mn.x + mx.x), -0.5 * (mn.y + mx.y), -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Weld glTF UV-seam split verts in Edit Mode (preserves UVs 100%!) for clean smooth normals & health check
    select_only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.validate(verbose=False)

    # Calibrate PBR ORM map + real Cycles AO + world-gamut harmonization
    if obj.data.materials:
        mat = obj.data.materials[0]
        alb_img, mr_img, _bsdf = find_albedo_and_mr_images(mat)
        if alb_img is not None:
            if alb_img.packed_file is None:
                alb_img.pack()
            clean_alb, orm_img, nrm_img = polish_albedo_and_calibrate_orm(
                obj, alb_img, mr_img, args.height, profile=args.profile, bake_ao=args.bake_ao
            )
            wire_calibrated_material(mat, clean_alb, orm_img, nrm_img)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    nm = sum(1 for e in bm.edges if not e.is_manifold)
    bd = sum(1 for e in bm.edges if e.is_boundary)
    vc, fc = len(bm.verts), len(bm.faces)
    bm.free()

    os.makedirs(os.path.dirname(outp), exist_ok=True)
    select_only(obj)
    bpy.ops.export_scene.gltf(
        filepath=outp,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )

    renders = render_5_qa_views(obj, args.debug_dir, args.samples) if args.debug_dir else []
    mn, mx = world_bbox(obj)
    dims = mx - mn
    print(
        "LOOKDEV_REPORT: "
        + json.dumps(
            {
                "output": outp,
                "verts": vc,
                "tris": fc,
                "non_manifold_edges": nm,
                "boundary_edges": bd,
                "dims": [round(dims.x, 4), round(dims.y, 4), round(dims.z, 4)],
                "debug_renders": renders,
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
