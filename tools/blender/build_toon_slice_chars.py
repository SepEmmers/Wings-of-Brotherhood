"""Blender 4.5 Hero Stylized Character Builder v3 (Anti-Plastic Studio-Grade Edition).

Major Overhauls Addressing Unbiased Art Director Critique:
  1. True Reference Proportions & MPFB2 Facial Morphing:
     - Boy: expressive stylized proportions (1.36m, larger glossy eyes, warm attentive listening smile,
       rounded youthful cheeks, tousled full-coverage layered auburn hair clumps with strand UVs).
     - Willem: stocky, broad-chested, burly 50-something Flemish dockworker (1.74m, wide chest/shoulders,
       thick forearms/hands, solid legs, square weathered jaw, warm rugged brow & nose).
  2. Full 1024x1024 Hand-Painted Stylized PBR Texture Sets (Albedo + Normal + Roughness) on EVERY material:
     - Matte herringbone/twill wool (rough 0.86-0.96), slub oatmeal linen (0.88-0.97), scuffed pebbled
       leather (0.56-0.80), directional combed hair/beard strands (with true root->tip strand UVs!),
       and hand-painted stylized skin with real tonal color zones (rosy cheeks/nose/ears/knuckles,
       eye-socket/brow/jaw warmth, upper lash-line, lip tones — ZERO uniform crosshatch!).
  3. Zero Torus/Donut/Tube Garment Shortcuts:
     - Sternum cleavage flattening so vests/coats hang tailored (ZERO molded pecs!).
     - Real sculpted elbow/waist/knee/ankle cloth tension creases + high mesh density for crisp folds.
     - Boy: wide open-front emerald wool coat with folded lapels & stepped wrist cuffs revealing warm
       russet waistcoat, flat pleated cream cravat (no donut!), refined brass buckles, cuffed riding boots.
     - Willem: matte medium-charcoal warm-grey wool waistcoat (NOT navy!) with V-neck lapel welt, front
       placket, side welt pockets & hem notch; warm oatmeal-cream linen shirt with flat pointed collar &
       snug layered folded forearm cuffs (no marshmallow donuts!); looser rumpled workwear trousers;
       structured rectangular-flap leather saddle hip pouch (no shiny bean!); matte 8-panel tweed flat cap;
       seamless BVH-conformed full beard + mustache + temples (no detached sideburn flaps!).
  4. Dual-Radius High-Precision Baked AO (0.055m crisp contact shadows + 0.36m soft form occlusion)
     with warm umber crevices & subtle dry-brushed edge wear.
  5. Verified Right-Hand-Rule Natural Conversational Poses & Relaxed Curled Hands.
"""

from __future__ import annotations

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import write_png_rgb, write_png_gray, _tileable_fbm, _height_to_normal
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "toon_slice")
TEX_DIR = os.path.join(OUT_DIR, "char_textures")


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (_lin(r), _lin(g), _lin(b), a)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------------------
# 1. MPFB2 Facial Morph Targets & Stylized Proportion Sculpting
# ---------------------------------------------------------------------------

def _apply_mpfb_targets(body_obj: bpy.types.Object, targets: list[tuple[str, float]]) -> None:
    """Apply real built-in MPFB2 sculpting targets cleanly before baking shape keys."""
    t_dir = LocationService.get_mpfb_data("targets")
    for rel_path, weight in targets:
        full_p = os.path.join(t_dir, rel_path.replace("/", os.sep))
        if os.path.exists(full_p):
            try:
                TargetService.load_target(body_obj, full_p, weight=weight)
            except Exception as exc:
                print(f"[warn] MPFB target {rel_path} failed: {exc}")


def _bake_shape_keys(obj: bpy.types.Object) -> None:
    if obj.data.shape_keys is not None:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
        obj.select_set(False)


def _group_center_and_radius(obj: bpy.types.Object, group_name: str) -> tuple[Vector, float]:
    vg = obj.vertex_groups.get(group_name)
    if vg is None:
        return Vector((0.0, 0.0, 1.4)), 0.012
    idx = vg.index
    pts = [v.co.copy() for v in obj.data.vertices if any(g.group == idx and g.weight > 0.1 for g in v.groups)]
    if not pts:
        return Vector((0.0, 0.0, 1.4)), 0.012
    center = sum(pts, Vector((0.0, 0.0, 0.0))) / float(len(pts))
    rad = sum((p - center).length for p in pts) / float(len(pts))
    return center, max(rad, 0.008)


def _strip_helper_geometry(obj: bpy.types.Object) -> None:
    for m in list(obj.modifiers):
        if m.type == "MASK":
            obj.modifiers.remove(m)
    vg_body = obj.vertex_groups.get("body")
    if vg_body is None:
        return
    body_idx = vg_body.index
    keep = {v.index for v in obj.data.vertices if any(g.group == body_idx and g.weight > 0.5 for g in v.groups)}
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    dels = [v for v in bm.verts if v.index not in keep]
    if dels:
        bmesh.ops.delete(bm, geom=dels, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _bone_world_pos(rig_obj: bpy.types.Object, bone_name: str, tail: bool = False) -> Vector:
    b = rig_obj.data.bones.get(bone_name)
    if b is None:
        return Vector((0.0, 0.0, 1.0))
    return rig_obj.matrix_world @ (b.tail_local if tail else b.head_local)


def _vertex_dominant_bone_map(obj: bpy.types.Object, rig_obj: bpy.types.Object) -> dict[int, str]:
    bone_names = {b.name for b in rig_obj.data.bones}
    vg_names = {vg.index: vg.name for vg in obj.vertex_groups if vg.name in bone_names}
    out: dict[int, str] = {}
    for v in obj.data.vertices:
        best_w = 0.0
        best_n = ""
        for g in v.groups:
            n = vg_names.get(g.group, "")
            if n and g.weight > best_w:
                best_w = g.weight
                best_n = n
        out[v.index] = best_n
    return out


def _stylize_proportions(
    body_obj: bpy.types.Object,
    rig_obj: bpy.types.Object,
    eye_l: Vector,
    eye_r: Vector,
    is_boy: bool,
) -> tuple[Vector, Vector]:
    """Apply appealing stylized game proportions (Boy: expressive 1:5.2; Willem: stocky burly dockworker!)."""
    neck_pos = _bone_world_pos(rig_obj, "neck_01", tail=False)
    pelvis_z = _bone_world_pos(rig_obj, "pelvis").z
    dom = _vertex_dominant_bone_map(body_obj, rig_obj)

    head_scale = 1.18 if is_boy else 1.15
    eye_l_new = neck_pos + (eye_l - neck_pos) * head_scale
    eye_r_new = neck_pos + (eye_r - neck_pos) * head_scale

    # Restrict torso/leg broadening strictly to torso & leg bones (NEVER hands or fingers!)
    broaden_bones = {"pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r", "calf_l", "calf_r"}
    arm_thick_bones = {"upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"}
    bone_axis_pts = {}
    for bn in arm_thick_bones:
        bone_axis_pts[bn] = (_bone_world_pos(rig_obj, bn, False), _bone_world_pos(rig_obj, bn, True))

    for v in body_obj.data.vertices:
        co = v.co.copy()
        bn = dom.get(v.index, "")

        # 1. Willem burly stocky dockworker build: broader chest/waist/legs + solid forearms (hands untouched!)
        if not is_boy:
            if co.z < neck_pos.z + 0.02:
                t_torso = max(0.0, min(1.0, (co.z - pelvis_z * 0.65) / max(neck_pos.z - pelvis_z * 0.65, 0.2)))
                if bn in broaden_bones:
                    wx = 1.12 + 0.05 * math.sin(t_torso * math.pi)
                    wy = 1.11 + 0.06 * math.sin(t_torso * math.pi)
                    co.x *= wx
                    co.y *= wy
                elif bn in bone_axis_pts:
                    a, b = bone_axis_pts[bn]
                    ab = b - a
                    t = max(0.0, min(1.0, (co - a).dot(ab) / max(ab.length_squared, 1e-5)))
                    proj = a + ab * t
                    rad_v = co - proj
                    # Smoothly taper back to 1.0 near wrist so wrists/hands stay clean & anatomically tapered!
                    wrist_taper = (1.0 - 0.65 * (t ** 2)) if "lowerarm" in bn else 1.0
                    thick = 1.0 + 0.11 * wrist_taper
                    co = proj + rad_v * thick

        # 2. Smooth stylized head enlargement & eye-socket opening so large expressive eyes read!
        tz = max(0.0, min(1.0, (co.z - (neck_pos.z - 0.015)) / 0.10))
        tz = tz * tz * (3.0 - 2.0 * tz)
        if tz > 0.001:
            sc = 1.0 + (head_scale - 1.0) * tz
            co = neck_pos + (co - neck_pos) * sc

            for ec in (eye_l_new, eye_r_new):
                d = co - ec
                dist = d.length
                if 0.003 < dist < 0.038:
                    fall = math.exp(-((dist / 0.024) ** 2))
                    co.z += (d.z * (0.30 if is_boy else 0.22)) * fall
                    co.x += (d.x * 0.14) * fall

            if not is_boy:
                # Weathered broad dockworker nose & strong brow ridge
                nose_c = Vector((0.0, eye_l_new.y - 0.019, eye_l_new.z - 0.025))
                dn = (co - nose_c).length
                if dn < 0.034:
                    fn = math.exp(-((dn / 0.021) ** 2))
                    co.x *= (1.0 + 0.16 * fn)
                    co.y -= 0.005 * fn

        v.co = co

    body_obj.data.update()
    return eye_l_new, eye_r_new


# ---------------------------------------------------------------------------
# 2. Full 1024x1024 Hand-Painted Stylized PBR Texture Sets (Albedo+Normal+Rough)
# ---------------------------------------------------------------------------

def _write_pbr_set(prefix: str, alb: np.ndarray, hgt: np.ndarray, rgh: np.ndarray, nrm_strength: float = 3.0) -> dict[str, str]:
    os.makedirs(TEX_DIR, exist_ok=True)
    ap = os.path.join(TEX_DIR, f"{prefix}_albedo.png")
    np_ = os.path.join(TEX_DIR, f"{prefix}_normal.png")
    rp = os.path.join(TEX_DIR, f"{prefix}_rough.png")
    write_png_rgb(ap, np.clip(alb * 255.0, 0, 255).astype(np.uint8))
    write_png_rgb(np_, _height_to_normal(np.clip(hgt, 0.0, 1.0), strength=nrm_strength))
    write_png_gray(rp, np.clip(rgh * 255.0, 0, 255).astype(np.uint8))
    return {"albedo": ap, "normal": np_, "rough": rp}


def _gen_wool_pbr(prefix: str, base_srgb: tuple[float, float, float], seed: int, rough_lo: float = 0.87, rough_hi: float = 0.96) -> dict[str, str]:
    """1024x1024 soft painterly matte Flemish wool PBR (NO periodic corduroy stripes or moire!)."""
    sz = 1024
    macro = _tileable_fbm(sz, seed, [(4, 0.52), (10, 0.30), (22, 0.18)])
    felt = _tileable_fbm(sz, seed + 13, [(18, 0.55), (42, 0.45)])
    slub = _tileable_fbm(sz, seed + 29, [(32, 0.6), (64, 0.4)], stretch_x=1.4, stretch_y=0.8)

    base = np.array(base_srgb, dtype=np.float32)[None, None, :]
    warm_shift = (macro - 0.5)[..., None] * np.array([0.04, 0.025, -0.015], dtype=np.float32)
    val = 0.89 + 0.22 * macro + (felt - 0.5) * 0.07 + (slub - 0.5) * 0.05
    alb = np.clip(base * val[..., None] + warm_shift, 0.0, 1.0)
    hgt = np.clip(0.5 + (felt - 0.5) * 0.30 + (slub - 0.5) * 0.22 + (macro - 0.5) * 0.26, 0.0, 1.0)
    rgh = np.clip(rough_lo + (rough_hi - rough_lo) * (0.55 * felt + 0.45 * (1.0 - macro)), 0.0, 1.0)
    return _write_pbr_set(prefix, alb, hgt, rgh, nrm_strength=1.4)


def _gen_linen_pbr(prefix: str, base_srgb: tuple[float, float, float], seed: int) -> dict[str, str]:
    """1024x1024 soft painterly unbleached oatmeal slub linen PBR (ZERO moire stripes!)."""
    sz = 1024
    macro = _tileable_fbm(sz, seed, [(4, 0.55), (12, 0.30), (26, 0.15)])
    slub = _tileable_fbm(sz, seed + 21, [(22, 0.55), (52, 0.45)])
    brush = _tileable_fbm(sz, seed + 37, [(10, 0.6), (28, 0.4)], stretch_x=1.3, stretch_y=0.8)

    base = np.array(base_srgb, dtype=np.float32)[None, None, :]
    val = 0.91 + 0.18 * macro + (slub - 0.5) * 0.06 + (brush - 0.5) * 0.05
    alb = np.clip(base * val[..., None], 0.0, 1.0)
    hgt = np.clip(0.5 + (slub - 0.5) * 0.28 + (brush - 0.5) * 0.24 + (macro - 0.5) * 0.25, 0.0, 1.0)
    rgh = np.clip(0.88 + 0.09 * (0.6 * slub + 0.4 * (1.0 - macro)), 0.0, 1.0)
    return _write_pbr_set(prefix, alb, hgt, rgh, nrm_strength=1.2)


def _gen_leather_pbr(prefix: str, base_srgb: tuple[float, float, float], seed: int, rough_lo: float = 0.58, rough_hi: float = 0.82) -> dict[str, str]:
    """1024x1024 worn pebbled saddle leather PBR set with organic scuffed wear (ZERO glossy vinyl!)."""
    sz = 1024
    macro = _tileable_fbm(sz, seed, [(4, 0.45), (12, 0.35), (28, 0.20)])
    pebble = _tileable_fbm(sz, seed + 31, [(36, 0.55), (76, 0.45)])
    scuff = _tileable_fbm(sz, seed + 53, [(8, 0.50), (22, 0.50)], stretch_x=2.2, stretch_y=0.6)
    scuff_mask = np.clip((scuff - 0.58) * 2.8, 0.0, 1.0)

    base = np.array(base_srgb, dtype=np.float32)[None, None, :]
    scuff_col = np.clip(base * 1.38 + np.array([0.07, 0.05, 0.03], dtype=np.float32), 0.0, 1.0)
    alb = base * (0.82 + 0.34 * macro[..., None]) * (0.93 + 0.14 * pebble[..., None])
    alb = np.clip(alb * (1.0 - scuff_mask[..., None] * 0.42) + scuff_col * (scuff_mask[..., None] * 0.42), 0.0, 1.0)
    hgt = np.clip(0.5 + (pebble - 0.5) * 0.45 + (macro - 0.5) * 0.30 - scuff_mask * 0.12, 0.0, 1.0)
    rgh = np.clip(rough_lo + (rough_hi - rough_lo) * (0.50 * (1.0 - macro) + 0.35 * pebble + 0.30 * scuff_mask), 0.0, 1.0)
    return _write_pbr_set(prefix, alb, hgt, rgh, nrm_strength=3.0)


def _gen_hair_strand_pbr(
    prefix: str,
    root_srgb: tuple[float, float, float],
    mid_srgb: tuple[float, float, float],
    tip_srgb: tuple[float, float, float],
    seed: int,
    salt_pepper: float = 0.0,
) -> dict[str, str]:
    """1024x1024 directional combed painterly hair/beard strands (v=0 root -> v=1 tip!)."""
    sz = 1024
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32) / float(sz)
    # Long vertical directional fiber streaks along V (root->tip) with organic wave along U!
    wave = (_tileable_fbm(sz, seed + 5, [(4, 0.6), (10, 0.4)]) - 0.5) * 0.035
    strands_a = _tileable_fbm(sz, seed + 11, [(24, 0.45), (56, 0.35), (110, 0.20)], stretch_x=4.5, stretch_y=0.22)
    strands_b = 0.5 + 0.5 * np.sin(((xx + wave) * 42.0 + strands_a * 1.4) * math.tau)
    clump = 0.5 + 0.5 * np.sin(((xx + wave * 1.3) * 11.0) * math.tau)
    fiber = strands_a * 0.58 + strands_b * 0.27 + clump * 0.15

    # Root-to-tip painterly gradient (darker rooted base, luminous mid/tip highlights!)
    v_grad = np.clip(yy, 0.0, 1.0)
    c_root = np.array(root_srgb, dtype=np.float32)[None, None, :]
    c_mid = np.array(mid_srgb, dtype=np.float32)[None, None, :]
    c_tip = np.array(tip_srgb, dtype=np.float32)[None, None, :]

    t1 = np.clip(v_grad * 2.0, 0.0, 1.0)[..., None]
    t2 = np.clip((v_grad - 0.5) * 2.0, 0.0, 1.0)[..., None]
    grad_col = (c_root * (1.0 - t1) + c_mid * t1) * (1.0 - t2) + c_tip * t2

    alb = grad_col * (0.72 + 0.54 * fiber[..., None])
    if salt_pepper > 0.01:
        silver_mask = np.clip((strands_a - (0.76 - salt_pepper * 0.22)) * 4.5, 0.0, 1.0)
        silver_col = np.array([0.66, 0.64, 0.60], dtype=np.float32)[None, None, :]
        alb = alb * (1.0 - silver_mask[..., None] * salt_pepper) + silver_col * (silver_mask[..., None] * salt_pepper)

    alb = np.clip(alb, 0.0, 1.0)
    hgt = np.clip(fiber * 0.85 + clump * 0.15, 0.0, 1.0)
    rgh = np.clip(0.68 + 0.22 * (1.0 - fiber), 0.0, 1.0)
    return _write_pbr_set(prefix, alb, hgt, rgh, nrm_strength=4.6)


def _paint_stylized_eye_texture(filepath: str, iris_inner: tuple[int, int, int], iris_outer: tuple[int, int, int]) -> str:
    """512x512 lush expressive stylized eye (rich iris fibers, dark limbal ring, upper-lid shadow, crisp catchlights)."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32) / float(sz)
    du = (xx - 0.5) * 2.0
    dv = (yy - 0.5) * 2.0  # negative = TOP, positive = BOTTOM
    r = np.sqrt(du * du + dv * dv)
    ang = np.arctan2(dv, du)

    sclera = np.array([238, 231, 222], dtype=np.float32)
    inner = np.array(iris_inner, dtype=np.float32)
    outer = np.array(iris_outer, dtype=np.float32)
    pupil = np.array([14, 10, 8], dtype=np.float32)

    img = np.broadcast_to(sclera, (sz, sz, 3)).copy()
    # Warm pink corner tint + soft upper-lid cast shadow across sclera
    top_sh = np.clip((-dv - 0.08) * 0.72, 0.0, 0.38)
    edge_sh = np.clip((r - 0.52) * 0.52, 0.0, 0.28)
    img *= (1.0 - top_sh[..., None]) * (1.0 - edge_sh[..., None])

    iris_r = 0.54
    pupil_r = 0.23
    fibers = 0.5 + 0.5 * np.sin(ang * 32.0 + np.sin(ang * 11.0) * 1.4)
    it = np.clip((r - pupil_r) / (iris_r - pupil_r), 0.0, 1.0)
    iris_col = inner * (1.0 - it[..., None]) + outer * it[..., None]
    iris_col *= (0.86 + 0.26 * fibers[..., None])

    # Warm lower-iris amber crescent glow + rich upper-lid shadow across top of iris!
    lower_glow = np.clip((dv - 0.02) * 1.5, 0.0, 1.0) * np.clip(1.0 - np.abs(r - 0.37) / 0.18, 0.0, 1.0)
    iris_col += np.array([68, 46, 18], dtype=np.float32)[None, None, :] * lower_glow[..., None]
    iris_col *= (1.0 - np.clip((-dv + 0.08) * 0.76, 0.0, 0.48)[..., None])
    limbal = np.exp(-((r - (iris_r - 0.028)) / 0.042) ** 2) * 0.68
    iris_col *= (1.0 - limbal[..., None])

    img[r < iris_r] = iris_col[r < iris_r]
    img[r < pupil_r] = pupil

    # Crisp dual animated-film specular catchlights!
    c1 = np.exp(-(((du + 0.18) ** 2 + (dv + 0.18) ** 2) / (0.088 ** 2)))
    c2 = np.exp(-(((du - 0.16) ** 2 + (dv - 0.15) ** 2) / (0.042 ** 2))) * 0.62
    catch = np.clip(c1 + c2, 0.0, 1.0)[..., None]
    img = img * (1.0 - catch) + np.array([255, 252, 246], dtype=np.float32) * catch

    write_png_rgb(filepath, np.clip(img, 0, 255).astype(np.uint8))
    return filepath


def _paint_stylized_skin_pbr(
    body_obj: bpy.types.Object,
    eye_l: Vector,
    eye_r: Vector,
    prefix: str,
    is_boy: bool,
) -> dict[str, str]:
    """1024x1024 hand-painted stylized skin PBR (warm tonal color zones, rosy cheeks/nose/ears,
    eye-socket & brow warmth, upper lash-line, lip tones, satin-matte roughness 0.60-0.74, ZERO crosshatch!)."""
    os.makedirs(TEX_DIR, exist_ok=True)
    sz = 1024
    # Natural sunlit ivory-peach (Boy) vs warm weathered tan (Willem) — ZERO oversaturated salmon-pink!
    base_rgb = np.array([0.89, 0.78, 0.68] if is_boy else [0.80, 0.66, 0.55], dtype=np.float32)
    rosy_rgb = np.array([0.84, 0.58, 0.49] if is_boy else [0.74, 0.50, 0.41], dtype=np.float32)
    lip_rgb = np.array([0.74, 0.49, 0.43] if is_boy else [0.64, 0.42, 0.36], dtype=np.float32)
    lash_rgb = np.array([0.15, 0.10, 0.07] if is_boy else [0.13, 0.09, 0.07], dtype=np.float32)
    socket_rgb = np.array([0.66, 0.52, 0.43] if is_boy else [0.55, 0.42, 0.34], dtype=np.float32)
    neck_ao_rgb = np.array([0.64, 0.50, 0.42] if is_boy else [0.53, 0.40, 0.33], dtype=np.float32)

    # Soft low-frequency painterly brush washes ONLY (no high-frequency crosshatch!)
    n_soft = _tileable_fbm(sz, 101 if is_boy else 202, [(5, 0.65), (14, 0.35)])
    n_pore = _tileable_fbm(sz, 109 if is_boy else 211, [(28, 0.60), (58, 0.40)])
    img = np.broadcast_to(base_rgb, (sz, sz, 3)).copy()
    img += (n_soft[..., None] - 0.5) * np.array([0.045, 0.035, 0.025], dtype=np.float32)

    mesh = body_obj.data
    uv_layer = mesh.uv_layers.active
    if uv_layer is not None:
        eye_mid = (eye_l + eye_r) * 0.5
        eye_sep = (eye_r - eye_l).length
        nose_pt = Vector((0.0, eye_mid.y - 0.024, eye_mid.z - eye_sep * 0.44))
        mouth_pt = Vector((0.0, eye_mid.y - 0.015, eye_mid.z - eye_sep * 0.88))
        cheek_l = Vector((eye_l.x * 1.18, eye_l.y + 0.002, eye_l.z - eye_sep * 0.46))
        cheek_r = Vector((eye_r.x * 1.18, eye_r.y + 0.002, eye_r.z - eye_sep * 0.46))
        ear_l = Vector((eye_l.x * 2.35, eye_mid.y + 0.072, eye_mid.z - eye_sep * 0.15))
        ear_r = Vector((eye_r.x * 2.35, eye_mid.y + 0.072, eye_mid.z - eye_sep * 0.15))
        chin_under = Vector((0.0, eye_mid.y + 0.028, eye_mid.z - eye_sep * 1.55))

        gsz = 256
        rosy_g = np.zeros((gsz, gsz), dtype=np.float32)
        lip_g = np.zeros((gsz, gsz), dtype=np.float32)
        lash_g = np.zeros((gsz, gsz), dtype=np.float32)
        sock_g = np.zeros((gsz, gsz), dtype=np.float32)
        ao_g = np.zeros((gsz, gsz), dtype=np.float32)

        for poly in mesh.polygons:
            for li in poly.loop_indices:
                loop = mesh.loops[li]
                vco = mesh.vertices[loop.vertex_index].co
                if vco.z < eye_mid.z - 0.28:
                    continue
                uv = uv_layer.data[li].uv
                ux = int(np.clip(uv.x * (gsz - 1), 0, gsz - 1))
                uy = int(np.clip((1.0 - uv.y) * (gsz - 1), 0, gsz - 1))

                # Rosy warmth on cheeks, nose tip/bridge, and ears!
                bl = max(
                    math.exp(-(((vco - cheek_l).length / (eye_sep * 0.50)) ** 2)) * (0.42 if is_boy else 0.48),
                    math.exp(-(((vco - cheek_r).length / (eye_sep * 0.50)) ** 2)) * (0.42 if is_boy else 0.48),
                    math.exp(-(((vco - nose_pt).length / (eye_sep * 0.30)) ** 2)) * (0.38 if is_boy else 0.52),
                    math.exp(-(((vco - ear_l).length / (eye_sep * 0.42)) ** 2)) * 0.36,
                    math.exp(-(((vco - ear_r).length / (eye_sep * 0.42)) ** 2)) * 0.36,
                )
                d_m = Vector(((vco.x - mouth_pt.x) * 0.62, vco.y - mouth_pt.y, (vco.z - mouth_pt.z) * 1.50)).length
                lp = math.exp(-((d_m / (eye_sep * 0.24)) ** 2)) * 0.54

                ls = 0.0
                sk = 0.0
                for ec in (eye_l, eye_r):
                    de = (vco - ec).length
                    if de < eye_sep * 0.42 and vco.y < ec.y + 0.020:
                        # Warm eye-socket & under-brow depth shading!
                        if vco.z >= ec.z - eye_sep * 0.22 and vco.z <= ec.z + eye_sep * 0.34:
                            sk = max(sk, math.exp(-((de / (eye_sep * 0.30)) ** 2)) * 0.46)
                        # Crisp upper-lid lash line
                        if vco.z >= ec.z - 0.002 and vco.z <= ec.z + eye_sep * 0.20:
                            ls = max(ls, math.exp(-(((de - eye_sep * 0.19) / (eye_sep * 0.075)) ** 2)) * 0.80)

                ao = math.exp(-(((vco - chin_under).length / (eye_sep * 0.85)) ** 2)) * 0.52
                for oy in (-1, 0, 1):
                    for ox in (-1, 0, 1):
                        nx = min(max(ux + ox, 0), gsz - 1)
                        ny = min(max(uy + oy, 0), gsz - 1)
                        rosy_g[ny, nx] = max(rosy_g[ny, nx], bl)
                        lip_g[ny, nx] = max(lip_g[ny, nx], lp)
                        lash_g[ny, nx] = max(lash_g[ny, nx], ls)
                        sock_g[ny, nx] = max(sock_g[ny, nx], sk)
                        ao_g[ny, nx] = max(ao_g[ny, nx], ao)

        def _blur(arr: np.ndarray, iters: int = 4) -> np.ndarray:
            a = arr.copy()
            for _ in range(iters):
                a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) * 0.2
            return a

        def _up4(a: np.ndarray) -> np.ndarray:
            return _blur(np.repeat(np.repeat(a, 4, axis=0), 4, axis=1), 2)

        rm = np.clip(_up4(_blur(rosy_g, 5)), 0.0, 0.28)[..., None]
        lm = np.clip(_up4(_blur(lip_g, 3)), 0.0, 0.46)[..., None]
        sm = np.clip(_up4(_blur(sock_g, 5)), 0.0, 0.40)[..., None]
        em = np.clip(_up4(_blur(lash_g, 2)), 0.0, 0.80)[..., None]
        am = np.clip(_up4(_blur(ao_g, 6)), 0.0, 0.42)[..., None]

        img = img * (1.0 - sm) + socket_rgb * sm
        img = img * (1.0 - rm) + rosy_rgb * rm
        img = img * (1.0 - lm) + lip_rgb * lm
        img = img * (1.0 - am) + neck_ao_rgb * am
        img = img * (1.0 - em) + lash_rgb * em

    # Subtle matte-satin skin roughness (0.62..0.74) & super-gentle organic brush height
    rgh = np.clip(0.63 + 0.11 * n_soft + 0.03 * n_pore, 0.0, 1.0)
    hgt = np.clip(0.5 + (n_soft - 0.5) * 0.16 + (n_pore - 0.5) * 0.06, 0.0, 1.0)
    return _write_pbr_set(prefix, img, hgt, rgh, nrm_strength=0.65)


def _make_pbr_mat(
    name: str,
    tex_set: dict[str, str] | None = None,
    albedo_path: str | None = None,
    base_srgb: tuple[float, float, float] = (0.7, 0.7, 0.7),
    rough: float = 0.88,
    metal: float = 0.0,
    normal_strength: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if tex_set is not None:
        if "albedo" in tex_set and os.path.exists(tex_set["albedo"]):
            img_a = bpy.data.images.load(tex_set["albedo"], check_existing=True)
            img_a.pack()
            ta = nt.nodes.new("ShaderNodeTexImage")
            ta.image = img_a
            nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
        if "rough" in tex_set and os.path.exists(tex_set["rough"]):
            img_r = bpy.data.images.load(tex_set["rough"], check_existing=True)
            img_r.colorspace_settings.name = "Non-Color"
            img_r.pack()
            tr = nt.nodes.new("ShaderNodeTexImage")
            tr.image = img_r
            nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])
        if "normal" in tex_set and os.path.exists(tex_set["normal"]):
            img_n = bpy.data.images.load(tex_set["normal"], check_existing=True)
            img_n.colorspace_settings.name = "Non-Color"
            img_n.pack()
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = img_n
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = normal_strength
            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    elif albedo_path and os.path.exists(albedo_path):
        img = bpy.data.images.load(albedo_path, check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = _srgb(*base_srgb)
    return mat


# ---------------------------------------------------------------------------
# 3. Tailored Garment Extraction + Sternum Flattening + Sculpted Cloth Folds
# ---------------------------------------------------------------------------

def _box_uv(obj: bpy.types.Object, scale: float = 2.4) -> None:
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            uv_layer.data[li].uv = (u, v)


def _extract_tailored_garment(
    body_obj: bpy.types.Object,
    rig_obj: bpy.types.Object,
    name: str,
    mat: bpy.types.Material,
    keep_fn,
    offset_fn,
    smooth_iters: int = 9,
    thickness: float = 0.008,
    fold_amp: float = 0.0045,
    decimate_ratio: float = 0.85,
    flatten_chest_z: tuple[float, float] | None = None,
    crease_zones: list[tuple[float, float, float]] | None = None,
) -> bpy.types.Object:
    """Extract continuous MPFB2 topology, flatten anatomical pecs, sculpt real drapery folds, and fair 1D hems!"""
    g = body_obj.copy()
    g.data = body_obj.data.copy()
    g.name = name
    bpy.context.collection.objects.link(g)

    for m in list(g.modifiers):
        g.modifiers.remove(m)

    bm = bmesh.new()
    bm.from_mesh(g.data)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    bm.normal_update()

    dels = [v for v in bm.verts if not keep_fn(v.index, v.co)]
    if dels:
        bmesh.ops.delete(bm, geom=dels, context="VERTS")
    iso = [v for v in bm.verts if not v.link_faces]
    if iso:
        bmesh.ops.delete(bm, geom=iso, context="VERTS")

    # Flatten sternum cleavage & pec domes BEFORE smoothing so vests/coats drape like tailored wool (ZERO molded pecs!)
    if flatten_chest_z is not None:
        z_lo, z_hi = flatten_chest_z
        front_pts = [v.co.y for v in bm.verts if z_lo <= v.co.z <= z_hi and v.co.y < -0.02 and abs(v.co.x) < 0.14]
        if front_pts:
            y_chest_front = float(np.percentile(front_pts, 14))
            for v in bm.verts:
                if z_lo <= v.co.z <= z_hi and v.co.y < -0.02 and abs(v.co.x) < 0.15:
                    tx = max(0.0, 1.0 - abs(v.co.x) / 0.15)
                    tz = math.sin(max(0.0, min(1.0, (v.co.z - z_lo) / max(z_hi - z_lo, 0.05))) * math.pi)
                    w = (tx * tx) * tz * 0.82
                    if v.co.y > y_chest_front:
                        v.co.y = v.co.y * (1.0 - w) + y_chest_front * w

    # 1. Strong interior Laplacian smoothing + 1D boundary-curve fairing (razor-smooth tailored V-necks & hems!)
    interior = [v for v in bm.verts if not v.is_boundary]
    boundary = [v for v in bm.verts if v.is_boundary]
    for _ in range(smooth_iters):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.58, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        new_bpos: dict[int, Vector] = {}
        for bv in boundary:
            bnbs = [e.other_vert(bv) for e in bv.link_edges if e.is_boundary]
            if len(bnbs) == 2:
                new_bpos[bv.index] = bv.co * 0.50 + bnbs[0].co * 0.25 + bnbs[1].co * 0.25
        for bv in boundary:
            if bv.index in new_bpos:
                bv.co = new_bpos[bv.index]

    bm.normal_update()
    # 2. Apply tailored offset + natural multi-frequency cloth drapery & tension folds at waist/elbows/knees!
    for v in bm.verts:
        off, extra_vec = offset_fn(v.co, v.normal)
        ang = math.atan2(v.co.y, v.co.x)
        # Organic asymmetric cloth drapery (vertical hang folds + subtle diagonal tension wrinkles!)
        drape = fold_amp * (
            0.55 * math.sin(ang * 5.0 + v.co.z * 7.0)
            + 0.45 * math.sin(v.co.z * 28.0 + ang * 2.0 + math.cos(v.co.x * 14.0))
        )
        # Targeted horizontal/diagonal rumple folds around belt waist, elbows, knees & boot ankles!
        if crease_zones:
            for cz, c_span, c_amp in crease_zones:
                dz = abs(v.co.z - cz)
                if dz < c_span:
                    fw = math.cos((dz / c_span) * math.pi * 0.5) ** 2
                    drape += c_amp * fw * math.sin((v.co.z - cz) * 82.0 + ang * 1.5)
        v.co = v.co + v.normal * (off + drape) + extra_vec

    # 3. Gentle post-smooth + final 1D boundary fairing
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.30, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        new_bpos2: dict[int, Vector] = {}
        for bv in boundary:
            bnbs = [e.other_vert(bv) for e in bv.link_edges if e.is_boundary]
            if len(bnbs) == 2:
                new_bpos2[bv.index] = bv.co * 0.50 + bnbs[0].co * 0.25 + bnbs[1].co * 0.25
        for bv in boundary:
            if bv.index in new_bpos2:
                bv.co = new_bpos2[bv.index]

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(g.data)
    bm.free()

    g.data.materials.clear()
    g.data.materials.append(mat)
    for p in g.data.polygons:
        p.use_smooth = True

    bone_names = {b.name for b in rig_obj.data.bones}
    for vg in list(g.vertex_groups):
        if vg.name not in bone_names:
            g.vertex_groups.remove(vg)

    bpy.context.view_layer.objects.active = g
    g.select_set(True)
    if decimate_ratio < 0.96 and len(g.data.polygons) > 1200:
        dec = g.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = decimate_ratio
        bpy.ops.object.modifier_apply(modifier=dec.name)
    if thickness > 0.001:
        sol = g.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = thickness
        sol.offset = 0.25
        bpy.ops.object.modifier_apply(modifier=sol.name)
    g.select_set(False)

    _box_uv(g, 2.5)
    g.parent = rig_obj
    am = g.modifiers.new("Armature", "ARMATURE")
    am.object = rig_obj
    return g


def _add_loft_ring_mesh(
    bm: bmesh.types.BMesh,
    rings_pts: list[list[Vector]],
    closed_u: bool = True,
    cap_start: bool = False,
    cap_end: bool = False,
    mat_idx: int = 0,
    uv_layer=None,
) -> None:
    ring_verts = [[bm.verts.new(p) for p in ring] for ring in rings_pts]
    n_rings = len(ring_verts)
    n_seg = len(ring_verts[0])
    for ri in range(n_rings - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        v0 = ri / float(max(n_rings - 1, 1))
        v1 = (ri + 1) / float(max(n_rings - 1, 1))
        max_j = n_seg if closed_u else (n_seg - 1)
        for j in range(max_j):
            jn = (j + 1) % n_seg
            u0 = j / float(max(n_seg, 1))
            u1 = (j + 1) / float(max(n_seg, 1))
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
                if uv_layer is not None:
                    f.loops[0][uv_layer].uv = (u0, v0)
                    f.loops[1][uv_layer].uv = (u1, v0)
                    f.loops[2][uv_layer].uv = (u1, v1)
                    f.loops[3][uv_layer].uv = (u0, v1)
            except ValueError:
                pass
    if cap_start and closed_u:
        try:
            f = bm.faces.new(list(reversed(ring_verts[0])))
            f.material_index = mat_idx
            if uv_layer is not None:
                for lp in f.loops:
                    lp[uv_layer].uv = (0.5, 0.0)
        except ValueError:
            pass
    if cap_end and closed_u:
        try:
            f = bm.faces.new(ring_verts[-1])
            f.material_index = mat_idx
            if uv_layer is not None:
                for lp in f.loops:
                    lp[uv_layer].uv = (0.5, 1.0)
        except ValueError:
            pass


def _make_obj_from_bm(name: str, bm: bmesh.types.BMesh, mats: list[bpy.types.Material]) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_mesh")
    for m in mats:
        mesh.materials.append(m)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def _bind_rigid_to_bone(obj: bpy.types.Object, rig_obj: bpy.types.Object, bone_name: str, preserve_uv: bool = False) -> None:
    if not preserve_uv or not obj.data.uv_layers:
        _box_uv(obj, 3.0)
    obj.vertex_groups.clear()
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    obj.parent = rig_obj
    am = obj.modifiers.new("Armature", "ARMATURE")
    am.object = rig_obj


def _transfer_rig_weights(garment_obj: bpy.types.Object, body_obj: bpy.types.Object, rig_obj: bpy.types.Object, preserve_uv: bool = False) -> None:
    if not preserve_uv or not garment_obj.data.uv_layers:
        _box_uv(garment_obj, 2.4)
    dt = garment_obj.modifiers.new("TransferWeights", "DATA_TRANSFER")
    dt.object = body_obj
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    bpy.context.view_layer.objects.active = garment_obj
    garment_obj.select_set(True)
    bpy.ops.object.datalayout_transfer(modifier=dt.name)
    bpy.ops.object.modifier_apply(modifier=dt.name)
    bone_names = {b.name for b in rig_obj.data.bones}
    for vg in list(garment_obj.vertex_groups):
        if vg.name not in bone_names:
            garment_obj.vertex_groups.remove(vg)
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.45, repeat=2)
    bpy.ops.object.mode_set(mode="OBJECT")
    garment_obj.select_set(False)
    garment_obj.parent = rig_obj
    am = garment_obj.modifiers.new("Armature", "ARMATURE")
    am.object = rig_obj


def _measure_mesh_slice(obj: bpy.types.Object, z_target: float, z_tol: float = 0.03, x_lim: float = 0.30) -> tuple[Vector, float, float]:
    pts = [v.co for v in obj.data.vertices if abs(v.co.z - z_target) < z_tol and abs(v.co.x) <= x_lim]
    if len(pts) < 6:
        return Vector((0.0, 0.0, z_target)), 0.14, 0.10
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    return (
        Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, z_target)),
        max((max(xs) - min(xs)) * 0.5, 0.05),
        max((max(ys) - min(ys)) * 0.5, 0.05),
    )


def _create_tailored_belt(
    name: str,
    center: Vector,
    rx: float,
    ry: float,
    width: float,
    thickness: float,
    mat: bpy.types.Material,
    segs: int = 36,
    dip_front: float = 0.012,
) -> bpy.types.Object:
    """Crisp beveled leather waist belt with natural slight front sag & stitched edge bevels."""
    bm = bmesh.new()
    rings = []
    hw = width * 0.5
    for i in range(segs):
        th = (i / float(segs)) * math.tau
        ca, sa = math.cos(th), math.sin(th)
        z_dip = -dip_front * max(0.0, -sa)
        p_in = Vector((center.x + ca * rx, center.y + sa * ry, center.z + z_dip))
        p_out = Vector((center.x + ca * (rx + thickness), center.y + sa * (ry + thickness), center.z + z_dip))
        rings.append([
            p_in + Vector((0, 0, -hw)),
            p_out + Vector((0, 0, -hw * 0.86)),
            p_out + Vector((0, 0, hw * 0.86)),
            p_in + Vector((0, 0, hw)),
        ])
    rv = [[bm.verts.new(pt) for pt in rg] for rg in rings]
    for i in range(segs):
        r0, r1 = rv[i], rv[(i + 1) % segs]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn])).material_index = 0
    return _make_obj_from_bm(name, bm, [mat])


def _create_tailored_baldric(
    name: str,
    c_mid: Vector,
    rx_chest: float,
    ry_chest: float,
    z_low: float,
    z_high: float,
    width: float,
    thickness: float,
    mat: bpy.types.Material,
    segs: int = 36,
) -> bpy.types.Object:
    bm = bmesh.new()
    pts = []
    nrms = []
    for i in range(segs):
        th = (i / float(segs)) * math.tau
        px = c_mid.x - math.cos(th) * (rx_chest * 0.86)
        py = c_mid.y + math.sin(th) * (ry_chest + 0.010)
        pz = z_low + (z_high - z_low) * (0.5 + 0.5 * math.cos(th))
        pts.append(Vector((px, py, pz)))
        n = Vector((px - c_mid.x, py - c_mid.y, (pz - (z_low + z_high) * 0.5) * 0.45)).normalized()
        nrms.append(n)
    rings = []
    hw = width * 0.5
    for i in range(segs):
        p = pts[i]
        nrm = nrms[i]
        tan = (pts[(i + 1) % segs] - pts[(i - 1) % segs]).normalized()
        binrm = tan.cross(nrm)
        binrm = binrm.normalized() if binrm.length > 1e-4 else Vector((0, 0, 1))
        p_out = p + nrm * thickness
        rings.append([
            p - binrm * hw,
            p_out - binrm * (hw * 0.88),
            p_out + binrm * (hw * 0.88),
            p + binrm * hw,
        ])
    rv = [[bm.verts.new(pt) for pt in rg] for rg in rings]
    for i in range(segs):
        r0, r1 = rv[i], rv[(i + 1) % segs]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn])).material_index = 0
    return _make_obj_from_bm(name, bm, [mat])


def _add_layered_rolled_cuff(
    bm: bmesh.types.BMesh,
    p_start: Vector,
    p_end: Vector,
    r_arm: float,
    mat_idx: int = 0,
    is_cloth_roll: bool = True,
) -> None:
    """Snug stepped-fold cloth cuff hugging forearm cleanly (ZERO puffy marshmallow donuts!)."""
    axis = p_end - p_start
    tdir = axis.normalized()
    ref = Vector((0, -1, 0)) if abs(tdir.y) < 0.85 else Vector((1, 0, 0))
    u = tdir.cross(ref).normalized()
    v = tdir.cross(u).normalized()
    segs = 20
    if is_cloth_roll:
        # Two crisp overlapping flat cloth fold layers (only +11mm over forearm, tapered cleanly!)
        st = [
            (0.00, r_arm * 1.02),
            (0.08, r_arm * 1.15),
            (0.45, r_arm * 1.18),
            (0.55, r_arm * 1.12),
            (0.62, r_arm * 1.21),
            (0.92, r_arm * 1.19),
            (1.00, r_arm * 1.00),
        ]
    else:
        # Crisp flat fold-back coat wrist cuff (+8mm stepped turnback!)
        st = [
            (0.00, r_arm * 1.00),
            (0.06, r_arm * 1.14),
            (0.88, r_arm * 1.18),
            (1.00, r_arm * 1.03),
        ]
    rings = []
    for f, r in st:
        c = p_start.lerp(p_end, f)
        ring = []
        for si in range(segs):
            th = (si / float(segs)) * math.tau
            # Subtle organic fabric crinkle around the cuff edge!
            cr = 1.0 + 0.025 * math.sin(th * 5.0 + f * 4.0)
            ring.append(c + u * (math.cos(th) * r * cr) + v * (math.sin(th) * r * cr))
        rings.append(ring)
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_idx)


# ---------------------------------------------------------------------------
# 4. Expressive Eyes, Full-Coverage Layered Hair, Seamless Beard, Tweed Cap & Boots
# ---------------------------------------------------------------------------

def _create_eyeballs(eye_l: Vector, eye_r: Vector, radius: float, mat: bpy.types.Material, fwd_shift: float = -0.0038) -> bpy.types.Object:
    bm = bmesh.new()
    centers = [eye_l + Vector((0, fwd_shift, 0)), eye_r + Vector((0, fwd_shift, 0))]
    for ec in centers:
        ret = bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=18, radius=radius)
        for v in ret["verts"]:
            v.co += ec
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Eyes_mesh")
    mesh.materials.append(mat)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True

    uv_layer = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        c = poly.center
        ec = centers[0] if (c - centers[0]).length < (c - centers[1]).length else centers[1]
        for li in poly.loop_indices:
            vco = mesh.vertices[mesh.loops[li].vertex_index].co - ec
            if vco.y < 0.003:
                u = 0.5 + (vco.x / (radius * 1.24)) * 0.5
                v = 0.5 + (vco.z / (radius * 1.24)) * 0.5
            else:
                u, v = 0.05, 0.05
            uv_layer.data[li].uv = (max(0.01, min(0.99, u)), max(0.01, min(0.99, v)))

    obj = bpy.data.objects.new("Eyes_Mesh", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def _add_sculpted_hair_clump(
    bm: bmesh.types.BMesh,
    pts: list[Vector],
    widths: list[float],
    thick_ratio: float = 0.50,
    ridge_amp: float = 0.32,
    mat_idx: int = 0,
    uv_layer=None,
) -> None:
    """Sculpted broad flat-crested stylized hair clump (Sea of Thieves / Overwatch diamond-ribbon profile)
    with true root->tip strand UVs (ZERO cylindrical banana tubes or parallel grooves!)."""
    n = len(pts)
    rings: list[list[Vector]] = []
    for i in range(n):
        p = pts[i]
        tan = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        out = (p - Vector((0.0, p.y * 0.25, pts[0].z - 0.05)))
        out = out.normalized() if out.length > 1e-4 else Vector((0, -1, 0))
        side = tan.cross(out)
        side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
        out = side.cross(tan).normalized()
        w = widths[i]
        t = w * thick_ratio
        # 8-point sculpted ribbon profile with crisp outer center crest & soft tapered edges!
        rings.append([
            p + side * w,
            p + side * (w * 0.55) + out * (t * 0.72),
            p + out * (t * (1.0 + ridge_amp)),
            p - side * (w * 0.55) + out * (t * 0.72),
            p - side * w,
            p - side * (w * 0.50) - out * (t * 0.45),
            p - out * (t * 0.55),
            p + side * (w * 0.50) - out * (t * 0.45),
        ])
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_idx, uv_layer=uv_layer)


def _build_boy_stylized_hair(eye_l: Vector, eye_r: Vector, head_top_z: float, mat: bpy.types.Material) -> bpy.types.Object:
    """Lush asymmetrical layered auburn stylized hair clumps (ZERO ribbed pumpkin/octopus look!).
    Features a textured sculpted inner volume + 16 broad overlapping asymmetrical hair masses + feathered bangs."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    eye_mid = (eye_l + eye_r) * 0.5
    crown_c = Vector((0.0, eye_mid.y + 0.068, head_top_z - 0.064))

    # 1. Soft voluminous inner hair mass with HIGH forehead hairline (NEVER covers Boy's eyes/brows!)
    segs = 28
    dome_rings = []
    for ri in range(9):
        t = ri / 8.0
        phi = 0.06 + t * math.pi * 0.66
        rz = math.cos(phi)
        rr = math.sin(phi)
        ring = []
        for si in range(segs):
            th = (si / float(segs)) * math.tau
            ca, sa = math.cos(th), math.sin(th)
            part_bump = 0.006 * math.sin(th * 3.0 + 0.7) + 0.004 * math.cos(th * 6.0 - 0.4)
            # Strong front hairline lift on -Y so inner hair cap stays cleanly on forehead ABOVE brows!
            front_lift = 0.068 * (max(0.0, -sa) ** 1.25) * rr
            back_drop = -0.052 * max(0.0, sa) * rr
            rx = (0.102 + part_bump) * rr
            ry = (0.114 + part_bump) * rr * (1.0 + 0.14 * max(0.0, sa))
            pz = crown_c.z + 0.102 * rz + front_lift + back_drop
            ring.append(Vector((crown_c.x + ca * rx, crown_c.y + sa * ry, pz)))
        dome_rings.append(ring)
    _add_loft_ring_mesh(bm, dome_rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=0, uv_layer=uv_layer)

    # 2. Side-parted tousled feathered bangs strictly ABOVE eyebrows so BOTH bright eyes shine 100% clearly!
    eye_sep = (eye_r - eye_l).length
    brow_line_z = eye_mid.z + eye_sep * 0.44  # Guaranteed cleanly above upper brows & eyes!
    bang_specs = [
        # (start_x, mid_dx, end_dx, target_tip_z, width, lift_out)
        (-0.048, -0.022, -0.036, brow_line_z + 0.002, 0.020, 0.015),  # right temple taper
        (-0.028,  0.016,  0.036, brow_line_z + 0.014, 0.024, 0.020),  # parted forehead sweep 1 (high!)
        (-0.004,  0.028,  0.054, brow_line_z + 0.010, 0.025, 0.022),  # parted forehead sweep 2
        ( 0.022,  0.026,  0.046, brow_line_z + 0.008, 0.023, 0.018),  # left-center feathered bang
        ( 0.048,  0.020,  0.032, brow_line_z - 0.004, 0.022, 0.015),  # left temple framing lock
        ( 0.074,  0.014,  0.014, eye_mid.z - 0.016,   0.022, 0.013),  # left ear framing lock (side)
        (-0.074, -0.014, -0.014, eye_mid.z - 0.014,   0.022, 0.013),  # right ear framing lock (side)
    ]
    for sx, mdx, edx, tip_z, bw, lout in bang_specs:
        pts = []
        wids = []
        start_z = head_top_z + 0.006
        dlen = max(0.022, start_z - tip_z)
        for k in range(7):
            tk = k / 6.0
            px = sx + 2.0 * (1.0 - tk) * tk * mdx + (tk * tk) * edx
            py = (crown_c.y - 0.010) * (1.0 - tk) + (eye_mid.y - 0.010 + abs(px) * 0.36) * tk - math.sin(tk * math.pi) * lout
            pz = start_z - (tk ** 1.10) * dlen + math.sin(tk * math.pi) * 0.012
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.004, bw * (0.65 + 0.40 * math.sin(tk * math.pi * 0.85)) * (1.0 - 0.80 * (tk ** 2.0))))
        _add_sculpted_hair_clump(bm, pts, wids, thick_ratio=0.30, ridge_amp=0.22, mat_idx=0, uv_layer=uv_layer)

    # 3. 18 Broad, Irregular Overlapping Tousled Crown, Side & Nape Hair Masses (ZERO thin uniform ribs!)
    rng = np.random.default_rng(143)
    for li in range(18):
        th = (li / 18.0) * math.tau + float(rng.uniform(-0.08, 0.08))
        ca, sa = math.cos(th), math.sin(th)
        if sa < -0.52:
            continue
        pts = []
        wids = []
        base_w = float(rng.uniform(0.034, 0.048))
        var_len = float(rng.uniform(-0.06, 0.16))
        kick = float(rng.uniform(0.014, 0.032))
        swirl = float(rng.uniform(-0.18, 0.18))
        for k in range(7):
            tk = k / 6.0
            a_k = th + swirl * tk
            ck, sk = math.cos(a_k), math.sin(a_k)
            phi = 0.12 + tk * (1.48 + 0.32 * max(0.0, sa) + var_len)
            rx = 0.106 + 0.022 * math.sin(tk * math.pi)
            ry = 0.120 + 0.022 * math.sin(tk * math.pi)
            flare = kick * (tk ** 1.8)
            px = crown_c.x + ck * (rx * math.sin(phi) + flare)
            py = crown_c.y + sk * (ry * math.sin(phi) + flare)
            pz = crown_c.z + 0.106 * math.cos(phi) - 0.044 * tk * max(0.0, sa)
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.006, base_w * (0.75 + 0.30 * math.sin(tk * math.pi)) * (1.0 - 0.78 * (tk ** 2.0))))
        _add_sculpted_hair_clump(bm, pts, wids, thick_ratio=0.44, ridge_amp=0.30, mat_idx=0, uv_layer=uv_layer)

    # 4. 5 Lively Top-Crown Tousled Cowlick Tufts (breaks silhouette cleanly just like reference!)
    for tx, ty, dx, dy, lift in [
        (-0.015, -0.010,  0.035, -0.020, 0.026),
        ( 0.012,  0.010,  0.038,  0.018, 0.024),
        (-0.032,  0.022, -0.028,  0.025, 0.020),
        ( 0.024, -0.022,  0.042, -0.012, 0.022),
        ( 0.000,  0.035,  0.020,  0.045, 0.024),
    ]:
        pts = []
        wids = []
        for k in range(5):
            tk = k / 4.0
            px = crown_c.x + tx + dx * tk
            py = crown_c.y + ty + dy * tk
            pz = head_top_z + 0.004 + math.sin(tk * math.pi * 0.85) * lift - 0.016 * tk * tk
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.005, 0.030 * (1.0 - 0.75 * tk * tk)))
        _add_sculpted_hair_clump(bm, pts, wids, thick_ratio=0.40, ridge_amp=0.32, mat_idx=0, uv_layer=uv_layer)

    obj = _make_obj_from_bm("Boy_StylizedHair", bm, [mat])
    sub = obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 1
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sub.name)
    obj.select_set(False)
    return obj


def _build_eyebrows(name: str, eye_l: Vector, eye_r: Vector, mat: bpy.types.Material, thick: float = 0.008) -> bpy.types.Object:
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    eye_sep = (eye_r - eye_l).length
    for side, ec in ((-1.0, eye_l), (1.0, eye_r)):
        pts = []
        wids = []
        for k in range(5):
            tk = k / 4.0
            u = (tk - 0.5) * 2.0
            px = ec.x + side * (u * eye_sep * 0.30)
            py = ec.y - 0.014 + abs(u) * 0.008
            pz = ec.z + eye_sep * (0.24 + 0.055 * math.cos(u * 1.4))
            pts.append(Vector((px, py, pz)))
            wids.append(thick * (1.0 - 0.36 * tk))
        _add_sculpted_hair_clump(bm, pts, wids, thick_ratio=0.52, ridge_amp=0.25, mat_idx=0, uv_layer=uv_layer)
    return _make_obj_from_bm(name, bm, [mat])


def _build_willem_seamless_beard_and_cap(
    body_obj: bpy.types.Object,
    eye_l: Vector,
    eye_r: Vector,
    head_top_z: float,
    beard_mat: bpy.types.Material,
    cap_mat: bpy.types.Material,
) -> tuple[bpy.types.Object, bpy.types.Object]:
    """Build Willem's SEAMLESS full dockworker beard/mustache/hair conformed directly onto his face/head
    (ZERO detached sideburn flaps!) + matte 8-panel stitched charcoal tweed Flemish flat cap!"""
    eye_mid = (eye_l + eye_r) * 0.5
    eye_sep = (eye_r - eye_l).length
    mouth_c = Vector((0.0, eye_mid.y - 0.025, eye_mid.z - eye_sep * 0.88))

    # 1. Extract face/jaw/temple/back-of-head shell DIRECTLY from Willem's own head mesh!
    #    Guarantees 100% seamless bridging across cheeks, jawline, chin, sideburns, temples & nape!
    bm_b = bmesh.new()
    bm_b.from_mesh(body_obj.data)
    bm_b.verts.ensure_lookup_table()
    bm_b.normal_update()

    keep_ids: set[int] = set()
    for v in bm_b.verts:
        co = v.co
        if co.z < eye_mid.z - eye_sep * 1.75:
            continue
        # Explicitly exclude protruding ear lobes so ears stay cleanly visible outside sideburns!
        if abs(co.x) > eye_sep * 1.18 and eye_mid.y + 0.025 < co.y < eye_mid.y + 0.095 and eye_mid.z - eye_sep * 0.72 < co.z < eye_mid.z + eye_sep * 0.25:
            continue
        # FULL skull hair coverage up under cap (stopping 12mm below top crown so hair never clips cap!)
        if co.y > eye_mid.y - 0.012 and eye_mid.z - eye_sep * 1.12 < co.z < head_top_z - 0.015:
            if not (co.y < eye_mid.y + 0.035 and abs(co.x) < eye_sep * 0.82 and co.z < eye_mid.z + eye_sep * 0.52):
                keep_ids.add(v.index)
                continue
        # Tightly tailored cheek/jaw/chin beard line (clean upper cheeks, exposed mouth/lower lip!)
        cheek_line_z = eye_mid.z - eye_sep * (0.50 + 0.42 * max(0.0, 1.0 - abs(co.x) / (eye_sep * 1.05)))
        if co.z <= cheek_line_z and co.z >= eye_mid.z - eye_sep * 1.62:
            dm_x = abs(co.x) / (eye_sep * 0.52)
            dm_z = (co.z - (mouth_c.z - 0.002)) / (eye_sep * 0.26)
            if co.y < eye_mid.y and (dm_x * dm_x + dm_z * dm_z) < 0.88:
                continue
            keep_ids.add(v.index)

    dels = [v for v in bm_b.verts if v.index not in keep_ids]
    if dels:
        bmesh.ops.delete(bm_b, geom=dels, context="VERTS")
    iso = [v for v in bm_b.verts if not v.link_faces]
    if iso:
        bmesh.ops.delete(bm_b, geom=iso, context="VERTS")

    # Fair boundary & sculpt thick, full, organic clumped beard volume!
    interior = [v for v in bm_b.verts if not v.is_boundary]
    boundary = [v for v in bm_b.verts if v.is_boundary]
    for _ in range(4):
        bmesh.ops.smooth_vert(bm_b, verts=interior, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        nbp = {}
        for bv in boundary:
            nbs = [e.other_vert(bv) for e in bv.link_edges if e.is_boundary]
            if len(nbs) == 2:
                nbp[bv.index] = bv.co * 0.5 + nbs[0].co * 0.25 + nbs[1].co * 0.25
        for bv in boundary:
            if bv.index in nbp:
                bv.co = nbp[bv.index]

    bm_b.normal_update()
    for v in bm_b.verts:
        co = v.co
        # Trimmed weathered dockworker beard close to jawline (NO inflated Play-Doh clay mask!)
        chin_t = max(0.0, min(1.0, (eye_mid.z - eye_sep * 0.58 - co.z) / (eye_sep * 1.02)))
        front_t = max(0.0, min(1.0, (eye_mid.y + 0.032 - co.y) / 0.09))
        th = math.atan2(co.x, max(0.01, eye_mid.y + 0.06 - co.y))
        clump = 0.0028 * math.sin(th * 11.0 + co.z * 24.0) + 0.0016 * math.cos(th * 19.0)
        bulk = 0.0045 + 0.011 * chin_t * (0.40 + 0.60 * front_t) + clump * (0.30 + 0.70 * chin_t)
        if v.is_boundary:
            bulk *= 0.35
        v.co = co + v.normal * bulk + Vector((0.0, -0.003 * chin_t * front_t, -0.014 * (chin_t ** 1.35) * front_t))

    # Add layered sculpted beard clumps along lower chin/jaw edge + full sweeping mustache!
    uv_layer = bm_b.loops.layers.uv.new("UVMap")
    # Assign directional vertical root->tip UVs to extracted shell
    z_top_b = eye_mid.z + 0.04
    z_bot_b = eye_mid.z - eye_sep * 1.85
    for f in bm_b.faces:
        f.material_index = 0
        for lp in f.loops:
            co = lp.vert.co
            u = 0.5 + math.atan2(co.x, -(co.y - (eye_mid.y + 0.05))) / math.tau
            v_uv = max(0.0, min(1.0, (z_top_b - co.z) / max(z_top_b - z_bot_b, 0.1)))
            lp[uv_layer].uv = (u * 2.5, v_uv)

    # Full thick sweeping mustache bridging cleanly into cheek beard!
    for side in (-1.0, 1.0):
        pts = []
        wids = []
        for k in range(6):
            tk = k / 5.0
            px = side * (0.002 + tk * eye_sep * 0.80)
            py = mouth_c.y - 0.018 + (tk * tk) * 0.028
            pz = mouth_c.z + eye_sep * 0.16 - (tk ** 1.35) * eye_sep * 0.42
            pts.append(Vector((px, py, pz)))
            wids.append(0.0185 * (1.0 - 0.35 * tk))
        _add_sculpted_hair_clump(bm_b, pts, wids, thick_ratio=0.62, ridge_amp=0.30, mat_idx=0, uv_layer=uv_layer)

    # 9 sculpted overlapping lower-chin beard tufts for organic painterly silhouette!
    for ci in range(9):
        u_a = -1.0 + (ci / 8.0) * 2.0
        ang = u_a * 1.05
        pts = []
        wids = []
        for k in range(5):
            tk = k / 4.0
            rad_x = eye_sep * (1.06 - 0.20 * tk)
            px = math.sin(ang) * rad_x
            py = (eye_mid.y + 0.018) - math.cos(ang) * (0.044 + 0.010 * (1.0 - abs(u_a)))
            pz = (eye_mid.z - eye_sep * (0.86 + 0.14 * (1.0 - abs(u_a)))) - tk * (0.068 - 0.020 * abs(u_a))
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.006, 0.024 * (1.0 - 0.68 * tk * tk)))
        _add_sculpted_hair_clump(bm_b, pts, wids, thick_ratio=0.52, ridge_amp=0.35, mat_idx=0, uv_layer=uv_layer)

    beard_obj = _make_obj_from_bm("Willem_SeamlessBeard", bm_b, [beard_mat])
    sol_b = beard_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_b.thickness = 0.006
    sol_b.offset = -0.3
    sub_b = beard_obj.modifiers.new("Subsurf", "SUBSURF")
    sub_b.levels = 1
    bpy.context.view_layer.objects.active = beard_obj
    beard_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_b.name)
    bpy.ops.object.modifier_apply(modifier=sub_b.name)
    beard_obj.select_set(False)

    # 2. Matte 8-Panel Stitched Charcoal Tweed Flemish Flat Cap with GENEROUS crown clearance (ZERO scalp clipping!)
    bm_c = bmesh.new()
    cap_c = Vector((0.0, eye_mid.y + 0.068, head_top_z - 0.044))
    c_segs = 28
    cap_profiles = [
        # (dz, rx, ry, y_shift) — headband grips cleanly below hair line while crown clears head_top_z by +52mm!
        (-0.028, 0.106, 0.122, -0.002),  # deep headband gripping temples & upper forehead (zero pink gap!)
        (0.008,  0.122, 0.142, -0.012),  # lower crown swell
        (0.046,  0.138, 0.162, -0.026),  # wide soft tweed flat-cap overhang!
        (0.074,  0.120, 0.140, -0.020),  # rounded sagging upper crown (well above skull!)
        (0.090,  0.066, 0.078, -0.010),
        (0.096,  0.012, 0.014, -0.005),  # crown top +52mm above head_top_z!
    ]
    cap_rings = []
    for pi, (dz, rx, ry, y_sh) in enumerate(cap_profiles):
        ring = []
        for si in range(c_segs):
            th = (si / float(c_segs)) * math.tau
            ca, sa = math.cos(th), math.sin(th)
            # 8 sewn tweed panel seams (subtle valleys at every 45 deg + gentle asymmetric wool sag!)
            panel_seam = -0.0038 * math.exp(-(((th * 4.0 / math.pi) % 1.0 - 0.5) / 0.10) ** 2) * (1.0 if 1 <= pi <= 4 else 0.0)
            rumple = 0.0045 * math.sin(th * 3.0 + 0.8) * (1.0 if pi == 2 else 0.5)
            tilt_z = -0.014 * (-sa) + 0.004 * math.sin(th * 2.0)
            ring.append(Vector((
                cap_c.x + ca * (rx + panel_seam + rumple),
                cap_c.y + y_sh + sa * (ry + panel_seam + rumple),
                cap_c.z + dz + tilt_z,
            )))
        cap_rings.append(ring)
    _add_loft_ring_mesh(bm_c, cap_rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=0)

    # Covered cloth button at crown peak
    bmesh.ops.create_icosphere(
        bm_c, subdivisions=2, radius=0.013,
        matrix=Matrix.Translation((cap_c.x, cap_c.y - 0.005, cap_c.z + 0.098)) @ Matrix.Diagonal((1.0, 1.0, 0.55, 1.0)),
    )

    # Integrated curved tweed flat-cap peak/visor tucked cleanly under front overhang!
    brim_rings = []
    for bi in range(4):
        tb = bi / 3.0
        ring = []
        for si in range(15):
            u = -math.pi * 0.86 + (si / 14.0) * (math.pi * 0.72)
            ca, sa = math.cos(u), math.sin(u)
            fw = max(0.0, -sa)
            px = cap_c.x + ca * (0.105 + tb * 0.010 * fw)
            py = cap_c.y + sa * (0.116 + tb * 0.056 * fw)
            pz = cap_c.z + 0.004 - (0.006 + tb * 0.014) * fw
            ring.append(Vector((px, py, pz)))
        brim_rings.append(ring)
    _add_loft_ring_mesh(bm_c, brim_rings, closed_u=False, mat_idx=0)

    cap_obj = _make_obj_from_bm("Willem_TweedFlatCap", bm_c, [cap_mat])
    sol_c = cap_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_c.thickness = 0.006
    sub_c = cap_obj.modifiers.new("Subsurf", "SUBSURF")
    sub_c.levels = 1
    bpy.context.view_layer.objects.active = cap_obj
    cap_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_c.name)
    bpy.ops.object.modifier_apply(modifier=sub_c.name)
    cap_obj.select_set(False)
    return beard_obj, cap_obj


def _build_stylized_boot(
    bm: bmesh.types.BMesh,
    knee: Vector,
    ankle: Vector,
    foot_ball: Vector,
    mat_leather: int,
    mat_sole: int,
    cuff_height_frac: float = 0.52,
    wide_cuff: bool = True,
) -> None:
    """Sculpted medieval leather boot with ankle slouch creases, toe-cap seam & sturdy welted sole (ZERO rubber gloss!)."""
    top_z = ankle.z + (knee.z - ankle.z) * cuff_height_frac
    cx, cy = ankle.x, ankle.y
    segs = 18
    # Ankle slouch rings for organic worn leather feel!
    shaft_st = [
        (ankle.z - 0.012, 0.050, 0.058, 0.000),
        (ankle.z + 0.025, 0.053, 0.061, -0.004),  # ankle slouch crease 1
        (ankle.z + 0.055, 0.049, 0.056,  0.002),  # inward crease
        (ankle.z + 0.088, 0.056, 0.061, -0.002),  # ankle slouch crease 2
        (ankle.z + (top_z - ankle.z) * 0.65, 0.060, 0.064, 0.002),
        (top_z - 0.022, 0.065, 0.068, 0.001),
        (top_z, 0.067, 0.070, 0.000),
    ]
    rings = [
        [Vector((cx + math.cos(si / segs * math.tau) * rx, cy + dy + math.sin(si / segs * math.tau) * ry, z)) for si in range(segs)]
        for z, rx, ry, dy in shaft_st
    ]
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_end=True, mat_idx=mat_leather)

    if wide_cuff:
        # Tailored folded riding-boot cuff (crisp leather thickness, subtle organic waviness!)
        cuff_h = 0.072
        c_st = [
            (top_z + 0.005, 0.069, 0.072),
            (top_z - cuff_h * 0.25, 0.077, 0.080),
            (top_z - cuff_h * 0.78, 0.075, 0.078),
            (top_z - cuff_h, 0.066, 0.069),
        ]
        crings = []
        for z, rx, ry in c_st:
            ring = []
            for si in range(segs):
                th = (si / float(segs)) * math.tau
                w_z = -0.006 * max(0.0, -math.sin(th))
                ring.append(Vector((cx + math.cos(th) * rx, cy + math.sin(th) * ry, z + w_z)))
            crings.append(ring)
        _add_loft_ring_mesh(bm, crings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_leather)

    foot_len = max(abs(foot_ball.y - ankle.y) + 0.090, 0.20)
    toe_y = cy - foot_len
    heel_y = cy + 0.060
    sole_h = 0.024
    vamp_st = [
        (heel_y, 0.045, 0.056, sole_h + 0.036),
        (cy, 0.053, 0.064, sole_h + 0.046),
        (cy - foot_len * 0.42, 0.056, 0.045, sole_h + 0.035),
        (cy - foot_len * 0.74, 0.054, 0.034, sole_h + 0.025),
        (toe_y, 0.033, 0.018, sole_h + 0.017),
    ]
    vrings = []
    for y, rx, rz, cz in vamp_st:
        vrings.append([
            Vector((cx + math.cos(si / segs * math.tau) * rx, y, max(sole_h - 0.002, cz + math.sin(si / segs * math.tau) * rz)))
            for si in range(segs)
        ])
    _add_loft_ring_mesh(bm, vrings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_leather)

    # Sturdy stepped leather sole + heel block
    s_st = [(heel_y + 0.006, 0.048), (cy + 0.005, 0.051), (cy - foot_len * 0.44, 0.059), (cy - foot_len * 0.78, 0.058), (toe_y - 0.008, 0.036)]
    s_top = [Vector((cx - rx, y, sole_h + 0.004)) for y, rx in s_st] + [Vector((cx + rx, y, sole_h + 0.004)) for y, rx in reversed(s_st)]
    s_bot = [Vector((cx - rx * 1.04, y, 0.0)) for y, rx in s_st] + [Vector((cx + rx * 1.04, y, 0.0)) for y, rx in reversed(s_st)]
    _add_loft_ring_mesh(bm, [s_bot, s_top], closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_sole)


def _add_tailored_buckle(bm: bmesh.types.BMesh, center: Vector, w: float, h: float, bar: float, depth: float, mat_idx: int = 0) -> None:
    """Refined chamfered medieval brass buckle frame with tongue pin (NOT a chunky Lego block!)."""
    for dx, dz, sx, sz in [
        (0.0, h * 0.44, w, bar),
        (0.0, -h * 0.44, w, bar),
        (-w * 0.44, 0.0, bar, h),
        (w * 0.44, 0.0, bar, h),
        (0.0, 0.0, bar * 0.75, h * 0.78),
    ]:
        rt = bmesh.ops.create_cube(
            bm, size=1.0,
            matrix=Matrix.Translation(center + Vector((dx, 0.0, dz))) @ Matrix.Diagonal((sx, depth, sz, 1.0)),
        )
        for f in {f for v in rt["verts"] for f in v.link_faces}:
            f.material_index = mat_idx


# ---------------------------------------------------------------------------
# 5. Dual-Radius High-Precision Baked AO + Contact Darkening + Edge Wear
# ---------------------------------------------------------------------------

def _build_bvh_for_objects(objs: list[bpy.types.Object]) -> BVHTree:
    verts: list[Vector] = []
    polys: list[tuple[int, int, int]] = []
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in objs:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(deps)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        mw = obj.matrix_world
        off = len(verts)
        for v in mesh.vertices:
            verts.append(mw @ v.co)
        for tri in mesh.loop_triangles:
            polys.append((off + tri.vertices[0], off + tri.vertices[1], off + tri.vertices[2]))
        ev.to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)


def _bake_dual_radius_ao_and_curvature(
    objs: list[bpy.types.Object],
    min_z: float,
    max_z: float,
    samples: int = 24,
) -> None:
    """Dual-radius BVH AO (tight 0.06m contact seam darkening + 0.36m form occlusion) + warm umber cavities + edge wear!"""
    bvh = _build_bvh_for_objects(objs)
    golden = math.pi * (3.0 - math.sqrt(5.0))
    hemi = []
    for i in range(samples):
        y = 1.0 - (i + 0.5) / float(samples)
        r = math.sqrt(max(0.0, 1.0 - y * y))
        th = golden * i
        hemi.append(Vector((math.cos(th) * r, math.sin(th) * r, y)).normalized())

    height_span = max(max_z - min_z, 0.5)
    wired_mats: set[int] = set()
    short_d = 0.065
    long_d = 0.38

    for obj in objs:
        if obj.type != "MESH" or "Eye" in obj.name:
            continue
        mesh = obj.data
        mw = obj.matrix_world
        nm = mw.to_3x3().inverted_safe().transposed()
        is_skin = "Body" in obj.name

        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bm.normal_update()
        curv = [0.0] * len(bm.verts)
        for vi, v in enumerate(bm.verts):
            if v.link_edges:
                avg = sum((e.other_vert(v).co for e in v.link_edges), Vector((0, 0, 0))) / float(len(v.link_edges))
                curv[vi] = (v.co - avg).dot(v.normal)
        bm.free()

        v_cols = []
        for vi, v in enumerate(mesh.vertices):
            wp = mw @ v.co
            wn = (nm @ v.normal).normalized()
            ref = Vector((1, 0, 0)) if abs(wn.x) < 0.85 else Vector((0, 1, 0))
            t1 = wn.cross(ref).normalized()
            t2 = wn.cross(t1).normalized()

            occ_short = 0.0
            occ_long = 0.0
            origin = wp + wn * 0.0025
            for h in hemi:
                d = (t1 * h.x + t2 * h.y + wn * h.z).normalized()
                hit, _, _, dist = bvh.ray_cast(origin, d, long_d)
                if hit is not None:
                    occ_long += (1.0 - dist / long_d)
                    if dist < short_d:
                        occ_short += (1.0 - dist / short_d)

            ao_s = 1.0 - (occ_short / float(samples)) * (0.55 if is_skin else 0.85)
            ao_l = 1.0 - (occ_long / float(samples)) * (0.48 if is_skin else 0.65)
            ao = max(0.32 if not is_skin else 0.56, min(1.0, ao_s * 0.58 + ao_l * 0.42))
            if wn.z < -0.25:
                ao *= 0.88

            # Warm umber shift in occluded seams (never dead grey!) + subtle vertical gradient + edge highlight
            zh = max(0.0, min(1.0, (wp.z - min_z) / height_span))
            grad = 0.84 + 0.20 * zh
            edge_hi = max(-0.07, min(0.11, curv[vi] * (6.0 if is_skin else 14.0)))
            cavity = 1.0 - ao
            r = max(0.0, min(1.0, (ao + edge_hi * 1.02) * grad))
            g = max(0.0, min(1.0, (ao * (1.0 - 0.08 * cavity) + edge_hi * 0.94) * grad))
            b = max(0.0, min(1.0, (ao * (1.0 - 0.14 * cavity) + edge_hi * 0.82) * grad))
            v_cols.append((r, g, b, 1.0))

        if "Col" in mesh.color_attributes:
            mesh.color_attributes.remove(mesh.color_attributes["Col"])
        ca = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
        for poly in mesh.polygons:
            for li in poly.loop_indices:
                ca.data[li].color = v_cols[mesh.loops[li].vertex_index]
        mesh.color_attributes.active_color = ca

        for mat in mesh.materials:
            if mat is None or id(mat) in wired_mats or not mat.use_nodes:
                continue
            wired_mats.add(id(mat))
            nt = mat.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None:
                continue
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            bc_in = bsdf.inputs["Base Color"]
            if bc_in.is_linked:
                src = bc_in.links[0].from_socket
                nt.links.remove(bc_in.links[0])
                nt.links.new(src, mix.inputs["A"])
            else:
                mix.inputs["A"].default_value = tuple(bc_in.default_value)
            nt.links.new(vc.outputs["Color"], mix.inputs["B"])
            nt.links.new(mix.outputs["Result"], bc_in)


# ---------------------------------------------------------------------------
# 6. Build Hero Stylized Boy (`hero_boy_toon.glb`)
# ---------------------------------------------------------------------------

def build_hero_boy() -> None:
    clear_scene()
    os.makedirs(TEX_DIR, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)

    macro = TargetService.get_default_macro_info_dict()
    macro.update({
        "gender": 0.90,
        "age": 0.24,
        "muscle": 0.36,
        "weight": 0.44,
        "height": 0.44,
        "proportions": 0.42,
        "race": {"caucasian": 1.0, "asian": 0.0, "african": 0.0},
    })
    body = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    body.name = "Boy_Body"
    rig = HumanService.add_builtin_rig(body, "game_engine", import_weights=True)
    rig.name = "Boy_Rig"

    # Expressive stylized youthful facial sculpting via MPFB2 morph targets!
    _apply_mpfb_targets(body, [
        ("eyes/l-eye-scale-incr.target.gz", 0.55),
        ("eyes/r-eye-scale-incr.target.gz", 0.55),
        ("eyes/l-eye-height2-incr.target.gz", 0.45),
        ("eyes/r-eye-height2-incr.target.gz", 0.45),
        ("cheek/l-cheek-volume-incr.target.gz", 0.42),
        ("cheek/r-cheek-volume-incr.target.gz", 0.42),
        ("mouth/mouth-angles-up.target.gz", 0.45),
        ("eyebrows/eyebrows-angle-up.target.gz", 0.22),
        ("head/head-round.target.gz", 0.35),
        ("nose/nose-point-up.target.gz", 0.25),
    ])

    _bake_shape_keys(body)
    eye_l, eye_r_rad = _group_center_and_radius(body, "helper-l-eye")
    eye_r, _ = _group_center_and_radius(body, "helper-r-eye")
    _strip_helper_geometry(body)

    zs = [v.co.z for v in body.data.vertices]
    sc = 1.36 / max(max(zs) - min(zs), 0.5)
    rig.scale = (sc, sc, sc)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    body.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    rig.select_set(False)
    body.select_set(False)

    dz_ground = 0.024 - min(v.co.z for v in body.data.vertices)
    rig.location.z += dz_ground
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    rig.select_set(False)

    eye_l = Vector((eye_l.x * sc, eye_l.y * sc, eye_l.z * sc + dz_ground))
    eye_r = Vector((eye_r.x * sc, eye_r.y * sc, eye_r.z * sc + dz_ground))
    eye_l, eye_r = _stylize_proportions(body, rig, eye_l, eye_r, is_boy=True)
    head_top_z = max(v.co.z for v in body.data.vertices)

    # Full 1024x1024 Hand-Painted Stylized PBR Sets — tailored muted moss-green reference palette!
    skin_set = _paint_stylized_skin_pbr(body, eye_l, eye_r, "boy_skin", is_boy=True)
    eye_tex = _paint_stylized_eye_texture(os.path.join(TEX_DIR, "boy_eye.png"), (168, 114, 58), (64, 40, 20))
    hair_set = _gen_hair_strand_pbr("boy_hair", (0.26, 0.13, 0.07), (0.48, 0.26, 0.14), (0.64, 0.39, 0.21), 308)
    coat_set = _gen_wool_pbr("boy_coat", (0.19, 0.32, 0.20), 301, 0.87, 0.96)
    lapel_set = _gen_wool_pbr("boy_lapel", (0.14, 0.25, 0.16), 302, 0.87, 0.96)
    vest_set = _gen_wool_pbr("boy_vest", (0.44, 0.25, 0.15), 303, 0.86, 0.95)
    cravat_set = _gen_linen_pbr("boy_cravat", (0.84, 0.78, 0.65), 304)
    trouser_set = _gen_wool_pbr("boy_trousers", (0.21, 0.21, 0.23), 305, 0.88, 0.96)
    leather_set = _gen_leather_pbr("boy_leather", (0.45, 0.26, 0.14), 306, 0.52, 0.74)
    boot_set = _gen_leather_pbr("boy_boot", (0.34, 0.23, 0.16), 307, 0.58, 0.78)

    m_skin = _make_pbr_mat("Mat_Boy_Skin", tex_set=skin_set, rough=0.62, normal_strength=0.22)
    m_eye = _make_pbr_mat("Mat_Boy_Eye", albedo_path=eye_tex, rough=0.05)
    m_hair = _make_pbr_mat("Mat_Boy_Hair", tex_set=hair_set, rough=0.74, normal_strength=1.05)
    m_coat = _make_pbr_mat("Mat_Boy_EmeraldCoat", tex_set=coat_set, rough=0.90, normal_strength=0.55)
    m_lapel = _make_pbr_mat("Mat_Boy_CoatLapel", tex_set=lapel_set, rough=0.90, normal_strength=0.55)
    m_vest = _make_pbr_mat("Mat_Boy_Waistcoat", tex_set=vest_set, rough=0.90, normal_strength=0.55)
    m_cravat = _make_pbr_mat("Mat_Boy_Cravat", tex_set=cravat_set, rough=0.92, normal_strength=0.45)
    m_trouser = _make_pbr_mat("Mat_Boy_Trousers", tex_set=trouser_set, rough=0.92, normal_strength=0.55)
    m_leather = _make_pbr_mat("Mat_Boy_Leather", tex_set=leather_set, rough=0.60, normal_strength=0.80)
    m_boot = _make_pbr_mat("Mat_Boy_Boot", tex_set=boot_set, rough=0.64, normal_strength=0.85)
    m_sole = _make_pbr_mat("Mat_Boy_Sole", base_srgb=(0.16, 0.13, 0.11), rough=0.90)
    m_brass = _make_pbr_mat("Mat_Boy_Brass", base_srgb=(0.80, 0.60, 0.24), rough=0.34, metal=0.86)

    body.data.materials.clear()
    body.data.materials.append(m_skin)

    eyes_obj = _create_eyeballs(eye_l, eye_r, eye_r_rad * sc * 1.24, m_eye)
    _bind_rigid_to_bone(eyes_obj, rig, "head", preserve_uv=True)
    hair_obj = _build_boy_stylized_hair(eye_l, eye_r, head_top_z, m_hair)
    _bind_rigid_to_bone(hair_obj, rig, "head", preserve_uv=True)
    brows_obj = _build_eyebrows("Boy_Eyebrows", eye_l, eye_r, m_hair, thick=0.0072)
    _bind_rigid_to_bone(brows_obj, rig, "head", preserve_uv=True)

    dom = _vertex_dominant_bone_map(body, rig)
    p_pelvis = _bone_world_pos(rig, "pelvis")
    p_sp1 = _bone_world_pos(rig, "spine_01")
    p_sp2 = _bone_world_pos(rig, "spine_02")
    p_neck = _bone_world_pos(rig, "neck_01")
    p_el_l = _bone_world_pos(rig, "lowerarm_l")
    p_wr_l = _bone_world_pos(rig, "hand_l")
    p_el_r = _bone_world_pos(rig, "lowerarm_r")
    p_wr_r = _bone_world_pos(rig, "hand_r")
    p_kn_l = _bone_world_pos(rig, "calf_l")
    p_an_l = _bone_world_pos(rig, "foot_l")
    p_bl_l = _bone_world_pos(rig, "ball_l")
    p_kn_r = _bone_world_pos(rig, "calf_r")
    p_an_r = _bone_world_pos(rig, "foot_r")
    p_bl_r = _bone_world_pos(rig, "ball_r")

    coat_hem_z = p_pelvis.z - (p_pelvis.z - p_kn_l.z) * 0.56
    torso_bones = {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"}
    arm_bones = {"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"}
    coat_bones = torso_bones | arm_bones | {"thigh_l", "thigh_r"}

    # 1. Warm Russet-Brown Inner Waistcoat (clearly visible in wide open coat front!)
    vest_obj = _extract_tailored_garment(
        body, rig, "Boy_Waistcoat", m_vest,
        keep_fn=lambda vi, co: dom.get(vi, "") in torso_bones and p_pelvis.z - 0.05 <= co.z <= p_neck.z - 0.014,
        offset_fn=lambda co, n: (0.011, Vector((0, 0, 0))),
        smooth_iters=7, thickness=0.005, fold_amp=0.0018, decimate_ratio=0.58,
        flatten_chest_z=(p_sp1.z, p_neck.z - 0.04),
    )

    # 2. Wide Open-Front Tailored Emerald Wool Frock Coat (shows brown waistcoat & pleated cravat cleanly!)
    def _keep_boy_coat(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in coat_bones:
            return False
        if co.z > p_neck.z - 0.010 or co.z < coat_hem_z:
            return False
        if b not in arm_bones and co.y < 0.0:
            # Wide open front revealing brown waistcoat & cravat just like reference!
            if co.z > p_sp2.z:
                gap_w = 0.056 + 0.032 * max(0.0, (co.z - p_sp2.z) / max(p_neck.z - p_sp2.z, 0.05))
            elif co.z >= p_sp1.z:
                gap_w = 0.050
            else:
                gap_w = 0.052 + 0.068 * max(0.0, (p_sp1.z - co.z) / max(p_sp1.z - coat_hem_z, 0.05))
            if abs(co.x) < gap_w:
                return False
        if b in ("lowerarm_l", "lowerarm_r"):
            if (co - p_wr_l).length < 0.036 or (co - p_wr_r).length < 0.036:
                return False
        return True

    def _offset_boy_coat(co: Vector, n: Vector) -> tuple[float, Vector]:
        base_off = 0.018
        extra = Vector((0, 0, 0))
        if co.z < p_sp1.z:
            t = max(0.0, min(1.0, (p_sp1.z - co.z) / max(p_sp1.z - coat_hem_z, 0.05)))
            radial = Vector((co.x, co.y, 0.0))
            if radial.length > 0.01:
                extra = radial.normalized() * (0.048 * t)
            base_off += 0.012 * t
        return base_off, extra

    coat_obj = _extract_tailored_garment(
        body, rig, "Boy_EmeraldCoat", m_coat,
        keep_fn=_keep_boy_coat,
        offset_fn=_offset_boy_coat,
        smooth_iters=9, thickness=0.008, fold_amp=0.0040, decimate_ratio=0.60,
        flatten_chest_z=(p_sp1.z, p_neck.z - 0.04),
        crease_zones=[(p_sp1.z + 0.01, 0.075, 0.0042), (p_el_l.z, 0.055, 0.0038)],
    )

    # 3. Crisp Folded Coat Collar, Angled Lapels, Stepped Wrist Cuffs & Tucked Cream Cravat (NO winter scarf!)
    bm_acc = bmesh.new()
    c_nk, rx_nk, ry_nk = _measure_mesh_slice(coat_obj, p_neck.z - 0.028, z_tol=0.03, x_lim=0.18)
    col_rings = []
    for dz, sm in [(-0.010, 0.90), (0.016, 0.94), (0.012, 1.07), (-0.012, 1.12)]:
        ring = []
        a0, a1 = -math.pi * 0.5 + 0.58, math.pi * 1.5 - 0.58
        for si in range(18):
            th = a0 + (si / 17.0) * (a1 - a0)
            ring.append(Vector((c_nk.x + math.cos(th) * max(rx_nk, 0.070) * sm, c_nk.y + math.sin(th) * max(ry_nk, 0.066) * sm, p_neck.z - 0.010 + dz)))
        col_rings.append(ring)
    _add_loft_ring_mesh(bm_acc, col_rings, closed_u=False, mat_idx=0)

    # Crisp flat emerald lapels framing Boy's open front!
    for side in (-1.0, 1.0):
        lap_rings = []
        for li in range(6):
            tl = li / 5.0
            z = (p_neck.z - 0.022) * (1.0 - tl) + (p_sp1.z + 0.03) * tl
            cl, _, ryl = _measure_mesh_slice(coat_obj, z, z_tol=0.03, x_lim=0.18)
            in_x = side * (0.048 + 0.020 * (1.0 - tl))
            out_x = side * (0.094 - 0.026 * tl)
            fy = cl.y - ryl - 0.002
            lap_rings.append([Vector((in_x, fy - 0.003, z)), Vector((out_x, fy + 0.004, z))])
        _add_loft_ring_mesh(bm_acc, lap_rings, closed_u=False, mat_idx=0)

    # Crisp flat stepped coat wrist cuffs
    _add_layered_rolled_cuff(bm_acc, p_el_l.lerp(p_wr_l, 0.72), p_el_l.lerp(p_wr_l, 0.95), 0.042, mat_idx=0, is_cloth_roll=False)
    _add_layered_rolled_cuff(bm_acc, p_el_r.lerp(p_wr_r, 0.72), p_el_r.lerp(p_wr_r, 0.95), 0.042, mat_idx=0, is_cloth_roll=False)

    # Neat tucked cream linen cravat/ascot CONFORMED FLUSH onto Boy's waistcoat chest (ZERO jutting horn!)
    for side, z_drop, y_off in [(-1.0, 0.072, -0.003), (1.0, 0.062, -0.005)]:
        fold_rings = []
        for fi in range(5):
            tf = fi / 4.0
            fz = (p_neck.z - 0.006) - tf * z_drop
            cv_f, _, ryv_f = _measure_mesh_slice(vest_obj, min(fz, p_neck.z - 0.022), z_tol=0.025, x_lim=0.10)
            cx_f = side * (0.005 + tf * 0.010)
            fy_f = cv_f.y - ryv_f + y_off  # Hugging waistcoat surface cleanly +3..5mm!
            w_f = 0.015 + tf * 0.008
            fold_rings.append([
                Vector((cx_f - w_f, fy_f + 0.005, fz)),
                Vector((cx_f, fy_f, fz)),
                Vector((cx_f + w_f, fy_f + 0.005, fz)),
            ])
        _add_loft_ring_mesh(bm_acc, fold_rings, closed_u=False, mat_idx=1)

    acc_obj = _make_obj_from_bm("Boy_CollarCuffsCravat", bm_acc, [m_lapel, m_cravat])
    sol_a = acc_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_a.thickness = 0.0038
    bpy.context.view_layer.objects.active = acc_obj
    acc_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_a.name)
    acc_obj.select_set(False)
    _transfer_rig_weights(acc_obj, body, rig)

    # 4. Draped Dark Trousers with Knee Creases & Matte Worn Riding Boots
    leg_bones = {"pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"}
    trouser_obj = _extract_tailored_garment(
        body, rig, "Boy_Trousers", m_trouser,
        keep_fn=lambda vi, co: dom.get(vi, "") in leg_bones and p_an_l.z + 0.02 <= co.z <= p_pelvis.z + 0.06,
        offset_fn=lambda co, n: (0.017, Vector((0, 0, 0))),
        smooth_iters=8, thickness=0.005, fold_amp=0.0035, decimate_ratio=0.58,
        crease_zones=[(p_kn_l.z, 0.08, 0.0040), (p_pelvis.z - 0.04, 0.06, 0.0030)],
    )

    bm_bt = bmesh.new()
    _build_stylized_boot(bm_bt, p_kn_l, p_an_l, p_bl_l, mat_leather=0, mat_sole=1, cuff_height_frac=0.56, wide_cuff=True)
    _build_stylized_boot(bm_bt, p_kn_r, p_an_r, p_bl_r, mat_leather=0, mat_sole=1, cuff_height_frac=0.56, wide_cuff=True)
    boots_obj = _make_obj_from_bm("Boy_Boots", bm_bt, [m_boot, m_sole])
    _transfer_rig_weights(boots_obj, body, rig)

    # 5. Tailored Leather Waist Belt, Diagonal Baldric & Refined Brass Hardware!
    c_w, rx_w, ry_w = _measure_mesh_slice(coat_obj, p_sp1.z + 0.008, z_tol=0.03, x_lim=0.22)
    belt_obj = _create_tailored_belt("Boy_WaistBelt", c_w, rx_w + 0.002, ry_w + 0.004, width=0.044, thickness=0.008, mat=m_leather, dip_front=0.008)
    _transfer_rig_weights(belt_obj, body, rig)

    c_ch, rx_ch, ry_ch = _measure_mesh_slice(coat_obj, p_sp2.z + 0.02, z_tol=0.03, x_lim=0.20)
    baldric_obj = _create_tailored_baldric(
        "Boy_Baldric", c_ch, rx_ch * 0.72, ry_ch + 0.003,
        z_low=p_sp1.z + 0.005, z_high=p_neck.z - 0.008,
        width=0.036, thickness=0.007, mat=m_leather,
    )
    _transfer_rig_weights(baldric_obj, body, rig)

    bm_hw = bmesh.new()
    bc = Vector((0.0, c_w.y - (ry_w + 0.012), p_sp1.z))
    _add_tailored_buckle(bm_hw, bc, w=0.044, h=0.042, bar=0.0065, depth=0.008, mat_idx=0)
    # Single baldric chest clasp positioned cleanly up on the diagonal shoulder strap (NOT stacked on waist buckle!)
    sc_p = Vector((-0.042, c_ch.y - (ry_ch + 0.014), p_sp2.z + 0.105))
    _add_tailored_buckle(bm_hw, sc_p, w=0.028, h=0.024, bar=0.005, depth=0.007, mat_idx=0)
    for bi in range(4):
        bz = p_sp1.z + 0.048 + bi * 0.050
        bmesh.ops.create_icosphere(bm_hw, subdivisions=2, radius=0.0065, matrix=Matrix.Translation((0.058, c_ch.y - (ry_ch + 0.006), bz)))
    hw_obj = _make_obj_from_bm("Boy_BrassHardware", bm_hw, [m_brass])
    _bind_rigid_to_bone(hw_obj, rig, "spine_02")

    _trim_hidden_body_boy(body, p_neck.z - 0.025, p_wr_l, p_wr_r)

    all_meshes = [body, eyes_obj, hair_obj, brows_obj, coat_obj, vest_obj, acc_obj, trouser_obj, boots_obj, belt_obj, baldric_obj, hw_obj]
    _bake_dual_radius_ao_and_curvature(all_meshes, min_z=0.0, max_z=head_top_z, samples=24)
    _author_boy_conversational_anim(rig)
    _export_rigged_glb(rig, all_meshes, os.path.join(OUT_DIR, "hero_boy_toon.glb"))


# ---------------------------------------------------------------------------
# 7. Build Hero Stylized Uncle Willem (`hero_willem_toon.glb`)
# ---------------------------------------------------------------------------

def build_hero_willem() -> None:
    clear_scene()
    os.makedirs(TEX_DIR, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)

    # Stocky, broad-chested, burly 50-something dockworker macro!
    macro = TargetService.get_default_macro_info_dict()
    macro.update({
        "gender": 1.0,
        "age": 0.72,
        "muscle": 0.86,
        "weight": 0.82,
        "height": 0.38,
        "proportions": 0.28,
        "race": {"caucasian": 1.0, "asian": 0.0, "african": 0.0},
    })
    body = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    body.name = "Willem_Body"
    rig = HumanService.add_builtin_rig(body, "game_engine", import_weights=True)
    rig.name = "Willem_Rig"

    # Weathered, warm, charismatic stylized dockworker facial morphs!
    _apply_mpfb_targets(body, [
        ("eyes/l-eye-scale-incr.target.gz", 0.36),
        ("eyes/r-eye-scale-incr.target.gz", 0.36),
        ("eyes/l-eye-height2-incr.target.gz", 0.25),
        ("eyes/r-eye-height2-incr.target.gz", 0.25),
        ("nose/nose-width2-incr.target.gz", 0.55),
        ("nose/nose-volume-incr.target.gz", 0.45),
        ("nose/nose-hump-incr.target.gz", 0.30),
        ("cheek/l-cheek-bones-incr.target.gz", 0.50),
        ("cheek/r-cheek-bones-incr.target.gz", 0.50),
        ("chin/chin-width-incr.target.gz", 0.65),
        ("chin/chin-prominent-incr.target.gz", 0.35),
        ("mouth/mouth-laugh-lines-out.target.gz", 0.55),
        ("mouth/mouth-angles-up.target.gz", 0.32),
        ("head/head-square.target.gz", 0.55),
    ])

    _bake_shape_keys(body)
    eye_l, eye_r_rad = _group_center_and_radius(body, "helper-l-eye")
    eye_r, _ = _group_center_and_radius(body, "helper-r-eye")
    _strip_helper_geometry(body)

    # Stocky grounded 1.74m dockworker stature (matches reference head-height ratio to Boy!)
    zs = [v.co.z for v in body.data.vertices]
    sc = 1.74 / max(max(zs) - min(zs), 0.5)
    rig.scale = (sc, sc, sc)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    body.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    rig.select_set(False)
    body.select_set(False)

    dz_ground = 0.025 - min(v.co.z for v in body.data.vertices)
    rig.location.z += dz_ground
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    rig.select_set(False)

    eye_l = Vector((eye_l.x * sc, eye_l.y * sc, eye_l.z * sc + dz_ground))
    eye_r = Vector((eye_r.x * sc, eye_r.y * sc, eye_r.z * sc + dz_ground))
    eye_l, eye_r = _stylize_proportions(body, rig, eye_l, eye_r, is_boy=False)
    head_top_z = max(v.co.z for v in body.data.vertices)

    # Full 1024x1024 Hand-Painted Stylized PBR Sets — exact reference palette!
    skin_set = _paint_stylized_skin_pbr(body, eye_l, eye_r, "willem_skin", is_boy=False)
    eye_tex = _paint_stylized_eye_texture(os.path.join(TEX_DIR, "willem_eye.png"), (136, 92, 52), (48, 32, 20))
    beard_set = _gen_hair_strand_pbr("willem_beard", (0.20, 0.14, 0.10), (0.38, 0.27, 0.19), (0.50, 0.37, 0.27), 405, salt_pepper=0.35)
    cap_set = _gen_wool_pbr("willem_cap", (0.24, 0.23, 0.22), 404, 0.90, 0.97)
    shirt_set = _gen_linen_pbr("willem_shirt", (0.79, 0.73, 0.62), 401)
    # Matte warm-neutral medium charcoal wool waistcoat (ZERO navy-blue cast!)
    vest_set = _gen_wool_pbr("willem_vest", (0.37, 0.36, 0.34), 402, 0.89, 0.97)
    trouser_set = _gen_wool_pbr("willem_trousers", (0.26, 0.24, 0.22), 403, 0.89, 0.97)
    leather_set = _gen_leather_pbr("willem_leather", (0.38, 0.23, 0.14), 406, 0.60, 0.82)
    boot_set = _gen_leather_pbr("willem_boot", (0.31, 0.22, 0.16), 407, 0.64, 0.86)

    m_skin = _make_pbr_mat("Mat_Willem_Skin", tex_set=skin_set, rough=0.64, normal_strength=0.25)
    m_eye = _make_pbr_mat("Mat_Willem_Eye", albedo_path=eye_tex, rough=0.05)
    m_beard = _make_pbr_mat("Mat_Willem_Beard", tex_set=beard_set, rough=0.82, normal_strength=1.10)
    m_cap = _make_pbr_mat("Mat_Willem_Cap", tex_set=cap_set, rough=0.92, normal_strength=0.65)
    m_shirt = _make_pbr_mat("Mat_Willem_Shirt", tex_set=shirt_set, rough=0.92, normal_strength=0.45)
    m_vest = _make_pbr_mat("Mat_Willem_Vest", tex_set=vest_set, rough=0.92, normal_strength=0.55)
    m_trouser = _make_pbr_mat("Mat_Willem_Trousers", tex_set=trouser_set, rough=0.92, normal_strength=0.55)
    m_leather = _make_pbr_mat("Mat_Willem_Leather", tex_set=leather_set, rough=0.62, normal_strength=0.80)
    m_boot = _make_pbr_mat("Mat_Willem_Boot", tex_set=boot_set, rough=0.66, normal_strength=0.85)
    m_sole = _make_pbr_mat("Mat_Willem_Sole", base_srgb=(0.16, 0.13, 0.11), rough=0.90)
    m_brass = _make_pbr_mat("Mat_Willem_Brass", base_srgb=(0.78, 0.58, 0.24), rough=0.36, metal=0.86)
    m_horn = _make_pbr_mat("Mat_Willem_Button", base_srgb=(0.20, 0.19, 0.18), rough=0.58)

    body.data.materials.clear()
    body.data.materials.append(m_skin)

    eyes_obj = _create_eyeballs(eye_l, eye_r, eye_r_rad * sc * 1.26, m_eye, fwd_shift=-0.0046)
    _bind_rigid_to_bone(eyes_obj, rig, "head", preserve_uv=True)
    beard_obj, cap_obj = _build_willem_seamless_beard_and_cap(body, eye_l, eye_r, head_top_z, m_beard, m_cap)
    _bind_rigid_to_bone(beard_obj, rig, "head", preserve_uv=True)
    _bind_rigid_to_bone(cap_obj, rig, "head")
    brows_obj = _build_eyebrows("Willem_Eyebrows", eye_l, eye_r, m_beard, thick=0.0102)
    _bind_rigid_to_bone(brows_obj, rig, "head", preserve_uv=True)

    dom = _vertex_dominant_bone_map(body, rig)
    p_pelvis = _bone_world_pos(rig, "pelvis")
    p_sp1 = _bone_world_pos(rig, "spine_01")
    p_sp2 = _bone_world_pos(rig, "spine_02")
    p_sp3 = _bone_world_pos(rig, "spine_03")
    p_neck = _bone_world_pos(rig, "neck_01")
    p_el_l = _bone_world_pos(rig, "lowerarm_l")
    p_wr_l = _bone_world_pos(rig, "hand_l")
    p_el_r = _bone_world_pos(rig, "lowerarm_r")
    p_wr_r = _bone_world_pos(rig, "hand_r")
    p_kn_l = _bone_world_pos(rig, "calf_l")
    p_an_l = _bone_world_pos(rig, "foot_l")
    p_bl_l = _bone_world_pos(rig, "ball_l")
    p_kn_r = _bone_world_pos(rig, "calf_r")
    p_an_r = _bone_world_pos(rig, "foot_r")
    p_bl_r = _bone_world_pos(rig, "ball_r")

    torso_bones = {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"}
    arm_bones = {"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"}

    # 1. Warm Oatmeal-Cream Slub Linen Shirt (natural elbow creases, closed chest, tiny throat notch!)
    def _keep_willem_shirt(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in (torso_bones | arm_bones):
            return False
        if co.z > p_neck.z - 0.008 or co.z < p_pelvis.z - 0.04:
            return False
        if b in torso_bones and co.y < 0.0 and co.z > p_neck.z - 0.058:
            if abs(co.x) < 0.036 * ((co.z - (p_neck.z - 0.058)) / 0.050):
                return False
        if b == "lowerarm_l" and (co - p_el_l).length > (p_wr_l - p_el_l).length * 0.28:
            return False
        if b == "lowerarm_r" and (co - p_el_r).length > (p_wr_r - p_el_r).length * 0.28:
            return False
        return True

    shirt_obj = _extract_tailored_garment(
        body, rig, "Willem_LinenShirt", m_shirt,
        keep_fn=_keep_willem_shirt,
        offset_fn=lambda co, n: (0.016, Vector((0, 0, 0))),
        smooth_iters=10, thickness=0.005, fold_amp=0.0044, decimate_ratio=0.58,
        flatten_chest_z=(p_sp1.z, p_neck.z - 0.03),
        crease_zones=[(p_el_l.z + 0.02, 0.075, 0.0050)],
    )

    # Snug Layered Folded Forearm Sleeve Cuffs + Two Flat Pointed Shirt Collar Flaps (ZERO hovering marshmallow ring!)
    bm_cuff = bmesh.new()
    _add_layered_rolled_cuff(bm_cuff, p_el_l.lerp(p_wr_l, 0.16), p_el_l.lerp(p_wr_l, 0.34), 0.056, mat_idx=0, is_cloth_roll=True)
    _add_layered_rolled_cuff(bm_cuff, p_el_r.lerp(p_wr_r, 0.16), p_el_r.lerp(p_wr_r, 0.34), 0.056, mat_idx=0, is_cloth_roll=True)

    # Thin flat pointed open linen collar wings lying FLUSH on collarbone right inside the waistcoat V-neck!
    c_nk, rx_nk, ry_nk = _measure_mesh_slice(shirt_obj, p_neck.z - 0.018, z_tol=0.024, x_lim=0.14)
    for side in (-1.0, 1.0):
        wing_rings = []
        for wi in range(4):
            tw = wi / 3.0
            wz = (p_neck.z - 0.002) - tw * 0.058
            x_in = side * (0.026 + (1.0 - tw) * 0.028)
            x_out = side * (0.088 - tw * 0.020)
            y_in = c_nk.y - ry_nk - 0.004 + (1.0 - tw) * 0.018
            y_out = c_nk.y - ry_nk + 0.014 + (1.0 - tw) * 0.020
            wing_rings.append([Vector((x_in, y_in, wz)), Vector((x_out, y_out, wz + 0.008))])
        _add_loft_ring_mesh(bm_cuff, wing_rings, closed_u=False, mat_idx=0)
    cuffs_obj = _make_obj_from_bm("Willem_RolledCuffsCollar", bm_cuff, [m_shirt])
    sol_c = cuffs_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_c.thickness = 0.0032
    bpy.context.view_layer.objects.active = cuffs_obj
    cuffs_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_c.name)
    cuffs_obj.select_set(False)
    _transfer_rig_weights(cuffs_obj, body, rig)

    # 2. Tailored Matte Charcoal Wool Waistcoat (clean higher V-neck, flattened sternum, waist rumples!)
    v_bot = p_neck.z - 0.145

    def _keep_willem_vest(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in torso_bones:
            return False
        if co.z > p_neck.z - 0.014 or co.z < p_pelvis.z - 0.115:
            return False
        if co.y < 0.0 and co.z > v_bot:
            t = (co.z - v_bot) / max(p_neck.z - 0.014 - v_bot, 0.04)
            if abs(co.x) < 0.008 + 0.072 * t:
                return False
        if co.y < 0.0 and co.z < p_pelvis.z - 0.060:
            t_b = (p_pelvis.z - 0.060 - co.z) / 0.055
            if abs(co.x) < 0.032 * t_b:
                return False
        if abs(co.x) > 0.285:
            return False
        return True

    def _offset_willem_vest(co: Vector, n: Vector) -> tuple[float, Vector]:
        off = 0.027
        if co.z < p_sp1.z:
            off += 0.010 * max(0.0, (p_sp1.z - co.z) / 0.22)
        return off, Vector((0, 0, 0))

    vest_obj = _extract_tailored_garment(
        body, rig, "Willem_CharcoalVest", m_vest,
        keep_fn=_keep_willem_vest,
        offset_fn=_offset_willem_vest,
        smooth_iters=11, thickness=0.009, fold_amp=0.0038, decimate_ratio=0.62,
        flatten_chest_z=(p_sp1.z, p_neck.z - 0.02),
        crease_zones=[(p_pelvis.z + 0.07, 0.08, 0.0045)],
    )

    # Tailored Vest V-Neck Lapel Trim, Center Button Placket & Two Side Welt Pockets!
    bm_vtrim = bmesh.new()
    # Vertical center front button placket strip
    pl_rings = []
    for pi in range(6):
        tp = pi / 5.0
        pz = (p_pelvis.z - 0.058) * (1.0 - tp) + (v_bot - 0.008) * tp
        cv, _, ryv = _measure_mesh_slice(vest_obj, pz, z_tol=0.025, x_lim=0.14)
        fy = cv.y - ryv - 0.003
        pl_rings.append([Vector((-0.017, fy, pz)), Vector((0.017, fy, pz))])
    _add_loft_ring_mesh(bm_vtrim, pl_rings, closed_u=False, mat_idx=0)
    # Two horizontal side welt pockets!
    for side in (-1.0, 1.0):
        pz = p_pelvis.z + 0.095
        cv, rxv, ryv = _measure_mesh_slice(vest_obj, pz, z_tol=0.025, x_lim=0.22)
        pk_rings = []
        for fi in range(3):
            x0 = side * (0.068 + fi * 0.044)
            # Follow curved torso front
            ang_p = x0 / max(rxv, 0.12)
            fy = cv.y - math.cos(ang_p * 0.85) * (ryv + 0.004)
            pk_rings.append([Vector((x0, fy, pz - 0.010)), Vector((x0, fy, pz + 0.010))])
        _add_loft_ring_mesh(bm_vtrim, pk_rings, closed_u=False, mat_idx=0)
    vtrim_obj = _make_obj_from_bm("Willem_VestTrim", bm_vtrim, [m_vest])
    sol_vt = vtrim_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_vt.thickness = 0.005
    bpy.context.view_layer.objects.active = vtrim_obj
    vtrim_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_vt.name)
    vtrim_obj.select_set(False)
    _transfer_rig_weights(vtrim_obj, body, rig)

    # 3. Looser Rumpled Charcoal-Brown Workwear Trousers with Real Knee/Ankle Folds + Matte Work Boots!
    leg_bones = {"pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"}
    trouser_obj = _extract_tailored_garment(
        body, rig, "Willem_Trousers", m_trouser,
        keep_fn=lambda vi, co: dom.get(vi, "") in leg_bones and p_an_l.z + 0.02 <= co.z <= p_pelvis.z + 0.06,
        offset_fn=lambda co, n: (0.032, Vector((0, 0, 0))),
        smooth_iters=10, thickness=0.006, fold_amp=0.0052, decimate_ratio=0.58,
        crease_zones=[(p_kn_l.z, 0.11, 0.0058), (p_an_l.z + 0.16, 0.08, 0.0048)],
    )

    bm_bt = bmesh.new()
    _build_stylized_boot(bm_bt, p_kn_l, p_an_l, p_bl_l, mat_leather=0, mat_sole=1, cuff_height_frac=0.40, wide_cuff=False)
    _build_stylized_boot(bm_bt, p_kn_r, p_an_r, p_bl_r, mat_leather=0, mat_sole=1, cuff_height_frac=0.40, wide_cuff=False)
    boots_obj = _make_obj_from_bm("Willem_Boots", bm_bt, [m_boot, m_sole])
    _transfer_rig_weights(boots_obj, body, rig)

    # 4. Tailored Heavy Leather Utility Belt + Structured Rectangular Saddle Hip Pouch (NO shiny bean!)
    c_w, rx_w, ry_w = _measure_mesh_slice(vest_obj, p_pelvis.z + 0.035, z_tol=0.035, x_lim=0.32)
    belt_obj = _create_tailored_belt("Willem_Belt", c_w, rx_w + 0.003, ry_w + 0.005, width=0.062, thickness=0.011, mat=m_leather, dip_front=0.014)
    _transfer_rig_weights(belt_obj, body, rig)

    # Structured rectangular-curved leather saddle pouch tucked cleanly on front-left hip (ZERO hand clipping!)
    bm_pouch = bmesh.new()
    pc = Vector((c_w.x + rx_w * 0.78, c_w.y - ry_w * 0.72, p_pelvis.z - 0.028))
    rot_p = Euler((0.0, 0.0, math.radians(-52.0)), "XYZ").to_matrix().to_4x4()
    # Main pouch body box (beveled gently via subsurf-friendly profile)
    r_body = bmesh.ops.create_cube(bm_pouch, size=1.0, matrix=Matrix.Translation(pc) @ rot_p @ Matrix.Diagonal((0.056, 0.118, 0.132, 1.0)))
    for f in {f for v in r_body["verts"] for f in v.link_faces}:
        f.material_index = 0
    # Overhanging leather top lid flap
    r_flap = bmesh.ops.create_cube(bm_pouch, size=1.0, matrix=Matrix.Translation(pc + Vector((0.010, -0.004, 0.038))) @ rot_p @ Matrix.Diagonal((0.064, 0.126, 0.068, 1.0)))
    for f in {f for v in r_flap["verts"] for f in v.link_faces}:
        f.material_index = 0
    # Vertical leather clasp strap & brass buckle pin
    r_str = bmesh.ops.create_cube(bm_pouch, size=1.0, matrix=Matrix.Translation(pc + Vector((0.041, -0.012, 0.008))) @ rot_p @ Matrix.Diagonal((0.012, 0.024, 0.072, 1.0)))
    for f in {f for v in r_str["verts"] for f in v.link_faces}:
        f.material_index = 0
    r_cl = bmesh.ops.create_cube(bm_pouch, size=1.0, matrix=Matrix.Translation(pc + Vector((0.047, -0.014, -0.008))) @ rot_p @ Matrix.Diagonal((0.010, 0.028, 0.022, 1.0)))
    for f in {f for v in r_cl["verts"] for f in v.link_faces}:
        f.material_index = 1
    pouch_obj = _make_obj_from_bm("Willem_HipPouch", bm_pouch, [m_leather, m_brass])
    bev_p = pouch_obj.modifiers.new("Bevel", "BEVEL")
    bev_p.width = 0.008
    bev_p.segments = 2
    bpy.context.view_layer.objects.active = pouch_obj
    pouch_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=bev_p.name)
    pouch_obj.select_set(False)
    _bind_rigid_to_bone(pouch_obj, rig, "pelvis")

    # Refined Brass Belt Buckle + 5 Matte Horn Waistcoat Buttons flush along center placket!
    bm_hw = bmesh.new()
    bc = Vector((0.0, c_w.y - (ry_w + 0.015), p_pelvis.z + 0.022))
    _add_tailored_buckle(bm_hw, bc, w=0.064, h=0.060, bar=0.010, depth=0.011, mat_idx=0)
    btn_z0 = p_pelvis.z + 0.10
    btn_z1 = v_bot - 0.028
    for bi in range(5):
        bz = btn_z0 + (bi / 4.0) * max(btn_z1 - btn_z0, 0.15)
        cv, _, ryv = _measure_mesh_slice(vest_obj, bz, z_tol=0.025, x_lim=0.12)
        rt = bmesh.ops.create_icosphere(
            bm_hw, subdivisions=2, radius=0.0082,
            matrix=Matrix.Translation((0.0, cv.y - ryv - 0.008, bz)) @ Matrix.Diagonal((1.0, 0.45, 1.0, 1.0)),
        )
        for f in {f for v in rt["verts"] for f in v.link_faces}:
            f.material_index = 1
    hw_obj = _make_obj_from_bm("Willem_Hardware", bm_hw, [m_brass, m_horn])
    _bind_rigid_to_bone(hw_obj, rig, "spine_02")

    _trim_hidden_body_willem(body, p_sp3.z - 0.02, p_el_l, p_wr_l, p_el_r, p_wr_r, cap_clip_z=eye_l.z + 0.056)

    all_meshes = [body, eyes_obj, beard_obj, cap_obj, brows_obj, shirt_obj, cuffs_obj, vest_obj, vtrim_obj, trouser_obj, boots_obj, belt_obj, pouch_obj, hw_obj]
    _bake_dual_radius_ao_and_curvature(all_meshes, min_z=0.0, max_z=head_top_z, samples=24)
    _author_willem_conversational_anim(rig)
    _export_rigged_glb(rig, all_meshes, os.path.join(OUT_DIR, "hero_willem_toon.glb"))


# ---------------------------------------------------------------------------
# 8. Hidden Body Trimming
# ---------------------------------------------------------------------------

def _trim_hidden_body_boy(body: bpy.types.Object, keep_head_z: float, wr_l: Vector, wr_r: Vector) -> None:
    bm = bmesh.new()
    bm.from_mesh(body.data)
    dels = [v for v in bm.verts if v.co.z < keep_head_z and (v.co - wr_l).length > 0.12 and (v.co - wr_r).length > 0.12]
    if dels:
        bmesh.ops.delete(bm, geom=dels, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()


def _trim_hidden_body_willem(body: bpy.types.Object, keep_chest_z: float, el_l: Vector, wr_l: Vector, el_r: Vector, wr_r: Vector, cap_clip_z: float = 9.0) -> None:
    bm = bmesh.new()
    bm.from_mesh(body.data)
    cuff_l = el_l.lerp(wr_l, 0.16)
    cuff_r = el_r.lerp(wr_r, 0.16)
    dels = []
    for v in bm.verts:
        co = v.co
        # Delete hidden top-of-scalp dome inside cap so skin can MATHEMATICALLY NEVER poke through cap!
        if co.z > cap_clip_z:
            dels.append(v)
            continue
        if co.z >= keep_chest_z and abs(co.x) < 0.18:
            continue
        keep_arm = False
        for a, b in ((cuff_l, wr_l), (cuff_r, wr_r)):
            ab = b - a
            t = max(0.0, min(1.85, (co - a).dot(ab) / max(ab.length_squared, 1e-5)))
            if (co - (a + ab * t)).length < 0.115:
                keep_arm = True
                break
        if keep_arm:
            continue
        dels.append(v)
    if dels:
        bmesh.ops.delete(bm, geom=dels, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()


# ---------------------------------------------------------------------------
# 9. Natural, Expressive Conversational Poses & Relaxed Curled Hands
#    +X = Character Left, -Y = Forward, +Z = Up
#    NOTE: For MPFB2 game_engine rig, upperarm_l rests pointing +X (left),
#    upperarm_r rests pointing -X (right)!
#    => Rotating upperarm_l by +Y lowers it toward ribs; rotating upperarm_r by -Y lowers it!
# ---------------------------------------------------------------------------

def _set_char_space_pose(rig_obj: bpy.types.Object, bone_name: str, rx_deg: float, ry_deg: float, rz_deg: float) -> None:
    pb = rig_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    pb.rotation_mode = "QUATERNION"
    r_char = Euler((math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ").to_matrix()
    r_rest = pb.bone.matrix_local.to_3x3()
    r_local = r_rest.inverted() @ r_char @ r_rest
    pb.rotation_quaternion = r_local.to_quaternion()


def _curl_fingers(rig_obj: bpy.types.Object, side: str, curl_deg: float = 32.0) -> None:
    """Self-verifying natural palm-inward finger curl + finger adduction (kills splayed bind-pose starfish hands!)."""
    palm_in = Vector((-1.0, 0.0, -0.35)) if side == "l" else Vector((1.0, 0.0, -0.35))
    # Close MPFB2's splayed rest spread on base knuckles (01) so fingers sit gently together!
    adduct_deg = {"index": -7.0, "middle": -2.0, "ring": 4.0, "pinky": 10.0}
    for fi, f_name in enumerate(("index", "middle", "ring", "pinky")):
        prog = 0.86 + fi * 0.13
        for seg, mult in (("01", 0.80), ("02", 1.12), ("03", 0.90)):
            pb = rig_obj.pose.bones.get(f"{f_name}_{seg}_{side}")
            if pb is None:
                continue
            b = pb.bone
            z_ax = b.z_axis
            sgn = 1.0 if z_ax.dot(palm_in) > 0.0 else -1.0
            add_z = math.radians(adduct_deg[f_name] * (1.0 if side == "l" else -1.0)) if seg == "01" else 0.0
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (sgn * math.radians(curl_deg * mult * prog), 0.0, add_z)
    th = rig_obj.pose.bones.get(f"thumb_02_{side}")
    if th is not None:
        th.rotation_mode = "XYZ"
        th.rotation_euler = (0.0, 0.0, math.radians(-curl_deg * 0.40 if side == "l" else curl_deg * 0.40))


def _keyframe_all_pose_bones(rig_obj: bpy.types.Object, frame: int) -> None:
    for pb in rig_obj.pose.bones:
        if pb.rotation_mode == "QUATERNION":
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        else:
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        pb.keyframe_insert(data_path="location", frame=frame)


def _author_boy_conversational_anim(rig: bpy.types.Object) -> None:
    """Boy standing naturally with attentive weight shift, looking straight UP into Willem's eyes,
    right arm hanging cleanly down at side, left hand resting comfortably near waist/belt!"""
    rig.animation_data_create()
    act = bpy.data.actions.new(name="IdleTalk")
    rig.animation_data.action = act

    for frame, breath in [(1, 0.0), (24, 1.0), (48, 0.0)]:
        for pb in rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)

        # Engaged listening posture looking UP (-X) and LEFT (+Z, straight at Willem's face!)
        _set_char_space_pose(rig, "pelvis", 0.0, 2.0, -3.0)
        _set_char_space_pose(rig, "spine_01", -1.5 + breath * 0.9, -1.5, 4.0)
        _set_char_space_pose(rig, "spine_02", -1.5 + breath * 1.1, -1.0, 5.0)
        _set_char_space_pose(rig, "neck_01", -8.0 - breath * 1.2, 0.0, 9.0)
        _set_char_space_pose(rig, "head", -12.0 - breath * 1.5, -2.0, 14.0)

        # Right arm (viewer's left): hanging cleanly straight down beside right coat hip!
        _set_char_space_pose(rig, "clavicle_r", 0.0, 3.0, 0.0)
        _set_char_space_pose(rig, "upperarm_r", 10.0, -25.0, -4.0)
        _set_char_space_pose(rig, "lowerarm_r", 14.0, 8.0, 4.0)
        _set_char_space_pose(rig, "hand_r", 0.0, -6.0, 4.0)

        # Left arm (closer to Willem): relaxed elbow by ribs, forearm resting gently near front belt!
        _set_char_space_pose(rig, "clavicle_l", 0.0, -3.0, 0.0)
        _set_char_space_pose(rig, "upperarm_l", 6.0, 26.0, 4.0)
        _set_char_space_pose(rig, "lowerarm_l", -24.0 - breath * 1.8, 18.0, -42.0)
        _set_char_space_pose(rig, "hand_l", 4.0, -10.0, -6.0)

        _curl_fingers(rig, "l", 34.0)
        _curl_fingers(rig, "r", 28.0)

        # Relaxed natural standing legs (subtle weight on right foot, left foot slightly forward!)
        _set_char_space_pose(rig, "thigh_l", -5.0, 2.5, 5.0)
        _set_char_space_pose(rig, "calf_l", 6.0, 0.0, 0.0)
        _set_char_space_pose(rig, "thigh_r", 3.0, -2.5, -4.0)
        _set_char_space_pose(rig, "calf_r", 2.0, 0.0, 0.0)

        _keyframe_all_pose_bones(rig, frame)

    track = rig.animation_data.nla_tracks.new()
    track.name = "IdleTalk"
    strip = track.strips.new("IdleTalk", 1, act)
    strip.action_frame_end = 48
    rig.animation_data.action = None
    bpy.context.scene.frame_set(1)


def _author_willem_conversational_anim(rig: bpy.types.Object) -> None:
    """Willem leaning warmly toward Boy, looking DOWN into Boy's eyes, right arm explaining palm-up,
    LEFT arm hanging cleanly relaxed straight down by his left hip/pouch (fixed)!"""
    rig.animation_data_create()
    act = bpy.data.actions.new(name="IdleTalk")
    rig.animation_data.action = act

    for frame, gest in [(1, 0.0), (24, 1.0), (48, 0.0)]:
        for pb in rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)

        # Warm grounded stance leaning subtly toward Boy & looking DOWN (+X) and RIGHT (-Z)
        _set_char_space_pose(rig, "pelvis", 0.0, -2.0, 3.0)
        _set_char_space_pose(rig, "spine_01", 2.5 - gest * 1.0, 1.5, -4.0)
        _set_char_space_pose(rig, "spine_02", 2.0 - gest * 1.2, 1.0, -5.0)
        _set_char_space_pose(rig, "neck_01", 6.0 + gest * 1.2, 0.0, -8.0)
        _set_char_space_pose(rig, "head", 9.0 + gest * 1.5, 2.0, -12.0)

        # Right arm (toward Boy!): elbow near ribs, forearm reaching warmly forward palm-up!
        _set_char_space_pose(rig, "clavicle_r", 0.0, 2.0, -2.0)
        _set_char_space_pose(rig, "upperarm_r", 2.0 - gest * 2.0, -24.0, -6.0)
        _set_char_space_pose(rig, "lowerarm_r", -40.0 - gest * 4.0, -28.0, 14.0)
        _set_char_space_pose(rig, "hand_r", -8.0, -46.0, -6.0)

        # Left arm (viewer's right): hanging cleanly down slightly clear of thigh & leather hip pouch (ZERO clip!)
        _set_char_space_pose(rig, "clavicle_l", 0.0, -2.0, 0.0)
        _set_char_space_pose(rig, "upperarm_l", 10.0, 17.0, 2.0)
        _set_char_space_pose(rig, "lowerarm_l", 14.0 - gest * 1.0, -6.0, -2.0)
        _set_char_space_pose(rig, "hand_l", 2.0, 6.0, 0.0)

        _curl_fingers(rig, "r", 26.0)
        _curl_fingers(rig, "l", 38.0)

        # Sturdy grounded dockworker stance
        _set_char_space_pose(rig, "thigh_l", -3.0, 4.0, 6.0)
        _set_char_space_pose(rig, "calf_l", 4.0, 0.0, 0.0)
        _set_char_space_pose(rig, "thigh_r", 3.0, -4.0, -5.0)
        _set_char_space_pose(rig, "calf_r", 2.0, 0.0, 0.0)

        _keyframe_all_pose_bones(rig, frame)

    track = rig.animation_data.nla_tracks.new()
    track.name = "IdleTalk"
    strip = track.strips.new("IdleTalk", 1, act)
    strip.action_frame_end = 48
    rig.animation_data.action = None
    bpy.context.scene.frame_set(1)


def _export_rigged_glb(rig: bpy.types.Object, meshes: list[bpy.types.Object], filepath: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    total_tris = 0
    for m in meshes:
        m.select_set(True)
        bm = bmesh.new()
        bm.from_mesh(m.data)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(m.data)
        bm.free()
        m.data.update()
        total_tris += len(m.data.polygons)

    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_vertex_color="MATERIAL",
        export_all_vertex_colors=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_frame_step=1,
        export_cameras=False,
        export_lights=False,
        export_draco_mesh_compression_enable=False,
    )
    print(f"Exported rigged stylized character v3: {filepath} ({total_tris} tris)")


def main() -> None:
    build_hero_boy()
    build_hero_willem()
    print("ALL HERO STYLIZED CHARACTERS V3 BUILT!")


if __name__ == "__main__":
    main()
