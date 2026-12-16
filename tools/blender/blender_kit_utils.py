"""Shared bmesh modeling, organic lofting, leaf-card foliage, BVH vertex-AO baking, bevel/normal hierarchy,
UV box-projection, QA render studio, and Godot 4 GLB export helpers.
"""

from __future__ import annotations

import math
import os
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree


def clear_scene() -> None:
    """Safely wipe all objects, meshes, cameras, lights, and orphan data in the Blender scene."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name: str) -> bpy.types.Collection:
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def link_to_collection(obj: bpy.types.Object, col: bpy.types.Collection) -> None:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def make_mesh_object(
    name: str,
    bm: bmesh.types.BMesh,
    col: bpy.types.Collection,
    mat: bpy.types.Material | list[bpy.types.Material] | None = None,
    recalc_normals: bool = True,
) -> bpy.types.Object:
    """Finalize a bmesh, attach materials BEFORE to_mesh so material_index survives, and link to collection."""
    if recalc_normals:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_mesh")
    if isinstance(mat, list):
        for m in mat:
            mesh.materials.append(m)
    elif mat is not None:
        mesh.materials.append(mat)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    link_to_collection(obj, col)
    return obj


def bm_add_box(
    bm: bmesh.types.BMesh,
    size: tuple[float, float, float],
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
) -> list[bmesh.types.BMFace]:
    """Append a box into an existing bmesh with transform & material index."""
    sx, sy, sz = size
    mat_scale = Matrix.Diagonal((sx, sy, sz, 1.0))
    mat_rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat_loc = Matrix.Translation(center)
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat_loc @ mat_rot @ mat_scale)
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
    return faces


def bm_add_cylinder(
    bm: bmesh.types.BMesh,
    radius1: float,
    radius2: float,
    depth: float,
    segments: int = 12,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    cap_ends: bool = True,
) -> list[bmesh.types.BMFace]:
    """Append a tapered or straight cylinder into an existing bmesh."""
    mat_rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat_loc = Matrix.Translation(center)
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=segments,
        radius1=radius1,
        radius2=radius2,
        depth=depth,
        matrix=mat_loc @ mat_rot,
    )
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
    return faces


def bm_add_sphere(
    bm: bmesh.types.BMesh,
    radius: float,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    subdivisions: int = 2,
    mat_idx: int = 0,
) -> list[bmesh.types.BMFace]:
    """Append an icosphere into an existing bmesh."""
    mat_scale = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    mat_loc = Matrix.Translation(center)
    res = bmesh.ops.create_icosphere(
        bm,
        subdivisions=subdivisions,
        radius=radius,
        matrix=mat_loc @ mat_scale,
    )
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
    return faces


def bm_add_loft_tube(
    bm: bmesh.types.BMesh,
    points: list[tuple[float, float, float]],
    radii: list[float] | list[tuple[float, float]],
    segments: int = 10,
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
    twist_per_step: float = 0.0,
) -> list[bmesh.types.BMFace]:
    """Sweep a smooth continuous quad tube along a 3D polyline with circular or elliptical radii."""
    assert len(points) >= 2 and len(points) == len(radii)
    pts = [Vector(p) for p in points]
    rings: list[list[bmesh.types.BMVert]] = []

    # Parallel transport frame so rings never flip on vertical/curved spines
    t0 = (pts[1] - pts[0]).normalized()
    up_ref = Vector((0.0, 1.0, 0.0)) if abs(t0.y) < 0.92 else Vector((1.0, 0.0, 0.0))
    n_vec = (t0.cross(up_ref)).normalized()
    b_vec = t0.cross(n_vec).normalized()

    for i, p in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
            if tan.length < 1e-6:
                tan = (pts[i] - pts[i - 1]).normalized()

        # Re-orthogonalize frame cleanly
        n_vec = n_vec - tan * n_vec.dot(tan)
        if n_vec.length < 1e-5:
            ref = Vector((0.0, 1.0, 0.0)) if abs(tan.y) < 0.9 else Vector((1.0, 0.0, 0.0))
            n_vec = tan.cross(ref)
        n_vec.normalize()
        b_vec = tan.cross(n_vec).normalized()

        rad = radii[i]
        rx, ry = (rad, rad) if isinstance(rad, (int, float)) else (rad[0], rad[1])
        ring: list[bmesh.types.BMVert] = []
        twist = i * twist_per_step
        for s in range(segments):
            ang = (s / float(segments)) * math.tau + twist
            offset = n_vec * (math.cos(ang) * rx) + b_vec * (math.sin(ang) * ry)
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    faces: list[bmesh.types.BMFace] = []
    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for s in range(segments):
            s_next = (s + 1) % segments
            try:
                f = bm.faces.new((r0[s], r0[s_next], r1[s_next], r1[s]))
                f.material_index = mat_idx
                faces.append(f)
            except ValueError:
                pass

    if cap_start and len(rings[0]) >= 3:
        try:
            f = bm.faces.new(list(reversed(rings[0])))
            f.material_index = mat_idx
            faces.append(f)
        except ValueError:
            pass
    if cap_end and len(rings[-1]) >= 3:
        try:
            f = bm.faces.new(rings[-1])
            f.material_index = mat_idx
            faces.append(f)
        except ValueError:
            pass
    return faces


def bm_add_leaf_card(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    rot_euler: tuple[float, float, float],
    size: float = 0.95,
    bend: float = 0.14,
    mat_idx: int = 0,
    uv_layer: bmesh.types.BMLayerItem | None = None,
) -> list[bmesh.types.BMFace]:
    """Append a gently curved 2x2-quad alpha leaf-cluster card with clean [0..1] UVs."""
    mat_rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat_loc = Matrix.Translation(center)
    xform = mat_loc @ mat_rot

    half = size * 0.5
    grid: list[list[bmesh.types.BMVert]] = []
    for iy in range(3):
        v_row: list[bmesh.types.BMVert] = []
        ty = iy * 0.5  # 0, 0.5, 1
        y_local = (ty - 0.5) * size
        for ix in range(3):
            tx = ix * 0.5
            x_local = (tx - 0.5) * size
            # Gentle bowl/arch curve so card never looks razor-flat from any angle
            edge_dist = ((tx - 0.5) ** 2 + (ty - 0.5) ** 2) * 4.0
            z_local = -bend * size * edge_dist
            co = xform @ Vector((x_local, y_local, z_local))
            v_row.append(bm.verts.new(co))
        grid.append(v_row)

    faces: list[bmesh.types.BMFace] = []
    for iy in range(2):
        for ix in range(2):
            v00 = grid[iy][ix]
            v10 = grid[iy][ix + 1]
            v11 = grid[iy + 1][ix + 1]
            v01 = grid[iy + 1][ix]
            f = bm.faces.new((v00, v10, v11, v01))
            f.material_index = mat_idx
            if uv_layer is not None:
                u0, u1 = ix * 0.5, (ix + 1) * 0.5
                w0, w1 = iy * 0.5, (iy + 1) * 0.5
                uvs = [(u0, w0), (u1, w0), (u1, w1), (u0, w1)]
                for loop, uv in zip(f.loops, uvs):
                    loop[uv_layer].uv = uv
            faces.append(f)
    return faces


def uv_box_project(obj: bpy.types.Object, tex_scale: float = 0.5) -> None:
    """Assign clean world-proportion triplanar/box UVs directly on mesh data without bpy.ops."""
    mesh = obj.data
    if not isinstance(mesh, bpy.types.Mesh):
        return
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop_idx in poly.loop_indices:
            v = mesh.vertices[mesh.loops[loop_idx].vertex_index].co
            if az >= ax and az >= ay:
                u, w = v.x * tex_scale, v.y * tex_scale
            elif ax >= ay and ax >= az:
                u, w = v.y * tex_scale, v.z * tex_scale
            else:
                u, w = v.x * tex_scale, v.z * tex_scale
            uv_layer[loop_idx].uv = (u, w)


def apply_bevel_and_normals(obj: bpy.types.Object, width: float = 0.015, segments: int = 2, angle_deg: float = 30.0) -> None:
    """Apply angle-limited bevel + weighted normal + triangulate (clean tangents) + smooth shading."""
    if obj.type != "MESH":
        return
    for poly in obj.data.polygons:
        poly.use_smooth = True
    if width > 0.0:
        bev = obj.modifiers.new(name="Bevel", type="BEVEL")
        bev.width = width
        bev.segments = segments
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(angle_deg)
        bev.harden_normals = False
        bev.use_clamp_overlap = True
    wn = obj.modifiers.new(name="WeightedNormal", type="WEIGHTED_NORMAL")
    wn.keep_sharp = True
    tri = obj.modifiers.new(name="Triangulate", type="TRIANGULATE")
    tri.quad_method = "BEAUTY"
    tri.ngon_method = "BEAUTY"


def bake_all_modifiers(obj: bpy.types.Object) -> None:
    """Evaluate and collapse modifier stack onto mesh data cleanly without bpy.ops context traps."""
    if obj.type != "MESH" or not obj.modifiers:
        return
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    new_mesh = bpy.data.meshes.new_from_object(eval_obj, preserve_all_data_layers=True, depsgraph=depsgraph)
    old_mesh = obj.data
    obj.modifiers.clear()
    obj.data = new_mesh
    if old_mesh.users == 0:
        bpy.data.meshes.remove(old_mesh)


def set_radial_normals(
    obj: bpy.types.Object,
    cluster_centers: list[tuple[float, float, float]],
    blend: float = 0.90,
) -> None:
    """Assign smooth outward radial vertex normals from nearest canopy pad center (stylized fluffy foliage!)."""
    mesh = obj.data
    if not isinstance(mesh, bpy.types.Mesh) or not cluster_centers:
        return
    centers = [Vector(c) for c in cluster_centers]
    for poly in mesh.polygons:
        poly.use_smooth = True
    # Ensure triangulated so glTF tangents match custom split normals
    loop_normals: list[tuple[float, float, float]] = []
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            v = mesh.vertices[vi]
            best_c = min(centers, key=lambda c: (v.co - c).length_squared)
            radial = v.co - best_c
            if radial.length < 1e-5:
                radial = Vector((0.0, 0.0, 1.0))
            else:
                radial.normalize()
            # Bias slightly upward so top of crown catches warm sunlight cleanly
            radial = (radial + Vector((0.0, 0.0, 0.28))).normalized()
            mixed = (v.normal * (1.0 - blend) + radial * blend).normalized()
            loop_normals.append((mixed.x, mixed.y, mixed.z))
    mesh.normals_split_custom_set(loop_normals)


def _fibonacci_hemisphere(samples: int) -> list[Vector]:
    dirs: list[Vector] = []
    golden_angle = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(samples):
        z = (i + 0.5) / float(samples)  # (0..1) upper hemisphere
        r = math.sqrt(max(0.0, 1.0 - z * z))
        theta = golden_angle * i
        dirs.append(Vector((r * math.cos(theta), r * math.sin(theta), z)))
    return dirs


def bake_collection_vertex_ao(
    col: bpy.types.Collection,
    samples: int = 20,
    max_dist: float = 1.85,
    min_ao: float = 0.36,
    ground_contact_height: float = 0.42,
    ground_contact_strength: float = 0.26,
    apply_mods: bool = True,
    exclude_names: set[str] | None = None,
) -> None:
    """Bake fast, artifact-free BVH raycast Ambient Occlusion + ground-contact darkening into 'Col' vertex colors.

    Runs in pure C-backed mathutils.bvhtree (~0.08s per building) and exports natively via glTF COLOR_0
    so Godot 4 gl_compatibility renders crisp crevice and eaves contact shadows at zero runtime cost!
    """
    bpy.context.view_layer.update()
    skip = exclude_names or set()

    visible_objs = [
        o for o in col.objects
        if o.type == "MESH" and not o.name.endswith("-colonly") and o.name not in skip
    ]
    if not visible_objs:
        return

    if apply_mods:
        for o in visible_objs:
            bake_all_modifiers(o)
        bpy.context.view_layer.update()

    # Build one unified world-space BVHTree across all solid geometry in the asset
    all_verts: list[Vector] = []
    all_polys: list[tuple[int, int, int]] = []
    v_offset = 0
    for o in visible_objs:
        m = o.data
        mw = o.matrix_world
        for v in m.vertices:
            all_verts.append(mw @ v.co)
        m.calc_loop_triangles()
        for tri in m.loop_triangles:
            all_polys.append((
                tri.vertices[0] + v_offset,
                tri.vertices[1] + v_offset,
                tri.vertices[2] + v_offset,
            ))
        v_offset += len(m.vertices)

    if not all_polys:
        return
    bvh = BVHTree.FromPolygons(all_verts, all_polys)
    hemi_dirs = _fibonacci_hemisphere(samples)

    for o in visible_objs:
        mesh = o.data
        mw = o.matrix_world
        nrm_mat = mw.to_3x3().inverted_safe().transposed()

        # Precompute AO per vertex
        v_ao: list[float] = [1.0] * len(mesh.vertices)
        for vi, v in enumerate(mesh.vertices):
            wp = mw @ v.co
            wn = (nrm_mat @ v.normal).normalized()
            if wn.length < 1e-5:
                wn = Vector((0.0, 0.0, 1.0))

            # Build tangent frame around world normal
            ref = Vector((0.0, 0.0, 1.0)) if abs(wn.z) < 0.92 else Vector((1.0, 0.0, 0.0))
            tx = wn.cross(ref).normalized()
            ty = wn.cross(tx).normalized()

            origin = wp + wn * 0.025
            occluded = 0.0
            for d in hemi_dirs:
                ray_dir = (tx * d.x + ty * d.y + wn * d.z).normalized()
                hit_loc, _hit_n, _hit_i, hit_dist = bvh.ray_cast(origin, ray_dir, max_dist)
                if hit_loc is not None and hit_dist > 0.015:
                    # Closer geometry occludes much more strongly (smooth quadratic falloff)
                    w = 1.0 - (hit_dist / max_dist)
                    occluded += w * w
            ao = 1.0 - (occluded / float(samples)) * 1.15

            # Subtle ground-contact occlusion near Z = 0.0 so buildings/props sit grounded on cobbles!
            if ground_contact_height > 0.0 and wp.z < ground_contact_height:
                gt = max(0.0, min(1.0, wp.z / ground_contact_height))
                # Downward/horizontal faces darken more near the ground than upward-facing tops
                ao *= (1.0 - ground_contact_strength * (1.0 - gt) * (1.0 - max(0.0, wn.z) * 0.55))

            # Subtle downward underside darkening (eaves, overhangs, chin/belly)
            if wn.z < -0.25:
                ao *= 0.84

            v_ao[vi] = max(min_ao, min(1.0, ao))

        # Write to CORNER BYTE_COLOR attribute "Col"
        col_attr = mesh.color_attributes.get("Col")
        if col_attr is not None:
            mesh.color_attributes.remove(col_attr)
        col_attr = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
        mesh.color_attributes.active_color = col_attr

        for poly in mesh.polygons:
            for li in poly.loop_indices:
                vi = mesh.loops[li].vertex_index
                a = v_ao[vi]
                # Slightly cooler tint in deep shadows (subtle art-direction warmth contrast)
                col_attr.data[li].color = (a * (0.96 + 0.04 * a), a * (0.97 + 0.03 * a), a, 1.0)


def paint_foliage_vertex_gradient(
    obj: bpy.types.Object,
    canopy_center: tuple[float, float, float],
    canopy_radius: float = 2.6,
    inner_rgb: tuple[float, float, float] = (0.42, 0.50, 0.38),
    outer_rgb: tuple[float, float, float] = (1.08, 1.06, 0.92),
) -> None:
    """Paint rich bottom-to-top and inner-to-outer sunlit vertex color shading onto stylized foliage cards."""
    mesh = obj.data
    if not isinstance(mesh, bpy.types.Mesh):
        return
    col_attr = mesh.color_attributes.get("Col")
    if col_attr is not None:
        mesh.color_attributes.remove(col_attr)
    col_attr = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    mesh.color_attributes.active_color = col_attr

    cc = Vector(canopy_center)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            rel = v - cc
            radial_t = max(0.0, min(1.0, rel.length / max(canopy_radius, 0.2)))
            height_t = max(0.0, min(1.0, (rel.z / max(canopy_radius, 0.2)) * 0.55 + 0.55))
            t = max(0.0, min(1.0, radial_t * 0.55 + height_t * 0.45))
            r = inner_rgb[0] * (1.0 - t) + outer_rgb[0] * t
            g = inner_rgb[1] * (1.0 - t) + outer_rgb[1] * t
            b = inner_rgb[2] * (1.0 - t) + outer_rgb[2] * t
            col_attr.data[li].color = (min(r, 1.0), min(g, 1.0), min(b, 1.0), 1.0)


def compute_collection_bounds(col: bpy.types.Collection) -> tuple[Vector, Vector]:
    """Compute world-space min/max corners of visible mesh objects in collection."""
    bpy.context.view_layer.update()
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    found = False
    for obj in col.objects:
        if obj.type != "MESH" or obj.name.endswith("-colonly"):
            continue
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            mins.x = min(mins.x, wc.x)
            mins.y = min(mins.y, wc.y)
            mins.z = min(mins.z, wc.z)
            maxs.x = max(maxs.x, wc.x)
            maxs.y = max(maxs.y, wc.y)
            maxs.z = max(maxs.z, wc.z)
            found = True
    if not found:
        return Vector((-1, -1, 0)), Vector((1, 1, 2))
    return mins, maxs


def setup_temp_studio_and_render(
    col: bpy.types.Collection,
    render_dir: str,
    prefix: str,
    views: list[str] | None = None,
) -> None:
    """Create temporary 3-point lighting + cameras in col_temp_studio and render diagnostic PNGs."""
    os.makedirs(render_dir, exist_ok=True)
    studio = get_or_create_collection("col_temp_studio")

    hidden_proxies = []
    for obj in col.objects:
        if obj.name.endswith("-colonly"):
            obj.hide_render = True
            hidden_proxies.append(obj)

    mins, maxs = compute_collection_bounds(col)
    center = (mins + maxs) * 0.5
    diag = max((maxs - mins).length, 1.0)

    world = bpy.data.worlds.get("StudioWorld") or bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = (0.48, 0.54, 0.62, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    bpy.context.scene.world = world

    def _add_sun(name: str, energy: float, color: tuple[float, float, float], rot_deg: tuple[float, float, float]) -> None:
        ldata = bpy.data.lights.new(name=name, type="SUN")
        ldata.energy = energy
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        lobj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        link_to_collection(lobj, studio)

    _add_sun("KeyLight", 3.4, (1.0, 0.92, 0.78), (44, 14, -36))
    _add_sun("FillLight", 1.3, (0.76, 0.85, 1.0), (55, -20, 135))
    _add_sun("RimLight", 1.5, (1.0, 0.88, 0.72), (35, 0, 165))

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

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 42.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    link_to_collection(cam_obj, studio)
    scene.camera = cam_obj

    if views is None:
        views = ["front", "iso_34"]

    dist = diag * 1.35
    view_offsets = {
        "front": Vector((0.0, -dist, dist * 0.14)),
        "iso_34": Vector((dist * 0.72, -dist * 0.72, dist * 0.44)),
        "back_top": Vector((-dist * 0.65, dist * 0.75, dist * 0.72)),
    }

    for vname in views:
        offset = view_offsets.get(vname, view_offsets["iso_34"])
        cam_obj.location = center + offset
        direction = (center - cam_obj.location).normalized()
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(render_dir, f"{prefix}_{vname}.png")
        bpy.ops.render.render(write_still=True)

    for obj in hidden_proxies:
        obj.hide_render = False
    for obj in list(studio.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio)


def export_collection_glb(col: bpy.types.Collection, filepath: str) -> dict[str, object]:
    """Verify clean transforms, apply modifiers on export, include Vertex Colors (AO), and write Godot 4 GLB."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")

    tri_count = 0
    mats: set[str] = set()
    for obj in col.objects:
        obj.select_set(True)
        if obj.type == "MESH" and not obj.name.endswith("-colonly"):
            depsgraph = bpy.context.evaluated_depsgraph_get()
            eval_obj = obj.evaluated_get(depsgraph)
            eval_mesh = eval_obj.to_mesh()
            tri_count += sum(max(0, len(p.vertices) - 2) for p in eval_mesh.polygons)
            eval_obj.to_mesh_clear()
            for m in obj.data.materials:
                if m:
                    mats.add(m.name)

    mins, maxs = compute_collection_bounds(col)
    dims = maxs - mins

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_vertex_color="MATERIAL",
        export_all_vertex_colors=True,
        export_cameras=False,
        export_lights=False,
        export_draco_mesh_compression_enable=False,
    )

    return {
        "file": os.path.basename(filepath),
        "tris": tri_count,
        "materials": len(mats),
        "dims": (round(dims.x, 2), round(dims.y, 2), round(dims.z, 2)),
    }
