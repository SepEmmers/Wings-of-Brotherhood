"""Blender 4.5 sculpted, Armature-rigged, NLA-animated Character Builder for the 3D Medieval Flemish Village PoC.

Upgrades all three living humanoids from stiff primitive mannequins to cohesive, sculpted, smoothly skinned
`Skeleton3D` + `AnimationPlayer` game characters:
  - `char_boy_3d.glb`      — Canonical Protagonist (emerald wool coat with split tails, cream cravat, leather
                             baldric & brass buckle, slate trousers, cuffed riding boots, tousled chestnut hair)
  - `char_villager_3d.glb` — Canonical Flemish Villager (burgundy laced bodice, smooth puffed-to-tapered sleeves,
                             pleated long skirt, cream linen apron & tied sash, white Flemish coif cap)
  - `char_watchman_3d.glb` — Canonical Bruges Watchman (crimson coat, riveted leather cuirass & pauldrons,
                             brushed iron kettle helm, steel halberd in HandR, glowing brass lantern in HandL)

Every character is built in a clean 38-deg A-pose with seamless shoulder-to-sleeve flow (ZERO ball-joint bumps!),
sculpted facial planes & multi-lock hair, smooth capsule skinning weights, and 10 fluid keyframed NLA animation clips:
  Idle, Walk, Run, Jump, Roll, CarryIdle, CarryWalk, Greet, Shove, Flee.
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

from pbr_textures import generate_all_textures, make_pbr_material
from blender_kit_utils import (
    bake_all_modifiers,
    bake_collection_vertex_ao,
    bm_add_box,
    bm_add_cylinder,
    bm_add_sphere,
    clear_scene,
    get_or_create_collection,
    link_to_collection,
    make_mesh_object,
    set_radial_normals,
    setup_temp_studio_and_render,
    uv_box_project,
)


def bm_add_loft_tube(
    bm: bmesh.types.BMesh,
    stations: list[tuple[tuple[float, float, float], float, float]],
    segments: int = 12,
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    """Loft a smooth elliptical organic tube along `[(center_xyz, rx, ry), ...]` with parallel-transport frames."""
    pts = [Vector(s[0]) for s in stations]
    n = len(pts)
    if n < 2:
        return
    # Compute smooth tangents + twist-free parallel transport frames
    tangents: list[Vector] = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-6:
            t = Vector((0.0, 0.0, 1.0))
        else:
            t.normalize()
        tangents.append(t)

    # Initial frame
    t0 = tangents[0]
    ref = Vector((1.0, 0.0, 0.0)) if abs(t0.x) < 0.85 else Vector((0.0, 1.0, 0.0))
    u = (ref - t0 * ref.dot(t0)).normalized()
    v = t0.cross(u).normalized()

    rings: list[list[tuple[float, float, float]]] = []
    for i in range(n):
        if i > 0:
            ti = tangents[i]
            u = u - ti * u.dot(ti)
            if u.length < 1e-5:
                ref = Vector((1.0, 0.0, 0.0)) if abs(ti.x) < 0.85 else Vector((0.0, 1.0, 0.0))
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
from blender_rig_utils import (
    assign_smooth_bone_weights,
    bake_nla_action,
    create_armature_object,
    export_rigged_collection_glb,
    set_arm_pose_anatomical,
    set_bone_char_loc,
    set_bone_char_rot,
)
from blender_mocap_retarget import bake_mocap_nla_action, load_motion_clip


def _srgb(r: float, g: float, b: float, a: float = 1.0) -> tuple[float, float, float, float]:
    def _lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (_lin(r), _lin(g), _lin(b), a)


def _create_char_materials(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    return {
        "skin": make_pbr_material("Mat_Char_Skin", tex_paths["skin_warm"], roughness=0.58, normal_strength=0.45),
        "skin_shadow": make_pbr_material("Mat_Char_SkinBlush", None, base_color=_srgb(0.76, 0.54, 0.44), roughness=0.62),
        "skin_lip": make_pbr_material("Mat_Char_Lip", None, base_color=_srgb(0.68, 0.43, 0.37), roughness=0.50),
        "eye_white": make_pbr_material("Mat_Char_Sclera", None, base_color=_srgb(0.95, 0.93, 0.90), roughness=0.18),
        "eye_iris": make_pbr_material("Mat_Char_IrisWarm", None, base_color=_srgb(0.24, 0.16, 0.09), roughness=0.10),
        "eye_iris_blue": make_pbr_material("Mat_Char_IrisBlueHazel", None, base_color=_srgb(0.26, 0.36, 0.42), roughness=0.10),
        "eye_pupil": make_pbr_material("Mat_Char_Pupil", None, base_color=_srgb(0.04, 0.04, 0.05), roughness=0.06),
        "hair_chestnut": make_pbr_material("Mat_Char_HairBrownShort", tex_paths["hair_brown_short"], roughness=0.78, specular=0.15, normal_strength=1.15),
        "hair_dark": make_pbr_material("Mat_Char_HairDark", tex_paths["hair_dark_strands"], roughness=0.78, specular=0.15, normal_strength=1.05),
        "hair_card_crew": make_pbr_material(
            "Mat_HairCard_CrewBrown",
            tex_paths["hair_card_crew_brown"],
            roughness=0.74,
            specular=0.12,
            normal_strength=0.95,
            alpha_clip=True,
            alpha_threshold=0.32,
            double_sided=True,
            use_vertex_ao=True,
        ),
        "hair_card_brunette": make_pbr_material(
            "Mat_HairCard_Brunette",
            tex_paths["hair_card_ribbon_brunette"],
            roughness=0.58,
            specular=0.18,
            normal_strength=1.00,
            alpha_clip=True,
            alpha_threshold=0.34,
            double_sided=True,
            use_vertex_ao=True,
        ),
        "hair_card_beard": make_pbr_material(
            "Mat_HairCard_BeardDark",
            tex_paths["hair_card_beard_dark"],
            roughness=0.72,
            specular=0.14,
            normal_strength=1.00,
            alpha_clip=True,
            alpha_threshold=0.33,
            double_sided=True,
            use_vertex_ao=True,
        ),
        "boy_coat": make_pbr_material("Mat_Boy_SageEmeraldWool", tex_paths["cloth_sage_wool"], roughness=0.84, normal_strength=0.90),
        "boy_coat_trim": make_pbr_material("Mat_Boy_CoatTrim", None, base_color=_srgb(0.11, 0.22, 0.16), roughness=0.78),
        "linen_cream": make_pbr_material("Mat_Char_CreamLinen", tex_paths["cloth_linen_cream"], roughness=0.86, normal_strength=0.70),
        "trouser_slate": make_pbr_material("Mat_Char_SlateWool", tex_paths["cloth_slate_wool"], roughness=0.84, normal_strength=0.85),
        "leather_brown": make_pbr_material("Mat_Char_SaddleLeather", tex_paths["leather_saddle"], roughness=0.54, normal_strength=1.05),
        "leather_boot": make_pbr_material("Mat_Char_BootLeather", tex_paths["leather_boot_dark"], roughness=0.48, normal_strength=1.05),
        "brass": make_pbr_material("Mat_Char_Brass", tex_paths["dragon_royal_gold"], metallic=0.84, roughness=0.28, normal_strength=0.55),
        "villager_dress": make_pbr_material("Mat_Villager_BurgundyWool", tex_paths["cloth_burgundy_wool"], roughness=0.84, normal_strength=0.90),
        "villager_bodice": make_pbr_material("Mat_Villager_Bodice", None, base_color=_srgb(0.30, 0.11, 0.15), roughness=0.78),
        "watch_crimson": make_pbr_material("Mat_Watch_CrimsonWool", tex_paths["cloth_crimson_wool"], roughness=0.82, normal_strength=0.90),
        "watch_cuirass": make_pbr_material("Mat_Watch_LeatherCuirass", tex_paths["leather_saddle"], roughness=0.48, normal_strength=1.15),
        "steel": make_pbr_material("Mat_Steel_ForgedHalberd", tex_paths["steel_forged"], metallic=0.88, roughness=0.24, normal_strength=0.85),
        "helm_iron": make_pbr_material("Mat_Helm_ForgedSteel", tex_paths["steel_forged"], metallic=0.84, roughness=0.30, normal_strength=0.95),
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], roughness=0.76, normal_strength=0.95),
        "lantern_warm": make_pbr_material(
            "Mat_Watch_LanternGlow",
            None,
            base_color=_srgb(1.0, 0.85, 0.46),
            roughness=0.18,
            emission_color=_srgb(1.0, 0.72, 0.24),
            emission_strength=1.65,
        ),
    }


def _add_shaped_loft(
    bm: bmesh.types.BMesh,
    rings_pts: list[list[tuple[float, float, float]]],
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    """Create a smooth lofted organic mesh from explicit cross-section vertex rings (all same length)."""
    n_rings = len(rings_pts)
    n_seg = len(rings_pts[0])
    v_rings = [[bm.verts.new(p) for p in ring] for ring in rings_pts]
    for ri in range(n_rings - 1):
        r0 = v_rings[ri]
        r1 = v_rings[ri + 1]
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


def _ellipse_ring(
    cx: float,
    cy: float,
    cz: float,
    rx: float,
    ry: float,
    segments: int = 16,
    front_bulge: float = 0.0,
    back_flatten: float = 0.0,
    pleats: int = 0,
    pleat_amp: float = 0.0,
) -> list[tuple[float, float, float]]:
    """Build a horizontal anatomical cross-section ring (character faces -Y)."""
    pts: list[tuple[float, float, float]] = []
    for i in range(segments):
        ang = (i / float(segments)) * math.tau
        ca = math.cos(ang)
        sa = math.sin(ang)
        r_mod = 1.0 + (pleat_amp * math.sin(ang * pleats) if pleats > 0 else 0.0)
        x = cx + ca * rx * r_mod
        # sa < 0 is front (-Y), sa > 0 is back (+Y)
        y_scale = ry * r_mod
        if sa < 0.0 and front_bulge != 0.0:
            y_scale *= 1.0 + front_bulge * (-sa)
        elif sa > 0.0 and back_flatten != 0.0:
            y_scale *= 1.0 - back_flatten * sa
        y = cy + sa * y_scale
        pts.append((x, y, cz))
    return pts


def _add_sculpted_head_and_face(
    bm: bmesh.types.BMesh,
    neck_z: float,
    head_z: float,
    scale: float,
    m_skin: int,
    m_blush: int,
    m_lip: int,
    m_eye_w: int,
    m_iris: int,
    m_pupil: int,
    m_hair: int,
    hair_style: str = "boy_tousled",
    coif_mat: int | None = None,
) -> None:
    """Build an expressive, sculpted stylized medieval head with defined jaw/cheeks, recessed eyes, nose, lips, ears & multi-lock hair."""
    s = scale
    # 1. Sculpted neck tapering cleanly from trapezius base up into under-jaw
    bm_add_loft_tube(
        bm,
        [
            ((0.0, 0.008 * s, neck_z - 0.03 * s), 0.068 * s, 0.064 * s),
            ((0.0, 0.004 * s, neck_z + 0.025 * s), 0.056 * s, 0.055 * s),
            ((0.0, 0.000, neck_z + 0.075 * s), 0.053 * s, 0.054 * s),
            ((0.0, -0.004 * s, neck_z + 0.11 * s), 0.058 * s, 0.062 * s),
        ],
        segments=14,
        mat_idx=m_skin,
    )

    # 2. Anatomically sculpted stylized head (defined chin -> crisp jaw -> cheekbones -> orbital brow -> rounded cranium)
    # Character faces -Y!
    jaw_w = 0.068 if hair_style == "player_buzz_crew" else 0.060
    chin_w = 0.040 if hair_style == "player_buzz_crew" else 0.034
    head_rings = [
        _ellipse_ring(0.0, -0.024 * s, head_z - 0.106 * s, chin_w * s, 0.042 * s, 16, front_bulge=0.20),  # Defined chin
        _ellipse_ring(0.0, -0.014 * s, head_z - 0.076 * s, jaw_w * s, 0.075 * s, 16, front_bulge=0.14),   # Crisp jawline
        _ellipse_ring(0.0, -0.005 * s, head_z - 0.040 * s, 0.082 * s, 0.094 * s, 16, front_bulge=0.06),   # Lower cheek / mouth plane
        _ellipse_ring(0.0, -0.003 * s, head_z - 0.006 * s, 0.091 * s, 0.102 * s, 16, front_bulge=0.02),   # Cheekbone / recessed orbit line
        _ellipse_ring(0.0, -0.002 * s, head_z + 0.028 * s, 0.095 * s, 0.107 * s, 16, front_bulge=0.07),   # Sculpted brow ridge
        _ellipse_ring(0.0, 0.006 * s, head_z + 0.072 * s, 0.092 * s, 0.106 * s, 16, back_flatten=-0.04),  # Forehead / occiput
        _ellipse_ring(0.0, 0.010 * s, head_z + 0.112 * s, 0.070 * s, 0.084 * s, 16),                      # Upper crown
        _ellipse_ring(0.0, 0.008 * s, head_z + 0.130 * s, 0.036 * s, 0.044 * s, 16),                      # Top cap
    ]
    _add_shaped_loft(bm, head_rings, mat_idx=m_skin, cap_start=True, cap_end=True)

    # 3. Sculpted anatomical nose (slender glabella bridge -> crisp tip -> subtle alar nostril wings; ZERO potato nose!)
    bm_add_loft_tube(
        bm,
        [
            ((0.0, -0.094 * s, head_z + 0.022 * s), 0.0085 * s, 0.009 * s),
            ((0.0, -0.101 * s, head_z + 0.004 * s), 0.0075 * s, 0.010 * s),
            ((0.0, -0.109 * s, head_z - 0.015 * s), 0.0095 * s, 0.011 * s),
            ((0.0, -0.111 * s, head_z - 0.023 * s), 0.0105 * s, 0.0085 * s),
            ((0.0, -0.097 * s, head_z - 0.028 * s), 0.0090 * s, 0.0060 * s),
        ],
        segments=8,
        mat_idx=m_skin,
    )
    for sx in (-1.0, 1.0):
        bm_add_sphere(
            bm, 0.0082 * s,
            center=(sx * 0.0105 * s, -0.099 * s, head_z - 0.024 * s),
            scale=(0.88, 0.85, 0.72),
            subdivisions=1,
            mat_idx=m_skin,
        )

    # 4. Recessed expressive eyes (flattened cornea cleanly nested on orbital surface + skin eyelid hoods + sleek brows!)
    for sx in (-1.0, 1.0):
        ex = sx * 0.035 * s
        ey = -0.0935 * s
        ez = head_z + 0.005 * s
        # Flattened sclera sitting cleanly on the orbital surface (never googly-eyed, never buried!)
        bm_add_sphere(bm, 0.0155 * s, center=(ex, ey, ez), scale=(1.14, 0.48, 0.76), subdivisions=2, mat_idx=m_eye_w)
        # Iris flush with cornea
        bm_add_sphere(bm, 0.0094 * s, center=(ex * 0.985, ey - 0.0055 * s, ez), scale=(1.00, 0.40, 1.00), subdivisions=2, mat_idx=m_iris)
        # Glossy dark pupil
        bm_add_sphere(bm, 0.0050 * s, center=(ex * 0.985, ey - 0.0080 * s, ez), scale=(0.98, 0.34, 0.98), subdivisions=1, mat_idx=m_pupil)
        # Subtle eye catchlight
        bm_add_sphere(bm, 0.0021 * s, center=(ex * 0.985 + 0.0034 * s, ey - 0.0090 * s, ez + 0.0034 * s), scale=(1.0, 0.35, 1.0), subdivisions=1, mat_idx=m_eye_w)
        # Sculpted skin-toned upper eyelid hood wrapping cleanly over the top rim of the sclera
        bm_add_loft_tube(
            bm,
            [
                ((ex - sx * 0.017 * s, ey - 0.003 * s, ez + 0.005 * s), 0.0042 * s, 0.0040 * s),
                ((ex, ey - 0.0075 * s, ez + 0.0115 * s), 0.0056 * s, 0.0048 * s),
                ((ex + sx * 0.017 * s, ey + 0.001 * s, ez + 0.005 * s), 0.0042 * s, 0.0040 * s),
            ],
            segments=6,
            mat_idx=m_skin,
        )
        # Sleek dark upper lash rim tucked cleanly under the eyelid hood
        bm_add_loft_tube(
            bm,
            [
                ((ex - sx * 0.0155 * s, ey - 0.005 * s, ez + 0.004 * s), 0.0026 * s, 0.0024 * s),
                ((ex, ey - 0.0095 * s, ez + 0.0086 * s), 0.0034 * s, 0.0028 * s),
                ((ex + sx * 0.0160 * s, ey - 0.001 * s, ez + 0.0045 * s), 0.0026 * s, 0.0024 * s),
            ],
            segments=6,
            mat_idx=m_hair,
        )
        # Sleek tapered eyebrow sitting cleanly proud on the sculpted brow bone
        brow_arch = 0.0215 if hair_style == "player_buzz_crew" else 0.0245
        bm_add_loft_tube(
            bm,
            [
                ((sx * 0.015 * s, ey - 0.0095 * s, ez + 0.0195 * s), 0.0044 * s, 0.0030 * s),
                ((sx * 0.036 * s, ey - 0.0090 * s, ez + brow_arch * s), 0.0044 * s, 0.0030 * s),
                ((sx * 0.055 * s, ey + 0.0020 * s, ez + 0.0180 * s), 0.0028 * s, 0.0022 * s),
            ],
            segments=6,
            mat_idx=m_hair,
        )
        # Sculpted ears nestled along temples (outer helix + subtle inner shadow concha)
        bm_add_sphere(bm, 0.020 * s, center=(sx * 0.091 * s, 0.008 * s, head_z - 0.004 * s), scale=(0.38, 0.68, 1.18), subdivisions=2, mat_idx=m_skin)
        bm_add_sphere(bm, 0.011 * s, center=(sx * 0.092 * s, 0.004 * s, head_z - 0.005 * s), scale=(0.28, 0.55, 0.90), subdivisions=1, mat_idx=m_blush)

    # 5. Natural composed lips (cleanly proud of jaw plane with subtle Cupid's bow — neither buried nor puckered!)
    bm_add_loft_tube(
        bm,
        [
            ((-0.022 * s, -0.094 * s, head_z - 0.050 * s), 0.0034 * s, 0.0032 * s),
            ((-0.008 * s, -0.1025 * s, head_z - 0.048 * s), 0.0052 * s, 0.0044 * s),
            ((0.0, -0.1020 * s, head_z - 0.049 * s), 0.0048 * s, 0.0042 * s),
            ((0.008 * s, -0.1025 * s, head_z - 0.048 * s), 0.0052 * s, 0.0044 * s),
            ((0.022 * s, -0.094 * s, head_z - 0.050 * s), 0.0034 * s, 0.0032 * s),
        ],
        segments=6,
        mat_idx=m_lip,
    )
    bm_add_loft_tube(
        bm,
        [
            ((-0.018 * s, -0.094 * s, head_z - 0.055 * s), 0.0032 * s, 0.0032 * s),
            ((0.0, -0.1018 * s, head_z - 0.056 * s), 0.0056 * s, 0.0046 * s),
            ((0.018 * s, -0.094 * s, head_z - 0.055 * s), 0.0032 * s, 0.0032 * s),
        ],
        segments=6,
        mat_idx=m_lip,
    )
    # Subtle natural chin contour (smooth masculine jaw profile)
    if hair_style == "player_buzz_crew":
        bm_add_sphere(bm, 0.024 * s, center=(0.0, -0.060 * s, head_z - 0.088 * s), scale=(1.22, 0.86, 0.72), subdivisions=1, mat_idx=m_skin)

    # 6. Flush Tapered Under-Scalp Bases (NEVER a thick protruding Lego helmet — paired with fibrous alpha hair cards!)
    if hair_style == "player_buzz_crew":
        # Skin-tight close-cropped scalp under-fade (+2.5mm cleanly covering crown, temples & nape with ZERO pink gaps,
        # while staying sleek and flush — layered tangential alpha hair cards soften every silhouette edge!)
        buzz_rings = [
            _ellipse_ring(0.0, 0.022 * s, head_z - 0.024 * s, 0.090 * s, 0.097 * s, 18, front_bulge=-0.68),
            _ellipse_ring(0.0, 0.016 * s, head_z + 0.014 * s, 0.096 * s, 0.106 * s, 18, front_bulge=-0.52),
            _ellipse_ring(0.0, 0.008 * s, head_z + 0.056 * s, 0.097 * s, 0.110 * s, 18, front_bulge=-0.10),
            _ellipse_ring(0.0, 0.007 * s, head_z + 0.092 * s, 0.091 * s, 0.105 * s, 18, front_bulge=0.01),
            _ellipse_ring(0.0, 0.009 * s, head_z + 0.122 * s, 0.068 * s, 0.081 * s, 18),
            _ellipse_ring(0.0, 0.009 * s, head_z + 0.137 * s, 0.032 * s, 0.040 * s, 18),
        ]
        _add_shaped_loft(bm, buzz_rings, mat_idx=m_hair, cap_start=False, cap_end=True)

    elif hair_style == "boy_tousled":
        # Generous lush hair volume dome cleanly enveloping the entire upper cranium (never shrinks inside skin!)
        bm_add_sphere(bm, 0.114 * s, center=(0.0, 0.012 * s, head_z + 0.052 * s), scale=(1.05, 1.12, 1.04), subdivisions=3, mat_idx=m_hair)
        # Crown top-sweep volume from side part across forehead & temples
        for i, (x0, y0, z0, xm, ym, zm, x1, y1, z1, r0) in enumerate(
            [
                # Sweeping side-parted fringe curving naturally across brow (not vertical spikes!)
                (0.055, -0.045, 0.132, 0.005, -0.098, 0.098, -0.068, -0.088, 0.052, 0.036),
                (0.062, -0.032, 0.128, 0.025, -0.092, 0.088, -0.025, -0.108, 0.048, 0.034),
                (0.052, -0.020, 0.125, 0.064, -0.080, 0.075, 0.086, -0.058, 0.024, 0.032),
                (-0.028, -0.055, 0.128, -0.074, -0.078, 0.078, -0.098, -0.036, 0.014, 0.033),
                # Soft temple side-locks framing ears
                (-0.076, -0.015, 0.098, -0.104, -0.012, 0.030, -0.094, 0.005, -0.038, 0.028),
                (0.076, -0.015, 0.098, 0.104, -0.012, 0.030, 0.094, 0.005, -0.038, 0.028),
            ]
        ):
            bm_add_loft_tube(
                bm,
                [
                    ((x0 * s, y0 * s, head_z + z0 * s), r0 * s, r0 * 0.72 * s),
                    ((xm * s, ym * s, head_z + zm * s), r0 * 0.94 * s, r0 * 0.68 * s),
                    ((x1 * s, y1 * s, head_z + z1 * s), r0 * 0.42 * s, r0 * 0.34 * s),
                ],
                segments=8,
                mat_idx=m_hair,
            )
        # Lush back-of-head & nape locks sweeping down from crown to collar
        for i in range(9):
            frac = (i / 8.0) * 2.0 - 1.0
            ang = frac * math.radians(80.0)
            sx_a = math.sin(ang)
            cy_a = math.cos(ang)
            drop_z = -0.078 - (1.0 - abs(frac)) * 0.024
            r_top = 0.034 * s
            bm_add_loft_tube(
                bm,
                [
                    ((sx_a * 0.048 * s, cy_a * 0.058 * s, head_z + 0.122 * s), r_top * 1.15, r_top * 0.95),
                    ((sx_a * 0.106 * s, cy_a * 0.118 * s, head_z + 0.038 * s), r_top, r_top * 0.85),
                    ((sx_a * 0.098 * s, cy_a * 0.110 * s, head_z - 0.038 * s), r_top * 0.80, r_top * 0.68),
                    ((sx_a * 0.076 * s, cy_a * 0.092 * s, head_z + drop_z * s), r_top * 0.32, r_top * 0.28),
                ],
                segments=7,
                mat_idx=m_hair,
            )

    elif hair_style == "villager_coif":
        # Slim flush brunette inner scalp + compact bun (swept layered hair ribbons frame forehead IN FRONT OF coif!)
        bm_add_sphere(bm, 0.097 * s, center=(0.0, 0.014 * s, head_z + 0.044 * s), scale=(1.02, 1.05, 0.99), subdivisions=2, mat_idx=m_hair)
        bm_add_sphere(bm, 0.046 * s, center=(0.0, 0.114 * s, head_z - 0.018 * s), scale=(1.05, 0.85, 0.94), subdivisions=2, mat_idx=m_hair)
        # Authentic folded white Flemish linen coif cap set slightly BACK on crown so lush parted front hair shows cleanly!
        if coif_mat is not None:
            coif_rings = [
                _ellipse_ring(0.0, 0.056 * s, head_z - 0.032 * s, 0.108 * s, 0.096 * s, 18, front_bulge=-0.28),
                _ellipse_ring(0.0, 0.050 * s, head_z + 0.024 * s, 0.116 * s, 0.108 * s, 18, front_bulge=-0.22),
                _ellipse_ring(0.0, 0.044 * s, head_z + 0.088 * s, 0.114 * s, 0.110 * s, 18, front_bulge=-0.12),
                _ellipse_ring(0.0, 0.038 * s, head_z + 0.138 * s, 0.086 * s, 0.092 * s, 18),
                _ellipse_ring(0.0, 0.036 * s, head_z + 0.160 * s, 0.038 * s, 0.046 * s, 18),
            ]
            _add_shaped_loft(bm, coif_rings, mat_idx=coif_mat, cap_start=False, cap_end=True)
            for sx in (-1.0, 1.0):
                bm_add_box(bm, (0.026 * s, 0.092 * s, 0.096 * s), center=(sx * 0.114 * s, 0.008 * s, head_z + 0.050 * s), rot_euler=(0.14, sx * 0.25, -sx * 0.22), mat_idx=coif_mat)

    elif hair_style == "watchman_short":
        # Flush inner scalp well inside kettle helm — ZERO solid Playmobil chin-ring beard!
        # Layered alpha-feathered beard, mustache & under-helm hair cards are built on `char_watchman_hair_cards`!
        bm_add_sphere(bm, 0.096 * s, center=(0.0, 0.014 * s, head_z + 0.044 * s), scale=(1.00, 1.04, 0.96), subdivisions=2, mat_idx=m_hair)


# ---------------------------------------------------------------------------
# Realistic Layered Fibrous Alpha-Cutout Hair Card Builders (Zero Lego Caps!)
# ---------------------------------------------------------------------------

def _bm_add_hair_card(
    bm: bmesh.types.BMesh,
    root_pos: Vector,
    grow_dir: Vector,
    out_dir: Vector,
    length: float,
    width: float,
    arch: float = 0.008,
    tip_curl: float = 0.0,
    cup: float = 0.003,
    mat_idx: int = 0,
    uv_layer: bmesh.types.BMLayerItem | None = None,
    col_layer: bmesh.types.BMLayerItem | None = None,
    root_tint: float = 0.78,
    tip_tint: float = 1.04,
) -> None:
    """Build a smoothly arched 3x4 C-profile curved alpha hair-card ribbon (UV v=0 root -> v=1 wispy tip)."""
    t = grow_dir.normalized()
    n = (out_dir - t * out_dir.dot(t))
    if n.length < 1e-5:
        ref = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        n = (ref - t * ref.dot(t)).normalized()
    else:
        n.normalize()
    side = t.cross(n).normalized()

    # 4 lengthwise stations (v = 0, 0.33, 0.67, 1.0) x 3 cross-width verts (u = 0, 0.5, 1.0)
    v_steps = (0.0, 0.34, 0.68, 1.0)
    u_steps = (0.0, 0.5, 1.0)
    grid: list[list[bmesh.types.BMVert]] = []
    for v_frac in v_steps:
        # Gentle organic arch outward in middle + optional tip lift/curl
        lift = math.sin(v_frac * math.pi) * arch + (v_frac * v_frac) * tip_curl
        # Slight width swell mid-card then taper softly at tips
        w_scale = 0.88 + 0.18 * math.sin(v_frac * math.pi)
        center = root_pos + t * (v_frac * length) + n * lift
        row: list[bmesh.types.BMVert] = []
        for u_frac in u_steps:
            u_off = (u_frac - 0.5) * width * w_scale
            # Subtle C-curve cup across width so card never looks razor-flat from oblique views
            c_bend = -cup * (1.0 if u_frac != 0.5 else 0.0)
            co = center + side * u_off + n * c_bend
            row.append(bm.verts.new(co))
        grid.append(row)

    for iv in range(3):
        v0, v1 = v_steps[iv], v_steps[iv + 1]
        c0 = root_tint + (tip_tint - root_tint) * v0
        c1 = root_tint + (tip_tint - root_tint) * v1
        for iu in range(2):
            u0, u1 = u_steps[iu], u_steps[iu + 1]
            v00 = grid[iv][iu]
            v10 = grid[iv][iu + 1]
            v11 = grid[iv + 1][iu + 1]
            v01 = grid[iv + 1][iu]
            try:
                f = bm.faces.new((v00, v10, v11, v01))
            except ValueError:
                continue
            f.material_index = mat_idx
            f.smooth = True
            uvs = ((u0, v0), (u1, v0), (u1, v1), (u0, v1))
            cols = ((c0, c0, c0, 1.0), (c0, c0, c0, 1.0), (c1, c1, c1, 1.0), (c1, c1, c1, 1.0))
            for loop, uv, col in zip(f.loops, uvs, cols):
                if uv_layer is not None:
                    loop[uv_layer].uv = uv
                if col_layer is not None:
                    loop[col_layer] = col


def _skull_surf(head_z: float, s: float, az_rad: float, elev_rad: float, radial_off: float = 0.0) -> tuple[Vector, Vector]:
    """Sample exact cranium surface point & outward normal (az=0 -> front -Y, az=pi -> back +Y, elev=pi/2 -> top +Z)."""
    cx, cy, cz = 0.0, 0.005 * s, head_z + 0.022 * s
    rx = 0.094 * s + radial_off
    ry = 0.106 * s + radial_off
    rz = 0.110 * s + radial_off
    ce = math.cos(elev_rad)
    se = math.sin(elev_rad)
    sa = math.sin(az_rad)
    ca = math.cos(az_rad)
    # Character faces -Y when az=0!
    p = Vector((cx + rx * ce * sa, cy - ry * ce * ca, cz + rz * se))
    n = Vector((ce * sa / max(rx, 1e-4), -ce * ca / max(ry, 1e-4), se / max(rz, 1e-4))).normalized()
    return p, n


def _finalize_hair_cards_object(
    name: str,
    bm: bmesh.types.BMesh,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    radial_center: tuple[float, float, float],
    radial_blend: float = 0.88,
) -> bpy.types.Object:
    """Finalize un-Subsurfed alpha hair-card mesh with smooth radial normals and 100% rigid Head skinning."""
    obj = make_mesh_object(name, bm, col, mat=[mat], recalc_normals=False)
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    set_radial_normals(obj, [radial_center], blend=radial_blend)
    assign_smooth_bone_weights(
        obj,
        arm_obj,
        capsules,
        max_influences=1,
        custom_vertex_rule=lambda co, mi: {"Head": 1.0},
    )
    return obj


def _build_boy_crew_hair_cards(
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    head_z: float,
    s: float,
) -> bpy.types.Object:
    """Build 360+ dense, staggered, TANGENTIAL overlapping short crew/buzz cut hair cards matching the user's real hair!"""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.color.new("Col")

    def _jit(idx: int, salt: int) -> float:
        x = math.sin(idx * 12.9898 + salt * 78.233) * 43758.5453
        return (x - math.floor(x)) * 2.0 - 1.0

    # 1. Soft Feathered Forehead Hairline Fringe (organic irregular sweep — zero horizontal stair-step bands!)
    for i in range(32):
        frac = (i / 31.0) * 2.0 - 1.0
        az = frac * math.radians(68.0) + _jit(i, 19) * 0.05
        elev = math.radians(31.5 + 6.5 * (frac * frac) + _jit(i, 1) * 3.8)
        p, n = _skull_surf(head_z, s, az, elev, radial_off=0.0015 * s)
        down_t = Vector((math.sin(az) * 0.18 + _jit(i, 20) * 0.15, -math.cos(az) * 0.22, -0.95))
        tang = (down_t - n * down_t.dot(n)).normalized()
        grow = (tang * 0.96 + n * 0.04).normalized()
        length = (0.023 + 0.006 * _jit(i, 2)) * s
        width = (0.027 + 0.005 * _jit(i, 3)) * s
        _bm_add_hair_card(
            bm, p, grow, n, length, width,
            arch=0.0022 * s, tip_curl=0.0008 * s, cup=0.0018 * s,
            uv_layer=uv_layer, col_layer=col_layer,
            root_tint=0.84, tip_tint=1.00,
        )

    # 2. Dense Staggered Fibonacci-Style Overlapping Crown & Top Shingles (soft low-arch flow — zero roof-tile ridges!)
    n_crown = 210
    golden_ang = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n_crown):
        t_h = (i + 0.5) / float(n_crown)
        elev_deg = 25.0 + t_h * 63.0 + _jit(i, 4) * 5.0
        az = (i * golden_ang) % math.tau + _jit(i, 5) * 0.22
        front_cos = math.cos(az)
        if front_cos > 0.35 and elev_deg < 30.5 + 4.0 * (1.0 - front_cos):
            elev_deg = 30.5 + 4.0 * (1.0 - front_cos)
        elev = math.radians(min(elev_deg, 88.5))
        p, n = _skull_surf(head_z, s, az, elev, radial_off=(0.0042 + 0.0022 * t_h) * s)

        if front_cos > -0.25:
            flow_raw = Vector((math.sin(az) * 0.32 + _jit(i, 21) * 0.18, -0.92, -0.20 if elev_deg < 55.0 else 0.04))
        else:
            flow_raw = Vector((math.sin(az) * 0.45, -math.cos(az) * 0.45, -0.78))
        tang = (flow_raw - n * flow_raw.dot(n))
        if tang.length < 1e-4:
            tang = Vector((0.0, -1.0, 0.0))
        else:
            tang.normalize()
        lift = 0.13 + 0.06 * t_h
        grow = (tang * (1.0 - lift) + n * lift).normalized()
        length = (0.030 + 0.005 * t_h + _jit(i, 6) * 0.005) * s
        width = (0.036 + _jit(i, 7) * 0.005) * s
        _bm_add_hair_card(
            bm, p, grow, n, length, width,
            arch=0.0038 * s, tip_curl=0.0016 * s, cup=0.0024 * s,
            uv_layer=uv_layer, col_layer=col_layer,
            root_tint=0.82 + _jit(i, 8) * 0.04, tip_tint=1.02 + _jit(i, 9) * 0.04,
        )

    # 3. Dense Close-Cropped Tapered Sides, Temples & Back Nape (staggered tangential downward shingles!)
    n_sides = 145
    for i in range(n_sides):
        t_s = (i + 0.5) / float(n_sides)
        elev_deg = 26.0 - t_s * 46.0 + _jit(i, 10) * 3.5  # 26 deg down to -20 deg
        # Wrap temples, behind ears, and full back nape (az 62..298 deg; narrows cleanly toward nape at bottom!)
        min_az = 62.0 + max(0.0, (0.0 - elev_deg)) * 1.9
        az_span = 360.0 - 2.0 * min_az
        az = math.radians(min_az + ((i * 137.508) % az_span))
        elev = math.radians(elev_deg)
        p, n = _skull_surf(head_z, s, az, elev, radial_off=0.002 * s)
        down_raw = Vector((math.sin(az) * 0.10, 0.18, -0.96))
        tang = (down_raw - n * down_raw.dot(n)).normalized()
        grow = (tang * 0.93 + n * 0.08).normalized()
        taper = max(0.55, 1.0 - t_s * 0.45)
        length = (0.022 * taper + _jit(i, 11) * 0.003) * s
        width = (0.028 * taper + _jit(i, 12) * 0.004) * s
        _bm_add_hair_card(
            bm, p, grow, n, length, width,
            arch=0.0025 * s, tip_curl=0.001 * s, cup=0.002 * s,
            uv_layer=uv_layer, col_layer=col_layer,
            root_tint=0.82, tip_tint=1.00,
        )

    # 3b. Soft Feathered Nape Hairline Row (dissolves the lower back scalp rim cleanly!)
    for i in range(18):
        frac = (i / 17.0) * 2.0 - 1.0
        az = math.pi + frac * math.radians(66.0)
        elev = math.radians(-16.0 - (1.0 - frac * frac) * 5.0 + _jit(i, 15) * 2.0)
        p, n = _skull_surf(head_z, s, az, elev, radial_off=0.0025 * s)
        down_raw = Vector((0.0, 0.12, -0.98))
        tang = (down_raw - n * down_raw.dot(n)).normalized()
        grow = (tang * 0.95 + n * 0.06).normalized()
        _bm_add_hair_card(
            bm, p, grow, n, (0.017 + _jit(i, 16) * 0.003) * s, 0.024 * s,
            arch=0.002 * s, tip_curl=0.0, cup=0.002 * s,
            uv_layer=uv_layer, col_layer=col_layer,
            root_tint=0.84, tip_tint=1.00,
        )

    # 4. Clean Feathered Sideburn Taper right in front of each ear
    for sx in (-1.0, 1.0):
        for k in range(5):
            az = sx * math.radians(72.0 + k * 2.2)
            elev = math.radians(20.0 - k * 8.5)
            p, n = _skull_surf(head_z, s, az, elev, radial_off=0.002 * s)
            down = (Vector((0.0, 0.10, -0.98)) - n * 0.05).normalized()
            _bm_add_hair_card(
                bm, p, down, n, (0.018 - k * 0.0018) * s, 0.020 * s,
                arch=0.002 * s, tip_curl=0.0, cup=0.002 * s,
                uv_layer=uv_layer, col_layer=col_layer,
                root_tint=0.82, tip_tint=0.98,
            )

    return _finalize_hair_cards_object(
        "char_boy_hair_cards",
        bm,
        col,
        mat,
        arm_obj,
        capsules,
        radial_center=(0.0, 0.006 * s, head_z + 0.015 * s),
        radial_blend=0.72,
    )


def _build_villager_hair_cards(
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    head_z: float,
    s: float,
) -> bpy.types.Object:
    """Build lush center-parted sweeping chestnut-brunette alpha hair waves framing her face in front of the Flemish coif!"""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.color.new("Col")

    # 1. Lush Center-Parted Sweeping Forehead Waves (clearly visible in front of the setback white linen coif!)
    for sx in (-1.0, 1.0):
        for layer in range(3):
            for k in range(10):
                frac = k / 9.0
                # Start crisp & close to natural center part at upper forehead and sweep down & back around temples!
                az = sx * math.radians(1.5 + frac * 80.0)
                elev = math.radians(41.0 - frac * 22.0 + layer * 4.0)
                p, n = _skull_surf(head_z, s, az, elev, radial_off=(0.0035 + layer * 0.003) * s)
                sweep_raw = Vector((sx * math.cos(az) * 0.88, math.sin(abs(az)) * 0.56 + 0.14, -0.62 - frac * 0.22))
                tang = (sweep_raw - n * sweep_raw.dot(n)).normalized()
                grow = (tang * 0.94 + n * 0.08).normalized()
                _bm_add_hair_card(
                    bm, p, grow, n,
                    length=(0.074 + layer * 0.008) * s,
                    width=(0.040 - layer * 0.004) * s,
                    arch=0.008 * s, tip_curl=-0.003 * s, cup=0.004 * s,
                    uv_layer=uv_layer, col_layer=col_layer,
                    root_tint=0.78, tip_tint=1.06,
                )

        # 2. Delicate Loose Face-Framing Cheek Wisps flowing continuously out of the parted temple waves!
        for k in range(4):
            az = sx * math.radians(46.0 + k * 9.0)
            elev = math.radians(24.0 - k * 5.0)
            p, n = _skull_surf(head_z, s, az, elev, radial_off=0.0045 * s)
            grow = Vector((sx * 0.12, -0.06 + k * 0.10, -0.97)).normalized()
            _bm_add_hair_card(
                bm, p, grow, n,
                length=(0.088 + k * 0.010) * s,
                width=0.028 * s,
                arch=0.008 * s, tip_curl=0.005 * s, cup=0.003 * s,
                uv_layer=uv_layer, col_layer=col_layer,
                root_tint=0.82, tip_tint=1.08,
            )

    # 3. Layered Coiled Hair Ribbons wrapping the rear bun + soft nape wisps peeking under coif!
    bun_c = Vector((0.0, 0.114 * s, head_z - 0.018 * s))
    for k in range(16):
        ang = (k / 16.0) * math.tau
        rad_dir = Vector((math.cos(ang), 0.35, math.sin(ang))).normalized()
        tan_dir = Vector((-math.sin(ang), 0.08, math.cos(ang))).normalized()
        p = bun_c + rad_dir * (0.045 * s)
        _bm_add_hair_card(
            bm, p, tan_dir, rad_dir,
            length=0.064 * s, width=0.034 * s,
            arch=0.008 * s, tip_curl=-0.005 * s, cup=0.004 * s,
            uv_layer=uv_layer, col_layer=col_layer,
            root_tint=0.76, tip_tint=1.04,
        )

    return _finalize_hair_cards_object(
        "char_villager_hair_cards",
        bm,
        col,
        mat,
        arm_obj,
        capsules,
        radial_center=(0.0, 0.015 * s, head_z + 0.020 * s),
        radial_blend=0.76,
    )


def _build_watchman_hair_cards(
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    arm_obj: bpy.types.Object,
    capsules: list[dict],
    head_z: float,
    s: float,
) -> bpy.types.Object:
    """Build rugged layered alpha-feathered medieval short beard, mustache & under-helm hair cards (ZERO Playmobil chin-ring!)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.color.new("Col")

    def _jit(idx: int, salt: int) -> float:
        x = math.sin(idx * 17.13 + salt * 53.71) * 43758.5453
        return (x - math.floor(x)) * 2.0 - 1.0

    # 1. Layered Rugged Short Medieval Beard (staggered overlapping tiers so cheeks blend organically into chin!)
    beard_tiers = [
        (-0.034, 0.083, 0.094, 74.0, 17, 0.042, 0.029, 0.14),  # Upper cheek fade (longer overlap!)
        (-0.052, 0.074, 0.087, 70.0, 17, 0.046, 0.030, 0.17),  # Mid jawline full beard tier
        (-0.072, 0.056, 0.072, 60.0, 15, 0.046, 0.030, 0.21),  # Lower chin / goatee tier
        (-0.090, 0.036, 0.048, 44.0, 9,  0.038, 0.028, 0.08),  # Under-chin fullness
    ]
    bid = 0
    for z_off, rx, ry, max_deg, count, clen, cwid, ftilt in beard_tiers:
        for k in range(count):
            bid += 1
            frac = (k / max(count - 1, 1)) * 2.0 - 1.0
            if z_off > -0.045 and abs(frac) < 0.30:
                continue
            az = frac * math.radians(max_deg) + _jit(bid, 4) * 0.05
            z_jit = z_off + _jit(bid, 5) * 0.007  # Organic staggered vertical root heights!
            p = Vector((math.sin(az) * rx * s, -0.012 * s - math.cos(az) * ry * s, head_z + z_jit * s))
            n = Vector((math.sin(az), -math.cos(az), -0.18)).normalized()
            grow = Vector((-math.sin(az) * 0.16, -ftilt + abs(frac) * 0.10, -0.94)).normalized()
            _bm_add_hair_card(
                bm, p, grow, n,
                length=(clen + _jit(bid, 1) * 0.006) * s,
                width=(cwid + _jit(bid, 2) * 0.004) * s,
                arch=0.006 * s, tip_curl=0.003 * s, cup=0.003 * s,
                uv_layer=uv_layer, col_layer=col_layer,
                root_tint=0.78, tip_tint=1.04,
            )

    # 2. Natural Layered Mustache curving softly over upper lip down into beard!
    for sx in (-1.0, 1.0):
        for k in range(6):
            frac = k / 5.0
            px = sx * (0.005 + frac * 0.033) * s
            py = (-0.100 + frac * frac * 0.017) * s
            pz = head_z + (-0.040 - frac * 0.010) * s
            p = Vector((px, py, pz))
            n = Vector((sx * 0.35, -0.92, 0.10)).normalized()
            grow = Vector((sx * (0.55 - frac * 0.24), 0.12 * frac, -0.80 - frac * 0.15)).normalized()
            _bm_add_hair_card(
                bm, p, grow, n,
                length=(0.025 + frac * 0.009) * s,
                width=0.020 * s,
                arch=0.004 * s, tip_curl=0.002 * s, cup=0.002 * s,
                uv_layer=uv_layer, col_layer=col_layer,
                root_tint=0.80, tip_tint=1.02,
            )

    # 3. Fuller Cropped Sideburns & Nape Hair peeking naturally beneath the wide-brimmed kettle helm!
    for elev_deg, count, clen in ((8.0, 24, 0.044), (-8.0, 20, 0.038)):
        for k in range(count):
            bid += 1
            frac = k / max(count - 1, 1)
            az = math.radians(66.0 + frac * 228.0)
            p, n = _skull_surf(head_z, s, az, math.radians(elev_deg + _jit(bid, 6) * 3.0), radial_off=0.002 * s)
            grow = (Vector((math.sin(az) * 0.14, -math.cos(az) * 0.16, -0.96)) + n * 0.10).normalized()
            _bm_add_hair_card(
                bm, p, grow, n,
                length=(clen + _jit(bid, 3) * 0.005) * s,
                width=0.030 * s,
                arch=0.005 * s, tip_curl=0.002 * s, cup=0.003 * s,
                uv_layer=uv_layer, col_layer=col_layer,
                root_tint=0.78, tip_tint=1.02,
            )

    return _finalize_hair_cards_object(
        "char_watchman_hair_cards",
        bm,
        col,
        mat,
        arm_obj,
        capsules,
        radial_center=(0.0, -0.01 * s, head_z - 0.035 * s),
        radial_blend=0.78,
    )


def _add_apose_arm_and_hand(
    bm: bmesh.types.BMesh,
    side: float,  # +1.0 Left (+X), -1.0 Right (-X)
    sh_pos: Vector,
    el_pos: Vector,
    wr_pos: Vector,
    hand_tip: Vector,
    r_deltoid: float,
    r_elbow: float,
    r_wrist: float,
    m_sleeve: int,
    m_cuff: int,
    m_skin: int,
    puffed_upper: bool = False,
) -> None:
    """Build a seamless, continuous A-pose sleeve -> cuff -> sculpted palm & thumb (ZERO protruding shoulder balls!)."""
    # Sleeve starts FLUSH INSIDE the sloped shoulder yoke (shifted 0.055m inward) so deltoid flows organically from torso!
    root_in = sh_pos + Vector((-side * 0.055, 0.002, 0.012))
    deltoid_cap = sh_pos.lerp(el_pos, 0.20)
    mid_up = sh_pos.lerp(el_pos, 0.50)
    mid_lo = el_pos.lerp(wr_pos, 0.55)
    cuff_start = el_pos.lerp(wr_pos, 0.86)

    up_r = r_deltoid * (1.16 if puffed_upper else 0.88)
    # Continuous smooth sleeve loft from inside shoulder yoke down to wrist cuff
    bm_add_loft_tube(
        bm,
        [
            (tuple(root_in), r_deltoid * 1.04, r_deltoid * 1.16),
            (tuple(sh_pos), r_deltoid * 0.96, r_deltoid * 1.04),
            (tuple(deltoid_cap), r_deltoid * 0.91, r_deltoid * 0.96),
            (tuple(mid_up), up_r, up_r * 0.94),
            (tuple(el_pos), r_elbow, r_elbow * 0.95),
            (tuple(mid_lo), r_elbow * 0.87, r_elbow * 0.83),
            (tuple(cuff_start), r_wrist * 1.04, r_wrist * 1.00),
            (tuple(wr_pos), r_wrist * 0.90, r_wrist * 0.88),
        ],
        segments=12,
        mat_idx=m_sleeve,
    )
    # Turned-back rolled sleeve cuff ring (accent material)
    cuff_end = wr_pos + (wr_pos - el_pos).normalized() * 0.015
    bm_add_loft_tube(
        bm,
        [
            (tuple(cuff_start), r_wrist * 1.18, r_wrist * 1.15),
            (tuple(cuff_end), r_wrist * 1.12, r_wrist * 1.10),
        ],
        segments=12,
        mat_idx=m_cuff,
    )
    # Sculpted hand (wrist -> palm -> tapered mittened fingers + opposable thumb!)
    palm_mid = wr_pos.lerp(hand_tip, 0.46)
    knuckle = wr_pos.lerp(hand_tip, 0.72)
    bm_add_loft_tube(
        bm,
        [
            (tuple(wr_pos), r_wrist * 0.76, r_wrist * 0.68),
            (tuple(palm_mid), r_wrist * 0.92, r_wrist * 0.64),
            (tuple(knuckle), r_wrist * 0.86, r_wrist * 0.52),
            (tuple(hand_tip), r_wrist * 0.46, r_wrist * 0.30),
        ],
        segments=10,
        mat_idx=m_skin,
    )
    # Opposable thumb pointing forward-downward
    thumb_base = wr_pos.lerp(palm_mid, 0.65) + Vector((0.0, -0.022, -0.008))
    thumb_tip = thumb_base + Vector((side * 0.016, -0.036, -0.028))
    bm_add_loft_tube(
        bm,
        [
            (tuple(thumb_base), 0.014, 0.013),
            (tuple(thumb_base.lerp(thumb_tip, 0.55)), 0.012, 0.011),
            (tuple(thumb_tip), 0.008, 0.008),
        ],
        segments=7,
        mat_idx=m_skin,
    )


def _add_sculpted_leg_and_boot(
    bm: bmesh.types.BMesh,
    x_hip: float,
    hip_z: float,
    knee_z: float,
    ankle_z: float,
    r_thigh: float,
    r_knee: float,
    r_calf: float,
    m_trouser: int,
    m_boot: int,
    m_cuff: int,
) -> None:
    """Build an anatomical slightly-bent trouser leg + cuffed leather medieval riding boot with sole & heel."""
    # Upper thigh -> knee -> upper shin (slight natural 3-deg knee forward offset for clean IK/FK bending!)
    bm_add_loft_tube(
        bm,
        [
            ((x_hip, 0.006, hip_z + 0.04), r_thigh * 1.05, r_thigh * 1.08),
            ((x_hip, 0.002, (hip_z + knee_z) * 0.5), r_thigh * 0.92, r_thigh * 0.94),
            ((x_hip, -0.012, knee_z), r_knee, r_knee * 1.02),
            ((x_hip, 0.004, knee_z - 0.10), r_calf, r_calf * 1.04),
            ((x_hip, 0.006, ankle_z + 0.08), r_calf * 0.78, r_calf * 0.80),
        ],
        segments=12,
        mat_idx=m_trouser,
    )
    # Turned-over leather boot cuff around mid-calf + crisp folded rim & ankle strap
    cuff_z = (knee_z + ankle_z) * 0.54
    bm_add_loft_tube(
        bm,
        [
            ((x_hip, 0.004, cuff_z + 0.055), r_calf * 1.14, r_calf * 1.18),
            ((x_hip, 0.004, cuff_z + 0.015), r_calf * 1.10, r_calf * 1.14),
            ((x_hip, 0.005, cuff_z - 0.025), r_calf * 0.96, r_calf * 1.00),
        ],
        segments=12,
        mat_idx=m_cuff,
    )
    # Boot shaft down to ankle + ankle leather strap ring
    bm_add_loft_tube(
        bm,
        [
            ((x_hip, 0.005, cuff_z + 0.01), r_calf * 0.95, r_calf * 0.98),
            ((x_hip, 0.006, ankle_z + 0.03), r_calf * 0.76, r_calf * 0.78),
            ((x_hip, 0.004, 0.036), r_calf * 0.78, r_calf * 0.88),
        ],
        segments=12,
        mat_idx=m_boot,
    )
    bm_add_loft_tube(
        bm,
        [
            ((x_hip, 0.005, ankle_z + 0.025), r_calf * 0.82, r_calf * 0.86),
            ((x_hip, 0.005, ankle_z - 0.002), r_calf * 0.82, r_calf * 0.86),
        ],
        segments=12,
        mat_idx=m_cuff,
    )
    # Sculpted leather foot vamp & rounded toe facing -Y!
    bm_add_loft_tube(
        bm,
        [
            ((x_hip, 0.052, 0.048), 0.043, 0.039),
            ((x_hip, -0.015, 0.057), 0.049, 0.047),
            ((x_hip, -0.095, 0.044), 0.047, 0.036),
            ((x_hip, -0.155, 0.030), 0.036, 0.022),
            ((x_hip, -0.178, 0.024), 0.018, 0.014),
        ],
        segments=10,
        mat_idx=m_boot,
    )
    # Grounded boot sole welt + distinct riding heel block
    bm_add_box(bm, (0.096, 0.232, 0.020), center=(x_hip, -0.054, 0.012), mat_idx=m_cuff)
    bm_add_box(bm, (0.092, 0.072, 0.024), center=(x_hip, 0.024, 0.012), mat_idx=m_boot)


# ---------------------------------------------------------------------------
# Humanoid Rig & 10 Fluid NLA Animations (Shared Across Boy, Villager & Watchman!)
# ---------------------------------------------------------------------------

def _build_humanoid_armature_and_capsules(
    name: str,
    col: bpy.types.Collection,
    dims: dict[str, float],
) -> tuple[bpy.types.Object, list[dict]]:
    """Build a 20-bone anatomical Humanoid Armature matching our A-pose character dimensions."""
    hip_z = dims["hip_z"]
    waist_z = dims["waist_z"]
    chest_z = dims["chest_z"]
    neck_z = dims["neck_z"]
    head_z = dims["head_z"]
    sh_x = dims["sh_x"]
    sh_z = dims["sh_z"]
    el_pos_l = dims["el_pos_l"]
    wr_pos_l = dims["wr_pos_l"]
    hand_tip_l = dims["hand_tip_l"]
    leg_x = dims["leg_x"]
    knee_z = dims["knee_z"]
    ankle_z = dims["ankle_z"]

    bones = [
        {"name": "Hips", "head": (0.0, 0.0, hip_z), "tail": (0.0, 0.0, waist_z), "parent": None},
        {"name": "Spine", "head": (0.0, 0.0, waist_z), "tail": (0.0, 0.0, chest_z), "parent": "Hips"},
        {"name": "Chest", "head": (0.0, 0.0, chest_z), "tail": (0.0, 0.0, neck_z), "parent": "Spine"},
        {"name": "Neck", "head": (0.0, 0.0, neck_z), "tail": (0.0, 0.0, head_z - 0.04), "parent": "Chest"},
        {"name": "Head", "head": (0.0, 0.0, head_z - 0.04), "tail": (0.0, 0.0, head_z + 0.15), "parent": "Neck"},
        {"name": "CoatTail", "head": (0.0, 0.05, hip_z - 0.02), "tail": (0.0, 0.08, knee_z + 0.08), "parent": "Hips"},
    ]

    for tag, sx in (("L", 1.0), ("R", -1.0)):
        sh = (sx * sh_x, 0.005, sh_z)
        el = (sx * el_pos_l.x, el_pos_l.y, el_pos_l.z)
        wr = (sx * wr_pos_l.x, wr_pos_l.y, wr_pos_l.z)
        ht = (sx * hand_tip_l.x, hand_tip_l.y, hand_tip_l.z)
        bones.extend(
            [
                {"name": f"Shoulder{tag}", "head": (sx * 0.04, 0.005, sh_z - 0.01), "tail": sh, "parent": "Chest"},
                {"name": f"UpperArm{tag}", "head": sh, "tail": el, "parent": f"Shoulder{tag}"},
                {"name": f"Forearm{tag}", "head": el, "tail": wr, "parent": f"UpperArm{tag}"},
                {"name": f"Hand{tag}", "head": wr, "tail": ht, "parent": f"Forearm{tag}"},
                {"name": f"Thigh{tag}", "head": (sx * leg_x, 0.0, hip_z), "tail": (sx * leg_x, -0.01, knee_z), "parent": "Hips"},
                {"name": f"Shin{tag}", "head": (sx * leg_x, -0.01, knee_z), "tail": (sx * leg_x, 0.005, ankle_z), "parent": f"Thigh{tag}"},
                {"name": f"Foot{tag}", "head": (sx * leg_x, 0.005, ankle_z), "tail": (sx * leg_x, -0.15, 0.03), "parent": f"Shin{tag}"},
            ]
        )

    arm_obj = create_armature_object(name, bones, col)

    # Smooth skinning capsules matching the exact bone segments
    is_skirt = bool(dims.get("has_skirt", False))
    capsules: list[dict] = [
        {"bone": "Hips", "a": (0.0, 0.0, hip_z - 0.04), "b": (0.0, 0.0, waist_z), "radius": 0.14, "falloff": 0.11, "weight_mul": 1.15},
        {"bone": "Spine", "a": (0.0, 0.0, waist_z), "b": (0.0, 0.0, chest_z), "radius": 0.14, "falloff": 0.11, "weight_mul": 1.10},
        {"bone": "Chest", "a": (0.0, 0.0, chest_z), "b": (0.0, 0.0, neck_z - 0.01), "radius": 0.15, "falloff": 0.11, "weight_mul": 1.25},
        {"bone": "Neck", "a": (0.0, 0.0, neck_z), "b": (0.0, 0.0, head_z - 0.07), "radius": 0.06, "falloff": 0.06},
        {"bone": "Head", "a": (0.0, 0.0, head_z - 0.06), "b": (0.0, 0.0, head_z + 0.16), "radius": 0.13, "falloff": 0.08, "weight_mul": 1.45, "z_min": neck_z + 0.03},
    ]
    if is_skirt:
        capsules.append({"bone": "CoatTail", "a": (0.0, 0.0, hip_z - 0.10), "b": (0.0, 0.0, 0.16), "radius": 0.24, "falloff": 0.14, "weight_mul": 1.20, "z_max": waist_z + 0.02})
    else:
        capsules.append({"bone": "CoatTail", "a": (0.0, 0.08, hip_z - 0.04), "b": (0.0, 0.11, knee_z + 0.12), "radius": 0.12, "falloff": 0.09, "weight_mul": 0.85, "z_max": hip_z + 0.02})

    for tag, sx in (("L", 1.0), ("R", -1.0)):
        sh = (sx * sh_x, 0.005, sh_z)
        el = (sx * el_pos_l.x, el_pos_l.y, el_pos_l.z)
        wr = (sx * wr_pos_l.x, wr_pos_l.y, wr_pos_l.z)
        ht = (sx * hand_tip_l.x, hand_tip_l.y, hand_tip_l.z)
        sh_v = Vector(sh)
        el_v = Vector(el)
        ua_start = sh_v.lerp(el_v, 0.10)
        capsules.extend(
            [
                {"bone": f"Shoulder{tag}", "a": (sx * 0.09, 0.005, sh_z), "b": sh, "radius": 0.086, "falloff": 0.095, "side": tag, "z_min": chest_z - 0.04},
                {"bone": f"UpperArm{tag}", "a": tuple(ua_start), "b": el, "radius": 0.068, "falloff": 0.075, "side": tag, "weight_mul": 1.15},
                {"bone": f"Forearm{tag}", "a": el, "b": wr, "radius": 0.056, "falloff": 0.065, "side": tag, "weight_mul": 1.25},
                {"bone": f"Hand{tag}", "a": wr, "b": ht, "radius": 0.055, "falloff": 0.055, "side": tag, "weight_mul": 1.40},
                {"bone": f"Thigh{tag}", "a": (sx * leg_x, 0.0, hip_z - 0.03), "b": (sx * leg_x, -0.01, knee_z + 0.03), "radius": 0.095, "falloff": 0.08, "side": tag, "z_max": hip_z + 0.05, "weight_mul": 1.0 if not is_skirt else 0.72},
                {"bone": f"Shin{tag}", "a": (sx * leg_x, -0.01, knee_z - 0.02), "b": (sx * leg_x, 0.005, ankle_z + 0.04), "radius": 0.082, "falloff": 0.07, "side": tag, "z_max": knee_z + 0.08},
                {"bone": f"Foot{tag}", "a": (sx * leg_x, 0.02, ankle_z), "b": (sx * leg_x, -0.17, 0.02), "radius": 0.075, "falloff": 0.06, "side": tag, "z_max": ankle_z + 0.08, "weight_mul": 1.35},
            ]
        )

    return arm_obj, capsules


def _bake_humanoid_animations(
    arm_obj: bpy.types.Object,
    is_watchman: bool = False,
    char_role: str = "boy",
) -> None:
    """Bake 24+ fluid, expressive, multi-joint NLA animation clips onto any humanoid Armature!

    Uses AnimFoundry real 3D mocap / RTX 3070 Ti video-extracted clips (`data/mocap_clips/*.motion.json`)
    via twist-safe Swing-Twist retargeting (`blender_mocap_retarget.py`) for core human locomotion & social
    actions, with seamless procedural fallback and character-specific masks (Watchman halberd/lantern carry,
    Villager skirt-safe stride, CarryWalk crate carry). Also auto-bakes any custom clips in `data/mocap_clips/extra/`.
    Character-space rotation reference (`+X` Left, `-Y` Forward, `+Z` Up):
      - UP bones (Hips/Spine/Chest/Neck/Head): `+rx` leans forward, `-rx` leans back, `+rz` turns right, `-rz` turns left
      - DOWN bones (Legs): `-rx` swings FORWARD, `+rx` swings BACKWARD
    """
    adduct = 31.0  # legacy clips (Carry/Greet/Shove/Flee)
    r_hold_extra = -12.0 if is_watchman else 0.0
    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    mocap_dir = os.path.join(repo_root, "data", "mocap_clips")
    arm_mask_both = {
        "ShoulderL", "UpperArmL", "ForearmL", "HandL",
        "ShoulderR", "UpperArmR", "ForearmR", "HandR",
    }
    stride_scale = 0.78 if char_role == "villager" else 1.0

    def _load_clip(name: str) -> dict | None:
        return load_motion_clip(os.path.join(mocap_dir, f"{name}.motion.json"))

    def _watchman_arms_overlay(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        arm_s = math.sin(a - 0.18)
        set_bone_char_rot(arm, "ShoulderL", rz_deg=-2.0 * arm_s)
        set_bone_char_rot(arm, "ShoulderR", rz_deg=-2.0 * arm_s)
        set_arm_pose_anatomical(
            arm, "L",
            pitch_deg=arm_s * 7.0 - 8.0, abduct_deg=10.0, twist_deg=5.0,
            elbow_bend_deg=46.0 - 4.0 * arm_s, forearm_in_deg=7.0, hand_pitch_deg=4.0 * arm_s,
        )
        set_arm_pose_anatomical(
            arm, "R",
            pitch_deg=-arm_s * 6.0 - 12.0, abduct_deg=13.0, twist_deg=5.0,
            elbow_bend_deg=54.0 + 4.0 * arm_s, forearm_in_deg=7.0, hand_pitch_deg=-4.0 * arm_s,
        )

    def _relaxed_idle_arms_overlay(arm: bpy.types.Object, p: float) -> None:
        """Override wide mocap A-pose arms in Idle with relaxed, natural asymmetric arms hanging close to the hips."""
        w1 = math.sin(p * math.tau)
        w2 = math.sin(p * math.tau * 2.0)
        set_bone_char_rot(arm, "ShoulderL", ry_deg=1.4 * w2)
        set_bone_char_rot(arm, "ShoulderR", ry_deg=-1.4 * w2)
        # Left arm: gently bent forward/inward near belt/pocket; Right arm: relaxed loosely down at side
        set_arm_pose_anatomical(
            arm, "L",
            pitch_deg=-4.5 + 1.5 * w1, abduct_deg=5.5 + 0.6 * w2, twist_deg=6.0,
            elbow_bend_deg=22.0 + 2.5 * w2, forearm_in_deg=9.0, hand_pitch_deg=3.0 * w1,
        )
        set_arm_pose_anatomical(
            arm, "R",
            pitch_deg=2.0 - 1.5 * w1, abduct_deg=4.2 + 0.5 * w2, twist_deg=4.0,
            elbow_bend_deg=12.0 - 2.0 * w1, forearm_in_deg=5.0, hand_pitch_deg=-2.0 * w1,
        )

    def _carry_arms_overlay(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        set_arm_pose_anatomical(
            arm, "L",
            pitch_deg=-48.0 + 3.0 * math.cos(a * 2.0), abduct_deg=14.0, twist_deg=12.0,
            elbow_bend_deg=62.0, forearm_in_deg=14.0,
        )
        set_arm_pose_anatomical(
            arm, "R",
            pitch_deg=-48.0 + 3.0 * math.cos(a * 2.0), abduct_deg=14.0, twist_deg=12.0,
            elbow_bend_deg=62.0, forearm_in_deg=14.0,
        )

    def lerp_val(a: float, b: float, t: float) -> float:
        return a + (b - a) * t

    # 1. IDLE (2.4s loop = 72 frames @ 30fps): soft chest breath, gentle weight shift, relaxed anatomical arms
    def pose_idle(arm: bpy.types.Object, p: float) -> None:
        w1 = math.sin(p * math.tau)
        w2 = math.sin(p * math.tau * 2.0)
        set_bone_char_loc(arm, "Hips", dx=0.008 * w1, dy=0.0, dz=0.008 * w2)
        set_bone_char_rot(arm, "Hips", rx_deg=1.2 * w2, ry_deg=1.0 * w1, rz_deg=2.0 * w1)
        set_bone_char_rot(arm, "Spine", rx_deg=-1.6 * w2, ry_deg=-0.7 * w1, rz_deg=-1.3 * w1)
        set_bone_char_rot(arm, "Chest", rx_deg=-2.2 * w2, ry_deg=-0.5 * w1, rz_deg=-1.0 * w1)
        set_bone_char_rot(arm, "Neck", rx_deg=1.2 * w2, rz_deg=2.4 * w1)
        set_bone_char_rot(arm, "Head", rx_deg=2.0 * math.sin(p * math.tau + 0.5), ry_deg=1.8 * w1, rz_deg=4.8 * math.sin(p * math.tau - 0.3))
        set_bone_char_rot(arm, "ShoulderL", ry_deg=1.8 * w2)
        set_bone_char_rot(arm, "ShoulderR", ry_deg=-1.8 * w2)
        set_arm_pose_anatomical(arm, "L", pitch_deg=2.5 + 2.0 * w1, abduct_deg=6.5 + 0.8 * w2, twist_deg=4.0, elbow_bend_deg=(14.0 + 3.0 * w2) if not is_watchman else (42.0 + 3.0 * w2), forearm_in_deg=5.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=(2.5 - 2.0 * w1) if not is_watchman else (-10.0 + 2.0 * w1), abduct_deg=(6.5 + 0.8 * w2) if not is_watchman else 14.0, twist_deg=4.0, elbow_bend_deg=(14.0 - 2.5 * w1) if not is_watchman else (50.0 + 2.5 * w2), forearm_in_deg=5.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-2.5 - 1.2 * w1)
        set_bone_char_rot(arm, "ShinL", rx_deg=4.5 + 1.5 * w1)
        set_bone_char_rot(arm, "ThighR", rx_deg=-2.5 + 1.2 * w1)
        set_bone_char_rot(arm, "ShinR", rx_deg=4.5 - 1.5 * w1)
        set_bone_char_rot(arm, "CoatTail", rx_deg=2.5 * w2)

    idle_mc = _load_clip("Idle")
    if idle_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "Idle", idle_mc, loop=True, stride_scale=stride_scale,
            mask_bones=arm_mask_both,
            overlay_callback=_watchman_arms_overlay if is_watchman else _relaxed_idle_arms_overlay,
        )
    else:
        bake_nla_action(arm_obj, "Idle", 72, pose_idle, fps=30, loop=True, step=3)

    # 2. WALK (0.87s loop = 26 frames): natural asymmetric contact -> down -> passing -> up gait!
    def pose_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        # Double-frequency vertical bob: lowest at stance absorption, highest at passing!
        bob = -0.022 * math.cos(a * 2.0 - 0.35) - 0.008
        set_bone_char_loc(arm, "Hips", dx=0.024 * s, dy=0.0, dz=bob)
        set_bone_char_rot(arm, "Hips", rx_deg=3.0 + 1.4 * math.cos(a * 2.0), ry_deg=3.6 * s, rz_deg=-7.2 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=2.8, ry_deg=-2.2 * s, rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=2.0, ry_deg=-1.8 * s, rz_deg=5.2 * s)
        set_bone_char_rot(arm, "Neck", rx_deg=-2.8, rz_deg=-2.2 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-1.6 + 1.1 * math.cos(a * 2.0), rz_deg=-1.6 * s)

        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            # Natural relaxed Flemish walk: clean heel strike, gentle stance flex, crisp swing knee
            thigh_rx = -24.0 * sp - 2.5 + 2.5 * math.sin(ph * 2.0)
            swing_lift = max(0.0, cp) ** 1.35 * 48.0
            stance_absorb = max(0.0, -cp) * max(0.0, sp) * 12.0
            knee_bend = swing_lift + stance_absorb + 6.0
            foot_rx = -11.0 * max(0.0, sp) + 18.0 * max(0.0, -sp) * max(0.0, -cp) - knee_bend * 0.24
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=thigh_rx)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=knee_bend)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=foot_rx)

        set_bone_char_rot(arm, "ShoulderL", rz_deg=-2.8 * s)
        set_bone_char_rot(arm, "ShoulderR", rz_deg=-2.8 * s)

        # Phase-lagged pure sagittal arm swing: arms hang close & natural with zero chicken-wing splay!
        arm_s = math.sin(a - 0.18)
        arm_l_pitch = 23.0 * arm_s
        arm_r_pitch = -23.0 * arm_s
        el_l_bend = 10.0 + max(0.0, -arm_s) * 18.0 + 4.0 * (0.5 - 0.5 * c)
        el_r_bend = 10.0 + max(0.0, arm_s) * 18.0 + 4.0 * (0.5 + 0.5 * c)
        set_arm_pose_anatomical(arm, "L", pitch_deg=arm_l_pitch if not is_watchman else (arm_l_pitch * 0.35 - 8.0), abduct_deg=5.5 if not is_watchman else 10.0, twist_deg=5.0, elbow_bend_deg=el_l_bend if not is_watchman else (46.0 - 4.0 * arm_s), forearm_in_deg=7.0, hand_pitch_deg=6.0 * arm_s)
        set_arm_pose_anatomical(arm, "R", pitch_deg=arm_r_pitch if not is_watchman else (arm_r_pitch * 0.30 - 12.0), abduct_deg=5.5 if not is_watchman else 13.0, twist_deg=5.0, elbow_bend_deg=el_r_bend if not is_watchman else (54.0 + 4.0 * arm_s), forearm_in_deg=7.0, hand_pitch_deg=-6.0 * arm_s)
        set_bone_char_rot(arm, "CoatTail", rx_deg=7.0 + 6.5 * math.sin(a * 2.0 - 0.7), rz_deg=-3.2 * s)

    walk_clip_name = "Walk_Watchman" if is_watchman else ("Walk_Villager" if char_role == "villager" else "Walk")
    walk_mc = _load_clip(walk_clip_name) or _load_clip("Walk")
    if walk_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "Walk", walk_mc, loop=True, stride_scale=stride_scale,
            mask_bones=arm_mask_both if is_watchman else None,
            overlay_callback=_watchman_arms_overlay if is_watchman else None,
        )
    else:
        bake_nla_action(arm_obj, "Walk", 26, pose_walk, fps=30, loop=True, step=2)

    # 3. RUN (0.60s loop = 18 frames): athletic sprint with flight phase, high heel kick & tucked straight arm pump!
    def pose_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        # Stance absorption dip (-0.052) -> airborne flight apex (+0.030)
        bob = -0.041 * math.cos(a * 2.0 - 0.30) - 0.011
        set_bone_char_loc(arm, "Hips", dx=0.018 * s, dy=0.0, dz=bob)
        set_bone_char_rot(arm, "Hips", rx_deg=8.0 + 2.8 * math.cos(a * 2.0), ry_deg=3.5 * s, rz_deg=-10.5 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=9.0, ry_deg=-2.4 * s, rz_deg=6.8 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=7.0, ry_deg=-1.8 * s, rz_deg=8.5 * s)
        set_bone_char_rot(arm, "Neck", rx_deg=-10.0, rz_deg=-3.2 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-12.0 + 2.0 * math.cos(a * 2.0), rz_deg=-2.4 * s)

        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            # Strong front knee drive, balanced rear push-off, athletic heel recovery!
            thigh_rx = -39.0 * sp - 8.0
            heel_recovery = max(0.0, cp) ** 1.15 * 82.0
            stance_flex = max(0.0, -sp) * 16.0
            knee_bend = heel_recovery + stance_flex + 12.0
            foot_rx = -15.0 * max(0.0, sp) + 26.0 * max(0.0, -sp) - knee_bend * 0.22
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=thigh_rx)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=knee_bend)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=foot_rx)

        set_bone_char_rot(arm, "ShoulderL", rz_deg=-4.2 * s)
        set_bone_char_rot(arm, "ShoulderR", rz_deg=-4.2 * s)
        # Tight athletic elbows pumping straight forward toward chest centerline — ZERO outward splay!
        arm_s = math.sin(a - 0.10)
        set_arm_pose_anatomical(arm, "L", pitch_deg=36.0 * arm_s + 2.0, abduct_deg=5.2, twist_deg=12.0, elbow_bend_deg=76.0 + 14.0 * (-arm_s), forearm_in_deg=12.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=(-36.0 * arm_s + 2.0) if not is_watchman else (-22.0 * arm_s - 12.0), abduct_deg=5.2 if not is_watchman else 13.0, twist_deg=12.0, elbow_bend_deg=(76.0 + 14.0 * arm_s) if not is_watchman else 68.0, forearm_in_deg=12.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=26.0 + 12.0 * math.sin(a * 2.0 - 0.6), rz_deg=-6.0 * s)

    run_mc = _load_clip("Run")
    if run_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "Run", run_mc, loop=True, stride_scale=stride_scale,
            mask_bones=arm_mask_both if is_watchman else None,
            overlay_callback=_watchman_arms_overlay if is_watchman else None,
        )
    else:
        bake_nla_action(arm_obj, "Run", 18, pose_run, fps=30, loop=True, step=1)

    # 4a. JUMP_START (0.37s one-shot = 11 frames): explosive push-off & upward arm drive!
    def pose_jump_start(arm: bpy.types.Object, p: float) -> None:
        e = math.sin(p * math.pi * 0.5)
        set_bone_char_loc(arm, "Hips", dz=lerp_val(-0.10, 0.08, e))
        set_bone_char_rot(arm, "Hips", rx_deg=lerp_val(18.0, 4.0, e))
        set_bone_char_rot(arm, "Spine", rx_deg=lerp_val(10.0, -4.0, e))
        set_bone_char_rot(arm, "Chest", rx_deg=lerp_val(6.0, -6.0, e))
        set_bone_char_rot(arm, "Head", rx_deg=lerp_val(-14.0, -8.0, e))
        set_arm_pose_anatomical(arm, "L", pitch_deg=lerp_val(16.0, -44.0, e), abduct_deg=lerp_val(6.0, 8.5, e), twist_deg=9.0, elbow_bend_deg=lerp_val(44.0, 68.0, e), forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=lerp_val(14.0, -12.0, e), abduct_deg=lerp_val(6.0, 9.5, e), twist_deg=9.0, elbow_bend_deg=lerp_val(40.0, 64.0, e), forearm_in_deg=10.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=lerp_val(-28.0, -54.0, e))
        set_bone_char_rot(arm, "ShinL", rx_deg=lerp_val(56.0, 84.0, e))
        set_bone_char_rot(arm, "FootL", rx_deg=lerp_val(-12.0, 20.0, e))
        set_bone_char_rot(arm, "ThighR", rx_deg=lerp_val(-24.0, 14.0, e))
        set_bone_char_rot(arm, "ShinR", rx_deg=lerp_val(50.0, 38.0, e))
        set_bone_char_rot(arm, "FootR", rx_deg=lerp_val(-10.0, 30.0, e))
        set_bone_char_rot(arm, "CoatTail", rx_deg=lerp_val(12.0, 38.0, e))

    js_mc = _load_clip("JumpStart")
    if js_mc is not None and not is_watchman:
        bake_mocap_nla_action(arm_obj, "JumpStart", js_mc, loop=False, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "JumpStart", 11, pose_jump_start, fps=30, loop=False, step=1)

    # 4b. JUMP_FALL (0.60s loop = 18 frames): balanced airborne hang/descent ready to absorb landing!
    def pose_jump_fall(arm: bpy.types.Object, p: float) -> None:
        w = math.sin(p * math.tau)
        set_bone_char_loc(arm, "Hips", dz=0.04 + 0.015 * w)
        set_bone_char_rot(arm, "Hips", rx_deg=6.0 + 2.0 * w)
        set_bone_char_rot(arm, "Spine", rx_deg=4.0)
        set_bone_char_rot(arm, "Chest", rx_deg=-4.0 + 2.0 * w)
        set_bone_char_rot(arm, "Head", rx_deg=-4.0)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-30.0 - 4.0 * w, abduct_deg=18.0 + 2.0 * w, twist_deg=6.0, elbow_bend_deg=44.0, forearm_in_deg=6.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-18.0 + 4.0 * w, abduct_deg=18.0 - 2.0 * w, twist_deg=6.0, elbow_bend_deg=44.0, forearm_in_deg=6.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-38.0 - 4.0 * w)
        set_bone_char_rot(arm, "ShinL", rx_deg=62.0)
        set_bone_char_rot(arm, "FootL", rx_deg=18.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-10.0 + 4.0 * w)
        set_bone_char_rot(arm, "ShinR", rx_deg=38.0)
        set_bone_char_rot(arm, "FootR", rx_deg=22.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=40.0 + 6.0 * w)

    jf_mc = _load_clip("JumpFall")
    if jf_mc is not None and not is_watchman:
        bake_mocap_nla_action(arm_obj, "JumpFall", jf_mc, loop=True, stride_scale=stride_scale)
        bake_mocap_nla_action(arm_obj, "Jump", jf_mc, loop=True, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "JumpFall", 18, pose_jump_fall, fps=30, loop=True, step=2)
        # Backward-compatible Jump clip matches JumpFall
        bake_nla_action(arm_obj, "Jump", 18, pose_jump_fall, fps=30, loop=True, step=2)

    # 4c. CROUCH_IDLE (2.0s loop = 60 frames): low stealthy ready crouch with subtle breathing
    def pose_crouch_idle(arm: bpy.types.Object, p: float) -> None:
        w = math.sin(p * math.tau)
        set_bone_char_loc(arm, "Hips", dz=-0.34 + 0.010 * w)
        set_bone_char_rot(arm, "Hips", rx_deg=16.0 + 1.2 * w)
        set_bone_char_rot(arm, "Spine", rx_deg=14.0 - 1.2 * w)
        set_bone_char_rot(arm, "Chest", rx_deg=8.0 - 1.5 * w)
        set_bone_char_rot(arm, "Head", rx_deg=-30.0 + 1.8 * w, rz_deg=3.0 * w)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-24.0 + 2.0 * w, abduct_deg=7.0, twist_deg=10.0, elbow_bend_deg=62.0, forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-24.0 - 2.0 * w, abduct_deg=7.0, twist_deg=10.0, elbow_bend_deg=62.0, forearm_in_deg=10.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-58.0)
        set_bone_char_rot(arm, "ShinL", rx_deg=96.0)
        set_bone_char_rot(arm, "FootL", rx_deg=-38.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-46.0)
        set_bone_char_rot(arm, "ShinR", rx_deg=82.0)
        set_bone_char_rot(arm, "FootR", rx_deg=-36.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=24.0 + 2.0 * w)

    ci_mc = _load_clip("CrouchIdle")
    if ci_mc is not None:
        bake_mocap_nla_action(arm_obj, "CrouchIdle", ci_mc, loop=True, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "CrouchIdle", 60, pose_crouch_idle, fps=30, loop=True, step=4)

    # 4d. CROUCH_WALK (0.93s loop = 28 frames): quiet low stalking walk
    def pose_crouch_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dx=0.022 * s, dz=-0.32 - 0.018 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Hips", rx_deg=16.0, ry_deg=3.0 * s, rz_deg=-8.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=14.0, rz_deg=4.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=9.0, rz_deg=5.0 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-30.0, rz_deg=-2.0 * s)
        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            thigh_rx = -50.0 - 24.0 * sp
            knee_bend = 78.0 + max(0.0, cp) * 32.0 + 10.0 * max(0.0, sp)
            foot_rx = -(thigh_rx + knee_bend) * 0.72
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=thigh_rx)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=knee_bend)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=foot_rx)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-22.0 + 18.0 * s, abduct_deg=6.5, twist_deg=10.0, elbow_bend_deg=64.0 + 8.0 * max(0.0, -s), forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-22.0 - 18.0 * s, abduct_deg=6.5, twist_deg=10.0, elbow_bend_deg=64.0 + 8.0 * max(0.0, s), forearm_in_deg=10.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=26.0 + 5.0 * math.sin(a * 2.0))

    cw_mc = _load_clip("CrouchWalk")
    if cw_mc is not None:
        bake_mocap_nla_action(arm_obj, "CrouchWalk", cw_mc, loop=True, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "CrouchWalk", 28, pose_crouch_walk, fps=30, loop=True, step=2)

    # 4e. CROUCH_RUN (0.60s loop = 18 frames): urgent hunched tactical crouch-sprint!
    def pose_crouch_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dx=0.020 * s, dz=-0.28 - 0.032 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Hips", rx_deg=18.0 + 2.0 * math.cos(a * 2.0), ry_deg=3.5 * s, rz_deg=-10.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=16.0, rz_deg=6.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=10.0, rz_deg=7.5 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-34.0, rz_deg=-2.5 * s)
        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            thigh_rx = -44.0 - 38.0 * sp
            knee_bend = 64.0 + max(0.0, cp) * 48.0
            foot_rx = -18.0 * max(0.0, sp) + 20.0 * max(0.0, -sp) - knee_bend * 0.28
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=thigh_rx)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=knee_bend)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=foot_rx)
        arm_s = math.sin(a - 0.10)
        set_arm_pose_anatomical(arm, "L", pitch_deg=34.0 * arm_s - 12.0, abduct_deg=6.0, twist_deg=12.0, elbow_bend_deg=86.0 + 10.0 * (-arm_s), forearm_in_deg=12.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-34.0 * arm_s - 12.0, abduct_deg=6.0, twist_deg=12.0, elbow_bend_deg=86.0 + 10.0 * arm_s, forearm_in_deg=12.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=32.0 + 10.0 * math.sin(a * 2.0 - 0.5))

    cr_mc = _load_clip("CrouchRun")
    if cr_mc is not None:
        bake_mocap_nla_action(arm_obj, "CrouchRun", cr_mc, loop=True, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "CrouchRun", 18, pose_crouch_run, fps=30, loop=True, step=1)

    # 11. CLIMB_HANG (1.20s loop = 36 frames): overhead ledge clasp with subtle breathing sway & wall-braced knees
    def pose_climb_hang(arm: bpy.types.Object, p: float) -> None:
        w = math.sin(p * math.tau)
        set_bone_char_loc(arm, "Hips", dz=-0.10 + 0.018 * w, dy=0.05)
        set_bone_char_rot(arm, "Hips", rx_deg=-4.0 + 2.0 * w)
        set_bone_char_rot(arm, "Spine", rx_deg=4.0)
        set_bone_char_rot(arm, "Chest", rx_deg=-5.0 + 2.0 * w)
        set_bone_char_rot(arm, "Head", rx_deg=-22.0 + 3.0 * w)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-158.0, abduct_deg=11.0, twist_deg=6.0, elbow_bend_deg=22.0 - 4.0 * w, forearm_in_deg=4.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-158.0, abduct_deg=11.0, twist_deg=6.0, elbow_bend_deg=22.0 - 4.0 * w, forearm_in_deg=4.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-18.0 + 4.0 * w)
        set_bone_char_rot(arm, "ShinL", rx_deg=34.0)
        set_bone_char_rot(arm, "FootL", rx_deg=28.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-12.0 - 4.0 * w)
        set_bone_char_rot(arm, "ShinR", rx_deg=26.0)
        set_bone_char_rot(arm, "FootR", rx_deg=24.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=10.0 + 4.0 * w)

    bake_nla_action(arm_obj, "ClimbHang", 36, pose_climb_hang, fps=30, loop=True, step=3)

    # 12. CLIMB_SHIMMY (0.80s loop = 24 frames): alternating hand-over-hand lateral ledge shimmy
    def pose_climb_shimmy(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dx=0.032 * s, dz=-0.10 + 0.024 * abs(s), dy=0.05)
        set_bone_char_rot(arm, "Hips", ry_deg=6.0 * s, rz_deg=-5.0 * s)
        set_bone_char_rot(arm, "Spine", ry_deg=-4.0 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-5.0, ry_deg=-4.0 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-22.0)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-154.0 + 10.0 * max(0.0, s), abduct_deg=11.0 + 10.0 * max(0.0, c), twist_deg=6.0, elbow_bend_deg=20.0 + 18.0 * max(0.0, s), forearm_in_deg=4.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-154.0 + 10.0 * max(0.0, -s), abduct_deg=11.0 + 10.0 * max(0.0, -c), twist_deg=6.0, elbow_bend_deg=20.0 + 18.0 * max(0.0, -s), forearm_in_deg=4.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-20.0 + 8.0 * s)
        set_bone_char_rot(arm, "ShinL", rx_deg=32.0 + 10.0 * max(0.0, s))
        set_bone_char_rot(arm, "ThighR", rx_deg=-20.0 - 8.0 * s)
        set_bone_char_rot(arm, "ShinR", rx_deg=32.0 + 10.0 * max(0.0, -s))
        set_bone_char_rot(arm, "CoatTail", rx_deg=12.0, ry_deg=5.0 * s)

    bake_nla_action(arm_obj, "ClimbShimmy", 24, pose_climb_shimmy, fps=30, loop=True, step=2)

    # 13. MANTLE_UP (0.73s one-shot = 22 frames): pull-up -> palm press -> right knee drive -> clean stand-up!
    def pose_mantle_up(arm: bpy.types.Object, p: float) -> None:
        if p < 0.35:
            t = p / 0.35
            e = t * t * (3.0 - 2.0 * t)
            set_bone_char_loc(arm, "Hips", dz=lerp_val(-0.10, 0.08, e), dy=lerp_val(0.05, -0.06, e))
            set_bone_char_rot(arm, "Hips", rx_deg=lerp_val(-4.0, 26.0, e))
            set_bone_char_rot(arm, "Spine", rx_deg=lerp_val(4.0, 14.0, e))
            set_bone_char_rot(arm, "Head", rx_deg=lerp_val(-22.0, -8.0, e))
            set_arm_pose_anatomical(arm, "L", pitch_deg=lerp_val(-158.0, -78.0, e), abduct_deg=13.0, twist_deg=10.0, elbow_bend_deg=lerp_val(22.0, 88.0, e), forearm_in_deg=4.0)
            set_arm_pose_anatomical(arm, "R", pitch_deg=lerp_val(-158.0, -78.0, e), abduct_deg=13.0, twist_deg=10.0, elbow_bend_deg=lerp_val(22.0, 88.0, e), forearm_in_deg=4.0)
            set_bone_char_rot(arm, "ThighR", rx_deg=lerp_val(-12.0, -68.0, e))
            set_bone_char_rot(arm, "ShinR", rx_deg=lerp_val(26.0, 96.0, e))
            set_bone_char_rot(arm, "ThighL", rx_deg=lerp_val(-18.0, 16.0, e))
            set_bone_char_rot(arm, "ShinL", rx_deg=lerp_val(34.0, 38.0, e))
        elif p < 0.72:
            t = (p - 0.35) / 0.37
            e = t * t * (3.0 - 2.0 * t)
            set_bone_char_loc(arm, "Hips", dz=lerp_val(0.08, -0.04, e), dy=lerp_val(-0.06, -0.10, e))
            set_bone_char_rot(arm, "Hips", rx_deg=lerp_val(26.0, 18.0, e))
            set_bone_char_rot(arm, "Spine", rx_deg=lerp_val(14.0, 10.0, e))
            set_bone_char_rot(arm, "Head", rx_deg=lerp_val(-8.0, -4.0, e))
            set_arm_pose_anatomical(arm, "L", pitch_deg=lerp_val(-78.0, -28.0, e), abduct_deg=14.0, twist_deg=8.0, elbow_bend_deg=lerp_val(88.0, 26.0, e), forearm_in_deg=4.0)
            set_arm_pose_anatomical(arm, "R", pitch_deg=lerp_val(-78.0, -28.0, e), abduct_deg=14.0, twist_deg=8.0, elbow_bend_deg=lerp_val(88.0, 26.0, e), forearm_in_deg=4.0)
            set_bone_char_rot(arm, "ThighR", rx_deg=lerp_val(-68.0, -32.0, e))
            set_bone_char_rot(arm, "ShinR", rx_deg=lerp_val(96.0, 48.0, e))
            set_bone_char_rot(arm, "ThighL", rx_deg=lerp_val(16.0, -24.0, e))
            set_bone_char_rot(arm, "ShinL", rx_deg=lerp_val(38.0, 40.0, e))
        else:
            t = (p - 0.72) / 0.28
            e = t * t * (3.0 - 2.0 * t)
            set_bone_char_loc(arm, "Hips", dz=lerp_val(-0.04, 0.0, e), dy=lerp_val(-0.10, 0.0, e))
            set_bone_char_rot(arm, "Hips", rx_deg=lerp_val(18.0, 0.0, e))
            set_bone_char_rot(arm, "Spine", rx_deg=lerp_val(10.0, 0.0, e))
            set_bone_char_rot(arm, "Head", rx_deg=lerp_val(-4.0, 0.0, e))
            set_arm_pose_anatomical(arm, "L", pitch_deg=lerp_val(-28.0, 2.0, e), abduct_deg=lerp_val(14.0, 6.5, e), twist_deg=4.0, elbow_bend_deg=lerp_val(26.0, 14.0, e))
            set_arm_pose_anatomical(arm, "R", pitch_deg=lerp_val(-28.0, 2.0, e), abduct_deg=lerp_val(14.0, 6.5, e), twist_deg=4.0, elbow_bend_deg=lerp_val(26.0, 14.0, e))
            set_bone_char_rot(arm, "ThighR", rx_deg=lerp_val(-32.0, 0.0, e))
            set_bone_char_rot(arm, "ShinR", rx_deg=lerp_val(48.0, 4.0, e))
            set_bone_char_rot(arm, "ThighL", rx_deg=lerp_val(-24.0, 0.0, e))
            set_bone_char_rot(arm, "ShinL", rx_deg=lerp_val(40.0, 4.0, e))

    bake_nla_action(arm_obj, "MantleUp", 22, pose_mantle_up, fps=30, loop=False, step=1)

    # 14. SWIM_IDLE (1.40s loop = 42 frames): calm upright water treading with gentle figure-8 sculling!
    def pose_swim_idle(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dz=-0.02 + 0.028 * s)
        set_bone_char_rot(arm, "Hips", rx_deg=4.0 + 2.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=3.0)
        set_bone_char_rot(arm, "Chest", rx_deg=2.0)
        set_bone_char_rot(arm, "Head", rx_deg=-6.0 - 2.0 * s)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-42.0 + 14.0 * s, abduct_deg=20.0 + 14.0 * c, twist_deg=-6.0, elbow_bend_deg=54.0 - 14.0 * s, forearm_in_deg=14.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-42.0 + 14.0 * s, abduct_deg=20.0 + 14.0 * c, twist_deg=-6.0, elbow_bend_deg=54.0 - 14.0 * s, forearm_in_deg=14.0)
        for tag, ph in (("L", a * 2.0), ("R", a * 2.0 + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=-18.0 - 18.0 * sp)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=34.0 + 34.0 * (0.5 + 0.5 * cp))
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=24.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=14.0 + 6.0 * s)

    bake_nla_action(arm_obj, "SwimIdle", 42, pose_swim_idle, fps=30, loop=True, step=3)

    # 15. SWIM_FORWARD (0.93s loop = 28 frames): clean heads-up horizontal breaststroke!
    def pose_swim_forward(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dz=-0.10 + 0.025 * s)
        set_bone_char_rot(arm, "Hips", rx_deg=48.0 + 4.0 * s, ry_deg=3.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=-6.0)
        set_bone_char_rot(arm, "Chest", rx_deg=-8.0 - 3.0 * s)
        set_bone_char_rot(arm, "Neck", rx_deg=-18.0)
        set_bone_char_rot(arm, "Head", rx_deg=-18.0 + 3.0 * s)
        # Classic horizontal breaststroke: hands reach forward together (-126 deg), sweep wide out-and-back (-68 deg)!
        sweep_phase = 0.5 + 0.5 * s
        sweep_pitch = -126.0 + 58.0 * sweep_phase
        sweep_abd = 10.0 + 40.0 * max(0.0, c)
        sweep_bend = 16.0 + 42.0 * max(0.0, -c)
        set_arm_pose_anatomical(arm, "L", pitch_deg=sweep_pitch, abduct_deg=sweep_abd, twist_deg=-6.0, elbow_bend_deg=sweep_bend, forearm_in_deg=8.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=sweep_pitch, abduct_deg=sweep_abd, twist_deg=-6.0, elbow_bend_deg=sweep_bend, forearm_in_deg=8.0)
        # Synchronized frog-style breaststroke kick
        kick = max(0.0, -s)
        for tag in ("L", "R"):
            sx_k = 1.0 if tag == "L" else -1.0
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=-10.0 - 18.0 * kick, ry_deg=-sx_k * 14.0 * kick)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=14.0 + 42.0 * kick)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=26.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=14.0 + 5.0 * c)

    bake_nla_action(arm_obj, "SwimForward", 28, pose_swim_forward, fps=30, loop=True, step=2)

    # 16. MOUNT_DRAGON (0.67s one-shot = 20 frames): athletic vault swinging right leg over dragon saddle
    def pose_mount_dragon(arm: bpy.types.Object, p: float) -> None:
        env = math.sin(p * math.pi)
        t = p * p * (3.0 - 2.0 * p)
        set_bone_char_loc(arm, "Hips", dz=lerp_val(0.0, 0.14, env))
        set_bone_char_rot(arm, "Hips", rx_deg=lerp_val(0.0, 14.0, env), rz_deg=-18.0 * env)
        set_bone_char_rot(arm, "Spine", rx_deg=10.0 * env)
        set_bone_char_rot(arm, "Chest", rx_deg=8.0 * env)
        set_bone_char_rot(arm, "Head", rx_deg=-10.0 * env)
        set_arm_pose_anatomical(arm, "L", pitch_deg=lerp_val(0.0, -52.0, t), abduct_deg=12.0, twist_deg=10.0, elbow_bend_deg=lerp_val(14.0, 56.0, t))
        set_arm_pose_anatomical(arm, "R", pitch_deg=lerp_val(0.0, -52.0, t), abduct_deg=12.0, twist_deg=10.0, elbow_bend_deg=lerp_val(14.0, 56.0, t))
        # Left leg stays braced then straddles OUTWARD (-ry for L, +ry for R!); Right leg swings high over the dragon's back!
        set_bone_char_rot(arm, "ThighL", rx_deg=lerp_val(0.0, -48.0, t), ry_deg=lerp_val(0.0, -30.0, t))
        set_bone_char_rot(arm, "ShinL", rx_deg=lerp_val(4.0, 56.0, t))
        set_bone_char_rot(arm, "ThighR", rx_deg=lerp_val(0.0, -48.0, t) - 28.0 * env, ry_deg=lerp_val(0.0, 30.0, t) + 22.0 * env)
        set_bone_char_rot(arm, "ShinR", rx_deg=lerp_val(4.0, 56.0, t) + 18.0 * env)
        set_bone_char_rot(arm, "CoatTail", rx_deg=26.0 * env)

    bake_nla_action(arm_obj, "MountDragon", 20, pose_mount_dragon, fps=30, loop=False, step=1)

    # 17. RIDE_IDLE (1.60s loop = 48 frames): poised dragon-rider astride saddle gripping neck crest (legs straddled OUTWARD!)
    def pose_ride_idle(arm: bpy.types.Object, p: float) -> None:
        w = math.sin(p * math.tau)
        set_bone_char_loc(arm, "Hips", dz=0.012 * w)
        set_bone_char_rot(arm, "Hips", rx_deg=-4.0 + 1.5 * w)
        set_bone_char_rot(arm, "Spine", rx_deg=8.0 + 1.5 * w)
        set_bone_char_rot(arm, "Chest", rx_deg=6.0 - 1.5 * w)
        set_bone_char_rot(arm, "Head", rx_deg=-8.0 + 1.5 * w, rz_deg=3.5 * math.sin(p * math.tau * 0.5))
        set_arm_pose_anatomical(arm, "L", pitch_deg=-46.0 + 2.5 * w, abduct_deg=11.0, twist_deg=12.0, elbow_bend_deg=56.0, forearm_in_deg=8.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-46.0 + 2.5 * w, abduct_deg=11.0, twist_deg=12.0, elbow_bend_deg=56.0, forearm_in_deg=8.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-48.0, ry_deg=-30.0)
        set_bone_char_rot(arm, "ShinL", rx_deg=56.0)
        set_bone_char_rot(arm, "FootL", rx_deg=-6.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-48.0, ry_deg=30.0)
        set_bone_char_rot(arm, "ShinR", rx_deg=56.0)
        set_bone_char_rot(arm, "FootR", rx_deg=-6.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=32.0 + 4.0 * w)

    bake_nla_action(arm_obj, "RideIdle", 48, pose_ride_idle, fps=30, loop=True, step=3)

    # 18. RIDE_RUN (0.67s loop = 20 frames): forward jockey lean absorbing quadrupedal dragon gallop
    def pose_ride_run(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        c = math.cos(a)
        set_bone_char_loc(arm, "Hips", dz=0.032 * s)
        set_bone_char_rot(arm, "Hips", rx_deg=12.0 + 4.0 * c)
        set_bone_char_rot(arm, "Spine", rx_deg=14.0 + 3.0 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=10.0)
        set_bone_char_rot(arm, "Head", rx_deg=-24.0 - 3.0 * s)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-58.0 + 4.0 * c, abduct_deg=10.0, twist_deg=14.0, elbow_bend_deg=48.0, forearm_in_deg=8.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-58.0 + 4.0 * c, abduct_deg=10.0, twist_deg=14.0, elbow_bend_deg=48.0, forearm_in_deg=8.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-52.0, ry_deg=-32.0)
        set_bone_char_rot(arm, "ShinL", rx_deg=62.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-52.0, ry_deg=32.0)
        set_bone_char_rot(arm, "ShinR", rx_deg=62.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=44.0 + 10.0 * s)

    bake_nla_action(arm_obj, "RideRun", 20, pose_ride_run, fps=30, loop=True, step=2)

    # 19. RIDE_AIR (0.93s loop = 28 frames): aerodynamic wind-tucked aerial dragon rider pose!
    def pose_ride_air(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        set_bone_char_loc(arm, "Hips", dz=0.018 * s)
        set_bone_char_rot(arm, "Hips", rx_deg=20.0 + 3.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=18.0 + 2.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=14.0)
        set_bone_char_rot(arm, "Neck", rx_deg=-14.0)
        set_bone_char_rot(arm, "Head", rx_deg=-26.0 - 2.0 * s)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-68.0 + 3.0 * s, abduct_deg=10.0, twist_deg=14.0, elbow_bend_deg=38.0, forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-68.0 + 3.0 * s, abduct_deg=10.0, twist_deg=14.0, elbow_bend_deg=38.0, forearm_in_deg=10.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-56.0, ry_deg=-34.0)
        set_bone_char_rot(arm, "ShinL", rx_deg=68.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-56.0, ry_deg=34.0)
        set_bone_char_rot(arm, "ShinR", rx_deg=68.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=52.0 + 12.0 * s)

    bake_nla_action(arm_obj, "RideAir", 28, pose_ride_air, fps=30, loop=True, step=2)

    # 5. ROLL (0.50s one-shot = 15 frames): true tucked forward combat somersault!
    def pose_roll(arm: bpy.types.Object, p: float) -> None:
        # Smooth bell curve for crouch tuck & full 360-deg forward rotation
        tuck = math.sin(p * math.pi)
        spin_deg = p * 360.0
        set_bone_char_loc(arm, "Hips", dz=-0.36 * tuck)
        set_bone_char_rot(arm, "Hips", rx_deg=spin_deg)
        set_bone_char_rot(arm, "Spine", rx_deg=32.0 * tuck)
        set_bone_char_rot(arm, "Chest", rx_deg=28.0 * tuck)
        set_bone_char_rot(arm, "Head", rx_deg=26.0 * tuck)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-58.0 * tuck, abduct_deg=6.0, twist_deg=10.0, elbow_bend_deg=92.0 * tuck, forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-58.0 * tuck, abduct_deg=6.0, twist_deg=10.0, elbow_bend_deg=92.0 * tuck, forearm_in_deg=10.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-86.0 * tuck)
        set_bone_char_rot(arm, "ShinL", rx_deg=118.0 * tuck)
        set_bone_char_rot(arm, "ThighR", rx_deg=-80.0 * tuck)
        set_bone_char_rot(arm, "ShinR", rx_deg=112.0 * tuck)
        set_bone_char_rot(arm, "CoatTail", rx_deg=38.0 * tuck)

    bake_nla_action(arm_obj, "Roll", 15, pose_roll, fps=30, loop=False, step=1)

    # 6. CARRY IDLE (2.0s loop = 60 frames): braced stance holding heavy crate/barrel in front of chest!
    def pose_carry_idle(arm: bpy.types.Object, p: float) -> None:
        w = math.sin(p * math.tau)
        set_bone_char_loc(arm, "Hips", dz=-0.03 + 0.008 * w)
        set_bone_char_rot(arm, "Hips", rx_deg=-4.0)
        set_bone_char_rot(arm, "Spine", rx_deg=-5.0 - 1.5 * w)
        set_bone_char_rot(arm, "Chest", rx_deg=-4.0 - 1.5 * w)
        set_bone_char_rot(arm, "Head", rx_deg=8.0 + 1.5 * w)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-46.0 - 2.0 * w, abduct_deg=14.0, twist_deg=12.0, elbow_bend_deg=64.0, forearm_in_deg=14.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-46.0 - 2.0 * w, abduct_deg=14.0, twist_deg=12.0, elbow_bend_deg=64.0, forearm_in_deg=14.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-10.0)
        set_bone_char_rot(arm, "ShinL", rx_deg=16.0)
        set_bone_char_rot(arm, "ThighR", rx_deg=-10.0)
        set_bone_char_rot(arm, "ShinR", rx_deg=16.0)

    if idle_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "CarryIdle", idle_mc, loop=True, stride_scale=stride_scale,
            hip_z_offset=-0.03,
            mask_bones=arm_mask_both,
            overlay_callback=_carry_arms_overlay,
        )
    else:
        bake_nla_action(arm_obj, "CarryIdle", 60, pose_carry_idle, fps=30, loop=True, step=4)

    # 7. CARRY WALK (0.93s loop = 28 frames): steady weighted footsteps while cradling prop!
    def pose_carry_walk(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        bob = -0.022 * math.cos(a * 2.0) - 0.03
        set_bone_char_loc(arm, "Hips", dx=0.024 * s, dz=bob)
        set_bone_char_rot(arm, "Hips", rx_deg=-2.0, ry_deg=3.0 * s, rz_deg=-5.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=-4.0, rz_deg=3.5 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=-3.0, rz_deg=2.5 * s)
        set_bone_char_rot(arm, "Head", rx_deg=6.0)
        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=-22.0 * sp - 10.0)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=max(0.0, cp) * 40.0 + 14.0)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=-10.0 * max(0.0, sp) + 12.0 * max(0.0, -sp))
        set_arm_pose_anatomical(arm, "L", pitch_deg=-48.0 + 3.0 * math.cos(a * 2.0), abduct_deg=14.0, twist_deg=12.0, elbow_bend_deg=62.0, forearm_in_deg=14.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-48.0 + 3.0 * math.cos(a * 2.0), abduct_deg=14.0, twist_deg=12.0, elbow_bend_deg=62.0, forearm_in_deg=14.0)
        set_bone_char_rot(arm, "CoatTail", rx_deg=6.0 + 5.0 * math.sin(a * 2.0 - 0.5))

    if walk_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "CarryWalk", walk_mc, loop=True, stride_scale=0.85 * stride_scale,
            hip_z_offset=-0.03,
            mask_bones=arm_mask_both,
            overlay_callback=_carry_arms_overlay,
        )
    else:
        bake_nla_action(arm_obj, "CarryWalk", 28, pose_carry_walk, fps=30, loop=True, step=2)

    # 8. GREET (0.87s one-shot = 26 frames): friendly raised wave + warm head nod!
    def pose_greet(arm: bpy.types.Object, p: float) -> None:
        env = math.sin(p * math.pi)
        wave = math.sin(p * math.tau * 2.0) * env
        set_bone_char_rot(arm, "Spine", rx_deg=-4.0 * env, rz_deg=-6.0 * env)
        set_bone_char_rot(arm, "Chest", rx_deg=-4.0 * env, rz_deg=-6.0 * env)
        set_bone_char_rot(arm, "Head", rx_deg=10.0 * math.sin(p * math.tau) * env, ry_deg=6.0 * env)
        set_bone_char_rot(arm, "UpperArmL", rx_deg=4.0, ry_deg=adduct)
        set_bone_char_rot(arm, "ForearmL", rx_deg=-20.0)
        # Right arm lifts high and waves cheerfully!
        set_bone_char_rot(arm, "ShoulderR", ry_deg=14.0 * env)
        set_bone_char_rot(arm, "UpperArmR", rx_deg=-42.0 * env, ry_deg=-(adduct * (1.0 - env)) + 52.0 * env)
        set_bone_char_rot(arm, "ForearmR", rx_deg=-68.0 * env, ry_deg=26.0 * wave)
        set_bone_char_rot(arm, "HandR", ry_deg=18.0 * wave)

    greet_mc = _load_clip("Greet")
    if greet_mc is not None and not is_watchman:
        bake_mocap_nla_action(arm_obj, "Greet", greet_mc, loop=False, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "Greet", 26, pose_greet, fps=30, loop=False, step=2)

    # 9. SHOVE (0.67s one-shot = 20 frames): wind-up & decisive forward lunge shove / halberd thrust!
    def pose_shove(arm: bpy.types.Object, p: float) -> None:
        # 0..0.3 wind-up, 0.3..0.6 explosive strike, 0.6..1.0 recover
        if p < 0.30:
            t = p / 0.30
            lunge = -0.35 * math.sin(t * math.pi * 0.5)
        elif p < 0.60:
            t = (p - 0.30) / 0.30
            lunge = -0.35 + 1.35 * math.sin(t * math.pi * 0.5)
        else:
            t = (p - 0.60) / 0.40
            lunge = 1.0 - t
        set_bone_char_loc(arm, "Hips", dy=-0.12 * max(0.0, lunge), dz=-0.04 * abs(lunge))
        set_bone_char_rot(arm, "Hips", rx_deg=10.0 * lunge, rz_deg=-18.0 * lunge)
        set_bone_char_rot(arm, "Spine", rx_deg=8.0 * lunge, rz_deg=-10.0 * lunge)
        set_bone_char_rot(arm, "Chest", rx_deg=8.0 * lunge, rz_deg=-12.0 * lunge)
        set_bone_char_rot(arm, "Head", rx_deg=-12.0 * lunge, rz_deg=16.0 * lunge)
        set_arm_pose_anatomical(arm, "L", pitch_deg=-68.0 * max(0.0, lunge) + 18.0 * max(0.0, -lunge), abduct_deg=10.0, twist_deg=8.0, elbow_bend_deg=26.0 * (1.0 - max(0.0, lunge) * 0.6), forearm_in_deg=8.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-82.0 * max(0.0, lunge) + 26.0 * max(0.0, -lunge), abduct_deg=10.0, twist_deg=8.0, elbow_bend_deg=34.0 * (1.0 - max(0.0, lunge) * 0.7), forearm_in_deg=8.0)
        set_bone_char_rot(arm, "ThighL", rx_deg=-28.0 * max(0.0, lunge))
        set_bone_char_rot(arm, "ShinL", rx_deg=32.0 * max(0.0, lunge))
        set_bone_char_rot(arm, "ThighR", rx_deg=26.0 * max(0.0, lunge))
        set_bone_char_rot(arm, "ShinR", rx_deg=18.0 * max(0.0, lunge))

    shove_mc = _load_clip("Shove")
    if shove_mc is not None and not is_watchman:
        bake_mocap_nla_action(arm_obj, "Shove", shove_mc, loop=False, stride_scale=stride_scale)
    else:
        bake_nla_action(arm_obj, "Shove", 20, pose_shove, fps=30, loop=False, step=1)

    # 10. FLEE (0.53s loop = 16 frames): panicked villager run with hunched shoulders & frantic high arms!
    def pose_flee(arm: bpy.types.Object, p: float) -> None:
        a = p * math.tau
        s = math.sin(a)
        set_bone_char_loc(arm, "Hips", dx=0.025 * s, dz=-0.042 * math.cos(a * 2.0))
        set_bone_char_rot(arm, "Hips", rx_deg=16.0, rz_deg=-14.0 * s)
        set_bone_char_rot(arm, "Spine", rx_deg=10.0, rz_deg=10.0 * s)
        set_bone_char_rot(arm, "Chest", rx_deg=8.0, rz_deg=12.0 * s)
        set_bone_char_rot(arm, "Head", rx_deg=-14.0, rz_deg=18.0 * math.sin(a * 0.5))
        set_bone_char_rot(arm, "ShoulderL", ry_deg=-14.0)
        set_bone_char_rot(arm, "ShoulderR", ry_deg=14.0)
        set_arm_pose_anatomical(arm, "L", pitch_deg=48.0 * s - 28.0, abduct_deg=12.0, twist_deg=8.0, elbow_bend_deg=96.0 + 14.0 * s, forearm_in_deg=10.0)
        set_arm_pose_anatomical(arm, "R", pitch_deg=-48.0 * s - 28.0, abduct_deg=12.0, twist_deg=8.0, elbow_bend_deg=96.0 - 14.0 * s, forearm_in_deg=10.0)
        for tag, ph in (("L", a), ("R", a + math.pi)):
            sp = math.sin(ph)
            cp = math.cos(ph)
            set_bone_char_rot(arm, f"Thigh{tag}", rx_deg=-46.0 * sp - 12.0)
            set_bone_char_rot(arm, f"Shin{tag}", rx_deg=max(0.0, cp) * 76.0 + 16.0)
            set_bone_char_rot(arm, f"Foot{tag}", rx_deg=-14.0 * max(0.0, sp) + 22.0 * max(0.0, -sp))
        set_bone_char_rot(arm, "CoatTail", rx_deg=26.0 + 10.0 * math.sin(a * 2.0))

    flee_mc = _load_clip("Flee")
    if flee_mc is not None:
        bake_mocap_nla_action(
            arm_obj, "Flee", flee_mc, loop=True, stride_scale=stride_scale,
            mask_bones=arm_mask_both if is_watchman else None,
            overlay_callback=_watchman_arms_overlay if is_watchman else None,
        )
    else:
        bake_nla_action(arm_obj, "Flee", 16, pose_flee, fps=30, loop=True, step=1)

    # Auto-bake any extra custom AnimFoundry clips (e.g. RTX 3070 Ti video-extracted moves!)
    extra_dir = os.path.join(mocap_dir, "extra")
    if char_role == "boy" and os.path.isdir(extra_dir):
        existing_tracks = {t.name for t in arm_obj.animation_data.nla_tracks} if arm_obj.animation_data else set()
        for fn in sorted(os.listdir(extra_dir)):
            if not fn.endswith(".motion.json"):
                continue
            mc = load_motion_clip(os.path.join(extra_dir, fn))
            if mc is None:
                continue
            cname = str(mc.get("clip_name") or fn[:-12])
            if cname in existing_tracks:
                continue
            bake_mocap_nla_action(arm_obj, cname, mc, loop=bool(mc.get("loop", True)))
            existing_tracks.add(cname)


# ---------------------------------------------------------------------------
# 1. Protagonist Modeled After User (`char_boy_3d.glb` — Tall Athletic 1.82m Build,
#    Short Brown Crew/Buzz Cut, Blue-Hazel Eyes, Medieval Sage-Emerald Traveling Coat!)
# ---------------------------------------------------------------------------

def build_char_boy(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_char_boy_3d")
    # Material indices:
    # 0 coat (sage-emerald woven wool), 1 coat_trim, 2 linen, 3 trousers, 4 leather, 5 boot, 6 brass,
    # 7 skin, 8 blush, 9 lip, 10 eye_w, 11 iris (blue-hazel!), 12 pupil, 13 hair (short medium-brown!)
    mat_list = [
        mats["boy_coat"], mats["boy_coat_trim"], mats["linen_cream"], mats["trouser_slate"],
        mats["leather_brown"], mats["leather_boot"], mats["brass"],
        mats["skin"], mats["skin_shadow"], mats["skin_lip"],
        mats["eye_white"], mats["eye_iris_blue"], mats["eye_pupil"], mats["hair_chestnut"],
    ]

    bm = bmesh.new()
    # Tall lean-athletic torso with natural V-taper & broad smooth shoulder yoke bridging seamlessly into sleeves!
    torso_rings = [
        _ellipse_ring(0.0, 0.006, 0.94, 0.158, 0.114, 18),                        # Athletic hips
        _ellipse_ring(0.0, 0.004, 1.07, 0.146, 0.106, 18),                        # Lean waist
        _ellipse_ring(0.0, -0.004, 1.23, 0.174, 0.124, 18, front_bulge=0.09),     # Ribcage
        _ellipse_ring(0.0, -0.006, 1.38, 0.204, 0.130, 18, front_bulge=0.11),     # Broad athletic chest
        _ellipse_ring(0.0, 0.000, 1.46, 0.208, 0.116, 18, back_flatten=0.06),     # Broad smooth shoulder yoke
        _ellipse_ring(0.0, 0.004, 1.52, 0.134, 0.092, 18),                        # Athletic trapezius slope
        _ellipse_ring(0.0, 0.004, 1.55, 0.076, 0.074, 18),                        # Collar opening
    ]
    _add_shaped_loft(bm, torso_rings, mat_idx=0, cap_start=True, cap_end=True)

    # Tailored 14th-c. Flemish doublet crescent shoulder seam welts bridging torso yoke & sleeve heads seamlessly!
    for sx in (-1.0, 1.0):
        bm_add_loft_tube(
            bm,
            [
                ((sx * 0.142, -0.072, 1.448), 0.014, 0.018),
                ((sx * 0.176, -0.032, 1.484), 0.018, 0.022),
                ((sx * 0.184, 0.012, 1.488), 0.018, 0.022),
                ((sx * 0.168, 0.062, 1.462), 0.015, 0.018),
                ((sx * 0.138, 0.088, 1.415), 0.012, 0.014),
            ],
            segments=8,
            mat_idx=1,
        )

    # Folded medieval collar hugging back of neck cleanly + tapered laced linen V-placket (ZERO cardboard flaps!)
    collar_pts = [
        ((-0.070, -0.056, 1.522), 0.015, 0.016),
        ((-0.082, -0.005, 1.548), 0.018, 0.019),
        ((-0.058, 0.064, 1.564), 0.019, 0.020),
        ((0.0, 0.082, 1.568), 0.020, 0.020),
        ((0.058, 0.064, 1.564), 0.019, 0.020),
        ((0.082, -0.005, 1.548), 0.018, 0.019),
        ((0.070, -0.056, 1.522), 0.015, 0.016),
    ]
    bm_add_loft_tube(bm, collar_pts, segments=8, mat_idx=1)

    # Cream linen undertunic peeking cleanly in the open V-neck with criss-cross leather shirt lacing!
    bm_add_loft_tube(
        bm,
        [
            ((0.0, -0.078, 1.522), 0.046, 0.020),
            ((0.0, -0.124, 1.438), 0.046, 0.020),
            ((0.0, -0.138, 1.335), 0.028, 0.014),
        ],
        segments=10,
        mat_idx=2,
    )
    # Sleek tapered dark-emerald doublet V-lapels flush against chest
    for sx in (-1.0, 1.0):
        bm_add_loft_tube(
            bm,
            [
                ((sx * 0.070, -0.070, 1.524), 0.016, 0.012),
                ((sx * 0.054, -0.130, 1.425), 0.017, 0.012),
                ((sx * 0.022, -0.144, 1.320), 0.014, 0.010),
                ((0.0, -0.144, 1.292), 0.012, 0.010),
            ],
            segments=6,
            mat_idx=1,
        )
    # Criss-cross leather shirt lacing cords inside V-neck
    for lz, lw, ly in ((1.455, 0.036, -0.136), (1.418, 0.030, -0.142), (1.380, 0.022, -0.146)):
        bm_add_box(bm, (lw * 2.0, 0.009, 0.007), center=(0.0, ly, lz), rot_euler=(0.0, 0.16, 0.0), mat_idx=4)
        bm_add_box(bm, (lw * 2.0, 0.009, 0.007), center=(0.0, ly, lz), rot_euler=(0.0, -0.16, 0.0), mat_idx=4)

    # Tailored medieval ranger/traveler split-tail coat skirt (sleek athletic silhouette with clean outer-thigh clearance!)
    tail_rings = []
    for z, rx, ry, y_off, open_deg in (
        (1.06, 0.160, 0.118, 0.006, 14.0),
        (0.92, 0.186, 0.138, 0.012, 24.0),
        (0.76, 0.208, 0.156, 0.022, 36.0),
        (0.64, 0.220, 0.170, 0.030, 48.0),
    ):
        ring = []
        start_a = -90.0 + open_deg
        span_a = 360.0 - open_deg * 2.0
        for i in range(16):
            frac = i / 15.0
            ang = math.radians(start_a + frac * span_a)
            pleat = 1.0 + 0.026 * math.sin(frac * math.tau * 3.0)
            ring.append((math.cos(ang) * rx * pleat, y_off + math.sin(ang) * ry * pleat, z))
        tail_rings.append(ring)

    v_out_rows = [[bm.verts.new(p) for p in r] for r in tail_rings]
    v_in_rows = [[bm.verts.new((p[0] * 0.92, p[1] * 0.92, p[2])) for p in r] for r in tail_rings]
    n_rows = len(tail_rings)
    n_cols = len(tail_rings[0])
    for ri in range(n_rows - 1):
        for s in range(n_cols - 1):
            f_out = bm.faces.new((v_out_rows[ri][s], v_out_rows[ri][s + 1], v_out_rows[ri + 1][s + 1], v_out_rows[ri + 1][s]))
            f_out.material_index = 0
            f_out.smooth = True
            f_in = bm.faces.new((v_in_rows[ri][s + 1], v_in_rows[ri][s], v_in_rows[ri + 1][s], v_in_rows[ri + 1][s + 1]))
            f_in.material_index = 1
            f_in.smooth = True
        for edge_s in (0, n_cols - 1):
            quad = (
                (v_out_rows[ri][edge_s], v_out_rows[ri + 1][edge_s], v_in_rows[ri + 1][edge_s], v_in_rows[ri][edge_s])
                if edge_s == 0
                else (v_in_rows[ri][edge_s], v_in_rows[ri + 1][edge_s], v_out_rows[ri + 1][edge_s], v_out_rows[ri][edge_s])
            )
            f_e = bm.faces.new(quad)
            f_e.material_index = 1
    for s in range(n_cols - 1):
        f_hem = bm.faces.new((v_out_rows[-1][s], v_out_rows[-1][s + 1], v_in_rows[-1][s + 1], v_in_rows[-1][s]))
        f_hem.material_index = 1

    # Worn pebbled leather belt + hollow brass buckle frame + non-clipping diagonal baldric + multi-part pouch & dagger!
    belt_rings = [
        _ellipse_ring(0.0, 0.004, 1.032, 0.164, 0.124, 18),
        _ellipse_ring(0.0, 0.004, 1.094, 0.160, 0.120, 18),
    ]
    _add_shaped_loft(bm, belt_rings, mat_idx=4, cap_start=False, cap_end=False)
    # Sculpted hollow brass buckle frame (top/bottom/left/right bars + center prong!)
    bm_add_box(bm, (0.076, 0.018, 0.013), center=(0.0, -0.130, 1.092), mat_idx=6)
    bm_add_box(bm, (0.076, 0.018, 0.013), center=(0.0, -0.130, 1.034), mat_idx=6)
    bm_add_box(bm, (0.013, 0.018, 0.070), center=(-0.032, -0.130, 1.063), mat_idx=6)
    bm_add_box(bm, (0.013, 0.018, 0.070), center=(0.032, -0.130, 1.063), mat_idx=6)
    bm_add_box(bm, (0.036, 0.012, 0.008), center=(0.012, -0.134, 1.063), mat_idx=6)
    # Snug non-clipping diagonal baldric strap wrapping closely OVER shoulder & OUTSIDE back/chest!
    bm_add_loft_tube(
        bm,
        [
            ((-0.136, -0.098, 1.500), 0.025, 0.012),
            ((-0.044, -0.156, 1.325), 0.025, 0.012),
            ((0.066, -0.146, 1.160), 0.025, 0.012),
            ((0.172, -0.024, 1.055), 0.025, 0.012),
            ((0.150, 0.132, 1.135), 0.025, 0.012),
            ((0.020, 0.154, 1.330), 0.025, 0.012),
            ((-0.118, 0.134, 1.472), 0.025, 0.012),
            ((-0.132, 0.014, 1.518), 0.025, 0.012),
            ((-0.136, -0.098, 1.500), 0.025, 0.012),
        ],
        segments=6,
        mat_idx=4,
    )
    # Hollow brass chest clasp on baldric
    bm_add_box(bm, (0.048, 0.016, 0.010), center=(-0.044, -0.164, 1.344), mat_idx=6)
    bm_add_box(bm, (0.048, 0.016, 0.010), center=(-0.044, -0.164, 1.306), mat_idx=6)
    bm_add_box(bm, (0.010, 0.016, 0.046), center=(-0.064, -0.164, 1.325), mat_idx=6)
    bm_add_box(bm, (0.010, 0.016, 0.046), center=(-0.024, -0.164, 1.325), mat_idx=6)
    # Sculpted multi-part leather belt pouch (left hip: body + overhanging flap + brass stud!)
    bm_add_box(bm, (0.072, 0.118, 0.124), center=(0.184, 0.016, 0.975), rot_euler=(0.0, -0.08, 0.0), mat_idx=4)
    bm_add_box(bm, (0.082, 0.124, 0.048), center=(0.190, 0.016, 1.022), rot_euler=(0.0, -0.14, 0.0), mat_idx=5)
    bm_add_sphere(bm, 0.014, center=(0.228, 0.016, 1.000), scale=(0.6, 1.0, 1.0), subdivisions=1, mat_idx=6)
    # Medieval belt dagger in leather scabbard + brass chape & pommel (right hip!)
    bm_add_loft_tube(
        bm,
        [
            ((-0.172, -0.015, 1.045), 0.018, 0.012),
            ((-0.192, 0.040, 0.905), 0.015, 0.010),
            ((-0.205, 0.080, 0.790), 0.008, 0.007),
        ],
        segments=6,
        mat_idx=5,
    )
    bm_add_box(bm, (0.022, 0.062, 0.014), center=(-0.168, -0.025, 1.062), rot_euler=(0.35, 0.0, 0.15), mat_idx=6)
    bm_add_loft_tube(
        bm,
        [
            ((-0.168, -0.028, 1.068), 0.014, 0.012),
            ((-0.158, -0.056, 1.132), 0.013, 0.011),
        ],
        segments=6,
        mat_idx=4,
    )
    bm_add_sphere(bm, 0.017, center=(-0.156, -0.062, 1.142), subdivisions=1, mat_idx=6)

    # Athletic proportional relaxed A-pose arms (~22.5 deg splay for minimal LBS shoulder pinch!)
    sh_x, sh_z = 0.190, 1.435
    el_l = Vector((0.296, 0.018, 1.178))
    wr_l = Vector((0.394, -0.018, 0.946))
    ht_l = Vector((0.436, -0.036, 0.850))
    for sx in (1.0, -1.0):
        _add_apose_arm_and_hand(
            bm,
            sx,
            Vector((sx * sh_x, 0.005, sh_z)),
            Vector((sx * el_l.x, el_l.y, el_l.z)),
            Vector((sx * wr_l.x, wr_l.y, wr_l.z)),
            Vector((sx * ht_l.x, ht_l.y, ht_l.z)),
            r_deltoid=0.072,
            r_elbow=0.055,
            r_wrist=0.042,
            m_sleeve=0,
            m_cuff=2,
            m_skin=7,
        )

    # Longer athletic legs + cuffed dark leather riding boots (fuller athletic quad & calf contour!)
    leg_x = 0.098
    for sx in (1.0, -1.0):
        _add_sculpted_leg_and_boot(
            bm, sx * leg_x, hip_z=0.94, knee_z=0.52, ankle_z=0.11,
            r_thigh=0.086, r_knee=0.061, r_calf=0.061,
            m_trouser=3, m_boot=5, m_cuff=4,
        )

    # Sculpted Head, Likeness Face (blue-hazel eyes, straight brow, subtle chin cleft) & Short Brown Crew Cut!
    _add_sculpted_head_and_face(
        bm, neck_z=1.54, head_z=1.695, scale=1.02,
        m_skin=7, m_blush=8, m_lip=9, m_eye_w=10, m_iris=11, m_pupil=12, m_hair=13,
        hair_style="player_buzz_crew",
    )

    obj = make_mesh_object("char_boy_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 3.8)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    bake_collection_vertex_ao(col, samples=16, max_dist=0.55, min_ao=0.58, ground_contact_height=0.12, ground_contact_strength=0.16, apply_mods=False)

    dims = {
        "hip_z": 0.96, "waist_z": 1.10, "chest_z": 1.32, "neck_z": 1.53, "head_z": 1.695,
        "sh_x": sh_x, "sh_z": sh_z, "el_pos_l": el_l, "wr_pos_l": wr_l, "hand_tip_l": ht_l,
        "leg_x": leg_x, "knee_z": 0.52, "ankle_z": 0.11, "has_skirt": False,
    }
    arm_obj, capsules = _build_humanoid_armature_and_capsules("BoyRig", col, dims)
    rigid_map = {9: "Head", 10: "Head", 11: "Head", 12: "Head", 13: "Head"}
    # Keep entire skull & face above upper neck strictly rigid on Head so skull NEVER separates from hair cards!
    def boy_head_rule(co: Vector, _mi: int) -> dict[str, float] | None:
        if co.z > 1.595:
            return {"Head": 1.0}
        return None
    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, rigid_material_map=rigid_map, custom_vertex_rule=boy_head_rule)
    _build_boy_crew_hair_cards(col, mats["hair_card_crew"], arm_obj, capsules, head_z=1.695, s=1.02)
    _bake_humanoid_animations(arm_obj, is_watchman=False, char_role="boy")
    return col


# ---------------------------------------------------------------------------
# 2. Flemish Villager (`char_villager_3d.glb` — Height 1.66m)
# ---------------------------------------------------------------------------

def build_char_villager(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_char_villager_3d")
    # 0 dress, 1 bodice, 2 linen, 3 leather_boot, 4 leather_brown,
    # 5 skin, 6 blush, 7 lip, 8 eye_w, 9 iris, 10 pupil, 11 hair
    mat_list = [
        mats["villager_dress"], mats["villager_bodice"], mats["linen_cream"],
        mats["leather_boot"], mats["leather_brown"],
        mats["skin"], mats["skin_shadow"], mats["skin_lip"],
        mats["eye_white"], mats["eye_iris"], mats["eye_pupil"], mats["hair_dark"],
    ]

    bm = bmesh.new()
    # Sculpted Flemish laced bodice + graceful shoulder slope
    bodice_rings = [
        _ellipse_ring(0.0, 0.004, 0.94, 0.132, 0.104, 16),                        # Cinched waist
        _ellipse_ring(0.0, -0.004, 1.06, 0.128, 0.100, 16),                       # Narrow ribcage
        _ellipse_ring(0.0, -0.010, 1.19, 0.154, 0.122, 16, front_bulge=0.18),     # Bust / chest
        _ellipse_ring(0.0, -0.004, 1.30, 0.158, 0.104, 16, front_bulge=0.06),     # Upper bodice & shoulder yoke
        _ellipse_ring(0.0, 0.002, 1.36, 0.112, 0.084, 16),                        # Collar slope
    ]
    _add_shaped_loft(bm, bodice_rings, mat_idx=1, cap_start=True, cap_end=True)

    # Cream linen chemise neckline peeking cleanly above the bodice
    chemise_rings = [
        _ellipse_ring(0.0, 0.000, 1.31, 0.118, 0.092, 16),
        _ellipse_ring(0.0, 0.002, 1.385, 0.076, 0.072, 16),
    ]
    _add_shaped_loft(bm, chemise_rings, mat_idx=2, cap_start=False, cap_end=True)
    # Front bodice lacing ties
    for lz in (1.06, 1.12, 1.18, 1.24):
        bm_add_box(bm, (0.052, 0.014, 0.012), center=(0.0, -0.118, lz), mat_idx=2)

    # Flowing pleated full-length Flemish wool skirt (waist z=0.96 -> ankle hem z=0.14!)
    skirt_rings = [
        _ellipse_ring(0.0, 0.004, 0.96, 0.138, 0.108, 20),
        _ellipse_ring(0.0, 0.006, 0.80, 0.195, 0.165, 20, pleats=8, pleat_amp=0.03),
        _ellipse_ring(0.0, 0.008, 0.56, 0.258, 0.228, 20, pleats=8, pleat_amp=0.05),
        _ellipse_ring(0.0, 0.010, 0.34, 0.305, 0.275, 20, pleats=8, pleat_amp=0.06),
        _ellipse_ring(0.0, 0.012, 0.15, 0.330, 0.298, 20, pleats=8, pleat_amp=0.065),
    ]
    _add_shaped_loft(bm, skirt_rings, mat_idx=0, cap_start=True, cap_end=True)

    # Crisp Cream Linen Front Apron hugging the front skirt + waist sash & bow at back!
    apron_rings = []
    for z, rx, ry in ((0.96, 0.148, 0.118), (0.78, 0.208, 0.178), (0.54, 0.268, 0.240), (0.30, 0.308, 0.280)):
        ring = []
        for i in range(10):
            frac = i / 9.0
            ang = math.radians(-145.0 + frac * 110.0)  # Front -90 deg arc!
            pleat = 1.0 + 0.035 * math.sin(frac * math.tau * 2.0)
            ring.append((math.cos(ang) * rx * pleat, 0.004 + math.sin(ang) * ry * pleat, z))
        apron_rings.append(ring)
    # Welded continuous apron rows (no Subsurf notch seams!)
    v_ap_rows = [[bm.verts.new(p) for p in r] for r in apron_rings]
    for ri in range(len(apron_rings) - 1):
        for s in range(len(v_ap_rows[0]) - 1):
            f = bm.faces.new((v_ap_rows[ri][s], v_ap_rows[ri][s + 1], v_ap_rows[ri + 1][s + 1], v_ap_rows[ri + 1][s]))
            f.material_index = 2
            f.smooth = True
    # Tied linen apron waist sash & cute rear bow
    _add_shaped_loft(bm, [_ellipse_ring(0.0, 0.004, 0.94, 0.146, 0.116, 16), _ellipse_ring(0.0, 0.004, 0.985, 0.144, 0.114, 16)], mat_idx=2, cap_start=False, cap_end=False)
    for sx in (-1.0, 1.0):
        bm_add_loft_tube(
            bm,
            [
                ((0.0, 0.118, 0.96), 0.020, 0.014),
                ((sx * 0.065, 0.145, 0.93), 0.024, 0.012),
                ((sx * 0.052, 0.156, 0.78), 0.016, 0.008),
            ],
            segments=6,
            mat_idx=2,
        )

    # Smooth A-pose sleeves (graceful puff easing smoothly into slender forearms -> ZERO detached red balls!)
    sh_x, sh_z = 0.148, 1.295
    el_l = Vector((0.315, 0.018, 1.115))
    wr_l = Vector((0.445, -0.022, 0.945))
    ht_l = Vector((0.502, -0.042, 0.870))
    for sx in (1.0, -1.0):
        _add_apose_arm_and_hand(
            bm, sx,
            Vector((sx * sh_x, 0.004, sh_z)),
            Vector((sx * el_l.x, el_l.y, el_l.z)),
            Vector((sx * wr_l.x, wr_l.y, wr_l.z)),
            Vector((sx * ht_l.x, ht_l.y, ht_l.z)),
            r_deltoid=0.056, r_elbow=0.042, r_wrist=0.032,
            m_sleeve=0, m_cuff=2, m_skin=5, puffed_upper=True,
        )

    # Sturdy leather shoes peeking naturally beneath the skirt hem
    leg_x = 0.088
    for sx in (1.0, -1.0):
        bm_add_loft_tube(
            bm,
            [
                ((sx * leg_x, 0.005, 0.24), 0.042, 0.044),
                ((sx * leg_x, 0.004, 0.09), 0.036, 0.038),
                ((sx * leg_x, -0.025, 0.044), 0.042, 0.042),
                ((sx * leg_x, -0.125, 0.030), 0.034, 0.024),
                ((sx * leg_x, -0.155, 0.022), 0.018, 0.014),
            ],
            segments=10,
            mat_idx=3,
        )

    # Sculpted Head + Flemish white linen coif cap
    _add_sculpted_head_and_face(
        bm, neck_z=1.39, head_z=1.535, scale=0.98,
        m_skin=5, m_blush=6, m_lip=7, m_eye_w=8, m_iris=9, m_pupil=10, m_hair=11,
        hair_style="villager_coif", coif_mat=2,
    )

    obj = make_mesh_object("char_villager_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 1.8)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    bake_collection_vertex_ao(col, samples=16, max_dist=0.55, min_ao=0.56, ground_contact_height=0.14, ground_contact_strength=0.16, apply_mods=False)

    dims = {
        "hip_z": 0.88, "waist_z": 0.99, "chest_z": 1.19, "neck_z": 1.38, "head_z": 1.535,
        "sh_x": sh_x, "sh_z": sh_z, "el_pos_l": el_l, "wr_pos_l": wr_l, "hand_tip_l": ht_l,
        "leg_x": leg_x, "knee_z": 0.46, "ankle_z": 0.10, "has_skirt": True,
    }
    arm_obj, capsules = _build_humanoid_armature_and_capsules("VillagerRig", col, dims)
    rigid_map = {7: "Head", 8: "Head", 9: "Head", 10: "Head", 11: "Head"}
    # Keep coif cap (linen above z=1.42) strictly rigid on Head!
    def villager_rule(co: Vector, mi: int) -> dict[str, float] | None:
        if mi == 2 and co.z > 1.40:
            return {"Head": 1.0}
        return None
    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, rigid_material_map=rigid_map, custom_vertex_rule=villager_rule)
    _build_villager_hair_cards(col, mats["hair_card_brunette"], arm_obj, capsules, head_z=1.535, s=0.98)
    _bake_humanoid_animations(arm_obj, is_watchman=False, char_role="villager")
    return col


# ---------------------------------------------------------------------------
# 3. Bruges City Watchman (`char_watchman_3d.glb` — Height 1.78m + Halberd + Lantern!)
# ---------------------------------------------------------------------------

def build_char_watchman(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = get_or_create_collection("col_char_watchman_3d")
    # 0 crimson, 1 cuirass, 2 trousers, 3 boot, 4 leather, 5 brass, 6 steel, 7 helm_iron,
    # 8 timber, 9 lantern_glow, 10 skin, 11 blush, 12 lip, 13 eye_w, 14 iris, 15 pupil, 16 hair
    mat_list = [
        mats["watch_crimson"], mats["watch_cuirass"], mats["trouser_slate"], mats["leather_boot"],
        mats["leather_brown"], mats["brass"], mats["steel"], mats["helm_iron"],
        mats["timber"], mats["lantern_warm"],
        mats["skin"], mats["skin_shadow"], mats["skin_lip"],
        mats["eye_white"], mats["eye_iris"], mats["eye_pupil"], mats["hair_dark"],
    ]

    bm = bmesh.new()
    # Broad heroic crimson coat torso + sculpted riveted leather cuirass overlay!
    torso_rings = [
        _ellipse_ring(0.0, 0.008, 0.90, 0.162, 0.122, 16),
        _ellipse_ring(0.0, 0.004, 1.04, 0.150, 0.114, 16),
        _ellipse_ring(0.0, -0.006, 1.20, 0.184, 0.136, 16, front_bulge=0.10),
        _ellipse_ring(0.0, -0.008, 1.34, 0.214, 0.138, 16, front_bulge=0.10),
        _ellipse_ring(0.0, 0.000, 1.42, 0.212, 0.118, 16, back_flatten=0.06),
        _ellipse_ring(0.0, 0.004, 1.48, 0.132, 0.096, 16),
        _ellipse_ring(0.0, 0.004, 1.51, 0.078, 0.076, 16),
    ]
    _add_shaped_loft(bm, torso_rings, mat_idx=0, cap_start=True, cap_end=True)

    # Sculpted leather cuirass breastplate hugging chest cleanly
    cuirass_rings = [
        _ellipse_ring(0.0, 0.002, 1.03, 0.162, 0.125, 16),
        _ellipse_ring(0.0, -0.006, 1.19, 0.196, 0.148, 16, front_bulge=0.12),
        _ellipse_ring(0.0, -0.008, 1.33, 0.212, 0.146, 16, front_bulge=0.10),
        _ellipse_ring(0.0, 0.000, 1.40, 0.175, 0.124, 16),
    ]
    _add_shaped_loft(bm, cuirass_rings, mat_idx=1, cap_start=True, cap_end=True)
    # Brass cuirass rivets & center seam
    for rz in (1.12, 1.21, 1.30):
        for sx in (-1.0, 1.0):
            bm_add_sphere(bm, 0.011, center=(sx * 0.11, -0.142, rz), subdivisions=1, mat_idx=5)

    # Crimson tunic waist tassets / skirt panels (front-split for full leg stride!)
    for sx in (-1.0, 1.0):
        bm_add_box(bm, (0.14, 0.18, 0.28), center=(sx * 0.10, 0.02, 0.78), rot_euler=(0.06, -sx * 0.08, 0.0), mat_idx=0)
    bm_add_box(bm, (0.30, 0.05, 0.30), center=(0.0, 0.128, 0.78), rot_euler=(-0.10, 0.0, 0.0), mat_idx=0)

    # Heavy leather sword belt + brass buckle + leather pouch
    _add_shaped_loft(bm, [_ellipse_ring(0.0, 0.004, 0.99, 0.168, 0.130, 16), _ellipse_ring(0.0, 0.004, 1.055, 0.166, 0.128, 16)], mat_idx=4, cap_start=False, cap_end=False)
    bm_add_box(bm, (0.078, 0.036, 0.072), center=(0.0, -0.132, 1.022), mat_idx=5)

    # Broad A-pose Crimson Sleeves + leather cuffs + hands
    sh_x, sh_z = 0.195, 1.395
    el_l = Vector((0.375, 0.022, 1.195))
    wr_l = Vector((0.520, -0.024, 1.010))
    ht_l = Vector((0.582, -0.046, 0.930))
    for sx in (1.0, -1.0):
        _add_apose_arm_and_hand(
            bm, sx,
            Vector((sx * sh_x, 0.005, sh_z)),
            Vector((sx * el_l.x, el_l.y, el_l.z)),
            Vector((sx * wr_l.x, wr_l.y, wr_l.z)),
            Vector((sx * ht_l.x, ht_l.y, ht_l.z)),
            r_deltoid=0.072, r_elbow=0.056, r_wrist=0.044,
            m_sleeve=0, m_cuff=4, m_skin=10,
        )
        # Sleek curved leather shoulder strap/epaulette lying FLAT across shoulder top (not a ball!)
        bm_add_box(bm, (0.12, 0.095, 0.022), center=(sx * 0.165, 0.002, 1.445), rot_euler=(0.0, sx * 0.34, 0.0), mat_idx=1)

    # Sturdy armored boots & trousers
    leg_x = 0.102
    for sx in (1.0, -1.0):
        _add_sculpted_leg_and_boot(
            bm, sx * leg_x, hip_z=0.90, knee_z=0.50, ankle_z=0.12,
            r_thigh=0.084, r_knee=0.064, r_calf=0.060,
            m_trouser=2, m_boot=3, m_cuff=4,
        )

    # Sculpted Watchman Head + Stubble/Beard
    _add_sculpted_head_and_face(
        bm, neck_z=1.50, head_z=1.645, scale=1.04,
        m_skin=10, m_blush=11, m_lip=12, m_eye_w=13, m_iris=14, m_pupil=15, m_hair=16,
        hair_style="watchman_short",
    )

    # Crisp Iron Kettle-Hat Helmet sitting right over his brow (rigidly weighted to Head!)
    helm_rings = [
        _ellipse_ring(0.0, 0.004, 1.66, 0.185, 0.195, 18),  # Wide flared medieval kettle brim!
        _ellipse_ring(0.0, 0.004, 1.69, 0.132, 0.142, 18),
        _ellipse_ring(0.0, 0.004, 1.74, 0.118, 0.128, 18),
        _ellipse_ring(0.0, 0.004, 1.795, 0.082, 0.090, 18),
        _ellipse_ring(0.0, 0.004, 1.825, 0.032, 0.036, 18),
    ]
    _add_shaped_loft(bm, helm_rings, mat_idx=7, cap_start=False, cap_end=True)
    # Brass brow band around kettle helmet
    _add_shaped_loft(bm, [_ellipse_ring(0.0, 0.004, 1.685, 0.138, 0.148, 18), _ellipse_ring(0.0, 0.004, 1.705, 0.132, 0.142, 18)], mat_idx=5, cap_start=False, cap_end=False)

    # Build organic body mesh (with Subsurf!) SEPARATE from crisp un-Subsurfed Halberd & Patrol Lantern!
    obj = make_mesh_object("char_watchman_mesh", bm, col, mat=mat_list)
    uv_box_project(obj, 1.8)
    sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    # Crisp Hard-Surface Watchman Gear (TRUE Sculpted Medieval Flemish Halberd + Brass Patrol Lantern!)
    bm_gear = bmesh.new()
    hx, hy, hz = -ht_l.x + 0.01, ht_l.y - 0.01, ht_l.z + 0.02
    h_rot = (0.35, -0.42, 0.0)
    h_mat = Euler(h_rot, "XYZ").to_matrix()
    def _hp(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        v = h_mat @ Vector((lx, ly, lz))
        return (hx + v.x, hy + v.y, hz + v.z)

    # Octagonal ash/oak polearm shaft + steel socket collar + riveted side langets + pointed iron butt cap
    bm_add_cylinder(bm_gear, 0.023, 0.021, 2.08, segments=8, center=_hp(0.0, 0.0, 0.30), rot_euler=h_rot, mat_idx=8)
    bm_add_cylinder(bm_gear, 0.032, 0.028, 0.18, segments=8, center=_hp(0.0, 0.0, 1.18), rot_euler=h_rot, mat_idx=6)
    bm_add_cylinder(bm_gear, 0.028, 0.008, 0.14, segments=8, center=_hp(0.0, 0.0, -0.76), rot_euler=h_rot, mat_idx=7)
    # Twin forged steel side langets reinforcing shaft below the head + brass rivets
    for s_side in (-1.0, 1.0):
        bm_add_box(bm_gear, (0.008, 0.022, 0.34), center=_hp(s_side * 0.022, 0.0, 0.96), rot_euler=h_rot, mat_idx=6)
        for rz_riv in (0.86, 0.96, 1.06):
            bm_add_sphere(bm_gear, 0.007, center=_hp(s_side * 0.026, 0.0, rz_riv), subdivisions=1, mat_idx=5)

    # TRUE SCULPTED CRESCENT HALBERD AXE BLADE (graceful concave cutouts + sweeping curved convex edge + upper/lower horns!)
    blade_thick = 0.012
    axe_inner = [
        (-0.024, 1.24),   # Top socket shoulder
        (-0.078, 1.25),   # Upper concave cutout curve
        (-0.128, 1.31),   # Upper horn inner notch
        (-0.172, 1.38),   # Sweeping upper crescent horn tip!
        (-0.265, 1.30),   # Upper convex belly
        (-0.292, 1.18),   # Widest curved cutting belly!
        (-0.262, 1.06),   # Lower convex belly
        (-0.180, 0.97),   # Sweeping lower crescent horn tip!
        (-0.125, 1.04),   # Lower horn inner notch
        (-0.074, 1.09),   # Lower concave cutout curve
        (-0.024, 1.10),   # Bottom socket shoulder
    ]
    # Build beveled 3D forged blade: thick spine near socket tapering to sharp beveled edge along the outer arc!
    axe_center = (-0.115, 1.175)
    v_cl = bm_gear.verts.new(_hp(blade_thick, axe_center[0], axe_center[1]))
    v_cr = bm_gear.verts.new(_hp(-blade_thick, axe_center[0], axe_center[1]))
    rim_verts = []
    for by, bz in axe_inner:
        # Sharp 1.5mm honed cutting edge around outer blade, fuller near socket
        edge_t = 0.002 if by < -0.13 else 0.009
        vl = bm_gear.verts.new(_hp(edge_t, by, bz))
        vr = bm_gear.verts.new(_hp(-edge_t, by, bz))
        rim_verts.append((vl, vr))
    n_ax = len(rim_verts)
    for i in range(n_ax):
        j = (i + 1) % n_ax
        vl0, vr0 = rim_verts[i]
        vl1, vr1 = rim_verts[j]
        # Left bevel facet, right bevel facet, and razor outer edge strip
        for poly in ((v_cl, vl0, vl1), (v_cr, vr1, vr0), (vl0, vr0, vr1, vl1)):
            f = bm_gear.faces.new(poly)
            f.material_index = 6
            f.smooth = False

    # WICKED CURVED REAR BEAK / FLUKE HOOK (sweeping backward +Y and hooking downward to an armor-piercing point!)
    beak_pts = [
        (0.022, 1.21, 0.011, 0.032),
        (0.090, 1.22, 0.009, 0.024),
        (0.165, 1.19, 0.006, 0.015),
        (0.228, 1.12, 0.002, 0.003),
    ]
    b_rings = []
    for by, bz, bx, bh in beak_pts:
        b_rings.append([
            _hp(0.0, by, bz + bh),
            _hp(bx, by, bz),
            _hp(0.0, by, bz - bh),
            _hp(-bx, by, bz),
        ])
    _add_shaped_loft(bm_gear, b_rings, mat_idx=6, cap_start=True, cap_end=True)

    # LONG 4-FACETED DIAMOND THRUSTING SPEARHEAD (central medieval armor-piercing spike!)
    spear_pts = [
        (0.0, 1.27, 0.024, 0.030),
        (0.0, 1.36, 0.022, 0.034),
        (0.0, 1.54, 0.014, 0.020),
        (0.0, 1.72, 0.003, 0.003),
    ]
    sp_rings = []
    for sy, sz, sx_w, sy_w in spear_pts:
        sp_rings.append([
            _hp(0.0, sy - sy_w, sz),
            _hp(sx_w, sy, sz),
            _hp(0.0, sy + sy_w, sz),
            _hp(-sx_w, sy, sz),
        ])
    _add_shaped_loft(bm_gear, sp_rings, mat_idx=6, cap_start=True, cap_end=True)

    # Warm Glowing Brass Patrol Lantern hanging naturally downward from Left Hand (+X -> HandL!)
    lx, ly, lz = ht_l.x - 0.01, ht_l.y - 0.01, ht_l.z - 0.02
    l_rot = (-0.82, 0.48, 0.0)
    l_mat = Euler(l_rot, "XYZ").to_matrix()
    def _lp(px: float, py: float, pz: float) -> tuple[float, float, float]:
        v = l_mat @ Vector((px, py, pz))
        return (lx + v.x, ly + v.y, lz + v.z)
    bm_add_cylinder(bm_gear, 0.010, 0.010, 0.12, segments=8, center=_lp(0.0, 0.0, -0.05), rot_euler=l_rot, mat_idx=7)
    bm_add_cylinder(bm_gear, 0.098, 0.042, 0.075, segments=8, center=_lp(0.0, 0.0, -0.13), rot_euler=l_rot, mat_idx=7)
    bm_add_cylinder(bm_gear, 0.072, 0.076, 0.17, segments=8, center=_lp(0.0, 0.0, -0.24), rot_euler=l_rot, mat_idx=9)
    # 4 vertical dark iron lantern cage ribs
    for ra in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5):
        bm_add_box(bm_gear, (0.016, 0.016, 0.18), center=_lp(math.cos(ra) * 0.078, math.sin(ra) * 0.078, -0.24), rot_euler=l_rot, mat_idx=7)
    bm_add_cylinder(bm_gear, 0.090, 0.082, 0.04, segments=8, center=_lp(0.0, 0.0, -0.34), rot_euler=l_rot, mat_idx=7)

    gear_obj = make_mesh_object("char_watchman_gear", bm_gear, col, mat=mat_list)
    uv_box_project(gear_obj, 1.0)
    tri_g = gear_obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri_g.quad_method = "BEAUTY"
    bake_all_modifiers(gear_obj)

    bake_collection_vertex_ao(col, samples=16, max_dist=0.55, min_ao=0.56, ground_contact_height=0.14, ground_contact_strength=0.16, apply_mods=False)

    dims = {
        "hip_z": 0.92, "waist_z": 1.06, "chest_z": 1.28, "neck_z": 1.49, "head_z": 1.645,
        "sh_x": sh_x, "sh_z": sh_z, "el_pos_l": el_l, "wr_pos_l": wr_l, "hand_tip_l": ht_l,
        "leg_x": leg_x, "knee_z": 0.50, "ankle_z": 0.12, "has_skirt": False,
    }
    arm_obj, capsules = _build_humanoid_armature_and_capsules("WatchmanRig", col, dims)
    rigid_map = {12: "Head", 13: "Head", 14: "Head", 15: "Head", 16: "Head"}
    def watchman_rule(co: Vector, mi: int) -> dict[str, float] | None:
        if mi in (5, 7) and co.z > 1.58:
            return {"Head": 1.0}
        return None
    assign_smooth_bone_weights(obj, arm_obj, capsules, max_influences=4, rigid_material_map=rigid_map, custom_vertex_rule=watchman_rule)
    # Weight crisp gear strictly: Halberd (x < 0) -> HandR, Patrol Lantern (x > 0) -> HandL!
    def gear_rule(co: Vector, mi: int) -> dict[str, float] | None:
        return {"HandL": 1.0} if co.x > 0.0 else {"HandR": 1.0}
    assign_smooth_bone_weights(gear_obj, arm_obj, capsules, max_influences=1, custom_vertex_rule=gear_rule)
    _build_watchman_hair_cards(col, mats["hair_card_beard"], arm_obj, capsules, head_z=1.645, s=1.04)
    _bake_humanoid_animations(arm_obj, is_watchman=True, char_role="watchman")
    return col


def _render_head_portrait_qa(col: bpy.types.Collection, render_dir: str, name: str, head_z: float) -> None:
    """Render tight studio portrait close-ups (front & 3/4) focused on head & fibrous alpha hair cards!"""
    studio = get_or_create_collection("_TempPortraitStudio")
    world = bpy.data.worlds.get("StudioWorld") or bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = (0.48, 0.54, 0.62, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    bpy.context.scene.world = world

    for lname, energy, lcol, rot_deg in (
        ("PKey", 3.4, (1.0, 0.92, 0.78), (44, 14, -36)),
        ("PFill", 1.4, (0.78, 0.86, 1.0), (55, -20, 135)),
        ("PRim", 1.8, (1.0, 0.90, 0.74), (32, 0, 165)),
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
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    cam_data = bpy.data.cameras.new("PortraitCam")
    cam_data.lens = 58.0
    cam_obj = bpy.data.objects.new("PortraitCam", cam_data)
    link_to_collection(cam_obj, studio)
    scene.camera = cam_obj

    target = Vector((0.0, 0.0, head_z + 0.015))
    for tag, offset in (
        ("head_front", Vector((0.0, -0.78, 0.03))),
        ("head_34", Vector((0.52, -0.60, 0.14))),
        ("head_back", Vector((-0.26, 0.74, 0.14))),
    ):
        cam_obj.location = target + offset
        cam_obj.rotation_euler = (target - cam_obj.location).normalized().to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(render_dir, f"{name}_{tag}.png")
        bpy.ops.render.render(write_still=True)

    for o in list(studio.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(studio)


def _render_posed_qa(col: bpy.types.Collection, render_dir: str, name: str) -> None:
    """Render isolated Idle (front, 3/4, back), tight Head Portraits, and mid-Walk stride QA shots."""
    arm_obj = next((o for o in col.objects if o.type == "ARMATURE"), None)
    head_z = 1.695 if "boy" in name else (1.535 if "villager" in name else 1.645)
    if arm_obj and arm_obj.animation_data:
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = True
        idle_act = bpy.data.actions.get("Idle")
        if idle_act:
            arm_obj.animation_data.action = idle_act
            bpy.context.scene.frame_set(12)
            bpy.context.view_layer.update()
        setup_temp_studio_and_render(col, render_dir, f"{name}_idle", views=["front", "iso_34", "back_top"])
        _render_head_portrait_qa(col, render_dir, name, head_z)

        walk_act = bpy.data.actions.get("Walk")
        if walk_act:
            arm_obj.animation_data.action = walk_act
            bpy.context.scene.frame_set(7)
            bpy.context.view_layer.update()
        setup_temp_studio_and_render(col, render_dir, f"{name}_walk", views=["iso_34"])

        arm_obj.animation_data.action = None
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = False
        bpy.context.scene.frame_set(0)
        for pb in arm_obj.pose.bones:
            pb.location = Vector((0.0, 0.0, 0.0))
            pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        bpy.context.view_layer.update()


BUILDERS = {
    "char_boy_3d": build_char_boy,
    "char_villager_3d": build_char_villager,
    "char_watchman_3d": build_char_watchman,
}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="assets/models/village_poc")
    parser.add_argument("--render-dir", default=".tmp/renders/chars_v4")
    parser.add_argument("--tex-dir", default=".tmp/textures")
    parser.add_argument("--only", default="")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
    out_dir = os.path.join(repo_root, args.out_dir)
    render_dir = os.path.join(repo_root, args.render_dir)
    tex_dir = os.path.join(repo_root, args.tex_dir)
    godot_tex_dir = os.path.join(out_dir, "textures")

    clear_scene()
    tex_paths = generate_all_textures(tex_dir, godot_ground_dir=godot_tex_dir, size=1024, force=False)
    only_set = {s.strip() for s in args.only.split(",") if s.strip()}

    for name, fn in BUILDERS.items():
        if only_set and name not in only_set:
            continue
        clear_scene()
        mats = _create_char_materials(tex_paths)
        col = fn(mats)
        _render_posed_qa(col, render_dir, name)
        metrics = export_rigged_collection_glb(col, os.path.join(out_dir, f"{name}.glb"))
        print(f"[EXPORTED_RIGGED] {metrics}")


if __name__ == "__main__":
    main()
