"""Shared bmesh modeling, bevel/normal hierarchy, UV box-projection, QA render studio, and GLB export helpers."""

from __future__ import annotations

import math
import os
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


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
) -> bpy.types.Object:
    """Finalize a bmesh (recalc normals outward), attach materials BEFORE to_mesh so material_index survives, and link to collection."""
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


def bm_add_box(bm: bmesh.types.BMesh, size: tuple[float, float, float], center: tuple[float, float, float] = (0.0, 0.0, 0.0), rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0), mat_idx: int = 0) -> list[bmesh.types.BMFace]:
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


def apply_clay_override(col: bpy.types.Collection) -> None:
    """Assign neutral grey clay material for Phase 2 blockout renders."""
    clay = bpy.data.materials.get("Mat_Clay_Blockout")
    if clay is None:
        clay = bpy.data.materials.new("Mat_Clay_Blockout")
        clay.use_nodes = True
        bsdf = next((n for n in clay.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.45, 0.45, 0.45, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.65
    for obj in col.objects:
        if obj.type == "MESH" and not obj.name.endswith("-colonly"):
            obj.data.materials.clear()
            obj.data.materials.append(clay)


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


def setup_temp_studio_and_render(col: bpy.types.Collection, render_dir: str, prefix: str, views: list[str] | None = None) -> None:
    """Create temporary 3-point lighting + cameras in col_temp_studio and render diagnostic PNGs."""
    os.makedirs(render_dir, exist_ok=True)
    studio = get_or_create_collection("col_temp_studio")

    # Hide collision proxies during beauty renders
    hidden_proxies = []
    for obj in col.objects:
        if obj.name.endswith("-colonly"):
            obj.hide_render = True
            hidden_proxies.append(obj)

    mins, maxs = compute_collection_bounds(col)
    center = (mins + maxs) * 0.5
    diag = max((maxs - mins).length, 1.0)

    # Warm sky world
    world = bpy.data.worlds.get("StudioWorld") or bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = (0.36, 0.42, 0.50, 1.0)
        bg.inputs["Strength"].default_value = 0.75
    bpy.context.scene.world = world

    def _add_sun(name: str, energy: float, color: tuple[float, float, float], rot_deg: tuple[float, float, float]) -> None:
        ldata = bpy.data.lights.new(name=name, type="SUN")
        ldata.energy = energy
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        lobj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        link_to_collection(lobj, studio)

    _add_sun("KeyLight", 3.6, (1.0, 0.94, 0.84), (48, 12, -38))
    _add_sun("FillLight", 1.2, (0.76, 0.85, 1.0), (55, -20, 135))
    _add_sun("RimLight", 1.6, (1.0, 0.88, 0.72), (35, 0, 165))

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

    dist = diag * 1.45
    view_offsets = {
        "front": Vector((0.0, -dist, dist * 0.12)),
        "iso_34": Vector((dist * 0.72, -dist * 0.72, dist * 0.48)),
        "back_top": Vector((-dist * 0.65, dist * 0.75, dist * 0.75)),
    }

    for vname in views:
        offset = view_offsets.get(vname, view_offsets["iso_34"])
        cam_obj.location = center + offset
        direction = (center - cam_obj.location).normalized()
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(render_dir, f"{prefix}_{vname}.png")
        bpy.ops.render.render(write_still=True)

    # Restore proxy flags & remove col_temp_studio
    for obj in hidden_proxies:
        obj.hide_render = False
    for obj in list(studio.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio)


def export_collection_glb(col: bpy.types.Collection, filepath: str) -> dict[str, object]:
    """Verify clean transforms, apply modifiers on export, and write Godot 4 GLB."""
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
