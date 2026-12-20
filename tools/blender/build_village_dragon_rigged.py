"""Blender 4.5 sculpted, 37-bone Armature-rigged, NLA-animated Golden Prophecy Dragon Builder.

Faithfully sculpts `dragon_golden_3d.glb` directly from `references/ref_dragon_evolved.jpg` (canonical
obsidian-black scale coat + burnished antique royal-gold filigree/wing spars/ember seams):
  - Sleek, graceful, tapered S-curved reptilian neck (fixes the wide-neck silhouette from front, 3/4, and rear player-POV!)
  - Sculpted muscular barrel chest, winged shoulder blades framing a clean saddle trough, and muscular haunches
  - Curved wrap-around V-chevron ventral keel plates hugging the throat & chest with recessed curved molten-amber V-seams
  - Fierce angular horned drake head with sculpted overhanging brow ridges, recessed glowing molten-amber slit-pupil eyes,
    beveled royal-gold forehead diamond crest, gold basal horn collars, swept cheek-frills & isolated articulated `Jaw`
  - Heroic scalloped bat-wings with articulated 6-bone wing chains (`WingShoulder -> WingInner -> WingOuter -> WingTip`
    plus independent `WingFinger2` and `WingFinger3` membrane spread/fold bones!)
  - 4-segment whip tail (`Tail1 -> Tail2 -> Tail3 -> Tail4`) with dorsal spine crests & razor royal-gold spearhead blade
  - Muscular 3-joint digitigrade legs (`LegF/LegFLow/LegFPaw`, `LegB/LegBLow/LegBPaw`) with grounded curved talons

Exports all 7 required fluid NLA clips natively to Godot 4.3 `AnimationPlayer` (keeping `Chest` bone intact):
  - `FlyHover`, `FlyFast`, `FlameBreath`, `GroundIdle`, `GroundWalk`, `GroundRun`, `FlyGlide`
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import bmesh
import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import generate_all_textures, make_pbr_material
from blender_kit_utils import (
    bake_all_modifiers,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_sphere,
    clear_scene,
    get_or_create_collection,
    link_to_collection,
    make_mesh_object,
    setup_temp_studio_and_render,
    uv_box_project,
)
from blender_rig_utils import (
    assign_smooth_bone_weights,
    bake_nla_action,
    create_armature_object,
    export_rigged_collection_glb,
    set_bone_char_loc,
    set_bone_char_rot,
)


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (_lin(r), _lin(g), _lin(b), a)


def _create_dragon_materials(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        # High-relief matte-satin obsidian-charcoal overlapping scales (matches ref_dragon_evolved.jpg!)
        "obsidian": make_pbr_material(
            "Mat_Dragon_ObsidianHide",
            tex_paths["dragon_obsidian"],
            metallic=0.18,
            roughness=0.36,
            normal_strength=1.45,
        ),
        # Layered charcoal-slate ventral throat/chest chevron plates with forged scale micro-relief
        "ventral_plate": make_pbr_material(
            "Mat_Dragon_VentralPlate",
            tex_paths["leather_boot_dark"],
            metallic=0.24,
            roughness=0.34,
            normal_strength=0.90,
        ),
        # Hammered antique burnished royal-gold metallic spars, forehead diamond crest & tail spearhead
        "royal_gold": make_pbr_material(
            "Mat_Dragon_AntiqueGold",
            tex_paths["dragon_royal_gold"],
            metallic=0.88,
            roughness=0.24,
            normal_strength=0.95,
            emission_color=_srgb(0.90, 0.64, 0.16),
            emission_strength=0.10,
        ),
        # Warm molten-amber ember seams & glowing reptilian eyes
        "ember_glow": make_pbr_material(
            "Mat_Dragon_EmberGlow",
            None,
            base_color=_srgb(0.95, 0.48, 0.08),
            roughness=0.18,
            emission_color=_srgb(1.0, 0.44, 0.05),
            emission_strength=1.20,
        ),
        # Veined dark charcoal-umber leathery bat-wing membrane (double-sided!)
        "wing_mem": make_pbr_material(
            "Mat_Dragon_WingLeather",
            tex_paths["dragon_wing_leather"],
            metallic=0.05,
            roughness=0.60,
            normal_strength=1.30,
            double_sided=True,
        ),
        # Forged dark slate-steel horns, dorsal ridges & curved talons
        "horn_claw": make_pbr_material(
            "Mat_Dragon_HornTalon",
            tex_paths["iron_dark"],
            metallic=0.36,
            roughness=0.32,
            normal_strength=0.80,
        ),
        # Dark slit pupil & mouth interior
        "mouth_dark": make_pbr_material(
            "Mat_Dragon_MouthDark",
            None,
            base_color=_srgb(0.06, 0.02, 0.02),
            roughness=0.45,
        ),
    }


def _add_shaped_loft(
    bm: bmesh.types.BMesh,
    rings: list[list[tuple[float, float, float]]],
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    if len(rings) < 2:
        return
    n_seg = len(rings[0])
    v_rings: list[list[bmesh.types.BMVert]] = []
    for ring in rings:
        v_rings.append([bm.verts.new(p) for p in ring])
    for r in range(len(v_rings) - 1):
        r0 = v_rings[r]
        r1 = v_rings[r + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
    if cap_start:
        c0 = Vector((0.0, 0.0, 0.0))
        for p in rings[0]:
            c0 += Vector(p)
        c0 /= n_seg
        vc = bm.verts.new(c0)
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((v_rings[0][sn], v_rings[0][s], vc))
            f.material_index = mat_idx
            f.smooth = True
    if cap_end:
        c1 = Vector((0.0, 0.0, 0.0))
        for p in rings[-1]:
            c1 += Vector(p)
        c1 /= n_seg
        vc = bm.verts.new(c1)
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((v_rings[-1][s], v_rings[-1][sn], vc))
            f.material_index = mat_idx
            f.smooth = True


def _add_elliptic_tube(
    bm: bmesh.types.BMesh,
    stations: list[tuple[tuple[float, float, float], float, float]],
    segments: int = 12,
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    """Loft a smooth elliptical organic tube along `[(xyz, rx_width, ry_height), ...]` using stable world-up frames."""
    pts = [Vector(s[0]) for s in stations]
    n = len(pts)
    if n < 2:
        return
    tangents: list[Vector] = []
    for i in range(n):
        t = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
        tangents.append(t.normalized() if t.length > 1e-6 else Vector((0.0, 1.0, 0.0)))

    t0 = tangents[0]
    ref = Vector((1.0, 0.0, 0.0)) if abs(t0.x) < 0.82 else Vector((0.0, 0.0, 1.0))
    u = (ref - t0 * ref.dot(t0)).normalized()
    v = t0.cross(u).normalized()

    rings: list[list[tuple[float, float, float]]] = []
    for i in range(n):
        if i > 0:
            ti = tangents[i]
            u = u - ti * u.dot(ti)
            if u.length < 1e-5:
                ref = Vector((1.0, 0.0, 0.0)) if abs(ti.x) < 0.82 else Vector((0.0, 0.0, 1.0))
                u = (ref - ti * ref.dot(ti)).normalized()
            else:
                u.normalize()
            v = ti.cross(u).normalized()
        c = pts[i]
        rx, ry = float(stations[i][1]), float(stations[i][2])
        ring = []
        for s in range(segments):
            ang = (s / float(segments)) * math.tau
            p = c + u * (math.cos(ang) * rx) + v * (math.sin(ang) * ry)
            ring.append((p.x, p.y, p.z))
        rings.append(ring)
    _add_shaped_loft(bm, rings, mat_idx=mat_idx, cap_start=cap_start, cap_end=cap_end)


def _add_dorsal_spike(
    bm: bmesh.types.BMesh,
    base: Vector,
    tip: Vector,
    base_w: float,
    base_l: float,
    mat_idx: int,
) -> None:
    """Create a sleek swept-back sculpted reptilian spine ridge fin."""
    fwd = tip - base
    if fwd.length < 1e-5:
        return
    up = fwd.normalized()
    side = Vector((1.0, 0.0, 0.0))
    back = up.cross(side).normalized()
    v_l = bm.verts.new(base - side * base_w)
    v_r = bm.verts.new(base + side * base_w)
    v_f = bm.verts.new(base - back * base_l)
    v_b = bm.verts.new(base + back * base_l * 1.40)
    v_t = bm.verts.new(tip)
    for tri in ((v_f, v_r, v_t), (v_r, v_b, v_t), (v_b, v_l, v_t), (v_l, v_f, v_t)):
        f = bm.faces.new(tri)
        f.material_index = mat_idx
        f.smooth = False


def _add_curved_chevron_plate(
    bm: bmesh.types.BMesh,
    center: Vector,
    half_w: float,
    plate_h: float,
    tilt_x: float,
    wrap_back: float,
    v_dip: float,
    thickness: float,
    mat_plate: int,
    mat_ember: int,
    add_ember: bool = True,
) -> None:
    """Sculpt a curved wrap-around V-chevron ventral armor scale hugging the throat/chest (ZERO wide boxy slabs!)."""
    rot = Euler((tilt_x, 0.0, 0.0), "XYZ").to_matrix()
    cols = 7

    def _pt(u: float, v: float, depth: float) -> Vector:
        # u in [-1, 1] across width, v in [-0.5, 0.5] along plate height
        ax = abs(u)
        lx = u * half_w
        # Smoothly curves backward around cylindrical neck/chest contour + forms proud V-chevron tip at center!
        ly = wrap_back * (ax ** 1.85) + depth
        lz = v * plate_h - v_dip * (1.0 - ax)
        return center + (rot @ Vector((lx, ly, lz)))

    # Build closed curved 6-segment loft strip (front/back/top/bottom)
    rings: list[list[tuple[float, float, float]]] = []
    for ci in range(cols):
        u = -1.0 + 2.0 * (ci / float(cols - 1))
        # Taper thickness softly toward outer edges so plate blends seamlessly into obsidian scales!
        t_edge = thickness * (1.0 - 0.55 * (abs(u) ** 2))
        h_edge = 0.5 * (1.0 - 0.28 * (abs(u) ** 2))
        ring = [
            tuple(_pt(u, h_edge, -t_edge * 0.5)),
            tuple(_pt(u, h_edge, t_edge * 0.5)),
            tuple(_pt(u, -h_edge, t_edge * 0.5)),
            tuple(_pt(u, -h_edge, -t_edge * 0.5)),
        ]
        rings.append(ring)
    _add_shaped_loft(bm, rings, mat_idx=mat_plate, cap_start=True, cap_end=True)

    # Recessed thin curved V-chevron molten-amber ember seam hugging lower crease!
    if add_ember:
        e_rings: list[list[tuple[float, float, float]]] = []
        for ci in range(cols):
            u = (-0.82) + 1.64 * (ci / float(cols - 1))
            ax = abs(u)
            eh = 0.0045 * (1.0 - 0.45 * ax)
            et = 0.012
            base_v = -0.52
            e_ring = [
                tuple(_pt(u, base_v, -et * 0.5) + (rot @ Vector((0.0, -0.003, eh)))),
                tuple(_pt(u, base_v, et * 0.5) + (rot @ Vector((0.0, -0.003, eh)))),
                tuple(_pt(u, base_v, et * 0.5) + (rot @ Vector((0.0, -0.003, -eh)))),
                tuple(_pt(u, base_v, -et * 0.5) + (rot @ Vector((0.0, -0.003, -eh)))),
            ]
            e_rings.append(e_ring)
        _add_shaped_loft(bm, e_rings, mat_idx=mat_ember, cap_start=True, cap_end=True)


def _add_dragon_wing_side(
    bm: bmesh.types.BMesh,
    sx: float,  # +1.0 Left (+X), -1.0 Right (-X)
    m_obsidian: int,
    m_gold: int,
    m_mem: int,
    m_claw: int,
) -> None:
    """Build one heroic scalloped bat-like dragon wing faithfully matching `references/ref_dragon_evolved.jpg`!"""
    sh = Vector((sx * 0.16, -0.11, 0.84))
    el = Vector((sx * 0.46, 0.05, 0.96))
    wr = Vector((sx * 0.74, -0.17, 1.32))

    # 1. Muscular obsidian inner wing arm (shoulder -> elbow -> wrist knuckle!)
    _add_elliptic_tube(
        bm,
        [
            (tuple(sh + Vector((-sx * 0.06, 0.0, -0.02))), 0.084, 0.078),
            (tuple(sh), 0.074, 0.068),
            (tuple(sh.lerp(el, 0.5)), 0.060, 0.054),
            (tuple(el), 0.054, 0.050),
            (tuple(el.lerp(wr, 0.5)), 0.048, 0.044),
            (tuple(wr), 0.054, 0.050),
        ],
        segments=10,
        mat_idx=m_obsidian,
    )
    # Sleek tapered antique royal-gold wrist knuckle cuff + prominent curved wing-thumb claw!
    _add_elliptic_tube(
        bm,
        [
            (tuple(wr + Vector((-sx * 0.045, 0.015, -0.035))), 0.044, 0.040),
            (tuple(wr), 0.046, 0.042),
            (tuple(wr + Vector((sx * 0.035, -0.012, 0.032))), 0.038, 0.034),
        ],
        segments=8,
        mat_idx=m_gold,
    )
    thumb_mid = wr + Vector((sx * 0.02, -0.06, 0.13))
    thumb_tip = wr + Vector((sx * 0.05, -0.10, 0.23))
    _add_elliptic_tube(
        bm,
        [(tuple(wr), 0.026, 0.024), (tuple(thumb_mid), 0.018, 0.016), (tuple(thumb_tip), 0.004, 0.004)],
        segments=7,
        mat_idx=m_claw,
    )

    # 2. Iconic Antique Royal-Gold Leading Edge Spar + 4 Long Gold Wing Finger Ribs (soaring heroic silhouette!)
    f0 = [  # Leading edge primary spar soaring high & sweeping back gracefully
        wr,
        Vector((sx * 1.18, -0.24, 1.65)),
        Vector((sx * 1.64, -0.14, 1.85)),
        Vector((sx * 2.04, 0.02, 1.86)),
    ]
    f1 = [  # 2nd finger
        wr,
        Vector((sx * 1.20, -0.05, 1.42)),
        Vector((sx * 1.62, 0.09, 1.39)),
        Vector((sx * 1.92, 0.25, 1.32)),
    ]
    f2 = [  # 3rd finger (rigged by WingFinger2!)
        wr,
        Vector((sx * 1.10, 0.09, 1.18)),
        Vector((sx * 1.44, 0.25, 1.04)),
        Vector((sx * 1.62, 0.38, 0.88)),
    ]
    f3 = [  # 4th finger (rigged by WingFinger3, sweeping toward flank!)
        wr,
        Vector((sx * 0.96, 0.17, 0.99)),
        Vector((sx * 1.14, 0.34, 0.77)),
        Vector((sx * 1.22, 0.46, 0.58)),
    ]
    # Flank attachment edge (tucked cleanly inside ribcage -> zero armpit gap from behind!)
    flank = [
        sh + Vector((-sx * 0.05, 0.01, -0.04)),
        Vector((sx * 0.17, 0.06, 0.78)),
        Vector((sx * 0.16, 0.21, 0.70)),
        Vector((sx * 0.15, 0.35, 0.65)),
    ]

    fingers = [
        (f0, (0.036, 0.029, 0.021, 0.009)),
        (f1, (0.024, 0.019, 0.014, 0.007)),
        (f2, (0.022, 0.017, 0.013, 0.006)),
        (f3, (0.020, 0.016, 0.012, 0.006)),
    ]
    for pts, radii in fingers:
        _add_elliptic_tube(bm, [(tuple(p), r, r) for p, r in zip(pts, radii)], segments=7, mat_idx=m_gold)

    # 3. Subdivided Double-Sided Scalloped Bat-Wing Membrane (with graceful curved trailing cutouts!)
    def _eval_curve(pts: list[Vector], t: float) -> Vector:
        idx_f = t * (len(pts) - 1)
        i0 = min(len(pts) - 2, int(idx_f))
        frac = idx_f - i0
        return pts[i0].lerp(pts[i0 + 1], frac)

    def _build_mem_panel(curve_a: list[Vector], curve_b: list[Vector], n_u: int = 8, n_v: int = 5, scallop: float = 0.14) -> None:
        grid: list[list[bmesh.types.BMVert]] = []
        for iu in range(n_u + 1):
            u = iu / float(n_u)
            pa = _eval_curve(curve_a, u)
            pb = _eval_curve(curve_b, u)
            row: list[bmesh.types.BMVert] = []
            for iv in range(n_v + 1):
                v = iv / float(n_v)
                p = pa.lerp(pb, v)
                arch = math.sin(v * math.pi)
                # Trailing scalloped arch curve (u -> 1) + gentle natural aerodynamic camber bulge!
                p = p + Vector((-sx * scallop * (u ** 2.1) * arch, 0.05 * (u ** 1.5) * arch, 0.045 * math.sin(u * math.pi) * arch))
                row.append(bm.verts.new(p))
            grid.append(row)
        for iu in range(n_u):
            for iv in range(n_v):
                v00, v10 = grid[iu][iv], grid[iu + 1][iv]
                v11, v01 = grid[iu + 1][iv + 1], grid[iu][iv + 1]
                quad = (v00, v10, v11, v01) if sx > 0 else (v00, v01, v11, v10)
                f = bm.faces.new(quad)
                f.material_index = m_mem
                f.smooth = True

    _build_mem_panel(f0, f1, n_u=8, n_v=5, scallop=0.14)
    _build_mem_panel(f1, f2, n_u=8, n_v=5, scallop=0.16)
    _build_mem_panel(f2, f3, n_u=7, n_v=5, scallop=0.15)
    _build_mem_panel(f3, flank, n_u=7, n_v=5, scallop=0.12)
    # Inner arm membrane (patagium) bridging shoulder->elbow->wrist into flank!
    arm_curve = [sh, sh.lerp(el, 0.5), el, wr]
    _build_mem_panel(arm_curve, flank, n_u=6, n_v=4, scallop=0.05)


def _add_dragon_leg(
    bm: bmesh.types.BMesh,
    sx: float,
    is_front: bool,
    m_obsidian: int,
    m_claw: int,
) -> None:
    """Build one muscular digitigrade dragon leg with 3 curved talons (seamlessly grounded for 3-joint paw rig!)."""
    if is_front:
        hip = Vector((sx * 0.21, -0.22, 0.64))
        elbow = Vector((sx * 0.25, -0.10, 0.40))
        wrist = Vector((sx * 0.24, -0.21, 0.16))
        paw = Vector((sx * 0.24, -0.27, 0.055))
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.05, 0.0, 0.10))), 0.126, 0.136),
                (tuple(hip), 0.118, 0.128),
                (tuple(hip.lerp(elbow, 0.55)), 0.090, 0.098),
                (tuple(elbow), 0.078, 0.084),
                (tuple(elbow.lerp(wrist, 0.55)), 0.070, 0.074),
                (tuple(wrist), 0.066, 0.068),
                (tuple(wrist.lerp(paw, 0.58)), 0.074, 0.072),
                (tuple(paw), 0.086, 0.054),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.076, 0.040),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )
    else:
        hip = Vector((sx * 0.20, 0.34, 0.66))
        knee = Vector((sx * 0.25, 0.20, 0.44))
        hock = Vector((sx * 0.23, 0.38, 0.24))
        paw = Vector((sx * 0.23, 0.30, 0.055))
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.05, 0.0, 0.08))), 0.146, 0.162),
                (tuple(hip), 0.136, 0.152),
                (tuple(knee), 0.100, 0.110),
                (tuple(hock), 0.072, 0.078),
                (tuple(hock.lerp(paw, 0.55)), 0.066, 0.070),
                (tuple(paw), 0.088, 0.056),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.078, 0.042),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )

    # Solid sculpted ankle-to-palm metatarsus bridge cushion engulfing lower wrist & all 3 toe roots
    bm_add_sphere(bm, 0.084, center=tuple(paw + Vector((0.0, -0.015, 0.022))), scale=(1.10, 1.36, 0.70), subdivisions=2, mat_idx=m_obsidian)

    # 3 chunky sculpted toes starting deep inside palm center + curved forged claws
    for toe_ang, toe_len in ((-0.42, 0.155), (0.0, 0.185), (0.42, 0.155)):
        tx = math.sin(toe_ang) * toe_len
        ty = -math.cos(toe_ang) * toe_len
        t_root = paw + Vector((tx * 0.05, 0.015, 0.012))
        t_knuc = paw + Vector((tx * 0.56, ty * 0.56, 0.002))
        t_end = paw + Vector((tx, ty, -0.018))
        c_root = t_knuc.lerp(t_end, 0.72)
        c_tip = t_end + Vector((tx * 0.44, ty * 0.44, -0.024))
        _add_elliptic_tube(
            bm,
            [(tuple(t_root), 0.040, 0.034), (tuple(t_knuc), 0.030, 0.026), (tuple(t_end), 0.021, 0.018)],
            segments=8,
            mat_idx=m_obsidian,
        )
        _add_elliptic_tube(
            bm,
            [(tuple(c_root), 0.019, 0.019), (tuple(t_end), 0.016, 0.016), (tuple(c_tip), 0.004, 0.004)],
            segments=7,
            mat_idx=m_claw,
        )
    # Rear heel dewclaw spur
    dew_root = paw + Vector((0.0, 0.030, 0.035))
    dew_tip = paw + Vector((0.0, 0.115, 0.010))
    _add_elliptic_tube(bm, [(tuple(dew_root), 0.021, 0.019), (tuple(dew_tip), 0.004, 0.004)], segments=6, mat_idx=m_claw)


def build_dragon_golden_rigged(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Build the sculpted, 37-bone Armature-rigged, NLA-animated Obsidian-and-Gold Prophecy Dragon (`dragon_golden_3d.glb`)."""
    col = get_or_create_collection("col_dragon_golden_3d")
    # 0 obsidian, 1 ventral_plate, 2 royal_gold, 3 ember_glow, 4 wing_mem, 5 horn_claw, 6 mouth_dark
    mat_list = [
        mats["obsidian"], mats["ventral_plate"], mats["royal_gold"],
        mats["ember_glow"], mats["wing_mem"], mats["horn_claw"], mats["mouth_dark"],
    ]

    bm = bmesh.new()

    # -----------------------------------------------------------------------
    # 1. Sculpted Muscular Torso + SLEEK Tapered S-Curved Neck + Sinuous 4-Segment Tail!
    #    Facing -Y (exports to Godot +Z!)
    #    NECK FIX: Rapid shoulder-to-neck taper (`rx = 0.214 -> 0.106 -> 0.080 -> 0.068 -> 0.066`)
    #    cures the wide-neck silhouette completely from front, 3/4, AND rear player-POV!
    # -----------------------------------------------------------------------
    spine_stations = [
        ((0.0, 1.88, 0.68), 0.018, 0.020),   # Whip tail tip
        ((0.0, 1.56, 0.50), 0.036, 0.040),   # Distal tail
        ((0.0, 1.22, 0.44), 0.062, 0.068),   # Mid tail
        ((0.0, 0.88, 0.52), 0.096, 0.106),   # Proximal tail
        ((0.0, 0.56, 0.62), 0.142, 0.152),   # Tail root
        ((0.0, 0.34, 0.67), 0.184, 0.188),   # Muscular Haunches / Pelvis
        ((0.0, 0.12, 0.68), 0.152, 0.164),   # Lean reptilian waist
        ((0.0, -0.08, 0.71), 0.198, 0.214),  # Sculpted saddle ribcage
        ((0.0, -0.27, 0.74), 0.214, 0.236),  # Heroic keel chest & winged shoulder girdle!
        ((0.0, -0.37, 0.84), 0.124, 0.136),  # Organic muscular shoulder-to-neck collar taper!
        ((0.0, -0.44, 0.99), 0.092, 0.104),  # Sleek lower S-neck (natural reptilian flow!)
        ((0.0, -0.46, 1.15), 0.078, 0.088),  # Slender mid S-neck arch!
        ((0.0, -0.48, 1.29), 0.074, 0.082),  # Graceful upper neck curve!
        ((0.0, -0.54, 1.38), 0.078, 0.082),  # Skull base / occiput atlas
    ]
    _add_elliptic_tube(bm, spine_stations, segments=16, mat_idx=0)

    # Sculpted muscular scapula / wing-root shoulder crests & neck-base trapezius cords (HERO detail from behind!)
    for sx in (-1.0, 1.0):
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.055, -0.41, 0.96), 0.044, 0.042),
                ((sx * 0.105, -0.27, 0.85), 0.070, 0.060),
                ((sx * 0.130, -0.14, 0.87), 0.074, 0.062),
                ((sx * 0.110, 0.02, 0.82), 0.056, 0.048),
            ],
            segments=10,
            mat_idx=0,
        )
        # Sculpted gluteal / thigh haunch flare for predatory rear silhouette!
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.12, 0.22, 0.74), 0.068, 0.066),
                ((sx * 0.14, 0.36, 0.72), 0.078, 0.074),
                ((sx * 0.10, 0.48, 0.67), 0.052, 0.050),
            ],
            segments=10,
            mat_idx=0,
        )

    # 2. Curved Wrap-Around V-Chevron Ventral Armor Plates + Recessed Curved Molten-Amber V-Seams!
    #    Strictly hugs the slender throat (`half_w <= 0.88 * neck_rx`) & muscular keel chest — ZERO flat boxy overhang!
    chevron_specs = [
        # (y, z, half_w, plate_h, tilt_x, wrap_back, v_dip, thick, ember)
        (-0.542, 1.24, 0.062, 0.046, -0.26, 0.040, 0.022, 0.024, False),
        (-0.548, 1.13, 0.068, 0.050, -0.14, 0.045, 0.026, 0.026, True),
        (-0.542, 1.01, 0.080, 0.058, 0.06,  0.054, 0.030, 0.030, True),
        (-0.504, 0.89, 0.104, 0.068, 0.30,  0.070, 0.034, 0.036, True),
        (-0.448, 0.76, 0.138, 0.078, 0.56,  0.092, 0.036, 0.042, True),
        (-0.356, 0.63, 0.152, 0.082, 0.86,  0.100, 0.034, 0.044, True),
        (-0.225, 0.54, 0.140, 0.082, 1.18,  0.090, 0.028, 0.042, True),
        (-0.070, 0.51, 0.122, 0.078, 1.38,  0.078, 0.024, 0.038, False),
    ]
    for py, pz, hw, ph, tilt, wb, vdip, th, has_em in chevron_specs:
        _add_curved_chevron_plate(
            bm,
            center=Vector((0.0, py, pz)),
            half_w=hw,
            plate_h=ph,
            tilt_x=tilt,
            wrap_back=wb,
            v_dip=vdip,
            thickness=th,
            mat_plate=1,
            mat_ember=3,
            add_ember=has_em,
        )

    # 3. Fierce Sculpted Angular Horned Drake Head (aligned to sleek S-neck @ y=-0.52..-1.01, z=1.34..1.45!)
    _add_elliptic_tube(
        bm,
        [
            ((0.0, -0.50, 1.42), 0.106, 0.088),  # Sleek angular occiput
            ((0.0, -0.64, 1.43), 0.108, 0.086),  # Broad predatory cheek / brow temples
            ((0.0, -0.78, 1.41), 0.074, 0.062),  # Tapered snout bridge
            ((0.0, -0.91, 1.40), 0.058, 0.048),  # Nostril flare
            ((0.0, -1.01, 1.39), 0.038, 0.032),  # Hooked upper snout tip!
        ],
        segments=12,
        mat_idx=0,
    )
    # Sculpted dark palate/mouth roof interior
    bm_add_box(bm, (0.080, 0.25, 0.018), center=(0.0, -0.80, 1.358), mat_idx=6)

    # SEPARATE Articulated Lower Jaw Mesh (100% Jaw bone -> ZERO mouth string stretching!)
    bm_jaw = bmesh.new()
    _add_elliptic_tube(
        bm_jaw,
        [
            ((0.0, -0.62, 1.315), 0.072, 0.038),  # Jaw hinge
            ((0.0, -0.76, 1.302), 0.056, 0.033),  # Mid mandible
            ((0.0, -0.89, 1.302), 0.042, 0.028),  # Chin
            ((0.0, -0.97, 1.318), 0.024, 0.018),  # Upturned drake chin tip!
        ],
        segments=10,
        mat_idx=0,
    )
    _add_dorsal_spike(bm_jaw, Vector((0.0, -0.86, 1.275)), Vector((0.0, -0.81, 1.215)), 0.016, 0.022, 5)
    for tx_s in (-1.0, 1.0):
        for ty_t, tz_t in ((-0.91, 1.332), (-0.84, 1.328), (-0.77, 1.326)):
            _add_dorsal_spike(bm_jaw, Vector((tx_s * 0.030, ty_t, tz_t)), Vector((tx_s * 0.030, ty_t - 0.008, tz_t + 0.026)), 0.006, 0.006, 5)

    # Intense Molten-Amber Reptilian Eyes + Angry Sculpted Brow Ridges + Swept Cheek Frills + Gold-Collared S-Horns!
    for sx in (-1.0, 1.0):
        # Glowing molten-amber eye orb + vertical dark slit pupil
        bm_add_sphere(bm, 0.028, center=(sx * 0.080, -0.72, 1.408), scale=(0.66, 1.15, 0.80), subdivisions=2, mat_idx=3)
        bm_add_sphere(bm, 0.013, center=(sx * 0.095, -0.725, 1.408), scale=(0.45, 0.40, 1.28), subdivisions=1, mat_idx=6)
        # Fierce overhanging sculpted obsidian brow ridge above eye
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.052, -0.80, 1.425), 0.016, 0.015),
                ((sx * 0.088, -0.72, 1.450), 0.023, 0.019),
                ((sx * 0.104, -0.60, 1.456), 0.020, 0.017),
            ],
            segments=7,
            mat_idx=0,
        )
        # Raised nostril ridge
        bm_add_sphere(bm, 0.016, center=(sx * 0.034, -0.91, 1.398), scale=(0.8, 1.3, 0.9), subdivisions=1, mat_idx=0)
        # Antique royal-gold basal horn collar (reads regally from behind AND front!)
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.068, -0.57, 1.475), 0.044, 0.040),
                ((sx * 0.082, -0.50, 1.498), 0.040, 0.036),
            ],
            segments=9,
            mat_idx=2,
        )
        # Iconic Swept-Back S-Curved Obsidian Horns (graceful predator silhouette from behind!)
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.068, -0.56, 1.475), 0.038, 0.034),
                ((sx * 0.112, -0.36, 1.545), 0.031, 0.028),
                ((sx * 0.142, -0.14, 1.635), 0.021, 0.019),
                ((sx * 0.152, 0.00, 1.790), 0.007, 0.007),
            ],
            segments=9,
            mat_idx=5,
        )
        # 3 Sleek swept-back angular obsidian cheek-frill blades hugging jaw contour (not poking sideways!)
        for fz, fy, flen, fx_out in ((1.41, -0.52, 0.17, 0.036), (1.36, -0.52, 0.15, 0.032), (1.31, -0.54, 0.12, 0.026)):
            b_pt = Vector((sx * 0.086, fy, fz))
            t_pt = b_pt + Vector((sx * fx_out, flen, 0.042))
            _add_elliptic_tube(bm, [(tuple(b_pt), 0.016, 0.014), (tuple(b_pt.lerp(t_pt, 0.55)), 0.011, 0.009), (tuple(t_pt), 0.003, 0.003)], segments=6, mat_idx=5)

    # 4. Sculpted Dorsal Spine Ridge Fins along Slender S-Neck, Lower Back & 4-Segment Tail!
    #    (Intentionally pauses cleanly over rider's saddle zone `y = -0.16..0.06` so no fin pokes through the rider!)
    dorsal_spikes = [
        # Slender nape & upper S-neck royal-gold tipped crest (looks regal from player POV!)
        ((0.0, -0.44, 1.36), (0.0, -0.32, 1.45), 0.015, 0.026, 2),
        ((0.0, -0.40, 1.24), (0.0, -0.28, 1.33), 0.015, 0.026, 2),
        ((0.0, -0.38, 1.12), (0.0, -0.26, 1.20), 0.015, 0.026, 5),
        ((0.0, -0.37, 1.00), (0.0, -0.25, 1.08), 0.016, 0.028, 5),
        ((0.0, -0.32, 0.90), (0.0, -0.20, 0.98), 0.017, 0.030, 5),
        # Saddle zone (-0.16..0.06) left sleek & clear for the rider!
        # Powerful dorsal tail crests sweeping behind rider toward golden spearhead!
        ((0.0, 0.14, 0.84), (0.0, 0.25, 0.94), 0.019, 0.034, 5),
        ((0.0, 0.34, 0.83), (0.0, 0.45, 0.93), 0.019, 0.034, 5),
        ((0.0, 0.56, 0.74), (0.0, 0.67, 0.84), 0.017, 0.032, 5),
        ((0.0, 0.82, 0.62), (0.0, 0.93, 0.71), 0.015, 0.028, 5),
        ((0.0, 1.08, 0.52), (0.0, 1.19, 0.61), 0.013, 0.025, 5),
        ((0.0, 1.34, 0.49), (0.0, 1.44, 0.58), 0.012, 0.022, 2),
        ((0.0, 1.58, 0.55), (0.0, 1.67, 0.64), 0.010, 0.019, 2),
    ]
    for b_p, t_p, bw, bl, mi in dorsal_spikes:
        _add_dorsal_spike(bm, Vector(b_p), Vector(t_p), bw, bl, mi)

    # 5. Crisp Un-Subsurfed Burnished Royal-Gold Tail Spearhead Blade + Beveled Forehead Diamond Crest!
    bm_crests = bmesh.new()
    tail_base = Vector((0.0, 1.76, 0.62))
    tail_mid = Vector((0.0, 2.06, 0.76))
    tail_tip = Vector((0.0, 2.44, 0.96))
    v_b = bm_crests.verts.new(tail_base)
    v_t = bm_crests.verts.new(tail_tip)
    v_l = bm_crests.verts.new(tail_mid + Vector((0.18, -0.04, 0.02)))
    v_r = bm_crests.verts.new(tail_mid + Vector((-0.18, -0.04, 0.02)))
    v_u = bm_crests.verts.new(tail_mid + Vector((0.0, -0.03, 0.046)))
    v_d = bm_crests.verts.new(tail_mid + Vector((0.0, -0.03, -0.040)))
    for tri_f in (
        (v_b, v_u, v_l), (v_b, v_r, v_u), (v_u, v_t, v_l), (v_u, v_r, v_t),
        (v_b, v_l, v_d), (v_b, v_d, v_r), (v_d, v_l, v_t), (v_d, v_t, v_r),
    ):
        f = bm_crests.faces.new(tri_f)
        f.material_index = 2
        f.smooth = False
    for sx in (-1.0, 1.0):
        _add_dorsal_spike(bm_crests, tail_base + Vector((sx * 0.03, 0.08, 0.03)), tail_mid + Vector((sx * 0.20, -0.10, -0.02)), 0.017, 0.034, 2)

    # Sculpted Beveled Multi-Faceted Royal-Gold Forehead Diamond Crest (flush on brow, razor crisp!)
    cr_c = Vector((0.0, -0.68, 1.498))
    cr_rot = Euler((-0.34, 0.0, 0.0), "XYZ").to_matrix()
    vc_f = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.088, 0.002))))
    vc_b = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, 0.095, 0.004))))
    vc_l = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.042, -0.005, -0.002))))
    vc_r = bm_crests.verts.new(cr_c + (cr_rot @ Vector((-0.042, -0.005, -0.002))))
    vc_u = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.002, 0.024))))
    vc_d = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.002, -0.016))))
    for tri_c_f in (
        (vc_f, vc_u, vc_l), (vc_f, vc_r, vc_u), (vc_u, vc_b, vc_l), (vc_u, vc_r, vc_b),
        (vc_f, vc_l, vc_d), (vc_f, vc_d, vc_r), (vc_d, vc_l, vc_b), (vc_d, vc_b, vc_r),
    ):
        f = bm_crests.faces.new(tri_c_f)
        f.material_index = 2
        f.smooth = False

    # 6. Heroic Multi-Joint Bat-Like Wings (Left +X and Right -X)
    _add_dragon_wing_side(bm, 1.0, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)
    _add_dragon_wing_side(bm, -1.0, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)

    # 7. Four Muscular Digitigrade Legs with Broad Grounded Claws
    for sx in (1.0, -1.0):
        _add_dragon_leg(bm, sx, is_front=True, m_obsidian=0, m_claw=5)
        _add_dragon_leg(bm, sx, is_front=False, m_obsidian=0, m_claw=5)

    obj = make_mesh_object("dragon_golden_mesh", bm, col, mat=mat_list)
    # Finer obsidian scale UV density (2.7 vs 1.25) so scales read crisp & authentic even from rider POV!
    uv_box_project(obj, 2.7)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    jaw_obj = make_mesh_object("dragon_jaw_mesh", bm_jaw, col, mat=mat_list)
    uv_box_project(jaw_obj, 2.7)
    sub_j = jaw_obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub_j.levels = 1
    sub_j.render_levels = 1
    tri_j = jaw_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_j.quad_method = "BEAUTY"
    bake_all_modifiers(jaw_obj)
    for p in jaw_obj.data.polygons:
        p.use_smooth = True

    crest_obj = make_mesh_object("dragon_crests_mesh", bm_crests, col, mat=mat_list)
    uv_box_project(crest_obj, 2.0)
    tri_c = crest_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_c.quad_method = "BEAUTY"
    bake_all_modifiers(crest_obj)

    bake_collection_vertex_ao(col, samples=16, max_dist=0.85, min_ao=0.52, ground_contact_height=0.0, ground_contact_strength=0.0, apply_mods=False)

    # -----------------------------------------------------------------------
    # 8. Future-Ready 37-Bone Articulated Dragon Armature (`DragonRig`)!
    #    - 9 Axial: Root -> Pelvis -> Spine -> Chest -> Neck1 -> Neck2 -> Neck3 -> Head -> Jaw
    #    - 4 Tail:  Tail1 -> Tail2 -> Tail3 -> Tail4
    #    - 12 Wing: WingShoulder -> WingInner -> WingOuter -> WingTip + WingFinger2 + WingFinger3 (x L/R)
    #    - 12 Leg:  LegF -> LegFLow -> LegFPaw, LegB -> LegBLow -> LegBPaw (x L/R)
    #    Preserves exact `Chest` bone name for `Village3DDragon.gd` saddle tracking!
    # -----------------------------------------------------------------------
    bones = [
        {"name": "Root", "head": (0.0, 0.04, 0.70), "tail": (0.0, -0.18, 0.72), "parent": None},
        {"name": "Pelvis", "head": (0.0, 0.08, 0.69), "tail": (0.0, 0.48, 0.64), "parent": "Root"},
        {"name": "Spine", "head": (0.0, 0.06, 0.69), "tail": (0.0, -0.10, 0.72), "parent": "Root"},
        {"name": "Chest", "head": (0.0, -0.10, 0.72), "tail": (0.0, -0.36, 0.80), "parent": "Spine"},
        {"name": "Neck1", "head": (0.0, -0.36, 0.80), "tail": (0.0, -0.44, 0.99), "parent": "Chest"},
        {"name": "Neck2", "head": (0.0, -0.44, 0.99), "tail": (0.0, -0.46, 1.18), "parent": "Neck1"},
        {"name": "Neck3", "head": (0.0, -0.46, 1.18), "tail": (0.0, -0.53, 1.38), "parent": "Neck2"},
        {"name": "Head", "head": (0.0, -0.53, 1.38), "tail": (0.0, -0.98, 1.38), "parent": "Neck3"},
        {"name": "Jaw", "head": (0.0, -0.61, 1.31), "tail": (0.0, -0.95, 1.30), "parent": "Head"},
        {"name": "Tail1", "head": (0.0, 0.48, 0.64), "tail": (0.0, 0.88, 0.52), "parent": "Pelvis"},
        {"name": "Tail2", "head": (0.0, 0.88, 0.52), "tail": (0.0, 1.28, 0.45), "parent": "Tail1"},
        {"name": "Tail3", "head": (0.0, 1.28, 0.45), "tail": (0.0, 1.68, 0.58), "parent": "Tail2"},
        {"name": "Tail4", "head": (0.0, 1.68, 0.58), "tail": (0.0, 2.38, 0.94), "parent": "Tail3"},
    ]
    for tag, sx in (("L", 1.0), ("R", -1.0)):
        bones.extend(
            [
                # 6-bone articulated bat-wing chain (shoulder -> inner -> outer -> tip + 2 independent spread fingers!)
                {"name": f"WingShoulder{tag}", "head": (sx * 0.14, -0.12, 0.83), "tail": (sx * 0.34, -0.02, 0.91), "parent": "Chest"},
                {"name": f"WingInner{tag}", "head": (sx * 0.34, -0.02, 0.91), "tail": (sx * 0.74, -0.17, 1.32), "parent": f"WingShoulder{tag}"},
                {"name": f"WingOuter{tag}", "head": (sx * 0.74, -0.17, 1.32), "tail": (sx * 1.48, -0.14, 1.76), "parent": f"WingInner{tag}"},
                {"name": f"WingTip{tag}", "head": (sx * 1.48, -0.14, 1.76), "tail": (sx * 2.04, 0.02, 1.86), "parent": f"WingOuter{tag}"},
                {"name": f"WingFinger2{tag}", "head": (sx * 0.74, -0.17, 1.32), "tail": (sx * 1.62, 0.38, 0.88), "parent": f"WingOuter{tag}"},
                {"name": f"WingFinger3{tag}", "head": (sx * 0.74, -0.17, 1.32), "tail": (sx * 1.22, 0.46, 0.58), "parent": f"WingOuter{tag}"},
                # 3-joint articulated digitigrade legs (Upper -> Lower -> Articulated Paw!)
                {"name": f"LegF{tag}", "head": (sx * 0.21, -0.22, 0.64), "tail": (sx * 0.25, -0.10, 0.40), "parent": "Chest"},
                {"name": f"LegFLow{tag}", "head": (sx * 0.25, -0.10, 0.40), "tail": (sx * 0.24, -0.21, 0.14), "parent": f"LegF{tag}"},
                {"name": f"LegFPaw{tag}", "head": (sx * 0.24, -0.21, 0.14), "tail": (sx * 0.24, -0.44, 0.03), "parent": f"LegFLow{tag}"},
                {"name": f"LegB{tag}", "head": (sx * 0.20, 0.34, 0.66), "tail": (sx * 0.25, 0.20, 0.44), "parent": "Pelvis"},
                {"name": f"LegBLow{tag}", "head": (sx * 0.25, 0.20, 0.44), "tail": (sx * 0.23, 0.34, 0.14), "parent": f"LegB{tag}"},
                {"name": f"LegBPaw{tag}", "head": (sx * 0.23, 0.34, 0.14), "tail": (sx * 0.23, 0.10, 0.03), "parent": f"LegBLow{tag}"},
            ]
        )

    arm_obj = create_armature_object("DragonRig", bones, col)

    # Smooth anatomical skinning capsules for the full 37-bone hierarchy!
    capsules: list[dict] = [
        {"bone": "Spine", "a": (0.0, 0.10, 0.68), "b": (0.0, -0.08, 0.71), "radius": 0.19, "falloff": 0.14, "weight_mul": 1.15},
        {"bone": "Chest", "a": (0.0, -0.35, 0.75), "b": (0.0, -0.08, 0.72), "radius": 0.22, "falloff": 0.15, "weight_mul": 1.30},
        {"bone": "Pelvis", "a": (0.0, 0.14, 0.68), "b": (0.0, 0.48, 0.64), "radius": 0.19, "falloff": 0.15, "weight_mul": 1.20},
        {"bone": "Neck1", "a": (0.0, -0.37, 0.82), "b": (0.0, -0.44, 0.99), "radius": 0.11, "falloff": 0.09, "weight_mul": 1.25},
        {"bone": "Neck2", "a": (0.0, -0.44, 0.99), "b": (0.0, -0.46, 1.18), "radius": 0.095, "falloff": 0.08, "weight_mul": 1.25},
        {"bone": "Neck3", "a": (0.0, -0.46, 1.18), "b": (0.0, -0.52, 1.36), "radius": 0.095, "falloff": 0.08, "weight_mul": 1.30},
        {"bone": "Head", "a": (0.0, -0.53, 1.40), "b": (0.0, -1.00, 1.38), "radius": 0.18, "falloff": 0.14, "weight_mul": 1.65, "z_min": 1.32},
        {"bone": "Jaw", "a": (0.0, -0.61, 1.30), "b": (0.0, -0.96, 1.29), "radius": 0.07, "falloff": 0.05, "weight_mul": 1.50, "z_max": 1.33},
        {"bone": "Tail1", "a": (0.0, 0.50, 0.63), "b": (0.0, 0.88, 0.52), "radius": 0.13, "falloff": 0.11, "weight_mul": 1.25},
        {"bone": "Tail2", "a": (0.0, 0.88, 0.52), "b": (0.0, 1.28, 0.45), "radius": 0.10, "falloff": 0.10, "weight_mul": 1.30},
        {"bone": "Tail3", "a": (0.0, 1.28, 0.45), "b": (0.0, 1.68, 0.58), "radius": 0.09, "falloff": 0.09, "weight_mul": 1.35},
        {"bone": "Tail4", "a": (0.0, 1.68, 0.58), "b": (0.0, 2.40, 0.94), "radius": 0.16, "falloff": 0.15, "weight_mul": 1.55},
    ]
    for tag, sx in (("L", 1.0), ("R", -1.0)):
        capsules.extend(
            [
                {"bone": f"WingShoulder{tag}", "a": (sx * 0.16, -0.11, 0.84), "b": (sx * 0.36, 0.00, 0.92), "radius": 0.18, "falloff": 0.14, "side": tag, "weight_mul": 1.30, "z_min": 0.66},
                {"bone": f"WingInner{tag}", "a": (sx * 0.36, 0.00, 0.92), "b": (sx * 0.74, -0.16, 1.32), "radius": 0.22, "falloff": 0.18, "side": tag, "weight_mul": 1.40, "z_min": 0.64},
                {"bone": f"WingOuter{tag}", "a": (sx * 0.74, -0.16, 1.32), "b": (sx * 1.48, -0.14, 1.76), "radius": 0.32, "falloff": 0.24, "side": tag, "weight_mul": 1.55, "z_min": 0.48},
                {"bone": f"WingTip{tag}", "a": (sx * 1.48, -0.14, 1.76), "b": (sx * 2.04, 0.06, 1.70), "radius": 0.32, "falloff": 0.24, "side": tag, "weight_mul": 1.65, "z_min": 0.50},
                {"bone": f"WingFinger2{tag}", "a": (sx * 0.84, -0.04, 1.24), "b": (sx * 1.62, 0.38, 0.88), "radius": 0.28, "falloff": 0.22, "side": tag, "weight_mul": 1.55, "z_min": 0.44},
                {"bone": f"WingFinger3{tag}", "a": (sx * 0.78, 0.04, 1.14), "b": (sx * 1.22, 0.46, 0.58), "radius": 0.26, "falloff": 0.22, "side": tag, "weight_mul": 1.50, "z_min": 0.42},
                {"bone": f"LegF{tag}", "a": (sx * 0.21, -0.22, 0.62), "b": (sx * 0.25, -0.11, 0.40), "radius": 0.13, "falloff": 0.09, "side": tag, "z_max": 0.66, "weight_mul": 1.35},
                {"bone": f"LegFLow{tag}", "a": (sx * 0.25, -0.12, 0.38), "b": (sx * 0.24, -0.21, 0.14), "radius": 0.12, "falloff": 0.08, "side": tag, "z_max": 0.43, "weight_mul": 1.45},
                {"bone": f"LegFPaw{tag}", "a": (sx * 0.24, -0.22, 0.11), "b": (sx * 0.24, -0.46, 0.02), "radius": 0.15, "falloff": 0.09, "side": tag, "z_max": 0.16, "weight_mul": 1.65},
                {"bone": f"LegB{tag}", "a": (sx * 0.20, 0.34, 0.64), "b": (sx * 0.25, 0.21, 0.44), "radius": 0.14, "falloff": 0.09, "side": tag, "z_max": 0.68, "weight_mul": 1.35},
                {"bone": f"LegBLow{tag}", "a": (sx * 0.25, 0.24, 0.42), "b": (sx * 0.23, 0.34, 0.14), "radius": 0.13, "falloff": 0.08, "side": tag, "z_max": 0.46, "weight_mul": 1.45},
                {"bone": f"LegBPaw{tag}", "a": (sx * 0.23, 0.33, 0.11), "b": (sx * 0.23, 0.08, 0.02), "radius": 0.16, "falloff": 0.09, "side": tag, "z_max": 0.16, "weight_mul": 1.65},
            ]
        )

    def dragon_weight_rule(co: Vector, mi: int) -> dict[str, float] | None:
        # Strict crisp weighting for upper head, eyes, brow & full swept-back horns!
        if co.z > 1.335 and co.y < 0.08 and abs(co.x) < 0.26:
            return {"Head": 1.0}
        # Strict crisp weighting for distal whip tail & blade!
        if co.y > 1.70:
            return {"Tail4": 1.0}
        # Anchor innermost wing-membrane flank seam strictly to torso so folded wings NEVER pull across the spine!
        if mi == 4 and abs(co.x) <= 0.26:
            body_b = "Pelvis" if co.y > 0.14 else ("Spine" if co.y > -0.06 else "Chest")
            return {body_b: 1.0}
        # Smooth anatomical 6-bone bat-wing membrane & finger weighting (zero tearing, full finger spread/fold!)
        if abs(co.x) > 0.26 and co.z > 0.46:
            tag = "L" if co.x > 0 else "R"
            ax = abs(co.x)
            if ax <= 0.48:
                t = max(0.0, min(1.0, (ax - 0.26) / 0.22))
                body_b = "Pelvis" if co.y > 0.14 else ("Spine" if co.y > -0.06 else "Chest")
                return {f"WingShoulder{tag}": t, body_b: 1.0 - t}
            if ax <= 0.72:
                t = max(0.0, min(1.0, (ax - 0.44) / 0.26))
                return {f"WingInner{tag}": t, f"WingShoulder{tag}": 1.0 - t}
            # Beyond wrist knuckle (ax > 0.72): smoothly blend across Leading Spar (`WingOuter`/`WingTip`) & Finger2/Finger3!
            if ax >= 1.48:
                t_tip = max(0.0, min(1.0, (ax - 1.44) / 0.28))
                if co.z < 1.20:
                    return {f"WingFinger2{tag}": 0.65, f"WingOuter{tag}": 0.35}
                return {f"WingTip{tag}": t_tip, f"WingOuter{tag}": 1.0 - t_tip}
            # Mid-outer membrane: leading high chord -> WingOuter, mid chord -> WingFinger2, trailing flank chord -> WingFinger3
            if co.y > 0.20 and co.z < 1.02:
                w3 = max(0.0, min(1.0, (co.y - 0.18) / 0.22))
                return {f"WingFinger3{tag}": w3, f"WingFinger2{tag}": 1.0 - w3}
            if co.z < 1.32 and co.y > -0.02:
                w2 = max(0.0, min(1.0, (1.32 - co.z) / 0.30))
                return {f"WingFinger2{tag}": w2, f"WingOuter{tag}": 1.0 - w2}
            t_out = max(0.0, min(1.0, (ax - 0.70) / 0.22))
            return {f"WingOuter{tag}": t_out, f"WingInner{tag}": 1.0 - t_out}
        return None

    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, custom_vertex_rule=dragon_weight_rule)
    assign_smooth_bone_weights(jaw_obj, arm_obj, capsules, max_influences=1, custom_vertex_rule=lambda co, mi: {"Jaw": 1.0})
    assign_smooth_bone_weights(crest_obj, arm_obj, capsules, max_influences=1, custom_vertex_rule=lambda co, mi: {"Tail4": 1.0} if co.y > 0.5 else {"Head": 1.0})

    # -----------------------------------------------------------------------
    # 9. Seven Fluid 37-Bone Multi-Joint NLA Animations!
    #    (+X Left, -Y Forward, +Z Up: Left Wing +ry = DOWNSTROKE, -ry = UPSTROKE;
    #     Right Wing -ry = DOWNSTROKE, +ry = UPSTROKE; Jaw +rx = OPEN DOWN!)
    # -----------------------------------------------------------------------

    def _set_wing_pair(
        arm: bpy.types.Object,
        sh_rx: float, sh_ry: float, sh_rz: float,
        in_rx: float, in_ry: float, in_rz: float,
        out_rx: float, out_ry: float, out_rz: float,
        tip_ry: float,
        f2_rz: float, f3_rz: float,
    ) -> None:
        set_bone_char_rot(arm, "WingShoulderL", rx_deg=sh_rx, ry_deg=sh_ry, rz_deg=sh_rz)
        set_bone_char_rot(arm, "WingInnerL", rx_deg=in_rx, ry_deg=in_ry, rz_deg=in_rz)
        set_bone_char_rot(arm, "WingOuterL", rx_deg=out_rx, ry_deg=out_ry, rz_deg=out_rz)
        set_bone_char_rot(arm, "WingTipL", ry_deg=tip_ry)
        set_bone_char_rot(arm, "WingFinger2L", rz_deg=f2_rz)
        set_bone_char_rot(arm, "WingFinger3L", rz_deg=f3_rz)

        set_bone_char_rot(arm, "WingShoulderR", rx_deg=sh_rx, ry_deg=-sh_ry, rz_deg=-sh_rz)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=in_rx, ry_deg=-in_ry, rz_deg=-in_rz)
        set_bone_char_rot(arm, "WingOuterR", rx_deg=out_rx, ry_deg=-out_ry, rz_deg=-out_rz)
        set_bone_char_rot(arm, "WingTipR", ry_deg=-tip_ry)
        set_bone_char_rot(arm, "WingFinger2R", rz_deg=-f2_rz)
        set_bone_char_rot(arm, "WingFinger3R", rz_deg=-f3_rz)

    # 1) FLY HOVER (0.93s loop = 28 frames): Powerful figure-8 wingbeat with articulated finger-fan & 4-bone whip tail!
    def pose_fly_hover(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        bob_z = -0.10 * math.sin(a - 0.55)
        pitch_body = -11.0 + 6.0 * math.sin(a - 0.3)
        set_bone_char_loc(arm, "Root", dz=bob_z)
        set_bone_char_rot(arm, "Root", rx_deg=pitch_body)
        set_bone_char_rot(arm, "Spine", rx_deg=2.5 * c)
        set_bone_char_rot(arm, "Chest", rx_deg=3.5 * c)
        set_bone_char_rot(arm, "Pelvis", rx_deg=6.0 - 4.0 * s)

        # Graceful 3-segment counter-stabilizing S-neck!
        set_bone_char_rot(arm, "Neck1", rx_deg=8.0 - 4.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-4.0 + 3.5 * math.sin(a - 0.4))
        set_bone_char_rot(arm, "Neck3", rx_deg=-3.0 + 2.5 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Head", rx_deg=7.0 - 3.5 * math.sin(a - 1.0), rz_deg=4.0 * math.sin(a * 0.5))
        set_bone_char_rot(arm, "Jaw", rx_deg=3.0 + 2.5 * max(0.0, s))

        # 6-bone articulated figure-8 wing stroke (Shoulder -> Inner -> Outer -> Tip + Finger fan/fold!)
        _set_wing_pair(
            arm,
            sh_rx=4.0 * c, sh_ry=12.0 * s + 2.0, sh_rz=-6.0 * c,
            in_rx=8.0 * c, in_ry=26.0 * s + 4.0, in_rz=-10.0 * c,
            out_rx=5.0 * s, out_ry=28.0 * math.sin(a - 0.95) + 10.0, out_rz=-8.0 * math.sin(a - 0.85),
            tip_ry=16.0 * math.sin(a - 1.55),
            f2_rz=-10.0 * s, f3_rz=-14.0 * s,
        )

        # 4-segment propagating whip tail!
        set_bone_char_rot(arm, "Tail1", rx_deg=10.0 + 8.0 * math.sin(a - 0.4), rz_deg=7.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=7.0 + 10.0 * math.sin(a - 1.0), rz_deg=10.0 * math.sin(a - 0.7))
        set_bone_char_rot(arm, "Tail3", rx_deg=5.0 + 11.0 * math.sin(a - 1.6), rz_deg=13.0 * math.sin(a - 1.4))
        set_bone_char_rot(arm, "Tail4", rx_deg=3.0 + 12.0 * math.sin(a - 2.2), rz_deg=16.0 * math.sin(a - 2.1))

        # Natural hawk-tucked flight legs + curled talons
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=26.0 + 5.0 * s)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=32.0 + 4.0 * c)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=22.0 + 4.0 * s)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=38.0 + 6.0 * c)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=26.0 + 5.0 * s)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=24.0 + 4.0 * c)

    bake_nla_action(arm_obj, "FlyHover", 28, pose_fly_hover, fps=30, loop=True, step=2)

    # 2) FLY FAST (0.73s loop = 22 frames): Streamlined aerodynamic surge, extended S-neck, swept wings!
    def pose_fly_fast(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.08 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Root", rx_deg=12.0 + 4.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=2.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=18.0 - 3.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=12.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=8.0)
        set_bone_char_rot(arm, "Head", rx_deg=-26.0 + 3.0 * s)
        _set_wing_pair(
            arm,
            sh_rx=5.0 * c, sh_ry=14.0 * s + 3.0, sh_rz=6.0 - 4.0 * c,
            in_rx=10.0 * c, in_ry=30.0 * s + 6.0, in_rz=10.0 - 8.0 * c,
            out_rx=4.0 * s, out_ry=32.0 * math.sin(a - 1.0) + 12.0, out_rz=10.0,
            tip_ry=18.0 * math.sin(a - 1.6),
            f2_rz=-8.0 * s + 6.0, f3_rz=-10.0 * s + 8.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-5.0 + 6.0 * math.sin(a - 0.4), rz_deg=8.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=-3.0 + 8.0 * math.sin(a - 1.0), rz_deg=11.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 10.0 * math.sin(a - 1.6), rz_deg=14.0 * math.sin(a - 1.5))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 11.0 * math.sin(a - 2.2), rz_deg=17.0 * math.sin(a - 2.1))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=42.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=48.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=32.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=54.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=38.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=34.0)

    bake_nla_action(arm_obj, "FlyFast", 22, pose_fly_fast, fps=30, loop=True, step=1)

    # 3) FLAME BREATH (0.60s one-shot = 18 frames): Reared chest, arched S-neck, swept wings, WIDE-OPEN roaring Jaw!
    def pose_flame_breath(arm: bpy.types.Object, p: float) -> None:
        if p < 0.25:
            t = p / 0.25
            inhale = math.sin(t * math.pi * 0.5)
            fire = 0.0
        elif p < 0.80:
            inhale = max(0.0, 1.0 - (p - 0.25) * 4.0)
            fire = 1.0
        else:
            t = (p - 0.80) / 0.20
            inhale = 0.0
            fire = 1.0 - t
        tremor = math.sin(p * math.tau * 5.0) * 2.5 * fire
        set_bone_char_loc(arm, "Root", dy=0.10 * fire, dz=0.06 * inhale)
        set_bone_char_rot(arm, "Root", rx_deg=-16.0 * inhale - 8.0 * fire)
        set_bone_char_rot(arm, "Spine", rx_deg=-6.0 * inhale + 4.0 * fire)
        set_bone_char_rot(arm, "Neck1", rx_deg=-10.0 * inhale + 16.0 * fire)
        set_bone_char_rot(arm, "Neck2", rx_deg=-8.0 * inhale + 10.0 * fire)
        set_bone_char_rot(arm, "Neck3", rx_deg=-6.0 * inhale + 8.0 * fire)
        set_bone_char_rot(arm, "Head", rx_deg=-10.0 * fire + tremor)
        set_bone_char_rot(arm, "Jaw", rx_deg=12.0 * inhale + 48.0 * fire + tremor)
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-8.0 * inhale - 5.0 * fire, sh_rz=10.0 * fire,
            in_rx=0.0, in_ry=-18.0 * inhale - 10.0 * fire, in_rz=18.0 * fire,
            out_rx=0.0, out_ry=-10.0 * fire, out_rz=12.0 * fire,
            tip_ry=-6.0 * fire,
            f2_rz=-8.0 * fire, f3_rz=-10.0 * fire,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=12.0 * fire)
        set_bone_char_rot(arm, "Tail2", rx_deg=10.0 * fire)
        set_bone_char_rot(arm, "Tail3", rx_deg=8.0 * fire)
        set_bone_char_rot(arm, "Tail4", rx_deg=8.0 * fire)
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=16.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=16.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=14.0)

    bake_nla_action(arm_obj, "FlameBreath", 18, pose_flame_breath, fps=30, loop=False, step=1)

    # 4) GROUND IDLE (2.4s loop = 72 frames): Proud quadrupedal stance, sleek folded mantle wings & curious look!
    def pose_ground_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        br = math.sin(a * 2.0)
        look = math.sin(a)
        set_bone_char_loc(arm, "Root", dz=0.012 * br)
        set_bone_char_rot(arm, "Spine", rx_deg=-1.5 * br)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.0 * br)
        set_bone_char_rot(arm, "Neck1", rx_deg=2.5 * br, rz_deg=6.0 * look)
        set_bone_char_rot(arm, "Neck2", rx_deg=-2.0 * br, rz_deg=5.0 * look)
        set_bone_char_rot(arm, "Neck3", rx_deg=-1.5 * br, rz_deg=5.0 * look)
        set_bone_char_rot(arm, "Head", rx_deg=2.5 * br, ry_deg=4.5 * look, rz_deg=10.0 * look)
        set_bone_char_rot(arm, "Jaw", rx_deg=2.0 + 2.0 * max(0.0, br))
        # Regally mantled folded wings framed OUTSIDE the flanks & saddle (ZERO clipping or membrane twist over spine!)
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-14.0 + 1.0 * br, sh_rz=10.0,
            in_rx=2.0, in_ry=-8.0 + 1.5 * br, in_rz=14.0,
            out_rx=0.0, out_ry=32.0 + 2.5 * br, out_rz=12.0,
            tip_ry=14.0,
            f2_rz=-4.0, f3_rz=-4.0,
        )
        set_bone_char_rot(arm, "Tail1", rz_deg=9.0 * look)
        set_bone_char_rot(arm, "Tail2", rz_deg=12.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=15.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=18.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundIdle", 72, pose_ground_idle, fps=30, loop=True, step=4)

    # 5) GROUND WALK (0.87s loop = 26 frames): Fluid quadrupedal feline-drake diagonal trot on 3-joint pawed legs!
    def pose_ground_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        bob = -0.028 * math.cos(a * 2.0)
        set_bone_char_loc(arm, "Root", dx=0.018 * s, dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=2.5 * math.cos(a * 2.0), ry_deg=2.5 * s, rz_deg=-4.5 * s)
        set_bone_char_rot(arm, "Spine", rz_deg=3.5 * s)
        set_bone_char_rot(arm, "Chest", rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Pelvis", rz_deg=-5.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=5.0 + 3.5 * math.cos(a * 2.0), rz_deg=-3.5 * s)
        set_bone_char_rot(arm, "Neck2", rx_deg=-3.0 - 2.5 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Neck3", rx_deg=-2.0)
        set_bone_char_rot(arm, "Head", rx_deg=-2.0, rz_deg=-2.5 * s)

        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegBR", "LegBLowR", "LegBPawR", a + 0.35),
            ("LegFR", "LegFLowR", "LegFPawR", a + math.pi),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi + 0.35),
        ):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-25.0 * sp)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 42.0 + 6.0)
            set_bone_char_rot(arm, paw_name, rx_deg=18.0 * max(0.0, cp) - 8.0 * max(0.0, sp))

        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-12.0 + 2.0 * math.sin(a * 2.0 - 0.3), sh_rz=9.0,
            in_rx=2.0, in_ry=-6.0 + 4.0 * math.sin(a * 2.0 - 0.6), in_rz=12.0,
            out_rx=0.0, out_ry=28.0 + 4.5 * math.sin(a * 2.0 - 1.0), out_rz=10.0,
            tip_ry=12.0,
            f2_rz=-3.0, f3_rz=-3.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0, rz_deg=10.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=13.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=16.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=19.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundWalk", 26, pose_ground_walk, fps=30, loop=True, step=2)

    # 6) GROUND RUN (0.60s loop = 18 frames): Energetic bounding quadrupedal gallop for mounted riding!
    def pose_ground_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        bob = 0.080 * s + 0.035
        set_bone_char_loc(arm, "Root", dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=6.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=-3.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-4.5 * s)
        set_bone_char_rot(arm, "Pelvis", rx_deg=7.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=11.0 - 4.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-6.0 + 3.0 * c)
        set_bone_char_rot(arm, "Neck3", rx_deg=-4.0 + 2.0 * c)
        set_bone_char_rot(arm, "Head", rx_deg=-5.0)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegFR", "LegFLowR", "LegFPawR", a + 0.25),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi),
            ("LegBR", "LegBLowR", "LegBPawR", a + math.pi + 0.25),
        ):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-40.0 * sp - 6.0)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 58.0 + 10.0)
            set_bone_char_rot(arm, paw_name, rx_deg=24.0 * max(0.0, cp) - 10.0 * max(0.0, sp))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-14.0 + 3.5 * s, sh_rz=8.0,
            in_rx=2.0, in_ry=-6.0 + 6.0 * s, in_rz=10.0,
            out_rx=0.0, out_ry=24.0 + 7.0 * c, out_rz=9.0,
            tip_ry=10.0,
            f2_rz=-4.0, f3_rz=-4.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-5.0 + 7.0 * s, rz_deg=7.0 * c)
        set_bone_char_rot(arm, "Tail2", rx_deg=-3.0 + 9.0 * math.sin(a - 0.6), rz_deg=10.0 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 10.0 * math.sin(a - 1.2), rz_deg=13.0 * math.sin(a - 1.0))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 11.0 * math.sin(a - 1.8), rz_deg=15.0 * math.sin(a - 1.6))

    bake_nla_action(arm_obj, "GroundRun", 18, pose_ground_run, fps=30, loop=True, step=1)

    # 7) FLY GLIDE (1.07s loop = 32 frames): Majestic soaring glide with outstretched wings & thermal float!
    def pose_fly_glide(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.05 * s)
        set_bone_char_rot(arm, "Root", rx_deg=6.0 + 2.5 * c)
        set_bone_char_rot(arm, "Neck1", rx_deg=14.0)
        set_bone_char_rot(arm, "Neck2", rx_deg=9.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=6.0)
        set_bone_char_rot(arm, "Head", rx_deg=-22.0 + 2.5 * s, rz_deg=3.0 * s)
        _set_wing_pair(
            arm,
            sh_rx=2.0, sh_ry=-2.0 + 2.0 * s, sh_rz=2.0,
            in_rx=3.0, in_ry=-4.0 + 4.0 * s, in_rz=3.0,
            out_rx=0.0, out_ry=3.0 + 5.0 * math.sin(a - 0.6), out_rz=5.0,
            tip_ry=4.0 * math.sin(a - 1.2),
            f2_rz=-4.0, f3_rz=-6.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0, rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=8.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=10.0 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=12.0 * math.sin(a - 1.8))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=38.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=46.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=30.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=50.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=36.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=30.0)

    bake_nla_action(arm_obj, "FlyGlide", 32, pose_fly_glide, fps=30, loop=True, step=2)

    return col


def _render_player_pov_back_shot(
    col: bpy.types.Collection,
    render_dir: str,
    filename: str,
    cam_pos: Vector,
    target_pos: Vector,
) -> None:
    """Render a dedicated player/rider rear-POV camera angle looking down the dragon's back, shoulders & sleek neck!"""
    studio = get_or_create_collection("_TempDragonBackPOV")
    world = bpy.data.worlds.get("StudioWorld") or bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = (0.46, 0.54, 0.64, 1.0)
        bg.inputs["Strength"].default_value = 0.90
    bpy.context.scene.world = world

    for lname, energy, lcol, rot_deg in (
        ("DKey", 3.6, (1.0, 0.92, 0.78), (44, 16, -32)),
        ("DFill", 1.5, (0.76, 0.86, 1.0), (54, -22, 138)),
        ("DRim", 2.0, (1.0, 0.88, 0.68), (28, 0, 18)),
    ):
        ld = bpy.data.lights.new(name=lname, type="SUN")
        ld.energy = energy
        ld.color = lcol
        lo = bpy.data.objects.new(lname, ld)
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        link_to_collection(lo, studio)

    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x = 768
    scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    cam_data = bpy.data.cameras.new("DragonBackPOVCam")
    cam_data.lens = 36.0
    cam_obj = bpy.data.objects.new("DragonBackPOVCam", cam_data)
    link_to_collection(cam_obj, studio)
    scene.camera = cam_obj

    cam_obj.location = cam_pos
    cam_obj.rotation_euler = (target_pos - cam_pos).normalized().to_track_quat("-Z", "Y").to_euler()
    os.makedirs(render_dir, exist_ok=True)
    scene.render.filepath = os.path.join(render_dir, filename)
    bpy.ops.render.render(write_still=True)

    for o in list(studio.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(studio)


def _render_dragon_qa(col: bpy.types.Collection, render_dir: str) -> None:
    """Render Rest (front, 3/4, rear player-POV), GroundIdle rear player-POV, FlyGlide rear player-POV, FlyHover & FlameBreath!"""
    arm_obj = next((o for o in col.objects if o.type == "ARMATURE"), None)
    if arm_obj and arm_obj.animation_data:
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = True
        arm_obj.animation_data.action = None
        arm_obj.data.pose_position = "REST"
        bpy.context.view_layer.update()

    # 1. Clean Rest pose (front, 3/4, AND rear player-POV!)
    setup_temp_studio_and_render(col, render_dir, "dragon_rest", views=["front", "iso_34"])
    _render_player_pov_back_shot(
        col, render_dir, "dragon_rest_back_pov.png",
        cam_pos=Vector((0.0, 2.85, 1.95)),
        target_pos=Vector((0.0, -0.35, 1.05)),
    )

    if arm_obj and arm_obj.animation_data:
        arm_obj.data.pose_position = "POSE"
        # 2. GroundIdle from behind at player POV (inspect folded wings, slender neck & saddle!)
        act_gi = bpy.data.actions.get("GroundIdle")
        if act_gi:
            arm_obj.animation_data.action = act_gi
            bpy.context.scene.frame_set(12)
            bpy.context.view_layer.update()
            _render_player_pov_back_shot(
                col, render_dir, "dragon_ground_back_pov.png",
                cam_pos=Vector((0.18, 2.65, 1.85)),
                target_pos=Vector((0.0, -0.35, 1.02)),
            )

        # 3. FlyGlide from behind at player POV (airborne riding perspective!)
        act_fg = bpy.data.actions.get("FlyGlide")
        if act_fg:
            arm_obj.animation_data.action = act_fg
            bpy.context.scene.frame_set(8)
            bpy.context.view_layer.update()
            _render_player_pov_back_shot(
                col, render_dir, "dragon_fly_back_pov.png",
                cam_pos=Vector((0.0, 3.15, 2.05)),
                target_pos=Vector((0.0, -0.40, 1.05)),
            )

        # 4. Mid-FlyHover wing downstroke & upstroke!
        act_fly = bpy.data.actions.get("FlyHover")
        if act_fly:
            arm_obj.animation_data.action = act_fly
            bpy.context.scene.frame_set(7)
            bpy.context.view_layer.update()
            setup_temp_studio_and_render(col, render_dir, "dragon_fly_down", views=["iso_34"])
            bpy.context.scene.frame_set(21)
            bpy.context.view_layer.update()
            setup_temp_studio_and_render(col, render_dir, "dragon_fly_up", views=["iso_34"])

        # 5. FlameBreath roaring open jaw!
        act_fire = bpy.data.actions.get("FlameBreath")
        if act_fire:
            arm_obj.animation_data.action = act_fire
            bpy.context.scene.frame_set(9)
            bpy.context.view_layer.update()
            setup_temp_studio_and_render(col, render_dir, "dragon_flame_roar", views=["iso_34"])

        # Unmute all NLA tracks & clear active action before GLB export!
        arm_obj.animation_data.action = None
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = False
        bpy.context.scene.frame_set(0)
        for pb in arm_obj.pose.bones:
            pb.location = Vector((0.0, 0.0, 0.0))
            pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        bpy.context.view_layer.update()


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--render-dir", default=".tmp/renders/dragon_v4")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)
    mats = _create_dragon_materials(tex_paths)
    col = build_dragon_golden_rigged(mats)
    _render_dragon_qa(col, render_dir)
    metrics = export_rigged_collection_glb(col, os.path.join(out_dir, "dragon_golden_3d.glb"))
    print(f"[EXPORTED_RIGGED] {metrics}")


if __name__ == "__main__":
    main()
