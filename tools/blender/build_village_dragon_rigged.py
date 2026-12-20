"""Blender 4.5 sculpted, Armature-rigged, NLA-animated Golden Prophecy Dragon Builder.

Faithfully sculpts `dragon_golden_3d.glb` directly from `references/ref_dragon_evolved.jpg` (evolved from our
previous 3D model + canonical `assets/sprites/dragon_gold_s2_diag_down_0.png`):
  - Deep matte-satin obsidian-charcoal scales with muscular barrel chest, shoulders, haunches & S-curved neck
  - Layered ventral throat/chest chevron armor plates with subtle warm molten-amber ember seams tucked in grooves
  - Sculpted fierce horned drake head with swept cheek frills, angry brow ridges, glowing molten-amber eyes,
    ornate antique royal-gold forehead diamond crest & articulated lower `Jaw` bone!
  - Multi-joint bat-like wings (`WingInnerL/R` + `WingOuterL/R`) with muscular obsidian wing-arm, wrist thumb claw,
    burnished antique royal-gold leading edge spar & 4 curved gold finger ribs spanning scalloped leathery membranes
  - 3-segment sinuous tail (`Tail1` -> `Tail2` -> `Tail3`) with dorsal spines & ornate gold diamond/spearhead tail blade
  - Muscular digitigrade forelegs & hindlegs with 3-toed curved talons

Exports 4 fluid NLA animation clips natively to Godot 4.3 `AnimationPlayer`:
  - `FlyHover`    (powerful figure-8 inner+outer wing strokes, counter-bobbing chest, breathing neck, S-wave tail)
  - `FlyFast`     (streamlined fast forward thrust strokes, extended neck, tucked legs, sweeping tail)
  - `FlameBreath` (reared-up chest, swept-back wings, WIDE-OPEN articulated `Jaw` roaring flame!)
  - `GroundIdle`  (grounded quadrupedal heroic stance with semi-folded wings, breathing chest & curious head look)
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
        # High-relief matte-satin obsidian-slate overlapping scales (matches ref_dragon_evolved.jpg!)
        "obsidian": make_pbr_material(
            "Mat_Dragon_ObsidianHide",
            tex_paths["dragon_obsidian"],
            metallic=0.18,
            roughness=0.38,
            normal_strength=1.35,
        ),
        # Layered charcoal-slate ventral throat/chest armor plates with subtle forged leather/scale micro-relief
        "ventral_plate": make_pbr_material(
            "Mat_Dragon_VentralPlate",
            tex_paths["leather_boot_dark"],
            metallic=0.22,
            roughness=0.36,
            normal_strength=0.85,
        ),
        # Hammered antique burnished royal-gold metallic spars, forehead crest & tail spearhead
        "royal_gold": make_pbr_material(
            "Mat_Dragon_AntiqueGold",
            tex_paths["dragon_royal_gold"],
            metallic=0.86,
            roughness=0.26,
            normal_strength=0.95,
            emission_color=_srgb(0.88, 0.62, 0.16),
            emission_strength=0.08,
        ),
        # Subtle warm molten-amber ember seams & glowing reptilian eyes
        "ember_glow": make_pbr_material(
            "Mat_Dragon_EmberGlow",
            None,
            base_color=_srgb(1.0, 0.56, 0.10),
            roughness=0.18,
            emission_color=_srgb(1.0, 0.48, 0.06),
            emission_strength=1.55,
        ),
        # Veined dark charcoal-umber leathery bat-wing membrane (double-sided!)
        "wing_mem": make_pbr_material(
            "Mat_Dragon_WingLeather",
            tex_paths["dragon_wing_leather"],
            metallic=0.04,
            roughness=0.64,
            normal_strength=1.25,
            double_sided=True,
        ),
        # Forged dark slate-steel horns, dorsal ridges & curved talons
        "horn_claw": make_pbr_material(
            "Mat_Dragon_HornTalon",
            tex_paths["iron_dark"],
            metallic=0.34,
            roughness=0.34,
            normal_strength=0.75,
        ),
        # Dark slit pupil & mouth interior
        "mouth_dark": make_pbr_material(
            "Mat_Dragon_MouthDark",
            None,
            base_color=_srgb(0.11, 0.04, 0.04),
            roughness=0.42,
        ),
    }


def _add_shaped_loft(
    bm: bmesh.types.BMesh,
    rings_pts: list[list[tuple[float, float, float]]],
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    n_rings = len(rings_pts)
    n_seg = len(rings_pts[0])
    v_rings = [[bm.verts.new(p) for p in ring] for ring in rings_pts]
    for ri in range(n_rings - 1):
        r0, r1 = v_rings[ri], v_rings[ri + 1]
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
    if cap_start:
        c0 = sum((Vector(p) for p in rings_pts[0]), Vector()) / float(n_seg)
        vc = bm.verts.new(c0)
        for s in range(n_seg):
            sn = (s + 1) % n_seg
            f = bm.faces.new((v_rings[0][sn], v_rings[0][s], vc))
            f.material_index = mat_idx
            f.smooth = True
    if cap_end:
        c1 = sum((Vector(p) for p in rings_pts[-1]), Vector()) / float(n_seg)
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
    """Create a sleek swept-back sculpted reptilian spine ridge spike."""
    fwd = (tip - base)
    if fwd.length < 1e-5:
        return
    up = fwd.normalized()
    side = Vector((1.0, 0.0, 0.0))
    back = up.cross(side).normalized()
    v_l = bm.verts.new(base - side * base_w)
    v_r = bm.verts.new(base + side * base_w)
    v_f = bm.verts.new(base - back * base_l)
    v_b = bm.verts.new(base + back * base_l * 1.35)
    v_t = bm.verts.new(tip)
    for tri in ((v_f, v_r, v_t), (v_r, v_b, v_t), (v_b, v_l, v_t), (v_l, v_f, v_t)):
        f = bm.faces.new(tri)
        f.material_index = mat_idx
        f.smooth = False


def _add_dragon_wing_side(
    bm: bmesh.types.BMesh,
    sx: float,  # +1.0 Left (+X), -1.0 Right (-X)
    m_obsidian: int,
    m_gold: int,
    m_mem: int,
    m_claw: int,
) -> None:
    """Build one heroic scalloped bat-like dragon wing faithfully matching `references/ref_dragon_evolved.jpg`!

    Inner muscular obsidian wing-arm runs from shoulder `(±0.16, -0.14, 0.84)` -> elbow `(±0.44, 0.04, 0.96)`
    -> wrist knuckle `(±0.72, -0.16, 1.30)` with curved thumb claw.
    From wrist knuckle, antique royal-gold leading edge spar & 4 long curved gold finger ribs span a smooth
    subdivided double-sided leathery membrane with scalloped trailing arches!
    """
    sh = Vector((sx * 0.16, -0.12, 0.84))
    el = Vector((sx * 0.44, 0.06, 0.96))
    wr = Vector((sx * 0.72, -0.18, 1.30))

    # 1. Muscular obsidian inner wing arm (shoulder -> elbow -> wrist!)
    _add_elliptic_tube(
        bm,
        [
            (tuple(sh + Vector((-sx * 0.06, 0.0, -0.02))), 0.088, 0.082),
            (tuple(sh), 0.078, 0.072),
            (tuple(sh.lerp(el, 0.5)), 0.064, 0.058),
            (tuple(el), 0.056, 0.052),
            (tuple(el.lerp(wr, 0.5)), 0.050, 0.046),
            (tuple(wr), 0.052, 0.048),
        ],
        segments=10,
        mat_idx=m_obsidian,
    )
    # Prominent curved dark obsidian wing-thumb claw pointing up-forward from wrist knuckle!
    thumb_mid = wr + Vector((sx * 0.02, -0.06, 0.12))
    thumb_tip = wr + Vector((sx * 0.05, -0.09, 0.21))
    _add_elliptic_tube(
        bm,
        [(tuple(wr), 0.028, 0.026), (tuple(thumb_mid), 0.020, 0.018), (tuple(thumb_tip), 0.005, 0.005)],
        segments=7,
        mat_idx=m_claw,
    )

    # 2. Iconic Antique Royal-Gold Leading Edge Spar + 4 Long Gold Wing Finger Ribs (soaring heroic silhouette!)
    f0 = [  # Leading edge primary spar soaring high & sweeping back gracefully (ref_dragon_evolved.jpg!)
        wr,
        Vector((sx * 1.15, -0.24, 1.62)),
        Vector((sx * 1.60, -0.14, 1.82)),
        Vector((sx * 1.98, 0.02, 1.84)),
    ]
    f1 = [  # 2nd finger
        wr,
        Vector((sx * 1.18, -0.06, 1.40)),
        Vector((sx * 1.58, 0.08, 1.38)),
        Vector((sx * 1.86, 0.24, 1.32)),
    ]
    f2 = [  # 3rd finger
        wr,
        Vector((sx * 1.08, 0.08, 1.18)),
        Vector((sx * 1.40, 0.24, 1.04)),
        Vector((sx * 1.58, 0.36, 0.90)),
    ]
    f3 = [  # 4th finger (sweeping toward flank)
        wr,
        Vector((sx * 0.94, 0.16, 1.00)),
        Vector((sx * 1.12, 0.32, 0.78)),
        Vector((sx * 1.20, 0.44, 0.60)),
    ]
    # Flank attachment edge (running from shoulder back along ribcage to hip!)
    flank = [
        sh,
        Vector((sx * 0.34, 0.08, 0.82)),
        Vector((sx * 0.26, 0.22, 0.72)),
        Vector((sx * 0.20, 0.36, 0.66)),
    ]

    fingers = [
        (f0, (0.036, 0.030, 0.022, 0.010)),
        (f1, (0.024, 0.020, 0.015, 0.008)),
        (f2, (0.022, 0.018, 0.013, 0.007)),
        (f3, (0.020, 0.016, 0.012, 0.007)),
    ]
    for pts, rads in fingers:
        _add_elliptic_tube(
            bm,
            [(tuple(p), r, r * 0.86) for p, r in zip(pts, rads)],
            segments=8,
            mat_idx=m_gold,
        )
        # Sharp dark claw tip at the end of every gold wing finger!
        tip_dir = (pts[-1] - pts[-2]).normalized()
        _add_elliptic_tube(
            bm,
            [(tuple(pts[-1]), rads[-1], rads[-1]), (tuple(pts[-1] + tip_dir * 0.075), 0.003, 0.003)],
            segments=6,
            mat_idx=m_claw,
        )

    # 3. Subdivided Leathery Wing Membrane Webbing with Authentic Curved Scalloped Trailing Edges!
    def _build_scalloped_panel(edge_a: list[Vector], edge_b: list[Vector], scallop_in: float = 0.22) -> None:
        # 4 stations along fingers (0..3) x 4 spans across panel (0..3) with curved inward scallop at trailing edge!
        grid: list[list[bmesh.types.BMVert]] = []
        n_u = len(edge_a)
        n_v = 5
        for iu in range(n_u):
            t_u = iu / float(n_u - 1)
            pa, pb = edge_a[iu], edge_b[iu]
            row: list[bmesh.types.BMVert] = []
            for iv in range(n_v):
                t_v = iv / float(n_v - 1)
                p = pa.lerp(pb, t_v)
                # Arch smoothly inward toward wrist along trailing edge -> signature bat-wing scallop!
                arch = math.sin(t_v * math.pi)
                if iu == n_u - 1:
                    pull_to = wr.lerp(pa.lerp(pb, 0.5), 0.72)
                    p = p.lerp(pull_to, scallop_in * arch)
                elif iu == n_u - 2:
                    p = p + Vector((0.0, 0.0, 0.025 * arch))  # Subtle aerodynamic airfoil camber!
                row.append(bm.verts.new(p))
            grid.append(row)
        for iu in range(n_u - 1):
            for iv in range(n_v - 1):
                v00, v01 = grid[iu][iv], grid[iu][iv + 1]
                v11, v10 = grid[iu + 1][iv + 1], grid[iu + 1][iv]
                quad = (v00, v01, v11, v10) if sx > 0 else (v00, v10, v11, v01)
                f = bm.faces.new(quad)
                f.material_index = m_mem
                f.smooth = True

    _build_scalloped_panel(f0, f1, scallop_in=0.28)
    _build_scalloped_panel(f1, f2, scallop_in=0.30)
    _build_scalloped_panel(f2, f3, scallop_in=0.32)
    # Inner patagium membrane connecting 4th finger & elbow smoothly back to dragon's flank!
    inner_arm_edge = [wr, wr.lerp(el, 0.55), el, sh]
    _build_scalloped_panel(f3, flank, scallop_in=0.26)
    # Front shoulder-to-wrist propatagium web (makes wing base look deeply anatomical!)
    _build_scalloped_panel(inner_arm_edge, [wr, sh.lerp(wr, 0.55), sh.lerp(el, 0.5), sh], scallop_in=0.05)


def _add_dragon_leg(
    bm: bmesh.types.BMesh,
    sx: float,
    is_front: bool,
    m_obsidian: int,
    m_claw: int,
) -> None:
    """Build a muscular digitigrade dragon leg with 100% SEAMLESSLY CONNECTED webbed palm pad, 3 toes, dewclaw & talons!"""
    if is_front:
        hip = Vector((sx * 0.22, -0.22, 0.64))
        elbow = Vector((sx * 0.26, -0.10, 0.40))
        wrist = Vector((sx * 0.25, -0.21, 0.16))
        paw = Vector((sx * 0.25, -0.27, 0.055))
        # Continuous muscular foreleg running ALL THE WAY into the grounded foot pad (ZERO ankle-to-paw disconnect!)
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.05, 0.0, 0.10))), 0.132, 0.142),
                (tuple(hip), 0.122, 0.130),
                (tuple(hip.lerp(elbow, 0.55)), 0.094, 0.100),
                (tuple(elbow), 0.080, 0.086),
                (tuple(elbow.lerp(wrist, 0.55)), 0.072, 0.076),
                (tuple(wrist), 0.068, 0.070),
                (tuple(wrist.lerp(paw, 0.58)), 0.076, 0.074),
                (tuple(paw), 0.088, 0.056),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.078, 0.042),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )
    else:
        hip = Vector((sx * 0.21, 0.34, 0.66))
        knee = Vector((sx * 0.26, 0.20, 0.44))
        hock = Vector((sx * 0.24, 0.38, 0.24))
        paw = Vector((sx * 0.24, 0.30, 0.055))
        # Continuous powerful digitigrade hindleg running seamlessly into grounded foot pad!
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.05, 0.0, 0.08))), 0.148, 0.162),
                (tuple(hip), 0.138, 0.152),
                (tuple(knee), 0.102, 0.110),
                (tuple(hock), 0.074, 0.080),
                (tuple(hock.lerp(paw, 0.55)), 0.068, 0.072),
                (tuple(paw), 0.090, 0.058),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.080, 0.044),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )

    # Solid sculpted ankle-to-palm metatarsus bridge cushion engulfing the lower wrist & ALL 3 toe roots!
    bm_add_sphere(bm, 0.086, center=tuple(paw + Vector((0.0, -0.015, 0.022))), scale=(1.12, 1.38, 0.72), subdivisions=2, mat_idx=m_obsidian)

    # 3 chunky sculpted toes starting DEEP INSIDE the palm center so ZERO separation can ever occur under Subsurf or skinning!
    for toe_ang, toe_len in ((-0.42, 0.155), (0.0, 0.185), (0.42, 0.155)):
        tx = math.sin(toe_ang) * toe_len
        ty = -math.cos(toe_ang) * toe_len
        t_root = paw + Vector((tx * 0.05, 0.015, 0.012))  # Deep inside solid palm pad!
        t_knuc = paw + Vector((tx * 0.56, ty * 0.56, 0.002))
        t_end = paw + Vector((tx, ty, -0.018))
        c_root = t_knuc.lerp(t_end, 0.72)  # Claw starts INSIDE toe tip (zero floating talon gap!)
        c_tip = t_end + Vector((tx * 0.44, ty * 0.44, -0.024))
        _add_elliptic_tube(
            bm,
            [(tuple(t_root), 0.042, 0.036), (tuple(t_knuc), 0.032, 0.028), (tuple(t_end), 0.022, 0.019)],
            segments=8,
            mat_idx=m_obsidian,
        )
        _add_elliptic_tube(
            bm,
            [(tuple(c_root), 0.020, 0.020), (tuple(t_end), 0.017, 0.017), (tuple(c_tip), 0.004, 0.004)],
            segments=7,
            mat_idx=m_claw,
        )
    # Rear heel dewclaw spur anchored deeply inside back of ankle
    dew_root = paw + Vector((0.0, 0.030, 0.035))
    dew_tip = paw + Vector((0.0, 0.115, 0.010))
    _add_elliptic_tube(bm, [(tuple(dew_root), 0.022, 0.020), (tuple(dew_tip), 0.004, 0.004)], segments=6, mat_idx=m_claw)


def build_dragon_golden_rigged(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    """Build the sculpted, Armature-rigged, NLA-animated Obsidian-and-Gold Prophecy Dragon (`dragon_golden_3d.glb`)."""
    col = get_or_create_collection("col_dragon_golden_3d")
    # 0 obsidian, 1 ventral_plate, 2 royal_gold, 3 ember_glow, 4 wing_mem, 5 horn_claw, 6 mouth_dark
    mat_list = [
        mats["obsidian"], mats["ventral_plate"], mats["royal_gold"],
        mats["ember_glow"], mats["wing_mem"], mats["horn_claw"], mats["mouth_dark"],
    ]

    bm = bmesh.new()

    # -----------------------------------------------------------------------
    # 1. Sculpted Muscular Torso + S-Curved Neck + Flowing S-Curved Tail (ONE Continuous Spine!)
    # Facing -Y (exports to Godot +Z!)
    # -----------------------------------------------------------------------
    spine_stations = [
        # Tail tip -> Mid tail -> Thick tail root -> Pelvis -> Lean waist -> Deep muscular keel chest -> S-neck -> Skull base
        ((0.0, 1.72, 0.62), 0.024, 0.026),   # Tail tip
        ((0.0, 1.48, 0.48), 0.044, 0.048),   # Distal tail
        ((0.0, 1.18, 0.44), 0.070, 0.076),   # Mid tail
        ((0.0, 0.86, 0.52), 0.105, 0.115),   # Proximal tail
        ((0.0, 0.56, 0.62), 0.148, 0.158),   # Tail root
        ((0.0, 0.34, 0.68), 0.185, 0.190),   # Haunches / Pelvis
        ((0.0, 0.12, 0.69), 0.162, 0.172),   # Lean reptilian waist
        ((0.0, -0.10, 0.72), 0.215, 0.235),  # Deep muscular ribcage
        ((0.0, -0.28, 0.74), 0.228, 0.258),  # Heroic keel chest & shoulder girdle!
        ((0.0, -0.40, 0.86), 0.156, 0.178),  # Lower neck base
        ((0.0, -0.44, 1.04), 0.118, 0.132),  # Mid neck (graceful S-arch!)
        ((0.0, -0.42, 1.22), 0.102, 0.112),  # Upper neck curve
        ((0.0, -0.48, 1.32), 0.104, 0.102),  # Skull base / atlas
    ]
    _add_elliptic_tube(bm, spine_stations, segments=16, mat_idx=0)

    # 2. Layered Ventral Throat & Chest Chevron Armor Plates + Subtle Recessed Molten-Amber Ember Seams!
    # Faithfully captures the signature plated chest with glowing seams from ref_dragon_evolved.jpg!
    plate_specs = [
        # (y, z, width_x, height_z, tilt_x)
        (-0.49, 1.16, 0.072, 0.056, -0.22),
        (-0.52, 1.05, 0.088, 0.064, -0.12),
        (-0.54, 0.94, 0.112, 0.074, 0.08),
        (-0.52, 0.82, 0.142, 0.086, 0.28),
        (-0.46, 0.70, 0.164, 0.092, 0.54),
        (-0.36, 0.58, 0.168, 0.094, 0.86),
        (-0.22, 0.51, 0.152, 0.092, 1.18),
        (-0.06, 0.49, 0.132, 0.088, 1.38),
    ]
    for i, (py, pz, pw, ph, tilt) in enumerate(plate_specs):
        # Sculpted V-chevron armor plate hugging front of neck & chest
        bm_add_box(bm, (pw * 1.52, 0.052, ph), center=(0.0, py, pz), rot_euler=(tilt, 0.0, 0.0), mat_idx=1)
        # Subtle recessed thin molten-amber ember seam tucked right along the crease between chest plates!
        if 1 <= i <= 5:
            ey = py + 0.014 * math.sin(tilt) - 0.006
            ez = pz - ph * 0.48 * math.cos(tilt) - 0.006
            bm_add_box(bm, (pw * 1.18, 0.028, 0.008), center=(0.0, ey, ez), rot_euler=(tilt, 0.0, 0.0), mat_idx=3)

    # 3. Fierce Sculpted Horned Drake Head (Upper Cranium & Snout + Cleanly Separated Articulated Lower Jaw!)
    # Upper cranium -> brow -> bridge -> hooked snout tip (bottom stays cleanly above z = 1.275!)
    _add_elliptic_tube(
        bm,
        [
            ((0.0, -0.45, 1.36), 0.122, 0.098),  # Occiput / back skull
            ((0.0, -0.58, 1.37), 0.118, 0.094),  # Broad cheek / brow temples
            ((0.0, -0.71, 1.35), 0.084, 0.068),  # Mid snout bridge
            ((0.0, -0.84, 1.34), 0.066, 0.052),  # Nostril flare
            ((0.0, -0.93, 1.33), 0.044, 0.036),  # Hooked upper snout tip!
        ],
        segments=12,
        mat_idx=0,
    )
    # Sculpted dark palate/mouth roof interior
    bm_add_box(bm, (0.088, 0.24, 0.020), center=(0.0, -0.74, 1.298), mat_idx=6)

    # SEPARATE Articulated Lower Jaw Mesh (cleanly isolated from upper snout -> ZERO stretched strings when jaw roars open!)
    bm_jaw = bmesh.new()
    _add_elliptic_tube(
        bm_jaw,
        [
            ((0.0, -0.56, 1.255), 0.078, 0.042),  # Jaw hinge
            ((0.0, -0.70, 1.242), 0.062, 0.036),  # Mid mandible
            ((0.0, -0.83, 1.242), 0.046, 0.030),  # Chin
            ((0.0, -0.90, 1.258), 0.026, 0.020),  # Upturned drake chin tip!
        ],
        segments=10,
        mat_idx=0,
    )
    _add_dorsal_spike(bm_jaw, Vector((0.0, -0.80, 1.215)), Vector((0.0, -0.75, 1.155)), 0.018, 0.024, 5)
    # Crisp drake teeth lining the lower jaw!
    for tx_s in (-1.0, 1.0):
        for ty_t, tz_t in ((-0.84, 1.272), (-0.77, 1.268), (-0.70, 1.266)):
            _add_dorsal_spike(bm_jaw, Vector((tx_s * 0.034, ty_t, tz_t)), Vector((tx_s * 0.034, ty_t - 0.008, tz_t + 0.028)), 0.007, 0.007, 5)

    # Ornate Burnished Royal-Gold Forehead Diamond Crest (canonical focal emblem!)
    bm_add_box(bm, (0.062, 0.115, 0.032), center=(0.0, -0.60, 1.435), rot_euler=(-0.36, 0.0, 0.0), mat_idx=2)
    bm_add_box(bm, (0.034, 0.145, 0.026), center=(0.0, -0.62, 1.445), rot_euler=(-0.38, 0.0, 0.0), mat_idx=2)

    # Intense Molten-Amber Reptilian Eyes + Angry Sculpted Brow Ridges + Swept Cheek Frills + Curved Horns!
    for sx in (-1.0, 1.0):
        # Glowing molten-amber eye orb + dark slit pupil
        bm_add_sphere(bm, 0.030, center=(sx * 0.088, -0.66, 1.345), scale=(0.68, 1.15, 0.82), subdivisions=2, mat_idx=3)
        bm_add_sphere(bm, 0.014, center=(sx * 0.104, -0.665, 1.345), scale=(0.45, 0.42, 1.25), subdivisions=1, mat_idx=6)
        # Fierce overhanging sculpted obsidian brow ridge above eye
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.058, -0.74, 1.365), 0.018, 0.016),
                ((sx * 0.095, -0.66, 1.388), 0.024, 0.020),
                ((sx * 0.112, -0.55, 1.395), 0.022, 0.018),
            ],
            segments=7,
            mat_idx=0,
        )
        # Raised nostril ridge on snout tip
        bm_add_sphere(bm, 0.018, center=(sx * 0.038, -0.84, 1.335), scale=(0.8, 1.3, 0.9), subdivisions=1, mat_idx=0)
        # Iconic Swept-Back S-Curved Obsidian Horns (Sweeps backward first, then curves upward at tips — ref_dragon_evolved.jpg!)
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.074, -0.52, 1.42), 0.042, 0.038),
                ((sx * 0.112, -0.34, 1.48), 0.034, 0.030),
                ((sx * 0.138, -0.14, 1.56), 0.022, 0.020),
                ((sx * 0.145, -0.02, 1.70), 0.008, 0.008),
            ],
            segments=9,
            mat_idx=5,
        )
        # 3 Swept angular obsidian cheek-frill spikes fanning behind jaw (signature silhouette!)
        for fz, fy, flen in ((1.35, -0.46, 0.18), (1.30, -0.46, 0.16), (1.25, -0.48, 0.13)):
            b_pt = Vector((sx * 0.098, fy, fz))
            t_pt = b_pt + Vector((sx * 0.085, flen, 0.035))
            _add_elliptic_tube(bm, [(tuple(b_pt), 0.018, 0.015), (tuple(b_pt.lerp(t_pt, 0.55)), 0.012, 0.010), (tuple(t_pt), 0.003, 0.003)], segments=6, mat_idx=5)

    # 4. Dorsal Spine Ridge Spikes along Nape, Back & Tail (with subtle antique gold crests on nape!)
    nape_spikes = [
        ((0.0, -0.34, 1.24), (0.0, -0.22, 1.34), 0.018, 0.030, 2),
        ((0.0, -0.32, 1.12), (0.0, -0.20, 1.21), 0.018, 0.030, 2),
        ((0.0, -0.30, 1.00), (0.0, -0.19, 1.08), 0.018, 0.030, 5),
        ((0.0, -0.22, 0.90), (0.0, -0.11, 0.99), 0.020, 0.035, 5),
        ((0.0, -0.02, 0.92), (0.0, 0.09, 1.02), 0.022, 0.038, 5),
        ((0.0, 0.18, 0.85), (0.0, 0.29, 0.96), 0.022, 0.038, 5),
        ((0.0, 0.38, 0.82), (0.0, 0.49, 0.92), 0.020, 0.035, 5),
        ((0.0, 0.62, 0.72), (0.0, 0.72, 0.82), 0.018, 0.032, 5),
        ((0.0, 0.88, 0.60), (0.0, 0.98, 0.69), 0.015, 0.028, 5),
        ((0.0, 1.14, 0.51), (0.0, 1.24, 0.59), 0.013, 0.024, 5),
        ((0.0, 1.40, 0.51), (0.0, 1.49, 0.59), 0.011, 0.020, 2),
    ]
    for b_p, t_p, bw, bl, mi in nape_spikes:
        _add_dorsal_spike(bm, Vector(b_p), Vector(t_p), bw, bl, mi)

    # 5. Crisp Un-Subsurfed Ornate Burnished Royal-Gold Tail Spearhead Blade + Forehead Crest (RAZOR SHARP!)
    bm_crests = bmesh.new()
    tail_base = Vector((0.0, 1.60, 0.56))
    tail_mid = Vector((0.0, 1.88, 0.70))
    tail_tip = Vector((0.0, 2.24, 0.90))
    # Large iconic wicked ornate diamond/spearhead tail blade overlapping tail tip cleanly!
    v_b = bm_crests.verts.new(tail_base)
    v_t = bm_crests.verts.new(tail_tip)
    v_l = bm_crests.verts.new(tail_mid + Vector((0.17, -0.04, 0.02)))
    v_r = bm_crests.verts.new(tail_mid + Vector((-0.17, -0.04, 0.02)))
    v_u = bm_crests.verts.new(tail_mid + Vector((0.0, -0.03, 0.048)))
    v_d = bm_crests.verts.new(tail_mid + Vector((0.0, -0.03, -0.042)))
    for tri_f in (
        (v_b, v_u, v_l), (v_b, v_r, v_u), (v_u, v_t, v_l), (v_u, v_r, v_t),
        (v_b, v_l, v_d), (v_b, v_d, v_r), (v_d, v_l, v_t), (v_d, v_t, v_r),
    ):
        f = bm_crests.faces.new(tri_f)
        f.material_index = 2
        f.smooth = False
    # Barbed lower gold fins flanking the tail spade base!
    for sx in (-1.0, 1.0):
        _add_dorsal_spike(bm_crests, tail_base + Vector((sx * 0.03, 0.08, 0.03)), tail_mid + Vector((sx * 0.19, -0.10, -0.02)), 0.018, 0.035, 2)
    # Crisp Royal-Gold Forehead Diamond Crest plate on brow!
    bm_add_box(bm_crests, (0.056, 0.130, 0.032), center=(0.0, -0.62, 1.455), rot_euler=(-0.38, 0.0, 0.0), mat_idx=2)

    # 6. Heroic Multi-Joint Bat-Like Wings (Left +X and Right -X)
    _add_dragon_wing_side(bm, 1.0, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)
    _add_dragon_wing_side(bm, -1.0, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)

    # 7. Four Muscular Digitigrade Legs with Broad Grounded Claws
    for sx in (1.0, -1.0):
        _add_dragon_leg(bm, sx, is_front=True, m_obsidian=0, m_claw=5)
        _add_dragon_leg(bm, sx, is_front=False, m_obsidian=0, m_claw=5)

    obj = make_mesh_object("dragon_golden_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 1.25)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    jaw_obj = make_mesh_object("dragon_jaw_mesh", bm_jaw, col, mat=mat_list)
    uv_box_project(jaw_obj, 1.25)
    sub_j = jaw_obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub_j.levels = 1
    sub_j.render_levels = 1
    tri_j = jaw_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_j.quad_method = "BEAUTY"
    bake_all_modifiers(jaw_obj)
    for p in jaw_obj.data.polygons:
        p.use_smooth = True

    crest_obj = make_mesh_object("dragon_crests_mesh", bm_crests, col, mat=mat_list)
    uv_box_project(crest_obj, 1.25)
    tri_c = crest_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_c.quad_method = "BEAUTY"
    bake_all_modifiers(crest_obj)

    bake_collection_vertex_ao(col, samples=16, max_dist=0.85, min_ao=0.52, ground_contact_height=0.0, ground_contact_strength=0.0, apply_mods=False)

    # -----------------------------------------------------------------------
    # 8. Full 21-Bone Dragon Armature (`Chest`, `Pelvis`, `Neck1/2`, `Head`, `Jaw`,
    #    `WingInnerL/R`, `WingOuterL/R`, `Tail1/2/3`, `LegFL/FR/BL/BR`)
    # -----------------------------------------------------------------------
    bones = [
        {"name": "Root", "head": (0.0, 0.0, 0.70), "tail": (0.0, -0.25, 0.74), "parent": None},
        {"name": "Chest", "head": (0.0, -0.05, 0.72), "tail": (0.0, -0.36, 0.80), "parent": "Root"},
        {"name": "Pelvis", "head": (0.0, 0.05, 0.70), "tail": (0.0, 0.45, 0.65), "parent": "Root"},
        {"name": "Neck1", "head": (0.0, -0.36, 0.80), "tail": (0.0, -0.44, 1.08), "parent": "Chest"},
        {"name": "Neck2", "head": (0.0, -0.44, 1.08), "tail": (0.0, -0.48, 1.32), "parent": "Neck1"},
        {"name": "Head", "head": (0.0, -0.48, 1.32), "tail": (0.0, -0.90, 1.30), "parent": "Neck2"},
        {"name": "Jaw", "head": (0.0, -0.55, 1.25), "tail": (0.0, -0.88, 1.23), "parent": "Head"},
        {"name": "Tail1", "head": (0.0, 0.48, 0.64), "tail": (0.0, 0.96, 0.50), "parent": "Pelvis"},
        {"name": "Tail2", "head": (0.0, 0.96, 0.50), "tail": (0.0, 1.46, 0.48), "parent": "Tail1"},
        {"name": "Tail3", "head": (0.0, 1.46, 0.48), "tail": (0.0, 2.04, 0.80), "parent": "Tail2"},
    ]
    for tag, sx in (("L", 1.0), ("R", -1.0)):
        bones.extend(
            [
                {"name": f"WingInner{tag}", "head": (sx * 0.16, -0.12, 0.84), "tail": (sx * 0.72, -0.18, 1.30), "parent": "Chest"},
                {"name": f"WingOuter{tag}", "head": (sx * 0.72, -0.18, 1.30), "tail": (sx * 1.84, 0.04, 1.54), "parent": f"WingInner{tag}"},
                # Articulated 2-joint legs (Upper + Lower/Paw) for fluid quadrupedal GroundWalk & natural flight leg-tuck!
                {"name": f"LegF{tag}", "head": (sx * 0.22, -0.22, 0.64), "tail": (sx * 0.26, -0.10, 0.38), "parent": "Chest"},
                {"name": f"LegFLow{tag}", "head": (sx * 0.26, -0.10, 0.38), "tail": (sx * 0.25, -0.32, 0.05), "parent": f"LegF{tag}"},
                {"name": f"LegB{tag}", "head": (sx * 0.21, 0.34, 0.66), "tail": (sx * 0.26, 0.20, 0.42), "parent": "Pelvis"},
                {"name": f"LegBLow{tag}", "head": (sx * 0.26, 0.20, 0.42), "tail": (sx * 0.24, 0.28, 0.05), "parent": f"LegB{tag}"},
            ]
        )

    arm_obj = create_armature_object("DragonRig", bones, col)

    # Smooth anatomical skinning capsules with strict left/right wing separation & seamless 2-joint leg blending!
    capsules: list[dict] = [
        {"bone": "Chest", "a": (0.0, -0.34, 0.74), "b": (0.0, 0.04, 0.70), "radius": 0.22, "falloff": 0.16, "weight_mul": 1.25},
        {"bone": "Pelvis", "a": (0.0, 0.08, 0.69), "b": (0.0, 0.48, 0.64), "radius": 0.19, "falloff": 0.15, "weight_mul": 1.15},
        {"bone": "Neck1", "a": (0.0, -0.38, 0.82), "b": (0.0, -0.44, 1.08), "radius": 0.14, "falloff": 0.11, "weight_mul": 1.20},
        {"bone": "Neck2", "a": (0.0, -0.44, 1.08), "b": (0.0, -0.46, 1.30), "radius": 0.12, "falloff": 0.10, "weight_mul": 1.25},
        {"bone": "Head", "a": (0.0, -0.48, 1.34), "b": (0.0, -0.92, 1.30), "radius": 0.18, "falloff": 0.14, "weight_mul": 1.65, "z_min": 1.26},
        {"bone": "Jaw", "a": (0.0, -0.56, 1.23), "b": (0.0, -0.89, 1.22), "radius": 0.07, "falloff": 0.05, "weight_mul": 1.50, "z_max": 1.265},
        {"bone": "Tail1", "a": (0.0, 0.50, 0.63), "b": (0.0, 0.98, 0.50), "radius": 0.14, "falloff": 0.12, "weight_mul": 1.25},
        {"bone": "Tail2", "a": (0.0, 0.98, 0.50), "b": (0.0, 1.48, 0.48), "radius": 0.11, "falloff": 0.11, "weight_mul": 1.30},
        {"bone": "Tail3", "a": (0.0, 1.48, 0.48), "b": (0.0, 2.08, 0.82), "radius": 0.16, "falloff": 0.15, "weight_mul": 1.55},
    ]
    for tag, sx in (("L", 1.0), ("R", -1.0)):
        capsules.extend(
            [
                {"bone": f"WingInner{tag}", "a": (sx * 0.22, -0.10, 0.86), "b": (sx * 0.72, -0.16, 1.30), "radius": 0.24, "falloff": 0.20, "side": tag, "weight_mul": 1.35, "z_min": 0.65},
                {"bone": f"WingOuter{tag}", "a": (sx * 0.76, -0.12, 1.28), "b": (sx * 1.98, 0.14, 1.25), "radius": 0.48, "falloff": 0.36, "side": tag, "weight_mul": 1.65, "z_min": 0.46},
                {"bone": f"LegF{tag}", "a": (sx * 0.22, -0.22, 0.62), "b": (sx * 0.26, -0.12, 0.39), "radius": 0.14, "falloff": 0.10, "side": tag, "z_max": 0.66, "weight_mul": 1.35},
                {"bone": f"LegFLow{tag}", "a": (sx * 0.26, -0.15, 0.36), "b": (sx * 0.25, -0.46, 0.02), "radius": 0.16, "falloff": 0.11, "side": tag, "z_max": 0.42, "weight_mul": 1.55},
                {"bone": f"LegB{tag}", "a": (sx * 0.21, 0.34, 0.64), "b": (sx * 0.26, 0.22, 0.43), "radius": 0.15, "falloff": 0.10, "side": tag, "z_max": 0.68, "weight_mul": 1.35},
                {"bone": f"LegBLow{tag}", "a": (sx * 0.25, 0.34, 0.40), "b": (sx * 0.24, 0.12, 0.02), "radius": 0.17, "falloff": 0.11, "side": tag, "z_max": 0.45, "weight_mul": 1.55},
            ]
        )

    def dragon_weight_rule(co: Vector, mi: int) -> dict[str, float] | None:
        # Strict crisp weighting for upper head/horns/eyes (y < 0.14 catches ENTIRE swept-back horn tips cleanly!)
        if co.z > 1.275 and co.y < 0.14 and abs(co.x) < 0.28:
            return {"Head": 1.0}
        # Strict crisp weighting for distal tail!
        if co.y > 1.56:
            return {"Tail3": 1.0}
        # Smooth anatomical wing membrane & finger weighting (prevents wing membranes pulling torso or legs!)
        if abs(co.x) > 0.30 and co.z > 0.48:
            tag = "L" if co.x > 0 else "R"
            ax = abs(co.x)
            if ax >= 0.88:
                return {f"WingOuter{tag}": 1.0}
            elif ax <= 0.42:
                t = max(0.0, min(1.0, (ax - 0.26) / 0.20))
                body_b = "Pelvis" if co.y > 0.10 else "Chest"
                return {f"WingInner{tag}": t, body_b: 1.0 - t}
            else:
                t = max(0.0, min(1.0, (ax - 0.60) / 0.26))
                return {f"WingOuter{tag}": t, f"WingInner{tag}": 1.0 - t}
        return None

    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, custom_vertex_rule=dragon_weight_rule)
    # Dedicated isolated Jaw mesh -> 100% Jaw bone (ZERO mouth string stretching!)
    assign_smooth_bone_weights(jaw_obj, arm_obj, capsules, max_influences=1, custom_vertex_rule=lambda co, mi: {"Jaw": 1.0})
    # Dedicated crisp Gold Crests -> Tail3 (tail blade y > 0.5) or Head (forehead crest y < 0)!
    assign_smooth_bone_weights(crest_obj, arm_obj, capsules, max_influences=1, custom_vertex_rule=lambda co, mi: {"Tail3": 1.0} if co.y > 0.5 else {"Head": 1.0})

    # -----------------------------------------------------------------------
    # 9. Four Fluid Multi-Joint NLA Animations!
    #    (+X Left, -Y Forward, +Z Up: Left Wing +ry = DOWNSTROKE, -ry = UPSTROKE;
    #     Right Wing -ry = DOWNSTROKE, +ry = UPSTROKE; Jaw +rx = OPEN DOWN!)
    # -----------------------------------------------------------------------

    # 1) FLY HOVER (0.93s loop = 28 frames): Powerful figure-8 wingbeat with outer wing trailing whip!
    def pose_fly_hover(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        # Body lifts cleanly right after the power downstroke!
        bob_z = -0.10 * math.sin(a - 0.55)
        pitch_body = -12.0 + 6.5 * math.sin(a - 0.3)  # Slight heroic upright hover posture!
        set_bone_char_loc(arm, "Root", dz=bob_z)
        set_bone_char_rot(arm, "Root", rx_deg=pitch_body)
        set_bone_char_rot(arm, "Chest", rx_deg=3.5 * c)
        set_bone_char_rot(arm, "Pelvis", rx_deg=6.0 - 4.0 * s)

        # Graceful counter-stabilizing S-neck & curious head bob!
        set_bone_char_rot(arm, "Neck1", rx_deg=10.0 - 6.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-6.0 + 4.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Head", rx_deg=8.0 - 4.0 * math.sin(a - 0.9), rz_deg=4.5 * math.sin(a * 0.5))
        set_bone_char_rot(arm, "Jaw", rx_deg=3.0 + 2.5 * max(0.0, s))

        # POWERFUL FIGURE-8 MULTI-JOINT WING STROKE (Inner leads, Outer whips behind!)
        inner_flap = 34.0 * s + 6.0  # + = downstroke, - = upstroke
        inner_sweep = 14.0 * c       # Forward on downstroke, back on upstroke!
        outer_lag = 32.0 * math.sin(a - 1.05) + 12.0  # Folds gracefully on upstroke, opens wide on downstroke!
        set_bone_char_rot(arm, "WingInnerL", rx_deg=10.0 * c, ry_deg=inner_flap, rz_deg=-inner_sweep)
        set_bone_char_rot(arm, "WingOuterL", rx_deg=6.0 * s, ry_deg=outer_lag, rz_deg=-10.0 * math.sin(a - 0.9))
        set_bone_char_rot(arm, "WingInnerR", rx_deg=10.0 * c, ry_deg=-inner_flap, rz_deg=inner_sweep)
        set_bone_char_rot(arm, "WingOuterR", rx_deg=6.0 * s, ry_deg=-outer_lag, rz_deg=10.0 * math.sin(a - 0.9))

        # Sinuous 3-segment propagating tail wave!
        set_bone_char_rot(arm, "Tail1", rx_deg=12.0 + 9.0 * math.sin(a - 0.4), rz_deg=8.0 * math.sin(a))
        set_bone_char_rot(arm, "Tail2", rx_deg=8.0 + 11.0 * math.sin(a - 1.2), rz_deg=12.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rx_deg=4.0 + 13.0 * math.sin(a - 2.0), rz_deg=16.0 * math.sin(a - 1.6))

        # Natural hawk-tucked flight legs (bent elbows & tucked paws — never dangling straight pipes!)
        set_bone_char_rot(arm, "LegFL", rx_deg=26.0 + 5.0 * s)
        set_bone_char_rot(arm, "LegFLowL", rx_deg=34.0 + 4.0 * c)
        set_bone_char_rot(arm, "LegFR", rx_deg=26.0 + 5.0 * s)
        set_bone_char_rot(arm, "LegFLowR", rx_deg=34.0 + 4.0 * c)
        set_bone_char_rot(arm, "LegBL", rx_deg=38.0 + 6.0 * c)
        set_bone_char_rot(arm, "LegBLowL", rx_deg=28.0 + 5.0 * s)
        set_bone_char_rot(arm, "LegBR", rx_deg=38.0 + 6.0 * c)
        set_bone_char_rot(arm, "LegBLowR", rx_deg=28.0 + 5.0 * s)

    bake_nla_action(arm_obj, "FlyHover", 28, pose_fly_hover, fps=30, loop=True, step=2)

    # 2) FLY FAST (0.73s loop = 22 frames): Streamlined aerodynamic surge, outstretched neck, tightly tucked legs!
    def pose_fly_fast(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.08 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Root", rx_deg=12.0 + 4.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=26.0 - 4.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=14.0)
        set_bone_char_rot(arm, "Head", rx_deg=-26.0 + 3.0 * s)
        inner_flap = 40.0 * s + 8.0
        outer_lag = 36.0 * math.sin(a - 1.1) + 14.0
        set_bone_char_rot(arm, "WingInnerL", rx_deg=14.0 * c, ry_deg=inner_flap, rz_deg=14.0 - 10.0 * c)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=outer_lag, rz_deg=12.0)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=14.0 * c, ry_deg=-inner_flap, rz_deg=-14.0 + 10.0 * c)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=-outer_lag, rz_deg=-12.0)
        set_bone_char_rot(arm, "Tail1", rx_deg=-6.0 + 7.0 * math.sin(a - 0.4), rz_deg=10.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=-4.0 + 9.0 * math.sin(a - 1.2), rz_deg=14.0 * math.sin(a - 0.9))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 11.0 * math.sin(a - 2.0), rz_deg=18.0 * math.sin(a - 1.7))
        set_bone_char_rot(arm, "LegFL", rx_deg=42.0)
        set_bone_char_rot(arm, "LegFLowL", rx_deg=52.0)
        set_bone_char_rot(arm, "LegFR", rx_deg=42.0)
        set_bone_char_rot(arm, "LegFLowR", rx_deg=52.0)
        set_bone_char_rot(arm, "LegBL", rx_deg=54.0)
        set_bone_char_rot(arm, "LegBLowL", rx_deg=40.0)
        set_bone_char_rot(arm, "LegBR", rx_deg=54.0)
        set_bone_char_rot(arm, "LegBLowR", rx_deg=40.0)

    bake_nla_action(arm_obj, "FlyFast", 22, pose_fly_fast, fps=30, loop=True, step=1)

    # 3) FLAME BREATH (0.60s one-shot = 18 frames): Reared-up chest, swept wings, WIDE-OPEN roaring Jaw!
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
        set_bone_char_rot(arm, "Root", rx_deg=-18.0 * inhale - 8.0 * fire)
        set_bone_char_rot(arm, "Neck1", rx_deg=-14.0 * inhale + 22.0 * fire)
        set_bone_char_rot(arm, "Neck2", rx_deg=-10.0 * inhale + 12.0 * fire)
        set_bone_char_rot(arm, "Head", rx_deg=-10.0 * fire + tremor)
        set_bone_char_rot(arm, "Jaw", rx_deg=12.0 * inhale + 46.0 * fire + tremor)
        set_bone_char_rot(arm, "WingInnerL", ry_deg=-24.0 * inhale - 14.0 * fire, rz_deg=26.0 * fire)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=-12.0 * fire, rz_deg=14.0 * fire)
        set_bone_char_rot(arm, "WingInnerR", ry_deg=24.0 * inhale + 14.0 * fire, rz_deg=-26.0 * fire)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=12.0 * fire, rz_deg=-14.0 * fire)
        set_bone_char_rot(arm, "Tail1", rx_deg=16.0 * fire)
        set_bone_char_rot(arm, "Tail2", rx_deg=12.0 * fire)
        set_bone_char_rot(arm, "Tail3", rx_deg=10.0 * fire)
        set_bone_char_rot(arm, "LegFL", rx_deg=18.0)
        set_bone_char_rot(arm, "LegFLowL", rx_deg=18.0)
        set_bone_char_rot(arm, "LegFR", rx_deg=18.0)
        set_bone_char_rot(arm, "LegFLowR", rx_deg=18.0)
        set_bone_char_rot(arm, "LegBL", rx_deg=16.0)
        set_bone_char_rot(arm, "LegBR", rx_deg=16.0)

    bake_nla_action(arm_obj, "FlameBreath", 18, pose_flame_breath, fps=30, loop=False, step=1)

    # 4) GROUND IDLE (2.4s loop = 72 frames): Proud grounded quadrupedal stance, folded mantle wings, curious look!
    def pose_ground_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        br = math.sin(a * 2.0)
        look = math.sin(a)
        set_bone_char_loc(arm, "Root", dz=0.012 * br)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.5 * br)
        set_bone_char_rot(arm, "Neck1", rx_deg=3.0 * br, rz_deg=8.0 * look)
        set_bone_char_rot(arm, "Neck2", rx_deg=-2.5 * br, rz_deg=6.0 * look)
        set_bone_char_rot(arm, "Head", rx_deg=2.5 * br, ry_deg=5.0 * look, rz_deg=12.0 * look)
        set_bone_char_rot(arm, "Jaw", rx_deg=2.5 + 2.0 * max(0.0, br))
        # Regally folded cape-like wings tucked cleanly back over flanks!
        set_bone_char_rot(arm, "WingInnerL", rx_deg=10.0, ry_deg=18.0 + 2.5 * br, rz_deg=44.0)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=46.0 + 3.0 * br, rz_deg=26.0)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=10.0, ry_deg=-18.0 - 2.5 * br, rz_deg=-44.0)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=-46.0 - 3.0 * br, rz_deg=-26.0)
        # Gentle rhythmic tail curl sway
        set_bone_char_rot(arm, "Tail1", rz_deg=10.0 * look)
        set_bone_char_rot(arm, "Tail2", rz_deg=14.0 * math.sin(a - 0.7))
        set_bone_char_rot(arm, "Tail3", rz_deg=18.0 * math.sin(a - 1.4))

    bake_nla_action(arm_obj, "GroundIdle", 72, pose_ground_idle, fps=30, loop=True, step=4)

    # 5) GROUND WALK (0.87s loop = 26 frames): Fluid quadrupedal feline-drake diagonal trot on all four paws!
    def pose_ground_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        bob = -0.032 * math.cos(a * 2.0)
        set_bone_char_loc(arm, "Root", dx=0.020 * s, dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=3.0 * math.cos(a * 2.0), ry_deg=3.0 * s, rz_deg=-5.0 * s)
        set_bone_char_rot(arm, "Chest", rz_deg=6.0 * s)
        set_bone_char_rot(arm, "Pelvis", rz_deg=-6.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=6.0 + 4.0 * math.cos(a * 2.0), rz_deg=-4.0 * s)
        set_bone_char_rot(arm, "Neck2", rx_deg=-4.0 - 3.0 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Head", rx_deg=-2.0, rz_deg=-3.0 * s)

        # Diagonal quadrupedal gait: Front-Left + Back-Right move together, Front-Right + Back-Left opposite!
        for leg_name, low_name, ph in (
            ("LegFL", "LegFLowL", a),
            ("LegBR", "LegBLowR", a + 0.35),
            ("LegFR", "LegFLowR", a + math.pi),
            ("LegBL", "LegBLowL", a + math.pi + 0.35),
        ):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-26.0 * sp)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 44.0 + 6.0)

        # Folded wings bobbing softly with every stride!
        set_bone_char_rot(arm, "WingInnerL", rx_deg=8.0, ry_deg=16.0 + 6.0 * math.sin(a * 2.0 - 0.5), rz_deg=42.0)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=42.0 + 6.0 * math.sin(a * 2.0 - 1.0), rz_deg=24.0)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=8.0, ry_deg=-16.0 - 6.0 * math.sin(a * 2.0 - 0.5), rz_deg=-42.0)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=-42.0 - 6.0 * math.sin(a * 2.0 - 1.0), rz_deg=-24.0)

        # Counter-balancing sinuous tail wave!
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0, rz_deg=12.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=16.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rz_deg=20.0 * math.sin(a - 1.6))

    bake_nla_action(arm_obj, "GroundWalk", 26, pose_ground_walk, fps=30, loop=True, step=2)

    # 6) GROUND RUN (0.60s loop = 18 frames): Energetic bounding quadrupedal gallop for mounted riding!
    def pose_ground_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        bob = 0.085 * s + 0.04
        set_bone_char_loc(arm, "Root", dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=6.5 * c)
        set_bone_char_rot(arm, "Chest", rx_deg=-5.0 * s)
        set_bone_char_rot(arm, "Pelvis", rx_deg=7.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=14.0 - 6.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-8.0 + 4.0 * c)
        set_bone_char_rot(arm, "Head", rx_deg=-6.0)
        # Bounding half-gallop stride
        for leg_name, low_name, ph in (
            ("LegFL", "LegFLowL", a),
            ("LegFR", "LegFLowR", a + 0.25),
            ("LegBL", "LegBLowL", a + math.pi),
            ("LegBR", "LegBLowR", a + math.pi + 0.25),
        ):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-42.0 * sp - 6.0)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp) * 62.0 + 10.0)
        # Mantled wings surging with gallop bounce
        set_bone_char_rot(arm, "WingInnerL", rx_deg=12.0, ry_deg=12.0 + 10.0 * s, rz_deg=38.0)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=36.0 + 10.0 * c, rz_deg=22.0)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=12.0, ry_deg=-12.0 - 10.0 * s, rz_deg=-38.0)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=-36.0 - 10.0 * c, rz_deg=-22.0)
        set_bone_char_rot(arm, "Tail1", rx_deg=-6.0 + 8.0 * s, rz_deg=8.0 * c)
        set_bone_char_rot(arm, "Tail2", rx_deg=-4.0 + 10.0 * math.sin(a - 0.7), rz_deg=12.0 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 12.0 * math.sin(a - 1.4), rz_deg=15.0 * math.sin(a - 1.2))

    bake_nla_action(arm_obj, "GroundRun", 18, pose_ground_run, fps=30, loop=True, step=1)

    # 7) FLY GLIDE (1.07s loop = 32 frames): Majestic soaring glide with outstretched wings & thermal float!
    def pose_fly_glide(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.05 * s)
        set_bone_char_rot(arm, "Root", rx_deg=6.0 + 2.5 * c)
        set_bone_char_rot(arm, "Neck1", rx_deg=20.0)
        set_bone_char_rot(arm, "Neck2", rx_deg=10.0)
        set_bone_char_rot(arm, "Head", rx_deg=-22.0 + 2.5 * s, rz_deg=3.0 * s)
        set_bone_char_rot(arm, "WingInnerL", rx_deg=4.0, ry_deg=-6.0 + 5.0 * s, rz_deg=4.0)
        set_bone_char_rot(arm, "WingOuterL", ry_deg=4.0 + 6.0 * math.sin(a - 0.6), rz_deg=6.0)
        set_bone_char_rot(arm, "WingInnerR", rx_deg=4.0, ry_deg=6.0 - 5.0 * s, rz_deg=-4.0)
        set_bone_char_rot(arm, "WingOuterR", ry_deg=-4.0 - 6.0 * math.sin(a - 0.6), rz_deg=-6.0)
        set_bone_char_rot(arm, "Tail1", rx_deg=-4.0, rz_deg=6.0 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=9.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rz_deg=12.0 * math.sin(a - 1.6))
        set_bone_char_rot(arm, "LegFL", rx_deg=38.0)
        set_bone_char_rot(arm, "LegFLowL", rx_deg=48.0)
        set_bone_char_rot(arm, "LegFR", rx_deg=38.0)
        set_bone_char_rot(arm, "LegFLowR", rx_deg=48.0)
        set_bone_char_rot(arm, "LegBL", rx_deg=50.0)
        set_bone_char_rot(arm, "LegBLowL", rx_deg=38.0)
        set_bone_char_rot(arm, "LegBR", rx_deg=50.0)
        set_bone_char_rot(arm, "LegBLowR", rx_deg=38.0)

    bake_nla_action(arm_obj, "FlyGlide", 32, pose_fly_glide, fps=30, loop=True, step=2)

    return col


def _render_dragon_qa(col: bpy.types.Collection, render_dir: str) -> None:
    """Render clean isolated Rest pose (front, 3/4) AND mid-FlyHover + FlameBreath QA renders!"""
    arm_obj = next((o for o in col.objects if o.type == "ARMATURE"), None)
    if arm_obj and arm_obj.animation_data:
        # Mute all NLA tracks during isolated pose renders so tracks don't stack!
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = True
        arm_obj.animation_data.action = None
        arm_obj.data.pose_position = "REST"
        bpy.context.view_layer.update()

    # 1. Clean Rest pose (exact turnaround comparison vs ref_dragon_evolved.jpg!)
    setup_temp_studio_and_render(col, render_dir, "dragon_rest", views=["front", "iso_34"])

    if arm_obj and arm_obj.animation_data:
        arm_obj.data.pose_position = "POSE"
        # 2. Mid-FlyHover wing downstroke & upstroke!
        act_fly = bpy.data.actions.get("FlyHover")
        if act_fly:
            arm_obj.animation_data.action = act_fly
            bpy.context.scene.frame_set(7)
            bpy.context.view_layer.update()
            setup_temp_studio_and_render(col, render_dir, "dragon_fly_down", views=["iso_34"])
            bpy.context.scene.frame_set(21)
            bpy.context.view_layer.update()
            setup_temp_studio_and_render(col, render_dir, "dragon_fly_up", views=["iso_34"])

        # 3. FlameBreath roaring open jaw!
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
