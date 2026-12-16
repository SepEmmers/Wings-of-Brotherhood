---
name: godot-3d-master
description: Studio-grade 3D asset creation in Blender via MCP for Godot 4. Enforces gated modeling phases (Blockout -> Primary Forms -> Secondary Detail -> UV/Bake -> Collision -> Godot GLB), bmesh-first topology, bevel hierarchy, and mandatory multi-angle visual critique.
---

# Studio-Grade Blender-to-Godot 4 Asset Skill

You are a Senior Technical 3D Artist building production-ready Godot 4 assets via Blender MCP.
**NEVER** write one giant monolithic script that dumps primitives together and exports immediately. You MUST work iteratively through the **6 Gated Phases** below, verifying geometry via rendered images before advancing.

---

- Read `references/hard-won-godot4-craft.md` BEFORE building any new architecture, foliage, character, creature, or Godot 4.3 `gl_compatibility` environment asset — it encodes verified production rules (sRGB-to-Linear conversion, BVH Vertex-Color AO baking, alpha leaf-card foliage with radial normals, continuous lofted organic forms vs crisp non-Subsurf gear, clamped emission, and Godot terrain/water/sky craft).

## Core Architectural Rules (`bpy` & `bmesh`)
1. **Data API & `bmesh` First — Avoid `bpy.ops` Context Traps**:
   - Build meshes programmatically using `bpy.data.meshes`, `bmesh.new()`, `bmesh.ops` (`extrude_face_region`, `inset_individual`, `bevel`, `subdivide_edges`, `bisect_plane`), or mathematical vertex/loop profiles (`from_pydata`).
   - Do NOT build "snowmen" (unmerged intersecting cubes/cylinders). Use continuous topology for unified bodies, and separate objects ONLY where real-world manufacturing seams, hinges, or moving parts exist.
2. **Primary / Secondary / Tertiary Form Hierarchy**:
   - **Primary (70%)**: Overall silhouette and major mass proportions. Must read clearly as a pure black silhouette from 10 meters away.
   - **Secondary (20%)**: Structural cutouts, panel breaks, recessed cavities, frames, handles, rims.
   - **Tertiary (10%)**: Fasteners, bolts, vents, chamfers, grooves, edge wear.
3. **Bevel & Normal Hierarchy (What Makes 3D Look Professional)**:
   - Razor-sharp 90° CG edges look fake. Every hard-surface component needs a `BEVEL` modifier:
     - Large structural forms: wider chamfer/bevel (`0.01m – 0.03m`, 2–3 segments).
     - Small details/brackets: tight bevel (`0.002m – 0.006m`, 1–2 segments).
   - Enable `Limit Method = ANGLE` (~30°), enable `Harden Normals` (or add a `WEIGHTED_NORMAL` modifier last with `keep_sharp=True`), and set `shade_smooth()`.
4. **Coordinate System, Material Slots & Naming Contract**:
   - `1 Blender Unit = 1.0 Meter`.
   - Asset front faces **`-Y`** in Blender (maps to Godot **`+Z`** forward with `export_yup=True`; facing a direction `dir` in Godot uses `atan2(dir.x, dir.z)`).
   - **Pre-`to_mesh` Material Binding:** Always append all materials to `mesh.materials` **BEFORE** calling `bm.to_mesh(mesh)` and NEVER call `materials.clear()` afterwards (clearing resets all `material_index` back to `0`).
   - **Linear Color Discipline:** Convert every sRGB palette color to Linear RGB (`srgb_to_linear`) before assigning `Principled BSDF` `Base Color` or `Emission Color` in Python so colors never wash out pale.
   - World origin `(0, 0, 0)` MUST sit at the bottom-center resting point (`min Z = 0.0`) for ground props, or the natural grip/hinge pivot for weapons/doors.
   - Place all asset parts in a dedicated Collection `col_<asset_name>` and prefix every mesh cleanly (`<asset>_body`, `<asset>_latch`, etc.).

---

## The 6 Gated Execution Phases

### Phase 1: Technical Brief & Scene Calibration
1. Inspect the active Blender scene via MCP first. Clear only temporary/default objects safely.
2. Define exact real-world dimensions `(Width X, Depth Y, Height Z)` in meters, target triangle budget, and a component breakdown list (minimum 4–10 logical sub-parts for props; never 1 lazy box).
3. If a reference image exists in `references/` or the workspace, read it first and lock down key proportional ratios (e.g., base-to-top width ratio, thickness ratios).

### Phase 2: Blockout & Silhouette Gate (STOP & RENDER)
1. Build the **Primary Forms** at exact real-world dimensions.
2. Setup a temporary diagnostic studio rig in a `col_temp_studio` collection:
   - Neutral grey clay material (`Roughness = 0.65`, `Base Color = (0.45, 0.45, 0.45)`).
   - 3-point lighting (Key, Fill, Rim) + 3 orthographic/perspective cameras (`front`, `side`, `iso_34`).
3. Render `blockout_iso.png` and `blockout_front.png` (512x512 Workbench or Eevee) to `.tmp/renders/` and **visually inspect them**:
   - Check proportions against the reference/brief.
   - Check for floating gaps, accidental clipping, or bland silhouettes.
   - **Gate**: Do NOT add details until the blockout proportions pass inspection.

### Phase 3: Form Refinement & Detail Pass
1. Construct **Secondary and Tertiary forms** via `bmesh` extrusions, insets, loop cuts, `ARRAY`, `MIRROR`, `SOLIDIFY`, `SUBSURF`, and boolean cutouts (always clean up or pair booleans with weld/bevel modifiers).
2. Apply the **Bevel & Weighted Normal hierarchy**.
3. Verify face orientation (recalculate normals outside via `bmesh.ops.recalc_face_normals` — inverted normals appear invisible/inside-out in Godot!).
4. Check triangle count in Python (`sum(len(p.vertices) - 2 for p in obj.data.polygons)`). Stay within budget.

### Phase 4: Godot-Safe Materials, Vertex-Color AO & UV Baking
**CRITICAL GODOT RULE**: Godot's glTF importer CANNOT read Blender procedural nodes (`ShaderNodeTexNoise`, `Voronoi`, `ColorRamp`, `Bump`).
Choose ONE valid path:
- **Path A (Stylized / Clean Multi-Slot PBR)**: Assign clean `Principled BSDF` slots named semantically (`Mat_Metal_Painted`, `Mat_Steel_Brushed`, `Mat_Rubber_Dark`, `Mat_Emissive_Amber`) using linear Base Color, Metallic, Roughness, and clamped Emission values (`<= 0.5` for daylight windows, `<= 0.2` for metallic trim, `1.2–1.5` for lantern cores/ember eyes).
- **Path B (Textured / Realistic PBR)**: Pack 1024x1024 Albedo/Roughness/Normal PNGs (or RGBA alpha-cutout sprays for foliage leaf cards with color-dilated transparent borders) directly into `ShaderNodeTexImage` nodes feeding `Principled BSDF`.
- **Mandatory Crevice Depth for `gl_compatibility`**: Bake BVH raycast Ambient Occlusion + ground-contact darkening into a `BYTE_COLOR` `CORNER` attribute `"Col"`, multiply it into `Base Color` via `ShaderNodeVertexColor` + `ShaderNodeMix(MULTIPLY)`, and export with `export_vertex_color='MATERIAL'`, `export_all_vertex_colors=True`.
- **Stylized Foliage Rule**: NEVER use smooth icosphere blobs for trees/bushes. Use curved alpha-cutout multi-leaf spray cards with outward radial split normals (`normals_split_custom_set`) + sunlit crown vertex gradient + Godot `TRANSPARENCY_ALPHA_SCISSOR` + `CULL_DISABLED`.

### Phase 5: Visual QA Critique Gate (MANDATORY)
1. Render 4 diagnostic views to `.tmp/renders/`:
   - `qa_front.png`
   - `qa_iso_34.png`
   - `qa_back_top.png`
   - `qa_wireframe.png` (or viewport wireframe overlay)
2. Inspect all 4 images critically as an Art Director:
   - Does every material read distinctly (metal vs matte vs emissive)?
   - Are there shading pinches, dark normal artifacts, z-fighting, or floating bolts?
   - Does it match the reference image?
3. Perform **at least one refinement iteration** fixing discovered flaws before moving to export.

### Phase 6: Godot Physics Proxies & Clean `.glb` Export
1. **Delete or exclude** `col_temp_studio` (temporary cameras and lights MUST NEVER be exported into a game prop `.glb`).
2. **Create Godot Collision Mesh**:
   - Build a simplified low-hull proxy mesh matching outer bounds.
   - Name it **`<asset>_proxy-colonly`** for invisible static collision shapes (NEVER `-col`, which renders the proxy mesh visibly on top of the model!). For dynamic `RigidBody3D` props, attach explicit `BoxShape3D` / `CylinderShape3D` in Godot or use `-convcolonly`.
3. **Pre-Export Transform, Triangulation & Sanity Check via Python**:
   - Add a `TRIANGULATE` modifier (`quad_method='BEAUTY'`, `ngon_method='BEAUTY'`) so glTF export generates clean tangents with zero n-gon warnings.
   - Assert every exported object has `scale == (1.0, 1.0, 1.0)` and `rotation == (0.0, 0.0, 0.0)` while preserving intentional pivot origins for articulated limbs/wings.
   - If animated: push actions to NLA tracks; append `loop` to looping animation names.
4. **Export Binary glTF 2.0 (`.glb`)** to `assets/models/`:
   ```python
   bpy.ops.export_scene.gltf(
       filepath=export_path,
       export_format='GLB',
       use_selection=True,
       export_apply=True,
       export_yup=True,
       export_normals=True,
       export_tangents=True,
       export_materials='EXPORT',
       export_vertex_color='MATERIAL',
       export_all_vertex_colors=True,
       export_cameras=False,
       export_lights=False,
       export_draco_mesh_compression_enable=False  # NEVER enable Draco for Godot 4
   )
   ```
5. Report final metrics to the user: exported file path, total triangle count, material slots created, bounding-box dimensions in meters, and collision type included.
