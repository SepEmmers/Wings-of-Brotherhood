#!/usr/bin/env python3
"""
Hybrid / Procedural 4-Stage Golden Prophecy Dragon Builder (Blender 4.5 -> Godot 4.3 Forward+).

Builds all 4 canonical growth stages (`dragon_stage1_hatchling.glb`, `dragon_stage2_fledgling.glb`,
`dragon_stage3_adolescent.glb`, `dragon_stage4_sovereign.glb`) using clean, hole-free, subdivision-smoothed
stylized quad anatomy that matches our smooth Pixar-stylized Boy Protagonist AND obeys the canonical
obsidian-black scale coat + burnished royal-gold filigree/wing spars/ember seams lore (`AGENTS.md` §2):

  - Stage 1 (Hatchling): Plump playful baby proportions, larger cute expressive head (1.34x), big glowing
    amber eyes (1.42x), shorter rounded snout, tiny budding horns with gold rings, compact stubby wings,
    and short upturned tail tipped with a beveled royal-gold heart-spade!
  - Stage 2 (Fledgling): Agile sleek juvenile drake, slender S-neck, medium arched scalloped bat-wings with
    inlaid antique royal-gold leading spars, curved twin horns with gold collars, and glowing chest V-seams.
  - Stage 3 (Young Drake): Broad-shouldered muscular adolescent drake, deep armored ventral chest, sweeping
    broad wingspan, prominent twin swept horns + 3 fierce cheek frills, tall dorsal ridge, long whip tail.
  - Stage 4 (Awakened Sovereign): Colossal majestic alpha dragon, massive winged shoulder girdle, dramatic
    QUADRUPLE-HORNED ROYAL CROWN ringed in burnished gold, colossal double-arched sweeping wings with ornate
    gold leading spars & knuckle spikes, blazing chest ember chevrons, and grand golden halberd tail blade!

Hybrid AI Head Option (`--ai-head <path.glb>`):
  Optionally grafts a clean sculpted AI head/horns GLB (e.g. Direct3D-V3 + UltraTex) directly onto the
  procedural `Head` bone while keeping the 100% hole-free, zero-artifact procedural body, wings, legs & tail!

Exports the canonical 37-bone `DragonRig` (`Chest` preserved for rider saddle tracking) + ALL 7 smooth NLA clips:
  `FlyHover`, `FlyFast`, `FlameBreath`, `GroundIdle`, `GroundWalk`, `GroundRun`, `FlyGlide`.
"""

from __future__ import annotations

import argparse
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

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
from build_village_dragon_rigged import (
    _add_curved_chevron_plate,
    _add_dorsal_spike,
    _add_elliptic_tube,
    _srgb,
)
from pbr_textures import generate_all_textures, make_pbr_material


STAGE_PROFILES: dict[int, dict[str, object]] = {
    1: {
        "slug": "dragon_stage1_hatchling",
        "label": "Stage 1 — Hatchling",
        "body_len": 0.78,
        "chest_bulge": 1.18,
        "neck_len": 0.68,
        "neck_thick": 1.24,
        "head_scale": 1.36,
        "snout_len": 0.68,
        "eye_scale": 1.48,
        "horn_scale": 0.36,
        "quad_horns": False,
        "frill_scale": 0.55,
        "wing_span": 0.60,
        "wing_height": 0.74,
        "tail_len": 0.70,
        "tail_blade_scale": 0.85,
        "spine_scale": 0.55,
        "leg_thick": 1.22,
        "knuckle_gold_spike": False,
    },
    2: {
        "slug": "dragon_stage2_fledgling",
        "label": "Stage 2 — Fledgling",
        "body_len": 0.96,
        "chest_bulge": 0.96,
        "neck_len": 0.96,
        "neck_thick": 0.96,
        "head_scale": 1.06,
        "snout_len": 0.94,
        "eye_scale": 1.12,
        "horn_scale": 0.82,
        "quad_horns": False,
        "frill_scale": 0.88,
        "wing_span": 0.92,
        "wing_height": 0.94,
        "tail_len": 0.94,
        "tail_blade_scale": 0.95,
        "spine_scale": 0.92,
        "leg_thick": 0.96,
        "knuckle_gold_spike": False,
    },
    3: {
        "slug": "dragon_stage3_adolescent",
        "label": "Stage 3 — Young Drake",
        "body_len": 1.06,
        "chest_bulge": 1.14,
        "neck_len": 1.06,
        "neck_thick": 1.08,
        "head_scale": 1.00,
        "snout_len": 1.06,
        "eye_scale": 1.00,
        "horn_scale": 1.18,
        "quad_horns": False,
        "frill_scale": 1.20,
        "wing_span": 1.12,
        "wing_height": 1.08,
        "tail_len": 1.12,
        "tail_blade_scale": 1.18,
        "spine_scale": 1.26,
        "leg_thick": 1.12,
        "knuckle_gold_spike": True,
    },
    4: {
        "slug": "dragon_stage4_sovereign",
        "label": "Stage 4 — Awakened Sovereign",
        "body_len": 1.12,
        "chest_bulge": 1.24,
        "neck_len": 1.14,
        "neck_thick": 1.16,
        "head_scale": 1.04,
        "snout_len": 1.12,
        "eye_scale": 1.04,
        "horn_scale": 1.42,
        "quad_horns": True,
        "frill_scale": 1.42,
        "wing_span": 1.28,
        "wing_height": 1.22,
        "tail_len": 1.22,
        "tail_blade_scale": 1.42,
        "spine_scale": 1.50,
        "leg_thick": 1.22,
        "knuckle_gold_spike": True,
    },
}


def _create_stylized_dragon_materials(tex_paths: dict[str, tuple[str, str, str]], stage: int) -> dict[str, bpy.types.Material]:
    """Matte-satin stylized obsidian-black scales + hammered antique royal-gold filigree (ZERO black latex!)."""
    ember_str = 1.35 if stage == 1 else (1.50 if stage < 4 else 1.75)
    return {
        "obsidian": make_pbr_material(
            "Mat_Dragon_ObsidianHide",
            tex_paths["dragon_obsidian"],
            metallic=0.04,
            roughness=0.68,
            normal_strength=1.15,
        ),
        "ventral_plate": make_pbr_material(
            "Mat_Dragon_VentralPlate",
            tex_paths["leather_boot_dark"],
            metallic=0.08,
            roughness=0.62,
            normal_strength=0.70,
        ),
        "royal_gold": make_pbr_material(
            "Mat_Dragon_AntiqueGold",
            tex_paths["dragon_royal_gold"],
            metallic=0.82,
            roughness=0.32,
            normal_strength=0.55,
            emission_color=_srgb(0.92, 0.66, 0.18),
            emission_strength=0.10,
        ),
        "ember_glow": make_pbr_material(
            "Mat_Dragon_EmberGlow",
            None,
            base_color=_srgb(1.0, 0.58, 0.12),
            roughness=0.18,
            emission_color=_srgb(1.0, 0.54, 0.10),
            emission_strength=ember_str,
        ),
        "wing_mem": make_pbr_material(
            "Mat_Dragon_WingLeather",
            tex_paths["dragon_wing_leather"],
            metallic=0.0,
            roughness=0.84,
            normal_strength=0.75,
            double_sided=True,
        ),
        "horn_claw": make_pbr_material(
            "Mat_Dragon_HornTalon",
            tex_paths["iron_dark"],
            metallic=0.14,
            roughness=0.48,
            normal_strength=0.50,
        ),
        "mouth_dark": make_pbr_material(
            "Mat_Dragon_MouthDark",
            None,
            base_color=_srgb(0.05, 0.02, 0.02),
            roughness=0.55,
        ),
    }


def _add_stage_wing_side(
    bm: bmesh.types.BMesh,
    sx: float,
    prof: dict[str, object],
    m_obsidian: int,
    m_gold: int,
    m_mem: int,
    m_claw: int,
) -> dict[str, Vector]:
    """Build one sculpted, 3D-cambered, multi-jointed organic bat/dragon wing (ZERO flat fan or chunky cones!)."""
    ws = float(prof["wing_span"])
    wh = float(prof["wing_height"])
    bl = float(prof["body_len"])
    cb = float(prof["chest_bulge"])

    # Natural 3D arched bat-wing posture: elbow tucks slightly back, wrist arches up/forward, wingtips sweep organically back & down!
    sh = Vector((sx * 0.15 * cb, -0.15 * bl, 0.85))
    el = Vector((sx * (0.16 + 0.25 * ws), 0.06 * bl, 0.90 + 0.10 * wh))
    wr = Vector((sx * (0.18 + 0.56 * ws), -0.16 * bl, 0.88 + 0.50 * wh))
    t0 = Vector((sx * (0.20 + 1.82 * ws), 0.22 * bl + 0.18 * ws, 0.82 + 0.90 * wh))
    t1 = Vector((sx * (0.19 + 1.62 * ws), 0.44 * bl + 0.14 * ws, 0.62 + 0.48 * wh))
    t2 = Vector((sx * (0.18 + 1.30 * ws), 0.54 * bl + 0.10 * ws, 0.46 + 0.28 * wh))
    t3 = Vector((sx * (0.16 + 0.92 * ws), 0.58 * bl + 0.06 * ws, 0.34 + 0.16 * wh))

    # Tapered muscular obsidian wing-arm (humerus -> radius/ulna -> slender sculpted wrist — NO chunky cone!)
    _add_elliptic_tube(
        bm,
        [
            (tuple(sh), 0.072 * cb, 0.064 * cb),
            (tuple(sh.lerp(el, 0.48) + Vector((0.0, 0.02, 0.02))), 0.056, 0.048),
            (tuple(el), 0.048, 0.044),
            (tuple(el.lerp(wr, 0.50) + Vector((0.0, -0.02, 0.03))), 0.040, 0.036),
            (tuple(wr), 0.036, 0.032),
        ],
        segments=10,
        mat_idx=m_obsidian,
    )
    # Sleek dorsal royal-gold filigree leading-edge inlay along forearm & wrist (slim ridge, never a fat cone!)
    _add_elliptic_tube(
        bm,
        [
            (tuple(el + Vector((0.0, -0.02, 0.028))), 0.014, 0.014),
            (tuple(el.lerp(wr, 0.55) + Vector((0.0, -0.032, 0.034))), 0.018, 0.016),
            (tuple(wr + Vector((sx * 0.015, -0.028, 0.026))), 0.020, 0.018),
        ],
        segments=8,
        mat_idx=m_gold,
    )
    # Curved raptorial alula thumb-talon at wing wrist
    thumb_mid = wr + Vector((sx * 0.02, -0.09 * ws, 0.11 * wh))
    thumb_tip = wr + Vector((sx * 0.03, -0.15 * ws, 0.18 * wh))
    _add_elliptic_tube(
        bm,
        [(tuple(wr + Vector((0.0, -0.02, 0.02))), 0.018, 0.016), (tuple(thumb_mid), 0.013, 0.012), (tuple(thumb_tip), 0.004, 0.004)],
        segments=7,
        mat_idx=m_gold if bool(prof["knuckle_gold_spike"]) else m_claw,
    )

    # Gracefully arched 3D airfoil wing fingers curving up, back, and slightly down at the trailing tips
    f0 = [
        wr,
        wr.lerp(t0, 0.30) + Vector((0.0, -0.06, 0.20 * wh)),
        wr.lerp(t0, 0.66) + Vector((0.0, -0.02, 0.18 * wh)),
        t0,
    ]
    f1 = [
        wr,
        wr.lerp(t1, 0.32) + Vector((0.0, -0.01, 0.12 * wh)),
        wr.lerp(t1, 0.68) + Vector((0.0, 0.03, 0.08 * wh)),
        t1,
    ]
    f2 = [
        wr,
        wr.lerp(t2, 0.32) + Vector((0.0, 0.01, 0.07 * wh)),
        wr.lerp(t2, 0.68) + Vector((0.0, 0.04, 0.04 * wh)),
        t2,
    ]
    f3 = [
        wr,
        wr.lerp(t3, 0.32) + Vector((0.0, 0.02, 0.04 * wh)),
        wr.lerp(t3, 0.68) + Vector((0.0, 0.04, 0.02 * wh)),
        t3,
    ]
    flank = [
        sh,
        Vector((sx * 0.17 * cb, 0.02 * bl, 0.74)),
        Vector((sx * 0.16 * cb, 0.20 * bl, 0.69)),
        Vector((sx * 0.14 * cb, 0.36 * bl, 0.65)),
    ]

    # Slim sculpted royal-gold leading spar (f0) + sleek dark-gold/obsidian finger ribs (f1..f3)
    finger_specs = [
        (f0, (0.026, 0.020, 0.014, 0.006), m_gold),
        (f1, (0.017, 0.013, 0.010, 0.005), m_gold),
        (f2, (0.015, 0.012, 0.009, 0.004), m_gold),
        (f3, (0.014, 0.011, 0.008, 0.004), m_gold),
    ]
    for pts, radii, mat_i in finger_specs:
        _add_elliptic_tube(bm, [(tuple(p), r, r) for p, r in zip(pts, radii)], segments=7, mat_idx=mat_i)

    def _eval_cubic(pts: list[Vector], t: float) -> Vector:
        # Smooth cubic Bezier evaluation so wing fingers & leading edge NEVER have straight faceted kinks!
        u = 1.0 - t
        return (u**3) * pts[0] + 3.0 * (u**2) * t * pts[1] + 3.0 * u * (t**2) * pts[2] + (t**3) * pts[3]

    def _build_mem_panel(curve_a: list[Vector], curve_b: list[Vector], n_u: int = 12, n_v: int = 7, scallop: float = 0.16) -> None:
        grid: list[list[bmesh.types.BMVert]] = []
        for iu in range(n_u + 1):
            u = iu / float(n_u)
            pa = _eval_cubic(curve_a, u)
            pb = _eval_cubic(curve_b, u)
            row: list[bmesh.types.BMVert] = []
            for iv in range(n_v + 1):
                v = iv / float(n_v)
                p = pa.lerp(pb, v)
                arch = math.sin(v * math.pi)
                # Aerodynamic 3D airfoil billow + smooth scalloped trailing edge arch
                p = p + Vector((
                    -sx * scallop * ws * (u ** 2.2) * arch,
                    0.065 * (u ** 1.4) * arch,
                    0.065 * math.sin(u * math.pi) * arch,
                ))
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

    _build_mem_panel(f0, f1, n_u=12, n_v=7, scallop=0.16)
    _build_mem_panel(f1, f2, n_u=12, n_v=7, scallop=0.18)
    _build_mem_panel(f2, f3, n_u=10, n_v=7, scallop=0.17)
    _build_mem_panel(f3, flank, n_u=10, n_v=7, scallop=0.14)
    _build_mem_panel([sh, sh.lerp(el, 0.5), el, wr], flank, n_u=8, n_v=5, scallop=0.06)

    return {"sh": sh, "el": el, "wr": wr, "outer": f0[2], "tip": t0, "f2": t2, "f3": t3}


def _add_stage_leg(
    bm: bmesh.types.BMesh,
    sx: float,
    is_front: bool,
    prof: dict[str, object],
    m_obsidian: int,
    m_claw: int,
) -> dict[str, Vector]:
    """Muscular feline forelegs & true digitigrade hind legs (angled thigh -> backward hock -> sinewy metatarsal)."""
    bl = float(prof["body_len"])
    cb = float(prof["chest_bulge"])
    lt = float(prof["leg_thick"])
    if is_front:
        hip = Vector((sx * 0.20 * cb, -0.24 * bl, 0.65))
        elbow = Vector((sx * 0.24 * cb, -0.06 * bl, 0.39))
        wrist = Vector((sx * 0.22 * cb, -0.23 * bl, 0.15))
        paw = Vector((sx * 0.22 * cb, -0.30 * bl, 0.055))
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.04, -0.02, 0.11))), 0.128 * lt, 0.140 * lt),
                (tuple(hip), 0.118 * lt, 0.130 * lt),
                (tuple(hip.lerp(elbow, 0.52) + Vector((sx * 0.02, 0.01, 0.0))), 0.082 * lt, 0.094 * lt),
                (tuple(elbow), 0.068 * lt, 0.076 * lt),
                (tuple(elbow.lerp(wrist, 0.50)), 0.056 * lt, 0.062 * lt),
                (tuple(wrist), 0.048 * lt, 0.052 * lt),
                (tuple(wrist.lerp(paw, 0.55)), 0.060 * lt, 0.058 * lt),
                (tuple(paw), 0.084 * lt, 0.052 * lt),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.072 * lt, 0.038),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )
    else:
        # True digitigrade hind leg: forward muscular thigh -> sharp backward hock -> slender lower leg -> splayed talons!
        hip = Vector((sx * 0.19 * cb, 0.32 * bl, 0.67))
        knee = Vector((sx * 0.24 * cb, 0.16 * bl, 0.46))
        hock = Vector((sx * 0.22 * cb, 0.44 * bl, 0.27))
        paw = Vector((sx * 0.22 * cb, 0.30 * bl, 0.055))
        elbow = knee
        _add_elliptic_tube(
            bm,
            [
                (tuple(hip + Vector((-sx * 0.04, 0.02, 0.09))), 0.148 * lt, 0.168 * lt),
                (tuple(hip), 0.136 * lt, 0.156 * lt),
                (tuple(hip.lerp(knee, 0.55) + Vector((sx * 0.015, -0.02, 0.0))), 0.106 * lt, 0.122 * lt),
                (tuple(knee), 0.082 * lt, 0.092 * lt),
                (tuple(knee.lerp(hock, 0.52)), 0.062 * lt, 0.070 * lt),
                (tuple(hock), 0.056 * lt, 0.066 * lt),
                (tuple(hock.lerp(paw, 0.55)), 0.048 * lt, 0.054 * lt),
                (tuple(paw), 0.086 * lt, 0.054 * lt),
                (tuple(paw + Vector((0.0, -0.055, -0.012))), 0.074 * lt, 0.040),
            ],
            segments=12,
            mat_idx=m_obsidian,
        )

    bm_add_sphere(bm, 0.080 * lt, center=tuple(paw + Vector((0.0, -0.015, 0.020))), scale=(1.10, 1.32, 0.68), subdivisions=2, mat_idx=m_obsidian)
    for toe_ang, toe_len in ((-0.46, 0.15), (0.0, 0.19), (0.46, 0.15)):
        tx = math.sin(toe_ang) * toe_len
        ty = -math.cos(toe_ang) * toe_len
        t_root = paw + Vector((tx * 0.05, 0.015, 0.012))
        t_knuc = paw + Vector((tx * 0.56, ty * 0.56, 0.004))
        t_end = paw + Vector((tx, ty, -0.016))
        c_root = t_knuc.lerp(t_end, 0.72)
        c_tip = t_end + Vector((tx * 0.44, ty * 0.44, -0.024))
        _add_elliptic_tube(bm, [(tuple(t_root), 0.036 * lt, 0.030), (tuple(t_knuc), 0.027 * lt, 0.023), (tuple(t_end), 0.018, 0.016)], segments=8, mat_idx=m_obsidian)
        _add_elliptic_tube(bm, [(tuple(c_root), 0.016, 0.016), (tuple(t_end), 0.014, 0.014), (tuple(c_tip), 0.004, 0.004)], segments=7, mat_idx=m_claw)
    # Rear raptorial dewclaw spur
    d_root = paw + Vector((0.0, 0.05, 0.035))
    d_tip = paw + Vector((0.0, 0.13, 0.005))
    _add_elliptic_tube(bm, [(tuple(d_root), 0.016, 0.016), (tuple(d_tip), 0.004, 0.004)], segments=6, mat_idx=m_claw)
    return {"top": hip, "mid": elbow, "ank": Vector((paw.x, paw.y, 0.14)), "toe": paw + Vector((0.0, -0.18, -0.02))}


def _graft_ai_head(
    ai_head_path: str,
    col: bpy.types.Collection,
    head_base: Vector,
    head_scale: float,
    arm_obj: bpy.types.Object,
) -> bpy.types.Object | None:
    """Optional hybrid workflow: import an AI-sculpted dragon head GLB, clean & weld it, align to `head_base`,
    and bind 100% cleanly to the `Head` bone of our procedural articulated body!"""
    if not ai_head_path or not os.path.isfile(ai_head_path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(ai_head_path))
    added = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in added if o.type == "MESH"]
    if not meshes:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    hobj = bpy.context.view_layer.objects.active
    hobj.name = "DragonHybridAIHead"
    for o in added:
        if o != hobj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    for c in list(hobj.users_collection):
        c.objects.unlink(hobj)
    link_to_collection(hobj, col)

    corners = [hobj.matrix_world @ Vector(c) for c in hobj.bound_box]
    mn = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    mx = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    dims = mx - mn
    target_len = 0.56 * head_scale
    s = target_len / max(0.05, dims.y)
    hobj.scale = (s, s, s)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    corners = [hobj.matrix_world @ Vector(c) for c in hobj.bound_box]
    mn = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    mx = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    hobj.location = Vector((-0.5 * (mn.x + mx.x), head_base.y - mx.y * 0.72, head_base.z - 0.5 * (mn.z + mx.z)))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Bind 100% rigidly to Head bone
    vg = hobj.vertex_groups.new(name="Head")
    vg.add(list(range(len(hobj.data.vertices))), 1.0, "REPLACE")
    hobj.parent = arm_obj
    mod = hobj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    print(f"[DRAGON-HYBRID] Grafted AI sculpted head from {ai_head_path} onto Head bone.")
    return hobj


def build_stage_dragon(
    stage: int,
    mats: dict[str, bpy.types.Material],
    ai_head_path: str = "",
) -> bpy.types.Collection:
    prof = STAGE_PROFILES[stage]
    col = get_or_create_collection(f"col_{prof['slug']}")
    mat_list = [
        mats["obsidian"], mats["ventral_plate"], mats["royal_gold"],
        mats["ember_glow"], mats["wing_mem"], mats["horn_claw"], mats["mouth_dark"],
    ]

    bl = float(prof["body_len"])
    cb = float(prof["chest_bulge"])
    nl = float(prof["neck_len"])
    nt = float(prof["neck_thick"])
    hs = float(prof["head_scale"])
    sl = float(prof["snout_len"])
    es = float(prof["eye_scale"])
    hr = float(prof["horn_scale"])
    fs = float(prof["frill_scale"])
    tl = float(prof["tail_len"])
    tbs = float(prof["tail_blade_scale"])
    sp = float(prof["spine_scale"])

    bm = bmesh.new()

    # 1. Sculpted Torso + Stage-Proportioned S-Neck + 4-Segment Whip Tail
    n_base_y = -0.37 * bl
    n_base_z = 0.84
    n_top_y = n_base_y - 0.17 * nl
    n_top_z = n_base_z + 0.54 * nl
    head_base = Vector((0.0, n_top_y, n_top_z))

    t1_p = Vector((0.0, 0.56 * bl + 0.32 * tl, 0.54))
    t2_p = Vector((0.0, 0.56 * bl + 0.66 * tl, 0.45 if stage > 1 else 0.58))
    t3_p = Vector((0.0, 0.56 * bl + 1.00 * tl, 0.52 if stage > 1 else 0.78))
    t4_p = Vector((0.0, 0.56 * bl + 1.32 * tl, 0.68 if stage > 1 else 1.04))

    # Sculpted athletic torso (deep pectoral sternum keel -> lean feline waist -> powerful haunches) + graceful S-neck
    spine_stations = [
        (tuple(t4_p), 0.016, 0.018),
        (tuple(t3_p), 0.036, 0.040),
        (tuple(t2_p), 0.062, 0.068),
        (tuple(t1_p), 0.096, 0.104),
        ((0.0, 0.56 * bl, 0.62), 0.134 * cb, 0.142 * cb),
        ((0.0, 0.34 * bl, 0.68), 0.178 * cb, 0.174 * cb),
        ((0.0, 0.12 * bl, 0.70), 0.126 * cb, 0.132 * cb),  # Lean athletic feline waist pinch!
        ((0.0, -0.08 * bl, 0.71), 0.192 * cb, 0.218 * cb),
        ((0.0, -0.27 * bl, 0.73), 0.222 * cb, 0.252 * cb),  # Deep armored pectoral keel!
        ((0.0, n_base_y, n_base_z), 0.122 * nt, 0.138 * nt),
        ((0.0, n_base_y - 0.09 * nl, n_base_z + 0.15 * nl), 0.090 * nt, 0.104 * nt),
        ((0.0, n_base_y - 0.11 * nl, n_base_z + 0.31 * nl), 0.076 * nt, 0.088 * nt),
        ((0.0, n_base_y - 0.09 * nl, n_base_z + 0.45 * nl), 0.070 * nt, 0.078 * nt),
        (tuple(head_base), 0.076 * hs, 0.078 * hs),
    ]
    _add_elliptic_tube(bm, spine_stations, segments=16, mat_idx=0)
    # Sculpted lower sternum keel ridge for heroic predator chest silhouette
    _add_elliptic_tube(
        bm,
        [
            ((0.0, -0.40 * bl, 0.68), 0.055 * cb, 0.068 * cb),
            ((0.0, -0.26 * bl, 0.54), 0.078 * cb, 0.086 * cb),
            ((0.0, -0.08 * bl, 0.55), 0.062 * cb, 0.060 * cb),
            ((0.0, 0.08 * bl, 0.60), 0.036 * cb, 0.036 * cb),
        ],
        segments=10,
        mat_idx=1,
    )

    # Muscular scapulae & haunch flares
    for sx in (-1.0, 1.0):
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.055 * cb, n_base_y - 0.04 * nl, n_base_z + 0.12 * nl), 0.044 * cb, 0.042 * cb),
                ((sx * 0.108 * cb, -0.27 * bl, 0.85), 0.070 * cb, 0.060 * cb),
                ((sx * 0.132 * cb, -0.14 * bl, 0.87), 0.074 * cb, 0.062 * cb),
                ((sx * 0.110 * cb, 0.02 * bl, 0.82), 0.056 * cb, 0.048 * cb),
            ],
            segments=10,
            mat_idx=0,
        )
        _add_elliptic_tube(
            bm,
            [
                ((sx * 0.12 * cb, 0.22 * bl, 0.74), 0.068 * cb, 0.066 * cb),
                ((sx * 0.14 * cb, 0.36 * bl, 0.72), 0.078 * cb, 0.074 * cb),
                ((sx * 0.10 * cb, 0.48 * bl, 0.67), 0.052 * cb, 0.050 * cb),
            ],
            segments=10,
            mat_idx=0,
        )

    # 2. Flush-Hugging Overlapping Ventral Obsidian Scutes + Subtle Recessed Antique-Gold Ember Seams
    # (No sticking-out yellow dashes — overlapping dark armor plates with narrow recessed royal-gold filigree rims!)
    chevron_specs = [
        (n_base_y - 0.14 * nl, n_base_z + 0.34 * nl, 0.056 * nt, 0.044, -0.18, 0.036, 0.018, 0.012, False),
        (n_base_y - 0.15 * nl, n_base_z + 0.21 * nl, 0.070 * nt, 0.052, 0.02, 0.046, 0.022, 0.014, True),
        (n_base_y - 0.11 * nl, n_base_z + 0.07 * nl, 0.092 * cb, 0.064, 0.28, 0.058, 0.026, 0.016, True),
        (-0.42 * bl, 0.74, 0.122 * cb, 0.076, 0.56, 0.076, 0.030, 0.018, True),
        (-0.32 * bl, 0.60, 0.136 * cb, 0.080, 0.88, 0.086, 0.028, 0.018, True),
        (-0.18 * bl, 0.52, 0.122 * cb, 0.074, 1.18, 0.076, 0.024, 0.016, False),
    ]
    for py, pz, hw, ph, tilt, wb, vdip, th, has_em in chevron_specs:
        _add_curved_chevron_plate(
            bm, Vector((0.0, py, pz)), hw, ph, tilt, wb, vdip, th,
            mat_plate=1, mat_ember=2, add_ember=has_em,
        )

    # 3. Stage-Sculpted Reptilian Skull, Hooded Orbital Sockets & Articulated Jaw (or seamless --ai-head!)
    use_ai_head = bool(ai_head_path and os.path.isfile(ai_head_path))
    bm_jaw = bmesh.new()
    bm_crests = bmesh.new()
    hc = head_base + Vector((0.0, -0.02 * hs, 0.04 * hs))
    if not use_ai_head:
        # Tapered angular dragon cranium -> sculpted nasal bridge -> wedge snout (NOT a sausage capsule!)
        _add_elliptic_tube(
            bm,
            [
                (tuple(hc + Vector((0.0, 0.05 * hs, 0.01 * hs))), 0.112 * hs, 0.086 * hs),
                (tuple(hc + Vector((0.0, -0.08 * hs, 0.02 * hs))), 0.118 * hs, 0.084 * hs),
                (tuple(hc + Vector((0.0, -0.22 * hs * sl, -0.005 * hs))), 0.072 * hs, 0.056 * hs),
                (tuple(hc + Vector((0.0, -0.36 * hs * sl, -0.018 * hs))), 0.052 * hs, 0.042 * hs),
                (tuple(hc + Vector((0.0, -0.48 * hs * sl, -0.032 * hs))), 0.032 * hs, 0.026 * hs),
            ],
            segments=12,
            mat_idx=0,
        )
        # Sculpted upper nasal keel ridge + flared snout muzzle bridge
        _add_elliptic_tube(
            bm,
            [
                (tuple(hc + Vector((0.0, -0.10 * hs, 0.076 * hs))), 0.034 * hs, 0.022 * hs),
                (tuple(hc + Vector((0.0, -0.26 * hs * sl, 0.044 * hs))), 0.026 * hs, 0.018 * hs),
                (tuple(hc + Vector((0.0, -0.42 * hs * sl, 0.012 * hs))), 0.020 * hs, 0.014 * hs),
            ],
            segments=8,
            mat_idx=0,
        )
        bm_add_box(bm, (0.072 * hs, 0.24 * hs * sl, 0.016 * hs), center=tuple(hc + Vector((0.0, -0.26 * hs * sl, -0.056 * hs))), mat_idx=6)

        # Articulated Lower Jaw with sculpted chin keel & interlocking fangs
        _add_elliptic_tube(
            bm_jaw,
            [
                (tuple(hc + Vector((0.0, -0.06 * hs, -0.086 * hs))), 0.076 * hs, 0.036 * hs),
                (tuple(hc + Vector((0.0, -0.21 * hs * sl, -0.098 * hs))), 0.056 * hs, 0.032 * hs),
                (tuple(hc + Vector((0.0, -0.35 * hs * sl, -0.096 * hs))), 0.040 * hs, 0.024 * hs),
                (tuple(hc + Vector((0.0, -0.45 * hs * sl, -0.080 * hs))), 0.022 * hs, 0.016 * hs),
            ],
            segments=10,
            mat_idx=0,
        )
        if stage >= 2:
            _add_dorsal_spike(bm_jaw, hc + Vector((0.0, -0.33 * hs * sl, -0.118 * hs)), hc + Vector((0.0, -0.28 * hs * sl, -0.185 * hs)), 0.014 * hs, 0.020 * hs, 5)
            for tx_s in (-1.0, 1.0):
                for ty_off in (-0.39, -0.31, -0.23):
                    p_t = hc + Vector((tx_s * 0.028 * hs, ty_off * hs * sl, -0.072 * hs))
                    _add_dorsal_spike(bm_jaw, p_t, p_t + Vector((0.0, -0.008 * hs, 0.024 * hs)), 0.0055 * hs, 0.0055 * hs, 5)

        for sx in (-1.0, 1.0):
            # Deep-set Hooded Almond Amber Eye + Vertical Slit Pupil (framed by sculpted upper/lower reptilian lids!)
            eye_p = hc + Vector((sx * 0.072 * hs, -0.17 * hs * sl, 0.002 * hs))
            bm_add_sphere(bm, 0.025 * hs * es, center=tuple(eye_p), scale=(0.56, 1.24, 0.72), subdivisions=2, mat_idx=3)
            bm_add_sphere(bm, 0.012 * hs * es, center=tuple(eye_p + Vector((sx * 0.012 * hs * es, -0.005 * hs, 0.0))), scale=(0.42, 0.36, 1.32), subdivisions=1, mat_idx=6)

            # Heavy sculpted overhanging supraorbital brow ridge + slim antique royal-gold brow filigree inlay!
            brow_pts = [
                hc + Vector((sx * 0.044 * hs, -0.27 * hs * sl, 0.014 * hs)),
                hc + Vector((sx * 0.088 * hs, -0.18 * hs * sl, 0.042 * hs)),
                hc + Vector((sx * 0.112 * hs, -0.05 * hs, 0.048 * hs)),
            ]
            _add_elliptic_tube(
                bm,
                [(tuple(brow_pts[0]), 0.016 * hs, 0.015 * hs), (tuple(brow_pts[1]), 0.026 * hs, 0.020 * hs), (tuple(brow_pts[2]), 0.024 * hs, 0.018 * hs)],
                segments=8,
                mat_idx=0,
            )
            # Lower eyelid & sculpted jugal cheekbone flare (hugs eye socket cleanly!)
            _add_elliptic_tube(
                bm,
                [
                    (tuple(hc + Vector((sx * 0.048 * hs, -0.25 * hs * sl, -0.022 * hs))), 0.014 * hs, 0.012 * hs),
                    (tuple(hc + Vector((sx * 0.086 * hs, -0.16 * hs * sl, -0.028 * hs))), 0.020 * hs, 0.016 * hs),
                    (tuple(hc + Vector((sx * 0.114 * hs, -0.04 * hs, -0.020 * hs))), 0.026 * hs, 0.020 * hs),
                ],
                segments=8,
                mat_idx=0,
            )
            # Delicate royal-gold orbital filigree accent hugging the cheek/brow crest
            _add_elliptic_tube(
                bm,
                [
                    (tuple(brow_pts[0] + Vector((sx * 0.005 * hs, 0.0, 0.014 * hs))), 0.006 * hs, 0.006 * hs),
                    (tuple(brow_pts[1] + Vector((sx * 0.008 * hs, 0.0, 0.016 * hs))), 0.007 * hs, 0.007 * hs),
                    (tuple(brow_pts[2] + Vector((sx * 0.006 * hs, 0.0, 0.014 * hs))), 0.006 * hs, 0.006 * hs),
                ],
                segments=6,
                mat_idx=2,
            )
            # Flared carved nostril boss
            bm_add_sphere(bm, 0.018 * hs, center=tuple(hc + Vector((sx * 0.032 * hs, -0.40 * hs * sl, -0.014 * hs))), scale=(0.75, 1.35, 0.85), subdivisions=2, mat_idx=0)
            bm_add_sphere(bm, 0.008 * hs, center=tuple(hc + Vector((sx * 0.038 * hs, -0.42 * hs * sl, -0.014 * hs))), scale=(0.55, 1.10, 0.65), subdivisions=1, mat_idx=6)

            # Burnished Royal-Gold Basal Horn Collar + Primary Swept S-Curved Horn!
            h_base = hc + Vector((sx * 0.068 * hs, -0.03 * hs, 0.056 * hs))
            _add_elliptic_tube(
                bm,
                [
                    (tuple(h_base), 0.044 * hs * max(0.65, hr ** 0.5), 0.040 * hs * max(0.65, hr ** 0.5)),
                    (tuple(h_base + Vector((sx * 0.016 * hr, 0.07 * hr, 0.026 * hr))), 0.040 * hs * max(0.65, hr ** 0.5), 0.036 * hs * max(0.65, hr ** 0.5)),
                ],
                segments=9,
                mat_idx=2,
            )
            _add_elliptic_tube(
                bm,
                [
                    (tuple(h_base), 0.037 * hs * max(0.65, hr ** 0.5), 0.033 * hs * max(0.65, hr ** 0.5)),
                    (tuple(h_base + Vector((sx * 0.048 * hr, 0.20 * hr, 0.075 * hr))), 0.030 * hs * max(0.6, hr ** 0.5), 0.027 * hs * max(0.6, hr ** 0.5)),
                    (tuple(h_base + Vector((sx * 0.082 * hr, 0.42 * hr, 0.175 * hr))), 0.020 * hs, 0.018 * hs),
                    (tuple(h_base + Vector((sx * 0.095 * hr, 0.56 * hr, 0.340 * hr))), 0.007, 0.007),
                ],
                segments=9,
                mat_idx=5,
            )

            # Stage 4 Awakened Sovereign: QUADRUPLE ROYAL CROWN HORNS + Second Gold Ring!
            if bool(prof["quad_horns"]):
                h2_base = hc + Vector((sx * 0.098 * hs, -0.06 * hs, 0.025 * hs))
                _add_elliptic_tube(
                    bm,
                    [
                        (tuple(h2_base), 0.028 * hs, 0.026 * hs),
                        (tuple(h2_base + Vector((sx * 0.035, 0.05, 0.02))), 0.026 * hs, 0.024 * hs),
                    ],
                    segments=8,
                    mat_idx=2,
                )
                _add_elliptic_tube(
                    bm,
                    [
                        (tuple(h2_base), 0.024 * hs, 0.022 * hs),
                        (tuple(h2_base + Vector((sx * 0.095, 0.14, 0.08))), 0.018 * hs, 0.016 * hs),
                        (tuple(h2_base + Vector((sx * 0.165, 0.28, 0.22))), 0.006, 0.006),
                    ],
                    segments=8,
                    mat_idx=5,
                )

            # Sleek Swept-Back Cheek Frill Blades
            for fz_o, fy_o, flen, fx_out in ((-0.01, 0.02, 0.16, 0.036), (-0.06, 0.02, 0.14, 0.032), (-0.11, 0.00, 0.11, 0.026)):
                b_pt = hc + Vector((sx * 0.086 * hs, fy_o * hs, fz_o * hs))
                t_pt = b_pt + Vector((sx * fx_out * fs, flen * fs, 0.040 * fs))
                _add_elliptic_tube(bm, [(tuple(b_pt), 0.015 * hs, 0.013 * hs), (tuple(b_pt.lerp(t_pt, 0.55)), 0.010 * hs, 0.009 * hs), (tuple(t_pt), 0.003, 0.003)], segments=6, mat_idx=5)

        # Crisp Un-Subsurfed Beveled Royal-Gold Forehead Diamond Crest
        cr_c = hc + Vector((0.0, -0.14 * hs * sl, 0.082 * hs))
        cr_rot = Euler((-0.34, 0.0, 0.0), "XYZ").to_matrix()
        cs = 1.05 * hs
        vc_f = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.084 * cs, 0.002))))
        vc_b = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, 0.090 * cs, 0.004))))
        vc_l = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.040 * cs, -0.005, -0.002))))
        vc_r = bm_crests.verts.new(cr_c + (cr_rot @ Vector((-0.040 * cs, -0.005, -0.002))))
        vc_u = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.002, 0.024 * cs))))
        vc_d = bm_crests.verts.new(cr_c + (cr_rot @ Vector((0.0, -0.002, -0.016 * cs))))
        for tri_c_f in (
            (vc_f, vc_u, vc_l), (vc_f, vc_r, vc_u), (vc_u, vc_b, vc_l), (vc_u, vc_r, vc_b),
            (vc_f, vc_l, vc_d), (vc_f, vc_d, vc_r), (vc_d, vc_l, vc_b), (vc_d, vc_b, vc_r),
        ):
            f = bm_crests.faces.new(tri_c_f)
            f.material_index = 2
            f.smooth = False

    # 4. Dorsal Spine Ridge Fins along Neck & Tail (saddle zone -0.16..0.06 kept sleek for rider!)
    neck_crest_pts = [
        (0.95, 2), (0.74, 2), (0.52, 5), (0.30, 5), (0.10, 5),
    ]
    for frac, mi in neck_crest_pts:
        bp = Vector((0.0, n_base_y - 0.08 * nl * frac + 0.04, n_base_z + 0.52 * nl * frac))
        tp = bp + Vector((0.0, 0.10 * sp, 0.08 * sp))
        _add_dorsal_spike(bm, bp, tp, 0.015 * sp, 0.026 * sp, mi)

    tail_crest_pts = [
        (Vector((0.0, 0.16 * bl, 0.83)), 5),
        (Vector((0.0, 0.36 * bl, 0.82)), 5),
        (Vector((0.0, 0.56 * bl, 0.74)), 5),
        (t1_p + Vector((0.0, 0.0, 0.09)), 5),
        (t2_p + Vector((0.0, 0.0, 0.07)), 2),
        (t3_p + Vector((0.0, 0.0, 0.05)), 2),
    ]
    for bp, mi in tail_crest_pts:
        tp = bp + Vector((0.0, 0.09 * sp, 0.09 * sp))
        _add_dorsal_spike(bm, bp, tp, 0.016 * sp, 0.030 * sp, mi)

    # 5. Burnished Royal-Gold Tail Spearhead Blade (heart-spade on Stage 1, ornate halberd-blade on Stage 4!)
    tb_base = t4_p + Vector((0.0, -0.06, -0.02))
    tb_dir = (t4_p - t3_p).normalized()
    tb_mid = tb_base + tb_dir * (0.28 * tbs)
    tb_tip = tb_base + tb_dir * (0.64 * tbs)
    v_b = bm_crests.verts.new(tb_base)
    v_t = bm_crests.verts.new(tb_tip)
    v_l = bm_crests.verts.new(tb_mid + Vector((0.17 * tbs, -0.03, 0.015)))
    v_r = bm_crests.verts.new(tb_mid + Vector((-0.17 * tbs, -0.03, 0.015)))
    v_u = bm_crests.verts.new(tb_mid + Vector((0.0, -0.02, 0.044 * tbs)))
    v_d = bm_crests.verts.new(tb_mid + Vector((0.0, -0.02, -0.038 * tbs)))
    for tri_f in (
        (v_b, v_u, v_l), (v_b, v_r, v_u), (v_u, v_t, v_l), (v_u, v_r, v_t),
        (v_b, v_l, v_d), (v_b, v_d, v_r), (v_d, v_l, v_t), (v_d, v_t, v_r),
    ):
        f = bm_crests.faces.new(tri_f)
        f.material_index = 2
        f.smooth = False
    if stage >= 3:
        for sx in (-1.0, 1.0):
            _add_dorsal_spike(bm_crests, tb_base + Vector((sx * 0.03, 0.06, 0.02)), tb_mid + Vector((sx * 0.21 * tbs, -0.08, -0.02)), 0.017 * tbs, 0.034 * tbs, 2)

    # 6. Wings & Legs
    wing_l = _add_stage_wing_side(bm, 1.0, prof, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)
    wing_r = _add_stage_wing_side(bm, -1.0, prof, m_obsidian=0, m_gold=2, m_mem=4, m_claw=5)
    leg_fl = _add_stage_leg(bm, 1.0, True, prof, m_obsidian=0, m_claw=5)
    leg_fr = _add_stage_leg(bm, -1.0, True, prof, m_obsidian=0, m_claw=5)
    leg_bl = _add_stage_leg(bm, 1.0, False, prof, m_obsidian=0, m_claw=5)
    leg_br = _add_stage_leg(bm, -1.0, False, prof, m_obsidian=0, m_claw=5)

    obj = make_mesh_object("dragon_golden_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 2.7)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    jaw_obj = None
    if len(bm_jaw.verts) > 0:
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
    else:
        bm_jaw.free()

    crest_obj = make_mesh_object("dragon_crests_mesh", bm_crests, col, mat=mat_list)
    uv_box_project(crest_obj, 2.0)
    tri_c = crest_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_c.quad_method = "BEAUTY"
    bake_all_modifiers(crest_obj)

    bake_collection_vertex_ao(col, samples=16, max_dist=0.85, min_ao=0.54, ground_contact_height=0.0, ground_contact_strength=0.0, apply_mods=False)

    # 7. Canonical 37-Bone DragonRig matching stage proportions exactly!
    neck1_t = Vector((0.0, n_base_y - 0.07 * nl, n_base_z + 0.16 * nl))
    neck2_t = Vector((0.0, n_base_y - 0.10 * nl, n_base_z + 0.36 * nl))
    head_tip = hc + Vector((0.0, -0.46 * hs * sl, -0.02 * hs))

    bones = [
        {"name": "Root", "head": (0.0, 0.04 * bl, 0.70), "tail": (0.0, -0.18 * bl, 0.72), "parent": None},
        {"name": "Pelvis", "head": (0.0, 0.08 * bl, 0.69), "tail": (0.0, 0.48 * bl, 0.64), "parent": "Root"},
        {"name": "Spine", "head": (0.0, 0.06 * bl, 0.69), "tail": (0.0, -0.10 * bl, 0.72), "parent": "Root"},
        {"name": "Chest", "head": (0.0, -0.10 * bl, 0.72), "tail": (0.0, n_base_y, 0.80), "parent": "Spine"},
        {"name": "Neck1", "head": (0.0, n_base_y, 0.80), "tail": tuple(neck1_t), "parent": "Chest"},
        {"name": "Neck2", "head": tuple(neck1_t), "tail": tuple(neck2_t), "parent": "Neck1"},
        {"name": "Neck3", "head": tuple(neck2_t), "tail": tuple(head_base), "parent": "Neck2"},
        {"name": "Head", "head": tuple(head_base), "tail": tuple(head_tip), "parent": "Neck3"},
        {"name": "Jaw", "head": tuple(hc + Vector((0.0, -0.08 * hs, -0.10 * hs))), "tail": tuple(hc + Vector((0.0, -0.42 * hs * sl, -0.11 * hs))), "parent": "Head"},
        {"name": "Tail1", "head": (0.0, 0.48 * bl, 0.64), "tail": tuple(t1_p), "parent": "Pelvis"},
        {"name": "Tail2", "head": tuple(t1_p), "tail": tuple(t2_p), "parent": "Tail1"},
        {"name": "Tail3", "head": tuple(t2_p), "tail": tuple(t3_p), "parent": "Tail2"},
        {"name": "Tail4", "head": tuple(t3_p), "tail": tuple(tb_tip), "parent": "Tail3"},
    ]
    for tag, wmap, lf, lb in (("L", wing_l, leg_fl, leg_bl), ("R", wing_r, leg_fr, leg_br)):
        bones.extend([
            {"name": f"WingShoulder{tag}", "head": tuple(wmap["sh"]), "tail": tuple(wmap["el"]), "parent": "Chest"},
            {"name": f"WingInner{tag}", "head": tuple(wmap["el"]), "tail": tuple(wmap["wr"]), "parent": f"WingShoulder{tag}"},
            {"name": f"WingOuter{tag}", "head": tuple(wmap["wr"]), "tail": tuple(wmap["outer"]), "parent": f"WingInner{tag}"},
            {"name": f"WingTip{tag}", "head": tuple(wmap["outer"]), "tail": tuple(wmap["tip"]), "parent": f"WingOuter{tag}"},
            {"name": f"WingFinger2{tag}", "head": tuple(wmap["wr"]), "tail": tuple(wmap["f2"]), "parent": f"WingOuter{tag}"},
            {"name": f"WingFinger3{tag}", "head": tuple(wmap["wr"]), "tail": tuple(wmap["f3"]), "parent": f"WingOuter{tag}"},
            {"name": f"LegF{tag}", "head": tuple(lf["top"]), "tail": tuple(lf["mid"]), "parent": "Chest"},
            {"name": f"LegFLow{tag}", "head": tuple(lf["mid"]), "tail": tuple(lf["ank"]), "parent": f"LegF{tag}"},
            {"name": f"LegFPaw{tag}", "head": tuple(lf["ank"]), "tail": tuple(lf["toe"]), "parent": f"LegFLow{tag}"},
            {"name": f"LegB{tag}", "head": tuple(lb["top"]), "tail": tuple(lb["mid"]), "parent": "Pelvis"},
            {"name": f"LegBLow{tag}", "head": tuple(lb["mid"]), "tail": tuple(lb["ank"]), "parent": f"LegB{tag}"},
            {"name": f"LegBPaw{tag}", "head": tuple(lb["ank"]), "tail": tuple(lb["toe"]), "parent": f"LegBLow{tag}"},
        ])

    arm_obj = create_armature_object("DragonRig", bones, col)

    # Smooth anatomical capsules matching stage bones!
    capsules: list[dict] = []
    for b in bones:
        bn = b["name"]
        if bn == "Root":
            continue
        side = "L" if bn.endswith("L") else ("R" if bn.endswith("R") else None)
        rad = 0.24 if "Wing" in bn else (0.19 * cb if bn in ("Chest", "Spine", "Pelvis") else (0.16 * hs if bn == "Head" else 0.12))
        cap: dict[str, object] = {
            "bone": bn,
            "a": b["head"],
            "b": b["tail"],
            "radius": rad,
            "falloff": rad * 0.85,
            "weight_mul": 1.50 if bn in ("Head", "Tail4") or "Wing" in bn else 1.25,
        }
        if side:
            cap["side"] = side
        if "Leg" in bn:
            cap["z_max"] = 0.68
        elif "Wing" in bn:
            cap["z_min"] = 0.36
        capsules.append(cap)

    head_z_cut = head_base.z - 0.04 * hs
    def dragon_weight_rule(co: Vector, mi: int) -> dict[str, float] | None:
        if co.z > head_z_cut and co.y < 0.14 and abs(co.x) < 0.32 * hs:
            return {"Head": 1.0}
        if co.y > t3_p.y - 0.04 and abs(co.x) < 0.32:
            return {"Tail4": 1.0}
        return None

    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, custom_vertex_rule=dragon_weight_rule)
    if jaw_obj is not None:
        vg_j = jaw_obj.vertex_groups.new(name="Jaw")
        vg_j.add(list(range(len(jaw_obj.data.vertices))), 1.0, "REPLACE")
        jaw_obj.parent = arm_obj
        mj = jaw_obj.modifiers.new(name="Armature", type="ARMATURE")
        mj.object = arm_obj
        mj.use_vertex_groups = True

    assign_smooth_bone_weights(
        crest_obj, arm_obj, capsules, max_influences=2,
        custom_vertex_rule=lambda co, _mi: {"Head": 1.0} if co.y < 0.0 else {"Tail4": 1.0},
    )

    if use_ai_head:
        _graft_ai_head(ai_head_path, col, head_base, hs, arm_obj)

    # 8. Bake ALL 7 Canonical Smooth NLA Clips (Open proud GroundIdle wings so head never gets buried!)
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

    def pose_fly_hover(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.10 * math.sin(a - 0.55))
        set_bone_char_rot(arm, "Root", rx_deg=-10.0 + 5.5 * math.sin(a - 0.3))
        set_bone_char_rot(arm, "Spine", rx_deg=2.5 * c)
        set_bone_char_rot(arm, "Chest", rx_deg=3.5 * c)
        set_bone_char_rot(arm, "Pelvis", rx_deg=5.0 - 3.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=7.0 - 4.0 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-3.5 + 3.0 * math.sin(a - 0.4))
        set_bone_char_rot(arm, "Neck3", rx_deg=-2.5 + 2.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Head", rx_deg=6.0 - 3.0 * math.sin(a - 1.0), rz_deg=3.5 * math.sin(a * 0.5))
        set_bone_char_rot(arm, "Jaw", rx_deg=2.0 + 2.0 * max(0.0, s))
        _set_wing_pair(
            arm,
            sh_rx=4.0 * c, sh_ry=12.0 * s + 2.0, sh_rz=-5.0 * c,
            in_rx=7.0 * c, in_ry=24.0 * s + 4.0, in_rz=-9.0 * c,
            out_rx=4.0 * s, out_ry=26.0 * math.sin(a - 0.95) + 9.0, out_rz=-7.0 * math.sin(a - 0.85),
            tip_ry=14.0 * math.sin(a - 1.55), f2_rz=-9.0 * s, f3_rz=-12.0 * s,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=8.0 + 6.0 * math.sin(a - 0.4), rz_deg=5.5 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=5.0 + 8.0 * math.sin(a - 1.0), rz_deg=8.0 * math.sin(a - 0.7))
        set_bone_char_rot(arm, "Tail3", rx_deg=3.5 + 9.0 * math.sin(a - 1.6), rz_deg=10.0 * math.sin(a - 1.4))
        set_bone_char_rot(arm, "Tail4", rx_deg=2.5 + 10.0 * math.sin(a - 2.2), rz_deg=12.0 * math.sin(a - 2.1))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=24.0 + 4.0 * s)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=28.0 + 4.0 * c)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=20.0 + 3.0 * s)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=34.0 + 5.0 * c)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=24.0 + 4.0 * s)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=20.0 + 4.0 * c)

    bake_nla_action(arm_obj, "FlyHover", 28, pose_fly_hover, fps=30, loop=True, step=2)

    def pose_fly_fast(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=-0.08 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Root", rx_deg=10.0 + 3.5 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=2.0 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=14.0 - 2.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=9.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=6.0)
        set_bone_char_rot(arm, "Head", rx_deg=-20.0 + 2.5 * s)
        _set_wing_pair(
            arm,
            sh_rx=4.0 * c, sh_ry=13.0 * s + 3.0, sh_rz=5.0 - 4.0 * c,
            in_rx=9.0 * c, in_ry=28.0 * s + 5.0, in_rz=9.0 - 7.0 * c,
            out_rx=4.0 * s, out_ry=30.0 * math.sin(a - 1.0) + 10.0, out_rz=9.0,
            tip_ry=16.0 * math.sin(a - 1.6), f2_rz=-7.0 * s + 5.0, f3_rz=-9.0 * s + 7.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.0 + 4.5 * math.sin(a - 0.4), rz_deg=6.0 * s)
        set_bone_char_rot(arm, "Tail2", rx_deg=-2.0 + 6.5 * math.sin(a - 1.0), rz_deg=9.0 * math.sin(a - 0.8))
        set_bone_char_rot(arm, "Tail3", rx_deg=-2.0 + 8.0 * math.sin(a - 1.6), rz_deg=11.0 * math.sin(a - 1.5))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 9.0 * math.sin(a - 2.2), rz_deg=13.0 * math.sin(a - 2.1))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=38.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=44.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=28.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=48.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=34.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=30.0)

    bake_nla_action(arm_obj, "FlyFast", 22, pose_fly_fast, fps=30, loop=True, step=1)

    def pose_flame_breath(arm: bpy.types.Object, p: float) -> None:
        if p < 0.25:
            inhale, fire = math.sin((p / 0.25) * math.pi * 0.5), 0.0
        elif p < 0.80:
            inhale, fire = max(0.0, 1.0 - (p - 0.25) * 4.0), 1.0
        else:
            inhale, fire = 0.0, 1.0 - (p - 0.80) / 0.20
        tremor = math.sin(p * math.tau * 5.0) * 2.2 * fire
        set_bone_char_loc(arm, "Root", dy=0.08 * fire, dz=0.05 * inhale)
        set_bone_char_rot(arm, "Root", rx_deg=-14.0 * inhale - 7.0 * fire)
        set_bone_char_rot(arm, "Spine", rx_deg=-5.0 * inhale + 3.5 * fire)
        set_bone_char_rot(arm, "Neck1", rx_deg=-8.0 * inhale + 13.0 * fire)
        set_bone_char_rot(arm, "Neck2", rx_deg=-6.0 * inhale + 8.0 * fire)
        set_bone_char_rot(arm, "Neck3", rx_deg=-5.0 * inhale + 6.0 * fire)
        set_bone_char_rot(arm, "Head", rx_deg=-8.0 * fire + tremor)
        set_bone_char_rot(arm, "Jaw", rx_deg=10.0 * inhale + 40.0 * fire + tremor)
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-7.0 * inhale - 4.0 * fire, sh_rz=9.0 * fire,
            in_rx=0.0, in_ry=-15.0 * inhale - 8.0 * fire, in_rz=15.0 * fire,
            out_rx=0.0, out_ry=-9.0 * fire, out_rz=10.0 * fire,
            tip_ry=-5.0 * fire, f2_rz=-6.0 * fire, f3_rz=-8.0 * fire,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=8.0 * fire)
        set_bone_char_rot(arm, "Tail2", rx_deg=6.0 * fire)

    bake_nla_action(arm_obj, "FlameBreath", 18, pose_flame_breath, fps=30, loop=False, step=1)

    def pose_ground_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        br = math.sin(a * 2.0)
        look = math.sin(a)
        set_bone_char_loc(arm, "Root", dz=0.012 * br)
        set_bone_char_rot(arm, "Spine", rx_deg=-1.5 * br)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.0 * br)
        set_bone_char_rot(arm, "Neck1", rx_deg=1.8 * br, rz_deg=4.0 * look)
        set_bone_char_rot(arm, "Neck2", rx_deg=-1.2 * br, rz_deg=3.5 * look)
        set_bone_char_rot(arm, "Neck3", rx_deg=-0.8 * br, rz_deg=3.5 * look)
        set_bone_char_rot(arm, "Head", rx_deg=1.8 * br, ry_deg=3.0 * look, rz_deg=6.5 * look)
        set_bone_char_rot(arm, "Jaw", rx_deg=1.2 + 1.2 * max(0.0, br))
        # Proud open-arched stance: wings fan cleanly behind shoulders so head/horns read 100% crisp!
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=3.0 + 1.4 * br, sh_rz=-6.0,
            in_rx=1.0, in_ry=2.0 + 1.6 * br, in_rz=-4.0,
            out_rx=0.0, out_ry=6.0 + 1.8 * br, out_rz=3.0,
            tip_ry=4.0, f2_rz=-2.0, f3_rz=-2.0,
        )
        # Graceful sweeping side tail curve so tail & golden blade stay visible from 3/4 view!
        set_bone_char_rot(arm, "Tail1", rz_deg=-14.0 + 5.0 * look)
        set_bone_char_rot(arm, "Tail2", rz_deg=-16.0 + 7.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=-12.0 + 8.5 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=-8.0 + 10.0 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundIdle", 72, pose_ground_idle, fps=30, loop=True, step=4)

    def pose_ground_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        bob = -0.024 * math.cos(a * 2.0)
        set_bone_char_loc(arm, "Root", dx=0.016 * s, dz=bob)
        set_bone_char_rot(arm, "Root", rx_deg=2.0 * math.cos(a * 2.0), ry_deg=2.2 * s, rz_deg=-4.0 * s)
        set_bone_char_rot(arm, "Spine", rz_deg=3.0 * s)
        set_bone_char_rot(arm, "Chest", rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Pelvis", rz_deg=-4.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=4.0 + 3.0 * math.cos(a * 2.0), rz_deg=-3.0 * s)
        set_bone_char_rot(arm, "Neck2", rx_deg=-2.5 - 2.0 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Head", rx_deg=-2.0, rz_deg=-2.5 * s)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegBR", "LegBLowR", "LegBPawR", a + 0.35),
            ("LegFR", "LegFLowR", "LegFPawR", a + math.pi),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi + 0.35),
        ):
            sp_v, cp_v = math.sin(ph), math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-20.0 * sp_v)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp_v) * 32.0 + 4.0)
            set_bone_char_rot(arm, paw_name, rx_deg=14.0 * max(0.0, cp_v) - 6.0 * max(0.0, sp_v))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-6.0 + 2.0 * math.sin(a * 2.0 - 0.3), sh_rz=5.0,
            in_rx=1.5, in_ry=-3.5 + 3.0 * math.sin(a * 2.0 - 0.6), in_rz=7.0,
            out_rx=0.0, out_ry=12.0 + 3.5 * math.sin(a * 2.0 - 1.0), out_rz=6.0,
            tip_ry=5.0, f2_rz=-2.0, f3_rz=-2.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-2.5, rz_deg=6.5 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=8.5 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=10.5 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=12.5 * math.sin(a - 1.8))

    bake_nla_action(arm_obj, "GroundWalk", 26, pose_ground_walk, fps=30, loop=True, step=2)

    def pose_ground_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.065 * s + 0.025)
        set_bone_char_rot(arm, "Root", rx_deg=5.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=-2.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-3.5 * s)
        set_bone_char_rot(arm, "Pelvis", rx_deg=5.5 * s)
        set_bone_char_rot(arm, "Neck1", rx_deg=8.0 - 3.5 * c)
        set_bone_char_rot(arm, "Neck2", rx_deg=-4.5 + 2.0 * c)
        set_bone_char_rot(arm, "Head", rx_deg=-4.0)
        for leg_name, low_name, paw_name, ph in (
            ("LegFL", "LegFLowL", "LegFPawL", a),
            ("LegFR", "LegFLowR", "LegFPawR", a + 0.25),
            ("LegBL", "LegBLowL", "LegBPawL", a + math.pi),
            ("LegBR", "LegBLowR", "LegBPawR", a + math.pi + 0.25),
        ):
            sp_v, cp_v = math.sin(ph), math.cos(ph)
            set_bone_char_rot(arm, leg_name, rx_deg=-32.0 * sp_v - 4.0)
            set_bone_char_rot(arm, low_name, rx_deg=max(0.0, cp_v) * 44.0 + 6.0)
            set_bone_char_rot(arm, paw_name, rx_deg=18.0 * max(0.0, cp_v) - 7.0 * max(0.0, sp_v))
        _set_wing_pair(
            arm,
            sh_rx=0.0, sh_ry=-8.0 + 3.0 * s, sh_rz=6.0,
            in_rx=1.5, in_ry=-4.0 + 4.0 * s, in_rz=7.0,
            out_rx=0.0, out_ry=14.0 + 5.0 * c, out_rz=6.0,
            tip_ry=5.0, f2_rz=-3.0, f3_rz=-3.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5 + 5.0 * s, rz_deg=5.0 * c)
        set_bone_char_rot(arm, "Tail2", rx_deg=-2.0 + 6.5 * math.sin(a - 0.6), rz_deg=7.5 * math.sin(a - 0.5))
        set_bone_char_rot(arm, "Tail3", rx_deg=-1.5 + 7.5 * math.sin(a - 1.2), rz_deg=9.0 * math.sin(a - 1.0))
        set_bone_char_rot(arm, "Tail4", rx_deg=-1.0 + 8.5 * math.sin(a - 1.8), rz_deg=11.0 * math.sin(a - 1.6))

    bake_nla_action(arm_obj, "GroundRun", 18, pose_ground_run, fps=30, loop=True, step=1)

    def pose_fly_glide(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s, c = math.sin(a), math.cos(a)
        set_bone_char_loc(arm, "Root", dz=0.045 * s)
        set_bone_char_rot(arm, "Root", rx_deg=5.5 + 2.2 * c)
        set_bone_char_rot(arm, "Neck1", rx_deg=12.0)
        set_bone_char_rot(arm, "Neck2", rx_deg=8.0)
        set_bone_char_rot(arm, "Neck3", rx_deg=5.0)
        set_bone_char_rot(arm, "Head", rx_deg=-18.0 + 2.0 * s, rz_deg=3.0 * s)
        _set_wing_pair(
            arm,
            sh_rx=2.0, sh_ry=-2.0 + 2.0 * s, sh_rz=2.0,
            in_rx=3.0, in_ry=-3.0 + 3.5 * s, in_rz=3.0,
            out_rx=0.0, out_ry=3.0 + 4.5 * math.sin(a - 0.6), out_rz=4.0,
            tip_ry=4.0 * math.sin(a - 1.2), f2_rz=-4.0, f3_rz=-5.0,
        )
        set_bone_char_rot(arm, "Tail1", rx_deg=-3.5, rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Tail2", rz_deg=6.0 * math.sin(a - 0.6))
        set_bone_char_rot(arm, "Tail3", rz_deg=7.5 * math.sin(a - 1.2))
        set_bone_char_rot(arm, "Tail4", rz_deg=9.0 * math.sin(a - 1.8))
        for tag in ("L", "R"):
            set_bone_char_rot(arm, f"LegF{tag}", rx_deg=34.0)
            set_bone_char_rot(arm, f"LegFLow{tag}", rx_deg=42.0)
            set_bone_char_rot(arm, f"LegFPaw{tag}", rx_deg=26.0)
            set_bone_char_rot(arm, f"LegB{tag}", rx_deg=46.0)
            set_bone_char_rot(arm, f"LegBLow{tag}", rx_deg=32.0)
            set_bone_char_rot(arm, f"LegBPaw{tag}", rx_deg=26.0)

    bake_nla_action(arm_obj, "FlyGlide", 32, pose_fly_glide, fps=30, loop=True, step=2)

    return col


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Build 4 distinct stylized hybrid/procedural Golden Dragon growth stages.")
    p.add_argument("--stage", type=int, choices=[0, 1, 2, 3, 4], default=0, help="Stage 1-4, or 0 for all 4 stages")
    p.add_argument("--out-dir", default="assets/3d/dragons", help="Output directory for dragon_stage*.glb")
    p.add_argument("--tex-dir", default=".tmp/textures", help="Shared procedural PBR texture directory")
    p.add_argument("--qa-dir", default="", help="Optional QA studio render folder")
    p.add_argument("--ai-head", default="", help="Optional AI-sculpted head GLB to graft onto Head bone")
    args = p.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.normpath(os.path.join(repo_root, args.out_dir))
    tex_dir = os.path.normpath(os.path.join(repo_root, args.tex_dir))
    os.makedirs(out_dir, exist_ok=True)

    stages = [1, 2, 3, 4] if args.stage == 0 else [args.stage]
    # Refresh dragon_obsidian cache so updated matte-satin stylized scale textures always apply!
    for f_old in ("dragon_obsidian_albedo.png", "dragon_obsidian_rough.png", "dragon_obsidian_normal.png"):
        p_old = os.path.join(tex_dir, f_old)
        if os.path.exists(p_old):
            try:
                os.remove(p_old)
            except OSError:
                pass
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=None, size=1024, force=False)

    for st in stages:
        clear_scene()
        mats = _create_stylized_dragon_materials(tex_paths, st)
        col = build_stage_dragon(st, mats, ai_head_path=args.ai_head)
        slug = str(STAGE_PROFILES[st]["slug"])
        out_glb = os.path.join(out_dir, f"{slug}.glb")
        tmp_glb = os.path.join(out_dir, f".{slug}.tmp.glb")
        if os.path.exists(tmp_glb):
            os.remove(tmp_glb)
        metrics = export_rigged_collection_glb(col, tmp_glb)
        os.replace(tmp_glb, out_glb)
        print(f"[HYBRID-DRAGON] Stage {st} exported -> {out_glb} | {metrics}")

        if args.qa_dir:
            arm_obj = next((o for o in col.objects if o.type == "ARMATURE"), None)
            if arm_obj and arm_obj.animation_data:
                for tr in arm_obj.animation_data.nla_tracks:
                    if tr.name == "GroundIdle" and tr.strips:
                        arm_obj.animation_data.action = tr.strips[0].action
                        bpy.context.scene.frame_set(18)
                        break
            qa_abs = os.path.abspath(os.path.join(repo_root, args.qa_dir))
            os.makedirs(qa_abs, exist_ok=True)
            setup_temp_studio_and_render(col, qa_abs, f"hybrid_stage{st}", views=["front", "iso_34"])


if __name__ == "__main__":
    main()
