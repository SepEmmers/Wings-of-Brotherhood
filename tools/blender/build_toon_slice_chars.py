"""Blender 4.5 Hero Stylized Character Builder v2 (Boy & Uncle Willem — Sea of Thieves / Fable Style).

Key Craft Upgrades in v2 (learned directly from Iteration 1 Godot Visual QA):
  1. Continuous Tailored Garment Extraction + Sculpted Drapery:
     Extracts continuous MPFB2 torso/shoulder/arm/leg topology (ZERO robotic elbow/knee seams!),
     inflates generously (+14..32mm), applies heavy Laplacian smoothing to turn anatomy into clean
     draped medieval wool/linen, cuts true open coat fronts / V-necks / flared skirts, and layers
     sculpted folded lapels, turned-down collars, rolled linen cuffs & cuffed leather boots.
  2. Bulletproof Centered Glossy Stylized Eyes & Warm Golden-Peach/Tan Painted Faces:
     Eyes aimed straight forward in rest pose (head bone handles gaze), large rich warm irises
     with upper-lid shadow & crisp catchlights, gentle warm cheek/nose blush (never sunburned red).
  3. Lush Full-Forehead Layered Hair (Boy) & Smooth Organic Sculpted Clay Beard (Willem):
     Zero receding forehead on Boy; zero spiky comb-fins on Willem (unified smooth sculpted jaw
     beard + full curved mustache + snug creased Flemish flat cap).
  4. Smooth Parametric Belts, Diagonal Baldric & Hip Pouch (zero noisy BVH zigzagging!).
  5. Verified Right-Hand-Rule Conversational Poses (-X = head UP / arm FORWARD; +X = head DOWN).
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

from pbr_textures import write_png_rgb, _tileable_fbm
from bl_ext.user_default.mpfb.services.humanservice import HumanService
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
# 1. MPFB2 Landmark & Stylized Proportion Helpers
# ---------------------------------------------------------------------------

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


def _stylize_head_and_proportions(
    body_obj: bpy.types.Object,
    rig_obj: bpy.types.Object,
    eye_l: Vector,
    eye_r: Vector,
    is_boy: bool,
) -> tuple[Vector, Vector]:
    """Scale head smoothly into stylized proportions (~1:5.4 Boy, ~1:6.2 Willem) and open eyes slightly."""
    neck_pos = _bone_world_pos(rig_obj, "neck_01", tail=False)
    head_scale = 1.16 if is_boy else 1.09
    eye_l_new = neck_pos + (eye_l - neck_pos) * head_scale
    eye_r_new = neck_pos + (eye_r - neck_pos) * head_scale

    for v in body_obj.data.vertices:
        co = v.co.copy()
        tz = max(0.0, min(1.0, (co.z - (neck_pos.z - 0.015)) / 0.10))
        tz = tz * tz * (3.0 - 2.0 * tz)
        if tz > 0.001:
            sc = 1.0 + (head_scale - 1.0) * tz
            co = neck_pos + (co - neck_pos) * sc

            # Gentle stylized eye-socket widening so large glossy irises read clearly!
            for ec in (eye_l_new, eye_r_new):
                d = co - ec
                dist = d.length
                if 0.003 < dist < 0.036:
                    fall = math.exp(-((dist / 0.022) ** 2))
                    co.z += (d.z * 0.24) * fall
                    co.x += (d.x * 0.12) * fall

            if not is_boy:
                # Charismatic slightly broader stylized nose & brow for Willem
                nose_c = Vector((0.0, eye_l_new.y - 0.018, eye_l_new.z - 0.024))
                dn = (co - nose_c).length
                if dn < 0.030:
                    fn = math.exp(-((dn / 0.019) ** 2))
                    co.x *= (1.0 + 0.14 * fn)
                    co.y -= 0.004 * fn
        v.co = co

    body_obj.data.update()
    return eye_l_new, eye_r_new


# ---------------------------------------------------------------------------
# 2. Painterly Stylized Face Skin, Glossy Eyes & Cloth Textures
# ---------------------------------------------------------------------------

def _paint_stylized_eye_texture(filepath: str, iris_inner: tuple[int, int, int], iris_outer: tuple[int, int, int]) -> str:
    """512x512 appealing stylized eye (row 0 = top -> mapped properly in UV!)."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32) / float(sz)
    # xx: 0..1 left->right; yy: 0..1 top->bottom
    du = (xx - 0.5) * 2.0
    dv = (yy - 0.5) * 2.0  # negative = TOP of eye, positive = BOTTOM of eye
    r = np.sqrt(du * du + dv * dv)
    ang = np.arctan2(dv, du)

    sclera = np.array([236, 230, 222], dtype=np.float32)
    inner = np.array(iris_inner, dtype=np.float32)
    outer = np.array(iris_outer, dtype=np.float32)
    pupil = np.array([16, 12, 10], dtype=np.float32)

    img = np.broadcast_to(sclera, (sz, sz, 3)).copy()
    # Soft warm-grey upper eyelid shadow & outer sclera falloff
    top_sh = np.clip((-dv - 0.12) * 0.65, 0.0, 0.34)
    edge_sh = np.clip((r - 0.55) * 0.45, 0.0, 0.22)
    img *= (1.0 - top_sh[..., None]) * (1.0 - edge_sh[..., None])

    iris_r = 0.50
    pupil_r = 0.22
    fibers = 0.5 + 0.5 * np.sin(ang * 28.0 + np.sin(ang * 9.0) * 1.2)
    it = np.clip((r - pupil_r) / (iris_r - pupil_r), 0.0, 1.0)
    iris_col = inner * (1.0 - it[..., None]) + outer * it[..., None]
    iris_col *= (0.88 + 0.22 * fibers[..., None])
    # Warm lower-iris amber bounce + upper-lid shadow
    lower_glow = np.clip((dv - 0.04) * 1.4, 0.0, 1.0) * np.clip(1.0 - np.abs(r - 0.34) / 0.16, 0.0, 1.0)
    iris_col += np.array([56, 38, 16], dtype=np.float32)[None, None, :] * lower_glow[..., None]
    iris_col *= (1.0 - np.clip((-dv + 0.05) * 0.72, 0.0, 0.44)[..., None])
    limbal = np.exp(-((r - (iris_r - 0.025)) / 0.036) ** 2) * 0.62
    iris_col *= (1.0 - limbal[..., None])

    img[r < iris_r] = iris_col[r < iris_r]
    img[r < pupil_r] = pupil

    # Crisp stylized catchlights (upper-left!)
    c1 = np.exp(-(((du + 0.17) ** 2 + (dv + 0.17) ** 2) / (0.075 ** 2)))
    c2 = np.exp(-(((du - 0.15) ** 2 + (dv - 0.14) ** 2) / (0.038 ** 2))) * 0.55
    catch = np.clip(c1 + c2, 0.0, 1.0)[..., None]
    img = img * (1.0 - catch) + np.array([255, 252, 245], dtype=np.float32) * catch

    write_png_rgb(filepath, np.clip(img, 0, 255).astype(np.uint8))
    return filepath


def _paint_stylized_skin_texture(
    body_obj: bpy.types.Object,
    eye_l: Vector,
    eye_r: Vector,
    filepath: str,
    is_boy: bool,
) -> str:
    """1024x1024 warm golden-peach/tan painterly skin texture mapped cleanly to MPFB2 UVs."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    sz = 1024
    # Warm golden-peach / sunlit ivory-tan (accounts for golden-hour sun tint so faces never turn sunburned red!)
    base_rgb = np.array([242, 210, 184] if is_boy else [224, 184, 156], dtype=np.float32)
    blush_rgb = np.array([232, 160, 138] if is_boy else [206, 144, 122], dtype=np.float32)
    lip_rgb = np.array([204, 134, 118] if is_boy else [176, 118, 104], dtype=np.float32)
    lash_rgb = np.array([48, 30, 20] if is_boy else [36, 24, 18], dtype=np.float32)
    ao_rgb = np.array([182, 134, 108] if is_boy else [156, 112, 88], dtype=np.float32)

    n1 = _tileable_fbm(sz, 101 if is_boy else 202, [(6, 0.6), (18, 0.4)])
    img = np.broadcast_to(base_rgb, (sz, sz, 3)).copy()
    img += (n1[..., None] - 0.5) * np.array([10.0, 8.0, 7.0], dtype=np.float32)

    mesh = body_obj.data
    uv_layer = mesh.uv_layers.active
    if uv_layer is not None:
        eye_mid = (eye_l + eye_r) * 0.5
        eye_sep = (eye_r - eye_l).length
        nose_pt = Vector((0.0, eye_mid.y - 0.020, eye_mid.z - eye_sep * 0.44))
        mouth_pt = Vector((0.0, eye_mid.y - 0.012, eye_mid.z - eye_sep * 0.86))
        cheek_l = Vector((eye_l.x * 1.15, eye_l.y + 0.002, eye_l.z - eye_sep * 0.48))
        cheek_r = Vector((eye_r.x * 1.15, eye_r.y + 0.002, eye_r.z - eye_sep * 0.48))
        chin_under = Vector((0.0, eye_mid.y + 0.025, eye_mid.z - eye_sep * 1.55))

        gsz = 256
        blush_g = np.zeros((gsz, gsz), dtype=np.float32)
        lip_g = np.zeros((gsz, gsz), dtype=np.float32)
        lash_g = np.zeros((gsz, gsz), dtype=np.float32)
        ao_g = np.zeros((gsz, gsz), dtype=np.float32)

        for poly in mesh.polygons:
            for li in poly.loop_indices:
                loop = mesh.loops[li]
                vco = mesh.vertices[loop.vertex_index].co
                if vco.z < eye_mid.z - 0.24:
                    continue
                uv = uv_layer.data[li].uv
                ux = int(np.clip(uv.x * (gsz - 1), 0, gsz - 1))
                uy = int(np.clip((1.0 - uv.y) * (gsz - 1), 0, gsz - 1))

                bl = max(
                    math.exp(-(((vco - cheek_l).length / (eye_sep * 0.45)) ** 2)) * 0.34,
                    math.exp(-(((vco - cheek_r).length / (eye_sep * 0.45)) ** 2)) * 0.34,
                    math.exp(-(((vco - nose_pt).length / (eye_sep * 0.26)) ** 2)) * 0.28,
                )
                d_m = Vector(((vco.x - mouth_pt.x) * 0.65, vco.y - mouth_pt.y, (vco.z - mouth_pt.z) * 1.55)).length
                lp = math.exp(-((d_m / (eye_sep * 0.22)) ** 2)) * 0.46

                ls = 0.0
                for ec in (eye_l, eye_r):
                    de = (vco - ec).length
                    if de < eye_sep * 0.34 and vco.y < ec.y + 0.015:
                        if vco.z >= ec.z - 0.002 and vco.z <= ec.z + eye_sep * 0.22:
                            ls = max(ls, math.exp(-(((de - eye_sep * 0.19) / (eye_sep * 0.08)) ** 2)) * 0.72)

                ao = math.exp(-(((vco - chin_under).length / (eye_sep * 0.78)) ** 2)) * 0.38
                for oy in (-1, 0, 1):
                    for ox in (-1, 0, 1):
                        nx = min(max(ux + ox, 0), gsz - 1)
                        ny = min(max(uy + oy, 0), gsz - 1)
                        blush_g[ny, nx] = max(blush_g[ny, nx], bl)
                        lip_g[ny, nx] = max(lip_g[ny, nx], lp)
                        lash_g[ny, nx] = max(lash_g[ny, nx], ls)
                        ao_g[ny, nx] = max(ao_g[ny, nx], ao)

        def _blur(arr: np.ndarray, iters: int = 3) -> np.ndarray:
            a = arr.copy()
            for _ in range(iters):
                a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) * 0.2
            return a

        def _up4(a: np.ndarray) -> np.ndarray:
            return _blur(np.repeat(np.repeat(a, 4, axis=0), 4, axis=1), 2)

        bm = np.clip(_up4(_blur(blush_g, 5)), 0.0, 0.32)[..., None]
        lm = np.clip(_up4(_blur(lip_g, 3)), 0.0, 0.44)[..., None]
        em = np.clip(_up4(_blur(lash_g, 2)), 0.0, 0.68)[..., None]
        am = np.clip(_up4(_blur(ao_g, 6)), 0.0, 0.36)[..., None]

        img = img * (1.0 - bm) + blush_rgb * bm
        img = img * (1.0 - lm) + lip_rgb * lm
        img = img * (1.0 - am) + ao_rgb * am
        img = img * (1.0 - em) + lash_rgb * em

    write_png_rgb(filepath, np.clip(img, 0, 255).astype(np.uint8))
    return filepath


def _generate_painterly_cloth_tex(filepath: str, base_srgb: tuple[float, float, float], seed: int, contrast: float = 0.12) -> str:
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    sz = 512
    n_macro = _tileable_fbm(sz, seed, [(4, 0.55), (10, 0.30), (24, 0.15)])
    n_weave = _tileable_fbm(sz, seed + 17, [(32, 0.5), (64, 0.5)], stretch_x=1.6, stretch_y=0.7)
    base = np.array(base_srgb, dtype=np.float32)[None, None, :]
    val = 1.0 + (n_macro - 0.5) * contrast * 2.0 + (n_weave - 0.5) * (contrast * 0.45)
    rgb = np.clip(base * val[..., None] * 255.0, 0, 255).astype(np.uint8)
    write_png_rgb(filepath, rgb)
    return filepath


def _make_simple_mat(
    name: str,
    albedo_path: str | None = None,
    base_srgb: tuple[float, float, float] = (0.7, 0.7, 0.7),
    rough: float = 0.84,
    metal: float = 0.0,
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
    if albedo_path and os.path.exists(albedo_path):
        img = bpy.data.images.load(albedo_path, check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = _srgb(*base_srgb)
    return mat


# ---------------------------------------------------------------------------
# 3. Continuous Tailored Garment Extraction + Sculpted Drapery (Zero Seams!)
# ---------------------------------------------------------------------------

def _box_uv(obj: bpy.types.Object, scale: float = 2.0) -> None:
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
    smooth_iters: int = 8,
    thickness: float = 0.009,
    fold_amp: float = 0.0035,
    decimate_ratio: float = 0.55,
) -> bpy.types.Object:
    """Extract continuous MPFB2 topology, tailor & inflate into generous draped medieval clothing!
    Preserves 100% clean MPFB2 shoulder/armpit/elbow/hip/knee skinning with ZERO joint gaps!"""
    g = body_obj.copy()
    g.data = body_obj.data.copy()
    g.name = name
    bpy.context.collection.objects.link(g)

    # Remove existing modifiers before editing geometry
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
    # Remove isolated vertices/edges
    iso = [v for v in bm.verts if not v.link_faces]
    if iso:
        bmesh.ops.delete(bm, geom=iso, context="VERTS")

    # 1. Smooth interior vertices strongly so anatomical bumps become draped cloth,
    #    AND run 1D boundary-curve fairing (averages ONLY along boundary neighbors!) so cut V-necks,
    #    armholes & coat fronts become RAZOR-SMOOTH tailored curves with ZERO sawtooth teeth and ZERO shrink!
    interior = [v for v in bm.verts if not v.is_boundary]
    boundary = [v for v in bm.verts if v.is_boundary]
    for _ in range(smooth_iters):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        # 1D curve fairing along boundary loops only
        new_bpos: dict[int, Vector] = {}
        for bv in boundary:
            bnbs = [e.other_vert(bv) for e in bv.link_edges if e.is_boundary]
            if len(bnbs) == 2:
                new_bpos[bv.index] = bv.co * 0.50 + bnbs[0].co * 0.25 + bnbs[1].co * 0.25
        for bv in boundary:
            if bv.index in new_bpos:
                bv.co = new_bpos[bv.index]

    bm.normal_update()
    # 2. Apply tailored offset/flare + gentle organic cloth drapery creases!
    for v in bm.verts:
        off, extra_vec = offset_fn(v.co, v.normal)
        crease = fold_amp * math.sin(v.co.z * 34.0 + math.atan2(v.co.y, v.co.x) * 3.0)
        v.co = v.co + v.normal * (off + crease) + extra_vec

    # 3. Gentle post-smooth + final 1D boundary fairing for silky crisp tailored hems!
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.35, use_axis_x=True, use_axis_y=True, use_axis_z=True)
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

    # Strip non-bone helper vertex groups
    bone_names = {b.name for b in rig_obj.data.bones}
    for vg in list(g.vertex_groups):
        if vg.name not in bone_names:
            g.vertex_groups.remove(vg)

    # Apply clean decimation + cloth Solidify thickness (gives crisp real collar/hem/lapel rims!)
    bpy.context.view_layer.objects.active = g
    g.select_set(True)
    if decimate_ratio < 0.96 and len(g.data.polygons) > 600:
        dec = g.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = decimate_ratio
        bpy.ops.object.modifier_apply(modifier=dec.name)
    if thickness > 0.001:
        sol = g.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = thickness
        sol.offset = 0.2
        bpy.ops.object.modifier_apply(modifier=sol.name)
    g.select_set(False)

    _box_uv(g, 2.4)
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
) -> None:
    ring_verts = [[bm.verts.new(p) for p in ring] for ring in rings_pts]
    n_rings = len(ring_verts)
    n_seg = len(ring_verts[0])
    for ri in range(n_rings - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        max_j = n_seg if closed_u else (n_seg - 1)
        for j in range(max_j):
            jn = (j + 1) % n_seg
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass
    if cap_start and closed_u:
        try:
            bm.faces.new(list(reversed(ring_verts[0]))).material_index = mat_idx
        except ValueError:
            pass
    if cap_end and closed_u:
        try:
            bm.faces.new(ring_verts[-1]).material_index = mat_idx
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


def _transfer_rig_weights(garment_obj: bpy.types.Object, body_obj: bpy.types.Object, rig_obj: bpy.types.Object) -> None:
    _box_uv(garment_obj, 2.2)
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


def _measure_mesh_slice(obj: bpy.types.Object, z_target: float, z_tol: float = 0.03, x_lim: float = 0.28) -> tuple[Vector, float, float]:
    pts = [v.co for v in obj.data.vertices if abs(v.co.z - z_target) < z_tol and abs(v.co.x) <= x_lim]
    if len(pts) < 6:
        return Vector((0.0, 0.0, z_target)), 0.14, 0.10
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    return Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, z_target)), max((max(xs) - min(xs)) * 0.5, 0.05), max((max(ys) - min(ys)) * 0.5, 0.05)


def _create_smooth_parametric_belt(
    name: str,
    center: Vector,
    rx: float,
    ry: float,
    width: float,
    thickness: float,
    mat: bpy.types.Material,
    segs: int = 32,
) -> bpy.types.Object:
    """Clean, smooth leather waist belt wrapping evenly around the torso (ZERO zigzagging!)."""
    bm = bmesh.new()
    rings = []
    hw = width * 0.5
    for i in range(segs):
        th = (i / float(segs)) * math.tau
        ca, sa = math.cos(th), math.sin(th)
        p_in = Vector((center.x + ca * rx, center.y + sa * ry, center.z))
        p_out = Vector((center.x + ca * (rx + thickness), center.y + sa * (ry + thickness), center.z))
        rings.append([
            p_in + Vector((0, 0, -hw)),
            p_out + Vector((0, 0, -hw * 0.90)),
            p_out + Vector((0, 0, hw * 0.90)),
            p_in + Vector((0, 0, hw)),
        ])
    rv = [[bm.verts.new(pt) for pt in rg] for rg in rings]
    for i in range(segs):
        r0, r1 = rv[i], rv[(i + 1) % segs]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn])).material_index = 0
    return _make_obj_from_bm(name, bm, [mat])


def _create_smooth_baldric(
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
    """Clean smooth diagonal leather shoulder baldric wrapping cleanly over Boy's coat!"""
    bm = bmesh.new()
    pts = []
    nrms = []
    for i in range(segs):
        th = (i / float(segs)) * math.tau
        # Diagonal loop from right shoulder (-X, high Z) across chest (-Y) to left hip (+X, low Z)
        px = c_mid.x - math.cos(th) * (rx_chest * 0.86)
        py = c_mid.y + math.sin(th) * (ry_chest + 0.012)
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
            p_out - binrm * (hw * 0.90),
            p_out + binrm * (hw * 0.90),
            p + binrm * hw,
        ])
    rv = [[bm.verts.new(pt) for pt in rg] for rg in rings]
    for i in range(segs):
        r0, r1 = rv[i], rv[(i + 1) % segs]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn])).material_index = 0
    return _make_obj_from_bm(name, bm, [mat])


# ---------------------------------------------------------------------------
# 4. Crisp Centered Eyeballs, Lush Hair, Smooth Sculpted Beard, Cap & Boots
# ---------------------------------------------------------------------------

def _create_eyeballs(eye_l: Vector, eye_r: Vector, radius: float, mat: bpy.types.Material) -> bpy.types.Object:
    """Crisp front-UV-mapped glossy eyeballs guaranteed centered forward (-Y) with correct V orientation!"""
    bm = bmesh.new()
    centers = [eye_l + Vector((0, -0.002, 0)), eye_r + Vector((0, -0.002, 0))]
    for ec in centers:
        ret = bmesh.ops.create_uvsphere(bm, u_segments=22, v_segments=16, radius=radius)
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
            # Front of face is -Y; X -> u, +Z (UP) -> v = 1.0 (larger appealing stylized iris fill!)
            if vco.y < 0.003:
                u = 0.5 + (vco.x / (radius * 1.28)) * 0.5
                v = 0.5 + (vco.z / (radius * 1.28)) * 0.5
            else:
                u, v = 0.05, 0.05  # sclera on back half
            uv_layer.data[li].uv = (max(0.01, min(0.99, u)), max(0.01, min(0.99, v)))

    obj = bpy.data.objects.new("Eyes_Mesh", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def _add_tapered_lock(bm: bmesh.types.BMesh, pts: list[Vector], widths: list[float], thick_ratio: float = 0.54, mat_idx: int = 0) -> None:
    n = len(pts)
    rings: list[list[Vector]] = []
    for i in range(n):
        p = pts[i]
        tan = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        out = (p - Vector((0.0, p.y * 0.25, pts[0].z - 0.04)))
        out = out.normalized() if out.length > 1e-4 else Vector((0, -1, 0))
        side = tan.cross(out)
        side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
        out = side.cross(tan).normalized()
        w = widths[i]
        t = w * thick_ratio
        rings.append([
            p + side * w,
            p + side * (w * 0.45) + out * t,
            p - side * (w * 0.45) + out * t,
            p - side * w,
            p - side * (w * 0.45) - out * (t * 0.65),
            p + side * (w * 0.45) - out * (t * 0.65),
        ])
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_idx)


def _build_boy_stylized_hair(eye_l: Vector, eye_r: Vector, head_top_z: float, mat: bpy.types.Material) -> bpy.types.Object:
    """Fluffy, layered, side-parted tousled auburn-chestnut hair matching the reference (ZERO bowl cut!)."""
    bm = bmesh.new()
    eye_mid = (eye_l + eye_r) * 0.5
    crown_c = Vector((0.0, eye_mid.y + 0.068, head_top_z - 0.064))

    # 1. Soft voluminous inner hair skull cap (lifted slightly on crown for lively youthful volume!)
    segs = 24
    dome_rings = []
    for ri in range(8):
        t = ri / 7.0
        phi = t * math.pi * 0.64
        rz = math.cos(phi)
        rr = math.sin(phi)
        ring = []
        for si in range(segs):
            th = (si / float(segs)) * math.tau
            ca, sa = math.cos(th), math.sin(th)
            # Natural hairline: higher slightly on forehead right-part, dipping lower at temples & nape
            front_lift = 0.026 * max(0.0, -sa) * rr
            back_drop = -0.046 * max(0.0, sa) * rr
            rx = 0.098 * rr
            ry = 0.112 * rr * (1.0 + 0.14 * max(0.0, sa))
            pz = crown_c.z + 0.098 * rz + front_lift + back_drop
            ring.append(Vector((crown_c.x + ca * rx, crown_c.y + sa * ry, pz)))
        dome_rings.append(ring)
    _add_loft_ring_mesh(bm, dome_rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=0)

    # 2. Airy side-parted sweeping feathered bangs (lifted slightly so Boy's brows & bright eyes shine!)
    bang_specs = [
        # (start_x, sweep_dx, drop_len, width, lift_out)
        (-0.052, -0.022, 0.054, 0.018, 0.016),
        (-0.030,  0.044, 0.046, 0.021, 0.024),
        (-0.010,  0.052, 0.052, 0.024, 0.026),
        ( 0.012,  0.046, 0.056, 0.023, 0.024),
        ( 0.032,  0.036, 0.062, 0.021, 0.020),
        ( 0.052,  0.024, 0.068, 0.019, 0.016),
        ( 0.068,  0.012, 0.074, 0.018, 0.014),
        (-0.068, -0.010, 0.070, 0.018, 0.014),
    ]
    for sx, sdx, dlen, bw, lout in bang_specs:
        pts = []
        wids = []
        for k in range(6):
            tk = k / 5.0
            px = sx + tk * sdx
            py = (crown_c.y - 0.016) * (1.0 - tk) + (eye_mid.y - 0.014 + abs(px) * 0.28) * tk - math.sin(tk * math.pi) * lout
            pz = (head_top_z + 0.004) - tk * dlen + math.sin(tk * math.pi) * 0.014
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.004, bw * math.sin(tk * math.pi * 0.72 + 0.28) * (1.0 - 0.65 * tk * tk)))
        _add_tapered_lock(bm, pts, wids, thick_ratio=0.52, mat_idx=0)

    # 3. 30 fluffy tousled layered crown, side & back locks with natural outward kick!
    rng = np.random.default_rng(91)
    for li in range(30):
        th = (li / 30.0) * math.tau
        ca, sa = math.cos(th), math.sin(th)
        if sa < -0.56:
            continue
        pts = []
        wids = []
        var_len = float(rng.uniform(-0.014, 0.022))
        kick = float(rng.uniform(0.014, 0.028))
        for k in range(6):
            tk = k / 5.0
            phi = 0.16 + tk * (1.42 + 0.34 * max(0.0, sa) + var_len)
            rx = 0.102 + 0.016 * math.sin(tk * math.pi)
            ry = 0.115 + 0.016 * math.sin(tk * math.pi)
            flare = kick * (tk * tk)
            px = crown_c.x + ca * (rx * math.sin(phi) + flare) + float(rng.uniform(-0.005, 0.005))
            py = crown_c.y + sa * (ry * math.sin(phi) + flare)
            pz = crown_c.z + 0.100 * math.cos(phi) - 0.036 * tk * max(0.0, sa)
            pts.append(Vector((px, py, pz)))
            wids.append(max(0.004, 0.025 * (1.0 - 0.72 * (tk ** 1.4))))
        _add_tapered_lock(bm, pts, wids, thick_ratio=0.54, mat_idx=0)

    obj = _make_obj_from_bm("Boy_StylizedHair", bm, [mat])
    sub = obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 1
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sub.name)
    obj.select_set(False)
    return obj


def _build_eyebrows(name: str, eye_l: Vector, eye_r: Vector, mat: bpy.types.Material, thick: float = 0.0075) -> bpy.types.Object:
    bm = bmesh.new()
    eye_sep = (eye_r - eye_l).length
    for side, ec in ((-1.0, eye_l), (1.0, eye_r)):
        pts = []
        wids = []
        for k in range(5):
            tk = k / 4.0
            u = (tk - 0.5) * 2.0
            px = ec.x + side * (u * eye_sep * 0.29)
            py = ec.y - 0.013 + abs(u) * 0.007
            pz = ec.z + eye_sep * (0.23 + 0.045 * math.cos(u * 1.4))
            pts.append(Vector((px, py, pz)))
            wids.append(thick * (1.0 - 0.35 * tk))
        _add_tapered_lock(bm, pts, wids, thick_ratio=0.55, mat_idx=0)
    return _make_obj_from_bm(name, bm, [mat])


def _build_willem_smooth_beard_and_cap(
    eye_l: Vector,
    eye_r: Vector,
    head_top_z: float,
    beard_mat: bpy.types.Material,
    cap_mat: bpy.types.Material,
) -> tuple[bpy.types.Object, bpy.types.Object]:
    """Smooth, full, sculpted organic clay dockworker beard (NO hedgehog spikes!) + snug creased flat cap."""
    eye_mid = (eye_l + eye_r) * 0.5
    eye_sep = (eye_r - eye_l).length
    mouth_c = Vector((0.0, eye_mid.y - 0.022, eye_mid.z - eye_sep * 0.84))

    # 1. Unified Smooth Sculpted Clay Beard Volume hugging cheeks, jaw & chin!
    bm_b = bmesh.new()
    segs = 20
    # Build closed thick horseshoe beard volume from cheek/sideburn line down to rounded full chin beard!
    beard_levels = [
        # (z_off_from_eye, rx_mult, y_front_off, y_back_off, wave_amp)
        (-0.34, 1.18, -0.012, 0.056, 0.0015),  # high sideburns / cheekbones
        (-0.62, 1.16, -0.022, 0.052, 0.0025),  # mid cheeks
        (-0.96, 1.08, -0.036, 0.046, 0.0035),  # jaw angle & full lower lip wrap
        (-1.32, 0.90, -0.040, 0.038, 0.0040),  # rounded full chin bulk!
        (-1.62, 0.62, -0.030, 0.028, 0.0030),  # tapered bottom chin beard
        (-1.78, 0.28, -0.010, 0.018, 0.0010),  # rounded soft bottom tip!
    ]
    rings = []
    for z_m, rx_m, yf_off, yb_off, wamp in beard_levels:
        z = eye_mid.z + eye_sep * z_m
        rx = eye_sep * rx_m
        yf = eye_mid.y + yf_off
        yb = eye_mid.y + yb_off
        ring = []
        for si in range(segs):
            # Sweep around front chin (-Y) & cheeks, closing smoothly under the jaw
            th = (si / float(segs)) * math.tau
            ca, sa = math.cos(th), math.sin(th)
            # Subtle sculpted organic hair-clump waves (NOT spiky fins!)
            wave = 1.0 + wamp * math.sin(th * 8.0) / max(rx, 0.02)
            px = ca * rx * wave
            py = (yf if sa < 0 else yb) * abs(sa) + (eye_mid.y + 0.018) * (1.0 - abs(sa))
            if sa < 0:
                py = eye_mid.y + 0.016 + sa * abs(yf - (eye_mid.y + 0.016)) * wave
            else:
                py = eye_mid.y + 0.016 + sa * abs(yb - (eye_mid.y + 0.016))
            # Dip gently at front-center chin
            pz = z - 0.014 * max(0.0, -sa) * max(0.0, (-z_m - 0.8))
            ring.append(Vector((px, py, pz)))
        rings.append(ring)
    _add_loft_ring_mesh(bm_b, rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=0)

    # Full soft sculpted sweeping mustache curving over upper lip into cheek beard!
    for side in (-1.0, 1.0):
        pts = []
        wids = []
        for k in range(6):
            tk = k / 5.0
            px = side * (0.002 + tk * eye_sep * 0.72)
            py = mouth_c.y - 0.016 + (tk * tk) * 0.024
            pz = mouth_c.z + eye_sep * 0.14 - (tk ** 1.3) * eye_sep * 0.34
            pts.append(Vector((px, py, pz)))
            wids.append(0.0165 * (1.0 - 0.42 * tk))
        _add_tapered_lock(bm_b, pts, wids, thick_ratio=0.68, mat_idx=0)

    # Snug full skull-hugging temple, ear-back & nape hair (zero pink skull sliver behind ears!)
    crown_c = Vector((0.0, eye_mid.y + 0.068, head_top_z - 0.060))
    h_rings = []
    for ri, (dz, r_m) in enumerate([(0.098, 0.96), (0.066, 1.02), (0.032, 1.03), (-0.004, 1.01), (-0.038, 0.95), (-0.068, 0.84)]):
        ring = []
        for si in range(22):
            th = math.radians(-16.0 + (si / 21.0) * 212.0)
            ring.append(Vector((crown_c.x + math.cos(th) * 0.097 * r_m, crown_c.y + math.sin(th) * 0.109 * r_m, eye_mid.z + dz)))
        h_rings.append(ring)
    _add_loft_ring_mesh(bm_b, h_rings, closed_u=False, mat_idx=0)

    beard_obj = _make_obj_from_bm("Willem_StylizedBeard", bm_b, [beard_mat])
    sub = beard_obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 2
    bpy.context.view_layer.objects.active = beard_obj
    beard_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sub.name)
    beard_obj.select_set(False)

    # 2. Snug Creased Flemish Wool Flat Cap seated cleanly ABOVE his brows so eyes shine clearly!
    bm_c = bmesh.new()
    cap_c = Vector((0.0, eye_mid.y + 0.068, head_top_z - 0.048))
    c_segs = 24
    cap_profiles = [
        (-0.010, 0.100, 0.114, -0.003),  # headband cleanly above eyebrows!
        (0.020, 0.114, 0.130, -0.010),
        (0.056, 0.130, 0.152, -0.022),   # classic overhanging folded flat-cap crown!
        (0.078, 0.118, 0.136, -0.018),
        (0.090, 0.068, 0.080, -0.012),
        (0.094, 0.012, 0.014, -0.008),
    ]
    cap_rings = []
    for dz, rx, ry, y_sh in cap_profiles:
        ring = []
        for si in range(c_segs):
            th = (si / float(c_segs)) * math.tau
            ca, sa = math.cos(th), math.sin(th)
            crease = 1.0 + 0.020 * math.sin(th * 4.0 + 0.5)
            tilt_z = -0.010 * (-sa)  # gentle natural rake leaving eyes 100% clearly visible!
            ring.append(Vector((cap_c.x + ca * rx * crease, cap_c.y + y_sh + sa * ry * crease, cap_c.z + dz + tilt_z)))
        cap_rings.append(ring)
    _add_loft_ring_mesh(bm_c, cap_rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=0)

    # Stitched curved front bill/visor jutting cleanly out above eyebrows!
    brim_rings = []
    for bi in range(4):
        tb = bi / 3.0
        ring = []
        for si in range(13):
            u = -math.pi * 0.88 + (si / 12.0) * (math.pi * 0.76)
            ca, sa = math.cos(u), math.sin(u)
            fw = max(0.0, -sa)
            px = cap_c.x + ca * (0.104 + tb * 0.012 * fw)
            py = cap_c.y + sa * (0.114 + tb * 0.064 * fw)
            pz = cap_c.z + 0.006 - (0.008 + tb * 0.016) * fw
            ring.append(Vector((px, py, pz)))
        brim_rings.append(ring)
    _add_loft_ring_mesh(bm_c, brim_rings, closed_u=False, mat_idx=0)

    cap_obj = _make_obj_from_bm("Willem_FlatCap", bm_c, [cap_mat])
    sol = cap_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.008
    sub2 = cap_obj.modifiers.new("Subsurf", "SUBSURF")
    sub2.levels = 1
    bpy.context.view_layer.objects.active = cap_obj
    cap_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol.name)
    bpy.ops.object.modifier_apply(modifier=sub2.name)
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
    top_z = ankle.z + (knee.z - ankle.z) * cuff_height_frac
    cx, cy = ankle.x, ankle.y
    segs = 16
    shaft_st = [
        (ankle.z - 0.015, 0.050, 0.058, 0.0),
        (ankle.z + 0.04, 0.048, 0.055, 0.002),
        (ankle.z + (top_z - ankle.z) * 0.55, 0.058, 0.062, 0.003),
        (top_z - 0.025, 0.065, 0.068, 0.002),
        (top_z, 0.068, 0.071, 0.0),
    ]
    rings = [[Vector((cx + math.cos(si / segs * math.tau) * rx, cy + dy + math.sin(si / segs * math.tau) * ry, z)) for si in range(segs)] for z, rx, ry, dy in shaft_st]
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_end=True, mat_idx=mat_leather)

    if wide_cuff:
        cuff_h = 0.070
        c_st = [(top_z + 0.008, 0.073, 0.076), (top_z - cuff_h * 0.35, 0.080, 0.083), (top_z - cuff_h, 0.074, 0.077)]
        crings = [[Vector((cx + math.cos(si / segs * math.tau) * rx, cy + math.sin(si / segs * math.tau) * ry, z)) for si in range(segs)] for z, rx, ry in c_st]
        _add_loft_ring_mesh(bm, crings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_leather)

    foot_len = max(abs(foot_ball.y - ankle.y) + 0.085, 0.19)
    toe_y = cy - foot_len
    heel_y = cy + 0.058
    sole_h = 0.022
    vamp_st = [
        (heel_y, 0.044, 0.056, sole_h + 0.036),
        (cy, 0.052, 0.064, sole_h + 0.046),
        (cy - foot_len * 0.45, 0.054, 0.044, sole_h + 0.034),
        (cy - foot_len * 0.78, 0.052, 0.032, sole_h + 0.023),
        (toe_y, 0.032, 0.016, sole_h + 0.016),
    ]
    vrings = []
    for y, rx, rz, cz in vamp_st:
        vrings.append([Vector((cx + math.cos(si / segs * math.tau) * rx, y, max(sole_h - 0.002, cz + math.sin(si / segs * math.tau) * rz))) for si in range(segs)])
    _add_loft_ring_mesh(bm, vrings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_leather)

    s_st = [(heel_y + 0.006, 0.047), (cy + 0.005, 0.050), (cy - foot_len * 0.45, 0.057), (cy - foot_len * 0.80, 0.056), (toe_y - 0.008, 0.034)]
    s_top = [Vector((cx - rx, y, sole_h + 0.003)) for y, rx in s_st] + [Vector((cx + rx, y, sole_h + 0.003)) for y, rx in reversed(s_st)]
    s_bot = [Vector((cx - rx * 1.03, y, 0.0)) for y, rx in s_st] + [Vector((cx + rx * 1.03, y, 0.0)) for y, rx in reversed(s_st)]
    _add_loft_ring_mesh(bm, [s_bot, s_top], closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_sole)


def _add_sleeve_cuff_ring(bm: bmesh.types.BMesh, p_start: Vector, p_end: Vector, r_in: float, r_out: float, mat_idx: int = 0) -> None:
    axis = (p_end - p_start)
    tdir = axis.normalized()
    ref = Vector((0, -1, 0)) if abs(tdir.y) < 0.85 else Vector((1, 0, 0))
    u = tdir.cross(ref).normalized()
    v = tdir.cross(u).normalized()
    segs = 18
    st = [(0.0, r_in), (0.30, r_out), (0.72, r_out * 1.02), (1.0, r_in * 1.02)]
    rings = []
    for f, r in st:
        c = p_start.lerp(p_end, f)
        rings.append([c + u * (math.cos(si / segs * math.tau) * r) + v * (math.sin(si / segs * math.tau) * r) for si in range(segs)])
    _add_loft_ring_mesh(bm, rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=mat_idx)


# ---------------------------------------------------------------------------
# 5. Baked Stylized Vertex AO + Edge Curvature + Vertical Gradient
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


def _bake_stylized_vertex_ao_and_curvature(
    objs: list[bpy.types.Object],
    min_z: float,
    max_z: float,
    samples: int = 24,
    ao_dist: float = 0.40,
) -> None:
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

    for obj in objs:
        if obj.type != "MESH" or "Eye" in obj.name:
            continue
        mesh = obj.data
        mw = obj.matrix_world
        nm = mw.to_3x3().inverted_safe().transposed()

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

            occ = 0.0
            origin = wp + wn * 0.004
            for h in hemi:
                d = (t1 * h.x + t2 * h.y + wn * h.z).normalized()
                hit, _, _, dist = bvh.ray_cast(origin, d, ao_dist)
                if hit is not None:
                    occ += (1.0 - dist / ao_dist)
            ao = 1.0 - (occ / float(samples)) * 0.68
            if wn.z < -0.25:
                ao *= 0.88
            ao = max(0.46, min(1.0, ao))

            zh = max(0.0, min(1.0, (wp.z - min_z) / height_span))
            grad = 0.85 + 0.19 * zh
            edge_hi = max(-0.05, min(0.10, curv[vi] * 12.0))
            r = max(0.0, min(1.0, (ao + edge_hi) * grad))
            g = max(0.0, min(1.0, (ao * 0.97 + edge_hi * 0.95) * grad))
            b = max(0.0, min(1.0, (ao * 0.99 + edge_hi * 0.86) * grad))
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
        "age": 0.25,
        "muscle": 0.36,
        "weight": 0.42,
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

    dz_ground = 0.022 - min(v.co.z for v in body.data.vertices)
    rig.location.z += dz_ground
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    rig.select_set(False)

    eye_l = Vector((eye_l.x * sc, eye_l.y * sc, eye_l.z * sc + dz_ground))
    eye_r = Vector((eye_r.x * sc, eye_r.y * sc, eye_r.z * sc + dz_ground))
    eye_l, eye_r = _stylize_head_and_proportions(body, rig, eye_l, eye_r, is_boy=True)
    head_top_z = max(v.co.z for v in body.data.vertices)

    # Materials (high-roughness velvety wool/linen, crisp leather & brass!)
    skin_tex = _paint_stylized_skin_texture(body, eye_l, eye_r, os.path.join(TEX_DIR, "boy_skin.png"), is_boy=True)
    eye_tex = _paint_stylized_eye_texture(os.path.join(TEX_DIR, "boy_eye.png"), (156, 108, 60), (68, 44, 24))
    coat_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_coat_green.png"), (0.14, 0.38, 0.21), 301, 0.12)
    lapel_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_coat_dark.png"), (0.09, 0.28, 0.15), 302, 0.10)
    vest_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_vest_brown.png"), (0.44, 0.25, 0.15), 303, 0.13)
    cravat_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_cravat.png"), (0.89, 0.83, 0.69), 304, 0.09)
    trouser_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_trousers.png"), (0.21, 0.22, 0.25), 305, 0.11)
    leather_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_leather.png"), (0.45, 0.26, 0.14), 306, 0.14)
    boot_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_boot.png"), (0.33, 0.22, 0.16), 307, 0.13)
    hair_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "boy_hair.png"), (0.56, 0.30, 0.15), 308, 0.18)

    m_skin = _make_simple_mat("Mat_Boy_Skin", skin_tex, rough=0.66)
    m_eye = _make_simple_mat("Mat_Boy_Eye", eye_tex, rough=0.08)
    m_hair = _make_simple_mat("Mat_Boy_Hair", hair_tex, rough=0.72)
    m_coat = _make_simple_mat("Mat_Boy_EmeraldCoat", coat_tex, rough=0.88)
    m_lapel = _make_simple_mat("Mat_Boy_CoatLapel", lapel_tex, rough=0.86)
    m_vest = _make_simple_mat("Mat_Boy_Waistcoat", vest_tex, rough=0.88)
    m_cravat = _make_simple_mat("Mat_Boy_Cravat", cravat_tex, rough=0.90)
    m_trouser = _make_simple_mat("Mat_Boy_Trousers", trouser_tex, rough=0.90)
    m_leather = _make_simple_mat("Mat_Boy_Leather", leather_tex, rough=0.56)
    m_boot = _make_simple_mat("Mat_Boy_Boot", boot_tex, rough=0.60)
    m_sole = _make_simple_mat("Mat_Boy_Sole", None, base_srgb=(0.14, 0.11, 0.10), rough=0.86)
    m_brass = _make_simple_mat("Mat_Boy_Brass", None, base_srgb=(0.86, 0.66, 0.24), rough=0.28, metal=0.86)

    body.data.materials.clear()
    body.data.materials.append(m_skin)

    # Eyes, Lush Hair & Eyebrows (CRITICAL: preserve_uv=True on eyes so iris texture stays centered!)
    eyes_obj = _create_eyeballs(eye_l, eye_r, eye_r_rad * sc * 1.18, m_eye)
    _bind_rigid_to_bone(eyes_obj, rig, "head", preserve_uv=True)
    hair_obj = _build_boy_stylized_hair(eye_l, eye_r, head_top_z, m_hair)
    _bind_rigid_to_bone(hair_obj, rig, "head")
    brows_obj = _build_eyebrows("Boy_Eyebrows", eye_l, eye_r, m_hair, thick=0.0068)
    _bind_rigid_to_bone(brows_obj, rig, "head")

    # Landmarks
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

    coat_hem_z = p_pelvis.z - (p_pelvis.z - p_kn_l.z) * 0.58

    # 1. Inner Brown Waistcoat (continuous torso under open emerald coat front!)
    torso_bones = {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"}
    vest_obj = _extract_tailored_garment(
        body, rig, "Boy_Waistcoat", m_vest,
        keep_fn=lambda vi, co: dom.get(vi, "") in torso_bones and p_pelvis.z - 0.06 <= co.z <= p_neck.z - 0.015,
        offset_fn=lambda co, n: (0.010, Vector((0, 0, 0))),
        smooth_iters=6, thickness=0.005, fold_amp=0.001, decimate_ratio=0.55,
    )

    # 2. Continuous Tailored Open-Front Emerald Frock Coat (shoulders + full sleeves + flared skirt!)
    arm_bones = {"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"}
    coat_bones = torso_bones | arm_bones | {"thigh_l", "thigh_r"}

    def _keep_boy_coat(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in coat_bones:
            return False
        if co.z > p_neck.z - 0.010 or co.z < coat_hem_z:
            return False
        # Clean OPEN front V-neck & center front split revealing waistcoat & cravat!
        if b not in arm_bones and co.y < 0.0:
            # Narrow V at chest, wider split down skirt!
            if co.z > p_sp2.z:
                gap_w = 0.036 + 0.042 * max(0.0, (co.z - p_sp2.z) / max(p_neck.z - p_sp2.z, 0.05))
            elif co.z >= p_sp1.z:
                gap_w = 0.032
            else:
                gap_w = 0.034 + 0.050 * max(0.0, (p_sp1.z - co.z) / max(p_sp1.z - coat_hem_z, 0.05))
            if abs(co.x) < gap_w:
                return False
        # Stop cleanly at wrists
        if b in ("lowerarm_l", "lowerarm_r"):
            if (co - p_wr_l).length < 0.035 or (co - p_wr_r).length < 0.035:
                return False
        return True

    def _offset_boy_coat(co: Vector, n: Vector) -> tuple[float, Vector]:
        # Generous tailored coat volume + graceful A-line lower skirt flare!
        base_off = 0.019
        extra = Vector((0, 0, 0))
        if co.z < p_sp1.z:
            t = max(0.0, min(1.0, (p_sp1.z - co.z) / max(p_sp1.z - coat_hem_z, 0.05)))
            radial = Vector((co.x, co.y, 0.0))
            if radial.length > 0.01:
                extra = radial.normalized() * (0.046 * t)
            base_off += 0.012 * t
        return base_off, extra

    coat_obj = _extract_tailored_garment(
        body, rig, "Boy_EmeraldCoat", m_coat,
        keep_fn=_keep_boy_coat,
        offset_fn=_offset_boy_coat,
        smooth_iters=10, thickness=0.009, fold_amp=0.0032, decimate_ratio=0.58,
    )

    # 3. Sculpted Folded Collar, Lapels, Wrist Cuffs & Knotted Cream Cravat!
    bm_acc = bmesh.new()
    # Turned-down collar around neck
    c_nk, rx_nk, ry_nk = _measure_mesh_slice(coat_obj, p_neck.z - 0.03, z_tol=0.03, x_lim=0.18)
    col_rings = []
    for dz, sm in [(-0.015, 0.85), (0.032, 0.90), (0.025, 1.08), (-0.015, 1.15)]:
        ring = []
        a0, a1 = -math.pi * 0.5 + 0.44, math.pi * 1.5 - 0.44
        for si in range(16):
            th = a0 + (si / 15.0) * (a1 - a0)
            ring.append(Vector((c_nk.x + math.cos(th) * max(rx_nk, 0.075) * sm, c_nk.y + math.sin(th) * max(ry_nk, 0.070) * sm, p_neck.z - 0.010 + dz)))
        col_rings.append(ring)
    _add_loft_ring_mesh(bm_acc, col_rings, closed_u=False, mat_idx=0)
    # Crisp tailored emerald lapels framing Boy's open chest front!
    for side in (-1.0, 1.0):
        lap_rings = []
        for li in range(5):
            tl = li / 4.0
            z = (p_neck.z - 0.025) * (1.0 - tl) + (p_sp1.z + 0.04) * tl
            cl, _, ryl = _measure_mesh_slice(coat_obj, z, z_tol=0.03, x_lim=0.18)
            in_x = side * (0.036 + 0.022 * (1.0 - tl))
            out_x = side * (0.088 - 0.034 * tl)
            fy = cl.y - ryl - 0.004
            lap_rings.append([Vector((in_x, fy - 0.004, z)), Vector((out_x, fy + 0.004, z))])
        _add_loft_ring_mesh(bm_acc, lap_rings, closed_u=False, mat_idx=0)

    # Folded wrist cuffs cleanly around both wrists!
    _add_sleeve_cuff_ring(bm_acc, p_el_l.lerp(p_wr_l, 0.72), p_el_l.lerp(p_wr_l, 0.95), 0.044, 0.056, mat_idx=0)
    _add_sleeve_cuff_ring(bm_acc, p_el_r.lerp(p_wr_r, 0.72), p_el_r.lerp(p_wr_r, 0.95), 0.044, 0.056, mat_idx=0)
    # Sleek pleated cream cravat tucked cleanly flat inside his emerald collar!
    c_cr, rx_cr, ry_cr = _measure_mesh_slice(body, p_neck.z + 0.006, z_tol=0.025, x_lim=0.10)
    cr_rings = [
        [Vector((c_cr.x + math.cos(si / 14 * math.tau) * max(rx_cr, 0.042) * s, c_cr.y + math.sin(si / 14 * math.tau) * max(ry_cr, 0.042) * s, p_neck.z + dz)) for si in range(14)]
        for dz, s in [(-0.024, 1.08), (0.002, 1.06), (0.026, 1.02)]
    ]
    _add_loft_ring_mesh(bm_acc, cr_rings, closed_u=True, cap_start=True, cap_end=True, mat_idx=1)
    ret1 = bmesh.ops.create_icosphere(bm_acc, subdivisions=2, radius=0.015, matrix=Matrix.Translation((0.0, c_cr.y - ry_cr * 1.06 - 0.004, p_neck.z - 0.008)) @ Matrix.Diagonal((1.02, 0.45, 0.90, 1.0)))
    for f in {f for v in ret1["verts"] for f in v.link_faces}:
        f.material_index = 1
    ret2 = bmesh.ops.create_icosphere(bm_acc, subdivisions=2, radius=0.021, matrix=Matrix.Translation((0.0, c_cr.y - ry_cr * 1.04 - 0.003, p_neck.z - 0.040)) @ Matrix.Diagonal((1.05, 0.30, 1.25, 1.0)))
    for f in {f for v in ret2["verts"] for f in v.link_faces}:
        f.material_index = 1
    acc_obj = _make_obj_from_bm("Boy_CollarCuffsCravat", bm_acc, [m_lapel, m_cravat])
    sol_a = acc_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_a.thickness = 0.006
    bpy.context.view_layer.objects.active = acc_obj
    acc_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_a.name)
    acc_obj.select_set(False)
    _transfer_rig_weights(acc_obj, body, rig)

    # 4. Continuous Draped Dark Trousers extending cleanly INSIDE boots (zero ankle gap!)
    leg_bones = {"pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"}
    trouser_obj = _extract_tailored_garment(
        body, rig, "Boy_Trousers", m_trouser,
        keep_fn=lambda vi, co: dom.get(vi, "") in leg_bones and p_an_l.z + 0.02 <= co.z <= p_pelvis.z + 0.06,
        offset_fn=lambda co, n: (0.015, Vector((0, 0, 0))),
        smooth_iters=9, thickness=0.006, fold_amp=0.0025, decimate_ratio=0.55,
    )

    bm_bt = bmesh.new()
    _build_stylized_boot(bm_bt, p_kn_l, p_an_l, p_bl_l, mat_leather=0, mat_sole=1, cuff_height_frac=0.56, wide_cuff=True)
    _build_stylized_boot(bm_bt, p_kn_r, p_an_r, p_bl_r, mat_leather=0, mat_sole=1, cuff_height_frac=0.56, wide_cuff=True)
    boots_obj = _make_obj_from_bm("Boy_Boots", bm_bt, [m_boot, m_sole])
    _transfer_rig_weights(boots_obj, body, rig)

    # 5. Smooth Parametric Leather Waist Belt, Flush Diagonal Baldric & Brass Hardware!
    c_w, rx_w, ry_w = _measure_mesh_slice(coat_obj, p_sp1.z + 0.01, z_tol=0.03, x_lim=0.22)
    belt_obj = _create_smooth_parametric_belt("Boy_WaistBelt", c_w, rx_w + 0.003, ry_w + 0.005, width=0.048, thickness=0.010, mat=m_leather)
    _transfer_rig_weights(belt_obj, body, rig)

    c_ch, rx_ch, ry_ch = _measure_mesh_slice(coat_obj, p_sp2.z + 0.02, z_tol=0.03, x_lim=0.20)
    baldric_obj = _create_smooth_baldric(
        "Boy_Baldric", c_ch, rx_ch * 0.72, ry_ch + 0.004,
        z_low=p_sp1.z + 0.01, z_high=p_neck.z - 0.005,
        width=0.040, thickness=0.008, mat=m_leather,
    )
    _transfer_rig_weights(baldric_obj, body, rig)

    # Brass waist buckle, baldric chest buckle & 4 coat buttons
    bm_hw = bmesh.new()
    bc = Vector((0.0, c_w.y - (ry_w + 0.015), p_sp1.z + 0.01))
    for dx, dz, sx, sz in [(0, 0.024, 0.058, 0.010), (0, -0.024, 0.058, 0.010), (-0.025, 0, 0.010, 0.056), (0.025, 0, 0.010, 0.056), (0, 0, 0.008, 0.042)]:
        bmesh.ops.create_cube(bm_hw, size=1.0, matrix=Matrix.Translation(bc + Vector((dx, 0, dz))) @ Matrix.Diagonal((sx, 0.012, sz, 1.0)))
    sc_p = Vector((-0.022, c_ch.y - (ry_ch + 0.018), p_sp2.z + 0.03))
    bmesh.ops.create_cube(bm_hw, size=1.0, matrix=Matrix.Translation(sc_p) @ Matrix.Diagonal((0.044, 0.012, 0.038, 1.0)))
    for bi in range(4):
        bz = p_sp1.z + 0.055 + bi * 0.052
        bmesh.ops.create_icosphere(bm_hw, subdivisions=2, radius=0.0085, matrix=Matrix.Translation((0.046, c_ch.y - (ry_ch + 0.006), bz)))
    hw_obj = _make_obj_from_bm("Boy_BrassHardware", bm_hw, [m_brass])
    _bind_rigid_to_bone(hw_obj, rig, "spine_02")

    # Trim hidden body beneath coat/trousers (keep head, neck & hands cleanly!)
    _trim_hidden_body_boy(body, p_neck.z - 0.025, p_wr_l, p_wr_r)

    all_meshes = [body, eyes_obj, hair_obj, brows_obj, coat_obj, vest_obj, acc_obj, trouser_obj, boots_obj, belt_obj, baldric_obj, hw_obj]
    _bake_stylized_vertex_ao_and_curvature(all_meshes, min_z=0.0, max_z=head_top_z, samples=24, ao_dist=0.38)
    _author_boy_conversational_anim(rig)
    _export_rigged_glb(rig, all_meshes, os.path.join(OUT_DIR, "hero_boy_toon.glb"))


# ---------------------------------------------------------------------------
# 7. Build Hero Stylized Uncle Willem (`hero_willem_toon.glb`)
# ---------------------------------------------------------------------------

def build_hero_willem() -> None:
    clear_scene()
    os.makedirs(TEX_DIR, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)

    macro = TargetService.get_default_macro_info_dict()
    macro.update({
        "gender": 1.0,
        "age": 0.70,
        "muscle": 0.74,
        "weight": 0.66,
        "height": 0.62,
        "proportions": 0.54,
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

    _bake_shape_keys(body)
    eye_l, eye_r_rad = _group_center_and_radius(body, "helper-l-eye")
    eye_r, _ = _group_center_and_radius(body, "helper-r-eye")
    _strip_helper_geometry(body)

    zs = [v.co.z for v in body.data.vertices]
    sc = 1.78 / max(max(zs) - min(zs), 0.5)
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
    eye_l, eye_r = _stylize_head_and_proportions(body, rig, eye_l, eye_r, is_boy=False)
    head_top_z = max(v.co.z for v in body.data.vertices)

    # Materials (velvety matte linen/wool/trousers, crisp leather & brass!)
    skin_tex = _paint_stylized_skin_texture(body, eye_l, eye_r, os.path.join(TEX_DIR, "willem_skin.png"), is_boy=False)
    eye_tex = _paint_stylized_eye_texture(os.path.join(TEX_DIR, "willem_eye.png"), (126, 86, 52), (50, 34, 22))
    shirt_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_shirt.png"), (0.87, 0.81, 0.70), 401, 0.11)
    vest_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_vest.png"), (0.34, 0.36, 0.39), 402, 0.13)
    trouser_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_trousers.png"), (0.25, 0.23, 0.22), 403, 0.12)
    cap_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_cap.png"), (0.23, 0.24, 0.26), 404, 0.13)
    beard_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_beard.png"), (0.39, 0.28, 0.20), 405, 0.18)
    leather_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_leather.png"), (0.39, 0.24, 0.14), 406, 0.14)
    boot_tex = _generate_painterly_cloth_tex(os.path.join(TEX_DIR, "willem_boot.png"), (0.33, 0.23, 0.17), 407, 0.14)

    m_skin = _make_simple_mat("Mat_Willem_Skin", skin_tex, rough=0.68)
    m_eye = _make_simple_mat("Mat_Willem_Eye", eye_tex, rough=0.08)
    m_beard = _make_simple_mat("Mat_Willem_Beard", beard_tex, rough=0.78)
    m_cap = _make_simple_mat("Mat_Willem_Cap", cap_tex, rough=0.88)
    m_shirt = _make_simple_mat("Mat_Willem_Shirt", shirt_tex, rough=0.90)
    m_vest = _make_simple_mat("Mat_Willem_Vest", vest_tex, rough=0.88)
    m_trouser = _make_simple_mat("Mat_Willem_Trousers", trouser_tex, rough=0.90)
    m_leather = _make_simple_mat("Mat_Willem_Leather", leather_tex, rough=0.56)
    m_boot = _make_simple_mat("Mat_Willem_Boot", boot_tex, rough=0.62)
    m_sole = _make_simple_mat("Mat_Willem_Sole", None, base_srgb=(0.14, 0.11, 0.10), rough=0.88)
    m_brass = _make_simple_mat("Mat_Willem_Brass", None, base_srgb=(0.82, 0.62, 0.22), rough=0.30, metal=0.84)
    m_horn = _make_simple_mat("Mat_Willem_Button", None, base_srgb=(0.18, 0.17, 0.16), rough=0.45)

    body.data.materials.clear()
    body.data.materials.append(m_skin)

    # Centered Glossy Eyes (preserve_uv=True!), Organic Sculpted Beard, Brows & Creased Flat Cap
    eyes_obj = _create_eyeballs(eye_l, eye_r, eye_r_rad * sc * 1.16, m_eye)
    _bind_rigid_to_bone(eyes_obj, rig, "head", preserve_uv=True)
    beard_obj, cap_obj = _build_willem_smooth_beard_and_cap(eye_l, eye_r, head_top_z, m_beard, m_cap)
    _bind_rigid_to_bone(beard_obj, rig, "head")
    _bind_rigid_to_bone(cap_obj, rig, "head")
    brows_obj = _build_eyebrows("Willem_Eyebrows", eye_l, eye_r, m_beard, thick=0.0092)
    _bind_rigid_to_bone(brows_obj, rig, "head")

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

    # 1. Continuous Billowy Cream Linen Shirt — CLOSED across chest up to collarbone!
    def _keep_willem_shirt(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in (torso_bones | arm_bones):
            return False
        if co.z > p_neck.z - 0.010 or co.z < p_pelvis.z - 0.04:
            return False
        # Tiny natural open collar notch strictly at throat (top 4cm only — NEVER bare chest!)
        if b in torso_bones and co.y < 0.0 and co.z > p_neck.z - 0.055:
            if abs(co.x) < 0.032 * ((co.z - (p_neck.z - 0.055)) / 0.045):
                return False
        # Stop sleeves cleanly ~28% past elbow so bare forearms show!
        if b == "lowerarm_l" and (co - p_el_l).length > (p_wr_l - p_el_l).length * 0.30:
            return False
        if b == "lowerarm_r" and (co - p_el_r).length > (p_wr_r - p_el_r).length * 0.30:
            return False
        return True

    shirt_obj = _extract_tailored_garment(
        body, rig, "Willem_LinenShirt", m_shirt,
        keep_fn=_keep_willem_shirt,
        offset_fn=lambda co, n: (0.017, Vector((0, 0, 0))),
        smooth_iters=11, thickness=0.007, fold_amp=0.0042, decimate_ratio=0.58,
    )

    # Thick Sculpted Rolled-Up Linen Sleeve Cuffs + Open Folded Linen Shirt Collar framing Willem's V-neck!
    bm_cuff = bmesh.new()
    _add_sleeve_cuff_ring(bm_cuff, p_el_l.lerp(p_wr_l, 0.14), p_el_l.lerp(p_wr_l, 0.36), 0.068, 0.084, mat_idx=0)
    _add_sleeve_cuff_ring(bm_cuff, p_el_r.lerp(p_wr_r, 0.14), p_el_r.lerp(p_wr_r, 0.36), 0.068, 0.084, mat_idx=0)
    # Sleek tailored open cream linen shirt collar hugging neck & lying flat over top edge of vest!
    c_nk, rx_nk, ry_nk = _measure_mesh_slice(body, p_neck.z - 0.005, z_tol=0.025, x_lim=0.14)
    col_rings = []
    for dz, sm in [(-0.022, 1.04), (0.020, 1.08), (0.010, 1.26), (-0.022, 1.32)]:
        ring = []
        a0, a1 = -math.pi * 0.5 + 0.40, math.pi * 1.5 - 0.40
        for si in range(18):
            th = a0 + (si / 17.0) * (a1 - a0)
            drop = -0.022 * max(0.0, -math.sin(th)) if sm > 1.2 else 0.0
            ring.append(Vector((c_nk.x + math.cos(th) * max(rx_nk, 0.064) * sm, c_nk.y + math.sin(th) * max(ry_nk, 0.062) * sm, p_neck.z - 0.012 + dz + drop)))
        col_rings.append(ring)
    _add_loft_ring_mesh(bm_cuff, col_rings, closed_u=False, mat_idx=0)
    cuffs_obj = _make_obj_from_bm("Willem_RolledCuffs", bm_cuff, [m_shirt])
    sol_c = cuffs_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_c.thickness = 0.006
    bpy.context.view_layer.objects.active = cuffs_obj
    cuffs_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=sol_c.name)
    cuffs_obj.select_set(False)
    _transfer_rig_weights(cuffs_obj, body, rig)

    # 2. BUTTONED CLOSED Charcoal-Slate Wool Vest (tight neat V-neck at upper collarbone, broad tailored shoulders!)
    v_bot = p_neck.z - 0.135  # Small crisp V-neck strictly in top 12cm below collarbone!

    def _keep_willem_vest(vi: int, co: Vector) -> bool:
        b = dom.get(vi, "")
        if b not in torso_bones:
            return False
        if co.z > p_neck.z - 0.015 or co.z < p_pelvis.z - 0.095:
            return False
        if co.y < 0.0 and co.z > v_bot:
            t = (co.z - v_bot) / max(p_neck.z - 0.015 - v_bot, 0.04)
            if abs(co.x) < 0.006 + 0.062 * t:
                return False
        # Subtle notched hem gap strictly at very bottom front
        if co.y < 0.0 and co.z < p_pelvis.z - 0.055:
            t_b = (p_pelvis.z - 0.055 - co.z) / 0.045
            if abs(co.x) < 0.024 * t_b:
                return False
        if abs(co.x) > 0.255:
            return False
        return True

    def _offset_willem_vest(co: Vector, n: Vector) -> tuple[float, Vector]:
        off = 0.028
        if co.z < p_sp1.z:
            off += 0.008 * max(0.0, (p_sp1.z - co.z) / 0.22)
        return off, Vector((0, 0, 0))

    vest_obj = _extract_tailored_garment(
        body, rig, "Willem_SlateVest", m_vest,
        keep_fn=_keep_willem_vest,
        offset_fn=_offset_willem_vest,
        smooth_iters=10, thickness=0.010, fold_amp=0.0025, decimate_ratio=0.72,
    )

    # 3. Continuous Relaxed Dark Work Trousers extending cleanly DOWN TO ANKLE (zero floating boot gap!)
    leg_bones = {"pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"}
    trouser_obj = _extract_tailored_garment(
        body, rig, "Willem_Trousers", m_trouser,
        keep_fn=lambda vi, co: dom.get(vi, "") in leg_bones and p_an_l.z + 0.02 <= co.z <= p_pelvis.z + 0.06,
        offset_fn=lambda co, n: (0.026, Vector((0, 0, 0))),
        smooth_iters=11, thickness=0.007, fold_amp=0.0040, decimate_ratio=0.55,
    )

    bm_bt = bmesh.new()
    _build_stylized_boot(bm_bt, p_kn_l, p_an_l, p_bl_l, mat_leather=0, mat_sole=1, cuff_height_frac=0.40, wide_cuff=False)
    _build_stylized_boot(bm_bt, p_kn_r, p_an_r, p_bl_r, mat_leather=0, mat_sole=1, cuff_height_frac=0.40, wide_cuff=False)
    boots_obj = _make_obj_from_bm("Willem_Boots", bm_bt, [m_boot, m_sole])
    _transfer_rig_weights(boots_obj, body, rig)

    # 4. Smooth Parametric Heavy Leather Utility Belt + Hip Pouch + Brass Buckle + 5 Flush Vest Buttons!
    c_w, rx_w, ry_w = _measure_mesh_slice(vest_obj, p_pelvis.z + 0.04, z_tol=0.035, x_lim=0.30)
    belt_obj = _create_smooth_parametric_belt("Willem_Belt", c_w, rx_w + 0.004, ry_w + 0.006, width=0.068, thickness=0.013, mat=m_leather)
    _transfer_rig_weights(belt_obj, body, rig)

    # Rounded leather hip pouch tucked snugly on Willem's left hip (+X)
    bm_pouch = bmesh.new()
    pc = Vector((c_w.x + rx_w + 0.030, c_w.y - 0.045, p_pelvis.z - 0.015))
    r1 = bmesh.ops.create_icosphere(bm_pouch, subdivisions=2, radius=0.066, matrix=Matrix.Translation(pc) @ Matrix.Diagonal((0.68, 1.00, 1.24, 1.0)))
    for f in {f for v in r1["verts"] for f in v.link_faces}:
        f.material_index = 0
    r2 = bmesh.ops.create_icosphere(bm_pouch, subdivisions=2, radius=0.064, matrix=Matrix.Translation(pc + Vector((0.012, -0.008, 0.032))) @ Matrix.Diagonal((0.66, 1.04, 0.70, 1.0)))
    for f in {f for v in r2["verts"] for f in v.link_faces}:
        f.material_index = 0
    r3 = bmesh.ops.create_icosphere(bm_pouch, subdivisions=1, radius=0.010, matrix=Matrix.Translation(pc + Vector((0.046, -0.014, 0.008))))
    for f in {f for v in r3["verts"] for f in v.link_faces}:
        f.material_index = 1
    pouch_obj = _make_obj_from_bm("Willem_HipPouch", bm_pouch, [m_leather, m_brass])
    _bind_rigid_to_bone(pouch_obj, rig, "pelvis")

    # Brass belt buckle + 5 horn vest buttons seated cleanly on vest front!
    bm_hw = bmesh.new()
    bc = Vector((0.0, c_w.y - (ry_w + 0.017), p_pelvis.z + 0.04))
    for dx, dz, sx, sz in [(0, 0.032, 0.078, 0.013), (0, -0.032, 0.078, 0.013), (-0.034, 0, 0.013, 0.074), (0.034, 0, 0.013, 0.074), (0, 0, 0.009, 0.052)]:
        rt = bmesh.ops.create_cube(bm_hw, size=1.0, matrix=Matrix.Translation(bc + Vector((dx, 0, dz))) @ Matrix.Diagonal((sx, 0.014, sz, 1.0)))
        for f in {f for v in rt["verts"] for f in v.link_faces}:
            f.material_index = 0
    # 5 dark horn vest buttons strictly along the CLOSED slate vest front below v_bot!
    btn_z0 = p_pelvis.z + 0.11
    btn_z1 = v_bot - 0.035
    for bi in range(5):
        bz = btn_z0 + (bi / 4.0) * max(btn_z1 - btn_z0, 0.16)
        cv, _, ryv = _measure_mesh_slice(vest_obj, bz, z_tol=0.025, x_lim=0.12)
        rt = bmesh.ops.create_icosphere(bm_hw, subdivisions=2, radius=0.0095, matrix=Matrix.Translation((0.0, cv.y - ryv - 0.005, bz)))
        for f in {f for v in rt["verts"] for f in v.link_faces}:
            f.material_index = 1
    hw_obj = _make_obj_from_bm("Willem_Hardware", bm_hw, [m_brass, m_horn])
    _bind_rigid_to_bone(hw_obj, rig, "spine_02")

    # Keep Willem's head, clean upper chest/throat (zero jagged neck cut!), bare forearms & hands!
    _trim_hidden_body_willem(body, p_sp3.z - 0.02, p_el_l, p_wr_l, p_el_r, p_wr_r)

    all_meshes = [body, eyes_obj, beard_obj, cap_obj, brows_obj, shirt_obj, cuffs_obj, vest_obj, trouser_obj, boots_obj, belt_obj, pouch_obj, hw_obj]
    _bake_stylized_vertex_ao_and_curvature(all_meshes, min_z=0.0, max_z=head_top_z, samples=24, ao_dist=0.45)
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


def _trim_hidden_body_willem(body: bpy.types.Object, keep_chest_z: float, el_l: Vector, wr_l: Vector, el_r: Vector, wr_r: Vector) -> None:
    bm = bmesh.new()
    bm.from_mesh(body.data)
    cuff_l = el_l.lerp(wr_l, 0.16)
    cuff_r = el_r.lerp(wr_r, 0.16)
    dels = []
    for v in bm.verts:
        co = v.co
        # Keep head + full neck + upper sternum cleanly under V-neck!
        if co.z >= keep_chest_z and abs(co.x) < 0.16:
            continue
        keep_arm = False
        for a, b in ((cuff_l, wr_l), (cuff_r, wr_r)):
            ab = b - a
            t = max(0.0, min(1.85, (co - a).dot(ab) / max(ab.length_squared, 1e-5)))
            if (co - (a + ab * t)).length < 0.105:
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
# 9. Verified Right-Hand-Rule Conversational Poses & Live NLA Loops
#    +X = Character Left, -Y = Forward, +Z = Up
#    => -X rot pitches head UP / swings hanging arm FORWARD (-Y)!
#    => +X rot pitches head DOWN / swings hanging arm BACKWARD (+Y)!
#    => +Z rot turns head/torso toward character's LEFT (+X)!
#    => -Z rot turns head/torso toward character's RIGHT (-X)!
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


def _curl_fingers(rig_obj: bpy.types.Object, side: str, curl_deg: float = 28.0) -> None:
    """Relax stiff straight MPFB2 rest fingers into natural gently curled living hands!"""
    for f_name in ("index", "middle", "ring", "pinky"):
        for seg, mult in (("01", 0.75), ("02", 1.05), ("03", 0.85)):
            pb = rig_obj.pose.bones.get(f"{f_name}_{seg}_{side}")
            if pb is not None:
                pb.rotation_mode = "XYZ"
                pb.rotation_euler = (math.radians(curl_deg * mult), 0.0, 0.0)
    th = rig_obj.pose.bones.get(f"thumb_02_{side}")
    if th is not None:
        th.rotation_mode = "XYZ"
        th.rotation_euler = (0.0, 0.0, math.radians(-curl_deg * 0.45 if side == "l" else curl_deg * 0.45))


def _keyframe_all_pose_bones(rig_obj: bpy.types.Object, frame: int) -> None:
    for pb in rig_obj.pose.bones:
        if pb.rotation_mode == "QUATERNION":
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        else:
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        pb.keyframe_insert(data_path="location", frame=frame)


def _author_boy_conversational_anim(rig: bpy.types.Object) -> None:
    """Boy looking UP attentively at Willem, right arm relaxed at side, left hand resting near front belt!"""
    rig.animation_data_create()
    act = bpy.data.actions.new(name="IdleTalk")
    rig.animation_data.action = act

    for frame, breath in [(1, 0.0), (24, 1.0), (48, 0.0)]:
        for pb in rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)

        # Gentle attentive posture looking UP (-X) and LEFT (+Z, toward Willem!)
        _set_char_space_pose(rig, "spine_01", -1.5 + breath * 1.0, 0.0, 4.0)
        _set_char_space_pose(rig, "spine_02", -1.0 + breath * 1.2, 0.0, 4.0)
        _set_char_space_pose(rig, "neck_01", -7.0 - breath * 1.2, 0.0, 8.0)
        _set_char_space_pose(rig, "head", -10.0 - breath * 1.5, -2.0, 12.0)

        # Right arm (viewer's left side): relaxed softly down along coat hip!
        _set_char_space_pose(rig, "clavicle_r", 0.0, 2.0, 0.0)
        _set_char_space_pose(rig, "upperarm_r", -2.0, -34.0, 0.0)
        _set_char_space_pose(rig, "lowerarm_r", -14.0, 0.0, 4.0)

        # Left arm (closer to Willem): tucked comfortably at side, forearm folded gently across front waist belt!
        _set_char_space_pose(rig, "clavicle_l", 0.0, -2.0, 0.0)
        _set_char_space_pose(rig, "upperarm_l", -4.0, 32.0, 6.0)
        _set_char_space_pose(rig, "lowerarm_l", -38.0 - breath * 2.0, 34.0, -64.0)
        _set_char_space_pose(rig, "hand_l", 6.0, -18.0, -10.0)

        # Natural relaxed curled fingers (zero stiff mannequin hands!)
        _curl_fingers(rig, "l", 34.0)
        _curl_fingers(rig, "r", 26.0)

        # Natural relaxed standing legs (NOT wide splayed!)
        _set_char_space_pose(rig, "thigh_l", -3.0, 2.0, 4.0)
        _set_char_space_pose(rig, "calf_l", 4.0, 0.0, 0.0)
        _set_char_space_pose(rig, "thigh_r", 2.0, -2.0, -3.0)
        _set_char_space_pose(rig, "calf_r", 2.0, 0.0, 0.0)

        _keyframe_all_pose_bones(rig, frame)

    track = rig.animation_data.nla_tracks.new()
    track.name = "IdleTalk"
    strip = track.strips.new("IdleTalk", 1, act)
    strip.action_frame_end = 48
    rig.animation_data.action = None
    bpy.context.scene.frame_set(1)


def _author_willem_conversational_anim(rig: bpy.types.Object) -> None:
    """Willem looking DOWN warmly at Boy, right arm raised & bent FORWARD palm-up gesturing!"""
    rig.animation_data_create()
    act = bpy.data.actions.new(name="IdleTalk")
    rig.animation_data.action = act

    for frame, gest in [(1, 0.0), (24, 1.0), (48, 0.0)]:
        for pb in rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)

        # Warm slight forward lean & head pitched DOWN (+X) and RIGHT (-Z, toward Boy!)
        _set_char_space_pose(rig, "spine_01", 2.0 - gest * 1.0, 0.0, -4.0)
        _set_char_space_pose(rig, "spine_02", 1.5 - gest * 1.2, 0.0, -4.0)
        _set_char_space_pose(rig, "neck_01", 5.0 + gest * 1.2, 0.0, -7.0)
        _set_char_space_pose(rig, "head", 7.5 + gest * 1.5, 2.0, -10.0)

        # Right arm (toward Boy!): upper arm resting near ribs, forearm reaching warmly forward at waist height,
        # palm rotated cleanly UPWARD in an open welcoming/explaining gesture matching the reference!
        _set_char_space_pose(rig, "clavicle_r", 0.0, 2.0, -2.0)
        _set_char_space_pose(rig, "upperarm_r", -6.0 - gest * 3.0, -28.0, -4.0)
        _set_char_space_pose(rig, "lowerarm_r", -54.0 - gest * 5.0, -56.0, 18.0)
        _set_char_space_pose(rig, "hand_r", -18.0, -78.0, -10.0)

        # Left arm (hanging naturally straight down at side beside hip pouch!)
        _set_char_space_pose(rig, "clavicle_l", 0.0, -2.0, 0.0)
        _set_char_space_pose(rig, "upperarm_l", -2.0, 36.0, 2.0)
        _set_char_space_pose(rig, "lowerarm_l", -10.0 - gest * 1.5, 0.0, -4.0)
        _set_char_space_pose(rig, "hand_l", 0.0, 8.0, 0.0)

        # Warm gently cupped explaining fingers on right hand, naturally relaxed fingers on left hand!
        _curl_fingers(rig, "r", 22.0)
        _curl_fingers(rig, "l", 30.0)

        # Sturdy natural stance (feet comfortable shoulder width, slight outward toe)
        _set_char_space_pose(rig, "thigh_l", -2.0, 3.0, 5.0)
        _set_char_space_pose(rig, "calf_l", 3.0, 0.0, 0.0)
        _set_char_space_pose(rig, "thigh_r", 2.0, -3.0, -4.0)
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
    print(f"Exported rigged stylized character v2: {filepath} ({total_tris} tris)")


def main() -> None:
    build_hero_boy()
    build_hero_willem()
    print("ALL HERO STYLIZED CHARACTERS V2 BUILT!")


if __name__ == "__main__":
    main()
