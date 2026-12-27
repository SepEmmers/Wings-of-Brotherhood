"""Real-construction modular "Lego" architectural kit for Wings of the Brotherhood (Blender 4.5).

Every building is assembled from physical structural components locked to our 1.84m protagonist
scale (char_boy_3d.glb, capsule r=0.34m, h=1.68m) so buildings are genuinely interior-ready:
  - Real 0.32m wall thickness with analytical punched openings (zero boolean artifacts, deep reveals)
  - Non-overlapping mitered wall corners & intentional beam offsets (zero Z-fighting)
  - Foundation plinth skirts extending below Z=0 so sloped Flanders hills never float corners
  - Recessed doors & mullioned leaded windows with angled shutters & stone sills
  - Stepped Flemish gables (trapgevels), exposed oak rafters, dormer hoists, porches, chimneys
  - Hollow interior-ready `-colonly` collision proxies or clean exterior proxies
  - Temporary 1.84m player scale dummy for studio QA renders (removed before GLB export)

Coordinate Convention (Blender Z-up):
  - Building FRONT facade faces -Y (exports to Godot +Z via glTF export_yup=True).
  - Building REAR faces +Y (Godot -Z), LEFT faces -X (Godot -X), RIGHT faces +X (Godot +X).
  - Ground level is Z = 0.0; foundation plinth embeds down to Z = -embed_depth.
"""

from __future__ import annotations

import math
import os
import sys
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from pbr_textures import make_pbr_material
from blender_kit_utils import (
    bake_all_modifiers,
    bm_add_box,
    bm_add_cylinder,
    bm_add_leaf_card,
    bm_add_sphere,
    make_mesh_object,
    paint_foliage_vertex_gradient,
    set_radial_normals,
)

# ---------------------------------------------------------------------------
# Strict 1.84m Protagonist Scale Constants (Interior-Ready!)
# ---------------------------------------------------------------------------
PLAYER_HEIGHT = 1.84
PLAYER_RADIUS = 0.34
WALL_THICK = 0.32
STORY_H_GROUND = 3.00
STORY_H_UPPER = 2.75
STORY_H_BARN = 3.60
PLINTH_ABOVE = 0.48
PLINTH_EMBED_FLAT = 1.15
PLINTH_EMBED_HILL = 2.30

DOOR_SINGLE = (1.24, 2.28)
DOOR_DOUBLE = (1.65, 2.40)
DOOR_BARN = (2.50, 2.80)
DOOR_CHURCH = (2.10, 3.20)
WIN_SILL_Z = 0.95
WIN_SIZE = (0.96, 1.16)

# Fixed material slot mapping shared across hero landmarks & recipe houses
MAT_ORDER = [
    "plaster",        # 0
    "timber",         # 1
    "timber_dark",    # 2
    "wood_planks",    # 3
    "brick",          # 4
    "stone",          # 5
    "limestone",      # 6
    "slate",          # 7
    "terra",          # 8
    "thatch",         # 9
    "iron",           # 10
    "window_warm",    # 11
    "stained_glass",  # 12
    "shutter",        # 13
    "brass",          # 14
    "rope",           # 15
    "flower_red",     # 16
    "flower_gold",    # 17
]
MAT_IDX: dict[str, int] = {k: i for i, k in enumerate(MAT_ORDER)}


def create_arch_materials(tex_paths: dict[str, tuple[str, str, str]]) -> dict[str, bpy.types.Material]:
    """Create the cohesive Medieval Flanders architectural PBR material palette."""
    return {
        "plaster": make_pbr_material("Mat_Flemish_Plaster", tex_paths["plaster_warm"], normal_strength=0.80),
        "timber": make_pbr_material("Mat_Oak_Timber", tex_paths["oak_timber"], normal_strength=1.05),
        "timber_dark": make_pbr_material("Mat_Oak_TimberDark", tex_paths["timber_dark"], normal_strength=1.15),
        "wood_planks": make_pbr_material("Mat_Wood_Planks", tex_paths["wood_planks"], normal_strength=1.15),
        "brick": make_pbr_material("Mat_Flemish_Brick", tex_paths["brick_flemish"], normal_strength=1.18),
        "stone": make_pbr_material("Mat_Stone_Masonry", tex_paths["stone_masonry"], normal_strength=1.22),
        "limestone": make_pbr_material("Mat_Limestone_Dressed", tex_paths["limestone_dressed"], normal_strength=1.12),
        "slate": make_pbr_material("Mat_Slate_Roof", tex_paths["slate_roof"], normal_strength=1.08),
        "terra": make_pbr_material("Mat_Terracotta_Roof", tex_paths["terracotta_roof"], normal_strength=1.12),
        "thatch": make_pbr_material("Mat_Thatch_Roof", tex_paths["thatch_roof"], roughness=0.92, normal_strength=1.30),
        "iron": make_pbr_material("Mat_Wrought_Iron", tex_paths["iron_dark"], metallic=0.82, roughness=0.40, normal_strength=0.90),
        "window_warm": make_pbr_material(
            "Mat_Window_LeadedWarm",
            tex_paths["window_leaded"],
            roughness=0.22,
            normal_strength=0.95,
            emission_color=(0.82, 0.34, 0.05, 1.0),
            emission_strength=0.50,
        ),
        "stained_glass": make_pbr_material(
            "Mat_Window_StainedGlass",
            tex_paths["stained_glass_church"],
            roughness=0.18,
            normal_strength=0.95,
            emission_color=(0.76, 0.46, 0.16, 1.0),
            emission_strength=0.45,
        ),
        "shutter": make_pbr_material("Mat_Shutter_Green", tex_paths["shutter_green"], roughness=0.76, normal_strength=0.95),
        "brass": make_pbr_material("Mat_Sign_Brass", None, base_color=(0.78, 0.58, 0.22, 1.0), metallic=0.76, roughness=0.32),
        "rope": make_pbr_material("Mat_Hemp_Rope", None, base_color=(0.56, 0.46, 0.30, 1.0), roughness=0.88),
        "flower_red": make_pbr_material("Mat_Flower_Red", None, base_color=(0.70, 0.16, 0.15, 1.0), roughness=0.74),
        "flower_gold": make_pbr_material("Mat_Flower_Gold", None, base_color=(0.86, 0.66, 0.18, 1.0), roughness=0.74),
        "ivy": make_pbr_material(
            "Mat_Foliage_IvyWall",
            tex_paths["leaf_cluster_ivy"],
            roughness=0.74,
            normal_strength=0.65,
            alpha_clip=True,
            alpha_threshold=0.44,
            double_sided=True,
            use_vertex_ao=True,
        ),
    }


def get_mat_list(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Material]:
    return [mats[k] for k in MAT_ORDER]


# ---------------------------------------------------------------------------
# Low-level oriented geometry primitives
# ---------------------------------------------------------------------------

def _oriented_box_bm(
    bm: bmesh.types.BMesh,
    center: Vector,
    dir_x: Vector,
    dir_y: Vector,
    dir_z: Vector,
    sx: float,
    sy: float,
    sz: float,
    mat_idx: int,
) -> list[bmesh.types.BMFace]:
    """Create a box aligned to an orthonormal frame (dir_x, dir_y, dir_z), always right-handed."""
    dy = dir_y
    if dir_x.cross(dy).dot(dir_z) < 0.0:
        dy = -dy
    rot = Matrix((
        (dir_x.x, dy.x, dir_z.x, 0.0),
        (dir_x.y, dy.y, dir_z.y, 0.0),
        (dir_x.z, dy.z, dir_z.z, 0.0),
        (0.0, 0.0, 0.0, 1.0),
    ))
    scale = Matrix.Diagonal((sx, sy, sz, 1.0))
    loc = Matrix.Translation(center)
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=loc @ rot @ scale)
    faces = list({f for v in res["verts"] for f in v.link_faces})
    for f in faces:
        f.normal_update()
        f.material_index = mat_idx
    return faces


def part_beam(
    bm: bmesh.types.BMesh,
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    w: float,
    h: float,
    mat_idx: int,
) -> list[bmesh.types.BMFace]:
    """Oriented rectangular oak timber beam spanning strictly from 3D point p0 to p1."""
    v0 = Vector(p0)
    v1 = Vector(p1)
    delta = v1 - v0
    length = delta.length
    if length < 1e-4:
        return []
    axis = delta / length
    up_ref = Vector((0.0, 0.0, 1.0)) if abs(axis.z) < 0.94 else Vector((0.0, 1.0, 0.0))
    side = axis.cross(up_ref).normalized()
    perp = side.cross(axis).normalized()
    mid = (v0 + v1) * 0.5
    return _oriented_box_bm(bm, mid, side, perp, axis, w, h, length, mat_idx)


def part_foundation_plinth(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z_top: float,
    embed_depth: float = PLINTH_EMBED_FLAT,
    mat_stone: int = MAT_IDX["stone"],
    mat_floor: int = MAT_IDX["wood_planks"],
    mat_trim: int = MAT_IDX["limestone"],
    cx: float = 0.0,
    cy: float = 0.0,
) -> None:
    """Solid masonry foundation plinth extending from -embed_depth up to z_top with water-table drip course."""
    pad = 0.14
    pw = w + pad * 2.0
    pd = d + pad * 2.0
    total_h = z_top + embed_depth - 0.08
    zc = -embed_depth + total_h * 0.5
    bm_add_box(bm, (pw, pd, total_h), center=(cx, cy, zc), mat_idx=mat_stone)
    # Chamfered/proud limestone water-table cap sealing top of plinth (dropped 25mm below z_top so zero coplanar hit with brick wall bottom!)
    bm_add_box(bm, (pw + 0.06, pd + 0.06, 0.10), center=(cx, cy, z_top - 0.068), mat_idx=mat_trim)
    # Interior oak floorboard deck sitting flush at z_top (inside outer walls, zero overlap)
    bm_add_box(bm, (max(0.4, w - 0.20), max(0.4, d - 0.20), 0.08), center=(cx, cy, z_top - 0.03), mat_idx=mat_floor)


def part_wall_panel(
    bm: bmesh.types.BMesh,
    p0_xy: tuple[float, float],
    p1_xy: tuple[float, float],
    z0: float,
    z1: float,
    thick: float = WALL_THICK,
    mat_ext: int = MAT_IDX["brick"],
    mat_int: int = MAT_IDX["plaster"],
    openings: list[dict] | None = None,
) -> None:
    """Build a real-thickness wall from p0_xy -> p1_xy with analytical punched openings.

    Each opening dict uses local coordinate `u` measured from wall center (0.0 = middle):
      {"u": float, "w": float, "z_bot": float, "z_top": float, "shape": "rect"|"arch"}
    Note: `p0_xy -> p1_xy` runs counter-clockwise around the building exterior so outward normal
    is `tangent.cross(UP)` (right-hand side of travel direction).
    """
    a = Vector((p0_xy[0], p0_xy[1], 0.0))
    b = Vector((p1_xy[0], p1_xy[1], 0.0))
    delta = b - a
    length = delta.length
    if length < 0.02 or z1 <= z0 + 0.02:
        return
    tx = delta / length
    up = Vector((0.0, 0.0, 1.0))
    # Outward normal points to the RIGHT of (p0 -> p1) when viewed from above
    out_n = tx.cross(up).normalized()
    mid_xy = (a + b) * 0.5
    half_l = length * 0.5

    def _add_slab(u0: float, u1: float, za: float, zb: float) -> None:
        su = u1 - u0
        sz = zb - za
        if su < 0.015 or sz < 0.015:
            return
        uc = (u0 + u1) * 0.5
        zc = (za + zb) * 0.5
        center = Vector((mid_xy.x, mid_xy.y, zc)) + tx * uc
        faces = _oriented_box_bm(bm, center, tx, out_n, up, su, thick, sz, mat_ext)
        # Paint inward-facing face with interior material (ready for future interiors!)
        for f in faces:
            if f.normal.dot(out_n) < -0.65:
                f.material_index = mat_int

    if not openings:
        _add_slab(-half_l, half_l, z0, z1)
        return

    # Sort openings left-to-right along tangent and clamp safely inside wall span
    ops = []
    for op in openings:
        ou = float(op["u"])
        ow = float(op["w"])
        oz0 = max(z0, float(op["z_bot"]))
        oz1 = min(z1, float(op["z_top"]))
        ua = max(-half_l + 0.04, ou - ow * 0.5)
        ub = min(half_l - 0.04, ou + ow * 0.5)
        if ub - ua > 0.05 and oz1 - oz0 > 0.05:
            ops.append((ua, ub, oz0, oz1))
    ops.sort(key=lambda item: item[0])

    cursor = -half_l
    for ua, ub, oz0, oz1 in ops:
        if ua > cursor:
            _add_slab(cursor, ua, z0, z1)
        # Under-opening spandrel (if window starts above z0)
        if oz0 > z0 + 0.02:
            _add_slab(ua, ub, z0, oz0)
        # Over-opening header / lintel wall
        if z1 > oz1 + 0.02:
            _add_slab(ua, ub, oz1, z1)
        cursor = ub
    if half_l > cursor:
        _add_slab(cursor, half_l, z0, z1)


def part_story_shell(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z0: float,
    h: float,
    wall_thick: float = WALL_THICK,
    mat_ext: int = MAT_IDX["brick"],
    mat_int: int = MAT_IDX["plaster"],
    openings: dict[str, list[dict]] | None = None,
    cx: float = 0.0,
    cy: float = 0.0,
    with_floor_slab: bool = False,
    floor_mat: int = MAT_IDX["wood_planks"],
) -> None:
    """Assemble all 4 real-thickness perimeter walls with non-overlapping corner joints.

    openings keys: "front" (-Y), "back" (+Y), "left" (-X), "right" (+X).
    For every face, `u` runs along the face from LEFT to RIGHT when standing OUTSIDE looking at it.
      - front (-Y): u goes -X -> +X
      - right (+X): u goes -Y -> +Y
      - back  (+Y): u goes +X -> -X
      - left  (-X): u goes +Y -> -Y
    """
    ops = openings or {}
    z1 = z0 + h
    hw, hd = w * 0.5, d * 0.5
    ht = wall_thick * 0.5

    # Front (-Y) and Back (+Y) span full width w (outward normal -Y and +Y respectively)
    part_wall_panel(bm, (cx - hw, cy - hd + ht), (cx + hw, cy - hd + ht), z0, z1, wall_thick, mat_ext, mat_int, ops.get("front"))
    part_wall_panel(bm, (cx + hw, cy + hd - ht), (cx - hw, cy + hd - ht), z0, z1, wall_thick, mat_ext, mat_int, ops.get("back"))

    # Left (-X) and Right (+X) tuck strictly inside front & back walls (ZERO corner overlap!)
    y_min = cy - hd + wall_thick + 0.002
    y_max = cy + hd - wall_thick - 0.002
    part_wall_panel(bm, (cx + hw - ht, y_min), (cx + hw - ht, y_max), z0, z1, wall_thick, mat_ext, mat_int, ops.get("right"))
    part_wall_panel(bm, (cx - hw + ht, y_max), (cx - hw + ht, y_min), z0, z1, wall_thick, mat_ext, mat_int, ops.get("left"))

    if with_floor_slab:
        bm_add_box(bm, (w - wall_thick * 1.4, d - wall_thick * 1.4, 0.14), center=(cx, cy, z0 + 0.07), mat_idx=floor_mat)


def part_timber_frame_story(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z0: float,
    z1: float,
    bays_x: int = 3,
    bays_y: int = 2,
    beam: float = 0.16,
    mat_timber: int = MAT_IDX["timber_dark"],
    with_braces: bool = True,
    with_mid_rail: bool = False,
    cx: float = 0.0,
    cy: float = 0.0,
) -> None:
    """Exposed oak half-timber frame proud of wall faces by +0.028m (zero Z-fighting)."""
    hw, hd = w * 0.5, d * 0.5
    off = 0.030
    z_sill = z0 + beam * 0.52 + 0.025
    z_top = z1 - beam * 0.52 - 0.025

    # Horizontal sill (breastsummer) & top wall plates
    for zp, bh in ((z_sill, beam * 1.10), (z_top, beam * 0.96)):
        part_beam(bm, (cx - hw - off, cy - hd - off, zp), (cx + hw + off, cy - hd - off, zp), beam * 0.85, bh, mat_timber)
        part_beam(bm, (cx - hw - off, cy + hd + off, zp), (cx + hw + off, cy + hd + off, zp), beam * 0.85, bh, mat_timber)
        part_beam(bm, (cx - hw - off, cy - hd, zp), (cx - hw - off, cy + hd, zp), beam * 0.85, bh, mat_timber)
        part_beam(bm, (cx + hw + off, cy - hd, zp), (cx + hw + off, cy + hd, zp), beam * 0.85, bh, mat_timber)

    if with_mid_rail:
        zm = z0 + (z1 - z0) * 0.36
        for yf in (cy - hd - off, cy + hd + off):
            part_beam(bm, (cx - hw, yf, zm), (cx + hw, yf, zm), beam * 0.62, beam * 0.66, mat_timber)
        for xf in (cx - hw - off, cx + hw + off):
            part_beam(bm, (xf, cy - hd, zm), (xf, cy + hd, zm), beam * 0.62, beam * 0.66, mat_timber)

    # Chunky corner posts
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            part_beam(bm, (cx + sx * (hw + off * 0.5), cy + sy * (hd + off * 0.5), z0 + 0.01), (cx + sx * (hw + off * 0.5), cy + sy * (hd + off * 0.5), z1 - 0.01), beam * 1.18, beam * 1.18, mat_timber)

    # Intermediate vertical studs along X walls
    for i in range(1, bays_x):
        px = cx - hw + (w * i) / float(bays_x)
        part_beam(bm, (px, cy - hd - off, z_sill), (px, cy - hd - off, z_top), beam * 0.72, beam * 0.72, mat_timber)
        part_beam(bm, (px, cy + hd + off, z_sill), (px, cy + hd + off, z_top), beam * 0.72, beam * 0.72, mat_timber)

    # Intermediate vertical studs along Y walls
    for i in range(1, bays_y):
        py = cy - hd + (d * i) / float(bays_y)
        part_beam(bm, (cx - hw - off, py, z_sill), (cx - hw - off, py, z_top), beam * 0.72, beam * 0.72, mat_timber)
        part_beam(bm, (cx + hw + off, py, z_sill), (cx + hw + off, py, z_top), beam * 0.72, beam * 0.72, mat_timber)

    # Authentic Flemish diagonal corner knee-braces
    if with_braces:
        bx = min((w / max(1, bays_x)) * 0.44, 0.74)
        bz = min((z_top - z_sill) * 0.40, 0.80)
        for yf in (cy - hd - off, cy + hd + off):
            part_beam(bm, (cx - hw, yf, z_top - bz), (cx - hw + bx, yf, z_top), beam * 0.58, beam * 0.58, mat_timber)
            part_beam(bm, (cx + hw, yf, z_top - bz), (cx + hw - bx, yf, z_top), beam * 0.58, beam * 0.58, mat_timber)
            part_beam(bm, (cx - hw, yf, z_sill + bz), (cx - hw + bx, yf, z_sill), beam * 0.54, beam * 0.54, mat_timber)
            part_beam(bm, (cx + hw, yf, z_sill + bz), (cx + hw - bx, yf, z_sill), beam * 0.54, beam * 0.54, mat_timber)
        by = min((d / max(1, bays_y)) * 0.44, 0.74)
        for xf in (cx - hw - off, cx + hw + off):
            part_beam(bm, (xf, cy - hd, z_top - bz), (xf, cy - hd + by, z_top), beam * 0.58, beam * 0.58, mat_timber)
            part_beam(bm, (xf, cy + hd, z_top - bz), (xf, cy + hd - by, z_top), beam * 0.58, beam * 0.58, mat_timber)


def part_corbel_row(
    bm: bmesh.types.BMesh,
    width: float,
    y_face: float,
    z_top: float,
    count: int = 5,
    outward_sign: float = -1.0,
    mat_timber: int = MAT_IDX["timber_dark"],
    cx: float = 0.0,
) -> None:
    """Row of carved stepped oak corbel brackets supporting a jettied upper floor."""
    if count <= 0:
        return
    for i in range(count):
        t = -1.0 + 2.0 * (i / max(1, count - 1)) if count > 1 else 0.0
        kx = cx + t * (width * 0.44)
        bm_add_box(bm, (0.18, 0.36, 0.14), center=(kx, y_face + outward_sign * 0.16, z_top - 0.07), mat_idx=mat_timber)
        bm_add_box(bm, (0.16, 0.24, 0.14), center=(kx, y_face + outward_sign * 0.10, z_top - 0.20), mat_idx=mat_timber)
        bm_add_box(bm, (0.14, 0.14, 0.14), center=(kx, y_face + outward_sign * 0.05, z_top - 0.32), mat_idx=mat_timber)


def part_corner_quoins(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    z0: float,
    z1: float,
    mat_stone: int = MAT_IDX["limestone"],
    cx: float = 0.0,
    cy: float = 0.0,
) -> None:
    """Alternating dressed limestone corner quoins running up all 4 corners."""
    hw, hd = w * 0.5, d * 0.5
    h = z1 - z0
    rows = max(4, int(round(h / 0.38)))
    rh = h / float(rows)
    for r in range(rows):
        zc = z0 + (r + 0.5) * rh
        long_x = (r % 2 == 0)
        qx = 0.44 if long_x else 0.26
        qy = 0.26 if long_x else 0.44
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                bm_add_box(
                    bm,
                    (qx, qy, rh - 0.032),
                    center=(cx + sx * (hw - qx * 0.38), cy + sy * (hd - qy * 0.38), zc),
                    mat_idx=mat_stone,
                )


def part_muurankers(
    bm: bmesh.types.BMesh,
    xs: list[float],
    y_face: float,
    z: float,
    outward_sign: float = -1.0,
    mat_iron: int = MAT_IDX["iron"],
) -> None:
    """Wrought-iron Flemish S/I wall-tie anchors (muurankers) pinned to brick facades."""
    py = y_face + outward_sign * 0.045
    for x in xs:
        bm_add_box(bm, (0.06, 0.04, 0.56), center=(x, py, z), mat_idx=mat_iron)
        bm_add_box(bm, (0.18, 0.05, 0.06), center=(x, py, z + 0.24), mat_idx=mat_iron)
        bm_add_box(bm, (0.18, 0.05, 0.06), center=(x, py, z - 0.24), mat_idx=mat_iron)


def part_buttress(
    bm: bmesh.types.BMesh,
    pos_xy: tuple[float, float],
    outward_dir: tuple[float, float],
    z0: float,
    z1: float,
    width: float = 0.72,
    depth: float = 1.05,
    mat_stone: int = MAT_IDX["limestone"],
    mat_cap: int = MAT_IDX["stone"],
) -> None:
    """Stepped Gothic dressed-limestone exterior buttress."""
    ox, oy = outward_dir
    out_n = Vector((ox, oy, 0.0)).normalized()
    up = Vector((0.0, 0.0, 1.0))
    tx = out_n.cross(up).normalized()
    h = z1 - z0
    tiers = [(0.0, 0.44, 1.00), (0.44, 0.78, 0.76), (0.78, 1.00, 0.52)]
    for t0, t1, d_mul in tiers:
        za = z0 + h * t0
        zb = z0 + h * t1
        td = depth * d_mul
        c = Vector((pos_xy[0], pos_xy[1], (za + zb) * 0.5)) + out_n * (td * 0.5)
        _oriented_box_bm(bm, c, tx, out_n, up, width, td, zb - za - 0.02, mat_stone)
        # Weathering cap slope block
        c_cap = Vector((pos_xy[0], pos_xy[1], zb + 0.03)) + out_n * (td * 0.52)
        _oriented_box_bm(bm, c_cap, tx, out_n, up, width + 0.10, td + 0.08, 0.09, mat_cap)


def _wall_frame(center_xy: tuple[float, float], outward_yaw: float) -> tuple[Vector, Vector, Vector]:
    """Return (origin_xy, tangent_right, outward_normal) for outward_yaw=0 => front faces -Y."""
    rot = Euler((0.0, 0.0, outward_yaw), "XYZ").to_matrix()
    tx = (rot @ Vector((1.0, 0.0, 0.0))).normalized()
    out_n = (rot @ Vector((0.0, -1.0, 0.0))).normalized()
    return Vector((center_xy[0], center_xy[1], 0.0)), tx, out_n


def part_door_assembly(
    bm: bmesh.types.BMesh,
    center_xy: tuple[float, float],
    outward_yaw: float,
    z_floor: float,
    w: float = DOOR_SINGLE[0],
    h: float = DOOR_SINGLE[1],
    style: str = "arched",
    mat_timber: int = MAT_IDX["timber"],
    mat_timber_dark: int = MAT_IDX["timber_dark"],
    mat_stone: int = MAT_IDX["limestone"],
    mat_iron: int = MAT_IDX["iron"],
    mat_brass: int = MAT_IDX["brass"],
    recess: float = 0.12,
    include_leaf: bool = True,
) -> None:
    """Recessed oak door assembly mounted inside a punched opening with stone threshold, jambs & hardware."""
    org, tx, out_n = _wall_frame(center_xy, outward_yaw)
    up = Vector((0.0, 0.0, 1.0))

    def _box(u: float, n_off: float, z: float, sx: float, sy: float, sz: float, mi: int, tilt_u: float = 0.0) -> None:
        c = org + tx * u + out_n * n_off + Vector((0.0, 0.0, z))
        if abs(tilt_u) > 1e-4:
            rx = (tx * math.cos(tilt_u) + up * math.sin(tilt_u)).normalized()
            rz = (up * math.cos(tilt_u) - tx * math.sin(tilt_u)).normalized()
            _oriented_box_bm(bm, c, rx, out_n, rz, sx, sy, sz, mi)
        else:
            _oriented_box_bm(bm, c, tx, out_n, up, sx, sy, sz, mi)

    # Projecting stone threshold sill at floor level (bottom buried 45mm inside plinth -> zero coplanar bottom Z-fight!)
    _box(0.0, 0.02, z_floor + 0.015, w + 0.28, WALL_THICK + 0.14, 0.12, mat_stone)

    # Recessed planked oak door leaf (single or double) — omit when using dynamic PushDoor3D in Godot
    if include_leaf:
        is_double = style in ("double", "barn", "church")
        leaf_h = h - 0.06
        leaf_n = -recess
        if is_double:
            half_w = w * 0.5 - 0.015
            for su in (-1.0, 1.0):
                _box(su * (half_w * 0.5 + 0.01), leaf_n, z_floor + 0.05 + leaf_h * 0.5, half_w, 0.09, leaf_h, mat_timber)
                # Horizontal timber cross-ledges
                for fz in (0.18, 0.52, 0.84):
                    _box(su * (half_w * 0.5 + 0.01), leaf_n + 0.055, z_floor + leaf_h * fz, half_w - 0.04, 0.04, 0.11, mat_timber_dark)
                # Wrought iron strap hinges
                for fz in (0.24, 0.76):
                    _box(su * (w * 0.30), leaf_n + 0.068, z_floor + leaf_h * fz, w * 0.34, 0.022, 0.055, mat_iron)
            # Central dark meeting stile
            _box(0.0, leaf_n + 0.05, z_floor + 0.05 + leaf_h * 0.5, 0.055, 0.04, leaf_h, mat_timber_dark)
            # Twin brass/iron ring pulls
            for su in (-0.12, 0.12):
                pos = org + tx * su + out_n * (leaf_n + 0.09) + Vector((0.0, 0.0, z_floor + 1.06))
                bm_add_sphere(bm, 0.042, center=(pos.x, pos.y, pos.z), subdivisions=1, mat_idx=mat_brass)
        else:
            _box(0.0, leaf_n, z_floor + 0.05 + leaf_h * 0.5, w - 0.04, 0.09, leaf_h, mat_timber)
            if style == "dutch":
                _box(0.0, leaf_n + 0.055, z_floor + leaf_h * 0.48, w - 0.08, 0.045, 0.09, mat_timber_dark)
            for fz in (0.22, 0.74):
                _box(-w * 0.22, leaf_n + 0.058, z_floor + leaf_h * fz, w * 0.46, 0.022, 0.055, mat_iron)
            pos = org + tx * (w * 0.32) + out_n * (leaf_n + 0.085) + Vector((0.0, 0.0, z_floor + 1.04))
            bm_add_sphere(bm, 0.040, center=(pos.x, pos.y, pos.z), subdivisions=1, mat_idx=mat_brass)

        # Diagonal X-bracing for barn doors
        if style == "barn":
            for su in (-1.0, 1.0):
                uc = su * (w * 0.25)
                _box(uc, leaf_n + 0.062, z_floor + leaf_h * 0.35, 0.09, 0.035, leaf_h * 0.52, mat_timber_dark, tilt_u=su * 0.55)
                _box(uc, leaf_n + 0.062, z_floor + leaf_h * 0.68, 0.09, 0.035, leaf_h * 0.52, mat_timber_dark, tilt_u=-su * 0.55)

    # Proud stone or oak side jambs flanking opening
    j_mat = mat_stone if style in ("arched", "church", "double") else mat_timber_dark
    for su in (-1.0, 1.0):
        _box(su * (w * 0.5 + 0.09), 0.025, z_floor + h * 0.5, 0.18, 0.18, h, j_mat)

    # Lintel or voussoir arch header
    if style in ("arched", "church"):
        segs = 7 if style == "church" else 5
        for i in range(segs):
            t = (i / float(segs - 1)) - 0.5
            ang = t * (1.28 if style == "church" else 0.96)
            au = math.sin(ang) * (w * 0.50)
            az = z_floor + h + math.cos(ang) * (0.28 if style == "church" else 0.16) - (0.14 if style == "church" else 0.08)
            _box(au, 0.04, az, 0.24, 0.20, 0.22, mat_stone, tilt_u=ang)
        if style == "arched":
            _box(0.0, 0.055, z_floor + h + 0.22, w + 0.58, 0.22, 0.18, mat_timber_dark)
    else:
        _box(0.0, 0.045, z_floor + h + 0.11, w + 0.44, 0.22, 0.20, mat_timber_dark)


def part_window_assembly(
    bm: bmesh.types.BMesh,
    center_xy: tuple[float, float],
    outward_yaw: float,
    z_sill: float,
    w: float = WIN_SIZE[0],
    h: float = WIN_SIZE[1],
    style: str = "mullion",
    mat_timber: int = MAT_IDX["timber_dark"],
    mat_glass: int = MAT_IDX["window_warm"],
    mat_stone: int = MAT_IDX["limestone"],
    mat_shutter: int | None = None,
    with_flowerbox: bool = False,
    mat_flower: int = MAT_IDX["flower_red"],
    mat_flower_alt: int = MAT_IDX["flower_gold"],
    recess: float = 0.12,
) -> None:
    """Recessed leaded window inside a punched opening with drip sill, mullions, shutters & flowerbox."""
    org, tx, out_n = _wall_frame(center_xy, outward_yaw)
    up = Vector((0.0, 0.0, 1.0))
    zc = z_sill + h * 0.5

    def _box(u: float, n_off: float, z: float, sx: float, sy: float, sz: float, mi: int, yaw_u: float = 0.0) -> None:
        c = org + tx * u + out_n * n_off + Vector((0.0, 0.0, z))
        if abs(yaw_u) > 1e-4:
            rx = (tx * math.cos(yaw_u) + out_n * math.sin(yaw_u)).normalized()
            rn = (out_n * math.cos(yaw_u) - tx * math.sin(yaw_u)).normalized()
            _oriented_box_bm(bm, c, rx, rn, up, sx, sy, sz, mi)
        else:
            _oriented_box_bm(bm, c, tx, out_n, up, sx, sy, sz, mi)

    # Projecting dressed limestone drip sill (top sits cleanly 30mm below spandrel z_sill -> zero horizontal Z-fight!)
    _box(0.0, 0.055, z_sill - 0.080, w + 0.24, 0.24, 0.10, mat_stone)
    # Recessed glass pane
    _box(0.0, -recess, zc, w - 0.06, 0.04, h - 0.06, mat_glass)

    # Outer timber or stone frame
    f_mat = mat_stone if style == "lancet" else mat_timber
    _box(-w * 0.5 + 0.045, -recess + 0.05, zc, 0.09, 0.10, h, f_mat)
    _box(w * 0.5 - 0.045, -recess + 0.05, zc, 0.09, 0.10, h, f_mat)
    _box(0.0, -recess + 0.05, z_sill + 0.045, w, 0.10, 0.09, f_mat)
    _box(0.0, -recess + 0.05, z_sill + h - 0.045, w, 0.10, 0.09, f_mat)

    # Cross mullions or Gothic lancet tracery
    _box(0.0, -recess + 0.045, zc, 0.055, 0.06, h - 0.10, f_mat)
    if style == "lancet":
        for fz in (0.34, 0.68):
            _box(0.0, -recess + 0.045, z_sill + h * fz, w - 0.10, 0.06, 0.055, f_mat)
        # Pointed Gothic limestone hood mould
        for su in (-1.0, 1.0):
            c = org + tx * (su * w * 0.26) + out_n * 0.05 + Vector((0.0, 0.0, z_sill + h + 0.18))
            ang = -su * 0.58
            rx = (tx * math.cos(ang) + up * math.sin(ang)).normalized()
            rz = (up * math.cos(ang) - tx * math.sin(ang)).normalized()
            _oriented_box_bm(bm, c, rx, out_n, rz, w * 0.64, 0.20, 0.14, mat_stone)
    else:
        _box(0.0, -recess + 0.045, z_sill + h * 0.52, w - 0.10, 0.06, 0.055, f_mat)
        # Proud top lintel bar
        _box(0.0, 0.035, z_sill + h + 0.05, w + 0.22, 0.18, 0.11, mat_timber)

    # Open painted wooden shutters tilted outward +/-14 deg (ZERO coplanar Z-fighting!)
    if mat_shutter is not None:
        sw = w * 0.44
        for su in (-1.0, 1.0):
            _box(su * (w * 0.5 + sw * 0.48 + 0.03), 0.065, zc, sw, 0.048, h - 0.06, mat_shutter, yaw_u=-su * 0.24)

    # Optional flowerbox with red & gold blooms
    if with_flowerbox:
        _box(0.0, 0.14, z_sill - 0.16, w + 0.06, 0.22, 0.18, mat_timber)
        for fi, fx in enumerate((-0.30, -0.14, 0.0, 0.14, 0.30)):
            fp = org + tx * fx + out_n * 0.16 + Vector((0.0, 0.0, z_sill - 0.02))
            bm_add_sphere(bm, 0.085, center=(fp.x, fp.y, fp.z), scale=(1.1, 0.9, 0.72), subdivisions=1, mat_idx=mat_flower if fi % 2 == 0 else mat_flower_alt)


def part_entrance_stairs(
    bm: bmesh.types.BMesh,
    center_xy: tuple[float, float],
    outward_yaw: float,
    z_top: float,
    width: float = 1.68,
    steps: int = 3,
    tread_depth: float = 0.34,
    mat_stone: int = MAT_IDX["limestone"],
    embed_depth: float = 0.50,
) -> None:
    """Stepped dressed-stone exterior staircase reaching flush from door threshold down below grade."""
    org, tx, out_n = _wall_frame(center_xy, outward_yaw)
    up = Vector((0.0, 0.0, 1.0))
    landing_d = 0.46
    for i in range(steps):
        frac = float(steps - i) / float(steps)
        step_top = z_top * frac
        dist_start = 0.0 if i == 0 else (landing_d + (i - 1) * tread_depth)
        seg_d = landing_d if i == 0 else tread_depth
        dist_c = dist_start + seg_d * 0.5
        step_w = width + i * 0.08
        # Solid masonry base extending cleanly below Z=0 so stairs never float on hills
        riser_top = step_top - 0.065
        riser_h = riser_top + embed_depth
        c_riser = org + out_n * dist_c + Vector((0.0, 0.0, -embed_depth + riser_h * 0.5))
        _oriented_box_bm(bm, c_riser, tx, out_n, up, step_w, seg_d, riser_h, mat_stone)
        # Bullnose stone tread cap
        c_tread = org + out_n * (dist_c + 0.025) + Vector((0.0, 0.0, step_top - 0.032))
        _oriented_box_bm(bm, c_tread, tx, out_n, up, step_w + 0.08, seg_d + 0.07, 0.068, mat_stone)

    # Low stone cheek curbs flanking the upper stoop
    cheek_d = landing_d + tread_depth * 0.65
    cheek_h = z_top + embed_depth + 0.10
    for su in (-1.0, 1.0):
        cc = org + tx * (su * (width * 0.5 + 0.16)) + out_n * (cheek_d * 0.5) + Vector((0.0, 0.0, -embed_depth + cheek_h * 0.5))
        _oriented_box_bm(bm, cc, tx, out_n, up, 0.16, cheek_d, cheek_h, mat_stone)
        cp = org + tx * (su * (width * 0.5 + 0.16)) + out_n * (cheek_d * 0.5) + Vector((0.0, 0.0, z_top + 0.135))
        _oriented_box_bm(bm, cp, tx, out_n, up, 0.22, cheek_d + 0.08, 0.07, mat_stone)


def part_stepped_gable(
    bm: bmesh.types.BMesh,
    cx: float,
    y_face: float,
    width: float,
    eave_z: float,
    peak_z: float,
    steps: int = 5,
    thick: float = 0.34,
    mat_wall: int = MAT_IDX["brick"],
    mat_coping: int = MAT_IDX["limestone"],
) -> None:
    """Flemish stepped gable (trapgevel) with dressed limestone coping stones."""
    rise = peak_z - eave_z
    sh = rise / float(steps)
    for i in range(steps):
        frac = 1.0 - float(i) / float(steps)
        sw = max(0.88, width * frac)
        zb = eave_z + i * sh
        bm_add_box(bm, (sw, thick, sh - 0.015), center=(cx, y_face, zb + sh * 0.5), mat_idx=mat_wall)
        bm_add_box(bm, (sw + 0.18, thick + 0.10, 0.085), center=(cx, y_face, zb + sh + 0.032), mat_idx=mat_coping)


def part_pitched_roof(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    eave_z: float,
    ridge_h: float,
    ridge_axis: str = "X",
    mat_roof: int = MAT_IDX["terra"],
    mat_gable: int = MAT_IDX["brick"],
    mat_timber: int = MAT_IDX["timber_dark"],
    style: str = "gable",
    steps: int = 5,
    mat_coping: int = MAT_IDX["limestone"],
    overhang_eave: float = 0.48,
    overhang_gable: float = 0.34,
    roof_thick: float = 0.22,
    cx: float = 0.0,
    cy: float = 0.0,
    with_rafters: bool = True,
) -> None:
    """Chunky overhanging pitched roof with gable walls, exposed oak rafter tails & ridge cap."""
    hw, hd = w * 0.5, d * 0.5
    peak_z = eave_z + ridge_h

    if style == "lean_to":
        # Slopes from higher rear (+Y) down toward open front (-Y)
        slope_ang = math.atan2(ridge_h, d)
        span_y = d + overhang_eave * 2.0
        slope_len = span_y / max(math.cos(slope_ang), 0.1)
        bm_add_box(bm, (w + overhang_gable * 2.0, slope_len, roof_thick), center=(cx, cy, eave_z + ridge_h * 0.5 + 0.06), rot_euler=(slope_ang, 0.0, 0.0), mat_idx=mat_roof)
        if with_rafters:
            n_r = max(3, int(round(w / 1.15)))
            for i in range(n_r + 1):
                rx = cx - hw + (w * i) / float(n_r)
                part_beam(bm, (rx, cy + hd + overhang_eave * 0.7, peak_z - 0.08), (rx, cy - hd - overhang_eave * 0.7, eave_z - 0.08), 0.12, 0.14, mat_timber)
        return

    if ridge_axis == "X":
        # Triangular gable end walls at -X and +X
        v0 = bm.verts.new((cx - hw, cy - hd, eave_z))
        v1 = bm.verts.new((cx - hw, cy + hd, eave_z))
        v2 = bm.verts.new((cx - hw, cy, peak_z))
        v3 = bm.verts.new((cx + hw, cy - hd, eave_z))
        v4 = bm.verts.new((cx + hw, cy + hd, eave_z))
        v5 = bm.verts.new((cx + hw, cy, peak_z))
        for f in (
            bm.faces.new((v0, v1, v2)),
            bm.faces.new((v3, v5, v4)),
            bm.faces.new((v0, v3, v4, v1)),
            bm.faces.new((v0, v2, v5, v3)),
            bm.faces.new((v1, v4, v5, v2)),
        ):
            f.material_index = mat_gable

        oh_g = 0.12 if style == "stepped_gable" else overhang_gable
        slope_ang = math.atan2(ridge_h, hd)
        slope_len = math.hypot(hd + overhang_eave, ridge_h * ((hd + overhang_eave) / max(hd, 0.01)))
        mid_z = (eave_z + peak_z) * 0.5 + 0.06
        off_y = (hd + overhang_eave) * 0.5 - overhang_eave * 0.16
        bm_add_box(bm, (w + oh_g * 2.0, slope_len, roof_thick), center=(cx, cy - off_y, mid_z), rot_euler=(slope_ang, 0.0, 0.0), mat_idx=mat_roof)
        bm_add_box(bm, (w + oh_g * 2.0, slope_len, roof_thick), center=(cx, cy + off_y, mid_z), rot_euler=(-slope_ang, 0.0, 0.0), mat_idx=mat_roof)
        bm_add_box(bm, (w + oh_g * 2.12, 0.28, 0.26), center=(cx, cy, peak_z + 0.14), mat_idx=mat_roof)

        if with_rafters:
            nr = max(4, int(round(w / 1.15)))
            for i in range(nr + 1):
                rx = cx - hw + (w * i) / float(nr)
                for sy in (-1.0, 1.0):
                    p0 = (rx, cy + sy * (hd - 0.05), eave_z + 0.02)
                    p1 = (rx, cy + sy * (hd + overhang_eave * 0.85), eave_z - 0.24)
                    part_beam(bm, p0, p1, 0.11, 0.13, mat_timber)
        if style == "stepped_gable":
            for sx in (-1.0, 1.0):
                gx = cx + sx * (hw + 0.12)
                for i in range(steps):
                    frac = 1.0 - float(i) / float(steps)
                    sd = max(0.88, d * frac)
                    sh = ridge_h / float(steps)
                    zb = eave_z + i * sh
                    bm_add_box(bm, (0.34, sd, sh - 0.015), center=(gx, cy, zb + sh * 0.5), mat_idx=mat_gable)
                    bm_add_box(bm, (0.44, sd + 0.18, 0.085), center=(gx, cy, zb + sh + 0.032), mat_idx=mat_coping)
    else:
        # ridge_axis == "Y" (front gable faces -Y)
        v0 = bm.verts.new((cx - hw, cy - hd, eave_z))
        v1 = bm.verts.new((cx + hw, cy - hd, eave_z))
        v2 = bm.verts.new((cx, cy - hd, peak_z))
        v3 = bm.verts.new((cx - hw, cy + hd, eave_z))
        v4 = bm.verts.new((cx + hw, cy + hd, eave_z))
        v5 = bm.verts.new((cx, cy + hd, peak_z))
        for f in (
            bm.faces.new((v0, v2, v1)),
            bm.faces.new((v3, v4, v5)),
            bm.faces.new((v0, v1, v4, v3)),
            bm.faces.new((v0, v3, v5, v2)),
            bm.faces.new((v1, v2, v5, v4)),
        ):
            f.material_index = mat_gable

        oh_g = 0.12 if style == "stepped_gable" else overhang_gable
        slope_ang = math.atan2(ridge_h, hw)
        slope_len = math.hypot(hw + overhang_eave, ridge_h * ((hw + overhang_eave) / max(hw, 0.01)))
        mid_z = (eave_z + peak_z) * 0.5 + 0.06
        off_x = (hw + overhang_eave) * 0.5 - overhang_eave * 0.16
        bm_add_box(bm, (slope_len, d + oh_g * 2.0, roof_thick), center=(cx - off_x, cy, mid_z), rot_euler=(0.0, -slope_ang, 0.0), mat_idx=mat_roof)
        bm_add_box(bm, (slope_len, d + oh_g * 2.0, roof_thick), center=(cx + off_x, cy, mid_z), rot_euler=(0.0, slope_ang, 0.0), mat_idx=mat_roof)
        bm_add_box(bm, (0.28, d + oh_g * 2.12, 0.26), center=(cx, cy, peak_z + 0.14), mat_idx=mat_roof)

        if with_rafters:
            nr = max(4, int(round(d / 1.15)))
            for i in range(nr + 1):
                ry = cy - hd + (d * i) / float(nr)
                for sx in (-1.0, 1.0):
                    p0 = (cx + sx * (hw - 0.05), ry, eave_z + 0.02)
                    p1 = (cx + sx * (hw + overhang_eave * 0.85), ry, eave_z - 0.24)
                    part_beam(bm, p0, p1, 0.11, 0.13, mat_timber)
        if style == "stepped_gable":
            part_stepped_gable(bm, cx, cy - hd - 0.12, w + 0.18, eave_z, peak_z + 0.12, steps=steps, mat_wall=mat_gable, mat_coping=mat_coping)
            part_stepped_gable(bm, cx, cy + hd + 0.12, w + 0.18, eave_z, peak_z + 0.12, steps=steps, mat_wall=mat_gable, mat_coping=mat_coping)


def part_dormer(
    bm: bmesh.types.BMesh,
    cx: float,
    y_center: float,
    z_base: float,
    w: float = 1.65,
    d: float = 1.65,
    h: float = 1.35,
    mat_wall: int = MAT_IDX["plaster"],
    mat_roof: int = MAT_IDX["slate"],
    mat_timber: int = MAT_IDX["timber_dark"],
    mat_glass: int = MAT_IDX["window_warm"],
    mat_stone: int = MAT_IDX["limestone"],
    with_hoist: bool = False,
) -> None:
    """Pitched roof dormer window (or loading hoist dormer for barns/warehouses)."""
    bm_add_box(bm, (w, d, h), center=(cx, y_center, z_base + h * 0.5), mat_idx=mat_wall)
    # Corner timber trim posts
    for sx in (-1.0, 1.0):
        part_beam(bm, (cx + sx * w * 0.5, y_center - d * 0.5 - 0.02, z_base), (cx + sx * w * 0.5, y_center - d * 0.5 - 0.02, z_base + h), 0.11, 0.11, mat_timber)
    part_pitched_roof(
        bm, w + 0.08, d + 0.12, z_base + h, 0.85,
        ridge_axis="Y", mat_roof=mat_roof, mat_gable=mat_wall, mat_timber=mat_timber,
        overhang_eave=0.18, overhang_gable=0.22, roof_thick=0.14, cx=cx, cy=y_center, with_rafters=False,
    )
    if with_hoist:
        part_door_assembly(bm, (cx, y_center - d * 0.5), 0.0, z_base + 0.06, w * 0.62, h * 0.84, style="double", recess=0.04)
        part_beam(bm, (cx, y_center, z_base + h + 0.42), (cx, y_center - d * 0.5 - 1.05, z_base + h + 0.42), 0.18, 0.20, mat_timber)
    else:
        part_window_assembly(bm, (cx, y_center - d * 0.5), 0.0, z_base + 0.22, w * 0.52, h * 0.68, mat_timber=mat_timber, mat_glass=mat_glass, mat_stone=mat_stone, recess=0.04)


def part_chimney(
    bm: bmesh.types.BMesh,
    center_xy: tuple[float, float],
    z0: float,
    z1: float,
    w: float = 0.86,
    mat_brick: int = MAT_IDX["brick"],
    mat_stone: int = MAT_IDX["limestone"],
    mat_terra: int = MAT_IDX["terra"],
) -> None:
    cx, cy = center_xy
    bm_add_box(bm, (w, w, z1 - z0), center=(cx, cy, (z0 + z1) * 0.5), mat_idx=mat_brick)
    bm_add_box(bm, (w + 0.12, w + 0.12, 0.11), center=(cx, cy, z1 - 0.10), mat_idx=mat_stone)
    bm_add_box(bm, (w + 0.20, w + 0.20, 0.14), center=(cx, cy, z1 + 0.05), mat_idx=mat_stone)
    for px in (-w * 0.22, w * 0.22):
        bm_add_cylinder(bm, 0.11, 0.09, 0.36, segments=8, center=(cx + px, cy, z1 + 0.28), mat_idx=mat_terra)


def part_porch(
    bm: bmesh.types.BMesh,
    center_xy: tuple[float, float],
    outward_yaw: float,
    z_floor: float,
    w: float = 2.40,
    depth: float = 1.45,
    h: float = 2.55,
    mat_timber: int = MAT_IDX["timber_dark"],
    mat_roof: int = MAT_IDX["terra"],
    mat_stone: int = MAT_IDX["limestone"],
) -> None:
    """Welcoming covered oak timber entrance porch with diagonal knee-braces & sloped roof."""
    org, tx, out_n = _wall_frame(center_xy, outward_yaw)
    up = Vector((0.0, 0.0, 1.0))

    def _pt(u: float, n: float, z: float) -> tuple[float, float, float]:
        v = org + tx * u + out_n * n + Vector((0.0, 0.0, z))
        return (v.x, v.y, v.z)

    # Outer supporting oak posts on stone plinth pads
    for su in (-1.0, 1.0):
        pu = su * (w * 0.5 - 0.12)
        c_pad = org + tx * pu + out_n * (depth - 0.14) + Vector((0.0, 0.0, z_floor * 0.5 - 0.15))
        _oriented_box_bm(bm, c_pad, tx, out_n, up, 0.28, 0.28, z_floor + 0.36, mat_stone)
        part_beam(bm, _pt(pu, depth - 0.14, z_floor + 0.02), _pt(pu, depth - 0.14, z_floor + h), 0.16, 0.16, mat_timber)
        # Diagonal knee braces to top crossbeam
        part_beam(bm, _pt(pu, depth - 0.14, z_floor + h - 0.62), _pt(pu - su * 0.55, depth - 0.14, z_floor + h), 0.11, 0.11, mat_timber)
        part_beam(bm, _pt(pu, 0.0, z_floor + h + 0.32), _pt(pu, depth - 0.14, z_floor + h), 0.14, 0.14, mat_timber)
    # Front lintel beam
    part_beam(bm, _pt(-w * 0.5, depth - 0.14, z_floor + h), _pt(w * 0.5, depth - 0.14, z_floor + h), 0.16, 0.18, mat_timber)
    # Sloped porch roof
    slope_ang = math.atan2(0.55, depth)
    c_roof = org + out_n * (depth * 0.5 + 0.10) + Vector((0.0, 0.0, z_floor + h + 0.28))
    r_n = (out_n * math.cos(slope_ang) - up * math.sin(slope_ang)).normalized()
    r_z = (up * math.cos(slope_ang) + out_n * math.sin(slope_ang)).normalized()
    _oriented_box_bm(bm, c_roof, tx, r_n, r_z, w + 0.36, depth + 0.42, 0.16, mat_roof)


def part_cupola(
    bm: bmesh.types.BMesh,
    peak_z: float,
    mat_timber: int = MAT_IDX["timber_dark"],
    mat_slate: int = MAT_IDX["slate"],
    mat_brass: int = MAT_IDX["brass"],
    cx: float = 0.0,
    cy: float = 0.0,
) -> None:
    """Civic Flemish belfry cupola turret sitting cleanly atop a roof ridge."""
    bm_add_box(bm, (1.72, 1.72, 2.05), center=(cx, cy, peak_z + 0.58), mat_idx=mat_timber)
    bm_add_box(bm, (2.02, 2.02, 0.24), center=(cx, cy, peak_z + 1.66), mat_idx=mat_timber)
    bm_add_cylinder(bm, 1.32, 0.08, 2.95, segments=8, center=(cx, cy, peak_z + 3.22), mat_idx=mat_slate)
    bm_add_sphere(bm, 0.14, center=(cx, cy, peak_z + 4.78), subdivisions=1, mat_idx=mat_brass)
    bm_add_cylinder(bm, 0.025, 0.025, 0.65, segments=6, center=(cx, cy, peak_z + 5.10), mat_idx=mat_brass)


def part_ivy_cards(
    col: bpy.types.Collection,
    name: str,
    ivy_mat: bpy.types.Material,
    spots: list[tuple[tuple[float, float, float], tuple[float, float, float], float]],
) -> bpy.types.Object:
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    centers = []
    for pos, rot, sz in spots:
        bm_add_leaf_card(bm, pos, rot, size=sz, bend=0.08, mat_idx=0, uv_layer=uv_layer)
        centers.append(pos)
    obj = make_mesh_object(name, bm, col, ivy_mat, recalc_normals=False)
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    bake_all_modifiers(obj)
    set_radial_normals(obj, centers, blend=0.65)
    paint_foliage_vertex_gradient(obj, canopy_center=centers[0], canopy_radius=2.2, inner_rgb=(0.68, 0.78, 0.62), outer_rgb=(0.98, 1.0, 0.90))
    return obj


# ---------------------------------------------------------------------------
# Hollow Interior-Ready or Solid Exterior `-colonly` Collision Proxies
# ---------------------------------------------------------------------------

def build_building_colliders(
    col: bpy.types.Collection,
    rid: str,
    w: float,
    d: float,
    z_floor: float,
    eave_z: float,
    ridge_h: float = 0.0,
    wall_thick: float = WALL_THICK,
    interior_ready: bool = True,
    embed_depth: float = 0.50,
    extra_boxes: list[tuple[tuple[float, float, float], tuple[float, float, float]]] | None = None,
    door_openings: list[dict] | None = None,
    cx: float = 0.0,
    cy: float = 0.0,
) -> bpy.types.Object:
    """Create `-colonly` physics collision mesh.

    When interior_ready=True, generates 4 hollow perimeter wall slabs + interior floor slab +
    roof cap so the structure is physically hollow for walk-in interiors while registering
    100% solid in Village3DCollisionAudit! Pass door_openings=[{"side":"front","u":0.0,"w":dw,"h":dh}]
    to split the front wall cleanly around a real walkable doorway.
    """
    bm_col = bmesh.new()
    if interior_ready:
        hw, hd = w * 0.5, d * 0.5
        ht = wall_thick * 0.5
        wh = eave_z - z_floor
        zc = z_floor + wh * 0.5
        # Solid floor slab down into ground
        fh = z_floor + embed_depth
        bm_add_box(bm_col, (w + 0.14, d + 0.14, fh), center=(cx, cy, -embed_depth + fh * 0.5))
        # Front wall (-Y): split cleanly around doorway opening when specified
        front_ops = [op for op in (door_openings or []) if op.get("side", "front") == "front"]
        if front_ops:
            op = front_ops[0]
            du = float(op.get("u", 0.0))
            dw = float(op.get("w", DOOR_SINGLE[0]))
            dh = float(op.get("h", DOOR_SINGLE[1]))
            x0, x1 = du - dw * 0.5, du + dw * 0.5
            left_w = max(0.05, x0 - (-hw))
            right_w = max(0.05, hw - x1)
            bm_add_box(bm_col, (left_w, wall_thick, wh), center=(cx - hw + left_w * 0.5, cy - hd + ht, zc))
            bm_add_box(bm_col, (right_w, wall_thick, wh), center=(cx + x1 + right_w * 0.5, cy - hd + ht, zc))
            if wh > dh:
                hdr_h = wh - dh
                bm_add_box(bm_col, (dw, wall_thick, hdr_h), center=(cx + du, cy - hd + ht, z_floor + dh + hdr_h * 0.5))
        else:
            bm_add_box(bm_col, (w, wall_thick, wh), center=(cx, cy - hd + ht, zc))
        # Remaining 3 hollow perimeter walls
        bm_add_box(bm_col, (w, wall_thick, wh), center=(cx, cy + hd - ht, zc))
        bm_add_box(bm_col, (wall_thick, d - wall_thick * 2.0, wh), center=(cx - hw + ht, cy, zc))
        bm_add_box(bm_col, (wall_thick, d - wall_thick * 2.0, wh), center=(cx + hw - ht, cy, zc))
        # Roof cap
        if ridge_h > 0.2:
            bm_add_box(bm_col, (w + 0.2, d + 0.2, 0.35), center=(cx, cy, eave_z + ridge_h * 0.45))
    else:
        total_h = eave_z + embed_depth
        bm_add_box(bm_col, (w + 0.12, d + 0.12, total_h), center=(cx, cy, -embed_depth + total_h * 0.5))

    if extra_boxes:
        for sz, ctr in extra_boxes:
            bm_add_box(bm_col, sz, center=ctr)

    return make_mesh_object(f"{rid}_proxy-colonly", bm_col, col)


# ---------------------------------------------------------------------------
# Temporary 1.84m Player Scale Silhouette Dummy (QA Renders ONLY!)
# ---------------------------------------------------------------------------

def add_player_scale_dummy(col: bpy.types.Collection, pos_xy: tuple[float, float], z_ground: float = 0.0) -> bpy.types.Object:
    """Place a bright coral 1.84m protagonist scale figure in front of doors during --qa-render."""
    mat = bpy.data.materials.get("Mat_QA_ScaleDummy")
    if mat is None:
        mat = make_pbr_material("Mat_QA_ScaleDummy", None, base_color=(0.95, 0.24, 0.22, 1.0), roughness=0.55, use_vertex_ao=False)
    bm = bmesh.new()
    px, py = pos_xy
    # Legs (0..0.90)
    for sx in (-0.11, 0.11):
        bm_add_cylinder(bm, 0.075, 0.065, 0.90, segments=8, center=(px + sx, py, z_ground + 0.45), mat_idx=0)
    # Torso (0.90..1.52)
    bm_add_box(bm, (0.40, 0.22, 0.62), center=(px, py, z_ground + 1.21), mat_idx=0)
    # Arms
    for sx in (-0.27, 0.27):
        bm_add_cylinder(bm, 0.055, 0.045, 0.58, segments=8, center=(px + sx, py, z_ground + 1.22), mat_idx=0)
    # Head (top exactly at 1.84m!)
    bm_add_sphere(bm, 0.13, center=(px, py, z_ground + 1.71), subdivisions=2, mat_idx=0)
    return make_mesh_object("QA_PlayerScaleDummy_184cm", bm, col, mat)


def remove_player_scale_dummy(col: bpy.types.Collection) -> None:
    obj = bpy.data.objects.get("QA_PlayerScaleDummy_184cm")
    if obj is not None:
        bpy.data.objects.remove(obj, do_unlink=True)
